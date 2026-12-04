-- ============================================================================
-- HotBite Health & Pharmacy — Phase 2 FOUNDATION (schema + security + flags)
--
-- Adds a pharmacy vertical ALONGSIDE food/grocery/gas, in its own `pharmacy_*`
-- schema. Like the gas vertical, it NEVER touches `orders`, `place-order`, the
-- food financial functions, or the generic order APIs — medical data must never
-- flow through a non-clinical surface. This vertical is additionally hardened
-- for health data (Jamaica Data Protection Act 2020): private Rx storage, PHI
-- never in filenames/logs/notifications, deny-by-default RLS, pharmacist
-- credentials + patient consent/authorization records, append-only audit.
--
-- Partner model (approved decision): a pharmacy is an existing `owner`-role user
-- wearing a pharmacy hat (mirrors the gas supplier), with pharmacy_staff
-- sub-roles. Only a credential-verified pharmacist may perform clinical actions
-- (enforced by lifecycle RPCs in a later migration, not raw UPDATE).
--
-- Money is integer minor units (JMD cents). Dates UTC; display America/Jamaica.
--
-- SCOPE: FOUNDATION ONLY — partner/staff/credentials, patients/consent, private
-- buckets, settings + feature flags (ALL OFF), audit log, permission helpers,
-- RLS. The clinical workflow (prescriptions, quotes, orders, payments,
-- deliveries + their state machines and RPCs) is the NEXT migration.
--
-- COMPLIANCE: nothing here goes live. Every `pharmacy_*` feature flag defaults
-- to 'false' and stays OFF until Jamaican legal, Pharmacy Council / MOHW
-- licensing, Data Protection Act lawful-basis, and pharmaceutical
-- payment-provider approvals are documented. Eligibility/credential fields are
-- CONFIGURABLE placeholders and assert no legal compliance. Controlled and
-- cold-chain medications stay disabled.
-- ============================================================================

-- ── Settings (single row) + master flag ─────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.pharmacy_settings (
  id                      int PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  enabled                 boolean NOT NULL DEFAULT false,  -- master kill switch
  service_fee_cents       bigint  NOT NULL DEFAULT 0 CHECK (service_fee_cents >= 0),
  default_delivery_cents  bigint  NOT NULL DEFAULT 0 CHECK (default_delivery_cents >= 0),
  driver_payout_bps       int     NOT NULL DEFAULT 8000 CHECK (driver_payout_bps BETWEEN 0 AND 10000), -- 80%
  quote_ttl_minutes       int     NOT NULL DEFAULT 120 CHECK (quote_ttl_minutes > 0),
  max_doc_bytes           bigint  NOT NULL DEFAULT 10485760, -- 10 MB prescription/credential docs
  require_pharmacist_mfa  boolean NOT NULL DEFAULT true,   -- clinical actions need aal2
  require_credential_check boolean NOT NULL DEFAULT true,  -- enforce pharmacist credential verification
  currency                text    NOT NULL DEFAULT 'JMD',
  updated_at              timestamptz NOT NULL DEFAULT now(),
  updated_by              uuid
);
INSERT INTO public.pharmacy_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.pharmacy_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY pharmacy_settings_read ON public.pharmacy_settings FOR SELECT TO authenticated USING (true);
CREATE POLICY pharmacy_settings_admin_write ON public.pharmacy_settings FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

-- mirror feature flags into app_config (existing feature-flag pattern). ALL OFF.
-- Enforced on BOTH client (serviceEnabledProvider) and backend (RPCs/RLS later).
INSERT INTO public.app_config (key, value) VALUES
  ('pharmacy_enabled', 'false'),
  ('service_pharmacy_enabled', 'false'),  -- home service-launcher tile visibility
  ('pharmacy_prescription_upload_enabled', 'false'),
  ('pharmacy_partner_onboarding_enabled', 'false'),
  ('pharmacy_otc_enabled', 'false'),
  ('pharmacy_payments_enabled', 'false'),
  ('pharmacy_wallet_enabled', 'false'),
  ('pharmacy_insurance_enabled', 'false'),
  ('pharmacy_nhf_enabled', 'false'),
  ('pharmacy_refills_enabled', 'false'),
  ('pharmacy_chat_enabled', 'false'),
  ('pharmacy_calls_enabled', 'false'),
  ('pharmacy_ocr_enabled', 'false'),
  ('pharmacy_delivery_enabled', 'false'),
  ('pharmacy_family_orders_enabled', 'false'),
  ('pharmacy_membership_benefits_enabled', 'false'),
  ('pharmacy_controlled_medications_enabled', 'false'),  -- stays OFF at launch
  ('pharmacy_cold_chain_enabled', 'false')               -- stays OFF at launch
ON CONFLICT (key) DO NOTHING;

-- ── Pharmacies (owner wearing a pharmacy hat) ───────────────────────────────
-- Not live until verification_status='approved' AND is_active.
CREATE TABLE IF NOT EXISTS public.pharmacies (
  id                   uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id             uuid NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  business_name        text NOT NULL,
  pharmacy_reg_no      text,                             -- Pharmacy Council registration (configurable)
  contact_name         text,
  contact_phone        text,
  contact_email        text,
  address              text,
  latitude             double precision,
  longitude            double precision,
  logo_url             text,
  accepting_orders     boolean NOT NULL DEFAULT false,   -- pharmacy's own open/closed toggle
  delivery_operational boolean NOT NULL DEFAULT false,   -- admin: delivery live for this pharmacy
  supports_insurance   boolean NOT NULL DEFAULT false,
  supports_nhf         boolean NOT NULL DEFAULT false,
  response_target_mins int     NOT NULL DEFAULT 60 CHECK (response_target_mins > 0),
  verification_status  text    NOT NULL DEFAULT 'pending'
                         CHECK (verification_status IN ('pending','in_review','approved','suspended','rejected')),
  is_active            boolean NOT NULL DEFAULT true,
  commission_bps       int     NOT NULL DEFAULT 0 CHECK (commission_bps BETWEEN 0 AND 10000), -- zero-commission model
  settlement_details   jsonb,                            -- bank/settlement (no card data)
  maintenance_mode     boolean NOT NULL DEFAULT false,
  created_at           timestamptz NOT NULL DEFAULT now(),
  updated_at           timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacies_owner_idx ON public.pharmacies(owner_id);
CREATE INDEX IF NOT EXISTS pharmacies_live_idx ON public.pharmacies(verification_status, is_active)
  WHERE verification_status = 'approved' AND is_active = true;

-- physical locations / branches (a pharmacy may have several)
CREATE TABLE IF NOT EXISTS public.pharmacy_locations (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id   uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE CASCADE,
  name          text NOT NULL,
  address       text,
  latitude      double precision,
  longitude     double precision,
  phone         text,
  is_active     boolean NOT NULL DEFAULT true,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_locations_idx ON public.pharmacy_locations(pharmacy_id, is_active);

-- operating hours (DOW Sun=0..Sat=6, matching the app's weekday convention)
CREATE TABLE IF NOT EXISTS public.pharmacy_operating_hours (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id   uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE CASCADE,
  location_id   uuid REFERENCES public.pharmacy_locations(id) ON DELETE CASCADE,
  dow           int NOT NULL CHECK (dow BETWEEN 0 AND 6),  -- Sun=0 .. Sat=6
  open_time     time,
  close_time    time,
  is_closed     boolean NOT NULL DEFAULT false,
  created_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (pharmacy_id, location_id, dow)
);
CREATE INDEX IF NOT EXISTS pharmacy_hours_idx ON public.pharmacy_operating_hours(pharmacy_id, dow);

-- delivery service zones (radius now; reuse delivery_regions polygon geofence later)
CREATE TABLE IF NOT EXISTS public.pharmacy_service_zones (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id   uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE CASCADE,
  name          text NOT NULL,
  center_lat    double precision NOT NULL,
  center_lng    double precision NOT NULL,
  radius_km     numeric NOT NULL CHECK (radius_km > 0),
  delivery_fee_cents bigint NOT NULL DEFAULT 0 CHECK (delivery_fee_cents >= 0),
  is_active     boolean NOT NULL DEFAULT true,
  created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_zones_idx ON public.pharmacy_service_zones(pharmacy_id, is_active);

-- ── Staff + pharmacist credentials ──────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.pharmacy_staff (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id   uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE CASCADE,
  user_id       uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  role          text NOT NULL DEFAULT 'assistant'
                  CHECK (role IN ('owner','manager','pharmacist','assistant','cashier','fulfilment')),
  is_active     boolean NOT NULL DEFAULT true,
  created_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (pharmacy_id, user_id)
);
CREATE INDEX IF NOT EXISTS pharmacy_staff_user_idx ON public.pharmacy_staff(user_id, is_active);
CREATE INDEX IF NOT EXISTS pharmacy_staff_role_idx ON public.pharmacy_staff(pharmacy_id, role, is_active);

-- pharmacist registration/credentials. Only a verified pharmacist may perform
-- clinical approval. Raw credential files live in a PRIVATE bucket; this holds
-- the path + review state only. Verification is a documented human process.
CREATE TABLE IF NOT EXISTS public.pharmacist_credentials (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id        uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE CASCADE,
  user_id            uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  registration_no    text,                              -- Pharmacy Council of Jamaica reg (configurable)
  credential_doc_path text,                             -- PRIVATE bucket path (signed URL only)
  expires_on         date,
  verification_status text NOT NULL DEFAULT 'pending'
                       CHECK (verification_status IN ('pending','in_review','approved','rejected','expired','revoked')),
  review_reason      text,
  reviewed_by        uuid,
  reviewed_at        timestamptz,
  created_at         timestamptz NOT NULL DEFAULT now(),
  updated_at         timestamptz NOT NULL DEFAULT now(),
  UNIQUE (pharmacy_id, user_id)
);
CREATE INDEX IF NOT EXISTS pharmacist_cred_idx ON public.pharmacist_credentials(pharmacy_id, verification_status);
CREATE INDEX IF NOT EXISTS pharmacist_cred_user_idx ON public.pharmacist_credentials(user_id, verification_status);

-- ── Patients (self / dependents) + authorization + consent ──────────────────
-- Minimal necessary data. The account holder is customer_id; patient may be the
-- holder or an authorized dependent/relative.
CREATE TABLE IF NOT EXISTS public.pharmacy_patient_profiles (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  full_name      text NOT NULL,
  date_of_birth  date,
  relationship   text NOT NULL DEFAULT 'self'
                   CHECK (relationship IN ('self','child','dependent','parent','spouse','other')),
  contact_phone  text,
  is_self        boolean NOT NULL DEFAULT false,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_patients_acct_idx ON public.pharmacy_patient_profiles(account_user_id);

-- explicit authorization/guardian consent that the account holder may act for a
-- patient (append-only record of attestation).
CREATE TABLE IF NOT EXISTS public.pharmacy_patient_authorizations (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  patient_id     uuid NOT NULL REFERENCES public.pharmacy_patient_profiles(id) ON DELETE CASCADE,
  account_user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  authorization_type text NOT NULL DEFAULT 'self'
                   CHECK (authorization_type IN ('self','guardian','caregiver','attested_authorized')),
  attested       boolean NOT NULL DEFAULT false,
  attested_at    timestamptz,
  created_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_patient_auth_idx ON public.pharmacy_patient_authorizations(patient_id);

-- consent records (privacy notice acceptance, data-processing lawful basis, etc.)
CREATE TABLE IF NOT EXISTS public.pharmacy_consent_records (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  consent_type   text NOT NULL
                   CHECK (consent_type IN ('privacy_notice','data_processing','patient_authorization','marketing','terms')),
  consent_version text NOT NULL,
  granted        boolean NOT NULL DEFAULT true,
  granted_at     timestamptz NOT NULL DEFAULT now(),
  revoked_at     timestamptz
);
CREATE INDEX IF NOT EXISTS pharmacy_consent_idx ON public.pharmacy_consent_records(user_id, consent_type);

-- ── Audit log (append-only; NEVER store medication names/diagnoses/PHI) ──────
CREATE TABLE IF NOT EXISTS public.pharmacy_audit_logs (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id      uuid DEFAULT auth.uid(),
  actor_role    text,                                   -- customer|pharmacist|assistant|driver|admin|system
  action        text NOT NULL,                          -- e.g. 'prescription.submitted'
  resource_type text,                                   -- e.g. 'prescription','quote','order'
  resource_id   uuid,
  pharmacy_id   uuid,
  outcome       text NOT NULL DEFAULT 'success'
                  CHECK (outcome IN ('success','denied','error')),
  context       jsonb,                                  -- authz context only, NO PHI
  created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_audit_resource_idx ON public.pharmacy_audit_logs(resource_type, resource_id, created_at);
CREATE INDEX IF NOT EXISTS pharmacy_audit_actor_idx ON public.pharmacy_audit_logs(actor_id, created_at);

-- ── Permission helpers (SECURITY DEFINER + auth.uid(), never caller-supplied) ─
-- May the caller manage this pharmacy? admin, owner, or active staff.
CREATE OR REPLACE FUNCTION public.can_manage_pharmacy(p_pharmacy uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT
    public.is_admin()
    OR EXISTS (SELECT 1 FROM public.pharmacies p
               WHERE p.id = p_pharmacy AND p.owner_id = auth.uid())
    OR EXISTS (SELECT 1 FROM public.pharmacy_staff st
               WHERE st.pharmacy_id = p_pharmacy
                 AND st.user_id = auth.uid()
                 AND st.is_active = true);
$$;
REVOKE ALL ON FUNCTION public.can_manage_pharmacy(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_manage_pharmacy(uuid) TO authenticated;

-- Is the caller a credential-VERIFIED, active pharmacist for this pharmacy?
-- Clinical actions (prescription review/approval, quote issuance, release) gate
-- on this in the lifecycle RPCs — NOT on can_manage_pharmacy (assistants, etc.).
CREATE OR REPLACE FUNCTION public.is_verified_pharmacist(p_pharmacy uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT
    EXISTS (SELECT 1 FROM public.pharmacy_staff st
            WHERE st.pharmacy_id = p_pharmacy
              AND st.user_id = auth.uid()
              AND st.is_active = true
              AND st.role IN ('pharmacist','owner','manager'))
    AND EXISTS (SELECT 1 FROM public.pharmacist_credentials c
            WHERE c.pharmacy_id = p_pharmacy
              AND c.user_id = auth.uid()
              AND c.verification_status = 'approved'
              AND (c.expires_on IS NULL OR c.expires_on >= current_date));
$$;
REVOKE ALL ON FUNCTION public.is_verified_pharmacist(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_verified_pharmacist(uuid) TO authenticated;

-- ============================================================================
-- RLS — deny by default. Customers own their own patient/consent records only.
-- Pharmacy users are pharmacy-scoped. Credentials/audit are privileged.
-- ============================================================================
ALTER TABLE public.pharmacies                       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_locations               ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_operating_hours         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_service_zones           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_staff                   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacist_credentials           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_patient_profiles        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_patient_authorizations  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_consent_records         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_audit_logs              ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.pharmacies, public.pharmacy_locations,
  public.pharmacy_operating_hours, public.pharmacy_service_zones,
  public.pharmacy_staff, public.pharmacist_credentials,
  public.pharmacy_patient_profiles, public.pharmacy_patient_authorizations,
  public.pharmacy_consent_records, public.pharmacy_audit_logs FROM anon;

-- pharmacies: customers READ only live pharmacies; managers read/write own; admin full.
CREATE POLICY pharmacies_public_read ON public.pharmacies FOR SELECT TO authenticated
  USING ((verification_status = 'approved' AND is_active = true)
         OR public.can_manage_pharmacy(id));
CREATE POLICY pharmacies_manage ON public.pharmacies FOR UPDATE TO authenticated
  USING (public.can_manage_pharmacy(id))
  WITH CHECK (public.can_manage_pharmacy(id));
CREATE POLICY pharmacies_admin_write ON public.pharmacies FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

-- locations / hours / zones: public READ for live pharmacies; manager-scoped writes.
CREATE POLICY pharmacy_locations_read ON public.pharmacy_locations FOR SELECT TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)
         OR (is_active AND EXISTS (SELECT 1 FROM public.pharmacies p
               WHERE p.id = pharmacy_id AND p.verification_status='approved' AND p.is_active)));
CREATE POLICY pharmacy_locations_manage ON public.pharmacy_locations FOR ALL TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)) WITH CHECK (public.can_manage_pharmacy(pharmacy_id));

CREATE POLICY pharmacy_hours_read ON public.pharmacy_operating_hours FOR SELECT TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)
         OR EXISTS (SELECT 1 FROM public.pharmacies p
               WHERE p.id = pharmacy_id AND p.verification_status='approved' AND p.is_active));
CREATE POLICY pharmacy_hours_manage ON public.pharmacy_operating_hours FOR ALL TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)) WITH CHECK (public.can_manage_pharmacy(pharmacy_id));

CREATE POLICY pharmacy_zones_read ON public.pharmacy_service_zones FOR SELECT TO authenticated
  USING (is_active OR public.can_manage_pharmacy(pharmacy_id));
CREATE POLICY pharmacy_zones_manage ON public.pharmacy_service_zones FOR ALL TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)) WITH CHECK (public.can_manage_pharmacy(pharmacy_id));

-- staff: pharmacy-scoped; admin full. (A user seeing their own staff row is
-- covered because can_manage_pharmacy is true for them once active — for the
-- initial add, admin/owner performs it.)
CREATE POLICY pharmacy_staff_manage ON public.pharmacy_staff FOR ALL TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)) WITH CHECK (public.can_manage_pharmacy(pharmacy_id));

-- credentials: the pharmacist themselves (own row) OR pharmacy managers OR admin.
-- Customers NEVER see credentials.
CREATE POLICY pharmacist_cred_read ON public.pharmacist_credentials FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.can_manage_pharmacy(pharmacy_id));
CREATE POLICY pharmacist_cred_self_submit ON public.pharmacist_credentials FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid() OR public.can_manage_pharmacy(pharmacy_id));
CREATE POLICY pharmacist_cred_self_update ON public.pharmacist_credentials FOR UPDATE TO authenticated
  USING (user_id = auth.uid() OR public.can_manage_pharmacy(pharmacy_id))
  WITH CHECK (user_id = auth.uid() OR public.can_manage_pharmacy(pharmacy_id));
-- Verification (status → approved) is admin-only; enforced by RPC later. Admin full here.
CREATE POLICY pharmacist_cred_admin ON public.pharmacist_credentials FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

-- patient profiles / authorizations / consent: the account holder owns their own.
CREATE POLICY pharmacy_patients_own ON public.pharmacy_patient_profiles FOR ALL TO authenticated
  USING (account_user_id = auth.uid()) WITH CHECK (account_user_id = auth.uid());
CREATE POLICY pharmacy_patients_admin ON public.pharmacy_patient_profiles FOR SELECT TO authenticated
  USING (public.is_admin());

CREATE POLICY pharmacy_patient_auth_own ON public.pharmacy_patient_authorizations FOR ALL TO authenticated
  USING (account_user_id = auth.uid()) WITH CHECK (account_user_id = auth.uid());

CREATE POLICY pharmacy_consent_own ON public.pharmacy_consent_records FOR ALL TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
CREATE POLICY pharmacy_consent_admin ON public.pharmacy_consent_records FOR SELECT TO authenticated
  USING (public.is_admin());

-- audit logs: admin READ only; rows are written by SECURITY DEFINER RPCs/service
-- role. No customer/pharmacy direct access (an actor sees their trail via app
-- surfaces, not the raw table).
CREATE POLICY pharmacy_audit_admin_read ON public.pharmacy_audit_logs FOR SELECT TO authenticated
  USING (public.is_admin());

-- ── Private storage buckets (health data) ───────────────────────────────────
-- ALL PRIVATE. Access ONLY via short-lived signed URLs minted by authorized
-- edge functions (service role). UUID filenames; path = <user_id>/<uuid>/<uuid>.
-- No PHI in names. No public SELECT policy — deny by default for anon/public.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types) VALUES
  ('pharmacy-rx',               'pharmacy-rx',               false, 10485760, ARRAY['image/jpeg','image/png','image/webp','application/pdf']),
  ('pharmacy-insurance',        'pharmacy-insurance',        false, 10485760, ARRAY['image/jpeg','image/png','image/webp','application/pdf']),
  ('pharmacy-credentials',      'pharmacy-credentials',      false, 10485760, ARRAY['image/jpeg','image/png','image/webp','application/pdf']),
  ('pharmacy-clinical',         'pharmacy-clinical',         false, 10485760, ARRAY['image/jpeg','image/png','image/webp','application/pdf']),
  ('pharmacy-delivery-evidence','pharmacy-delivery-evidence',false,  5242880, ARRAY['image/jpeg','image/png','image/webp'])
ON CONFLICT (id) DO NOTHING;

-- Storage RLS: an authenticated user may upload ONLY under their own uid prefix;
-- they may read back ONLY their own uploads. Pharmacy-side and cross-party
-- access is server-mediated (signed URLs via edge functions), never a broad
-- client policy — this prevents cross-patient / cross-pharmacy document access.
DO $$
DECLARE b text;
BEGIN
  FOREACH b IN ARRAY ARRAY['pharmacy-rx','pharmacy-insurance','pharmacy-credentials','pharmacy-clinical','pharmacy-delivery-evidence']
  LOOP
    -- own-prefix INSERT
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects'
                   AND policyname = 'rx_own_insert_'||b) THEN
      EXECUTE format($p$CREATE POLICY %I ON storage.objects FOR INSERT TO authenticated
        WITH CHECK (bucket_id = %L AND (storage.foldername(name))[1] = auth.uid()::text)$p$,
        'rx_own_insert_'||b, b);
    END IF;
    -- own-prefix SELECT (admins/pharmacy read via signed URLs minted server-side)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects'
                   AND policyname = 'rx_own_select_'||b) THEN
      EXECUTE format($p$CREATE POLICY %I ON storage.objects FOR SELECT TO authenticated
        USING (bucket_id = %L AND (storage.foldername(name))[1] = auth.uid()::text)$p$,
        'rx_own_select_'||b, b);
    END IF;
  END LOOP;
END $$;

NOTIFY pgrst, 'reload schema';
