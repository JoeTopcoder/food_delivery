-- ============================================================================
-- HotBite Pharmacy — Phase 8: refills, insurance/NHF, OTC marketplace.
--
-- Refills: request_pharmacy_refill clones a prior COMPLETED prescription into a
-- new 'submitted' one for the SAME pharmacy/patient — a refill is still a
-- pharmacist review request, never auto-dispensed.
--
-- Insurance/NHF: provider + patient-insurance tables (manual confirmation only;
-- no fabricated integrations). The quote already carries insurance_cents/
-- nhf_cents, which the pharmacist records.
--
-- OTC: a pharmacy-managed product catalogue for items legally eligible for
-- direct purchase. place_pharmacy_otc_order creates an order_kind='otc' order
-- (no prescription/quote) that reuses the existing pay → release → deliver flow.
-- Prescription-only / controlled / prohibited items can NEVER be sold here.
-- Everything is gated behind its flag (all OFF).
-- ============================================================================

-- ── Refills ─────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.request_pharmacy_refill(p_source_prescription uuid)
RETURNS public.pharmacy_prescriptions
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
DECLARE src public.pharmacy_prescriptions; r public.pharmacy_prescriptions;
BEGIN
  IF NOT public.pharmacy_flag('pharmacy_enabled') OR NOT public.pharmacy_flag('pharmacy_refills_enabled') THEN
    RAISE EXCEPTION 'refills_disabled' USING ERRCODE='42501';
  END IF;
  SELECT * INTO src FROM public.pharmacy_prescriptions WHERE id = p_source_prescription;
  IF NOT FOUND OR src.customer_id <> auth.uid() THEN
    RAISE EXCEPTION 'not_found_or_forbidden' USING ERRCODE='42501';
  END IF;
  IF src.status <> 'completed' THEN
    RAISE EXCEPTION 'source_not_completed' USING ERRCODE='22023';
  END IF;

  INSERT INTO public.pharmacy_prescriptions
    (customer_id, patient_id, pharmacy_id, delivery_address, delivery_lat, delivery_lng,
     patient_attested, status, submitted_at)
  VALUES (src.customer_id, src.patient_id, src.pharmacy_id, src.delivery_address,
          src.delivery_lat, src.delivery_lng, true, 'submitted', now())
  RETURNING * INTO r;

  INSERT INTO public.pharmacy_prescription_status_history
    (prescription_id, prev_status, new_status, actor_role, reason)
  VALUES (r.id, NULL, 'submitted', 'customer', 'refill of '||src.reference_no);
  PERFORM public.pharmacy_audit('prescription.refill_requested','prescription', r.id, r.pharmacy_id, 'customer', 'success',
          jsonb_build_object('source', src.reference_no));
  RETURN r;
END; $$;
REVOKE ALL ON FUNCTION public.request_pharmacy_refill(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_pharmacy_refill(uuid) TO authenticated;

-- ── Insurance / NHF ─────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.pharmacy_insurance_providers (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name       text NOT NULL,
  kind       text NOT NULL DEFAULT 'insurer' CHECK (kind IN ('insurer','nhf')),
  is_active  boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.pharmacy_insurance_providers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pharmacy_insurance_providers FROM anon;
CREATE POLICY pharmacy_insurers_read ON public.pharmacy_insurance_providers FOR SELECT TO authenticated USING (true);
CREATE POLICY pharmacy_insurers_admin ON public.pharmacy_insurance_providers FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());
-- proposed providers (NOT confirmed API partnerships — manual confirmation only)
INSERT INTO public.pharmacy_insurance_providers (name, kind) VALUES
  ('National Health Fund (NHF)', 'nhf'),
  ('Sagicor', 'insurer'),
  ('Guardian Life', 'insurer')
ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS public.pharmacy_patient_insurance (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  patient_id  uuid REFERENCES public.pharmacy_patient_profiles(id) ON DELETE CASCADE,
  provider_id uuid REFERENCES public.pharmacy_insurance_providers(id) ON DELETE SET NULL,
  member_no   text,          -- customer-supplied; verified manually by the pharmacy
  created_at  timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.pharmacy_patient_insurance ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pharmacy_patient_insurance FROM anon;
CREATE POLICY pharmacy_patient_ins_own ON public.pharmacy_patient_insurance FOR ALL TO authenticated
  USING (account_user_id = auth.uid()) WITH CHECK (account_user_id = auth.uid());
CREATE POLICY pharmacy_patient_ins_admin ON public.pharmacy_patient_insurance FOR SELECT TO authenticated
  USING (public.is_admin());

-- ── OTC marketplace ─────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.pharmacy_otc_products (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id    uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE CASCADE,
  name           text NOT NULL,
  description    text,
  image_url      text,
  category       text,
  classification text NOT NULL DEFAULT 'otc'
                   CHECK (classification IN ('general_retail','otc','pharmacist_supervised')),
  price_cents    bigint NOT NULL CHECK (price_cents >= 0),
  stock_qty      int NOT NULL DEFAULT 0 CHECK (stock_qty >= 0),
  age_restricted boolean NOT NULL DEFAULT false,
  is_active      boolean NOT NULL DEFAULT true,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_otc_idx ON public.pharmacy_otc_products(pharmacy_id, is_active);
ALTER TABLE public.pharmacy_otc_products ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pharmacy_otc_products FROM anon;
-- customers read active products of live pharmacies; pharmacy manages own; admin full
CREATE POLICY pharmacy_otc_read ON public.pharmacy_otc_products FOR SELECT TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)
         OR (is_active AND EXISTS (SELECT 1 FROM public.pharmacies p
               WHERE p.id = pharmacy_id AND p.verification_status='approved' AND p.is_active)));
CREATE POLICY pharmacy_otc_manage ON public.pharmacy_otc_products FOR ALL TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)) WITH CHECK (public.can_manage_pharmacy(pharmacy_id));

-- Place an OTC order (no prescription/quote). Totals computed server-side from
-- the product rows; prescription-only classes are structurally impossible here.
CREATE OR REPLACE FUNCTION public.place_pharmacy_otc_order(
  p_pharmacy uuid, p_items jsonb, p_delivery_address text,
  p_delivery_lat double precision DEFAULT NULL, p_delivery_lng double precision DEFAULT NULL)
RETURNS public.pharmacy_orders
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = public AS $$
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
     status, payment_status)
  VALUES (auth.uid(), p_pharmacy, 'otc', p_delivery_address, p_delivery_lat, p_delivery_lng,
          'awaiting_preparation', 'pending')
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
END; $$;
REVOKE ALL ON FUNCTION public.place_pharmacy_otc_order(uuid,jsonb,text,double precision,double precision) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.place_pharmacy_otc_order(uuid,jsonb,text,double precision,double precision) TO authenticated;

NOTIFY pgrst, 'reload schema';
