-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║ PHARMACIST SHIFT CONTROL — PHASE 4: GATE EXISTING PRESCRIPTION WRITES     ║
-- ║ Adds assert_active_pharmacist_shift(pharmacy_id) to every PHARMACIST      ║
-- ║ decision RPC. Customer RPCs (submit/accept/refill) are untouched.         ║
-- ║ When a pharmacy's shift_enforcement_enabled=false the gate falls back to  ║
-- ║ is_verified_pharmacist, so behaviour is unchanged until go-live.          ║
-- ╚══════════════════════════════════════════════════════════════════════════╝

-- capture which shift a decision was made under (audit, per spec §8 events)
ALTER TABLE public.pharmacy_prescription_reviews ADD COLUMN IF NOT EXISTS shift_id uuid;

-- ── review_pharmacy_prescription (verify / reject / info) ────────────────────
CREATE OR REPLACE FUNCTION public.review_pharmacy_prescription(p_prescription_id uuid, p_decision text, p_internal_note text DEFAULT NULL::text, p_prescriber_verified boolean DEFAULT false)
 RETURNS pharmacy_prescriptions
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE r public.pharmacy_prescriptions; v_new text; v_shift uuid;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO r FROM public.pharmacy_prescriptions WHERE id = p_prescription_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF r.pharmacy_id IS NULL OR NOT public.is_verified_pharmacist(r.pharmacy_id) THEN
    PERFORM public.pharmacy_audit('prescription.review','prescription', p_prescription_id, r.pharmacy_id, 'pharmacist', 'denied', NULL);
    RAISE EXCEPTION 'not_verified_pharmacist' USING ERRCODE = '42501';
  END IF;
  v_shift := public.assert_active_pharmacist_shift(r.pharmacy_id);  -- SHIFT GATE
  IF r.status NOT IN ('submitted','under_review','info_required','verification_pending') THEN
    RAISE EXCEPTION 'invalid_state' USING ERRCODE = '22023';
  END IF;
  v_new := CASE p_decision
             WHEN 'verified' THEN 'verified'
             WHEN 'rejected' THEN 'rejected'
             WHEN 'info_required' THEN 'info_required'
             WHEN 'clarification' THEN 'info_required'
             ELSE NULL END;
  IF v_new IS NULL THEN RAISE EXCEPTION 'bad_decision' USING ERRCODE = '22023'; END IF;

  INSERT INTO public.pharmacy_prescription_reviews
    (prescription_id, pharmacist_id, decision, internal_note, prescriber_verified, shift_id)
  VALUES (p_prescription_id, auth.uid(),
          CASE WHEN p_decision='clarification' THEN 'clarification' ELSE p_decision END,
          p_internal_note, p_prescriber_verified, v_shift);

  UPDATE public.pharmacy_prescriptions
     SET status = v_new, assigned_pharmacist = auth.uid(),
         reject_reason = CASE WHEN v_new='rejected' THEN p_internal_note ELSE reject_reason END,
         updated_at = now()
   WHERE id = p_prescription_id RETURNING * INTO r;

  INSERT INTO public.pharmacy_prescription_status_history (prescription_id, prev_status, new_status, actor_role, reason)
  VALUES (p_prescription_id, r.status, v_new, 'pharmacist', p_decision);
  PERFORM public.pharmacy_audit('prescription.'||v_new,'prescription', p_prescription_id, r.pharmacy_id, 'pharmacist', 'success',
    jsonb_build_object('shift_id', v_shift));
  RETURN r;
END; $function$;

-- ── issue_pharmacy_quote (pricing) ──────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.issue_pharmacy_quote(p_prescription_id uuid, p_items jsonb, p_insurance_cents bigint DEFAULT 0, p_nhf_cents bigint DEFAULT 0, p_delivery_cents bigint DEFAULT NULL::bigint, p_service_fee_cents bigint DEFAULT NULL::bigint, p_tax_cents bigint DEFAULT 0, p_prep_mins integer DEFAULT NULL::integer)
 RETURNS pharmacy_quotes
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE
  r public.pharmacy_prescriptions; q public.pharmacy_quotes;
  v_ver int; v_med bigint := 0; v_patient bigint; v_delivery bigint; v_svc bigint;
  v_ttl int; it jsonb; v_class text;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO r FROM public.pharmacy_prescriptions WHERE id = p_prescription_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF r.pharmacy_id IS NULL OR NOT public.is_verified_pharmacist(r.pharmacy_id) THEN
    PERFORM public.pharmacy_audit('quote.issue','prescription', p_prescription_id, r.pharmacy_id, 'pharmacist', 'denied', NULL);
    RAISE EXCEPTION 'not_verified_pharmacist' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_active_pharmacist_shift(r.pharmacy_id);  -- SHIFT GATE
  IF r.status NOT IN ('verified','quotation_issued') THEN
    RAISE EXCEPTION 'must_be_verified_first' USING ERRCODE = '22023';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'no_items' USING ERRCODE = '22023';
  END IF;

  SELECT quote_ttl_minutes,
         COALESCE(p_delivery_cents, default_delivery_cents),
         COALESCE(p_service_fee_cents, service_fee_cents)
    INTO v_ttl, v_delivery, v_svc FROM public.pharmacy_settings WHERE id = 1;

  FOR it IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_class := COALESCE(it->>'classification','prescription_only');
    IF v_class = 'prohibited' THEN RAISE EXCEPTION 'prohibited_item' USING ERRCODE = '22023'; END IF;
    IF v_class = 'controlled' AND NOT public.pharmacy_flag('pharmacy_controlled_medications_enabled') THEN
      RAISE EXCEPTION 'controlled_disabled' USING ERRCODE = '22023'; END IF;
    IF v_class = 'cold_chain' AND NOT public.pharmacy_flag('pharmacy_cold_chain_enabled') THEN
      RAISE EXCEPTION 'cold_chain_disabled' USING ERRCODE = '22023'; END IF;
    v_med := v_med + (COALESCE((it->>'unit_price_cents')::bigint,0) * COALESCE((it->>'qty')::int,0));
  END LOOP;

  v_patient := GREATEST(v_med - GREATEST(p_insurance_cents,0) - GREATEST(p_nhf_cents,0), 0);
  v_ver := COALESCE((SELECT max(version) FROM public.pharmacy_quotes WHERE prescription_id = p_prescription_id), 0) + 1;

  INSERT INTO public.pharmacy_quotes
    (prescription_id, pharmacy_id, version, status, medication_cents, insurance_cents, nhf_cents,
     patient_cents, delivery_cents, service_fee_cents, tax_cents, total_cents, prep_estimate_mins,
     issued_by, approved_by_pharmacist, expires_at, issued_at)
  VALUES (p_prescription_id, r.pharmacy_id, v_ver, 'issued', v_med, GREATEST(p_insurance_cents,0),
     GREATEST(p_nhf_cents,0), v_patient, v_delivery, v_svc, GREATEST(p_tax_cents,0),
     v_patient + v_delivery + v_svc + GREATEST(p_tax_cents,0), p_prep_mins,
     auth.uid(), true, now() + make_interval(mins => v_ttl), now())
  RETURNING * INTO q;

  FOR it IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    INSERT INTO public.pharmacy_quote_items
      (quote_id, medication_name, generic_name, brand, strength, dosage_form, classification,
       qty, unit_price_cents, available, is_substitution)
    VALUES (q.id, it->>'medication_name', it->>'generic_name', it->>'brand', it->>'strength',
       it->>'dosage_form', COALESCE(it->>'classification','prescription_only'),
       COALESCE((it->>'qty')::int,1), COALESCE((it->>'unit_price_cents')::bigint,0),
       COALESCE((it->>'available')::boolean,true), COALESCE((it->>'is_substitution')::boolean,false));
  END LOOP;

  INSERT INTO public.pharmacy_quote_versions (quote_id, version, snapshot, total_cents)
  SELECT q.id, v_ver,
         jsonb_build_object('quote', to_jsonb(q), 'items',
           (SELECT jsonb_agg(to_jsonb(i)) FROM public.pharmacy_quote_items i WHERE i.quote_id = q.id)),
         q.total_cents;

  UPDATE public.pharmacy_prescriptions SET status = 'quotation_issued', updated_at = now()
   WHERE id = p_prescription_id;
  INSERT INTO public.pharmacy_prescription_status_history (prescription_id, prev_status, new_status, actor_role, reason)
  VALUES (p_prescription_id, r.status, 'quotation_issued', 'pharmacist', 'quote v'||v_ver);
  PERFORM public.pharmacy_audit('quote.issued','quote', q.id, r.pharmacy_id, 'pharmacist', 'success',
          jsonb_build_object('version', v_ver, 'total_cents', q.total_cents));
  RETURN q;
END; $function$;

-- ── authorize_pharmacy_release ──────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.authorize_pharmacy_release(p_order_id uuid)
 RETURNS pharmacy_deliveries
 LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE o public.pharmacy_orders; d public.pharmacy_deliveries; v_pickup text; v_deliver text; v_fee bigint;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO o FROM public.pharmacy_orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF NOT public.is_verified_pharmacist(o.pharmacy_id) THEN
    PERFORM public.pharmacy_audit('order.release','order', o.id, o.pharmacy_id, 'pharmacist', 'denied', NULL);
    RAISE EXCEPTION 'not_verified_pharmacist' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_active_pharmacist_shift(o.pharmacy_id);  -- SHIFT GATE
  IF o.payment_status <> 'paid' THEN RAISE EXCEPTION 'not_paid' USING ERRCODE = '22023'; END IF;
  IF o.status NOT IN ('awaiting_preparation','preparing','release_pending') THEN
    RAISE EXCEPTION 'invalid_state' USING ERRCODE = '22023';
  END IF;

  v_pickup  := lpad((floor(random()*1000000))::int::text, 6, '0');
  v_deliver := lpad((floor(random()*1000000))::int::text, 6, '0');
  SELECT driver_payout_bps FROM public.pharmacy_settings WHERE id=1 INTO v_fee;
  v_fee := (o.delivery_cents * v_fee) / 10000;

  UPDATE public.pharmacy_orders
     SET status='ready_for_pickup', released_by=auth.uid(), dispensing_pharmacist=auth.uid(),
         released_at=now(), updated_at=now()
   WHERE id=p_order_id;
  INSERT INTO public.pharmacy_order_status_history (order_id, prev_status, new_status, actor_role, reason)
  VALUES (p_order_id, o.status, 'ready_for_pickup', 'pharmacist', 'released for dispatch');

  INSERT INTO public.pharmacy_deliveries
    (order_id, pharmacy_id, dropoff_address, dropoff_lat, dropoff_lng, authorized_recipient,
     pickup_pin, delivery_pin, payout_cents, status)
  VALUES (o.id, o.pharmacy_id, o.delivery_address, o.delivery_lat, o.delivery_lng, o.authorized_recipient,
     v_pickup, v_deliver, v_fee, 'unassigned')
  RETURNING * INTO d;
  INSERT INTO public.pharmacy_delivery_events (delivery_id, event, actor_role) VALUES (d.id, 'released', 'pharmacist');
  PERFORM public.pharmacy_audit('order.released','delivery', d.id, o.pharmacy_id, 'pharmacist', 'success', NULL);
  RETURN d;
END; $function$;

-- ── pharmacy_resolve_return (returned-bag decision) ─────────────────────────
CREATE OR REPLACE FUNCTION public.pharmacy_resolve_return(p_delivery uuid, p_action text)
 RETURNS public.pharmacy_deliveries LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE d public.pharmacy_deliveries; v_new text;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO d FROM public.pharmacy_deliveries WHERE id = p_delivery FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF d.pharmacy_id IS NULL OR NOT public.can_manage_pharmacy(d.pharmacy_id) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_active_pharmacist_shift(d.pharmacy_id);  -- SHIFT GATE
  v_new := CASE p_action
             WHEN 'returned'    THEN 'returned'
             WHEN 'seal_broken' THEN 'failed'
             ELSE NULL END;
  IF v_new IS NULL THEN RAISE EXCEPTION 'bad_action' USING ERRCODE = '22023'; END IF;
  UPDATE public.pharmacy_deliveries
     SET status = v_new, updated_at = now()
   WHERE id = p_delivery RETURNING * INTO d;
  PERFORM public.pharmacy_audit(
    'delivery.return.'||p_action, 'delivery', p_delivery, d.pharmacy_id, 'pharmacist',
    'success', jsonb_build_object('new_status', v_new));
  RETURN d;
END; $function$;

NOTIFY pgrst, 'reload schema';
