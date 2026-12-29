-- ============================================================================
-- HotBite Rides — Phase 11: passenger rates driver after a completed ride.
--   rate_ride(ride, stars, tags, comment) — owner-gated, one rating per ride
--   per rater (idempotent upsert), writes ride_ratings (role passenger_to_driver).
-- ============================================================================

CREATE OR REPLACE FUNCTION public.rate_ride(
  p_ride_id uuid, p_stars integer, p_tags text[], p_comment text
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_owner uuid; v_drv uuid; v_ratee uuid; v_status text;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  IF p_stars IS NULL OR p_stars < 1 OR p_stars > 5 THEN RAISE EXCEPTION 'stars_out_of_range'; END IF;

  SELECT customer_id, driver_id, ride_status INTO v_owner, v_drv, v_status
    FROM public.ride_requests WHERE id = p_ride_id;
  IF v_owner IS NULL THEN RAISE EXCEPTION 'ride_not_found'; END IF;
  IF v_owner <> v_uid THEN RAISE EXCEPTION 'not_your_ride'; END IF;
  IF v_status <> 'ride_completed' THEN RAISE EXCEPTION 'ride_not_completed'; END IF;

  SELECT user_id INTO v_ratee FROM public.drivers WHERE id = v_drv;

  -- One rating per ride per rater.
  DELETE FROM public.ride_ratings WHERE ride_id = p_ride_id AND rater_id = v_uid;
  INSERT INTO public.ride_ratings (ride_id, rater_id, ratee_id, role, stars, tags, comment)
  VALUES (p_ride_id, v_uid, v_ratee, 'passenger_rates_driver', p_stars, COALESCE(p_tags, '{}'), p_comment);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rate_ride(uuid,integer,text[],text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rate_ride(uuid,integer,text[],text) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
