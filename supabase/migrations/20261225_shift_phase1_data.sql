-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║ PHARMACIST SHIFT CONTROL — PHASE 1: DATA LAYER                            ║
-- ║ Additive & reversible. Nothing is gated yet; per-pharmacy flag OFF.       ║
-- ║ Rollback: 20261225_shift_phase1_data_rollback.sql                        ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

-- ── 0. Server-only HMAC key for registration-number matching (Vault) ─────────
-- The key never leaves the DB and is never shipped in the app. Created once.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM vault.secrets WHERE name = 'pharmacist_reg_hmac_key') THEN
    PERFORM vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'pharmacist_reg_hmac_key',
      'HMAC-SHA256 key for pharmacist registration-number matching (shift control)');
  END IF;
END $$;

-- Private schema: helpers no app role may call directly.
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM public;

-- Canonical HMAC of a registration number (case/space-insensitive).
CREATE OR REPLACE FUNCTION private.reg_hash(p_reg text)
 RETURNS bytea LANGUAGE sql STABLE SECURITY DEFINER
 SET search_path = private, extensions, vault, public
AS $$
  SELECT extensions.hmac(
    upper(regexp_replace(coalesce(p_reg, ''), '\s', '', 'g')),
    (SELECT decrypted_secret FROM vault.decrypted_secrets
       WHERE name = 'pharmacist_reg_hmac_key' LIMIT 1),
    'sha256');
$$;
REVOKE ALL ON FUNCTION private.reg_hash(text) FROM public, anon, authenticated;

-- ── 1. pharmacies: per-pharmacy staged-rollout flag ──────────────────────────
ALTER TABLE public.pharmacies
  ADD COLUMN IF NOT EXISTS shift_enforcement_enabled boolean NOT NULL DEFAULT false;

-- ── 2. pharmacy_staff: assignment lifecycle (keep is_active untouched) ────────
ALTER TABLE public.pharmacy_staff ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'active';
ALTER TABLE public.pharmacy_staff ADD COLUMN IF NOT EXISTS starts_on date;
ALTER TABLE public.pharmacy_staff ADD COLUMN IF NOT EXISTS ends_on date;
DO $$ BEGIN
  ALTER TABLE public.pharmacy_staff
    ADD CONSTRAINT pharmacy_staff_status_check CHECK (status IN ('active','suspended','ended'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
-- keep status in step with the legacy is_active for existing rows
UPDATE public.pharmacy_staff SET status = CASE WHEN is_active THEN 'active' ELSE 'ended' END
 WHERE status = 'active' AND is_active IS NOT NULL AND is_active = false;

-- ── 3. pharmacist_credentials: hashed reg no + id_type + review_method + name ─
ALTER TABLE public.pharmacist_credentials ADD COLUMN IF NOT EXISTS registration_number_hash bytea;
ALTER TABLE public.pharmacist_credentials ADD COLUMN IF NOT EXISTS registration_last4 text;
ALTER TABLE public.pharmacist_credentials ADD COLUMN IF NOT EXISTS id_type text;
ALTER TABLE public.pharmacist_credentials ADD COLUMN IF NOT EXISTS review_method text;
ALTER TABLE public.pharmacist_credentials ADD COLUMN IF NOT EXISTS full_name text;

-- allow 'suspended' (keeps every existing status value)
ALTER TABLE public.pharmacist_credentials DROP CONSTRAINT IF EXISTS pharmacist_credentials_verification_status_check;
ALTER TABLE public.pharmacist_credentials ADD CONSTRAINT pharmacist_credentials_verification_status_check
  CHECK (verification_status IN ('pending','in_review','approved','rejected','expired','suspended','revoked'));

-- backfill hash / last4 / name from the existing plaintext registration_no
UPDATE public.pharmacist_credentials c
   SET registration_number_hash = private.reg_hash(c.registration_no),
       registration_last4 = right(regexp_replace(c.registration_no, '\s', '', 'g'), 4),
       full_name = COALESCE(c.full_name, (SELECT u.name FROM public.users u WHERE u.id = c.user_id))
 WHERE c.registration_no IS NOT NULL
   AND c.registration_number_hash IS NULL;

-- one approved holder per registration number (blocks two people sharing a reg)
CREATE UNIQUE INDEX IF NOT EXISTS pharmacist_cred_reg_hash_approved_uq
  ON public.pharmacist_credentials (registration_number_hash)
  WHERE verification_status = 'approved' AND registration_number_hash IS NOT NULL;

-- ── 4. pharmacist_pins (no app role may read) ────────────────────────────────
CREATE TABLE IF NOT EXISTS public.pharmacist_pins (
  user_id       uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  pin_hash      text NOT NULL,
  failed_count  int  NOT NULL DEFAULT 0,
  locked_until  timestamptz,
  changed_at    timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.pharmacist_pins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pharmacist_pins FROM anon, authenticated;
-- no policies defined → unreachable except by SECURITY DEFINER functions (owner)

-- ── 5. pharmacist_shifts ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.pharmacist_shifts (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacist_user_id uuid NOT NULL REFERENCES auth.users(id),
  pharmacy_id        uuid NOT NULL REFERENCES public.pharmacies(id),
  credential_id      uuid REFERENCES public.pharmacist_credentials(id),
  started_at         timestamptz NOT NULL DEFAULT now(),
  expires_at         timestamptz NOT NULL,
  ended_at           timestamptz,
  end_reason         text CHECK (end_reason IN ('self','manager','timeout','suspended','registration_expired')),
  ended_by           uuid,
  entry_method       text NOT NULL DEFAULT 'scan' CHECK (entry_method IN ('scan','manual')),
  device_id          text,
  statement_version  text,
  confirmed_at       timestamptz,
  request_key        text,
  created_at         timestamptz NOT NULL DEFAULT now()
);
-- one open shift per pharmacist; idempotent start per request key
CREATE UNIQUE INDEX IF NOT EXISTS pharmacist_shifts_one_open_uq
  ON public.pharmacist_shifts (pharmacist_user_id) WHERE ended_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS pharmacist_shifts_request_key_uq
  ON public.pharmacist_shifts (pharmacist_user_id, request_key) WHERE request_key IS NOT NULL;
CREATE INDEX IF NOT EXISTS pharmacist_shifts_pharmacy_open_idx
  ON public.pharmacist_shifts (pharmacy_id) WHERE ended_at IS NULL;

ALTER TABLE public.pharmacist_shifts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pharmacist_shifts FROM anon, authenticated;
GRANT SELECT ON public.pharmacist_shifts TO authenticated;
-- pharmacist reads own shifts
CREATE POLICY pharmacist_shifts_own_read ON public.pharmacist_shifts
  FOR SELECT TO authenticated USING (pharmacist_user_id = auth.uid());
-- owner / manager reads shifts at their pharmacy
CREATE POLICY pharmacist_shifts_mgr_read ON public.pharmacist_shifts
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.pharmacies p
              WHERE p.id = pharmacist_shifts.pharmacy_id AND p.owner_id = auth.uid())
    OR EXISTS (SELECT 1 FROM public.pharmacy_staff s
              WHERE s.pharmacy_id = pharmacist_shifts.pharmacy_id AND s.user_id = auth.uid()
                AND s.is_active AND s.role IN ('owner','manager')));
-- admin reads all
CREATE POLICY pharmacist_shifts_admin_read ON public.pharmacist_shifts
  FOR SELECT TO authenticated USING (public.is_admin());
-- NO insert/update/delete policies → all writes go through SECURITY DEFINER RPCs

-- ── 6. shift_verification_attempts (append-only log) ─────────────────────────
CREATE TABLE IF NOT EXISTS public.shift_verification_attempts (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid,
  pharmacy_id uuid,
  result      text NOT NULL,
  reason_code text,
  device_id   text,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS shift_attempts_user_idx
  ON public.shift_verification_attempts (user_id, created_at DESC);
ALTER TABLE public.shift_verification_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.shift_verification_attempts FROM anon, authenticated;
GRANT SELECT ON public.shift_verification_attempts TO authenticated;
CREATE POLICY shift_attempts_own_read ON public.shift_verification_attempts
  FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY shift_attempts_mgr_read ON public.shift_verification_attempts
  FOR SELECT TO authenticated USING (
    pharmacy_id IS NOT NULL AND (
      EXISTS (SELECT 1 FROM public.pharmacies p
                WHERE p.id = shift_verification_attempts.pharmacy_id AND p.owner_id = auth.uid())
      OR EXISTS (SELECT 1 FROM public.pharmacy_staff s
                WHERE s.pharmacy_id = shift_verification_attempts.pharmacy_id AND s.user_id = auth.uid()
                  AND s.is_active AND s.role IN ('owner','manager'))));
CREATE POLICY shift_attempts_admin_read ON public.shift_verification_attempts
  FOR SELECT TO authenticated USING (public.is_admin());

NOTIFY pgrst, 'reload schema';
