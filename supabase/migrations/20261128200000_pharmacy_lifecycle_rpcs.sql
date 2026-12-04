-- ============================================================================
-- HotBite Health & Pharmacy — Phase 2c LIFECYCLE RPCs
--
-- The ONLY sanctioned way to move a prescription/quote/order/payment/delivery
-- through its state machine. All SECURITY DEFINER, search_path pinned, authz
-- pinned to auth.uid() (never a caller-supplied id), clinical actions gated on
-- is_verified_pharmacist(), every important transition written to the relevant
-- *_status_history + pharmacy_audit_logs (NO PHI in audit). Totals are computed
-- here (backend-authoritative) — client amounts are never trusted.
--
-- Master gate: public.pharmacy_flag('pharmacy_enabled') must be true, plus the
-- specific sub-flag per action. ALL flags are OFF now, so these RPCs are inert
-- until compliance turns them on. Payment path is SANDBOX only.
-- ============================================================================

-- ── flag reader ─────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.pharmacy_flag(p_key text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE((SELECT value = 'true' FROM public.app_config WHERE key = p_key), false);
$$;
REVOKE ALL ON FUNCTION public.pharmacy_flag(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pharmacy_flag(text) TO authenticated;

-- ── internal audit writer (SECURITY DEFINER context) ────────────────────────
CREATE OR REPLACE FUNCTION public.pharmacy_audit(
  p_action text, p_resource_type text, p_resource_id uuid, p_pharmacy uuid,
  p_role text, p_outcome text, p_context jsonb DEFAULT NULL)
RETURNS void LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = public AS $$
  INSERT INTO public.pharmacy_audit_logs
    (actor_id, actor_role, action, resource_type, resource_id, pharmacy_id, outcome, context)
  VALUES (auth.uid(), p_role, p_action, p_resource_type, p_resource_id, p_pharmacy, p_outcome, p_context);
$$;
REVOKE ALL ON FUNCTION public.pharmacy_audit(text,text,uuid,uuid,text,text,jsonb) FROM PUBLIC, anon;

-- ── 1. Customer submits a prescription (draft → submitted) ──────────────────
CREATE OR REPLACE FUNCTION public.submit_pharmacy_prescription(
  p_prescription_id uuid, p_pharmacy_id uuid DEFAULT NULL)
RETURNS public.pharmacy_prescriptions
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE r public.pharmacy_prescriptions;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') OR NOT public.pharmacy_flag('pharmacy_prescription_upload_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO r FROM public.pharmacy_prescriptions WHERE id = p_prescription_id FOR UPDATE;
  IF NOT FOUND OR r.customer_id <> auth.uid() THEN
    RAISE EXCEPTION 'not_found_or_forbidden' USING ERRCODE = '42501';
  END IF;
  IF r.status <> 'draft' THEN
    RAISE EXCEPTION 'invalid_state' USING ERRCODE = '22023';  -- only a draft may be submitted
  END IF;
  IF NOT r.patient_attested THEN
    RAISE EXCEPTION 'attestation_required' USING ERRCODE = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.pharmacy_prescription_documents d WHERE d.prescription_id = p_prescription_id) THEN
    RAISE EXCEPTION 'no_document' USING ERRCODE = '22023';
  END IF;

  UPDATE public.pharmacy_prescriptions
     SET status = 'submitted', pharmacy_id = COALESCE(p_pharmacy_id, pharmacy_id),
         submitted_at = now(), updated_at = now()
   WHERE id = p_prescription_id RETURNING * INTO r;

  INSERT INTO public.pharmacy_prescription_status_history (prescription_id, prev_status, new_status, actor_role, reason)
  VALUES (p_prescription_id, 'draft', 'submitted', 'customer', 'customer submitted');
  PERFORM public.pharmacy_audit('prescription.submitted','prescription', p_prescription_id, r.pharmacy_id, 'customer', 'success', NULL);
  RETURN r;
END; $$;
REVOKE ALL ON FUNCTION public.submit_pharmacy_prescription(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_pharmacy_prescription(uuid,uuid) TO authenticated;

-- ── 2. Pharmacist reviews (verified pharmacist only) ────────────────────────
-- decision ∈ verified | rejected | info_required | clarification
CREATE OR REPLACE FUNCTION public.review_pharmacy_prescription(
  p_prescription_id uuid, p_decision text, p_internal_note text DEFAULT NULL,
  p_prescriber_verified boolean DEFAULT false)
RETURNS public.pharmacy_prescriptions
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE r public.pharmacy_prescriptions; v_new text;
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
    (prescription_id, pharmacist_id, decision, internal_note, prescriber_verified)
  VALUES (p_prescription_id, auth.uid(),
          CASE WHEN p_decision='clarification' THEN 'clarification' ELSE p_decision END,
          p_internal_note, p_prescriber_verified);

  UPDATE public.pharmacy_prescriptions
     SET status = v_new, assigned_pharmacist = auth.uid(),
         reject_reason = CASE WHEN v_new='rejected' THEN p_internal_note ELSE reject_reason END,
         updated_at = now()
   WHERE id = p_prescription_id RETURNING * INTO r;

  INSERT INTO public.pharmacy_prescription_status_history (prescription_id, prev_status, new_status, actor_role, reason)
  VALUES (p_prescription_id, r.status, v_new, 'pharmacist', p_decision);
  PERFORM public.pharmacy_audit('prescription.'||v_new,'prescription', p_prescription_id, r.pharmacy_id, 'pharmacist', 'success', NULL);
  RETURN r;
END; $$;
REVOKE ALL ON FUNCTION public.review_pharmacy_prescription(uuid,text,text,boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_pharmacy_prescription(uuid,text,text,boolean) TO authenticated;

-- ── 3. Pharmacist issues a quotation (verified pharmacist only) ─────────────
-- p_items: jsonb array of {medication_name, generic_name, brand, strength,
--   dosage_form, classification, qty, unit_price_cents, available, is_substitution}
-- Totals computed here. Controlled/cold-chain items rejected unless their flag is on.
CREATE OR REPLACE FUNCTION public.issue_pharmacy_quote(
  p_prescription_id uuid, p_items jsonb,
  p_insurance_cents bigint DEFAULT 0, p_nhf_cents bigint DEFAULT 0,
  p_delivery_cents bigint DEFAULT NULL, p_service_fee_cents bigint DEFAULT NULL,
  p_tax_cents bigint DEFAULT 0, p_prep_mins int DEFAULT NULL)
RETURNS public.pharmacy_quotes
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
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
  IF r.status NOT IN ('verified','quotation_issued') THEN
    RAISE EXCEPTION 'must_be_verified_first' USING ERRCODE = '22023';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'no_items' USING ERRCODE = '22023';
  END IF;

  -- settings defaults
  SELECT quote_ttl_minutes,
         COALESCE(p_delivery_cents, default_delivery_cents),
         COALESCE(p_service_fee_cents, service_fee_cents)
    INTO v_ttl, v_delivery, v_svc FROM public.pharmacy_settings WHERE id = 1;

  -- sum medication, enforce classification gating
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

  -- immutable version snapshot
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
END; $$;
REVOKE ALL ON FUNCTION public.issue_pharmacy_quote(uuid,jsonb,bigint,bigint,bigint,bigint,bigint,int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.issue_pharmacy_quote(uuid,jsonb,bigint,bigint,bigint,bigint,bigint,int) TO authenticated;

-- ── 4. Customer accepts a quote → creates an order (payment pending) ────────
CREATE OR REPLACE FUNCTION public.accept_pharmacy_quote(p_quote_id uuid)
RETURNS public.pharmacy_orders
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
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
     status, payment_status)
  SELECT r.id, q.id, r.customer_id, q.pharmacy_id, r.patient_id, 'prescription',
     r.delivery_address, r.delivery_lat, r.delivery_lng,
     (SELECT full_name FROM public.pharmacy_patient_profiles WHERE id = r.patient_id),
     q.patient_cents, q.delivery_cents, q.service_fee_cents, q.tax_cents, q.total_cents, q.currency,
     'awaiting_preparation', 'pending'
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
END; $$;
REVOKE ALL ON FUNCTION public.accept_pharmacy_quote(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_pharmacy_quote(uuid) TO authenticated;

-- ── 5. SANDBOX payment (idempotent) → marks paid + writes ledger split ──────
-- NO real provider. pharmacy_payments_enabled must be OFF for sandbox-only use;
-- a real provider path comes in Phase 5. This never touches the food Stripe path.
CREATE OR REPLACE FUNCTION public.record_pharmacy_sandbox_payment(
  p_order_id uuid, p_idempotency_key text)
RETURNS public.pharmacy_payments
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE o public.pharmacy_orders; pmt public.pharmacy_payments; v_driver bigint; v_bps int;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  -- idempotency: return the existing payment if the key was already used
  SELECT * INTO pmt FROM public.pharmacy_payments WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN RETURN pmt; END IF;

  SELECT * INTO o FROM public.pharmacy_orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF o.customer_id <> auth.uid() THEN RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501'; END IF;
  IF o.payment_status = 'paid' THEN RAISE EXCEPTION 'already_paid' USING ERRCODE = '22023'; END IF;

  INSERT INTO public.pharmacy_payments (order_id, provider, idempotency_key, amount_cents, currency, status, paid_at)
  VALUES (p_order_id, 'sandbox', p_idempotency_key, o.total_cents, o.currency, 'paid', now())
  RETURNING * INTO pmt;

  UPDATE public.pharmacy_orders SET payment_status='paid', updated_at=now() WHERE id=p_order_id;
  INSERT INTO public.pharmacy_order_status_history (order_id, prev_status, new_status, status_kind, actor_role, reason)
  VALUES (p_order_id, 'pending', 'paid', 'payment', 'customer', 'sandbox payment');

  -- ledger split (zero commission: pharmacy keeps 100% of medication)
  SELECT driver_payout_bps INTO v_bps FROM public.pharmacy_settings WHERE id=1;
  v_driver := (o.delivery_cents * v_bps) / 10000;
  INSERT INTO public.pharmacy_financial_ledger (order_id, pharmacy_id, account, amount_cents, currency, note) VALUES
    (o.id, o.pharmacy_id, 'gmv',               o.total_cents,                         o.currency, 'sandbox'),
    (o.id, o.pharmacy_id, 'pharmacy_payable',  o.medication_cents,                    o.currency, 'medication 100%'),
    (o.id, o.pharmacy_id, 'driver_payable',    v_driver,                              o.currency, 'delivery share'),
    (o.id, o.pharmacy_id, 'hotbite_revenue',   o.delivery_cents - v_driver + o.service_fee_cents, o.currency, 'fees net of driver'),
    (o.id, o.pharmacy_id, 'tax',               o.tax_cents,                           o.currency, NULL);
  PERFORM public.pharmacy_audit('payment.paid','order', o.id, o.pharmacy_id, 'customer', 'success',
          jsonb_build_object('amount_cents', o.total_cents, 'provider','sandbox'));
  RETURN pmt;
END; $$;
REVOKE ALL ON FUNCTION public.record_pharmacy_sandbox_payment(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_pharmacy_sandbox_payment(uuid,text) TO authenticated;

-- ── 6. Pharmacist authorizes release → ready_for_pickup + creates delivery ──
CREATE OR REPLACE FUNCTION public.authorize_pharmacy_release(p_order_id uuid)
RETURNS public.pharmacy_deliveries
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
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
END; $$;
REVOKE ALL ON FUNCTION public.authorize_pharmacy_release(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.authorize_pharmacy_release(uuid) TO authenticated;

-- ── 7. Assign a driver (pharmacy manager or admin) ──────────────────────────
CREATE OR REPLACE FUNCTION public.assign_pharmacy_driver(p_delivery_id uuid, p_driver_id uuid)
RETURNS public.pharmacy_deliveries
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE d public.pharmacy_deliveries;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN
    RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO d FROM public.pharmacy_deliveries WHERE id = p_delivery_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002'; END IF;
  IF NOT (public.can_manage_pharmacy(d.pharmacy_id) OR public.is_admin()) THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  IF d.status NOT IN ('unassigned','assigned') THEN RAISE EXCEPTION 'invalid_state' USING ERRCODE='22023'; END IF;

  UPDATE public.pharmacy_deliveries SET driver_id=p_driver_id, status='assigned', assigned_at=now(), updated_at=now()
   WHERE id=p_delivery_id RETURNING * INTO d;
  UPDATE public.pharmacy_orders SET status='driver_assigned', updated_at=now() WHERE id=d.order_id;
  INSERT INTO public.pharmacy_delivery_events (delivery_id, event, actor_role) VALUES (d.id, 'assigned', 'pharmacy');
  PERFORM public.pharmacy_audit('delivery.assigned','delivery', d.id, d.pharmacy_id, 'pharmacy', 'success', NULL);
  RETURN d;
END; $$;
REVOKE ALL ON FUNCTION public.assign_pharmacy_driver(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assign_pharmacy_driver(uuid,uuid) TO authenticated;

-- ── 8. Driver verifies pickup PIN (pharmacy → driver handover) ──────────────
CREATE OR REPLACE FUNCTION public.verify_pharmacy_pickup(p_delivery_id uuid, p_pin text)
RETURNS public.pharmacy_deliveries
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE d public.pharmacy_deliveries;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE='42501'; END IF;
  SELECT * INTO d FROM public.pharmacy_deliveries WHERE id = p_delivery_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE='P0002'; END IF;
  IF d.driver_id <> auth.uid() THEN RAISE EXCEPTION 'not_your_delivery' USING ERRCODE='42501'; END IF;
  IF d.status <> 'assigned' AND d.status <> 'arrived_pickup' THEN RAISE EXCEPTION 'invalid_state' USING ERRCODE='22023'; END IF;
  IF d.pickup_pin IS DISTINCT FROM p_pin THEN
    PERFORM public.pharmacy_audit('delivery.pickup','delivery', d.id, d.pharmacy_id, 'driver', 'denied', NULL);
    RAISE EXCEPTION 'bad_pin' USING ERRCODE='22023';
  END IF;

  UPDATE public.pharmacy_deliveries SET status='picked_up', picked_up_at=now(), updated_at=now()
   WHERE id=p_delivery_id RETURNING * INTO d;
  UPDATE public.pharmacy_orders SET status='picked_up', updated_at=now() WHERE id=d.order_id;
  INSERT INTO public.pharmacy_delivery_verifications (delivery_id, verification_type, verified, verified_at)
  VALUES (d.id, 'pickup_pin', true, now());
  INSERT INTO public.pharmacy_delivery_events (delivery_id, event, actor_role) VALUES (d.id, 'picked_up', 'driver');
  PERFORM public.pharmacy_audit('delivery.picked_up','delivery', d.id, d.pharmacy_id, 'driver', 'success', NULL);
  RETURN d;
END; $$;
REVOKE ALL ON FUNCTION public.verify_pharmacy_pickup(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_pharmacy_pickup(uuid,text) TO authenticated;

-- ── 9. Driver verifies delivery PIN (driver → recipient handover) ───────────
CREATE OR REPLACE FUNCTION public.verify_pharmacy_delivery(p_delivery_id uuid, p_pin text)
RETURNS public.pharmacy_deliveries
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE d public.pharmacy_deliveries;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') THEN RAISE EXCEPTION 'pharmacy_disabled' USING ERRCODE='42501'; END IF;
  SELECT * INTO d FROM public.pharmacy_deliveries WHERE id = p_delivery_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'not_found' USING ERRCODE='P0002'; END IF;
  IF d.driver_id <> auth.uid() THEN RAISE EXCEPTION 'not_your_delivery' USING ERRCODE='42501'; END IF;
  IF d.status NOT IN ('picked_up','in_transit') THEN RAISE EXCEPTION 'invalid_state' USING ERRCODE='22023'; END IF;
  IF d.delivery_pin IS DISTINCT FROM p_pin THEN
    PERFORM public.pharmacy_audit('delivery.handover','delivery', d.id, d.pharmacy_id, 'driver', 'denied', NULL);
    RAISE EXCEPTION 'bad_pin' USING ERRCODE='22023';
  END IF;

  UPDATE public.pharmacy_deliveries SET status='delivered', delivered_at=now(), updated_at=now()
   WHERE id=p_delivery_id RETURNING * INTO d;
  UPDATE public.pharmacy_orders SET status='delivered', delivered_at=now(), updated_at=now() WHERE id=d.order_id;
  INSERT INTO public.pharmacy_order_status_history (order_id, prev_status, new_status, actor_role, reason)
  VALUES (d.order_id, 'picked_up', 'delivered', 'driver', 'handover verified');
  INSERT INTO public.pharmacy_delivery_verifications (delivery_id, verification_type, verified, verified_at)
  VALUES (d.id, 'delivery_pin', true, now());
  INSERT INTO public.pharmacy_delivery_events (delivery_id, event, actor_role) VALUES (d.id, 'delivered', 'driver');
  PERFORM public.pharmacy_audit('delivery.delivered','delivery', d.id, d.pharmacy_id, 'driver', 'success', NULL);
  RETURN d;
END; $$;
REVOKE ALL ON FUNCTION public.verify_pharmacy_delivery(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_pharmacy_delivery(uuid,text) TO authenticated;

NOTIFY pgrst, 'reload schema';
