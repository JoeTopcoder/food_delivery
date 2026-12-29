-- ============================================================================
-- HotBite Rides — Phase 5: matching (requests, offers, accept).
-- All SECURITY DEFINER, pinned to auth.uid(), revoked from public/anon.
-- Money in cents. Server is authoritative for price, floor and eligibility.
-- Distance is supplied by a trusted server caller (edge fn) — never trusted from
-- the app for pricing; the RPC re-derives official fare + floor from fare_rules.
-- ============================================================================

-- ── Driver eligibility for RIDES (approval + docs in date) ──────────────────
-- Returns (ok, reason). Checked on go_online, submit_ride_offer AND accept.
CREATE OR REPLACE FUNCTION public.rides_driver_eligible(p_driver_id uuid)
RETURNS TABLE (ok boolean, reason text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_prof public.taxi_driver_profiles%ROWTYPE;
  v_missing text;
BEGIN
  SELECT * INTO v_prof FROM public.taxi_driver_profiles WHERE driver_id = p_driver_id;
  IF v_prof.id IS NULL THEN RETURN QUERY SELECT false, 'no_taxi_profile'; RETURN; END IF;
  IF v_prof.ride_approval_status <> 'approved' THEN
    RETURN QUERY SELECT false, 'not_ride_approved'; RETURN; END IF;
  IF NOT v_prof.references_ok OR NOT v_prof.police_record_ok THEN
    RETURN QUERY SELECT false, 'background_incomplete'; RETURN; END IF;

  -- Every required document must be approved and not expired today.
  SELECT string_agg(req, ',') INTO v_missing
  FROM (SELECT unnest(ARRAY['ppv_road_licence','driver_badge','ppv_insurance','vehicle_fitness']) AS req) t
  WHERE NOT EXISTS (
    SELECT 1 FROM public.driver_documents d
    WHERE d.driver_id = p_driver_id AND d.doc_type = t.req
      AND d.status = 'approved'
      AND (d.expiry_date IS NULL OR d.expiry_date >= CURRENT_DATE)
  );
  IF v_missing IS NOT NULL THEN
    RETURN QUERY SELECT false, 'documents_missing_or_expired:' || v_missing; RETURN; END IF;

  RETURN QUERY SELECT true, 'ok';
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_driver_eligible(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_driver_eligible(uuid) TO authenticated, service_role;

-- ── create_ride_request (passenger offers a price) ──────────────────────────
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

  -- Offer bounds: floor <= offer <= official.
  IF p_offer_cents > v_q.official_fare_cents THEN RAISE EXCEPTION 'offer_above_official'; END IF;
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

-- ── submit_ride_offer (driver accepts the price or counters) ────────────────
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
  IF v_price > v_req.official_fare_cents THEN RAISE EXCEPTION 'offer_above_official'; END IF;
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

-- ── withdraw_ride_offer ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.withdraw_ride_offer(p_offer_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id();
BEGIN
  UPDATE public.ride_driver_requests
    SET status='withdrawn', withdrawn_at=now()
    WHERE id = p_offer_id AND driver_id = v_drv AND status='pending';
  IF NOT FOUND THEN RAISE EXCEPTION 'offer_not_withdrawable'; END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.withdraw_ride_offer(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.withdraw_ride_offer(uuid) TO authenticated, service_role;

-- ── accept_ride_offer — THE critical function (one atomic transaction) ──────
DROP FUNCTION IF EXISTS public.accept_ride_offer(uuid,uuid,text);
CREATE OR REPLACE FUNCTION public.accept_ride_offer(
  p_ride_id uuid, p_offer_id uuid, p_request_key text
)
RETURNS TABLE (out_ride_id uuid, out_driver_id uuid, out_price_cents integer, out_status text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_req public.ride_requests%ROWTYPE;
  v_off public.ride_driver_requests%ROWTYPE;
  v_elig RECORD;
  v_code text;
  v_avail public.driver_availability%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;

  -- Lock the request row FIRST (ordering avoids deadlocks), then the driver's
  -- availability row. Re-read everything under the lock.
  SELECT * INTO v_req FROM public.ride_requests WHERE id = p_ride_id FOR UPDATE;
  IF v_req.id IS NULL THEN RAISE EXCEPTION 'request_not_found'; END IF;
  IF v_req.customer_id <> v_uid THEN RAISE EXCEPTION 'not_your_request'; END IF;

  -- Idempotency: already matched to this offer → return the same ride.
  IF v_req.request_status = 'matched' THEN
    SELECT * INTO v_off FROM public.ride_driver_requests WHERE id = p_offer_id;
    IF v_off.id IS NOT NULL AND v_off.status = 'accepted' AND v_req.driver_id = v_off.driver_id THEN
      RETURN QUERY SELECT v_req.id, v_req.driver_id, v_off.offer_cents, 'driver_assigned'::text; RETURN;
    END IF;
    RAISE EXCEPTION 'request_already_matched';
  END IF;
  IF v_req.request_status <> 'open' THEN RAISE EXCEPTION 'request_not_open'; END IF;

  SELECT * INTO v_off FROM public.ride_driver_requests WHERE id = p_offer_id FOR UPDATE;
  IF v_off.id IS NULL OR v_off.ride_id <> p_ride_id THEN RAISE EXCEPTION 'offer_not_found'; END IF;
  IF v_off.status <> 'pending' THEN RAISE EXCEPTION 'offer_not_pending'; END IF;
  IF v_off.expires_at < now() THEN RAISE EXCEPTION 'offer_expired'; END IF;

  -- Lock the driver's shared availability row and re-check free + eligible.
  SELECT * INTO v_avail FROM public.driver_availability WHERE driver_id = v_off.driver_id FOR UPDATE;
  IF v_avail.driver_id IS NULL OR NOT v_avail.is_online OR v_avail.current_job_id IS NOT NULL THEN
    RAISE EXCEPTION 'driver_no_longer_available'; END IF;
  SELECT * INTO v_elig FROM public.rides_driver_eligible(v_off.driver_id);
  IF NOT v_elig.ok THEN RAISE EXCEPTION 'driver_ineligible:%', v_elig.reason; END IF;

  -- Accept this offer; reject the rest for this request.
  UPDATE public.ride_driver_requests SET status='accepted', responded_at=now() WHERE id = v_off.id;
  UPDATE public.ride_driver_requests SET status='rejected'
    WHERE ride_id = p_ride_id AND id <> v_off.id AND status='pending';
  -- Withdraw this driver's pending offers on OTHER requests.
  UPDATE public.ride_driver_requests SET status='withdrawn', withdrawn_at=now()
    WHERE driver_id = v_off.driver_id AND ride_id <> p_ride_id AND status='pending';

  -- Assign the ride at the locked price (backed by uq_driver_active_ride).
  UPDATE public.ride_requests
    SET driver_id = v_off.driver_id, final_fare = (v_off.offer_cents/100.0),
        ride_status='driver_assigned', request_status='matched', accepted_at=now()
    WHERE id = p_ride_id;

  -- Claim the driver (backed by driver_availability lock + one_job constraint).
  UPDATE public.driver_availability
    SET current_job_type='ride', current_job_id=p_ride_id, updated_at=now()
    WHERE driver_id = v_off.driver_id;

  -- Issue a hashed 4-digit start code (plaintext returned to the PASSENGER only
  -- by a separate function; never stored in clear, never readable by the driver).
  v_code := lpad((floor(random()*10000))::int::text, 4, '0');
  INSERT INTO public.ride_codes (ride_id, code_hash)
    VALUES (p_ride_id, extensions.crypt(v_code, extensions.gen_salt('bf')))
    ON CONFLICT (ride_id) DO UPDATE SET code_hash=EXCLUDED.code_hash, failed_attempts=0, locked=false;
  UPDATE public.ride_requests SET ride_pin = v_code WHERE id = p_ride_id;  -- legacy col; tightened in RLS phase

  INSERT INTO public.ride_events (ride_id, event_type, actor_id, to_status, detail)
  VALUES (p_ride_id, 'offer_accepted', v_uid, 'driver_assigned',
          jsonb_build_object('driver_id', v_off.driver_id, 'price', v_off.offer_cents));

  RETURN QUERY SELECT p_ride_id, v_off.driver_id, v_off.offer_cents, 'driver_assigned'::text;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.accept_ride_offer(uuid,uuid,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.accept_ride_offer(uuid,uuid,text) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
