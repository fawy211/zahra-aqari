BEGIN;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('wallet-receipts', 'wallet-receipts', false, 5242880, ARRAY['image/jpeg','image/png','image/webp','application/pdf'])
ON CONFLICT (id) DO UPDATE SET
  public = false,
  file_size_limit = 5242880,
  allowed_mime_types = ARRAY['image/jpeg','image/png','image/webp','application/pdf'];

DROP POLICY IF EXISTS wallet_receipts_insert_own ON storage.objects;
CREATE POLICY wallet_receipts_insert_own ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'wallet-receipts'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

DROP POLICY IF EXISTS wallet_receipts_select_own_or_admin ON storage.objects;
CREATE POLICY wallet_receipts_select_own_or_admin ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'wallet-receipts'
  AND (
    (storage.foldername(name))[1] = auth.uid()::text
    OR public.wallet_is_admin()
  )
);

DROP POLICY IF EXISTS wallet_receipts_update_own ON storage.objects;
CREATE POLICY wallet_receipts_update_own ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'wallet-receipts'
  AND (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'wallet-receipts'
  AND (storage.foldername(name))[1] = auth.uid()::text
);

CREATE OR REPLACE FUNCTION public.wallet_attach_topup_receipt(
  p_request_id uuid,
  p_receipt_path text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_request public.wallet_topup_requests%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً' USING ERRCODE = '42501';
  END IF;
  IF p_receipt_path IS NULL OR length(p_receipt_path) > 500
     OR split_part(p_receipt_path, '/', 1) <> v_uid::text
     OR split_part(p_receipt_path, '/', 2) <> p_request_id::text
     OR position('..' in p_receipt_path) > 0 THEN
    RAISE EXCEPTION 'مسار الإيصال غير صالح' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_request
  FROM public.wallet_topup_requests
  WHERE id = p_request_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'طلب الشحن غير موجود أو تمت مراجعته' USING ERRCODE = '55000';
  END IF;

  UPDATE public.wallet_topup_requests
  SET receipt_path = p_receipt_path
  WHERE id = p_request_id;
END;
$$;

REVOKE ALL ON FUNCTION public.wallet_attach_topup_receipt(uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.wallet_attach_topup_receipt(uuid,text) TO authenticated;

COMMIT;
