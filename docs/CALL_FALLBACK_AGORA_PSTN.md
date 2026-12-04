# Private Phone Fallback — Agora PSTN

Private phone-call fallback for rider↔customer, alongside the existing Agora
in-app (RTC) call. The customer's real number is never exposed to the rider app
(and vice-versa). Two independent paths:

- **Online (§2)** — rider has data: rider stays on Agora RTC in-app; the backend
  asks the Agora PSTN gateway to dial the **customer** into the same private
  channel with the HotBite caller ID.
- **Carrier dial-in (§3)** — rider has carrier voice but **no mobile data**: the
  rider dials a HotBite **relay number** and enters an **order-scoped PIN**;
  Agora's inbound call-lookup validates it, bridges the rider's phone leg into a
  private channel, then dials the customer in.

Everything is **OFF by default** and **mock-safe** (no real/paid calls) until the
secrets below are set.

## Feature flags (`app_config`)
| key | default | meaning |
|---|---|---|
| `call_fallback_enabled` | `false` | master switch |
| `call_fallback_online_enabled` | `false` | §2 PSTN outbound |
| `call_fallback_dialin_enabled` | `false` | §3 carrier dial-in |
| `call_fallback_provider` | `mock` | set to `agora` to use the gateway |
| `call_fallback_dialin_number` | `''` | HotBite relay number riders dial (E.164) |
| `call_fallback_dialin_ttl_minutes` | `60` | route lifetime |
| `call_fallback_dialin_pin_attempts` | `5` | max wrong-PIN tries per route |
| `call_fallback_dialin_require_callerid` | `true` | reject if the inbound caller can't be matched to the rider's verified phone |

A path is live only when **both** the master switch and its sub-flag are on.

## Environment variables (Supabase function secrets)
> Placeholders only — set real values with `supabase secrets set`.
```
CALL_FALLBACK_PROVIDER=agora            # or 'mock'
AGORA_APP_ID=<your_agora_app_id>
AGORA_APP_CERTIFICATE=<your_agora_app_certificate>
AGORA_PSTN_GATEWAY_URL=<https://your-agora-pstn-gateway>
AGORA_PSTN_AUTH_TOKEN=<gateway_bearer_token>
AGORA_PSTN_LOOKUP_SECRET=<shared_secret_for_inbound_call-lookup_callback>
CALL_FALLBACK_CALLER_ID=<+1XXXXXXXXXX>  # approved HotBite business number
CALL_FALLBACK_DIALIN_NUMBER=<+1876XXXXXXX>  # also mirror into app_config above
```

## Migrations
- `20261003010000_call_fallback.sql`, `20261003020000_call_fallback_rpcs.sql` — foundation (Twilio-era).
- `20261122090000_call_fallback_agora_pstn_dialin.sql` — Agora flags + §3 dial-in routes, RPCs, triggers.

Apply (repo convention):
```
supabase db query --linked -f supabase/migrations/20261122090000_call_fallback_agora_pstn_dialin.sql
```

## Deploy functions
```
supabase functions deploy call-fallback-request # §2 online path
supabase functions deploy call-fallback-voice   # §3 inbound lookup is folded in (leg=lookup)
```
> The Agora inbound call-lookup is served by `call-fallback-voice?leg=lookup`
> (folded in to stay under the project's edge-function cap). It uses the Agora
> lookup secret (fail closed), not the Twilio signature.

## Agora must configure
- **Inbound call-lookup callback URL** (point Agora's gateway lookup at):
  `https://<project>.supabase.co/functions/v1/call-fallback-voice?leg=lookup&secret=<AGORA_PSTN_LOOKUP_SECRET>`
  (or send the secret as header `x-agora-lookup-secret`). The function **fails
  closed** if the secret isn't configured/matched.
- Confirm the gateway **outbound** request/response shape and the inbound lookup
  payload field names; adjust the mappings in `_shared/agora_pstn.ts` and
  `call-lookup/index.ts` to match the provisioned contract.

## PENDING (cannot be proven from this repo — verify with Agora/carrier)
- [ ] HotBite's **Agora App ID is enabled for the PSTN/SIP gateway**.
- [ ] A **Jamaican dial-in number** is available (Agora or carrier SIP trunk).
- [ ] The approved **HotBite caller ID displays on Digicel and Flow**.
- [ ] The **inbound-lookup authentication** matches what Agora actually sends
      (do not assume a signature header — confirm the trust setup).

## Privacy / security notes
- Customer number resolved **service-side** at dial time; never in a
  rider-readable row, never returned to a client, redacted from logs.
- Route exposes only relay number + PIN + expiry to the **assigned** rider.
- Validation re-checks assignment + eligibility, matches inbound caller to the
  rider's verified phone, rate-limits PIN attempts, consumes atomically
  (dedupes duplicate/late callbacks), and **fails closed**.
- Routes revoked on delivery, cancellation, reassignment, or expiry
  (`trg_cf_dialin_revoke` + `cf_revoke_dialin_routes`). The server rejects a
  revoked/expired route even if a device still has it cached.
- Recordings **off**. No reverse routing (customer calling the relay back).

## Test matrix (mock-verifiable now; ✦ = needs live carrier/gateway)
- In-app Agora call still works (default path) — unchanged.
- §2 online fallback requested → mock advances states; privacy (no number leak).
- §3 cached dial-in: issue route online, disable Wi-Fi + mobile data (keep
  carrier voice), tap "Call by phone" → native dialer opens to relay + shows PIN
  (no backend request needed). ✦ real bridge.
- Invalid PIN / expired / reassigned / delivered route → `call-lookup` rejects.
- Caller-ID mismatch → rejected when `require_callerid` on.
- Duplicate lookup callbacks → second is rejected (route already consumed).
- Rider hang-up before customer dialing; no-answer; cancellation cleanup.
- Caller-ID privacy (customer sees HotBite number, not the rider's). ✦

## Remaining implementation (next increment)
- Reshape the **§2 online** path (`call-fallback-request`) to the Agora model
  (rider RTC + customer PSTN into the same channel) — currently Twilio-shaped.
- Wire the driver UI: a **"Call customer by phone (no data)"** action that reads
  the cached `DialInRoute` and calls `DialInRouteService.dial()`, shown when the
  online fallback fails and a valid route is cached; issue+cache the route on
  assignment; clear on delivery/sign-out.
