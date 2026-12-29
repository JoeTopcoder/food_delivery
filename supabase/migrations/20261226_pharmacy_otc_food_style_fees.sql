-- Pharmacy OTC fees calculated the same way as food delivery:
--   • delivery_cents = distance-based (haversine pharmacy→customer) using the same
--     app_config pricing (delivery_base_fee, delivery_per_mile_fee, delivery_base_miles,
--     min_delivery_fee, delivery_max_fee) that the food delivery fee uses.
--   • service_fee_cents = the same platform service-fee formula the food checkout uses
--     (AppConstants.calculateServiceFee): ((base*0.029 + 46.50 + 155.00)/(1-0.029)),
--     capped at 650, charged on (subtotal + delivery). Constants are in JMD → *100 cents.
-- Previously both were flat values from pharmacy_settings.

-- ── Shared helper: distance-based delivery fee (cents) ────────────────────────
CREATE OR REPLACE FUNCTION public.pharmacy_otc_delivery_cents(
  p_pharmacy uuid,
  p_lat double precision,
  p_lng double precision
) RETURNS bigint
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE
  v_plat double precision; v_plng double precision;
  v_base numeric; v_permile numeric; v_basemiles numeric; v_min numeric; v_max numeric;
  v_km double precision; v_miles double precision; v_extra double precision; v_fee numeric;
BEGIN
  IF p_lat IS NULL OR p_lng IS NULL THEN RETURN NULL; END IF;
  SELECT latitude, longitude INTO v_plat, v_plng FROM public.pharmacies WHERE id = p_pharmacy;
  IF v_plat IS NULL OR v_plng IS NULL THEN RETURN NULL; END IF;

  v_base      := COALESCE((SELECT value::numeric FROM public.app_config WHERE key='delivery_base_fee'), 700);
  v_permile   := COALESCE((SELECT value::numeric FROM public.app_config WHERE key='delivery_per_mile_fee'), 310);
  v_basemiles := COALESCE((SELECT value::numeric FROM public.app_config WHERE key='delivery_base_miles'), 1.0);
  v_min       := COALESCE((SELECT value::numeric FROM public.app_config WHERE key='min_delivery_fee'), 700);
  v_max       := COALESCE((SELECT value::numeric FROM public.app_config WHERE key='delivery_max_fee'), 1250);

  -- Haversine distance (km), same as DeliveryFeeService.haversineKm.
  v_km := 6371.0 * 2 * asin( sqrt(
      power(sin(radians(p_lat - v_plat) / 2), 2) +
      cos(radians(v_plat)) * cos(radians(p_lat)) *
      power(sin(radians(p_lng - v_plng) / 2), 2)
  ) );

  v_miles := v_km * 0.621371;                         -- km → miles
  v_extra := GREATEST(0.0, v_miles - v_basemiles);    -- miles beyond the base
  v_fee   := GREATEST(v_base + v_extra * v_permile, v_min);
  IF v_max > 0 THEN v_fee := LEAST(v_fee, v_max); END IF;

  RETURN round(v_fee * 100);  -- JMD → cents
END; $$;

-- ── Shared helper: platform service fee (cents) on a base of (subtotal+delivery) ─
CREATE OR REPLACE FUNCTION public.pharmacy_otc_service_cents(p_base_cents bigint)
RETURNS bigint LANGUAGE sql IMMUTABLE AS $$
  -- ((base*0.029 + 4650 + 15500) / 0.971), capped at 65000 cents (J$650).
  SELECT LEAST(
    round( (GREATEST(p_base_cents, 0) * 0.029 + 4650 + 15500) / 0.971 ),
    65000
  )::bigint;
$$;

-- ── Read-only quote for the checkout/cart UI ─────────────────────────────────
CREATE OR REPLACE FUNCTION public.pharmacy_otc_quote(
  p_pharmacy uuid,
  p_items jsonb,
  p_delivery_lat double precision DEFAULT NULL,
  p_delivery_lng double precision DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE it jsonb; v_prod public.pharmacy_otc_products; v_qty int;
  v_items bigint := 0; v_delivery bigint; v_svc bigint;
BEGIN
  IF p_items IS NOT NULL AND jsonb_typeof(p_items) = 'array' THEN
    FOR it IN SELECT * FROM jsonb_array_elements(p_items) LOOP
      v_qty := GREATEST(COALESCE((it->>'qty')::int, 0), 0);
      IF v_qty <= 0 THEN CONTINUE; END IF;
      SELECT * INTO v_prod FROM public.pharmacy_otc_products
        WHERE id = (it->>'product_id')::uuid AND pharmacy_id = p_pharmacy AND is_active = true;
      IF NOT FOUND THEN CONTINUE; END IF;
      v_items := v_items + (v_prod.price_cents * v_qty);
    END LOOP;
  END IF;

  v_delivery := public.pharmacy_otc_delivery_cents(p_pharmacy, p_delivery_lat, p_delivery_lng);
  IF v_delivery IS NULL THEN
    v_delivery := COALESCE((SELECT default_delivery_cents FROM public.pharmacy_settings WHERE id=1), 0);
  END IF;
  v_svc := public.pharmacy_otc_service_cents(v_items + v_delivery);

  RETURN jsonb_build_object(
    'subtotal_cents', v_items,
    'delivery_cents', v_delivery,
    'service_fee_cents', v_svc,
    'total_cents', v_items + v_delivery + v_svc
  );
END; $$;

-- ── place_pharmacy_otc_order: compute fees the food way ───────────────────────
CREATE OR REPLACE FUNCTION public.place_pharmacy_otc_order(
  p_pharmacy uuid,
  p_items jsonb,
  p_delivery_address text,
  p_delivery_lat double precision DEFAULT NULL,
  p_delivery_lng double precision DEFAULT NULL,
  p_scheduled_for timestamp with time zone DEFAULT NULL
) RETURNS public.pharmacy_orders
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE o public.pharmacy_orders; it jsonb; v_prod public.pharmacy_otc_products;
  v_items bigint := 0; v_qty int; v_delivery bigint; v_svc bigint;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') OR NOT public.pharmacy_flag('pharmacy_otc_enabled') THEN
    RAISE EXCEPTION 'otc_disabled' USING ERRCODE='42501';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'no_items' USING ERRCODE='22023';
  END IF;

  -- Distance-based delivery (food-style); flat fallback when coords unknown.
  v_delivery := public.pharmacy_otc_delivery_cents(p_pharmacy, p_delivery_lat, p_delivery_lng);
  IF v_delivery IS NULL THEN
    v_delivery := COALESCE((SELECT default_delivery_cents FROM public.pharmacy_settings WHERE id=1), 0);
  END IF;

  INSERT INTO public.pharmacy_orders
    (customer_id, pharmacy_id, order_kind, delivery_address, delivery_lat, delivery_lng,
     status, payment_status, scheduled_for)
  VALUES (auth.uid(), p_pharmacy, 'otc', p_delivery_address, p_delivery_lat, p_delivery_lng,
          'awaiting_preparation', 'pending', p_scheduled_for)
  RETURNING * INTO o;

  FOR it IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty := GREATEST(COALESCE((it->>'qty')::int, 0), 0);
    IF v_qty <= 0 THEN CONTINUE; END IF;
    SELECT * INTO v_prod FROM public.pharmacy_otc_products
      WHERE id = (it->>'product_id')::uuid AND pharmacy_id = p_pharmacy AND is_active = true;
    IF NOT FOUND THEN RAISE EXCEPTION 'product_unavailable' USING ERRCODE='22023'; END IF;
    v_items := v_items + (v_prod.price_cents * v_qty);
    INSERT INTO public.pharmacy_order_items (order_id, medication_name, classification, qty, unit_price_cents)
    VALUES (o.id, v_prod.name, v_prod.classification, v_qty, v_prod.price_cents);
  END LOOP;

  IF v_items = 0 THEN RAISE EXCEPTION 'no_valid_items' USING ERRCODE='22023'; END IF;

  -- Service fee on (subtotal + delivery), same formula as food.
  v_svc := public.pharmacy_otc_service_cents(v_items + v_delivery);

  UPDATE public.pharmacy_orders
     SET medication_cents = v_items, delivery_cents = v_delivery, service_fee_cents = v_svc,
         total_cents = v_items + v_delivery + v_svc, updated_at = now()
   WHERE id = o.id RETURNING * INTO o;
  INSERT INTO public.pharmacy_order_status_history (order_id, prev_status, new_status, status_kind, actor_role, reason)
  VALUES (o.id, NULL, 'awaiting_preparation', 'fulfilment', 'customer', 'otc order placed');
  PERFORM public.pharmacy_audit('otc.placed','order', o.id, p_pharmacy, 'customer', 'success',
          jsonb_build_object('total_cents', o.total_cents));
  RETURN o;
END; $function$;

GRANT EXECUTE ON FUNCTION public.pharmacy_otc_delivery_cents(uuid, double precision, double precision) TO authenticated;
GRANT EXECUTE ON FUNCTION public.pharmacy_otc_service_cents(bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.pharmacy_otc_quote(uuid, jsonb, double precision, double precision) TO authenticated;
GRANT EXECUTE ON FUNCTION public.place_pharmacy_otc_order(uuid, jsonb, text, double precision, double precision, timestamptz) TO authenticated;

NOTIFY pgrst, 'reload schema';
