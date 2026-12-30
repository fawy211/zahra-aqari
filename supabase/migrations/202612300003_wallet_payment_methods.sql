BEGIN;

CREATE TABLE IF NOT EXISTS public.wallet_payment_methods (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  method text NOT NULL CHECK (method IN ('bank_transfer','mobile_wallet')),
  display_name text NOT NULL CHECK (length(trim(display_name)) BETWEEN 2 AND 80),
  account_name text,
  account_number text NOT NULL CHECK (length(trim(account_number)) BETWEEN 3 AND 120),
  instructions text,
  enabled boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  updated_by uuid REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS wallet_payment_methods_enabled_order_idx
  ON public.wallet_payment_methods(enabled, sort_order, created_at);

ALTER TABLE public.wallet_payment_methods ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.wallet_payment_methods FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.wallet_list_payment_methods()
RETURNS TABLE (
  id uuid,
  method text,
  display_name text,
  account_name text,
  account_number text,
  instructions text,
  enabled boolean,
  sort_order integer
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT p.id, p.method, p.display_name, p.account_name, p.account_number,
         p.instructions, p.enabled, p.sort_order
  FROM public.wallet_payment_methods p
  WHERE p.enabled OR public.wallet_is_admin()
  ORDER BY p.sort_order, p.created_at;
$$;

CREATE OR REPLACE FUNCTION public.wallet_save_payment_method(
  p_id uuid,
  p_method text,
  p_display_name text,
  p_account_name text,
  p_account_number text,
  p_instructions text,
  p_enabled boolean,
  p_sort_order integer DEFAULT 0
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.wallet_is_admin() THEN
    RAISE EXCEPTION 'غير مصرح بإدارة بيانات الدفع' USING ERRCODE = '42501';
  END IF;
  IF p_method NOT IN ('bank_transfer','mobile_wallet')
     OR length(trim(coalesce(p_display_name,''))) NOT BETWEEN 2 AND 80
     OR length(trim(coalesce(p_account_number,''))) NOT BETWEEN 3 AND 120 THEN
    RAISE EXCEPTION 'بيانات وسيلة الدفع غير مكتملة أو غير صالحة' USING ERRCODE = '22023';
  END IF;

  IF p_id IS NULL THEN
    INSERT INTO public.wallet_payment_methods
      (method, display_name, account_name, account_number, instructions, enabled, sort_order, updated_by)
    VALUES
      (p_method, trim(p_display_name), nullif(trim(coalesce(p_account_name,'')), ''),
       trim(p_account_number), nullif(trim(coalesce(p_instructions,'')), ''),
       coalesce(p_enabled,true), coalesce(p_sort_order,0), auth.uid())
    RETURNING id INTO v_id;
  ELSE
    UPDATE public.wallet_payment_methods
    SET method = p_method,
        display_name = trim(p_display_name),
        account_name = nullif(trim(coalesce(p_account_name,'')), ''),
        account_number = trim(p_account_number),
        instructions = nullif(trim(coalesce(p_instructions,'')), ''),
        enabled = coalesce(p_enabled,true),
        sort_order = coalesce(p_sort_order,0),
        updated_by = auth.uid(),
        updated_at = now()
    WHERE id = p_id
    RETURNING id INTO v_id;
    IF v_id IS NULL THEN
      RAISE EXCEPTION 'وسيلة الدفع غير موجودة' USING ERRCODE = 'P0002';
    END IF;
  END IF;
  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.wallet_list_payment_methods() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.wallet_save_payment_method(uuid,text,text,text,text,text,boolean,integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_list_payment_methods() TO authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_save_payment_method(uuid,text,text,text,text,text,boolean,integer) TO authenticated;

COMMIT;
