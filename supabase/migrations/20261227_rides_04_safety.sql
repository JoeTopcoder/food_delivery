-- ============================================================================
-- HotBite Rides — Phase 1 (4/4): safety + ratings.
-- safety_incidents is deliberately NOT tied to the ride lifecycle: an SOS can be
-- raised with ride_id NULL and must persist even if the ride service is failing.
-- ============================================================================

-- ── Trusted contacts (per user) ─────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.trusted_contacts (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  name         text NOT NULL,
  phone        text NOT NULL,          -- used for SMS/notify only; never shown to the other party
  relationship text,
  created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_trusted_contacts_user ON public.trusted_contacts (user_id);

-- ── Safety incidents (SOS + reports + automated alerts) ─────────────────────
CREATE TABLE IF NOT EXISTS public.safety_incidents (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ride_id     uuid REFERENCES public.ride_requests(id) ON DELETE SET NULL,  -- nullable on purpose
  raised_by   uuid NOT NULL REFERENCES public.users(id),
  against_user uuid REFERENCES public.users(id),   -- pauses matching between the two
  kind        text NOT NULL
                CHECK (kind IN ('sos','report','route_deviation','long_stop','lost_signal','other')),
  status      text NOT NULL DEFAULT 'open'
                CHECK (status IN ('open','acknowledged','resolved')),
  handler_id  uuid REFERENCES public.users(id),
  outcome     text,
  location    geography(Point,4326),
  called_emergency boolean NOT NULL DEFAULT false,   -- true ONLY if the user actually dialled
  payload     jsonb NOT NULL DEFAULT '{}'::jsonb,    -- ride, driver, plate snapshot
  created_at  timestamptz NOT NULL DEFAULT now(),
  acknowledged_at timestamptz,
  resolved_at timestamptz
);
CREATE INDEX IF NOT EXISTS idx_safety_open ON public.safety_incidents (status, created_at)
  WHERE status <> 'resolved';
CREATE INDEX IF NOT EXISTS idx_safety_pair ON public.safety_incidents (raised_by, against_user)
  WHERE status <> 'resolved';

-- ── Expiring trip-share links (no login; minimal data; stops after arrival) ──
CREATE TABLE IF NOT EXISTS public.ride_shares (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ride_id    uuid NOT NULL REFERENCES public.ride_requests(id) ON DELETE CASCADE,
  token      text NOT NULL UNIQUE,     -- random, unguessable
  created_by uuid NOT NULL REFERENCES public.users(id),
  expires_at timestamptz NOT NULL,
  revoked    boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_ride_shares_ride ON public.ride_shares (ride_id);

-- ── Two-sided ratings (one per person per ride) ─────────────────────────────
CREATE TABLE IF NOT EXISTS public.ride_ratings (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ride_id    uuid NOT NULL REFERENCES public.ride_requests(id) ON DELETE CASCADE,
  rater_id   uuid NOT NULL REFERENCES public.users(id),
  ratee_id   uuid NOT NULL REFERENCES public.users(id),
  role       text NOT NULL CHECK (role IN ('passenger_rates_driver','driver_rates_passenger')),
  stars      integer NOT NULL CHECK (stars BETWEEN 1 AND 5),
  tags       text[] NOT NULL DEFAULT ARRAY[]::text[],
  comment    text,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (ride_id, rater_id)
);
CREATE INDEX IF NOT EXISTS idx_ride_ratings_ratee ON public.ride_ratings (ratee_id);

-- ── RLS ─────────────────────────────────────────────────────────────────────
ALTER TABLE public.trusted_contacts  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.safety_incidents  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ride_shares       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ride_ratings      ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  CREATE POLICY trusted_contacts_own ON public.trusted_contacts
    FOR ALL TO authenticated
    USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  -- A user can see incidents they raised; handling/admin views are via RPC.
  CREATE POLICY safety_own ON public.safety_incidents
    FOR SELECT TO authenticated USING (raised_by = auth.uid());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY ride_shares_own ON public.ride_shares
    FOR SELECT TO authenticated USING (created_by = auth.uid());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE POLICY ride_ratings_participants ON public.ride_ratings
    FOR SELECT TO authenticated USING (rater_id = auth.uid() OR ratee_id = auth.uid());
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
-- Public token lookup for a share link is served by an anon edge function that
-- checks token + expiry server-side; no broad anon SELECT policy is granted.

NOTIFY pgrst, 'reload schema';
