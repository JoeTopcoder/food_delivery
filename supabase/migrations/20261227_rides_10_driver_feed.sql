-- ============================================================================
-- HotBite Rides — driver feed + presence (supports the driver bidding app).
--   rides_go_online / rides_go_offline : eligibility-gated presence.
--   rides_open_requests                : the browseable feed — APPROX pickup
--                                        only, never the exact address, until
--                                        the driver is matched.
--   rides_my_offers                    : the driver's live offers + ride state.
-- All SECURITY DEFINER, pinned to the current driver, revoked from public/anon.
-- ============================================================================

-- ── go online (requires eligibility; records presence + area) ───────────────
CREATE OR REPLACE FUNCTION public.rides_go_online(p_lat double precision, p_lng double precision, p_area text)
RETURNS TABLE (ok boolean, reason text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id(); v_elig RECORD;
BEGIN
  IF v_drv IS NULL THEN RAISE EXCEPTION 'not_a_driver'; END IF;
  SELECT * INTO v_elig FROM public.rides_driver_eligible(v_drv);
  IF NOT v_elig.ok THEN RETURN QUERY SELECT false, v_elig.reason; RETURN; END IF;

  INSERT INTO public.driver_availability (driver_id, is_online, area_id, last_point, last_seen)
  VALUES (v_drv, true, p_area,
          CASE WHEN p_lat IS NOT NULL AND p_lng IS NOT NULL
               THEN ST_SetSRID(ST_MakePoint(p_lng, p_lat),4326)::geography END, now())
  ON CONFLICT (driver_id) DO UPDATE
    SET is_online = true, area_id = COALESCE(EXCLUDED.area_id, driver_availability.area_id),
        last_point = COALESCE(EXCLUDED.last_point, driver_availability.last_point),
        last_seen = now(), updated_at = now();
  RETURN QUERY SELECT true, 'ok';
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_go_online(double precision,double precision,text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_go_online(double precision,double precision,text) TO authenticated, service_role;

-- ── go offline (not allowed while holding a job) ────────────────────────────
CREATE OR REPLACE FUNCTION public.rides_go_offline()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id();
BEGIN
  IF v_drv IS NULL THEN RAISE EXCEPTION 'not_a_driver'; END IF;
  IF EXISTS (SELECT 1 FROM public.driver_availability WHERE driver_id = v_drv AND current_job_id IS NOT NULL) THEN
    RAISE EXCEPTION 'has_active_job'; END IF;
  UPDATE public.driver_availability SET is_online = false, updated_at = now() WHERE driver_id = v_drv;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_go_offline() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_go_offline() TO authenticated, service_role;

-- ── open-requests feed (APPROX pickup only) ─────────────────────────────────
-- Returns open, unexpired requests the driver is allowed to serve, with a
-- fuzzed pickup point (~400 m) and the straight-line distance from the driver.
-- The exact pickup address is deliberately NOT returned until the driver wins.
CREATE OR REPLACE FUNCTION public.rides_open_requests()
RETURNS TABLE (
  ride_id uuid, ride_type text, area_id text, vehicle_class text,
  approx_pickup_lat double precision, approx_pickup_lng double precision,
  destination_address text, distance_km numeric,
  offer_cents integer, official_fare_cents integer, floor_cents integer,
  payment_method text, km_from_me numeric, created_at timestamptz, expires_at timestamptz,
  my_offer_id uuid, my_offer_status text
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id(); v_prof public.taxi_driver_profiles%ROWTYPE; v_av public.driver_availability%ROWTYPE;
BEGIN
  IF v_drv IS NULL THEN RAISE EXCEPTION 'not_a_driver'; END IF;
  SELECT * INTO v_prof FROM public.taxi_driver_profiles WHERE driver_id = v_drv;
  SELECT * INTO v_av FROM public.driver_availability WHERE driver_id = v_drv;
  -- Only show the feed to an online, free, approved driver.
  IF v_prof.ride_approval_status <> 'approved' OR v_av.driver_id IS NULL
     OR NOT v_av.is_online OR v_av.current_job_id IS NOT NULL THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT r.id, r.ride_type, r.area_id, r.vehicle_class,
         ST_Y(r.approx_pickup_point::geometry), ST_X(r.approx_pickup_point::geometry),
         r.destination_address, r.distance_km,
         r.offer_cents, r.official_fare_cents, r.floor_cents, r.payment_method,
         CASE WHEN v_av.last_point IS NOT NULL AND r.approx_pickup_point IS NOT NULL
              THEN round((ST_Distance(v_av.last_point, r.approx_pickup_point)/1000.0)::numeric, 2) END,
         r.requested_at, r.expires_at,
         o.id, o.status
  FROM public.ride_requests r
  LEFT JOIN public.ride_driver_requests o
         ON o.ride_id = r.id AND o.driver_id = v_drv AND o.status = 'pending'
  WHERE r.request_status = 'open'
    AND r.expires_at > now()
    AND r.customer_id <> (SELECT user_id FROM public.drivers WHERE id = v_drv)
    AND (v_prof.allowed_areas IS NULL OR r.area_id = ANY (v_prof.allowed_areas))
    AND (v_prof.allowed_ride_types IS NULL OR r.ride_type = ANY (v_prof.allowed_ride_types))
  ORDER BY r.requested_at DESC
  LIMIT 50;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_open_requests() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_open_requests() TO authenticated, service_role;

-- ── my live offers ──────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.rides_my_offers()
RETURNS TABLE (offer_id uuid, ride_id uuid, offer_cents integer, kind text,
               offer_status text, ride_status text, expires_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id();
BEGIN
  IF v_drv IS NULL THEN RAISE EXCEPTION 'not_a_driver'; END IF;
  RETURN QUERY
  SELECT o.id, o.ride_id, o.offer_cents, o.kind, o.status, r.ride_status, o.expires_at
  FROM public.ride_driver_requests o
  JOIN public.ride_requests r ON r.id = o.ride_id
  WHERE o.driver_id = v_drv AND o.status IN ('pending','accepted')
  ORDER BY o.sent_at DESC;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_my_offers() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_my_offers() TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
