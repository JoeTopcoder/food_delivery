-- ============================================================================
-- Zone-gate EVERY home restaurant RPC, server-authoritatively.
--
-- The client origin falls back to the Kingston default before the address
-- loads (the account's own lat/lng is NULL), so client-passed coordinates are
-- unreliable. Instead resolve the customer's zone SERVER-SIDE from their
-- DEFAULT address (auth.uid()), and only surface restaurants inside that zone.
-- Customer in no zone, or no zones configured → unchanged (show everything).
--
-- Covers: get_smart_recommendations (Made for You / Because you love),
-- get_hotbite_now_restaurants (HotBite Now), get_hotbite_picks (Featured /
-- Most Ordered …), get_hot_deals (Hot Deals).
-- ============================================================================

-- Zone ids for a user's DEFAULT address (is_default first, else most recent
-- with coordinates). Empty = user has no locatable address / in no zone.
CREATE OR REPLACE FUNCTION public.user_default_zone_ids(p_user uuid)
RETURNS uuid[]
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $$
DECLARE v_lat double precision; v_lng double precision;
BEGIN
  IF p_user IS NULL THEN RETURN ARRAY[]::uuid[]; END IF;
  SELECT latitude, longitude INTO v_lat, v_lng
  FROM public.user_addresses
  WHERE user_id = p_user AND latitude IS NOT NULL AND longitude IS NOT NULL
  ORDER BY is_default DESC NULLS LAST, updated_at DESC NULLS LAST
  LIMIT 1;
  IF v_lat IS NULL OR v_lng IS NULL THEN RETURN ARRAY[]::uuid[]; END IF;
  RETURN public.active_region_ids_for_point(v_lat, v_lng);
END $$;

-- True if a restaurant is inside the user's default-address zone. Fail-open:
-- when the user is in no zone (or the restaurant has no coords) → true.
CREATE OR REPLACE FUNCTION public.restaurant_in_user_zone(p_restaurant uuid, p_user uuid)
RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $$
DECLARE z uuid[]; v_lat double precision; v_lng double precision;
BEGIN
  z := public.user_default_zone_ids(p_user);
  IF array_length(z, 1) IS NULL THEN RETURN true; END IF;
  SELECT latitude, longitude INTO v_lat, v_lng FROM public.restaurants WHERE id = p_restaurant;
  IF v_lat IS NULL OR v_lng IS NULL THEN RETURN true; END IF;
  RETURN EXISTS (SELECT 1 FROM unnest(z) zz WHERE public.point_in_region(v_lat, v_lng, zz));
END $$;

GRANT EXECUTE ON FUNCTION public.user_default_zone_ids(uuid) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.restaurant_in_user_zone(uuid, uuid) TO authenticated, anon;

-- ── 1. Recommendations: zone from default address (not passed coords) ───────
CREATE OR REPLACE FUNCTION public.get_smart_recommendations(
  p_user_id uuid, p_latitude double precision DEFAULT NULL::double precision,
  p_longitude double precision DEFAULT NULL::double precision, p_limit integer DEFAULT 30)
RETURNS TABLE(restaurant_id uuid, restaurant_name text, cuisine_type text, rating double precision,
  image_url text, delivery_fee double precision, estimated_delivery_time integer, is_open boolean,
  distance_km double precision, final_score double precision, section text, reason text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_profile RECORD; v_hour INT; v_top_cuisine TEXT; v_zones uuid[];
BEGIN
  p_user_id := COALESCE(auth.uid(), p_user_id);
  PERFORM public.compute_user_profile(p_user_id);
  SELECT * INTO v_profile FROM public.user_intelligence_profiles WHERE user_id = p_user_id;
  v_hour := EXTRACT(HOUR FROM NOW())::INT;
  SELECT key INTO v_top_cuisine
  FROM jsonb_each_text(COALESCE(v_profile.cuisine_scores, '{}'))
  ORDER BY value::NUMERIC DESC LIMIT 1;

  v_zones := public.user_default_zone_ids(p_user_id);

  RETURN QUERY
  WITH scored AS (
    SELECT
      r.id AS restaurant_id, r.name AS restaurant_name, r.cuisine_type,
      COALESCE(r.rating, 0)::DOUBLE PRECISION AS rating, r.image_url,
      COALESCE(r.delivery_fee, 0)::DOUBLE PRECISION AS delivery_fee,
      r.estimated_delivery_time, r.is_open,
      (CASE WHEN p_latitude IS NOT NULL AND p_longitude IS NOT NULL
           AND r.latitude IS NOT NULL AND r.longitude IS NOT NULL
      THEN ROUND((6371 * acos(LEAST(1.0, GREATEST(-1.0,
            cos(radians(p_latitude)) * cos(radians(r.latitude)) *
            cos(radians(r.longitude) - radians(p_longitude)) +
            sin(radians(p_latitude)) * sin(radians(r.latitude))))))::NUMERIC, 2)
      ELSE 999.0 END)::DOUBLE PRECISION AS distance_km,
      (
        (COALESCE(r.rating, 0) / 5.0) * 0.20
        + CASE WHEN r.cuisine_type IS NOT NULL AND v_profile.cuisine_scores ? r.cuisine_type
          THEN (v_profile.cuisine_scores->>r.cuisine_type)::NUMERIC * 0.25 ELSE 0.05 END
        + CASE WHEN v_profile.price_sensitivity > 0.6 AND COALESCE(r.delivery_fee, 50) < 60 THEN 0.15
          WHEN v_profile.price_sensitivity <= 0.6 THEN 0.10 ELSE 0.05 END
        + CASE WHEN p_latitude IS NOT NULL AND r.latitude IS NOT NULL
          THEN GREATEST(0, 0.15 - (6371 * acos(LEAST(1.0, GREATEST(-1.0,
              cos(radians(p_latitude)) * cos(radians(r.latitude)) *
              cos(radians(r.longitude) - radians(p_longitude)) +
              sin(radians(p_latitude)) * sin(radians(r.latitude))))) / 25.0 * 0.15))
          ELSE 0.05 END
        + CASE
            WHEN v_hour BETWEEN 6 AND 10 AND r.cuisine_type ILIKE '%breakfast%' THEN 0.10
            WHEN v_hour BETWEEN 11 AND 14 AND r.cuisine_type IN ('Fast Food','Bengali','Bangladeshi') THEN 0.08
            WHEN v_hour BETWEEN 20 AND 23 AND r.cuisine_type IN ('Pizza','Fast Food','Chinese') THEN 0.10
            ELSE 0.03 END
        + CASE WHEN COALESCE(r.review_count, 0) > 50 THEN 0.10
               WHEN COALESCE(r.review_count, 0) > 20 THEN 0.07 ELSE 0.03 END
        + CASE WHEN r.is_open THEN 0.05 ELSE -0.20 END
      )::DOUBLE PRECISION AS final_score,
      CASE
        WHEN r.cuisine_type IS NOT NULL AND v_profile.cuisine_scores ? r.cuisine_type
             AND (v_profile.cuisine_scores->>r.cuisine_type)::NUMERIC > 0.3 THEN 'because_you_love'
        WHEN v_profile.deal_sensitivity > 0.6 AND COALESCE(r.delivery_fee, 50) < 40 THEN 'deals_for_you'
        WHEN COALESCE(r.estimated_delivery_time, 60) <= 25 THEN 'quick_delivery'
        ELSE 'for_you' END AS section,
      CASE
        WHEN r.cuisine_type IS NOT NULL AND r.cuisine_type = v_top_cuisine THEN 'Because you love ' || r.cuisine_type
        WHEN COALESCE(r.rating, 0) >= 4.5 THEN 'Highly rated near you'
        WHEN COALESCE(r.estimated_delivery_time, 60) <= 25 THEN 'Quick delivery available'
        ELSE 'Recommended for you' END AS reason
    FROM public.restaurants r
    WHERE r.is_verified = TRUE AND r.is_open = TRUE
      AND COALESCE(r.store_type, 'food') != 'grocery'
      AND (
        array_length(v_zones, 1) IS NULL
        OR (r.latitude IS NOT NULL AND r.longitude IS NOT NULL
            AND EXISTS (SELECT 1 FROM unnest(v_zones) z WHERE public.point_in_region(r.latitude, r.longitude, z)))
      )
  )
  SELECT * FROM scored ORDER BY scored.final_score DESC LIMIT p_limit;
END;
$function$;

-- ── 2. HotBite Now ──────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_hotbite_now_restaurants(
  p_lat double precision DEFAULT NULL::double precision,
  p_lng double precision DEFAULT NULL::double precision,
  p_radius_km double precision DEFAULT 10.0, p_limit integer DEFAULT 20)
RETURNS TABLE(id uuid, name text, image_url text, cuisine_type text, rating numeric,
  review_count integer, estimated_delivery_time integer, hotbite_now_prep_minutes integer,
  avg_prep_minutes numeric, distance_km double precision)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  WITH cz AS (SELECT public.user_default_zone_ids(auth.uid()) AS zones),
  base AS (
    SELECT r.id, r.name, r.image_url, r.cuisine_type, r.rating, r.review_count,
      r.estimated_delivery_time, r.hotbite_now_prep_minutes,
      public.hotbite_now_avg_prep_minutes(r.id) AS avg_prep_minutes,
      CASE WHEN p_lat IS NULL OR p_lng IS NULL OR r.latitude IS NULL OR r.longitude IS NULL THEN NULL
        ELSE 6371.0 * 2 * asin(sqrt(power(sin(radians(r.latitude - p_lat) / 2), 2) +
          cos(radians(p_lat)) * cos(radians(r.latitude)) * power(sin(radians(r.longitude - p_lng) / 2), 2)))
      END AS distance_km,
      COALESCE(NULLIF(r.chain_id, ''), r.id::text) AS grp, r.chain_name
    FROM public.restaurants r
    WHERE r.hotbite_now_enabled = true AND COALESCE(r.is_open, true) = true
      AND COALESCE(r.is_verified, false) = true AND COALESCE(r.store_type, 'food') <> 'grocery'
      AND EXISTS (SELECT 1 FROM public.menus m WHERE m.restaurant_id = r.id AND COALESCE(m.is_available, true) = true)
      AND (
        (SELECT array_length(zones, 1) FROM cz) IS NULL
        OR (r.latitude IS NOT NULL AND r.longitude IS NOT NULL
            AND EXISTS (SELECT 1 FROM cz, unnest(cz.zones) z WHERE public.point_in_region(r.latitude, r.longitude, z)))
      )
  ),
  in_range AS (SELECT * FROM base WHERE distance_km IS NULL OR distance_km <= p_radius_km),
  rep AS (SELECT DISTINCT ON (grp) * FROM in_range ORDER BY grp, distance_km ASC NULLS LAST, hotbite_now_prep_minutes ASC)
  SELECT rep.id, COALESCE(NULLIF(rep.chain_name, ''), rep.name) AS name,
         rep.image_url, rep.cuisine_type, rep.rating, rep.review_count,
         rep.estimated_delivery_time, rep.hotbite_now_prep_minutes, rep.avg_prep_minutes, rep.distance_km
  FROM rep ORDER BY rep.hotbite_now_prep_minutes ASC, rep.rating DESC NULLS LAST
  LIMIT GREATEST(p_limit, 1);
$function$;

-- ── 3. HotBite Picks (Featured / Most Ordered …) ────────────────────────────
CREATE OR REPLACE FUNCTION public.get_hotbite_picks(p_section text DEFAULT NULL::text)
RETURNS TABLE(pick_id uuid, section text, entity_type text, entity_id uuid, name text, image_url text,
  subtitle text, price numeric, sale_price numeric, rating numeric, review_count integer, display_order integer)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT p.id, p.section, p.entity_type, p.entity_id,
    COALESCE(p.title, CASE WHEN p.entity_type IN ('restaurant','grocery_store') THEN r.name ELSE m.name END) AS name,
    CASE WHEN p.entity_type IN ('restaurant','grocery_store') THEN r.image_url ELSE m.image_url END AS image_url,
    CASE WHEN p.entity_type IN ('restaurant','grocery_store') THEN r.cuisine_type ELSE m.category END AS subtitle,
    m.price::numeric AS price,
    CASE WHEN COALESCE(m.discount,0) > 0 THEN (m.price * (1 - m.discount/100.0))::numeric ELSE NULL END AS sale_price,
    CASE WHEN p.entity_type IN ('restaurant','grocery_store') THEN r.rating ELSE m.rating END AS rating,
    CASE WHEN p.entity_type IN ('restaurant','grocery_store') THEN r.review_count ELSE m.review_count END AS review_count,
    p.display_order
  FROM public.hotbite_picks p
  LEFT JOIN public.restaurants r ON p.entity_type IN ('restaurant','grocery_store') AND r.id = p.entity_id
  LEFT JOIN public.menus m ON p.entity_type IN ('menu_item','grocery_product') AND m.id = p.entity_id
  WHERE p.is_active = true
    AND (p.starts_at IS NULL OR p.starts_at <= now())
    AND (p.ends_at   IS NULL OR p.ends_at   >= now())
    AND (p_section IS NULL OR p.section = p_section)
    AND (
      (p.entity_type IN ('restaurant','grocery_store')
         AND r.id IS NOT NULL AND COALESCE(r.is_verified,false) AND COALESCE(r.is_active,true))
      OR (p.entity_type IN ('menu_item','grocery_product') AND m.id IS NOT NULL AND COALESCE(m.is_available,true))
    )
    -- ZONE GATE (caller's default-address zone)
    AND CASE
      WHEN p.entity_type IN ('restaurant','grocery_store') THEN public.restaurant_in_user_zone(p.entity_id, auth.uid())
      WHEN p.entity_type IN ('menu_item','grocery_product') THEN public.restaurant_in_user_zone(m.restaurant_id, auth.uid())
      ELSE true END
  ORDER BY p.section, p.display_order, p.created_at;
$function$;

-- ── 4. Hot Deals ────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_hot_deals(p_limit integer DEFAULT 12, p_grocery boolean DEFAULT false)
RETURNS TABLE(id uuid, restaurant_id uuid, name text, image_url text, restaurant_name text,
  price numeric, sale_price numeric, discount numeric)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  WITH cz AS (SELECT public.user_default_zone_ids(auth.uid()) AS zones),
  deals AS (
    SELECT m.id, m.restaurant_id, m.name, m.image_url, m.price, m.discount, m.rating,
           COALESCE(NULLIF(r.chain_id,''), r.id::text) AS grp,
           COALESCE(NULLIF(r.chain_name,''), r.name)   AS rname
    FROM public.menus m JOIN public.restaurants r ON r.id = m.restaurant_id
    WHERE COALESCE(m.discount, 0) > 0 AND COALESCE(m.is_available, true) = true
      AND COALESCE(r.is_verified, false) = true AND COALESCE(r.is_open, true) = true
      AND (
        (p_grocery = true  AND (COALESCE(r.store_type,'food')='grocery' OR m.product_type='grocery'))
        OR (p_grocery = false AND COALESCE(r.store_type,'food')<>'grocery' AND COALESCE(m.product_type,'food')<>'grocery')
      )
      AND (
        (SELECT array_length(zones, 1) FROM cz) IS NULL
        OR (r.latitude IS NOT NULL AND r.longitude IS NOT NULL
            AND EXISTS (SELECT 1 FROM cz, unnest(cz.zones) z WHERE public.point_in_region(r.latitude, r.longitude, z)))
      )
  ),
  picked AS (
    SELECT DISTINCT ON (grp) * FROM deals
    ORDER BY grp, md5(id::text || (now() AT TIME ZONE 'America/Jamaica')::date::text)
  )
  SELECT id, restaurant_id, name, image_url, rname AS restaurant_name,
         price::numeric, (price * (1 - discount/100.0))::numeric AS sale_price, discount::numeric
  FROM picked ORDER BY discount DESC, rating DESC NULLS LAST LIMIT GREATEST(p_limit, 1);
$function$;

NOTIFY pgrst, 'reload schema';
