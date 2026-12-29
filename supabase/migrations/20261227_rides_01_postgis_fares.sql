-- ============================================================================
-- HotBite Rides — Phase 1 (1/4): PostGIS, versioned fare rules, ride settings.
-- Additive + reversible. Changes NO existing table data. Everything stays gated
-- behind service_rides_enabled (currently false) + new per-area/per-type flags.
-- Money is ALWAYS integer cents. Rates are settings, never hardcoded.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS postgis;

-- ── Versioned fare rules (per area + vehicle class) ─────────────────────────
-- official_fare = base + per_km * distance_km (+ waiting). floor_percent bounds
-- the lowest allowed offer. A rule is immutable once used: every ride snapshots
-- the rule id + computed official fare + floor so later edits never change it.
CREATE TABLE IF NOT EXISTS public.fare_rules (
  id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  area_id                 text NOT NULL,                 -- e.g. 'kingston'
  vehicle_class           text NOT NULL DEFAULT 'standard',
  base_cents              integer NOT NULL CHECK (base_cents >= 0),
  per_km_cents            integer NOT NULL CHECK (per_km_cents >= 0),
  waiting_per_5min_cents  integer NOT NULL DEFAULT 0 CHECK (waiting_per_5min_cents >= 0),
  -- Lowest allowed offer as a percent of the official fare (0-100). No default
  -- in spec; set explicitly per rule. NULL = rule not launch-ready.
  floor_percent           numeric(5,2) CHECK (floor_percent IS NULL OR (floor_percent > 0 AND floor_percent <= 100)),
  -- Open questions kept as settings (confirm with Transport Authority):
  first_km_included       boolean NOT NULL DEFAULT false,
  rounding_cents          integer NOT NULL DEFAULT 1 CHECK (rounding_cents >= 1),
  currency_code           text NOT NULL DEFAULT 'JMD',
  effective_from          timestamptz NOT NULL DEFAULT now(),
  effective_to            timestamptz,
  source_note             text,
  created_by              uuid REFERENCES public.users(id),
  approved_by             uuid REFERENCES public.users(id),  -- 2nd admin; NULL = not approved
  approved_at             timestamptz,
  is_active               boolean NOT NULL DEFAULT false,
  created_at              timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_fare_rules_lookup
  ON public.fare_rules (area_id, vehicle_class, is_active, effective_from DESC);
-- At most one ACTIVE rule per (area, vehicle_class) at a time.
CREATE UNIQUE INDEX IF NOT EXISTS uq_fare_rules_active
  ON public.fare_rules (area_id, vehicle_class) WHERE is_active = true;

-- Audit trail for fare-rule changes (second-admin approval evidence).
CREATE TABLE IF NOT EXISTS public.fare_rule_audit (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  fare_rule_id uuid REFERENCES public.fare_rules(id),
  action      text NOT NULL,            -- created | approved | activated | retired
  actor_id    uuid REFERENCES public.users(id),
  detail      jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at  timestamptz NOT NULL DEFAULT now()
);

-- Seed the first Kingston rule with the July 2026 JIS figures (PENDING written
-- Transport Authority confirmation). floor_percent = 70 per approved decision.
-- Left is_active = false + approved_by NULL: NOT launch-ready until a second
-- admin approves and the TA confirms the figures.
INSERT INTO public.fare_rules
  (area_id, vehicle_class, base_cents, per_km_cents, waiting_per_5min_cents,
   floor_percent, first_km_included, source_note, is_active)
SELECT 'kingston', 'standard', 37500, 7500, 3900, 70.00, false,
       'JIS hackney-carriage rates July 2026 — PENDING Transport Authority confirmation', false
WHERE NOT EXISTS (
  SELECT 1 FROM public.fare_rules WHERE area_id='kingston' AND vehicle_class='standard'
);

-- ── Ride settings (bidding / safety / payment knobs) ────────────────────────
-- Single-row table (id=1). Money as cents; NULLs mean "admin must set before
-- launch". Commission + min balance set per approved decision; fees left 0.
CREATE TABLE IF NOT EXISTS public.ride_settings (
  id                            integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  commission_percent            numeric(5,2) NOT NULL DEFAULT 15.00,
  cancellation_fee_cents        integer NOT NULL DEFAULT 0 CHECK (cancellation_fee_cents >= 0),
  scheduled_deposit_cents       integer NOT NULL DEFAULT 0 CHECK (scheduled_deposit_cents >= 0),
  min_driver_balance_cents      integer NOT NULL DEFAULT 100000 CHECK (min_driver_balance_cents >= 0),
  -- Bidding windows (seconds / counts) — Section 6 starting values.
  city_request_ttl_secs         integer NOT NULL DEFAULT 180,
  driver_offer_ttl_secs         integer NOT NULL DEFAULT 30,
  offers_per_driver             integer NOT NULL DEFAULT 2,
  offers_shown                  integer NOT NULL DEFAULT 5,
  search_radii_km               integer[] NOT NULL DEFAULT ARRAY[3,5,8],
  parish_answer_mins            integer NOT NULL DEFAULT 30,
  parish_answer_advance_mins    integer NOT NULL DEFAULT 720,
  scheduled_min_ahead_mins      integer NOT NULL DEFAULT 120,
  scheduled_max_ahead_days      integer NOT NULL DEFAULT 14,
  city_waiting_free_mins        integer NOT NULL DEFAULT 5,
  airport_waiting_free_mins     integer NOT NULL DEFAULT 45,
  card_auth_buffer_percent      numeric(5,2) NOT NULL DEFAULT 0,
  updated_at                    timestamptz NOT NULL DEFAULT now()
);
INSERT INTO public.ride_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

-- ── Per-area / per-ride-type launch flags ───────────────────────────────────
-- service_rides_enabled (app_config) is the global kill switch. This table gates
-- each (area, ride_type) individually. Nothing is live until BOTH are on AND the
-- fare rule is approved.
CREATE TABLE IF NOT EXISTS public.ride_area_flags (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  area_id    text NOT NULL,
  ride_type  text NOT NULL,            -- city | parish | airport | scheduled
  enabled    boolean NOT NULL DEFAULT false,
  cash_enabled boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (area_id, ride_type)
);
INSERT INTO public.ride_area_flags (area_id, ride_type, enabled, cash_enabled)
VALUES ('kingston','city',false,false),
       ('kingston','parish',false,false),
       ('kingston','airport',false,false),
       ('kingston','scheduled',false,false)
ON CONFLICT (area_id, ride_type) DO NOTHING;

-- ── RLS: new config tables are admin-write, authenticated-read of safe bits ──
ALTER TABLE public.fare_rules      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fare_rule_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ride_settings   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ride_area_flags ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  -- Anyone authenticated may READ active fare rules / flags (needed to quote).
  CREATE POLICY rides_fare_rules_read ON public.fare_rules
    FOR SELECT TO authenticated USING (true);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY rides_settings_read ON public.ride_settings
    FOR SELECT TO authenticated USING (true);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY rides_area_flags_read ON public.ride_area_flags
    FOR SELECT TO authenticated USING (true);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
-- Writes go only through admin-gated SECURITY DEFINER RPCs (Phase 3/11); no
-- direct INSERT/UPDATE/DELETE policy = PostgREST writes are denied for all.

NOTIFY pgrst, 'reload schema';
