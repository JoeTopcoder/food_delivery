-- HotBite Rides — show the DRIVER only their net earning (never the customer's
-- full fare), and give the customer the driver's plate before they accept.
--
-- 1. rides_open_requests() gains driver-net columns (fare net of commission) plus
--    the commission_percent, so the driver app can display the take-home amount and
--    convert a desired net back to a gross fare for submit_ride_offer. The full
--    offer/official/floor cents are kept (submit_ride_offer still validates on gross).
-- 2. rides_request_offers() gains vehicle_plate so the passenger sees the plate on
--    the driver card before accepting.
--
-- Net math: net = round(gross * (100 - commission_percent) / 100). The passenger
-- price for a driver counter is grossed up client-side as gross = round(net * 100 /
-- (100 - commission_percent)), which keeps the company's commission % identical.

DROP FUNCTION IF EXISTS public.rides_open_requests();
DROP FUNCTION IF EXISTS public.rides_request_offers(uuid);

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
  v_comm numeric := COALESCE((SELECT commission_percent FROM public.ride_settings LIMIT 1), 15);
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

CREATE OR REPLACE FUNCTION public.rides_request_offers(p_ride_id uuid)
 RETURNS TABLE(offer_id uuid, driver_id uuid, kind text, offer_cents integer,
   minutes_away integer, driver_name text, driver_rating numeric, driver_trips integer,
   vehicle_make text, vehicle_model text, vehicle_colour text, vehicle_plate text,
   veh_class text, expires_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_uid uuid := auth.uid(); v_owner uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  SELECT customer_id INTO v_owner FROM public.ride_requests WHERE id = p_ride_id;
  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_owner <> v_uid THEN RAISE EXCEPTION 'not_your_ride'; END IF;

  RETURN QUERY
  SELECT o.id, o.driver_id, o.kind, o.offer_cents, o.minutes_away,
         u.name, d.rating::numeric, d.completed_deliveries,
         v.make, v.model, v.colour, v.plate, COALESCE(v.vehicle_class, o.kind),
         o.expires_at
  FROM public.ride_driver_requests o
  JOIN public.drivers d ON d.id = o.driver_id
  LEFT JOIN public.users u ON u.id = d.user_id
  LEFT JOIN LATERAL (
    SELECT make, model, colour, plate, vehicle_class FROM public.vehicles
    WHERE vehicles.driver_id = o.driver_id AND vehicles.status = 'approved'
    ORDER BY vehicles.updated_at DESC LIMIT 1
  ) v ON true
  WHERE o.ride_id = p_ride_id AND o.status = 'pending' AND o.expires_at > now()
  ORDER BY o.offer_cents ASC, o.minutes_away ASC NULLS LAST;
END;
$function$;

NOTIFY pgrst, 'reload schema';
