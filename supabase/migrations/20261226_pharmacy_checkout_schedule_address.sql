-- Pharmacy checkout parity with food: persist a scheduled delivery time, and
-- let the customer confirm/override the delivery address (+ coords) at checkout.
-- Prescriptions already carry a delivery address from upload; the checkout may
-- now override it (e.g. the customer picked a different saved address).

ALTER TABLE public.pharmacy_orders
  ADD COLUMN IF NOT EXISTS scheduled_for timestamptz;

-- Drop the old signatures so the new defaulted params don't create an ambiguous
-- overload (PGRST203 when called with the original arg count).
DROP FUNCTION IF EXISTS public.accept_pharmacy_quote(uuid);
DROP FUNCTION IF EXISTS public.place_pharmacy_otc_order(uuid, jsonb, text, double precision, double precision);
DROP FUNCTION IF EXISTS public.place_pharmacy_otc_order(uuid, jsonb, text);

-- ── accept_pharmacy_quote: add optional address/coords/schedule overrides ──────
CREATE OR REPLACE FUNCTION public.accept_pharmacy_quote(
  p_quote_id uuid,
  p_delivery_address text DEFAULT NULL,
  p_delivery_lat double precision DEFAULT NULL,
  p_delivery_lng double precision DEFAULT NULL,
  p_scheduled_for timestamptz DEFAULT NULL
)
 RETURNS pharmacy_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE q public.pharmacy_quotes; r public.pharmacy_prescriptions; o public.pharmacy_orders;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO q FROM public.pharmacy_quotes WHERE id = p_quote_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  SELECT * INTO r FROM public.pharmacy_prescriptions WHERE id = q.prescription_id;
  IF r.customer_id <> auth.uid() THEN RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501'; END IF;
  IF q.status <> 'issued' THEN RAISE EXCEPTION 'quote_not_open' USING ERRCODE = '22023'; END IF;
  IF q.expires_at IS NOT NULL AND q.expires_at < now() THEN
    UPDATE public.pharmacy_quotes SET status='expired', updated_at=now() WHERE id=p_quote_id;
    RAISE EXCEPTION 'quote_expired' USING ERRCODE = '22023';
  END IF;

  UPDATE public.pharmacy_quotes SET status='accepted', accepted_at=now(), updated_at=now() WHERE id=p_quote_id;

  INSERT INTO public.pharmacy_orders
    (prescription_id, quote_id, customer_id, pharmacy_id, patient_id, order_kind,
     delivery_address, delivery_lat, delivery_lng, authorized_recipient,
     medication_cents, delivery_cents, service_fee_cents, tax_cents, total_cents, currency,
     status, payment_status, scheduled_for)
  SELECT r.id, q.id, r.customer_id, q.pharmacy_id, r.patient_id, 'prescription',
     -- Checkout override wins; otherwise the prescription's own address.
     COALESCE(NULLIF(btrim(p_delivery_address), ''), r.delivery_address),
     COALESCE(p_delivery_lat, r.delivery_lat),
     COALESCE(p_delivery_lng, r.delivery_lng),
     (SELECT full_name FROM public.pharmacy_patient_profiles WHERE id = r.patient_id),
     q.patient_cents, q.delivery_cents, q.service_fee_cents, q.tax_cents, q.total_cents, q.currency,
     'awaiting_preparation', 'pending', p_scheduled_for
  RETURNING * INTO o;

  INSERT INTO public.pharmacy_order_items (order_id, quote_item_id, medication_name, classification, qty, unit_price_cents)
  SELECT o.id, i.id, i.medication_name, i.classification, i.qty, i.unit_price_cents
  FROM public.pharmacy_quote_items i WHERE i.quote_id = q.id;

  INSERT INTO public.pharmacy_order_status_history (order_id, prev_status, new_status, status_kind, actor_role, reason)
  VALUES (o.id, NULL, 'awaiting_preparation', 'fulfilment', 'customer', 'quote accepted');
  UPDATE public.pharmacy_prescriptions SET status='completed', updated_at=now() WHERE id=r.id;
  PERFORM public.pharmacy_audit('quote.accepted','order', o.id, o.pharmacy_id, 'customer', 'success',
          jsonb_build_object('total_cents', o.total_cents));
  RETURN o;
END; $function$;

-- ── place_pharmacy_otc_order: add optional schedule (coords already present) ───
CREATE OR REPLACE FUNCTION public.place_pharmacy_otc_order(
  p_pharmacy uuid,
  p_items jsonb,
  p_delivery_address text,
  p_delivery_lat double precision DEFAULT NULL::double precision,
  p_delivery_lng double precision DEFAULT NULL::double precision,
  p_scheduled_for timestamptz DEFAULT NULL
)
 RETURNS pharmacy_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE o public.pharmacy_orders; it jsonb; v_prod public.pharmacy_otc_products;
  v_items bigint := 0; v_qty int; v_delivery bigint; v_svc bigint;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') OR NOT public.pharmacy_flag('pharmacy_otc_enabled') THEN
    RAISE EXCEPTION 'otc_disabled' USING ERRCODE='42501';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'no_items' USING ERRCODE='22023';
  END IF;
  SELECT default_delivery_cents, service_fee_cents INTO v_delivery, v_svc FROM public.pharmacy_settings WHERE id=1;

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

GRANT EXECUTE ON FUNCTION public.accept_pharmacy_quote(uuid, text, double precision, double precision, timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.place_pharmacy_otc_order(uuid, jsonb, text, double precision, double precision, timestamptz) TO authenticated;

NOTIFY pgrst, 'reload schema';
