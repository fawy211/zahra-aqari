BEGIN;

-- Verification is optional and applies only to office/company accounts.
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS is_verified_company boolean NOT NULL DEFAULT false;

-- Prevent ordinary profile edits from granting or removing a verification badge.
CREATE OR REPLACE FUNCTION public.guard_organization_verification_flags()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NEW.is_verified_office IS DISTINCT FROM OLD.is_verified_office
     OR NEW.is_verified_company IS DISTINCT FROM OLD.is_verified_company THEN
    IF auth.uid() IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.admins a
      WHERE a.user_id = auth.uid()
        AND a.role IN ('super_admin', 'moderator')
    ) THEN
      RAISE EXCEPTION 'شارة التوثيق لا يمكن تعديلها إلا من إدارة زهرة'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_organization_verification_flags
  ON public.profiles;
CREATE TRIGGER guard_organization_verification_flags
BEFORE UPDATE OF is_verified_office, is_verified_company
ON public.profiles
FOR EACH ROW
EXECUTE FUNCTION public.guard_organization_verification_flags();

CREATE TABLE IF NOT EXISTS public.organization_verification_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  organization_type text NOT NULL CHECK (organization_type IN ('office', 'company')),
  organization_name text NOT NULL CHECK (length(btrim(organization_name)) BETWEEN 2 AND 180),
  registration_number text NOT NULL CHECK (length(btrim(registration_number)) BETWEEN 3 AND 100),
  contact_phone text NOT NULL CHECK (length(btrim(contact_phone)) BETWEEN 6 AND 30),
  contact_email text,
  business_field text,
  document_paths jsonb NOT NULL DEFAULT '[]'::jsonb
    CHECK (jsonb_typeof(document_paths) = 'array'),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected')),
  review_note text,
  reviewed_by uuid REFERENCES auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS organization_verification_requests_user_created_idx
  ON public.organization_verification_requests (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS organization_verification_requests_status_created_idx
  ON public.organization_verification_requests (status, created_at ASC);
CREATE UNIQUE INDEX IF NOT EXISTS organization_verification_one_pending_per_user_uidx
  ON public.organization_verification_requests (user_id)
  WHERE status = 'pending';

ALTER TABLE public.organization_verification_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.organization_verification_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.organization_verification_requests TO authenticated;

DROP POLICY IF EXISTS organization_verification_owner_select ON public.organization_verification_requests;
CREATE POLICY organization_verification_owner_select
  ON public.organization_verification_requests
  FOR SELECT TO authenticated
  USING (auth.uid() = user_id);

-- Private bucket: no public URLs. Only the owner uploads; administrators can review.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'organization-verification-documents',
  'organization-verification-documents',
  false,
  10485760,
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
  public = false,
  file_size_limit = 10485760,
  allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf'];

DROP POLICY IF EXISTS organization_verification_owner_upload ON storage.objects;
CREATE POLICY organization_verification_owner_upload
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'organization-verification-documents'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS organization_verification_owner_read ON storage.objects;
CREATE POLICY organization_verification_owner_read
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'organization-verification-documents'
    AND (
      (storage.foldername(name))[1] = auth.uid()::text
      OR EXISTS (
        SELECT 1 FROM public.admins a
        WHERE a.user_id = auth.uid()
          AND a.role IN ('super_admin', 'moderator')
      )
    )
  );

CREATE OR REPLACE FUNCTION public.organization_verification_create_request(
  p_organization_type text,
  p_organization_name text,
  p_registration_number text,
  p_contact_phone text,
  p_contact_email text DEFAULT NULL,
  p_business_field text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_account_type text;
  v_request_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً' USING ERRCODE = '28000';
  END IF;

  IF p_organization_type NOT IN ('office', 'company') THEN
    RAISE EXCEPTION 'نوع الجهة غير صالح' USING ERRCODE = '22023';
  END IF;

  SELECT p.account_type INTO v_account_type
  FROM public.profiles p
  WHERE p.id = v_user_id;

  IF v_account_type IS DISTINCT FROM p_organization_type THEN
    RAISE EXCEPTION 'التوثيق متاح لحسابات المكاتب والشركات فقط' USING ERRCODE = '42501';
  END IF;

  IF length(btrim(coalesce(p_organization_name, ''))) NOT BETWEEN 2 AND 180
     OR length(btrim(coalesce(p_registration_number, ''))) NOT BETWEEN 3 AND 100
     OR length(btrim(coalesce(p_contact_phone, ''))) NOT BETWEEN 6 AND 30 THEN
    RAISE EXCEPTION 'يرجى استكمال بيانات الجهة بشكل صحيح' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.organization_verification_requests (
    user_id, organization_type, organization_name, registration_number,
    contact_phone, contact_email, business_field
  ) VALUES (
    v_user_id, p_organization_type, btrim(p_organization_name),
    btrim(p_registration_number), btrim(p_contact_phone),
    nullif(btrim(coalesce(p_contact_email, '')), ''),
    nullif(btrim(coalesce(p_business_field, '')), '')
  )
  RETURNING id INTO v_request_id;

  RETURN v_request_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.organization_verification_attach_documents(
  p_request_id uuid,
  p_document_paths jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_path text;
  v_count integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'يجب تسجيل الدخول أولاً' USING ERRCODE = '28000';
  END IF;

  IF p_document_paths IS NULL OR jsonb_typeof(p_document_paths) <> 'array' THEN
    RAISE EXCEPTION 'قائمة المستندات غير صالحة' USING ERRCODE = '22023';
  END IF;

  v_count := jsonb_array_length(p_document_paths);
  IF v_count < 1 OR v_count > 5 THEN
    RAISE EXCEPTION 'يجب إرفاق مستند واحد إلى خمسة مستندات' USING ERRCODE = '22023';
  END IF;

  FOR v_path IN SELECT jsonb_array_elements_text(p_document_paths)
  LOOP
    IF v_path NOT LIKE v_user_id::text || '/' || p_request_id::text || '/%' THEN
      RAISE EXCEPTION 'مسار المستند غير صالح' USING ERRCODE = '42501';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM storage.objects o
      WHERE o.bucket_id = 'organization-verification-documents'
        AND o.name = v_path
    ) THEN
      RAISE EXCEPTION 'أحد المستندات المرفوعة غير موجود' USING ERRCODE = '22023';
    END IF;
  END LOOP;

  UPDATE public.organization_verification_requests
  SET document_paths = p_document_paths,
      updated_at = now()
  WHERE id = p_request_id
    AND user_id = v_user_id
    AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'طلب التوثيق غير موجود أو لم يعد قابلاً للتعديل' USING ERRCODE = 'P0002';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.organization_verification_admin_list(
  p_status text DEFAULT 'pending'
)
RETURNS TABLE (
  id uuid,
  user_id uuid,
  organization_type text,
  organization_name text,
  registration_number text,
  contact_phone text,
  contact_email text,
  business_field text,
  document_paths jsonb,
  status text,
  review_note text,
  created_at timestamptz,
  applicant_name text,
  applicant_email text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.admins a
    WHERE a.user_id = auth.uid()
      AND a.role IN ('super_admin', 'moderator')
  ) THEN
    RAISE EXCEPTION 'غير مصرح لك بمراجعة طلبات التوثيق' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT r.id, r.user_id, r.organization_type, r.organization_name,
         r.registration_number, r.contact_phone, r.contact_email,
         r.business_field, r.document_paths, r.status, r.review_note,
         r.created_at, p.name, p.email
  FROM public.organization_verification_requests r
  LEFT JOIN public.profiles p ON p.id = r.user_id
  WHERE p_status = 'all' OR r.status = p_status
  ORDER BY r.created_at ASC;
END;
$$;

CREATE OR REPLACE FUNCTION public.organization_verification_review(
  p_request_id uuid,
  p_decision text,
  p_review_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_request public.organization_verification_requests%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.admins a
    WHERE a.user_id = auth.uid()
      AND a.role IN ('super_admin', 'moderator')
  ) THEN
    RAISE EXCEPTION 'غير مصرح لك بمراجعة طلبات التوثيق' USING ERRCODE = '42501';
  END IF;

  IF p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'قرار المراجعة غير صالح' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_request
  FROM public.organization_verification_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'الطلب غير موجود أو تمت مراجعته بالفعل' USING ERRCODE = 'P0002';
  END IF;

  IF v_request.document_paths IS NULL
     OR jsonb_typeof(v_request.document_paths) <> 'array'
     OR jsonb_array_length(v_request.document_paths) < 1 THEN
    RAISE EXCEPTION 'لا يمكن اعتماد طلب دون مستندات مرفقة' USING ERRCODE = '22023';
  END IF;

  UPDATE public.organization_verification_requests
  SET status = p_decision,
      review_note = nullif(btrim(coalesce(p_review_note, '')), ''),
      reviewed_by = auth.uid(),
      reviewed_at = now(),
      updated_at = now()
  WHERE id = p_request_id;

  IF p_decision = 'approved' THEN
    UPDATE public.profiles
    SET is_verified_office = (v_request.organization_type = 'office'),
        is_verified_company = (v_request.organization_type = 'company')
    WHERE id = v_request.user_id;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.organization_verification_create_request(text, text, text, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.organization_verification_attach_documents(uuid, jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.organization_verification_admin_list(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.organization_verification_review(uuid, text, text) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.organization_verification_create_request(text, text, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.organization_verification_attach_documents(uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.organization_verification_admin_list(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.organization_verification_review(uuid, text, text) TO authenticated;

-- Public directory views expose only the boolean badge, never submitted documents.
CREATE OR REPLACE VIEW public.profiles_public
WITH (security_barrier = true)
AS
SELECT id, name, avatar_path, is_verified_office, is_verified_company
FROM public.profiles;

GRANT SELECT ON public.profiles_public TO authenticated;

-- Public badge lookup exposes only IDs of verified organizations and badge booleans.
CREATE OR REPLACE VIEW public.organization_badges_public
WITH (security_barrier = true)
AS
SELECT id, is_verified_office, is_verified_company
FROM public.profiles
WHERE is_verified_office = true OR is_verified_company = true;

GRANT SELECT ON public.organization_badges_public TO anon, authenticated;

CREATE OR REPLACE VIEW public.companies_public
WITH (security_barrier = true)
AS
SELECT c.id, c.owner_id, c.name,
       c.metadata ->> 'business_field' AS business_field,
       c.created_at,
       coalesce(p.is_verified_company, false) AS is_verified
FROM public.companies c
LEFT JOIN public.profiles p ON p.id = c.owner_id;

GRANT SELECT ON public.companies_public TO anon, authenticated;

COMMIT;
