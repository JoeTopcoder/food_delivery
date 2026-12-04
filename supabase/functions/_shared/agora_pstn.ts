// _shared/agora_pstn.ts — Agora PSTN/SIP gateway client (provider-isolated).
//
// Private phone fallback over Agora's PSTN gateway. Unlike the Twilio model
// (both legs are phone calls), with Agora:
//   • the RIDER is in an Agora RTC channel (in-app, or bridged in via the
//     carrier dial-in / inbound-lookup path when they have no mobile data), and
//   • the CUSTOMER is dialed OUT over PSTN by the gateway INTO that same channel.
// The two parties share one private, short-lived RTC channel and never see each
// other's real number.
//
// PROVISIONING (live-pending — cannot be proven from this repo):
//   - HotBite's Agora App ID must be enabled for the PSTN/SIP gateway.
//   - A Jamaican dial-in number (Agora or a carrier SIP trunk) for the no-data
//     path, and an approved HotBite caller ID that displays on Digicel + Flow.
// Until AGORA_PSTN_* env is set, this falls back to a clearly-labelled MOCK that
// places NO real/paid calls. See docs/CALL_FALLBACK_AGORA_PSTN.md.
//
// Ref: https://github.com/AgoraIO-Solutions/pstn-doc
//      https://github.com/AgoraIO-Solutions/pstn-doc/blob/master/CALL-LOOKUP-LAMBDA.md

declare const Deno: { env: { get(k: string): string | undefined } }

export interface OutboundCustomerLegArgs {
  fallbackId: string
  channel: string          // private Agora RTC channel for this attempt
  customerPhone: string    // E.164, server-resolved — NEVER sent to any client
  callerId: string         // approved HotBite caller ID (E.164)
  customerUid: number      // distinct Agora UID for the gateway (customer) leg
  requirePress1: boolean   // gate join on DTMF 1 to cut voicemail connects
}
export interface LegResult { ok: boolean; sid?: string; mock?: boolean; error?: string }

export interface PstnProvider {
  readonly name: string
  readonly isMock: boolean
  /** Ask the gateway to dial the customer's phone INTO `channel`. */
  dialCustomerIntoChannel(a: OutboundCustomerLegArgs): Promise<LegResult>
  /** Tear down a gateway leg (customer PSTN leg) by its provider id. */
  endLeg(sid: string): Promise<void>
}

// ── Agora PSTN gateway (REST) ───────────────────────────────────────────────
// The exact request shape depends on the provisioned gateway deployment; the
// endpoint + auth are env-driven so this adapts without code changes. Auth is a
// bearer token issued for HotBite's gateway (do NOT assume a signature scheme —
// confirm the provisioned contract with Agora).
class AgoraGatewayProvider implements PstnProvider {
  name = 'agora_pstn'; isMock = false
  constructor(
    private baseUrl: string,
    private authToken: string,
    private appId: string,
  ) {}

  async dialCustomerIntoChannel(a: OutboundCustomerLegArgs): Promise<LegResult> {
    try {
      const resp = await fetch(`${this.baseUrl.replace(/\/$/, '')}/pstn/outbound`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${this.authToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          appId: this.appId,
          channel: a.channel,
          to: a.customerPhone,
          callerId: a.callerId,
          uid: a.customerUid,
          requireDtmf: a.requirePress1 ? '1' : undefined,
          // Correlates provider callbacks back to our attempt.
          reference: a.fallbackId,
        }),
      })
      if (!resp.ok) return { ok: false, error: `agora_pstn_${resp.status}` }
      const d = await resp.json().catch(() => ({}))
      return { ok: true, sid: d.callId ?? d.sid ?? d.id }
    } catch (e) {
      return { ok: false, error: `agora_pstn_exception` }
    }
  }

  async endLeg(sid: string): Promise<void> {
    try {
      await fetch(`${this.baseUrl.replace(/\/$/, '')}/pstn/hangup`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${this.authToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ appId: this.appId, callId: sid }),
      })
    } catch { /* best-effort */ }
  }
}

// ── Mock (no real/paid calls; never presented to users as a real connection) ─
class MockPstnProvider implements PstnProvider {
  name = 'mock'; isMock = true
  async dialCustomerIntoChannel(_a: OutboundCustomerLegArgs): Promise<LegResult> {
    return { ok: true, sid: 'MOCK_PSTN_' + crypto.randomUUID(), mock: true }
  }
  async endLeg(_sid: string): Promise<void> { /* no-op */ }
}

export function getPstnProvider(): PstnProvider {
  const provider = (Deno.env.get('CALL_FALLBACK_PROVIDER') ?? 'mock').toLowerCase()
  const baseUrl = Deno.env.get('AGORA_PSTN_GATEWAY_URL') ?? ''
  const token = Deno.env.get('AGORA_PSTN_AUTH_TOKEN') ?? ''
  const appId = Deno.env.get('AGORA_APP_ID') ?? ''
  if (provider === 'agora' && baseUrl && token && appId) {
    return new AgoraGatewayProvider(baseUrl, token, appId)
  }
  return new MockPstnProvider()
}

/** Approved HotBite business caller ID shown to the customer. */
export function getCallerId(): string {
  return Deno.env.get('CALL_FALLBACK_CALLER_ID') ?? '+10000000000'
}

/** The Jamaican relay/dial-in number riders call on the no-data path. */
export function getDialInNumber(): string {
  return Deno.env.get('CALL_FALLBACK_DIALIN_NUMBER') ?? ''
}

// ── Inbound call-lookup auth ────────────────────────────────────────────────
// Agora's inbound call-lookup posts to our callback when a rider dials the relay
// number. Do NOT trust an unauthenticated public request. The exact mechanism
// depends on the provisioned gateway — confirm with Agora. We support a shared
// secret (header or query) by default; fail CLOSED when it isn't configured.
export function verifyLookupAuth(req: Request, url: URL): boolean {
  const secret = Deno.env.get('AGORA_PSTN_LOOKUP_SECRET') ?? ''
  if (!secret) return false // fail closed — never trust a public URL blindly
  const provided =
    req.headers.get('x-agora-lookup-secret') ??
    url.searchParams.get('secret') ??
    ''
  // Constant-time-ish compare.
  if (provided.length !== secret.length) return false
  let diff = 0
  for (let i = 0; i < secret.length; i++) diff |= provided.charCodeAt(i) ^ secret.charCodeAt(i)
  return diff === 0
}
