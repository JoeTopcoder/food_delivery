-- ============================================================================
-- Make smart recommendations ZONE-AWARE.
--
-- get_smart_recommendations scored EVERY verified+open restaurant and returned
-- the top 30 by score (distance was only a tiny scoring term, no hard gate), so
-- a Portmore customer got Kingston restaurants in "Recommended for you" /
-- "Because you love …". The browse listings already zone-filter client-side;
-- this makes the server recommendation engine agree: when the customer's point
-- is inside an active delivery zone, only restaurants inside the SAME zone(s)
-- are considered; outside any zone, behaviour is unchanged (radius as before).
--
-- Reusable geo helpers added here (shared by any RPC that needs point-in-zone).
-- ============================================================================

-- Ray-casting point-in-polygon over a [{lat,lng},…] jsonb ring.
CREATE OR REPLACE FUNCTION public.point_in_jsonb_polygon(
  p_lat double precision, p_lng double precision, poly jsonb)
RETURNS boolean
LANGUAGE plpgsql IMMUTABLE
AS $$
DECLARE
  n int; i int; j int; inside boolean := false;
  xi double precision; yi double precision; xj double precision; yj double precision;
BEGIN
  IF poly IS NULL THEN RETURN false; END IF;
  n := jsonb_array_length(poly);
  IF n < 3 THEN RETURN false; END IF;
  j := n - 1;
  FOR i IN 0..n-1 LOOP
    xi := (poly->i->>'lng')::double precision; yi := (poly->i->>'lat')::double precision;
    xj := (poly->j->>'lng')::double precision; yj := (poly->j->>'lat')::double precision;
    IF ((yi > p_lat) <> (yj > p_lat)) AND
       (p_lng < (xj - xi) * (p_lat - yi) / NULLIF(yj - yi, 0) + xi) THEN
      inside := NOT inside;
    END IF;
    j := i;
  END LOOP;
  RETURN inside;
END $$;

-- Whether (lat,lng) falls inside a given region: its polygon when it has one,
-- otherwise its centre+radius circle.
CREATE OR REPLACE FUNCTION public.point_in_region(
  p_lat double precision, p_lng double precision, p_region_id uuid)
RETURNS boolean
LANGUAGE plpgsql STABLE
AS $$
DECLARE r public.delivery_regions;
BEGIN
  SELECT * INTO r FROM public.delivery_regions WHERE id = p_region_id;
  IF NOT FOUND THEN RETURN false; END IF;
  IF r.polygon IS NOT NULL AND jsonb_array_length(r.polygon) >= 3 THEN
    RETURN public.point_in_jsonb_polygon(p_lat, p_lng, r.polygon);
  END IF;
  RETURN (6371 * acos(LEAST(1.0, GREATEST(-1.0,
            cos(radians(p_lat)) * cos(radians(r.latitude)) *
            cos(radians(r.longitude) - radians(p_lng)) +
            sin(radians(p_lat)) * sin(radians(r.latitude))))))
         <= COALESCE(r.radius_km, 10);
END $$;

-- Active region ids whose area contains the point (empty array = in no zone).
CREATE OR REPLACE FUNCTION public.active_region_ids_for_point(
  p_lat double precision, p_lng double precision)
RETURNS uuid[]
LANGUAGE sql STABLE
AS $$
  SELECT COALESCE(array_agg(dr.id), ARRAY[]::uuid[])
  FROM public.delivery_regions dr
  WHERE dr.is_active
    AND public.point_in_region(p_lat, p_lng, dr.id);
$$;

GRANT EXECUTE ON FUNCTION public.point_in_jsonb_polygon(double precision, double precision, jsonb) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.point_in_region(double precision, double precision, uuid) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.active_region_ids_for_point(double precision, double precision) TO authenticated, anon;

-- ── Patch the recommender: add the zone gate to the scored CTE ──────────────
CREATE OR REPLACE FUNCTION public.get_smart_recommendations(
  p_user_id uuid, p_latitude double precision DEFAULT NULL::double precision,
  p_longitude double precision DEFAULT NULL::double precision, p_limit integer DEFAULT 30)
RETURNS TABLE(restaurant_id uuid, restaurant_name text, cuisine_type text, rating double precision,
  image_url text, delivery_fee double precision, estimated_delivery_time integer, is_open boolean,
  distance_km double precision, final_score double precision, section text, reason text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_profile RECORD;
  v_hour INT;
  v_top_cuisine TEXT;
  v_zones uuid[] := ARRAY[]::uuid[];
BEGIN
  p_user_id := COALESCE(auth.uid(), p_user_id);  -- pin to caller (IDOR fix)
  PERFORM public.compute_user_profile(p_user_id);

  SELECT * INTO v_profile
  FROM public.user_intelligence_profiles
  WHERE user_id = p_user_id;

  v_hour := EXTRACT(HOUR FROM NOW())::INT;

  SELECT key INTO v_top_cuisine
  FROM jsonb_each_text(COALESCE(v_profile.cuisine_scores, '{}'))
  ORDER BY value::NUMERIC DESC
  LIMIT 1;

  -- Which delivery zone(s) is the customer in? (empty = in no zone)
  IF p_latitude IS NOT NULL AND p_longitude IS NOT NULL THEN
    v_zones := public.active_region_ids_for_point(p_latitude, p_longitude);
  END IF;

  RETURN QUERY
  WITH scored AS (
    SELECT
      r.id AS restaurant_id,
      r.name AS restaurant_name,
      r.cuisine_type,
      COALESCE(r.rating, 0)::DOUBLE PRECISION AS rating,
      r.image_url,
      COALESCE(r.delivery_fee, 0)::DOUBLE PRECISION AS delivery_fee,
      r.estimated_delivery_time,
      r.is_open,
      (CASE WHEN p_latitude IS NOT NULL AND p_longitude IS NOT NULL
           AND r.latitude IS NOT NULL AND r.longitude IS NOT NULL
      THEN ROUND((
        6371 * acos(
          LEAST(1.0, GREATEST(-1.0,
            cos(radians(p_latitude)) * cos(radians(r.latitude)) *
            cos(radians(r.longitude) - radians(p_longitude)) +
            sin(radians(p_latitude)) * sin(radians(r.latitude))
          ))
        )
      )::NUMERIC, 2)
      ELSE 999.0
      END)::DOUBLE PRECISION AS distance_km,
      (
        (COALESCE(r.rating, 0) / 5.0) * 0.20
        + CASE WHEN r.cuisine_type IS NOT NULL
               AND v_profile.cuisine_scores ? r.cuisine_type
          THEN (v_profile.cuisine_scores->>r.cuisine_type)::NUMERIC * 0.25
          ELSE 0.05 END
        + CASE WHEN v_profile.price_sensitivity > 0.6
               AND COALESCE(r.delivery_fee, 50) < 60 THEN 0.15
          WHEN v_profile.price_sensitivity <= 0.6 THEN 0.10
          ELSE 0.05 END
        + CASE WHEN p_latitude IS NOT NULL AND r.latitude IS NOT NULL
          THEN GREATEST(0, 0.15 - (
            6371 * acos(LEAST(1.0, GREATEST(-1.0,
              cos(radians(p_latitude)) * cos(radians(r.latitude)) *
              cos(radians(r.longitude) - radians(p_longitude)) +
              sin(radians(p_latitude)) * sin(radians(r.latitude))
            ))) / 25.0 * 0.15))
          ELSE 0.05 END
        + CASE
            WHEN v_hour BETWEEN 6 AND 10 AND r.cuisine_type ILIKE '%breakfast%' THEN 0.10
            WHEN v_hour BETWEEN 11 AND 14 AND r.cuisine_type IN ('Fast Food','Bengali','Bangladeshi') THEN 0.08
            WHEN v_hour BETWEEN 20 AND 23 AND r.cuisine_type IN ('Pizza','Fast Food','Chinese') THEN 0.10
            ELSE 0.03 END
        + CASE WHEN COALESCE(r.review_count, 0) > 50 THEN 0.10
               WHEN COALESCE(r.review_count, 0) > 20 THEN 0.07
               ELSE 0.03 END
        + CASE WHEN r.is_open THEN 0.05 ELSE -0.20 END
      )::DOUBLE PRECISION AS final_score,
      CASE
        WHEN r.cuisine_type IS NOT NULL
             AND v_profile.cuisine_scores ? r.cuisine_type
             AND (v_profile.cuisine_scores->>r.cuisine_type)::NUMERIC > 0.3
        THEN 'because_you_love'
        WHEN v_profile.deal_sensitivity > 0.6
             AND COALESCE(r.delivery_fee, 50) < 40
        THEN 'deals_for_you'
        WHEN COALESCE(r.estimated_delivery_time, 60) <= 25
        THEN 'quick_delivery'
        ELSE 'for_you'
      END AS section,
      CASE
        WHEN r.cuisine_type IS NOT NULL AND r.cuisine_type = v_top_cuisine
        THEN 'Because you love ' || r.cuisine_type
        WHEN COALESCE(r.rating, 0) >= 4.5 THEN 'Highly rated near you'
        WHEN COALESCE(r.estimated_delivery_time, 60) <= 25 THEN 'Quick delivery available'
        ELSE 'Recommended for you'
      END AS reason
    FROM public.restaurants r
    WHERE r.is_verified = TRUE
      AND r.is_open = TRUE
      AND COALESCE(r.store_type, 'food') != 'grocery'
      -- ZONE GATE: if the customer is inside a delivery zone, only recommend
      -- restaurants inside the SAME zone(s). Outside any zone → unchanged.
      AND (
        array_length(v_zones, 1) IS NULL
        OR (r.latitude IS NOT NULL AND r.longitude IS NOT NULL
            AND EXISTS (
              SELECT 1 FROM unnest(v_zones) z
              WHERE public.point_in_region(r.latitude, r.longitude, z)
            ))
      )
  )
  SELECT * FROM scored
  ORDER BY scored.final_score DESC
  LIMIT p_limit;
END;
$function$;

NOTIFY pgrst, 'reload schema';
