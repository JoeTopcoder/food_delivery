-- HotBite Rides — let the driver app restore its real online state on open.
-- The bidding screen's online toggle was local-only, so it always showed
-- "Offline" even when driver_availability.is_online was true — and the request
-- feed only polls while the toggle is on, so the driver saw no ride requests.

CREATE OR REPLACE FUNCTION public.rides_my_presence()
RETURNS TABLE (is_online boolean, area_id text, has_job boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_drv uuid := public.current_driver_id();
BEGIN
  IF v_drv IS NULL THEN RETURN; END IF;
  RETURN QUERY
  SELECT av.is_online, av.area_id, av.current_job_id IS NOT NULL
  FROM public.driver_availability av
  WHERE av.driver_id = v_drv;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rides_my_presence() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_my_presence() TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
