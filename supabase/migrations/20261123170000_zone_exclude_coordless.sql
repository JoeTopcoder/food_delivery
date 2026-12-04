-- Zone gate must FAIL CLOSED for restaurants with unknown coordinates: a zoned
-- customer should not see a store whose location can't be confirmed in-zone.
-- Previously restaurant_in_user_zone returned true for coordless restaurants,
-- so "Good Hour" (no coords, a Kingston store) leaked into Portmore's Picks /
-- Order Again. (Recommendations / HotBite Now / Hot Deals already required
-- non-null coords, so only this helper needed the change.)
CREATE OR REPLACE FUNCTION public.restaurant_in_user_zone(p_restaurant uuid, p_user uuid)
RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $$
DECLARE z uuid[]; v_lat double precision; v_lng double precision;
BEGIN
  z := public.user_default_zone_ids(p_user);
  IF array_length(z, 1) IS NULL THEN RETURN true; END IF;  -- user in no zone → allow all
  SELECT latitude, longitude INTO v_lat, v_lng FROM public.restaurants WHERE id = p_restaurant;
  IF v_lat IS NULL OR v_lng IS NULL THEN RETURN false; END IF; -- zoned + unknown location → exclude
  RETURN EXISTS (SELECT 1 FROM unnest(z) zz WHERE public.point_in_region(v_lat, v_lng, zz));
END $$;

-- Backfill the one coordless store so it still shows in its real (Kingston)
-- zone: 83 Constant Spring Road, Kingston.
UPDATE public.restaurants
SET latitude = 18.0255, longitude = -76.7985, updated_at = now()
WHERE name = 'Good Hour' AND latitude IS NULL;

NOTIFY pgrst, 'reload schema';
