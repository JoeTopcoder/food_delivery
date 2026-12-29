-- HotBite Rides — FIX: rides_open_requests() raised
--   "column reference commission_percent is ambiguous"
-- because the function's RETURNS TABLE column `commission_percent` collides with
-- the `ride_settings.commission_percent` column it reads to initialise v_comm.
-- Every driver feed call errored (and was silently swallowed), so no ride
-- requests — and therefore no bid-price options — ever reached the driver.
-- Fix: alias the table so the column reference is unambiguous.

DROP FUNCTION IF EXISTS public.rides_open_requests();

CREATE OR REPLACE FUNCTION public.rides_open_requests()
 RETURNS TABLE(ride_id uuid, ride_type text, area_id text, vehicle_class text,
   approx_pickup_lat double precision, approx_pickup_lng double precision,
   destination_address text, distance_km numeric,
   offer_cents integer, official_fare_cents integer, floor_cents integer,
   driver_net_cents integer, driver_net_official_cents integer, driver_net_floor_cents integer,
   commission_percent numeric,
   payment_method text, km_from_me numeric,
   created_at timestamp with time zone, expires_at timestamp with time zone,
   my_offer_id uuid, my_offer_status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_drv uuid := public.current_driver_id();
  v_prof public.taxi_driver_profiles%ROWTYPE;
  v_av public.driver_availability%ROWTYPE;
  v_comm numeric := COALESCE((SELECT rs.commission_percent FROM public.ride_settings rs LIMIT 1), 15);
  v_keep numeric := (100 - v_comm) / 100.0;  -- driver's share factor
BEGIN
  IF v_drv IS NULL THEN RAISE EXCEPTION 'not_a_driver'; END IF;
  SELECT * INTO v_prof FROM public.taxi_driver_profiles WHERE driver_id = v_drv;
  SELECT * INTO v_av FROM public.driver_availability WHERE driver_id = v_drv;
  IF v_prof.ride_approval_status <> 'approved' OR v_av.driver_id IS NULL
     OR NOT v_av.is_online OR v_av.current_job_id IS NOT NULL THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT r.id, r.ride_type, r.area_id, r.vehicle_class,
         ST_Y(r.approx_pickup_point::geometry), ST_X(r.approx_pickup_point::geometry),
         r.destination_address, r.distance_km,
         r.offer_cents, r.official_fare_cents, r.floor_cents,
         round(r.offer_cents * v_keep)::integer,
         round(r.official_fare_cents * v_keep)::integer,
         round(r.floor_cents * v_keep)::integer,
         v_comm,
         r.payment_method,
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
$function$;

REVOKE EXECUTE ON FUNCTION public.rides_open_requests() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_open_requests() TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
