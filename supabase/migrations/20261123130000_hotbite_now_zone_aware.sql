-- Make HotBite Now zone-aware too (same gate as listings + recommendations):
-- when the customer's point is inside an active delivery zone, only restaurants
-- inside the SAME zone(s) qualify; outside any zone → unchanged (radius only).
CREATE OR REPLACE FUNCTION public.get_hotbite_now_restaurants(
  p_lat double precision DEFAULT NULL::double precision,
  p_lng double precision DEFAULT NULL::double precision,
  p_radius_km double precision DEFAULT 10.0, p_limit integer DEFAULT 20)
RETURNS TABLE(id uuid, name text, image_url text, cuisine_type text, rating numeric,
  review_count integer, estimated_delivery_time integer, hotbite_now_prep_minutes integer,
  avg_prep_minutes numeric, distance_km double precision)
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  WITH cz AS (
    SELECT CASE WHEN p_lat IS NULL OR p_lng IS NULL THEN ARRAY[]::uuid[]
                ELSE public.active_region_ids_for_point(p_lat, p_lng) END AS zones
  ),
  base AS (
    SELECT
      r.id, r.name, r.image_url, r.cuisine_type, r.rating, r.review_count,
      r.estimated_delivery_time, r.hotbite_now_prep_minutes,
      public.hotbite_now_avg_prep_minutes(r.id) AS avg_prep_minutes,
      CASE
        WHEN p_lat IS NULL OR p_lng IS NULL
             OR r.latitude IS NULL OR r.longitude IS NULL THEN NULL
        ELSE 6371.0 * 2 * asin(sqrt(
          power(sin(radians(r.latitude - p_lat) / 2), 2) +
          cos(radians(p_lat)) * cos(radians(r.latitude)) *
          power(sin(radians(r.longitude - p_lng) / 2), 2)
        ))
      END AS distance_km,
      COALESCE(NULLIF(r.chain_id, ''), r.id::text) AS grp,
      r.chain_name
    FROM public.restaurants r
    WHERE r.hotbite_now_enabled = true
      AND COALESCE(r.is_open, true) = true
      AND COALESCE(r.is_verified, false) = true
      AND COALESCE(r.store_type, 'food') <> 'grocery'
      AND EXISTS (
        SELECT 1 FROM public.menus m
        WHERE m.restaurant_id = r.id
          AND COALESCE(m.is_available, true) = true
      )
      -- ZONE GATE
      AND (
        (SELECT array_length(zones, 1) FROM cz) IS NULL
        OR (r.latitude IS NOT NULL AND r.longitude IS NOT NULL
            AND EXISTS (SELECT 1 FROM cz, unnest(cz.zones) z
                        WHERE public.point_in_region(r.latitude, r.longitude, z)))
      )
  ),
  in_range AS (
    SELECT * FROM base
    WHERE distance_km IS NULL OR distance_km <= p_radius_km
  ),
  rep AS (
    SELECT DISTINCT ON (grp) *
    FROM in_range
    ORDER BY grp, distance_km ASC NULLS LAST, hotbite_now_prep_minutes ASC
  )
  SELECT rep.id,
         COALESCE(NULLIF(rep.chain_name, ''), rep.name) AS name,
         rep.image_url, rep.cuisine_type, rep.rating, rep.review_count,
         rep.estimated_delivery_time, rep.hotbite_now_prep_minutes,
         rep.avg_prep_minutes, rep.distance_km
  FROM rep
  ORDER BY rep.hotbite_now_prep_minutes ASC, rep.rating DESC NULLS LAST
  LIMIT GREATEST(p_limit, 1);
$function$;

NOTIFY pgrst, 'reload schema';
