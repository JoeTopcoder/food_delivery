-- ROLLBACK for Phase 1 (shift control data layer). Drops only what Phase 1 added.
-- Safe while the feature flag is OFF and no shifts exist in use.
DROP TABLE IF EXISTS public.shift_verification_attempts;
DROP TABLE IF EXISTS public.pharmacist_shifts;
DROP TABLE IF EXISTS public.pharmacist_pins;

DROP INDEX IF EXISTS public.pharmacist_cred_reg_hash_approved_uq;
ALTER TABLE public.pharmacist_credentials DROP COLUMN IF EXISTS registration_number_hash;
ALTER TABLE public.pharmacist_credentials DROP COLUMN IF EXISTS registration_last4;
ALTER TABLE public.pharmacist_credentials DROP COLUMN IF EXISTS id_type;
ALTER TABLE public.pharmacist_credentials DROP COLUMN IF EXISTS review_method;
ALTER TABLE public.pharmacist_credentials DROP COLUMN IF EXISTS full_name;
-- restore prior status check (without 'suspended')
ALTER TABLE public.pharmacist_credentials DROP CONSTRAINT IF EXISTS pharmacist_credentials_verification_status_check;
ALTER TABLE public.pharmacist_credentials ADD CONSTRAINT pharmacist_credentials_verification_status_check
  CHECK (verification_status IN ('pending','in_review','approved','rejected','expired','revoked'));

ALTER TABLE public.pharmacy_staff DROP CONSTRAINT IF EXISTS pharmacy_staff_status_check;
ALTER TABLE public.pharmacy_staff DROP COLUMN IF EXISTS status;
ALTER TABLE public.pharmacy_staff DROP COLUMN IF EXISTS starts_on;
ALTER TABLE public.pharmacy_staff DROP COLUMN IF EXISTS ends_on;

ALTER TABLE public.pharmacies DROP COLUMN IF EXISTS shift_enforcement_enabled;

DROP FUNCTION IF EXISTS private.reg_hash(text);
-- (private schema + vault secret intentionally left in place; harmless if unused)
NOTIFY pgrst, 'reload schema';
