-- Seed the first pharmacy partner (Yor Pharmacy, Kingston) and enable the
-- prescription-upload flow so the customer Upload Prescription wizard works
-- end-to-end. Controlled/cold-chain, payments and delivery-dispatch flags stay
-- OFF — this enables review + quote, not dispensing of restricted meds.
--
-- Owner = an existing admin user (partner model: an owner account wears a
-- pharmacy hat; see project_pharmacy_module). Idempotent on business_name.

INSERT INTO public.pharmacies (
  owner_id, business_name, pharmacy_reg_no, contact_name, contact_phone,
  contact_email, address, latitude, longitude,
  accepting_orders, delivery_operational, supports_insurance, supports_nhf,
  response_target_mins, verification_status, is_active
)
SELECT
  '3efc2c8f-397f-4253-be09-607b6ca9d4bf', 'Yor Pharmacy', 'YOR-PH-0001',
  'Yor Pharmacy', '876-000-0000', 'care@yorpharmacy.com',
  'Kingston, Jamaica', 18.0179, -76.8099,
  true, true, true, true, 45, 'approved', true
WHERE NOT EXISTS (
  SELECT 1 FROM public.pharmacies WHERE business_name = 'Yor Pharmacy'
);

-- Enable just the prescription upload + review flow.
UPDATE public.app_config SET value='true'
 WHERE key IN ('pharmacy_enabled', 'pharmacy_prescription_upload_enabled');

NOTIFY pgrst, 'reload schema';
