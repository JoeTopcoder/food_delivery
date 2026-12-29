-- HotBite Rides — let a passenger see the NAME + CAR details of drivers who have
-- offered on their ride (legacy "Choose Your Driver" screen).
--
-- The customer app was reading drivers/users directly to enrich the offer list,
-- but RLS (correctly) stops a customer from reading another user's rows, so every
-- card fell back to "Driver / New / Vehicle". This SECURITY DEFINER RPC returns
-- just the offered drivers' public card info, gated to the ride's owner.

CREATE OR REPLACE FUNCTION public.rides_offer_driver_cards(p_ride_id uuid)
 RETURNS TABLE(
   driver_id uuid, driver_name text, driver_rating numeric, driver_trips integer,
   vehicle_type text, vehicle_make text, vehicle_model text,
   vehicle_color text, plate_number text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_owner uuid;
BEGIN
  SELECT customer_id INTO v_owner FROM public.ride_requests WHERE id = p_ride_id;
  IF v_owner IS NULL OR v_owner IS DISTINCT FROM auth.uid() THEN
    RETURN; -- not the owner (or no such ride): expose nothing
  END IF;

  RETURN QUERY
  SELECT d.id,
         COALESCE(NULLIF(TRIM(u.name), ''), SPLIT_PART(u.email, '@', 1), 'Driver'),
         d.rating::numeric,
         d.completed_deliveries,
         COALESCE(NULLIF(d.vehicle_type,  ''), v.vehicle_class, ''),
         COALESCE(NULLIF(d.vehicle_make,   ''), v.make,  ''),
         COALESCE(NULLIF(d.vehicle_model,  ''), v.model, ''),
         COALESCE(NULLIF(d.vehicle_color,  ''), v.colour, ''),
         COALESCE(NULLIF(d.plate_number,   ''), v.plate,  '')
  FROM public.ride_driver_requests r
  JOIN public.drivers d ON d.id = r.driver_id
  LEFT JOIN public.users u ON u.id = d.user_id
  LEFT JOIN LATERAL (
    SELECT make, model, colour, plate, vehicle_class
    FROM public.vehicles
    WHERE vehicles.driver_id = d.id AND vehicles.status = 'approved'
    ORDER BY vehicles.updated_at DESC LIMIT 1
  ) v ON true
  WHERE r.ride_id = p_ride_id
    AND r.status IN ('offered', 'pending');
END;
$function$;

GRANT EXECUTE ON FUNCTION public.rides_offer_driver_cards(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
