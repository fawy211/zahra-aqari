BEGIN;

-- Internal wallet foundation for subscriptions and in-app listing fees.
-- No client-side balance writes are permitted.
CREATE TABLE IF NOT EXISTS public.wallets (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  balance numeric(12,2) NOT NULL DEFAULT 0 CHECK (balance >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.wallet_transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.wallets(user_id) ON DELETE RESTRICT,
  amount numeric(12,2) NOT NULL CHECK (amount <> 0),
  transaction_type text NOT NULL CHECK (transaction_type IN ('topup','subscription','listing_fee','refund','admin_adjustment')),
  description text NOT NULL DEFAULT '',
  reference_id text,
  idempotency_key text UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.wallet_topup_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.wallets(user_id) ON DELETE RESTRICT,
  amount numeric(12,2) NOT NULL CHECK (amount > 0 AND amount <= 50000),
  payment_method text NOT NULL CHECK (payment_method IN ('bank_transfer','mobile_wallet')),
  sender_reference text,
  receipt_path text,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  admin_note text,
  reviewed_by uuid REFERENCES auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((status = 'pending' AND reviewed_at IS NULL) OR (status <> 'pending' AND reviewed_at IS NOT NULL))
);

CREATE INDEX IF NOT EXISTS wallet_transactions_user_created_idx
  ON public.wallet_transactions(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS wallet_topup_requests_status_created_idx
  ON public.wallet_topup_requests(status, created_at DESC);

ALTER TABLE public.wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallet_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallet_topup_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS wallets_select_own ON public.wallets;
CREATE POLICY wallets_select_own ON public.wallets
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS wallet_transactions_select_own ON public.wallet_transactions;
CREATE POLICY wallet_transactions_select_own ON public.wallet_transactions
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS wallet_topups_select_own ON public.wallet_topup_requests;
CREATE POLICY wallet_topups_select_own ON public.wallet_topup_requests
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

REVOKE ALL ON public.wallets FROM anon, authenticated;
REVOKE ALL ON public.wallet_transactions FROM anon, authenticated;
REVOKE ALL ON public.wallet_topup_requests FROM anon, authenticated;
GRANT SELECT ON public.wallets, public.wallet_transactions, public.wallet_topup_requests TO authenticated;

CREATE OR REPLACE FUNCTION public.wallet_is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.admins a
    WHERE a.user_id = auth.uid()
      AND a.role IN ('super_admin', 'moderator')
  );
$$;

CREATE OR REPLACE FUNCTION public.wallet_create_topup_request(
  p_amount numeric,
  p_payment_method text,
  p_sender_reference text DEFAULT NULL,
  p_receipt_path text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً' USING ERRCODE = '42501';
  END IF;
  IF p_amount IS NULL OR p_amount < 10 OR p_amount > 50000 OR
     round(p_amount, 2) <> p_amount THEN
    RAISE EXCEPTION 'قيمة الشحن يجب أن تكون بين 10 و50000 جنيه وبحد أقصى منزلتين عشريتين'
      USING ERRCODE = '22023';
  END IF;
  IF p_payment_method NOT IN ('bank_transfer', 'mobile_wallet') THEN
    RAISE EXCEPTION 'وسيلة الشحن غير مدعومة' USING ERRCODE = '22023';
  END IF;
  IF p_receipt_path IS NOT NULL AND length(p_receipt_path) > 500 THEN
    RAISE EXCEPTION 'مسار الإيصال غير صالح' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.wallets(user_id) VALUES (auth.uid())
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.wallet_topup_requests
    (user_id, amount, payment_method, sender_reference, receipt_path)
  VALUES
    (auth.uid(), p_amount, p_payment_method,
     nullif(left(trim(coalesce(p_sender_reference,'')),120),''),
     nullif(trim(coalesce(p_receipt_path,'')),''))
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.wallet_review_topup(
  p_request_id uuid,
  p_approve boolean,
  p_admin_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_request public.wallet_topup_requests%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.wallet_is_admin() THEN
    RAISE EXCEPTION 'غير مصرح بمراجعة طلبات الشحن' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
  FROM public.wallet_topup_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'طلب الشحن غير موجود' USING ERRCODE = 'P0002';
  END IF;
  IF v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'تمت مراجعة هذا الطلب من قبل' USING ERRCODE = '55000';
  END IF;

  UPDATE public.wallet_topup_requests
  SET status = CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,
      admin_note = nullif(left(trim(coalesce(p_admin_note,'')),500),''),
      reviewed_by = auth.uid(),
      reviewed_at = now()
  WHERE id = p_request_id;

  IF p_approve THEN
    INSERT INTO public.wallets(user_id) VALUES (v_request.user_id)
    ON CONFLICT (user_id) DO NOTHING;

    UPDATE public.wallets
    SET balance = balance + v_request.amount, updated_at = now()
    WHERE user_id = v_request.user_id;

    INSERT INTO public.wallet_transactions
      (user_id, amount, transaction_type, description, reference_id, idempotency_key)
    VALUES
      (v_request.user_id, v_request.amount, 'topup',
       'شحن محفظة بعد اعتماد طلب التحويل', v_request.id::text,
       'topup:' || v_request.id::text);
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.wallet_is_admin() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.wallet_create_topup_request(numeric,text,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.wallet_review_topup(uuid,boolean,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_create_topup_request(numeric,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_review_topup(uuid,boolean,text) TO authenticated;

-- Provision a zero-balance wallet for new accounts.
CREATE OR REPLACE FUNCTION public.wallet_create_for_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.wallets(user_id) VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created_wallet ON auth.users;
CREATE TRIGGER on_auth_user_created_wallet
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.wallet_create_for_new_user();

-- Backfill existing accounts without assigning any credit.
INSERT INTO public.wallets(user_id)
SELECT id FROM auth.users
ON CONFLICT (user_id) DO NOTHING;

COMMIT;
