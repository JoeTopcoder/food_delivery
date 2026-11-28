# HotBite Health & Pharmacy — Compliance Readiness & Launch Checklist

> The pharmacy module is **technically built and verified** but **must stay OFF**
> (all `pharmacy_*` flags `false`) until every item below is documented and
> signed off. Software implementation alone does not establish legal compliance.
> This checklist is the gate between "built" and "live".

## 1. Legal & regulatory (Jamaica) — BLOCKING

- [ ] **Pharmacy Council of Jamaica** registration verified for each partner pharmacy (`pharmacies.pharmacy_reg_no`, admin-verified before `verification_status='approved'`).
- [ ] **Pharmacist credentials** verified for every user who performs clinical actions (`pharmacist_credentials.verification_status='approved'`; `is_verified_pharmacist()` enforces it in every clinical RPC).
- [ ] **Pharmacy Act / Pharmacy Regulations** review of the end-to-end flow (upload → review → quote → dispense → deliver) by qualified counsel.
- [ ] **Ministry of Health & Wellness** requirements for remote prescription handling confirmed.
- [ ] Original-prescription / direct-practitioner-transmission requirements implemented where legally required (currently a photo is treated as a **review request, not a dispensing authorization** — enforced in copy and in the `patient_attested` gate).
- [ ] **Controlled** and **cold-chain** medications remain **disabled** (`pharmacy_controlled_medications_enabled`, `pharmacy_cold_chain_enabled` = false; `issue_pharmacy_quote` rejects these classes while off).

## 2. Data protection (Data Protection Act 2020) — BLOCKING

- [ ] Documented **lawful basis** for processing health data; privacy notice + consent captured (`pharmacy_consent_records`).
- [ ] **Retention & secure-deletion** policy defined and implemented for prescriptions, documents, insurance data.
- [ ] **Cross-border transfer** assessment (Supabase region, any AI/OCR processor) completed.
- [ ] **Third-party processor** review (Supabase, payment provider, any notification/OCR vendor) with data-processing agreements.
- [ ] Data-subject access / correction / deletion request workflow operational.
- [ ] **Breach response** plan documented.

### Built-in safeguards (already implemented)
- Private storage buckets (`pharmacy-rx` et al.), **no public URLs**, 5-min signed URLs via `get-prescription-document` (server-authorized).
- **No PHI** in storage filenames (UUID paths), audit logs (`pharmacy_audit_logs` stores authz context only), or notifications.
- Deny-by-default RLS on all `pharmacy_*` tables; clinical actions pinned to `auth.uid()` + verified-pharmacist.
- Drivers can never read prescriptions, documents, medication names, or the delivery PINs (verified: the driver reads deliveries only via a pin-less RPC).

## 3. Payments — BLOCKING for live payment

- [ ] **Pharmaceutical MCC authorization** from the payment provider (Stripe/NCB or a dedicated gateway). Do **not** assume the existing food/grocery Stripe account is approved for pharmaceutical transactions.
- [ ] `pharmacy_payments_enabled` stays **false**; only the **sandbox** path (`record_pharmacy_sandbox_payment`) is wired. A real provider is Phase 5 behind this flag.
- [ ] Webhook signature verification + reconciliation implemented for the chosen provider.
- [ ] Refund & chargeback handling tested.

### Built-in safeguards
- Pharmacy payments are **separate** from the food/grocery path (own tables + RPCs).
- Totals are **backend-authoritative**; client amounts are never trusted.
- Payments are **idempotent** (`idempotency_key`); zero-commission ledger split recorded (`pharmacy_financial_ledger`).

## 4. Insurance / NHF

- [ ] Only **manual** claim confirmation is enabled; no fabricated integrations. Providers in `pharmacy_insurance_providers` are **proposed**, not confirmed API partners.
- [ ] If/when a real API partnership is signed, build against the interface and keep it flag-gated.

## 5. Operational readiness

- [ ] At least one verified pharmacy partner onboarded via the admin screen.
- [ ] Driver eligibility for pharmacy deliveries confirmed (currently food-approved drivers; add any pharmacy-specific training/attestation if required).
- [ ] Notification templates reviewed to ensure **no medication names / diagnoses** are ever sent.
- [ ] Support & incident process (`pharmacy_incidents`) staffed.

## 6. Go-live sequence (feature flags)

Enable in this order, each only after its dependencies above are signed off:

1. `pharmacy_partner_onboarding_enabled` — let partners register (no customer exposure).
2. Verify pharmacies + pharmacist credentials in the admin screen.
3. `pharmacy_prescription_upload_enabled` + `pharmacy_enabled` + `service_pharmacy_enabled` — customer upload/review (payments still sandbox).
4. `pharmacy_payments_enabled` — **only** after payment-provider approval.
5. `pharmacy_delivery_enabled` — driver dispatch.
6. `pharmacy_otc_enabled`, `pharmacy_refills_enabled`, `pharmacy_insurance_enabled`, `pharmacy_nhf_enabled`, `pharmacy_family_orders_enabled` — as each is cleared.
7. `pharmacy_controlled_medications_enabled`, `pharmacy_cold_chain_enabled` — **remain OFF** until specialised handling + legal clearance.

A limited **pilot** with one pharmacy precedes general rollout. All flags are toggled from the admin Flags tab (`pharmacy_admin_set_flag`, admin-gated + audited).

## 7. Definition of done — technical (status)

| # | Criterion | Status |
|---|---|---|
| 1 | Customers submit prescription requests | ✅ |
| 2 | Pharmacists review prescriptions | ✅ |
| 3 | Pharmacies issue verified quotations | ✅ |
| 4 | Customers accept quotations | ✅ |
| 5 | Approved payment integration | ⏳ sandbox only (awaits MCC approval) |
| 6 | Pharmacies prepare & authorize release | ✅ |
| 7 | Drivers collect & securely deliver (PINs) | ✅ |
| 8 | Pharmacy & driver settlements reconcile | ✅ ledger; settlement execution pending provider |
| 9 | Admins manage pharmacy operations | ✅ |
| 10 | Clinical info protected from unauthorized access | ✅ verified (RLS + negative tests) |
| 11 | Critical security tests pass | ✅ (auth/RLS/pin-leak negative cases) |
| 12 | Existing HotBite regression intact | ✅ additive, isolated; `flutter analyze` clean |
| 13 | Migrations + rollback documented | ✅ (this doc + PHARMACY_MODULE.md) |
| 14 | Production gated by compliance + flags | ✅ all flags OFF |
