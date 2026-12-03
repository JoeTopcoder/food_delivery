-- ============================================================================
-- HotBite Health & Pharmacy — Phase 2b CLINICAL WORKFLOW (schema + state machines)
--
-- Builds on 20261128180000_pharmacy_foundation. Adds the prescription → quote →
-- order → payment → delivery spine, each with its OWN state machine and
-- append-only status history. Immutable quote versions. Chain-of-custody for
-- delivery. Separate financial ledger (zero-commission: pharmacy keeps 100% of
-- medication; HotBite earns delivery + disclosed service fee).
--
-- Still FOUNDATION-level: tables + RLS + helpers + reference-number generator.
-- State TRANSITIONS are performed by SECURITY DEFINER lifecycle RPCs (next
-- migration), gated on is_verified_pharmacist()/MFA — NOT raw UPDATE. These RLS
-- policies only cover direct row visibility.
--
-- Money JMD cents, backend-authoritative. Drivers see the MINIMUM: a delivery
-- row for their own assignment — never prescriptions, documents, med names,
-- diagnoses, insurance or clinical notes. No PHI in audit/history/notifications.
-- Everything stays behind pharmacy_* flags (all OFF).
-- ============================================================================

-- ── Human-friendly reference numbers: HB-RX-000001 / HB-PO-000001 ───────────
CREATE SEQUENCE IF NOT EXISTS public.pharmacy_rx_ref_seq;
CREATE SEQUENCE IF NOT EXISTS public.pharmacy_order_ref_seq;

CREATE OR REPLACE FUNCTION public.pharmacy_next_rx_ref()
RETURNS text LANGUAGE sql VOLATILE AS $$
  SELECT 'HB-RX-' || lpad(nextval('public.pharmacy_rx_ref_seq')::text, 6, '0');
$$;
CREATE OR REPLACE FUNCTION public.pharmacy_next_order_ref()
RETURNS text LANGUAGE sql VOLATILE AS $$
  SELECT 'HB-PO-' || lpad(nextval('public.pharmacy_order_ref_seq')::text, 6, '0');
$$;

-- ── Prescriptions ───────────────────────────────────────────────────────────
-- A customer-uploaded prescription is a REVIEW REQUEST, not a dispensing
-- authorization. Never auto-approved; never auto-substituted.
CREATE TABLE IF NOT EXISTS public.pharmacy_prescriptions (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_no    text UNIQUE NOT NULL DEFAULT public.pharmacy_next_rx_ref(),
  customer_id     uuid NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  patient_id      uuid REFERENCES public.pharmacy_patient_profiles(id) ON DELETE SET NULL,
  pharmacy_id     uuid REFERENCES public.pharmacies(id) ON DELETE SET NULL,  -- selected pharmacy
  delivery_address text,
  delivery_lat    double precision,
  delivery_lng    double precision,
  patient_attested boolean NOT NULL DEFAULT false,  -- "belongs to patient & I'm authorized"
  status          text NOT NULL DEFAULT 'draft'
                    CHECK (status IN ('draft','submitted','under_review','info_required',
                      'verification_pending','verified','rejected','quotation_issued',
                      'expired','cancelled','completed')),
  assigned_pharmacist uuid REFERENCES public.users(id) ON DELETE SET NULL,
  reject_reason   text,
  submitted_at    timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_rx_customer_idx ON public.pharmacy_prescriptions(customer_id, status);
CREATE INDEX IF NOT EXISTS pharmacy_rx_pharmacy_idx ON public.pharmacy_prescriptions(pharmacy_id, status, submitted_at);

-- prescription documents: metadata only; files in PRIVATE pharmacy-rx bucket.
-- NO patient name / med name / diagnosis in storage_path (UUID path).
CREATE TABLE IF NOT EXISTS public.pharmacy_prescription_documents (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  prescription_id uuid NOT NULL REFERENCES public.pharmacy_prescriptions(id) ON DELETE CASCADE,
  storage_bucket  text NOT NULL DEFAULT 'pharmacy-rx',
  storage_path    text NOT NULL,                  -- <uid>/<rx_uuid>/<file_uuid>
  page_no         int  NOT NULL DEFAULT 1,
  content_type    text,
  byte_size       bigint,
  checksum        text,
  scan_status     text NOT NULL DEFAULT 'pending'  -- malware/quality scan (edge fn)
                    CHECK (scan_status IN ('pending','clean','quarantined','failed')),
  uploaded_by     uuid DEFAULT auth.uid(),
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_rx_docs_idx ON public.pharmacy_prescription_documents(prescription_id);

-- pharmacist review: internal clinical notes kept SEPARATE from customer messages.
CREATE TABLE IF NOT EXISTS public.pharmacy_prescription_reviews (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  prescription_id uuid NOT NULL REFERENCES public.pharmacy_prescriptions(id) ON DELETE CASCADE,
  pharmacist_id   uuid NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  decision        text NOT NULL
                    CHECK (decision IN ('verified','rejected','info_required','clarification')),
  internal_note   text,                           -- pharmacy-only, NEVER shown to customer
  prescriber_verified boolean NOT NULL DEFAULT false,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_rx_reviews_idx ON public.pharmacy_prescription_reviews(prescription_id, created_at);

CREATE TABLE IF NOT EXISTS public.pharmacy_prescription_status_history (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  prescription_id uuid NOT NULL REFERENCES public.pharmacy_prescriptions(id) ON DELETE CASCADE,
  prev_status     text,
  new_status      text NOT NULL,
  actor_id        uuid DEFAULT auth.uid(),
  actor_role      text,
  reason          text,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_rx_hist_idx ON public.pharmacy_prescription_status_history(prescription_id, created_at);

-- ── Quotes (immutable versions) ─────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.pharmacy_quotes (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  prescription_id uuid NOT NULL REFERENCES public.pharmacy_prescriptions(id) ON DELETE CASCADE,
  pharmacy_id     uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE RESTRICT,
  version         int  NOT NULL DEFAULT 1,
  status          text NOT NULL DEFAULT 'draft'
                    CHECK (status IN ('draft','issued','accepted','declined','revised','expired','cancelled')),
  -- money (JMD cents; backend-authoritative)
  medication_cents    bigint NOT NULL DEFAULT 0 CHECK (medication_cents >= 0),
  insurance_cents     bigint NOT NULL DEFAULT 0 CHECK (insurance_cents >= 0), -- insurer contribution
  nhf_cents           bigint NOT NULL DEFAULT 0 CHECK (nhf_cents >= 0),
  patient_cents       bigint NOT NULL DEFAULT 0 CHECK (patient_cents >= 0),   -- patient medication share
  delivery_cents      bigint NOT NULL DEFAULT 0 CHECK (delivery_cents >= 0),
  service_fee_cents   bigint NOT NULL DEFAULT 0 CHECK (service_fee_cents >= 0),
  tax_cents           bigint NOT NULL DEFAULT 0 CHECK (tax_cents >= 0),
  total_cents         bigint NOT NULL DEFAULT 0 CHECK (total_cents >= 0),     -- amount payable
  currency            text NOT NULL DEFAULT 'JMD',
  prep_estimate_mins  int,
  issued_by       uuid REFERENCES public.users(id) ON DELETE SET NULL,  -- verified pharmacist
  approved_by_pharmacist boolean NOT NULL DEFAULT false,
  expires_at      timestamptz,
  issued_at       timestamptz,
  accepted_at     timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  UNIQUE (prescription_id, version)
);
CREATE INDEX IF NOT EXISTS pharmacy_quotes_rx_idx ON public.pharmacy_quotes(prescription_id, status);
CREATE INDEX IF NOT EXISTS pharmacy_quotes_pharm_idx ON public.pharmacy_quotes(pharmacy_id, status);

CREATE TABLE IF NOT EXISTS public.pharmacy_quote_items (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_id        uuid NOT NULL REFERENCES public.pharmacy_quotes(id) ON DELETE CASCADE,
  medication_name text NOT NULL,
  generic_name    text,
  brand           text,
  strength        text,
  dosage_form     text,
  classification  text NOT NULL DEFAULT 'prescription_only'
                    CHECK (classification IN ('general_retail','otc','pharmacist_supervised',
                      'prescription_only','controlled','cold_chain','prohibited')),
  qty             int  NOT NULL CHECK (qty > 0),
  unit_price_cents bigint NOT NULL CHECK (unit_price_cents >= 0),
  available       boolean NOT NULL DEFAULT true,
  is_substitution boolean NOT NULL DEFAULT false,   -- requires pharmacist + authorization
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_quote_items_idx ON public.pharmacy_quote_items(quote_id);

-- immutable snapshot of a quote at issue/accept time (jsonb; never mutated)
CREATE TABLE IF NOT EXISTS public.pharmacy_quote_versions (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  quote_id        uuid NOT NULL REFERENCES public.pharmacy_quotes(id) ON DELETE CASCADE,
  version         int NOT NULL,
  snapshot        jsonb NOT NULL,                  -- full quote + items at this version
  total_cents     bigint NOT NULL,
  created_by      uuid DEFAULT auth.uid(),
  created_at      timestamptz NOT NULL DEFAULT now(),
  UNIQUE (quote_id, version)
);

-- ── Orders (own fulfilment state machine; payment state separate) ────────────
CREATE TABLE IF NOT EXISTS public.pharmacy_orders (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_no    text UNIQUE NOT NULL DEFAULT public.pharmacy_next_order_ref(),
  prescription_id uuid REFERENCES public.pharmacy_prescriptions(id) ON DELETE SET NULL,
  quote_id        uuid REFERENCES public.pharmacy_quotes(id) ON DELETE SET NULL,
  customer_id     uuid NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  pharmacy_id     uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE RESTRICT,
  patient_id      uuid REFERENCES public.pharmacy_patient_profiles(id) ON DELETE SET NULL,
  order_kind      text NOT NULL DEFAULT 'prescription'
                    CHECK (order_kind IN ('prescription','otc','refill')),
  delivery_address text,
  delivery_lat    double precision,
  delivery_lng    double precision,
  authorized_recipient text,                       -- name only; driver-visible
  -- money (JMD cents; copied from accepted quote, backend-authoritative)
  medication_cents  bigint NOT NULL DEFAULT 0 CHECK (medication_cents >= 0),
  delivery_cents    bigint NOT NULL DEFAULT 0 CHECK (delivery_cents >= 0),
  service_fee_cents bigint NOT NULL DEFAULT 0 CHECK (service_fee_cents >= 0),
  tax_cents         bigint NOT NULL DEFAULT 0 CHECK (tax_cents >= 0),
  discount_cents    bigint NOT NULL DEFAULT 0 CHECK (discount_cents >= 0),  -- platform-funded subsidy
  total_cents       bigint NOT NULL DEFAULT 0 CHECK (total_cents >= 0),
  currency          text NOT NULL DEFAULT 'JMD',
  status          text NOT NULL DEFAULT 'awaiting_preparation'
                    CHECK (status IN ('awaiting_preparation','preparing','release_pending',
                      'ready_for_pickup','driver_assigned','driver_arrived','picked_up',
                      'in_transit','delivered','delivery_failed','return_required',
                      'returned','cancelled')),
  payment_status  text NOT NULL DEFAULT 'pending'
                    CHECK (payment_status IN ('pending','processing','paid','failed',
                      'refund_pending','partially_refunded','refunded')),
  dispensing_pharmacist uuid REFERENCES public.users(id) ON DELETE SET NULL,
  released_by     uuid REFERENCES public.users(id) ON DELETE SET NULL,
  released_at     timestamptz,
  cancel_reason   text,
  placed_at       timestamptz NOT NULL DEFAULT now(),
  delivered_at    timestamptz,
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_orders_customer_idx ON public.pharmacy_orders(customer_id, status);
CREATE INDEX IF NOT EXISTS pharmacy_orders_pharmacy_idx ON public.pharmacy_orders(pharmacy_id, status, placed_at);

CREATE TABLE IF NOT EXISTS public.pharmacy_order_items (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id        uuid NOT NULL REFERENCES public.pharmacy_orders(id) ON DELETE CASCADE,
  quote_item_id   uuid REFERENCES public.pharmacy_quote_items(id) ON DELETE SET NULL,
  medication_name text NOT NULL,
  classification  text NOT NULL DEFAULT 'prescription_only',
  qty             int  NOT NULL CHECK (qty > 0),
  unit_price_cents bigint NOT NULL CHECK (unit_price_cents >= 0),
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_order_items_idx ON public.pharmacy_order_items(order_id);

CREATE TABLE IF NOT EXISTS public.pharmacy_order_status_history (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id        uuid NOT NULL REFERENCES public.pharmacy_orders(id) ON DELETE CASCADE,
  prev_status     text,
  new_status      text NOT NULL,
  status_kind     text NOT NULL DEFAULT 'fulfilment' CHECK (status_kind IN ('fulfilment','payment')),
  actor_id        uuid DEFAULT auth.uid(),
  actor_role      text,
  reason          text,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_order_hist_idx ON public.pharmacy_order_status_history(order_id, created_at);

-- ── Payments + refunds (own state machine; idempotent) ──────────────────────
CREATE TABLE IF NOT EXISTS public.pharmacy_payments (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id        uuid NOT NULL REFERENCES public.pharmacy_orders(id) ON DELETE RESTRICT,
  provider        text NOT NULL DEFAULT 'sandbox',  -- sandbox|wallet|stripe|ncb (gated)
  provider_ref    text,
  idempotency_key text UNIQUE,                       -- prevents duplicate payments
  amount_cents    bigint NOT NULL CHECK (amount_cents >= 0),
  currency        text NOT NULL DEFAULT 'JMD',
  status          text NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending','processing','paid','failed',
                      'refund_pending','partially_refunded','refunded')),
  failure_reason  text,
  paid_at         timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_payments_order_idx ON public.pharmacy_payments(order_id, status);

CREATE TABLE IF NOT EXISTS public.pharmacy_refunds (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_id      uuid NOT NULL REFERENCES public.pharmacy_payments(id) ON DELETE RESTRICT,
  order_id        uuid NOT NULL REFERENCES public.pharmacy_orders(id) ON DELETE RESTRICT,
  amount_cents    bigint NOT NULL CHECK (amount_cents > 0),
  reason          text,
  provider_ref    text,
  idempotency_key text UNIQUE,
  status          text NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending','processing','completed','failed')),
  created_by      uuid DEFAULT auth.uid(),
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_refunds_order_idx ON public.pharmacy_refunds(order_id);

-- ── Delivery + chain of custody (driver sees the minimum) ───────────────────
CREATE TABLE IF NOT EXISTS public.pharmacy_deliveries (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id        uuid NOT NULL REFERENCES public.pharmacy_orders(id) ON DELETE CASCADE,
  pharmacy_id     uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE RESTRICT,
  driver_id       uuid REFERENCES public.users(id) ON DELETE SET NULL,
  pickup_address  text,
  pickup_lat      double precision,
  pickup_lng      double precision,
  dropoff_address text,
  dropoff_lat     double precision,
  dropoff_lng     double precision,
  authorized_recipient text,                        -- name only
  package_count   int NOT NULL DEFAULT 1 CHECK (package_count > 0),
  handling_flags  text[] NOT NULL DEFAULT '{}',     -- e.g. {'fragile','keep_upright'} — NO med names
  pickup_pin      text,                             -- pharmacy→driver handover
  delivery_pin    text,                             -- driver→recipient handover
  payout_cents    bigint NOT NULL DEFAULT 0 CHECK (payout_cents >= 0),
  status          text NOT NULL DEFAULT 'unassigned'
                    CHECK (status IN ('unassigned','assigned','arrived_pickup','picked_up',
                      'in_transit','delivered','failed','return_required','returned')),
  leave_unattended_allowed boolean NOT NULL DEFAULT false, -- default: must hand to recipient
  assigned_at     timestamptz,
  picked_up_at    timestamptz,
  delivered_at    timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_deliveries_order_idx ON public.pharmacy_deliveries(order_id);
CREATE INDEX IF NOT EXISTS pharmacy_deliveries_driver_idx ON public.pharmacy_deliveries(driver_id, status);

CREATE TABLE IF NOT EXISTS public.pharmacy_delivery_events (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  delivery_id     uuid NOT NULL REFERENCES public.pharmacy_deliveries(id) ON DELETE CASCADE,
  event           text NOT NULL,                    -- released|assigned|picked_up|in_transit|delivered|failed|returned
  actor_id        uuid DEFAULT auth.uid(),
  actor_role      text,
  meta            jsonb,                             -- NO clinical data
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_delivery_events_idx ON public.pharmacy_delivery_events(delivery_id, created_at);

CREATE TABLE IF NOT EXISTS public.pharmacy_delivery_verifications (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  delivery_id     uuid NOT NULL REFERENCES public.pharmacy_deliveries(id) ON DELETE CASCADE,
  verification_type text NOT NULL CHECK (verification_type IN ('pickup_pin','delivery_pin','recipient_id')),
  verified        boolean NOT NULL DEFAULT false,
  evidence_path   text,                             -- PRIVATE pharmacy-delivery-evidence bucket
  verified_at     timestamptz,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_delivery_verif_idx ON public.pharmacy_delivery_verifications(delivery_id);

-- ── Financials: ledger + settlements + incidents ────────────────────────────
-- Double-entry-ish ledger. Pharmacy payable, driver payable, HotBite revenue and
-- processing expense are SEPARATE accounts — unpaid liabilities are never profit.
CREATE TABLE IF NOT EXISTS public.pharmacy_financial_ledger (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id        uuid REFERENCES public.pharmacy_orders(id) ON DELETE SET NULL,
  pharmacy_id     uuid REFERENCES public.pharmacies(id) ON DELETE SET NULL,
  account         text NOT NULL CHECK (account IN ('gmv','pharmacy_payable','driver_payable',
                    'hotbite_revenue','processing_expense','refund_liability','tax','subsidy_expense')),
  amount_cents    bigint NOT NULL,                  -- signed
  currency        text NOT NULL DEFAULT 'JMD',
  note            text,
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_ledger_order_idx ON public.pharmacy_financial_ledger(order_id);
CREATE INDEX IF NOT EXISTS pharmacy_ledger_account_idx ON public.pharmacy_financial_ledger(account, created_at);

CREATE TABLE IF NOT EXISTS public.pharmacy_settlements (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id     uuid NOT NULL REFERENCES public.pharmacies(id) ON DELETE RESTRICT,
  amount_cents    bigint NOT NULL CHECK (amount_cents >= 0),
  currency        text NOT NULL DEFAULT 'JMD',
  status          text NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending','processing','paid','failed')),
  period_start    date,
  period_end      date,
  reference       text,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS pharmacy_settlements_idx ON public.pharmacy_settlements(pharmacy_id, status);

CREATE TABLE IF NOT EXISTS public.pharmacy_incidents (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id        uuid REFERENCES public.pharmacy_orders(id) ON DELETE SET NULL,
  delivery_id     uuid REFERENCES public.pharmacy_deliveries(id) ON DELETE SET NULL,
  pharmacy_id     uuid REFERENCES public.pharmacies(id) ON DELETE SET NULL,
  incident_type   text NOT NULL,                    -- failed_delivery|return|tamper|security|reconciliation
  severity        text NOT NULL DEFAULT 'low' CHECK (severity IN ('low','medium','high','critical')),
  description     text,                             -- operational only, NO clinical detail
  status          text NOT NULL DEFAULT 'open' CHECK (status IN ('open','investigating','resolved','closed')),
  reported_by     uuid DEFAULT auth.uid(),
  created_at      timestamptz NOT NULL DEFAULT now(),
  resolved_at     timestamptz
);
CREATE INDEX IF NOT EXISTS pharmacy_incidents_idx ON public.pharmacy_incidents(status, severity, created_at);

-- ============================================================================
-- RLS — customers own-their-own; pharmacy users pharmacy-scoped; drivers see
-- ONLY their own delivery row; admins operational. Deny by default.
-- ============================================================================
ALTER TABLE public.pharmacy_prescriptions                ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_prescription_documents       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_prescription_reviews         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_prescription_status_history  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_quotes                       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_quote_items                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_quote_versions               ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_orders                       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_order_items                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_order_status_history         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_payments                     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_refunds                      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_deliveries                   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_delivery_events              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_delivery_verifications       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_financial_ledger             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_settlements                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pharmacy_incidents                    ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.pharmacy_prescriptions, public.pharmacy_prescription_documents,
  public.pharmacy_prescription_reviews, public.pharmacy_prescription_status_history,
  public.pharmacy_quotes, public.pharmacy_quote_items, public.pharmacy_quote_versions,
  public.pharmacy_orders, public.pharmacy_order_items, public.pharmacy_order_status_history,
  public.pharmacy_payments, public.pharmacy_refunds, public.pharmacy_deliveries,
  public.pharmacy_delivery_events, public.pharmacy_delivery_verifications,
  public.pharmacy_financial_ledger, public.pharmacy_settlements,
  public.pharmacy_incidents FROM anon;

-- prescriptions: owning customer OR the selected pharmacy's managers OR admin.
CREATE POLICY pharmacy_rx_read ON public.pharmacy_prescriptions FOR SELECT TO authenticated
  USING (customer_id = auth.uid()
         OR (pharmacy_id IS NOT NULL AND public.can_manage_pharmacy(pharmacy_id))
         OR public.is_admin());
-- Customer may create/update only their OWN draft rows; submission + all clinical
-- transitions go through SECURITY DEFINER RPCs. Admin override for support.
CREATE POLICY pharmacy_rx_own_write ON public.pharmacy_prescriptions FOR INSERT TO authenticated
  WITH CHECK (customer_id = auth.uid());
CREATE POLICY pharmacy_rx_own_update ON public.pharmacy_prescriptions FOR UPDATE TO authenticated
  USING (customer_id = auth.uid() AND status = 'draft')
  WITH CHECK (customer_id = auth.uid());
CREATE POLICY pharmacy_rx_admin ON public.pharmacy_prescriptions FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

-- documents: visible to the owning customer or managing pharmacy; writes via RPC/own.
CREATE POLICY pharmacy_rx_docs_read ON public.pharmacy_prescription_documents FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_prescriptions r WHERE r.id = prescription_id
                 AND (r.customer_id = auth.uid()
                      OR (r.pharmacy_id IS NOT NULL AND public.can_manage_pharmacy(r.pharmacy_id))
                      OR public.is_admin())));
CREATE POLICY pharmacy_rx_docs_own_write ON public.pharmacy_prescription_documents FOR INSERT TO authenticated
  WITH CHECK (EXISTS (SELECT 1 FROM public.pharmacy_prescriptions r WHERE r.id = prescription_id
                 AND r.customer_id = auth.uid()));

-- reviews: INTERNAL — only the managing pharmacy + admin. Customers NEVER see these.
CREATE POLICY pharmacy_rx_reviews_pharmacy ON public.pharmacy_prescription_reviews FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_prescriptions r WHERE r.id = prescription_id
                 AND (public.can_manage_pharmacy(r.pharmacy_id) OR public.is_admin())));

-- status history: readable by the prescription's participants.
CREATE POLICY pharmacy_rx_hist_read ON public.pharmacy_prescription_status_history FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_prescriptions r WHERE r.id = prescription_id
                 AND (r.customer_id = auth.uid() OR public.can_manage_pharmacy(r.pharmacy_id) OR public.is_admin())));

-- quotes + items + versions: owning customer (of the Rx) OR managing pharmacy OR admin.
CREATE POLICY pharmacy_quotes_read ON public.pharmacy_quotes FOR SELECT TO authenticated
  USING (public.can_manage_pharmacy(pharmacy_id)
         OR public.is_admin()
         OR EXISTS (SELECT 1 FROM public.pharmacy_prescriptions r
                    WHERE r.id = prescription_id AND r.customer_id = auth.uid()));
CREATE POLICY pharmacy_quote_items_read ON public.pharmacy_quote_items FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_quotes q WHERE q.id = quote_id
                 AND (public.can_manage_pharmacy(q.pharmacy_id) OR public.is_admin()
                      OR EXISTS (SELECT 1 FROM public.pharmacy_prescriptions r
                                 WHERE r.id = q.prescription_id AND r.customer_id = auth.uid()))));
CREATE POLICY pharmacy_quote_versions_read ON public.pharmacy_quote_versions FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_quotes q WHERE q.id = quote_id
                 AND (public.can_manage_pharmacy(q.pharmacy_id) OR public.is_admin()
                      OR EXISTS (SELECT 1 FROM public.pharmacy_prescriptions r
                                 WHERE r.id = q.prescription_id AND r.customer_id = auth.uid()))));

-- orders + items + history: owning customer OR managing pharmacy OR admin.
CREATE POLICY pharmacy_orders_read ON public.pharmacy_orders FOR SELECT TO authenticated
  USING (customer_id = auth.uid() OR public.can_manage_pharmacy(pharmacy_id) OR public.is_admin());
CREATE POLICY pharmacy_orders_admin ON public.pharmacy_orders FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY pharmacy_order_items_read ON public.pharmacy_order_items FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_orders o WHERE o.id = order_id
                 AND (o.customer_id = auth.uid() OR public.can_manage_pharmacy(o.pharmacy_id) OR public.is_admin())));
CREATE POLICY pharmacy_order_hist_read ON public.pharmacy_order_status_history FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_orders o WHERE o.id = order_id
                 AND (o.customer_id = auth.uid() OR public.can_manage_pharmacy(o.pharmacy_id) OR public.is_admin())));

-- payments + refunds: owning customer (read) OR managing pharmacy OR admin. Writes via RPC.
CREATE POLICY pharmacy_payments_read ON public.pharmacy_payments FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_orders o WHERE o.id = order_id
                 AND (o.customer_id = auth.uid() OR public.can_manage_pharmacy(o.pharmacy_id) OR public.is_admin())));
CREATE POLICY pharmacy_refunds_read ON public.pharmacy_refunds FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_orders o WHERE o.id = order_id
                 AND (o.customer_id = auth.uid() OR public.can_manage_pharmacy(o.pharmacy_id) OR public.is_admin())));

-- deliveries: the ASSIGNED DRIVER (own row, minimal fields) OR managing pharmacy
-- OR the owning customer (tracking) OR admin. Drivers can never reach Rx/clinical tables.
CREATE POLICY pharmacy_deliveries_read ON public.pharmacy_deliveries FOR SELECT TO authenticated
  USING (driver_id = auth.uid()
         OR public.can_manage_pharmacy(pharmacy_id)
         OR public.is_admin()
         OR EXISTS (SELECT 1 FROM public.pharmacy_orders o WHERE o.id = order_id AND o.customer_id = auth.uid()));
CREATE POLICY pharmacy_delivery_events_read ON public.pharmacy_delivery_events FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_deliveries d WHERE d.id = delivery_id
                 AND (d.driver_id = auth.uid() OR public.can_manage_pharmacy(d.pharmacy_id) OR public.is_admin()
                      OR EXISTS (SELECT 1 FROM public.pharmacy_orders o WHERE o.id = d.order_id AND o.customer_id = auth.uid()))));
CREATE POLICY pharmacy_delivery_verif_read ON public.pharmacy_delivery_verifications FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.pharmacy_deliveries d WHERE d.id = delivery_id
                 AND (d.driver_id = auth.uid() OR public.can_manage_pharmacy(d.pharmacy_id) OR public.is_admin())));

-- financials: managing pharmacy sees its own; admin full. Customers never.
CREATE POLICY pharmacy_ledger_read ON public.pharmacy_financial_ledger FOR SELECT TO authenticated
  USING (public.is_admin() OR (pharmacy_id IS NOT NULL AND public.can_manage_pharmacy(pharmacy_id)));
CREATE POLICY pharmacy_settlements_read ON public.pharmacy_settlements FOR SELECT TO authenticated
  USING (public.is_admin() OR public.can_manage_pharmacy(pharmacy_id));
CREATE POLICY pharmacy_incidents_read ON public.pharmacy_incidents FOR SELECT TO authenticated
  USING (public.is_admin() OR (pharmacy_id IS NOT NULL AND public.can_manage_pharmacy(pharmacy_id)));

REVOKE ALL ON FUNCTION public.pharmacy_next_rx_ref() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.pharmacy_next_order_ref() FROM PUBLIC, anon;

NOTIFY pgrst, 'reload schema';
