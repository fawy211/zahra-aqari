BEGIN;

-- Extend the immutable wallet ledger with transfer, bonus and featured-ad events.
ALTER TABLE public.wallet_transactions
  ADD COLUMN IF NOT EXISTS counterparty_user_id uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS performed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS metadata jsonb NOT NULL DEFAULT '{}'::jsonb;

DO $$
DECLARE c record;
BEGIN
  FOR c IN
    SELECT conname
    FROM pg_constraint
    WHERE conrelid = 'public.wallet_transactions'::regclass
      AND contype = 'c'
      AND pg_get_constraintdef(oid) ILIKE '%transaction_type%'
  LOOP
    EXECUTE format('ALTER TABLE public.wallet_transactions DROP CONSTRAINT %I', c.conname);
  END LOOP;
END $$;

ALTER TABLE public.wallet_transactions
  ADD CONSTRAINT wallet_transactions_type_v2_check
  CHECK (transaction_type IN (
    'topup','subscription','listing_fee','refund','admin_adjustment',
    'transfer_in','transfer_out','admin_bonus','featured_ad'
  ));

CREATE TABLE IF NOT EXISTS public.featured_ad_purchases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  property_id uuid NOT NULL REFERENCES public.properties(id) ON DELETE RESTRICT,
  amount numeric(12,2) NOT NULL CHECK (amount > 0),
  duration_days integer NOT NULL CHECK (duration_days > 0),
  starts_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  idempotency_key text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS featured_ad_purchases_user_created_idx
  ON public.featured_ad_purchases(user_id, created_at DESC);
ALTER TABLE public.featured_ad_purchases ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.featured_ad_purchases FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.featured_ad_purchases TO authenticated;
DROP POLICY IF EXISTS featured_ad_purchases_select_own ON public.featured_ad_purchases;
CREATE POLICY featured_ad_purchases_select_own ON public.featured_ad_purchases
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.wallet_transfer_to_user(
  p_recipient_email text,
  p_amount numeric,
  p_idempotency_key text,
  p_note text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_sender uuid := auth.uid();
  v_recipient uuid;
  v_sender_balance numeric(12,2);
  v_recipient_balance numeric(12,2);
  v_transfer_id uuid := gen_random_uuid();
  v_key text := trim(coalesce(p_idempotency_key,''));
BEGIN
  IF v_sender IS NULL THEN RAISE EXCEPTION 'يجب تسجيل الدخول أولاً' USING ERRCODE='42501'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 50000 OR round(p_amount,2) <> p_amount
     OR length(v_key) NOT BETWEEN 8 AND 100 THEN
    RAISE EXCEPTION 'بيانات التحويل غير صالحة' USING ERRCODE='22023';
  END IF;
  SELECT id INTO v_recipient FROM public.profiles
    WHERE lower(email) = lower(trim(coalesce(p_recipient_email,''))) LIMIT 1;
  IF v_recipient IS NULL THEN RAISE EXCEPTION 'لم نعثر على مستخدم بهذا البريد الإلكتروني' USING ERRCODE='P0002'; END IF;
  IF v_recipient = v_sender THEN RAISE EXCEPTION 'لا يمكن التحويل إلى محفظتك' USING ERRCODE='22023'; END IF;
  IF EXISTS (SELECT 1 FROM public.wallet_transactions WHERE idempotency_key = 'transfer:' || v_key) THEN
    RETURN jsonb_build_object('replayed',true);
  END IF;

  INSERT INTO public.wallets(user_id) VALUES (v_sender),(v_recipient) ON CONFLICT DO NOTHING;
  PERFORM 1 FROM public.wallets WHERE user_id IN (v_sender,v_recipient) ORDER BY user_id FOR UPDATE;
  SELECT balance INTO v_sender_balance FROM public.wallets WHERE user_id=v_sender;
  SELECT balance INTO v_recipient_balance FROM public.wallets WHERE user_id=v_recipient;
  IF v_sender_balance < p_amount THEN RAISE EXCEPTION 'رصيد المحفظة غير كافٍ' USING ERRCODE='P0001'; END IF;

  UPDATE public.wallets SET balance=balance-p_amount,updated_at=now() WHERE user_id=v_sender;
  UPDATE public.wallets SET balance=balance+p_amount,updated_at=now() WHERE user_id=v_recipient;
  INSERT INTO public.wallet_transactions(user_id,amount,transaction_type,description,reference_id,idempotency_key,counterparty_user_id,metadata)
  VALUES
    (v_sender,-p_amount,'transfer_out','تحويل رصيد إلى مستخدم آخر',v_transfer_id::text,'transfer:'||v_key,v_recipient,
      jsonb_build_object('note',left(coalesce(p_note,''),250))),
    (v_recipient,p_amount,'transfer_in','استلام رصيد من مستخدم آخر',v_transfer_id::text,'transfer-in:'||v_key,v_sender,
      jsonb_build_object('note',left(coalesce(p_note,''),250)));
  RETURN jsonb_build_object('transfer_id',v_transfer_id,'balance',v_sender_balance-p_amount,'replayed',false);
END;
$$;

CREATE OR REPLACE FUNCTION public.wallet_admin_credit_user(
  p_user_email text,
  p_amount numeric,
  p_reason text,
  p_idempotency_key text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_user uuid;
  v_key text := trim(coalesce(p_idempotency_key,''));
  v_balance numeric(12,2);
BEGIN
  IF auth.uid() IS NULL OR NOT public.wallet_is_admin() THEN
    RAISE EXCEPTION 'غير مصرح بإضافة رصيد للمستخدمين' USING ERRCODE='42501';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 50000 OR round(p_amount,2) <> p_amount
     OR length(trim(coalesce(p_reason,''))) < 3 OR length(v_key) NOT BETWEEN 8 AND 100 THEN
    RAISE EXCEPTION 'بيانات إضافة الرصيد غير صالحة' USING ERRCODE='22023';
  END IF;
  SELECT id INTO v_user FROM public.profiles
    WHERE lower(email)=lower(trim(coalesce(p_user_email,''))) LIMIT 1;
  IF v_user IS NULL THEN RAISE EXCEPTION 'المستخدم غير موجود' USING ERRCODE='P0002'; END IF;
  IF EXISTS (SELECT 1 FROM public.wallet_transactions WHERE idempotency_key='bonus:'||v_key) THEN
    SELECT balance INTO v_balance FROM public.wallets WHERE user_id=v_user;
    RETURN jsonb_build_object('balance',coalesce(v_balance,0),'replayed',true);
  END IF;
  INSERT INTO public.wallets(user_id) VALUES(v_user) ON CONFLICT DO NOTHING;
  UPDATE public.wallets SET balance=balance+p_amount,updated_at=now()
    WHERE user_id=v_user RETURNING balance INTO v_balance;
  INSERT INTO public.wallet_transactions(user_id,amount,transaction_type,description,idempotency_key,performed_by,metadata)
  VALUES(v_user,p_amount,'admin_bonus',left(trim(p_reason),250),'bonus:'||v_key,auth.uid(),
    jsonb_build_object('admin_user_id',auth.uid()));
  RETURN jsonb_build_object('balance',v_balance,'replayed',false);
END;
$$;

CREATE OR REPLACE FUNCTION public.wallet_purchase_featured_ad(
  p_property_id uuid,
  p_idempotency_key text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_user uuid := auth.uid();
  v_property public.properties%ROWTYPE;
  v_wallet public.wallets%ROWTYPE;
  v_key text := trim(coalesce(p_idempotency_key,''));
  v_purchase uuid;
  v_expiry timestamptz;
  v_price numeric(12,2) := 100.00;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'يجب تسجيل الدخول أولاً' USING ERRCODE='42501'; END IF;
  IF p_property_id IS NULL OR length(v_key) NOT BETWEEN 8 AND 100 THEN
    RAISE EXCEPTION 'بيانات التمييز غير صالحة' USING ERRCODE='22023';
  END IF;
  IF EXISTS (SELECT 1 FROM public.featured_ad_purchases WHERE idempotency_key=v_key) THEN
    SELECT id,expires_at INTO v_purchase,v_expiry FROM public.featured_ad_purchases WHERE idempotency_key=v_key AND user_id=v_user;
    IF v_purchase IS NULL THEN RAISE EXCEPTION 'مفتاح العملية مستخدم من حساب آخر' USING ERRCODE='42501'; END IF;
    RETURN jsonb_build_object('purchase_id',v_purchase,'expires_at',v_expiry,'replayed',true);
  END IF;

  SELECT * INTO v_property FROM public.properties WHERE id=p_property_id FOR UPDATE;
  IF NOT FOUND OR v_property.owner_id <> v_user THEN RAISE EXCEPTION 'الإعلان غير موجود أو لا يخص حسابك' USING ERRCODE='42501'; END IF;
  IF v_property.status <> 'verified' THEN RAISE EXCEPTION 'يمكن تمييز الإعلانات المعتمدة فقط' USING ERRCODE='22023'; END IF;
  IF v_property.expires_at IS NOT NULL AND v_property.expires_at <= now() THEN
    RAISE EXCEPTION 'لا يمكن تمييز إعلان منتهي الصلاحية' USING ERRCODE='22023';
  END IF;

  INSERT INTO public.wallets(user_id) VALUES(v_user) ON CONFLICT DO NOTHING;
  SELECT * INTO v_wallet FROM public.wallets WHERE user_id=v_user FOR UPDATE;
  IF v_wallet.balance < v_price THEN RAISE EXCEPTION 'رصيد المحفظة غير كافٍ؛ تكلفة التمييز 100 جنيه' USING ERRCODE='P0001'; END IF;

  v_expiry := greatest(now(),coalesce(v_property.featured_until,now())) + interval '10 days';
  INSERT INTO public.featured_ad_purchases(user_id,property_id,amount,duration_days,expires_at,idempotency_key)
  VALUES(v_user,p_property_id,v_price,10,v_expiry,v_key) RETURNING id INTO v_purchase;
  UPDATE public.wallets SET balance=balance-v_price,updated_at=now() WHERE user_id=v_user;
  UPDATE public.properties SET is_featured=true,featured_until=v_expiry WHERE id=p_property_id;
  INSERT INTO public.wallet_transactions(user_id,amount,transaction_type,description,reference_id,idempotency_key,metadata)
  VALUES(v_user,-v_price,'featured_ad','تمييز إعلان لمدة 10 أيام',v_purchase::text,'featured:'||v_key,
    jsonb_build_object('property_id',p_property_id,'duration_days',10));
  RETURN jsonb_build_object('purchase_id',v_purchase,'expires_at',v_expiry,'balance',v_wallet.balance-v_price,'replayed',false);
END;
$$;

CREATE OR REPLACE FUNCTION public.wallet_admin_business_report(
  p_from timestamptz DEFAULT now()-interval '30 days',
  p_to timestamptz DEFAULT now()
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_result jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT public.wallet_is_admin() THEN
    RAISE EXCEPTION 'غير مصرح بعرض التقارير الإدارية' USING ERRCODE='42501';
  END IF;
  IF p_from IS NULL OR p_to IS NULL OR p_from >= p_to OR p_to > now()+interval '1 day' THEN
    RAISE EXCEPTION 'الفترة الزمنية للتقرير غير صالحة' USING ERRCODE='22023';
  END IF;

  SELECT jsonb_build_object(
    'period',jsonb_build_object('from',p_from,'to',p_to),
    'summary',jsonb_build_object(
      'users_total',(SELECT count(*) FROM public.profiles),
      'individuals',(SELECT count(*) FROM public.profiles WHERE coalesce(account_type,user_type,'individual')='individual'),
      'offices',(SELECT count(*) FROM public.profiles WHERE coalesce(account_type,user_type)='office'),
      'companies',(SELECT count(*) FROM public.profiles WHERE coalesce(account_type,user_type)='company'),
      'properties_total',(SELECT count(*) FROM public.properties),
      'properties_created_period',(SELECT count(*) FROM public.properties WHERE created_at BETWEEN p_from AND p_to),
      'properties_pending',(SELECT count(*) FROM public.properties WHERE status='pending'),
      'properties_approved',(SELECT count(*) FROM public.properties WHERE status='verified'),
      'wallet_balance_total',(SELECT coalesce(sum(balance),0) FROM public.wallets),
      'wallet_transaction_count',(SELECT count(*) FROM public.wallet_transactions WHERE created_at BETWEEN p_from AND p_to),
      'wallet_inflow_period',(SELECT coalesce(sum(amount),0) FROM public.wallet_transactions WHERE amount>0 AND created_at BETWEEN p_from AND p_to),
      'wallet_outflow_period',(SELECT coalesce(-sum(amount),0) FROM public.wallet_transactions WHERE amount<0 AND created_at BETWEEN p_from AND p_to),
      'payments_count',(SELECT count(*) FROM public.payments WHERE created_at BETWEEN p_from AND p_to),
      'payments_amount_period',(SELECT coalesce(sum(amount),0) FROM public.payments WHERE lower(coalesce(status,'')) IN ('completed','paid','success') AND created_at BETWEEN p_from AND p_to)
    ),
    'users',(SELECT coalesce(jsonb_agg(to_jsonb(u) ORDER BY u.created_at DESC),'[]'::jsonb) FROM (
      SELECT id,name,email,coalesce(account_type,user_type,'individual') AS account_type,created_at,subscription_plan,ads_count
      FROM public.profiles WHERE created_at BETWEEN p_from AND p_to
    ) u),
    'properties',(SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.created_at DESC),'[]'::jsonb) FROM (
      SELECT id,title,owner_id,status,price,created_at,is_featured,featured_until FROM public.properties
      WHERE created_at BETWEEN p_from AND p_to
    ) p),
    'wallet_transactions',(SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.created_at DESC),'[]'::jsonb) FROM (
      SELECT id,user_id,amount,transaction_type,description,reference_id,counterparty_user_id,performed_by,metadata,created_at
      FROM public.wallet_transactions WHERE created_at BETWEEN p_from AND p_to
    ) t),
    'payments',(SELECT coalesce(jsonb_agg(to_jsonb(pay) ORDER BY pay.created_at DESC),'[]'::jsonb) FROM (
      SELECT id,user_id,amount,currency,status,created_at FROM public.payments
      WHERE created_at BETWEEN p_from AND p_to
    ) pay)
  ) INTO v_result;
  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.wallet_transfer_to_user(text,numeric,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.wallet_admin_credit_user(text,numeric,text,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.wallet_purchase_featured_ad(uuid,text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.wallet_admin_business_report(timestamptz,timestamptz) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_transfer_to_user(text,numeric,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_admin_credit_user(text,numeric,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_purchase_featured_ad(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_admin_business_report(timestamptz,timestamptz) TO authenticated;

COMMIT;
