-- ============================================================================
-- HotBite Rides — Phase 1 (2/4): driver compliance + shared availability.
-- Separates RIDE approval from delivery approval. A driver may go online for
-- rides only when every required document is approved AND in date (enforced by
-- server functions in later phases; this phase is schema only). Additive.
-- ============================================================================

-- ── Taxi driver profile (ride approval, separate from delivery) ─────────────
CREATE TABLE IF NOT EXISTS public.taxi_driver_profiles (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id          uuid NOT NULL REFERENCES public.drivers(id) ON DELETE CASCADE,
  ride_approval_status text NOT NULL DEFAULT 'pending'
                       CHECK (ride_approval_status IN ('pending','approved','suspended','rejected')),
  allowed_ride_types text[] NOT NULL DEFAULT ARRAY['city']::text[],
  allowed_areas      text[] NOT NULL DEFAULT ARRAY['kingston']::text[],
  vehicle_class      text NOT NULL DEFAULT 'standard',
  approved_by        uuid REFERENCES public.users(id),   -- admin; never self
  approved_at        timestamptz,
  suspended_reason   text,
  references_ok      boolean NOT NULL DEFAULT false,
  police_record_ok   boolean NOT NULL DEFAULT false,
  created_at         timestamptz NOT NULL DEFAULT now(),
  updated_at         timestamptz NOT NULL DEFAULT now(),
  UNIQUE (driver_id)
);

-- ── Vehicles (red-plate PPV units) ──────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.vehicles (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id     uuid NOT NULL REFERENCES public.drivers(id) ON DELETE CASCADE,
  plate         text NOT NULL,
  make          text,
  model         text,
  colour        text,
  seats         integer CHECK (seats IS NULL OR seats > 0),
  vehicle_class text NOT NULL DEFAULT 'standard',
  photos        jsonb NOT NULL DEFAULT '[]'::jsonb,  -- private storage paths
  status        text NOT NULL DEFAULT 'pending'
                  CHECK (status IN ('pending','approved','rejected','retired')),
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_vehicles_driver ON public.vehicles (driver_id);

-- ── Driver documents (PPV licence, badge, insurance, fitness, …) ────────────
-- Files live in a PRIVATE bucket; only short-lived signed URLs are ever handed
-- out (enforced in app/edge, logged). Numbers are stored encrypted.
CREATE TABLE IF NOT EXISTS public.driver_documents (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id      uuid NOT NULL REFERENCES public.drivers(id) ON DELETE CASCADE,
  doc_type       text NOT NULL
                   CHECK (doc_type IN ('ppv_road_licence','driver_badge','ppv_insurance',
                                       'vehicle_fitness','police_record','reference','id_photo','other')),
  file_path      text NOT NULL,          -- private bucket path, never a public URL
  number_encrypted text,                 -- encrypted doc number
  expiry_date    date,
  status         text NOT NULL DEFAULT 'pending'
                   CHECK (status IN ('pending','approved','rejected','expired')),
  reviewer_id    uuid REFERENCES public.users(id),
  reviewed_at    timestamptz,
  review_note    text,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_driver_docs_driver ON public.driver_documents (driver_id, doc_type);
CREATE INDEX IF NOT EXISTS idx_driver_docs_expiry ON public.driver_documents (expiry_date) WHERE status='approved';

-- ── Shift selfie checks (start-of-shift liveness vs ID) ─────────────────────
CREATE TABLE IF NOT EXISTS public.driver_shift_checks (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id   uuid NOT NULL REFERENCES public.drivers(id) ON DELETE CASCADE,
  selfie_path text NOT NULL,
  result      text NOT NULL DEFAULT 'pending'
                CHECK (result IN ('pending','passed','flagged','failed')),
  reviewer_id uuid REFERENCES public.users(id),  -- set when a human reviews a flag
  reviewed_at timestamptz,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_shift_checks_driver ON public.driver_shift_checks (driver_id, created_at DESC);

-- ── Shared driver availability (ONE row per driver, rides + deliveries) ─────
-- This is the single source of truth that stops a driver holding two jobs at
-- once across ALL verticals. The accept function locks this row.
CREATE TABLE IF NOT EXISTS public.driver_availability (
  driver_id        uuid PRIMARY KEY REFERENCES public.drivers(id) ON DELETE CASCADE,
  is_online        boolean NOT NULL DEFAULT false,
  current_job_type text CHECK (current_job_type IN ('ride','delivery','laundry','pharmacy','package')),
  current_job_id   uuid,                       -- the ride/order id currently held
  area_id          text,
  last_point       geography(Point, 4326),     -- latest position for nearby search
  last_seen        timestamptz,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  -- A driver is either free (no job) or holds exactly one job.
  CONSTRAINT one_job_at_a_time CHECK (
    (current_job_type IS NULL AND current_job_id IS NULL) OR
    (current_job_type IS NOT NULL AND current_job_id IS NOT NULL)
  )
);
-- GiST spatial index for "nearby online free drivers".
CREATE INDEX IF NOT EXISTS idx_driver_avail_geo
  ON public.driver_availability USING gist (last_point)
  WHERE is_online = true AND current_job_id IS NULL;

-- ── RLS ─────────────────────────────────────────────────────────────────────
ALTER TABLE public.taxi_driver_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vehicles            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.driver_documents    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.driver_shift_checks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.driver_availability ENABLE ROW LEVEL SECURITY;

-- Helper: the drivers.id owned by the current auth user (SECURITY DEFINER so it
-- can read drivers under RLS). Used by the own-row policies below.
CREATE OR REPLACE FUNCTION public.current_driver_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
  SELECT id FROM public.drivers WHERE user_id = auth.uid() LIMIT 1;
$$;
REVOKE EXECUTE ON FUNCTION public.current_driver_id() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.current_driver_id() TO authenticated;

DO $$ BEGIN
  CREATE POLICY taxi_profile_own ON public.taxi_driver_profiles
    FOR SELECT TO authenticated USING (driver_id = public.current_driver_id());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY vehicles_own ON public.vehicles
    FOR SELECT TO authenticated USING (driver_id = public.current_driver_id());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY vehicles_own_write ON public.vehicles
    FOR INSERT TO authenticated WITH CHECK (driver_id = public.current_driver_id());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  -- Documents: a driver may read + upload OWN docs, but status is only changed by
  -- an admin RPC. (No UPDATE policy here = no self-approval.)
  CREATE POLICY driver_docs_own ON public.driver_documents
    FOR SELECT TO authenticated USING (driver_id = public.current_driver_id());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY driver_docs_own_insert ON public.driver_documents
    FOR INSERT TO authenticated WITH CHECK (driver_id = public.current_driver_id());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY shift_checks_own ON public.driver_shift_checks
    FOR SELECT TO authenticated USING (driver_id = public.current_driver_id());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY driver_avail_own ON public.driver_availability
    FOR SELECT TO authenticated USING (driver_id = public.current_driver_id());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
-- Admin full access + all writes go through SECURITY DEFINER RPCs (later phases).

NOTIFY pgrst, 'reload schema';
