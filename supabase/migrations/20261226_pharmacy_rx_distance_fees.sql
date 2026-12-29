-- Prescription checkout: delivery + service fees should match food/OTC —
-- distance-based delivery + the food service-fee formula on the pharmacist's
-- medication price — instead of the flat quote values. Display uses a fee-quote
-- RPC; accept recomputes the same way so charged == shown == stored.

-- Fee quote for an issued quote at a delivery location (for the checkout display).
CREATE OR REPLACE FUNCTION public.pharmacy_quote_fee_quote(
  p_quote_id uuid,
  p_delivery_lat double precision DEFAULT NULL,
  p_delivery_lng double precision DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE q public.pharmacy_quotes; v_delivery bigint; v_svc bigint;
BEGIN
  SELECT * INTO q FROM public.pharmacy_quotes WHERE id = p_quote_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE='P0002'; END IF;

  v_delivery := public.pharmacy_otc_delivery_cents(q.pharmacy_id, p_delivery_lat, p_delivery_lng);
  IF v_delivery IS NULL THEN
    v_delivery := COALESCE((SELECT default_delivery_cents FROM public.pharmacy_settings WHERE id=1), q.delivery_cents);
  END IF;
  v_svc := public.pharmacy_otc_service_cents(q.patient_cents + v_delivery);

  RETURN jsonb_build_object(
    'subtotal_cents', q.patient_cents,
    'delivery_cents', v_delivery,
    'service_fee_cents', v_svc,
    'total_cents', q.patient_cents + v_delivery + v_svc);
END; $$;

GRANT EXECUTE ON FUNCTION public.pharmacy_quote_fee_quote(uuid, double precision, double precision) TO authenticated;

-- Accept recomputes delivery (distance) + service (food formula) from the
-- medication price, using the chosen delivery coords. Tax folds into service.
CREATE OR REPLACE FUNCTION public.accept_pharmacy_quote(p_quote_id uuid, p_delivery_address text DEFAULT NULL::text, p_delivery_lat double precision DEFAULT NULL::double precision, p_delivery_lng double precision DEFAULT NULL::double precision, p_scheduled_for timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS pharmacy_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE q public.pharmacy_quotes; r public.pharmacy_prescriptions; o public.pharmacy_orders;
  v_lat double precision; v_lng double precision; v_delivery bigint; v_svc bigint;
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

  -- Delivery coords: checkout override wins, else the prescription's own.
  v_lat := COALESCE(p_delivery_lat, r.delivery_lat);
  v_lng := COALESCE(p_delivery_lng, r.delivery_lng);

  -- Distance-based delivery + food-style service on the medication price.
  v_delivery := public.pharmacy_otc_delivery_cents(q.pharmacy_id, v_lat, v_lng);
  IF v_delivery IS NULL THEN
    v_delivery := COALESCE((SELECT default_delivery_cents FROM public.pharmacy_settings WHERE id=1), q.delivery_cents);
  END IF;
  v_svc := public.pharmacy_otc_service_cents(q.patient_cents + v_delivery);

  UPDATE public.pharmacy_quotes SET status='accepted', accepted_at=now(), updated_at=now() WHERE id=p_quote_id;

  INSERT INTO public.pharmacy_orders
    (prescription_id, quote_id, customer_id, pharmacy_id, patient_id, order_kind,
     delivery_address, delivery_lat, delivery_lng, authorized_recipient,
     medication_cents, delivery_cents, service_fee_cents, tax_cents, total_cents, currency,
     status, payment_status, scheduled_for)
  SELECT r.id, q.id, r.customer_id, q.pharmacy_id, r.patient_id, 'prescription',
     COALESCE(NULLIF(btrim(p_delivery_address), ''), r.delivery_address),
     v_lat, v_lng,
     (SELECT full_name FROM public.pharmacy_patient_profiles WHERE id = r.patient_id),
     q.patient_cents, v_delivery, v_svc, 0, q.patient_cents + v_delivery + v_svc, q.currency,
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

NOTIFY pgrst, 'reload schema';
