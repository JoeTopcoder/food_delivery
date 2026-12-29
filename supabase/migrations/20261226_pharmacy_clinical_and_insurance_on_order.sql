-- 1) Capture allergies + other current medicines per prescription so the
--    pharmacist can see them at review time. Clinical notes, free text.
ALTER TABLE pharmacy_prescriptions
  ADD COLUMN IF NOT EXISTS allergies           text,
  ADD COLUMN IF NOT EXISTS current_medications text;

-- 2) Let a customer optionally attach a saved health card (insurance) to an
--    order so the pharmacy can apply the benefit. Nullable = not using one.
ALTER TABLE pharmacy_orders
  ADD COLUMN IF NOT EXISTS insurance_id uuid REFERENCES pharmacy_patient_insurance(id);

-- 3) Surface allergies + current medicines (and insurance) in the review detail.
CREATE OR REPLACE FUNCTION public.pharmacy_prescription_detail(p_prescription_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE r public.pharmacy_prescriptions; v_patient jsonb; v_docs jsonb;
BEGIN
  SELECT * INTO r FROM public.pharmacy_prescriptions WHERE id = p_prescription_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF NOT (r.customer_id = auth.uid()
          OR (r.pharmacy_id IS NOT NULL AND public.can_manage_pharmacy(r.pharmacy_id))
          OR public.is_admin()) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  SELECT to_jsonb(p) INTO v_patient FROM (
    SELECT full_name, date_of_birth, relationship, contact_phone
    FROM public.pharmacy_patient_profiles WHERE id = r.patient_id) p;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', d.id, 'page_no', d.page_no,
           'content_type', d.content_type) ORDER BY d.page_no), '[]'::jsonb)
    INTO v_docs FROM public.pharmacy_prescription_documents d
   WHERE d.prescription_id = p_prescription_id;
  RETURN jsonb_build_object(
    'id', r.id,
    'reference_no', r.reference_no,
    'status', r.status,
    'customer_id', r.customer_id,
    'delivery_address', r.delivery_address,
    'submitted_at', r.submitted_at,
    'patient_attested', r.patient_attested,
    'reject_reason', r.reject_reason,
    'allergies', r.allergies,
    'current_medications', r.current_medications,
    'patient', v_patient,
    'documents', v_docs);
END; $function$;

-- 4) OTC placement gains an optional insurance id (validated to the caller).
--    Drop the previous 6-arg overload so PostgREST never sees two candidates.
DROP FUNCTION IF EXISTS public.place_pharmacy_otc_order(
  uuid, jsonb, text, double precision, double precision, timestamp with time zone);

CREATE OR REPLACE FUNCTION public.place_pharmacy_otc_order(
  p_pharmacy uuid, p_items jsonb, p_delivery_address text,
  p_delivery_lat double precision DEFAULT NULL::double precision,
  p_delivery_lng double precision DEFAULT NULL::double precision,
  p_scheduled_for timestamp with time zone DEFAULT NULL::timestamp with time zone,
  p_insurance_id uuid DEFAULT NULL::uuid)
 RETURNS pharmacy_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE o public.pharmacy_orders; it jsonb; v_prod public.pharmacy_otc_products;
  v_items bigint := 0; v_qty int; v_delivery bigint; v_svc bigint; v_ins uuid;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') OR NOT public.pharmacy_flag('pharmacy_otc_enabled') THEN
    RAISE EXCEPTION 'otc_disabled' USING ERRCODE='42501';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'no_items' USING ERRCODE='22023';
  END IF;

  -- Only attach the health card if it belongs to the caller.
  IF p_insurance_id IS NOT NULL THEN
    SELECT id INTO v_ins FROM public.pharmacy_patient_insurance
      WHERE id = p_insurance_id AND account_user_id = auth.uid();
  END IF;

  v_delivery := public.pharmacy_otc_delivery_cents(p_pharmacy, p_delivery_lat, p_delivery_lng);
  IF v_delivery IS NULL THEN
    v_delivery := COALESCE((SELECT default_delivery_cents FROM public.pharmacy_settings WHERE id=1), 0);
  END IF;

  INSERT INTO public.pharmacy_orders
    (customer_id, pharmacy_id, order_kind, delivery_address, delivery_lat, delivery_lng,
     status, payment_status, scheduled_for, insurance_id)
  VALUES (auth.uid(), p_pharmacy, 'otc', p_delivery_address, p_delivery_lat, p_delivery_lng,
          'awaiting_preparation', 'pending', p_scheduled_for, v_ins)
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

GRANT EXECUTE ON FUNCTION public.place_pharmacy_otc_order(uuid, jsonb, text, double precision, double precision, timestamp with time zone, uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
