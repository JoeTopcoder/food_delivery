# HotBite Health & Pharmacy — Phase 1: Audit & Implementation Plan

> Status: **PLANNING — no code written yet beyond this document.** Production
> pharmacy ordering stays disabled behind feature flags until Jamaican legal,
> regulatory (Pharmacy Council of Jamaica, MOHW), privacy (Data Protection Act
> 2020) and payment-provider approvals are documented. This doc is the Phase 1
> deliverable required by the master prompt before any implementation.

---

## 1. Audit findings — what already exists and is reusable

I audited the live repo (not assumptions). The platform already contains a
**direct structural precedent** for exactly this kind of module: the **Cooking
Gas (LPG) vertical** — a hazardous, compliance-gated, separately-dispatched
vertical that lives in its own `gas_*` schema with its own state machine and
never enters the food rider pool. Pharmacy is the same shape with stricter data
protection. We clone that playbook.

### Reusable infrastructure (confirmed in code)

| Concern | What exists | Where | Reuse plan |
|---|---|---|---|
| **Vertical template** | `gas_*` schema: settings+flag row, suppliers, staff, `can_manage_gas_supplier()` helper, RLS, separate fulfilment, money in **integer minor units (JMD cents)**, deposits-as-liability | `supabase/migrations/20261119100000_gas_foundation.sql`, `docs/GAS_MODULE.md` | Direct template for `pharmacy_*` foundation migration |
| **Feature flags** | `app_config` table → `AppConstants.*` loaded at app start → `serviceEnabledProvider(key)` / `configVersionProvider` (Realtime-bumped). Flags read at app start → force-stop+relaunch to take effect | `lib/providers/platform/feature_providers.dart:100`, `lib/services/platform/app_config_service.dart` | Add `pharmacy_*` flags the same way; enforce **on backend too** (RLS/RPC), not only client |
| **Service launcher** | Horizontal "What are you ordering today?" grid, each tile gated by `serviceEnabledProvider`, + "More" sheet | `lib/widgets/common/service_launcher_grid.dart` | Add a **Pharmacy** tile gated by `serviceEnabledProvider('pharmacy')` → route `/pharmacy` |
| **Routing** | 193 routes in one `onGenerateRoute` switch | `lib/main.dart` | Register `/pharmacy`, `/pharmacy-*` routes here |
| **Admin service toggles** | Admin can flip services on/off | `lib/screens/admin/config/admin_services_screen.dart`, `web_admin_services_page.dart` | Add pharmacy flags + settings panel |
| **Payment provider abstraction** | `app_config.payment_provider` already selects provider; **NCB Genius Checkout** (hosted redirect/PowerTranz) server is built + deployed alongside Stripe | `project_ncb_genius_checkout` (memory), `supabase/functions/ncb-checkout/*` | **Do NOT reuse the food Stripe path.** Dedicated `pharmacy_payments_enabled` flag + separate provider-independent interface; sandbox-only until pharma payment approval |
| **Wallet / ledger** | `wallets.balance` authoritative, `wallet_transactions` debits-negative, audited RPCs (`admin_wallet_adjust`), `wallet_transfer` pins to `auth.uid()` | CLAUDE.md, wallet migrations | Pharmacy wallet payments via the **existing audited RPCs**, never raw UPDATE |
| **Driver assignment / float / COD** | Driver dispatch, `cash_float`, `driver_float_transactions`, chain-of-custody-ish events, negative-float reimbursement | driver payout migrations, `admin_payout_batch_screen.dart` | Add pharmacy as a **distinct order type**; reuse assignment but gate on driver eligibility + minimum clinical-data exposure |
| **Delivery zones / coverage** | `delivery_regions` (circle+polygon), exclusion zones, `active_region_ids_for_point`, `point_in_region` | `project_*` delivery migrations | Pharmacy service zones reuse this geofencing |
| **Storage + RLS** | Private buckets, signed URLs, `uploadBinary(upsert:false)` (upsert:true → unfixable 403), owner/admin RLS pattern | `project_storage_upsert_rls_403` (memory) | New **private** `pharmacy-rx` buckets, UUID filenames, short-lived signed URLs, server-authorized access only |
| **Order state + append-only history** | Status-constraint drift is a known hazard; app uses explicit status strings; `*_status_history` tables elsewhere | `project_order_status_constraint_drift` | Separate state machines enforced in DB + append-only `pharmacy_*_status_history` |
| **Push notifications** | FCM infra; **known recursion bug** fixed; privacy-sensitive | `project_fcm_recursive_push_bug` | Reuse, but **no medication names / diagnoses / Rx images in payloads** |
| **Admin / staff RBAC** | `is_admin()`, admin 2FA enforced at DB via **aal2 RLS**, `can_manage_restaurant()`, restaurant staff roles + presence | `project_admin_2fa_aal2_security`, `project_restaurant_staff_reconciliation` | `can_manage_pharmacy()` helper + pharmacist MFA (aal2) requirement for clinical actions |
| **Calls** | Agora + private telephony fallback, number never exposed to driver | `project_call_fallback`, `project_ios_call_audio_route_crash` | Optional pharmacist chat/call behind `pharmacy_calls_enabled`; **no auto-recording of clinical calls** |

### Hard constraints carried from this codebase (do not violate)

- **Migrations:** `supabase db push` is broken repo-wide → apply via
  `supabase db query --linked -f <file>`; end every migration with
  `NOTIFY pgrst, 'reload schema';`. Verify against the **live DB** (schema drift
  is real here).
- **Money:** integer minor units (JMD cents), backend is the only authority on
  totals; never trust client amounts; don't desync balance from ledger.
- **`SECURITY DEFINER` auth holes:** any RPC taking a caller-supplied id must
  pin to `auth.uid()`. This is a repeat bug class here — pharmacy RPCs get the
  same treatment plus deny-by-default RLS.
- **`.g.dart` snake_case** JSON; avoid build_runner regen — hand-write new
  models or use `@JsonKey(includeToJson:false)` + manual parse (as DeliveryRegion/MenuItem do).
- Currency never hardcoded: `AppConstants.currencyCode/currencySymbol`.

### Blockers / decisions that are NOT ours to make in code

These stay as **disabled interfaces**, exactly as the prompt requires:
1. Payment-provider authorization for **pharmaceutical** transactions (Stripe/NCB may not be approved for this MCC).
2. Pharmacy Council of Jamaica / MOHW licensing + pharmacist credential verification process.
3. Data Protection Act 2020 lawful-basis, retention & cross-border assessment for health data.
4. Insurance/NHF API partnerships (manual claim entry only until then).
5. Controlled & cold-chain medication handling — **remain disabled at launch**.

---

## 2. Proposed architecture

**Isolation first.** A `pharmacy_*` schema parallel to `gas_*`, with **zero**
medical data flowing through the generic `orders`/place-order/food financial
functions. Pharmacy gets its own:
- order + quotation + payment + delivery **state machines** (DB-enforced),
- private storage buckets (UUID filenames, no PHI in names/logs/notifications),
- RBAC (`can_manage_pharmacy()`, pharmacist MFA-gated clinical actions),
- financial ledger (`pharmacy_financial_ledger`, zero-commission model: pharmacy
  keeps 100% of medication; HotBite earns delivery + disclosed service fee),
- audit log (`pharmacy_audit_logs`) recording actor/role/action/resource/outcome
  **without** storing medication names or diagnoses.

**Driver sees the minimum:** pickup/dropoff, ref #, authorized recipient name,
masked comms, package count, PINs, handling flags — never Rx docs, diagnosis,
med names (unless legally required for safe handling), insurance or clinical notes.

---

## 3. Implementation phases (maps to prompt §28, sequenced for safety)

Each phase ends with: `flutter analyze` back to the 6-issue baseline, live-DB
verification of SQL inside `BEGIN; … ROLLBACK;` with negative-case tests, and a
confirmation that food/grocery/wallet/driver flows are untouched.

| Phase | Deliverable | Flags | Risk |
|---|---|---|---|
| **1 (this doc)** | Audit + plan + schema/security/compliance design | — | none |
| **2 ✅ DONE** | `pharmacy_*` foundation migration (`20261128180000`): settings+17 flags (all OFF), pharmacies, locations, hours, service_zones, staff, pharmacist_credentials, patient_profiles, patient_authorizations, consent_records, audit_logs, `can_manage_pharmacy()` + `is_verified_pharmacist()`, deny-by-default RLS, 5 private buckets + own-prefix storage RLS. Applied live + verified. | all OFF | done |
| **2c ✅ DONE** | Lifecycle RPCs (`20261128200000`): 14 `SECURITY DEFINER` functions (submit/review/issue-quote/accept/sandbox-pay/release/assign-driver/pickup/delivery + flag reader + audit writer), authz pinned to `auth.uid()`, clinical actions gated on `is_verified_pharmacist`, backend totals, idempotent payments, ledger split, full status history + PHI-free audit. **End-to-end flow test passed** (rolled back): J$2,050 quote → delivered, payment idempotency held, 3 security gates rejected (customer-review, controlled-item, bad-PIN). | OFF | done |
| **3 ✅ DONE (core)** | Customer Flutter: landing (`/pharmacy`) + launcher tile + flag wiring; **upload wizard** (patient → pharmacy → camera/gallery → attest & submit); **tracker** (prescriptions + orders tabs); **quote review → accept → sandbox pay**. All verified vs live RLS as the authenticated role. Remaining (minor): PDF upload (needs `file_picker`), secure pharmacist chat. | OFF | low (gated UI) |
| **4 ✅ DONE (core)** | Pharmacy app (`/pharmacy-dashboard`): review queue, Rx review with **secure signed-URL document viewer** (`get-prescription-document` edge fn, deployed), verify/reject/info, **quote builder** → `issue_pharmacy_quote`, paid-orders-to-release → `authorize_pharmacy_release`. Support RPCs `pharmacy_prescription_detail` + `my_pharmacies` (`20261128210000`). Verified as pharmacist role incl. outsider-denied. Remaining: inventory + reservations, multi-branch selector. | OFF | medium |
| **5** | Payments & accounting: provider-independent interface, **sandbox** checkout, webhook verification + idempotency, `pharmacy_financial_ledger`, refunds, settlements, driver payouts (reuse float/ledger), reporting | `pharmacy_payments_enabled` OFF (sandbox) | high — money |
| **6 ✅ DONE (core)** | Driver screens (`/pharmacy-driver`): minimal PIN-less delivery cards, pickup-PIN + delivery-PIN confirm → verify RPCs; chain-of-custody events. **Security fix** (`20261128220000`): removed driver from delivery read policy (was leaking pickup/delivery PINs) → pin-less `pharmacy_driver_deliveries()` RPC; `pharmacy_available_drivers()` (staff-guarded). Pharmacy dashboard "Awaiting driver" assignment. Verified as driver role (0 direct rows, 1 via RPC, both PINs verify). Remaining: failed-delivery/return UI. | OFF | medium |
| **7 ✅ DONE** | Admin (`/pharmacy-admin`): overview KPIs + financials, pharmacy onboarding (approve/suspend/reject), pharmacist-credential verification, master feature-flag toggles. RPCs `pharmacy_admin_overview/set_status/set_credential_status/set_flag` (`20261128230000`, audited). Verified incl. non-admin denial. Remaining: operational-alert monitoring. | OFF | medium |
| **8 ✅ DONE (core)** | OTC marketplace (`pharmacy_otc_products` + `place_pharmacy_otc_order`, browse + cart screens), refills (`request_pharmacy_refill` + screen), insurance/NHF tables (+ seed, manual confirmation). OCR left disabled per spec. (`20261128240000`). Verified as customer. Remaining: pharmacy-side OTC product mgmt UI, insurance capture UI, OCR. | OFF | medium |
| **9 🟡 CORE DONE** | Unit tests (`test/pharmacy_models_test.dart`, 8 passing); SQL/RPC/RLS verified live in rolled-back txns incl. negative cases throughout; **compliance readiness + launch checklist** (`PHARMACY_COMPLIANCE_CHECKLIST.md`). Remaining: load tests, broader edge-function suite, staging pilot. | controlled | — |

### Feature flags (all default **false**, enforced client + backend)
`pharmacy_enabled`, `pharmacy_prescription_upload_enabled`,
`pharmacy_partner_onboarding_enabled`, `pharmacy_otc_enabled`,
`pharmacy_payments_enabled`, `pharmacy_wallet_enabled`,
`pharmacy_insurance_enabled`, `pharmacy_nhf_enabled`, `pharmacy_refills_enabled`,
`pharmacy_chat_enabled`, `pharmacy_calls_enabled`, `pharmacy_ocr_enabled`,
`pharmacy_delivery_enabled`, `pharmacy_family_orders_enabled`,
`pharmacy_membership_benefits_enabled`,
`pharmacy_controlled_medications_enabled` (stays OFF),
`pharmacy_cold_chain_enabled` (stays OFF).

---

## 4. Recommended starting point

**Phase 2 — the foundation migration (schema + security + flags OFF).** It is
additive, isolated, reversible, and the natural analog of the gas foundation
migration. Nothing goes live; it only lays safe ground. Everything after it is
gated behind flags that stay OFF until compliance sign-off.

Open questions for the owner before Phase 2 (don't block the plan, but shape it):
1. Pharmacy partner = existing `owner` role wearing a pharmacy hat (like gas supplier), or a new top-level role?
2. Payment: target NCB Genius, Stripe, or a dedicated pharmacy gateway — assuming any get MCC approval?
3. Any real pharmacy partner lined up for a pilot, or is this build-ahead-of-partnership?
