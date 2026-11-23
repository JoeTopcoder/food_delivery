// call-lookup — Agora PSTN inbound call-lookup (the §3 no-mobile-data path).
//
// When a rider (carrier voice, no data) dials the HotBite relay number and
// enters their order PIN, Agora's gateway posts the inbound lookup here. We:
//   1. authenticate the provider callback (fail CLOSED — never trust a public URL),
//   2. validate relay number + PIN + expiry + active order + current assignment +
//      caller-ID match, atomically consuming the route (also dedupes duplicate /
//      late callbacks, since a consumed route is no longer 'active'),
//   3. bridge the rider's phone leg into a private RTC channel, and
//   4. request exactly ONE outbound gateway call to the customer into the SAME
//      channel, with the HotBite caller ID.
//
// The customer's number is resolved server-side and NEVER returned to any client.
// Recordings are off. Phone numbers / PINs are redacted from logs.
//
// Provisioning (live-pending): the exact lookup request + bridge-response shapes
// depend on HotBite's provisioned Agora PSTN gateway — confirm with Agora and
// adjust the field mapping below. Mock-safe until AGORA_PSTN_* + CALL_FALLBACK_*
// secrets are set. See docs/CALL_FALLBACK_AGORA_PSTN.md.
// Ref: https://github.com/AgoraIO-Solutions/pstn-doc/blob/master/CALL-LOOKUP-LAMBDA.md

// deno-lint-ignore-file
declare const Deno: {
  env: { get(k: string): string | undefined }
  serve(h: (req: Request) => Response | Promise<Response>): void
}

// @ts-ignore: Deno URL import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8"
// @ts-ignore: Deno URL import (pre-bundled — fast cold start, see agora-token)
import { RtcTokenBuilder, RtcRole } from "https://esm.sh/agora-access-token@2.0.4"
import {
  getPstnProvider, getCallerId, verifyLookupAuth,
} from "../_shared/agora_pstn.ts"

const admin = createClient(
  Deno.env.get("SUPABASE_URL") ?? "",
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
)
const AGORA_APP_ID = Deno.env.get("AGORA_APP_ID") ?? ""
const AGORA_CERT = Deno.env.get("AGORA_APP_CERTIFICATE") ?? ""

const RIDER_UID = 1          // distinct Agora UIDs for the two gateway legs
const CUSTOMER_UID = 2

function digits(s: string): string { return (s ?? "").replace(/\D/g, "") }

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 })
  const url = new URL(req.url)

  // 1. Authenticate the provider callback — fail closed.
  if (!verifyLookupAuth(req, url)) {
    return new Response(JSON.stringify({ ok: false }), {
      status: 401, headers: { "Content-Type": "application/json" },
    })
  }

  let body: Record<string, unknown> = {}
  try { body = await req.json() } catch { /* some gateways post form data */ }

  // Field mapping — adapt to the provisioned gateway's lookup payload.
  const relay = String(body.called ?? body.to ?? body.relay ?? url.searchParams.get("called") ?? "")
  const pin = digits(String(body.dtmf ?? body.pin ?? body.digits ?? ""))
  const callerPhone = String(body.caller ?? body.from ?? body.callerId ?? "")

  if (!pin) {
    return new Response(JSON.stringify({ ok: false, reason: "no_pin" }), {
      status: 200, headers: { "Content-Type": "application/json" },
    })
  }

  // A private, short-lived channel for this bridge.
  const channel = "cf_dialin_" + crypto.randomUUID().replace(/-/g, "")

  // 2. Validate + atomically consume the route (service role).
  const { data: v, error } = await admin.rpc("cf_validate_dialin_lookup", {
    p_relay: relay, p_pin: pin, p_caller_phone: callerPhone, p_channel: channel,
  })
  if (error || !v?.ok) {
    console.log(`call-lookup rejected: reason=${v?.reason ?? error?.message ?? "unknown"}`)
    return new Response(JSON.stringify({ ok: false, reason: v?.reason ?? "invalid" }), {
      status: 200, headers: { "Content-Type": "application/json" },
    })
  }

  // 3. Rider leg token (gateway bridges the inbound rider call into `channel`).
  let riderToken = ""
  if (AGORA_APP_ID && AGORA_CERT) {
    const exp = Math.floor(Date.now() / 1000) + 3600
    riderToken = RtcTokenBuilder.buildTokenWithUid(
      AGORA_APP_ID, AGORA_CERT, channel, RIDER_UID, RtcRole.PUBLISHER, exp)
  }

  // 4. One outbound customer call into the same channel (customer number is
  //    service-only, taken from the RPC result — never logged, never returned).
  const provider = getPstnProvider()
  const leg = await provider.dialCustomerIntoChannel({
    fallbackId: String(v.route_id),
    channel,
    customerPhone: String(v.customer_phone),
    callerId: getCallerId(),
    customerUid: CUSTOMER_UID,
    requirePress1: true,
  })
  if (!leg.ok) {
    console.log(`call-lookup: customer dial failed route=${v.route_id} err=${leg.error}`)
  }
  console.log(`call-lookup bridged route=${v.route_id} order=${v.order_id} mock=${leg.mock ?? false}`)

  // Response tells the gateway where to bridge the rider leg. The exact schema is
  // gateway-specific — adjust to the provisioned contract.
  return new Response(JSON.stringify({
    ok: true,
    action: "bridge",
    appId: AGORA_APP_ID,
    channel,
    uid: RIDER_UID,
    token: riderToken,
  }), { status: 200, headers: { "Content-Type": "application/json" } })
})
