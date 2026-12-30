BEGIN;
ALTER TABLE public.subscription_plans ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();
CREATE UNIQUE INDEX IF NOT EXISTS subscription_plans_name_ci_uidx ON public.subscription_plans (lower(name));
ALTER TABLE public.subscription_plans ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS subscription_plans_read_active ON public.subscription_plans;
CREATE POLICY subscription_plans_read_active ON public.subscription_plans FOR SELECT TO anon, authenticated USING (is_active);
GRANT SELECT ON public.subscription_plans TO anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.subscription_plans FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.wallet_admin_list_subscription_plans()
RETURNS TABLE (id uuid, name text, price numeric, duration_days integer, features jsonb, is_active boolean, created_at timestamptz, updated_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT EXISTS (SELECT 1 FROM public.admins a WHERE a.user_id=auth.uid() AND a.role='super_admin') THEN
  RAISE EXCEPTION 'هذه الخاصية متاحة للمسؤول الرئيسي فقط' USING ERRCODE='42501';
 END IF;
 RETURN QUERY SELECT p.id,p.name,p.price,p.duration_days,p.features,p.is_active,p.created_at,p.updated_at
 FROM public.subscription_plans p ORDER BY p.price,p.name;
END; $$;

CREATE OR REPLACE FUNCTION public.wallet_admin_save_subscription_plan(
 p_id uuid,p_name text,p_price numeric,p_duration_days integer,p_features jsonb,p_is_active boolean
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT EXISTS (SELECT 1 FROM public.admins a WHERE a.user_id=auth.uid() AND a.role='super_admin') THEN
  RAISE EXCEPTION 'هذه الخاصية متاحة للمسؤول الرئيسي فقط' USING ERRCODE='42501';
 END IF;
 IF length(trim(coalesce(p_name,''))) NOT BETWEEN 2 AND 80 OR p_price IS NULL OR p_price<0 OR round(p_price,2)<>p_price
 OR p_duration_days IS NULL OR p_duration_days<1 OR p_duration_days>3650 OR p_features IS NULL OR jsonb_typeof(p_features)<>'object' THEN
  RAISE EXCEPTION 'بيانات الباقة غير صالحة' USING ERRCODE='22023';
 END IF;
 IF p_id IS NULL THEN
  INSERT INTO public.subscription_plans(name,price,duration_days,features,is_active)
  VALUES(trim(p_name),p_price,p_duration_days,p_features,coalesce(p_is_active,true)) RETURNING id INTO v_id;
 ELSE
  UPDATE public.subscription_plans SET name=trim(p_name),price=p_price,duration_days=p_duration_days,features=p_features,
   is_active=coalesce(p_is_active,true),updated_at=now() WHERE id=p_id RETURNING id INTO v_id;
  IF v_id IS NULL THEN RAISE EXCEPTION 'الباقة غير موجودة' USING ERRCODE='P0002'; END IF;
 END IF;
 RETURN v_id;
END; $$;

REVOKE ALL ON FUNCTION public.wallet_admin_list_subscription_plans() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.wallet_admin_save_subscription_plan(uuid,text,numeric,integer,jsonb,boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_admin_list_subscription_plans() TO authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_admin_save_subscription_plan(uuid,text,numeric,integer,jsonb,boolean) TO authenticated;

INSERT INTO public.subscription_plans(name,price,duration_days,features,is_active)
SELECT s.name,s.price,30,s.features,true FROM (VALUES
 ('مجانية',0::numeric,jsonb_build_object('max_ads_per_month',1,'max_video_duration',60,'description','باقة مجانية للمستخدم الفردي')),
 ('عامة',150::numeric,jsonb_build_object('max_ads_per_month',5,'max_video_duration',180,'description','باقة عامة للاستخدام الشخصي')),
 ('مكاتب',250::numeric,jsonb_build_object('max_ads_per_month',10,'max_video_duration',300,'description','باقة للمكاتب العقارية')),
 ('شركات',500::numeric,jsonb_build_object('max_ads_per_month',20,'max_video_duration',300,'description','باقة للشركات العقارية'))
) AS s(name,price,features) WHERE NOT EXISTS (SELECT 1 FROM public.subscription_plans);
COMMIT;
