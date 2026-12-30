BEGIN;

-- Subscription state is stored on the profile; purchase history is immutable.
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS subscription_plan_id uuid REFERENCES public.subscription_plans(id),
  ADD COLUMN IF NOT EXISTS subscription_started_at timestamptz,
  ADD COLUMN IF NOT EXISTS subscription_expires_at timestamptz;

CREATE TABLE IF NOT EXISTS public.subscription_purchases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  plan_id uuid NOT NULL REFERENCES public.subscription_plans(id) ON DELETE RESTRICT,
  plan_name text NOT NULL,
  amount numeric(12,2) NOT NULL CHECK (amount >= 0),
  duration_days integer NOT NULL CHECK (duration_days > 0),
  started_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL,
  idempotency_key text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS subscription_purchases_user_created_idx
  ON public.subscription_purchases(user_id, created_at DESC);

ALTER TABLE public.subscription_purchases ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS subscription_purchases_select_own ON public.subscription_purchases;
CREATE POLICY subscription_purchases_select_own
  ON public.subscription_purchases FOR SELECT TO authenticated
  USING (auth.uid() = user_id);
REVOKE ALL ON public.subscription_purchases FROM anon, authenticated;
GRANT SELECT ON public.subscription_purchases TO authenticated;

CREATE OR REPLACE FUNCTION public.wallet_purchase_subscription(
  p_plan_id uuid,
  p_idempotency_key text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_plan public.subscription_plans%ROWTYPE;
  v_wallet public.wallets%ROWTYPE;
  v_existing public.subscription_purchases%ROWTYPE;
  v_current_plan_id uuid;
  v_current_expiry timestamptz;
  v_current_started_at timestamptz;
  v_started_at timestamptz;
  v_expires_at timestamptz;
  v_purchase_id uuid;
  v_balance numeric(12,2);
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً' USING ERRCODE = '42501';
  END IF;
  IF p_plan_id IS NULL OR length(trim(coalesce(p_idempotency_key,''))) NOT BETWEEN 8 AND 100 THEN
    RAISE EXCEPTION 'بيانات عملية الاشتراك غير صالحة' USING ERRCODE = '22023';
  END IF;

  -- Fast replay check; checked again after locking the wallet to handle concurrent requests.
  SELECT * INTO v_existing
  FROM public.subscription_purchases
  WHERE idempotency_key = trim(p_idempotency_key);

  IF FOUND THEN
    IF v_existing.user_id <> v_user_id THEN
      RAISE EXCEPTION 'مفتاح العملية مستخدم من حساب آخر' USING ERRCODE = '42501';
    END IF;
    SELECT coalesce(w.balance,0) INTO v_balance
    FROM public.wallets w WHERE w.user_id = v_user_id;
    RETURN jsonb_build_object(
      'purchase_id', v_existing.id, 'plan_name', v_existing.plan_name,
      'amount', v_existing.amount, 'started_at', v_existing.started_at,
      'expires_at', v_existing.expires_at, 'balance', coalesce(v_balance,0),
      'replayed', true
    );
  END IF;

  SELECT * INTO v_plan
  FROM public.subscription_plans
  WHERE id = p_plan_id AND is_active = true
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'الباقة غير موجودة أو غير مفعلة' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.wallets(user_id) VALUES (v_user_id)
  ON CONFLICT (user_id) DO NOTHING;

  SELECT * INTO v_wallet
  FROM public.wallets
  WHERE user_id = v_user_id
  FOR UPDATE;

  -- Recheck after serialization to make repeated requests safe.
  SELECT * INTO v_existing
  FROM public.subscription_purchases
  WHERE idempotency_key = trim(p_idempotency_key);
  IF FOUND THEN
    IF v_existing.user_id <> v_user_id THEN
      RAISE EXCEPTION 'مفتاح العملية مستخدم من حساب آخر' USING ERRCODE = '42501';
    END IF;
    RETURN jsonb_build_object(
      'purchase_id', v_existing.id, 'plan_name', v_existing.plan_name,
      'amount', v_existing.amount, 'started_at', v_existing.started_at,
      'expires_at', v_existing.expires_at, 'balance', v_wallet.balance,
      'replayed', true
    );
  END IF;

  SELECT p.subscription_plan_id, p.subscription_expires_at, p.subscription_started_at
    INTO v_current_plan_id, v_current_expiry, v_current_started_at
  FROM public.profiles p
  WHERE p.id = v_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ملف المستخدم غير موجود' USING ERRCODE = 'P0002';
  END IF;

  IF v_current_plan_id = v_plan.id AND v_current_expiry > now() THEN
    v_started_at := v_current_expiry;
  ELSE
    v_started_at := now();
  END IF;
  v_expires_at := v_started_at + make_interval(days => v_plan.duration_days);

  IF v_wallet.balance < v_plan.price THEN
    RAISE EXCEPTION 'رصيد المحفظة غير كافٍ. يرجى شحن الرصيد أولاً' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.subscription_purchases
    (user_id, plan_id, plan_name, amount, duration_days, started_at, expires_at, idempotency_key)
  VALUES
    (v_user_id, v_plan.id, v_plan.name, v_plan.price, v_plan.duration_days,
     v_started_at, v_expires_at, trim(p_idempotency_key))
  RETURNING id INTO v_purchase_id;

  IF v_plan.price > 0 THEN
    UPDATE public.wallets
      SET balance = balance - v_plan.price, updated_at = now()
    WHERE user_id = v_user_id
    RETURNING balance INTO v_balance;

    INSERT INTO public.wallet_transactions
      (user_id, amount, transaction_type, description, reference_id, idempotency_key)
    VALUES
      (v_user_id, -v_plan.price, 'subscription',
       'اشتراك في باقة ' || v_plan.name, v_purchase_id::text,
       'subscription:' || trim(p_idempotency_key));
  ELSE
    v_balance := v_wallet.balance;
  END IF;

  UPDATE public.profiles
  SET subscription_plan = v_plan.name,
      subscription_plan_id = v_plan.id,
      subscription_started_at = CASE
        WHEN v_current_plan_id = v_plan.id AND v_current_expiry > now()
          THEN coalesce(v_current_started_at, now())
        ELSE now()
      END,
      subscription_expires_at = v_expires_at
  WHERE id = v_user_id;

  RETURN jsonb_build_object(
    'purchase_id', v_purchase_id, 'plan_name', v_plan.name,
    'amount', v_plan.price, 'started_at', v_started_at,
    'expires_at', v_expires_at, 'balance', v_balance,
    'replayed', false
  );
END;
$$;

REVOKE ALL ON FUNCTION public.wallet_purchase_subscription(uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_purchase_subscription(uuid,text) TO authenticated;

COMMIT;
