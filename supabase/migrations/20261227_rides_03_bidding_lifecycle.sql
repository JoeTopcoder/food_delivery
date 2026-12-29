-- ============================================================================
-- HotBite Rides — Phase 1 (3/4): bidding + ride lifecycle, additively on the
-- EXISTING ride_requests / ride_driver_requests tables (no parallel tables).
-- Adds passenger-offer + driver-counter pricing, snapshotted fare limits,
-- hashed ride codes, change requests, append-only events, and the concurrency
-- constraints from Section 6. All money in cents.
-- ============================================================================

-- ── Extend ride_requests: offer + snapshot + request lifecycle ──────────────
ALTER TABLE public.ride_requests
  ADD COLUMN IF NOT EXISTS offer_cents          integer CHECK (offer_cents IS NULL OR offer_cents >= 0),
  ADD COLUMN IF NOT EXISTS official_fare_cents  integer CHECK (official_fare_cents IS NULL OR official_fare_cents >= 0),
  ADD COLUMN IF NOT EXISTS floor_cents          integer CHECK (floor_cents IS NULL OR floor_cents >= 0),
  ADD COLUMN IF NOT EXISTS fare_rule_id         uuid REFERENCES public.fare_rules(id),
  ADD COLUMN IF NOT EXISTS ride_type            text DEFAULT 'city'
                             CHECK (ride_type IN ('city','parish','airport','scheduled')),
  ADD COLUMN IF NOT EXISTS area_id              text,
  ADD COLUMN IF NOT EXISTS vehicle_class        text DEFAULT 'standard',
  -- request lifecycle, distinct from the ride_status trip lifecycle
  ADD COLUMN IF NOT EXISTS request_status       text DEFAULT 'open'
                             CHECK (request_status IN ('open','matched','expired','cancelled')),
  ADD COLUMN IF NOT EXISTS request_key          text,            -- idempotency
  ADD COLUMN IF NOT EXISTS expires_at           timestamptz,
  ADD COLUMN IF NOT EXISTS tolls_cents          integer NOT NULL DEFAULT 0 CHECK (tolls_cents >= 0),
  ADD COLUMN IF NOT EXISTS settled              boolean NOT NULL DEFAULT false,
  -- spatial: exact points (chosen driver only) + an approximate pickup for the
  -- open feed so non-chosen drivers never see the precise location.
  ADD COLUMN IF NOT EXISTS pickup_point         geography(Point,4326),
  ADD COLUMN IF NOT EXISTS destination_point    geography(Point,4326),
  ADD COLUMN IF NOT EXISTS approx_pickup_point  geography(Point,4326);

-- Idempotent create: one request per (customer, request_key).
CREATE UNIQUE INDEX IF NOT EXISTS uq_ride_request_key
  ON public.ride_requests (customer_id, request_key) WHERE request_key IS NOT NULL;

-- One ACTIVE ride per driver (across its own lifecycle). Cross-vehicle (ride vs
-- delivery) exclusivity is enforced via driver_availability in the accept fn.
CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_active_ride
  ON public.ride_requests (driver_id)
  WHERE driver_id IS NOT NULL
    AND ride_status IN ('driver_assigned','driver_arriving','driver_arrived','ride_started','ride_paused');

-- One ACTIVE ride/open request per passenger.
CREATE UNIQUE INDEX IF NOT EXISTS uq_passenger_active_ride
  ON public.ride_requests (customer_id)
  WHERE ride_status IN ('requested','searching_driver','scheduled','driver_assigned',
                        'driver_arriving','driver_arrived','ride_started','ride_paused');

CREATE INDEX IF NOT EXISTS idx_ride_requests_open
  ON public.ride_requests (request_status, expires_at)
  WHERE request_status = 'open';
CREATE INDEX IF NOT EXISTS idx_ride_requests_pickup_geo
  ON public.ride_requests USING gist (pickup_point)
  WHERE request_status = 'open';

-- ── Extend ride_driver_requests into the OFFERS table (price + kind) ────────
ALTER TABLE public.ride_driver_requests
  ADD COLUMN IF NOT EXISTS offer_cents   integer CHECK (offer_cents IS NULL OR offer_cents >= 0),
  ADD COLUMN IF NOT EXISTS kind          text DEFAULT 'accept' CHECK (kind IN ('accept','counter')),
  ADD COLUMN IF NOT EXISTS minutes_away  integer CHECK (minutes_away IS NULL OR minutes_away >= 0),
  ADD COLUMN IF NOT EXISTS withdrawn_at  timestamptz;

-- One ACCEPTED offer per request (Section 6). Existing status values include
-- 'accepted'; this guarantees at most one wins.
CREATE UNIQUE INDEX IF NOT EXISTS uq_one_accepted_offer_per_request
  ON public.ride_driver_requests (ride_id) WHERE status = 'accepted';
CREATE INDEX IF NOT EXISTS idx_offers_by_ride ON public.ride_driver_requests (ride_id, status);
CREATE INDEX IF NOT EXISTS idx_offers_by_driver ON public.ride_driver_requests (driver_id, status);

-- ── Hashed ride codes (NOT the plaintext ride_pin; driver never reads these) ─
CREATE TABLE IF NOT EXISTS public.ride_codes (
  ride_id        uuid PRIMARY KEY REFERENCES public.ride_requests(id) ON DELETE CASCADE,
  code_hash      text NOT NULL,              -- bcrypt/crypt hash of the 4-digit code
  failed_attempts integer NOT NULL DEFAULT 0,
  locked         boolean NOT NULL DEFAULT false,
  created_at     timestamptz NOT NULL DEFAULT now()
);

-- ── Ride change requests (add stop / change destination) ────────────────────
CREATE TABLE IF NOT EXISTS public.ride_change_requests (
  id                   uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ride_id              uuid NOT NULL REFERENCES public.ride_requests(id) ON DELETE CASCADE,
  requested_by         uuid NOT NULL REFERENCES public.users(id),
  new_destination_address text,
  new_destination_point   geography(Point,4326),
  new_official_fare_cents integer CHECK (new_official_fare_cents IS NULL OR new_official_fare_cents >= 0),
  new_offer_cents      integer CHECK (new_offer_cents IS NULL OR new_offer_cents >= 0),
  passenger_accepted   boolean NOT NULL DEFAULT false,
  driver_accepted      boolean NOT NULL DEFAULT false,
  status               text NOT NULL DEFAULT 'pending'
                         CHECK (status IN ('pending','accepted','declined','expired')),
  created_at           timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_change_req_ride ON public.ride_change_requests (ride_id, status);

-- ── Append-only ride events (status history / audit) ────────────────────────
CREATE TABLE IF NOT EXISTS public.ride_events (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ride_id     uuid NOT NULL REFERENCES public.ride_requests(id) ON DELETE CASCADE,
  event_type  text NOT NULL,
  actor_id    uuid REFERENCES public.users(id),
  from_status text,
  to_status   text,
  detail      jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_ride_events_ride ON public.ride_events (ride_id, created_at);

-- ── Route taken (retention-limited; cleaned by a cron in a later phase) ──────
CREATE TABLE IF NOT EXISTS public.ride_track_points (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ride_id     uuid NOT NULL REFERENCES public.ride_requests(id) ON DELETE CASCADE,
  point       geography(Point,4326) NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_track_points_ride ON public.ride_track_points (ride_id, recorded_at);

-- ── RLS ─────────────────────────────────────────────────────────────────────
ALTER TABLE public.ride_codes           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ride_change_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ride_events          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ride_track_points    ENABLE ROW LEVEL SECURITY;
-- ride_codes: NO select policy for anyone — the code is only ever verified
-- server-side (start_ride). Passenger sees the plaintext only at issue time via
-- a dedicated function. This keeps the hash unreadable to drivers entirely.
DO $$ BEGIN
  CREATE POLICY ride_events_participants ON public.ride_events
    FOR SELECT TO authenticated USING (
      EXISTS (SELECT 1 FROM public.ride_requests r WHERE r.id = ride_id
              AND (r.customer_id = auth.uid() OR r.driver_id = public.current_driver_id())));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY change_req_participants ON public.ride_change_requests
    FOR SELECT TO authenticated USING (
      EXISTS (SELECT 1 FROM public.ride_requests r WHERE r.id = ride_id
              AND (r.customer_id = auth.uid() OR r.driver_id = public.current_driver_id())));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
-- Writes to all of these go through SECURITY DEFINER RPCs (later phases).

NOTIFY pgrst, 'reload schema';
