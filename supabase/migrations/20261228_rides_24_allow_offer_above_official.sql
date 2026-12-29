-- ─────────────────────────────────────────────────────────────────────────────
-- rides 24 — Allow the passenger to offer ABOVE the official fare (InDrive-style:
-- pay more to get picked up faster). The official fare becomes a *suggested*
-- reference, not a hard ceiling. The floor is still enforced everywhere.
--
--   • create_ride_request  — drop the `offer_above_official` guard (keep floor)
--   • raise_ride_offer      — drop the official cap (keep floor, raises only)
--   • submit_ride_offer     — a driver may price up to GREATEST(official, offer)
--
-- Commission is unchanged: driver_net is derived from the agreed fare using
-- ride_settings.commission_percent, so a higher fare already scales commission
-- at the configured rate — no commission math changes here.
-- ─────────────────────────────────────────────────────────────────────────────

-- ── create_ride_request ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.create_ride_request(
  p_pickup_address text, p_pickup_lat double precision, p_pickup_lng double precision,
  p_dest_address text,   p_dest_lat double precision,   p_dest_lng double precision,
  p_distance_km numeric, p_ride_type text, p_area_id text, p_vehicle_class text,
  p_offer_cents integer, p_payment_method text, p_scheduled_for timestamptz,
  p_request_key text
)
RETURNS TABLE (ride_id uuid, official_fare_cents integer, floor_cents integer, status text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_q RECORD;
  v_ttl integer;
  v_id uuid;
  v_flag public.ride_area_flags%ROWTYPE;
  v_jitter double precision;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  IF p_ride_type NOT IN ('city','parish','airport','scheduled') THEN RAISE EXCEPTION 'bad_ride_type'; END IF;

  -- Idempotency: same key → return the existing request.
  SELECT id INTO v_id FROM public.ride_requests
    WHERE customer_id = v_uid AND request_key = p_request_key AND p_request_key IS NOT NULL;
  IF v_id IS NOT NULL THEN
    RETURN QUERY SELECT r.id, r.official_fare_cents, r.floor_cents, r.request_status
      FROM public.ride_requests r WHERE r.id = v_id;
    RETURN;
  END IF;

  -- Area/ride-type must be launched.
  SELECT * INTO v_flag FROM public.ride_area_flags WHERE area_id = p_area_id AND ride_type = p_ride_type;
  IF v_flag.id IS NULL OR NOT v_flag.enabled THEN RAISE EXCEPTION 'area_not_enabled'; END IF;

  -- Server-authoritative price. Distance comes from the trusted edge caller.
  SELECT * INTO v_q FROM public.rides_price_quote(p_area_id, p_vehicle_class, p_distance_km);
  IF v_q.floor_cents IS NULL OR NOT v_q.launch_ready THEN RAISE EXCEPTION 'fare_not_launch_ready'; END IF;

  -- Offer bounds: floor <= offer. The official fare is only a suggested
  -- reference — the passenger may offer ABOVE it to get picked up faster.
  IF p_offer_cents < v_q.floor_cents THEN RAISE EXCEPTION 'offer_below_floor'; END IF;

  SELECT city_request_ttl_secs INTO v_ttl FROM public.ride_settings WHERE id = 1;
  v_jitter := 0.004;  -- ~400 m pickup fuzz for the open feed

  INSERT INTO public.ride_requests (
    customer_id, pickup_address, pickup_lat, pickup_lng, destination_address,
    destination_lat, destination_lng, distance_km, ride_type, area_id, vehicle_class,
    offer_cents, official_fare_cents, floor_cents, fare_rule_id, estimated_fare,
    payment_method, scheduled_for, ride_status, request_status, request_key, expires_at,
    pickup_point, destination_point, approx_pickup_point, requested_at
  ) VALUES (
    v_uid, p_pickup_address, p_pickup_lat, p_pickup_lng, p_dest_address,
    p_dest_lat, p_dest_lng, p_distance_km, p_ride_type, p_area_id, COALESCE(p_vehicle_class,'standard'),
    p_offer_cents, v_q.official_fare_cents, v_q.floor_cents, v_q.fare_rule_id, (v_q.official_fare_cents/100.0),
    p_payment_method, p_scheduled_for,
    CASE WHEN p_ride_type='scheduled' THEN 'scheduled' ELSE 'searching_driver' END,
    'open', p_request_key, now() + make_interval(secs => v_ttl),
    ST_SetSRID(ST_MakePoint(p_pickup_lng, p_pickup_lat),4326)::geography,
    ST_SetSRID(ST_MakePoint(p_dest_lng, p_dest_lat),4326)::geography,
    ST_SetSRID(ST_MakePoint(p_pickup_lng + v_jitter, p_pickup_lat + v_jitter),4326)::geography,
    now()
  ) RETURNING id INTO v_id;

  INSERT INTO public.ride_events (ride_id, event_type, actor_id, to_status, detail)
  VALUES (v_id, 'request_created', v_uid, 'open',
          jsonb_build_object('offer_cents', p_offer_cents, 'official', v_q.official_fare_cents));

  RETURN QUERY SELECT v_id, v_q.official_fare_cents, v_q.floor_cents, 'open'::text;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.create_ride_request(text,double precision,double precision,text,double precision,double precision,numeric,text,text,text,integer,text,timestamptz,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.create_ride_request(text,double precision,double precision,text,double precision,double precision,numeric,text,text,text,integer,text,timestamptz,text) TO authenticated, service_role;

-- ── submit_ride_offer ───────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.submit_ride_offer(
  p_ride_id uuid, p_offer_cents integer, p_minutes_away integer, p_kind text
)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_drv uuid := public.current_driver_id();
  v_req public.ride_requests%ROWTYPE;
  v_elig RECORD;
  v_count integer;
  v_ttl integer;
  v_price integer;
  v_offer_id uuid;
  v_max integer;
  v_ceiling integer;
BEGIN
  IF v_drv IS NULL THEN RAISE EXCEPTION 'not_a_driver'; END IF;
  SELECT * INTO v_elig FROM public.rides_driver_eligible(v_drv);
  IF NOT v_elig.ok THEN RAISE EXCEPTION 'ineligible:%', v_elig.reason; END IF;

  SELECT * INTO v_req FROM public.ride_requests WHERE id = p_ride_id;
  IF v_req.id IS NULL THEN RAISE EXCEPTION 'request_not_found'; END IF;
  IF v_req.request_status <> 'open' THEN RAISE EXCEPTION 'request_not_open'; END IF;
  IF v_req.expires_at < now() THEN RAISE EXCEPTION 'request_expired'; END IF;

  -- Driver must be online and free (no current job) to bid.
  IF NOT EXISTS (SELECT 1 FROM public.driver_availability
                 WHERE driver_id = v_drv AND is_online AND current_job_id IS NULL) THEN
    RAISE EXCEPTION 'driver_not_available'; END IF;

  -- offers-per-driver-per-request limit.
  SELECT offers_per_driver INTO v_max FROM public.ride_settings WHERE id = 1;
  SELECT count(*) INTO v_count FROM public.ride_driver_requests
    WHERE ride_id = p_ride_id AND driver_id = v_drv AND status IN ('pending','rejected','expired','withdrawn');
  IF v_count >= v_max THEN RAISE EXCEPTION 'offer_limit_reached'; END IF;

  -- Price: accept = the passenger's offer; counter = the driver's price.
  v_price := CASE WHEN p_kind = 'counter' THEN p_offer_cents ELSE v_req.offer_cents END;
  -- Ceiling is the higher of the official fare and what the passenger offered,
  -- so a driver can always accept a passenger who offered above official and
  -- can counter up to the official reference when the passenger lowballed.
  v_ceiling := GREATEST(v_req.official_fare_cents, v_req.offer_cents);
  IF v_price > v_ceiling THEN RAISE EXCEPTION 'offer_above_official'; END IF;
  IF v_price < v_req.floor_cents THEN RAISE EXCEPTION 'offer_below_floor'; END IF;

  SELECT driver_offer_ttl_secs INTO v_ttl FROM public.ride_settings WHERE id = 1;

  INSERT INTO public.ride_driver_requests
    (ride_id, driver_id, status, kind, offer_cents, minutes_away, sent_at, expires_at)
  VALUES (p_ride_id, v_drv, 'pending', COALESCE(p_kind,'accept'), v_price, p_minutes_away,
          now(), now() + make_interval(secs => v_ttl))
  RETURNING id INTO v_offer_id;

  INSERT INTO public.ride_events (ride_id, event_type, to_status, detail)
  VALUES (p_ride_id, 'offer_'||COALESCE(p_kind,'accept'), 'open',
          jsonb_build_object('driver_id', v_drv, 'price', v_price));
  RETURN v_offer_id;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.submit_ride_offer(uuid,integer,integer,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.submit_ride_offer(uuid,integer,integer,text) TO authenticated, service_role;

-- ── raise_ride_offer ────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.raise_ride_offer(p_ride_id uuid, p_offer_cents integer)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $$
DECLARE
  v_uid      uuid := auth.uid();
  v_owner    uuid;
  v_status   text;
  v_floor    integer;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;

  SELECT customer_id, request_status, floor_cents
    INTO v_owner, v_status, v_floor
  FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;

  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_owner <> v_uid  THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_status <> 'open' THEN RAISE EXCEPTION 'ride_not_open'; END IF;
  -- No official-fare ceiling: the passenger may raise above the suggested fare.
  IF v_floor IS NOT NULL AND p_offer_cents < v_floor THEN
    RAISE EXCEPTION 'offer_below_floor';
  END IF;

  UPDATE public.ride_requests
     SET offer_cents = p_offer_cents, updated_at = now()
   WHERE id = p_ride_id;
END;
$$;
REVOKE ALL ON FUNCTION public.raise_ride_offer(uuid, integer) FROM public;
GRANT EXECUTE ON FUNCTION public.raise_ride_offer(uuid, integer) TO authenticated;

NOTIFY pgrst, 'reload schema';
