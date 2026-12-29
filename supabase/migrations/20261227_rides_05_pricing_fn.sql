-- ============================================================================
-- HotBite Rides — Phase 3 (core): server-authoritative pricing.
-- rides_price_quote() is the ONLY place official fare + floor are computed.
-- Distance is supplied by a trusted server caller (edge function computing it
-- from the maps provider) — never by the app. Returns the active fare rule id so
-- the ride can snapshot it. Money in cents.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.rides_price_quote(
  p_area_id       text,
  p_vehicle_class text,
  p_distance_km   numeric
)
RETURNS TABLE (
  fare_rule_id        uuid,
  official_fare_cents integer,
  floor_cents         integer,
  base_cents          integer,
  per_km_cents        integer,
  currency_code       text,
  launch_ready        boolean
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  r            public.fare_rules%ROWTYPE;
  v_billable_km numeric;
  v_official   numeric;
  v_rounding   integer;
BEGIN
  IF p_distance_km IS NULL OR p_distance_km < 0 THEN
    RAISE EXCEPTION 'invalid_distance';
  END IF;

  SELECT * INTO r FROM public.fare_rules
   WHERE area_id = p_area_id
     AND vehicle_class = COALESCE(p_vehicle_class, 'standard')
     AND is_active = true
     AND now() >= effective_from
     AND (effective_to IS NULL OR now() < effective_to)
   ORDER BY effective_from DESC
   LIMIT 1;

  -- Fall back to the newest rule (even if inactive) so quoting works in staging
  -- before launch; launch_ready tells the caller whether it may actually book.
  IF r.id IS NULL THEN
    SELECT * INTO r FROM public.fare_rules
     WHERE area_id = p_area_id AND vehicle_class = COALESCE(p_vehicle_class,'standard')
     ORDER BY effective_from DESC LIMIT 1;
  END IF;

  IF r.id IS NULL THEN
    RAISE EXCEPTION 'no_fare_rule_for_area';
  END IF;

  -- Billable distance: optionally the first km is included in the base fare.
  v_billable_km := p_distance_km;
  IF r.first_km_included THEN
    v_billable_km := GREATEST(0, p_distance_km - 1);
  END IF;

  v_official := r.base_cents + (r.per_km_cents * v_billable_km);

  -- Round UP to the configured increment (e.g. nearest cent / nearest $ in cents).
  v_rounding := GREATEST(1, r.rounding_cents);
  v_official := CEIL(v_official / v_rounding) * v_rounding;

  fare_rule_id        := r.id;
  official_fare_cents := v_official::integer;
  -- floor_percent may be NULL until an admin sets it → not launch ready.
  floor_cents         := CASE WHEN r.floor_percent IS NULL THEN NULL
                              ELSE FLOOR(v_official * r.floor_percent / 100.0)::integer END;
  base_cents          := r.base_cents;
  per_km_cents        := r.per_km_cents;
  currency_code       := r.currency_code;
  launch_ready        := (r.is_active AND r.approved_by IS NOT NULL AND r.floor_percent IS NOT NULL);
  RETURN NEXT;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.rides_price_quote(text,text,numeric) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.rides_price_quote(text,text,numeric) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
