BEGIN;

-- Seed the currently available Vodafone Cash wallet.
-- Idempotent: re-running this migration will not create duplicate entries.
INSERT INTO public.wallet_payment_methods
  (method, display_name, account_name, account_number, instructions, enabled, sort_order)
SELECT
  'mobile_wallet',
  'فودافون كاش',
  NULL,
  '01001289572',
  'حوّل المبلغ إلى رقم فودافون كاش الموضح، ثم أرفق صورة إيصال التحويل عند إرسال طلب الشحن. تتم إضافة الرصيد بعد مراجعة الإدارة واعتماد الطلب.',
  true,
  1
WHERE NOT EXISTS (
  SELECT 1
  FROM public.wallet_payment_methods
  WHERE method = 'mobile_wallet'
    AND account_number = '01001289572'
);

COMMIT;
