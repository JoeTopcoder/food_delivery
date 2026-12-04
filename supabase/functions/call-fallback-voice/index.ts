// call-fallback-voice — Twilio Programmable Voice webhook for the private bridge.
//
// Driver leg answered  -> <Gather> "HotBite is connecting your customer call.
//                          Press 1 to continue." (prevents voicemail auto-dial)
// Driver presses 1     -> resolve customer number (service role) and <Dial> it
//                          with the HotBite caller ID (customer never sees driver #)
// Status callbacks     -> update the fallback session state.
//
// Signature-verified. verify_jwt=false (Twilio can't send a Supabase JWT).
// Deploy: supabase functions deploy call-fallback-voice --no-verify-jwt
// deno-lint-ignore-file
declare const Deno: { env: { get(k: string): string | undefined }; serve(h:(r:Request)=>Response|Promise<Response>):void }
// @ts-ignore
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8"
// @ts-ignore: Deno URL import (pre-bundled — fast cold start)
import { RtcTokenBuilder, RtcRole } from "https://esm.sh/agora-access-token@2.0.4"
import { verifyTwilioSignature, getCallerId, getTwilioAuthToken } from "../_shared/telephony.ts"
import {
  getPstnProvider, getCallerId as getPstnCallerId, verifyLookupAuth,
} from "../_shared/agora_pstn.ts"

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? ""
const SERVICE_KEY  = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""
const admin = createClient(SUPABASE_URL, SERVICE_KEY)
const AGORA_APP_ID = Deno.env.get("AGORA_APP_ID") ?? ""
const AGORA_CERT = Deno.env.get("AGORA_APP_CERTIFICATE") ?? ""
const LK_RIDER_UID = 1
const LK_CUSTOMER_UID = 2
const lkDigits = (s: string) => (s ?? "").replace(/\D/g, "")

// Agora PSTN inbound call-lookup (§3 no-mobile-data dial-in). Folded in here to
// avoid a new edge function (project function cap). Authenticated with the Agora
// lookup secret (fail CLOSED) — NOT the Twilio signature. JSON in/out.
async function handleAgoraLookup(req: Request, url: URL): Promise<Response> {
  if (!verifyLookupAuth(req, url)) {
    return new Response(JSON.stringify({ ok: false }), {
      status: 401, headers: { "Content-Type": "application/json" } })
  }
  let body: Record<string, unknown> = {}
  try { body = await req.json() } catch { /* some gateways post form */ }
  const relay = String(body.called ?? body.to ?? body.relay ?? url.searchParams.get("called") ?? "")
  const pin = lkDigits(String(body.dtmf ?? body.pin ?? body.digits ?? ""))
  const callerPhone = String(body.caller ?? body.from ?? body.callerId ?? "")
  if (!pin) {
    return new Response(JSON.stringify({ ok: false, reason: "no_pin" }),
      { status: 200, headers: { "Content-Type": "application/json" } })
  }
  const channel = "cf_dialin_" + crypto.randomUUID().replace(/-/g, "")
  const { data: v, error } = await admin.rpc("cf_validate_dialin_lookup", {
    p_relay: relay, p_pin: pin, p_caller_phone: callerPhone, p_channel: channel })
  if (error || !v?.ok) {
    console.log(`call-lookup rejected: reason=${v?.reason ?? error?.message ?? "unknown"}`)
    return new Response(JSON.stringify({ ok: false, reason: v?.reason ?? "invalid" }),
      { status: 200, headers: { "Content-Type": "application/json" } })
  }
  let riderToken = ""
  if (AGORA_APP_ID && AGORA_CERT) {
    const exp = Math.floor(Date.now() / 1000) + 3600
    riderToken = RtcTokenBuilder.buildTokenWithUid(
      AGORA_APP_ID, AGORA_CERT, channel, LK_RIDER_UID, RtcRole.PUBLISHER, exp)
  }
  const pstn = getPstnProvider()
  const legR = await pstn.dialCustomerIntoChannel({
    fallbackId: String(v.route_id), channel, customerPhone: String(v.customer_phone),
    callerId: getPstnCallerId(), customerUid: LK_CUSTOMER_UID, requirePress1: true })
  console.log(`call-lookup bridged route=${v.route_id} order=${v.order_id} mock=${legR.mock ?? false}`)
  return new Response(JSON.stringify({
    ok: true, action: "bridge", appId: AGORA_APP_ID, channel, uid: LK_RIDER_UID, token: riderToken,
  }), { status: 200, headers: { "Content-Type": "application/json" } })
}

const xml = (twiml: string) =>
  new Response(`<?xml version="1.0" encoding="UTF-8"?><Response>${twiml}</Response>`,
    { status: 200, headers: { "Content-Type": "text/xml" } })
const esc = (s: string) => s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;")

Deno.serve(async (req: Request) => {
  const url = new URL(req.url)
  const leg = url.searchParams.get("leg") ?? "driver"

  // Agora PSTN inbound call-lookup (§3) — JSON + Agora auth, before the Twilio
  // form/signature path below.
  if (leg === "lookup") return await handleAgoraLookup(req, url)

  const fallbackId = url.searchParams.get("fallback_id") ?? ""
  const step = url.searchParams.get("step") ?? ""

  // Parse form body (Twilio posts application/x-www-form-urlencoded)
  const form = new URLSearchParams(await req.text())
  const params: Record<string,string> = {}
  for (const [k,v] of form) params[k] = v

  // Verify Twilio signature against the FULL request URL + params.
  const token = getTwilioAuthToken()
  const sig = req.headers.get("X-Twilio-Signature") ?? ""
  if (token) {
    const ok = await verifyTwilioSignature(token, req.url, params, sig)
    if (!ok) return new Response("forbidden", { status: 403 })
  }
  if (!fallbackId) return xml(`<Hangup/>`)

  // ── Status callback leg ────────────────────────────────────────────────────
  if (leg === "status") {
    const callStatus = params["CallStatus"] ?? ""
    const map: Record<string,string> = {
      "completed": "completed", "no-answer": "no_answer", "busy": "no_answer",
      "failed": "failed", "canceled": "cancelled",
    }
    const newStatus = map[callStatus]
    if (newStatus) {
      await admin.rpc("cf_set_status", { p_fallback_id: fallbackId, p_expected_status: null,
        p_new_status: newStatus, p_failure_code: newStatus === "failed" ? "provider_failed" : null })
    }
    return new Response("ok", { status: 200 })
  }

  // ── Driver leg: ask for press-1 (prevents dialing customer into voicemail) ──
  if (leg === "driver" && step !== "gather") {
    const action = `${SUPABASE_URL}/functions/v1/call-fallback-voice?fallback_id=${fallbackId}&leg=driver&step=gather`
    return xml(
      `<Gather numDigits="1" timeout="10" action="${esc(action)}" method="POST">` +
      `<Say voice="alice">HotBite is connecting your customer call. Press 1 to continue.</Say>` +
      `</Gather><Say voice="alice">No input received. Goodbye.</Say><Hangup/>`)
  }

  // ── Driver pressed a key: only "1" proceeds to dial the customer ───────────
  if (leg === "driver" && step === "gather") {
    if ((params["Digits"] ?? "") !== "1") {
      await admin.rpc("cf_set_status", { p_fallback_id: fallbackId, p_expected_status: null,
        p_new_status: "cancelled", p_failure_code: "driver_no_press" })
      return xml(`<Say voice="alice">Cancelled.</Say><Hangup/>`)
    }
    // Re-authorize + resolve the customer number server-side, right before dialing.
    const { data: ph } = await admin.rpc("cf_resolve_phones", { p_fallback_id: fallbackId })
    if (!ph?.ok) {
      await admin.rpc("cf_set_status", { p_fallback_id: fallbackId, p_expected_status: null,
        p_new_status: "failed", p_failure_code: "unauthorized_at_dial" })
      return xml(`<Say voice="alice">This call is no longer available. Goodbye.</Say><Hangup/>`)
    }
    await admin.rpc("cf_set_status", { p_fallback_id: fallbackId, p_expected_status: "awaiting_driver_press",
      p_new_status: "dialing_customer" })
    // Dial the customer with the HotBite caller ID explicitly — the driver's
    // number is NOT forwarded. On bridge, mark bridged via dial action callback.
    const dialStatus = `${SUPABASE_URL}/functions/v1/call-fallback-voice?fallback_id=${fallbackId}&leg=status`
    return xml(
      `<Say voice="alice">Connecting you now.</Say>` +
      `<Dial callerId="${esc(getCallerId())}" record="do-not-record" answerOnBridge="true" ` +
      `action="${esc(dialStatus)}" method="POST">` +
      `<Number>${esc(ph.customer_phone as string)}</Number></Dial>`)
  }

  return xml(`<Hangup/>`)
})
