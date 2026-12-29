-- ============================================================================
-- HotBite Rides — passenger-facing reads (supports the rider bidding app).
--   rides_request_offers(ride) : the incoming driver offers for MY request,
--                                with driver name/rating + vehicle, so the
--                                passenger can compare and pick.
--   rides_passenger_ride(ride) : my ride's status + (once matched) the driver
--                                and vehicle details.
-- Both verify the caller owns the request (auth.uid() = customer_id).
-- ============================================================================

DROP FUNCTION IF EXISTS public.rides_request_offers(uuid);
CREATE OR REPLACE FUNCTION public.rides_request_offers(p_ride_id uuid)
RETURNS TABLE (
  offer_id uuid, driver_id uuid, kind text, offer_cents integer, minutes_away integer,
  driver_name text, driver_rating numeric, driver_trips integer,
  vehicle_make text, vehicle_model text, vehicle_colour text, veh_class text,
  expires_at timestamptz
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid(); v_owner uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  SELECT customer_id INTO v_owner FROM public.ride_requests WHERE id = p_ride_id;
  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_owner <> v_uid THEN RAISE EXCEPTION 'not_your_ride'; END IF;

  RETURN QUERY
  SELECT o.id, o.driver_id, o.kind, o.offer_cents, o.minutes_away,
         u.name, d.rating::numeric, d.completed_deliveries,
         v.make, v.model, v.colour, COALESCE(v.vehicle_class, o.kind)
  , o.expires_at
  FROM public.ride_driver_requests o
  JOIN public.drivers d ON d.id = o.driver_id
  LEFT JOIN public.users u ON u.id = d.user_id
  LEFT JOIN LATERAL (
    SELECT make, model, colour, vehicle_class FROM public.vehicles
    WHERE vehicles.driver_id = o.driver_id AND vehicles.status = 'approved' ORDER BY vehicles.updated_at DESC LIMIT 1
  ) v ON true
  WHERE o.ride_id = p_ride_id AND o.status = 'pending' AND o.expires_at > now()
  ORDER BY o.offer_cents ASC, o.minutes_away ASC NULLS LAST;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_request_offers(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_request_offers(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.rides_passenger_ride(p_ride_id uuid)
RETURNS TABLE (
  ride_id uuid, ride_status text, request_status text, payment_method text, payment_status text,
  offer_cents integer, official_fare_cents integer, floor_cents integer, final_fare numeric,
  pickup_address text, destination_address text, expires_at timestamptz, settled boolean,
  driver_name text, driver_phone text, driver_rating numeric,
  vehicle_make text, vehicle_model text, vehicle_colour text, vehicle_plate text
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_uid uuid := auth.uid(); v_owner uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  SELECT customer_id INTO v_owner FROM public.ride_requests WHERE id = p_ride_id;
  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_owner <> v_uid THEN RAISE EXCEPTION 'not_your_ride'; END IF;

  RETURN QUERY
  SELECT r.id, r.ride_status, r.request_status, r.payment_method, r.payment_status,
         r.offer_cents, r.official_fare_cents, r.floor_cents, r.final_fare,
         r.pickup_address, r.destination_address, r.expires_at, r.settled,
         u.name, u.phone, d.rating::numeric,
         v.make, v.model, v.colour, v.plate
  FROM public.ride_requests r
  LEFT JOIN public.drivers d ON d.id = r.driver_id
  LEFT JOIN public.users u ON u.id = d.user_id
  LEFT JOIN LATERAL (
    SELECT make, model, colour, plate FROM public.vehicles
    WHERE vehicles.driver_id = r.driver_id AND vehicles.status = 'approved' ORDER BY vehicles.updated_at DESC LIMIT 1
  ) v ON true
  WHERE r.id = p_ride_id;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_passenger_ride(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_passenger_ride(uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
