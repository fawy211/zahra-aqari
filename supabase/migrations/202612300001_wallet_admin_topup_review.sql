BEGIN;

-- Allow wallet administrators to inspect pending and historical top-up requests.
-- User-facing clients still cannot read or mutate other users' wallet records.
CREATE OR REPLACE FUNCTION public.wallet_admin_list_topup_requests(
  p_status text DEFAULT 'pending'
)
RETURNS TABLE (
  request_id uuid,
  user_id uuid,
  user_name text,
  user_email text,
  amount numeric,
  payment_method text,
  sender_reference text,
  receipt_path text,
  status text,
  admin_note text,
  created_at timestamptz,
  reviewed_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.wallet_is_admin() THEN
    RAISE EXCEPTION 'غير مصرح بعرض طلبات الشحن' USING ERRCODE = '42501';
  END IF;

  IF p_status IS NOT NULL AND p_status NOT IN ('pending', 'approved', 'rejected', 'all') THEN
    RAISE EXCEPTION 'حالة الطلب غير صالحة' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT
    r.id,
    r.user_id,
    p.name::text,
    p.email::text,
    r.amount,
    r.payment_method,
    r.sender_reference,
    r.receipt_path,
    r.status,
    r.admin_note,
    r.created_at,
    r.reviewed_at
  FROM public.wallet_topup_requests r
  LEFT JOIN public.profiles p ON p.id = r.user_id
  WHERE p_status IS NULL OR p_status = 'all' OR r.status = p_status
  ORDER BY r.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.wallet_admin_list_topup_requests(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_admin_list_topup_requests(text) TO authenticated;

COMMIT;
