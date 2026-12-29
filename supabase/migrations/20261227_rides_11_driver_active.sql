-- ============================================================================
-- HotBite Rides — driver's current-ride read (post-match lifecycle screen).
-- Returns the FULL ride (exact pickup is fine now — the driver is matched and
-- on the way) plus the passenger's contact. Pinned to the driver's own active
-- job via driver_availability.current_job_id, so a driver can only read the
-- ride they currently hold.
-- ============================================================================
CREATE OR REPLACE FUNCTION public.rides_driver_current_ride()
RETURNS TABLE (
  ride_id uuid, ride_status text, payment_method text, payment_status text,
  final_fare numeric, offer_cents integer,
  pickup_address text, pickup_lat double precision, pickup_lng double precision,
  destination_address text, destination_lat double precision, destination_lng double precision,
  distance_km numeric, waiting_started_at timestamptz,
  passenger_name text, passenger_phone text, settled boolean,
  commission_cents integer, driver_earnings_cents integer
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id(); v_job uuid;
BEGIN
  IF v_drv IS NULL THEN RAISE EXCEPTION 'not_a_driver'; END IF;
  SELECT current_job_id INTO v_job FROM public.driver_availability WHERE driver_id = v_drv;
  IF v_job IS NULL THEN RETURN; END IF;

  RETURN QUERY
  SELECT r.id, r.ride_status, r.payment_method, r.payment_status,
         r.final_fare, r.offer_cents,
         r.pickup_address, r.pickup_lat::double precision, r.pickup_lng::double precision,
         r.destination_address, r.destination_lat::double precision, r.destination_lng::double precision,
         r.distance_km, r.waiting_started_at,
         u.name, u.phone, r.settled, r.commission_cents, r.driver_earnings_cents
  FROM public.ride_requests r
  LEFT JOIN public.users u ON u.id = r.customer_id
  WHERE r.id = v_job AND r.driver_id = v_drv;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_driver_current_ride() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_driver_current_ride() TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
