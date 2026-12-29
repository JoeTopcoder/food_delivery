-- ============================================================================
-- HotBite Rides — Phase 10: live location tracking.
--   rides_push_location  : driver posts their current position — refreshes
--                          driver_availability.last_point/last_seen and, while
--                          on an active job, appends a ride_track_points row.
--   rides_driver_location: passenger (ride owner) or the assigned driver reads
--                          the driver's latest position for an active ride.
-- Both SECURITY DEFINER, pinned to the caller, revoked from public/anon.
-- ============================================================================

-- ── driver pushes location ───────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.rides_push_location(
  p_lat double precision, p_lng double precision, p_ride_id uuid
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_drv uuid := public.current_driver_id();
  v_pt  geography;
  v_status text;
  v_owner_driver uuid;
BEGIN
  IF v_drv IS NULL THEN RAISE EXCEPTION 'not_a_driver'; END IF;
  IF p_lat IS NULL OR p_lng IS NULL THEN RAISE EXCEPTION 'location_required'; END IF;
  v_pt := ST_SetSRID(ST_MakePoint(p_lng, p_lat), 4326)::geography;

  -- Always refresh presence (driver must already have an availability row).
  UPDATE public.driver_availability
     SET last_point = v_pt, last_seen = now(), updated_at = now()
   WHERE driver_id = v_drv;

  -- Append a track point only for the driver's own active ride.
  IF p_ride_id IS NOT NULL THEN
    SELECT ride_status, driver_id INTO v_status, v_owner_driver
      FROM public.ride_requests WHERE id = p_ride_id;
    IF v_owner_driver = v_drv
       AND v_status IN ('driver_assigned','driver_arriving','driver_arrived','ride_started') THEN
      INSERT INTO public.ride_track_points (ride_id, point, recorded_at)
      VALUES (p_ride_id, v_pt, now());
    END IF;
  END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_push_location(double precision,double precision,uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_push_location(double precision,double precision,uuid) TO authenticated, service_role;

-- ── read the driver's live position for a ride ───────────────────────────────
CREATE OR REPLACE FUNCTION public.rides_driver_location(p_ride_id uuid)
RETURNS TABLE (lat double precision, lng double precision, recorded_at timestamptz, age_seconds integer)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_drv uuid;
  v_owner uuid;
  v_my_drv uuid := public.current_driver_id();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  SELECT customer_id, driver_id INTO v_owner, v_drv
    FROM public.ride_requests WHERE id = p_ride_id;
  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_uid <> v_owner AND (v_my_drv IS NULL OR v_my_drv <> v_drv) THEN
    RAISE EXCEPTION 'not_your_ride';
  END IF;
  IF v_drv IS NULL THEN RETURN; END IF;

  RETURN QUERY
    SELECT ST_Y(da.last_point::geometry)::double precision,
           ST_X(da.last_point::geometry)::double precision,
           da.last_seen,
           GREATEST(0, EXTRACT(EPOCH FROM (now() - da.last_seen)))::integer
      FROM public.driver_availability da
     WHERE da.driver_id = v_drv AND da.last_point IS NOT NULL;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_driver_location(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_driver_location(uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
