// duffel-webhook — public HTTPS endpoint for Duffel webhook deliveries.
//
// Paste this function's URL into Duffel → Developers → Webhooks:
//   https://<project-ref>.supabase.co/functions/v1/duffel-webhook
//
// verify_jwt is OFF (Duffel can't present a Supabase JWT). Instead we verify
// Duffel's own HMAC signature (X-Duffel-Signature) when a webhook secret is set
// in the DUFFEL_WEBHOOK_SECRET env var. Every event is logged to
// duffel_webhook_events; booking statuses are best-effort synced.
//
// Handled events → local booking status:
//   order.created                     flight_bookings.status  = confirmed
//   order_cancellation.confirmed      flight_bookings.status  = cancelled (+cancelled_at)
//   stays.booking.created             stay_bookings.status    = confirmed
//   stays.booking.cancelled           stay_bookings.status    = cancelled
//   cars.booking.created              car_bookings.status     = confirmed
//   cars.booking.cancelled            car_bookings.status     = cancelled
// Everything else is logged only (still returns 200 so Duffel marks it delivered).

// deno-lint-ignore-file
declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const webhookSecret = Deno.env.get("DUFFEL_WEBHOOK_SECRET") ?? "";
const admin = createClient(supabaseUrl, serviceRoleKey);

const json = (b: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { "Content-Type": "application/json" } });

// Verify Duffel's signature. Header form: "t=<ts>,v1=<hex>", where the signed
// payload is `<ts>.<rawBody>` HMAC-SHA256'd with the webhook secret. Returns
// null when no secret is configured (verification skipped), else true/false.
async function verifySignature(rawBody: string, header: string | null): Promise<boolean | null> {
  if (!webhookSecret) return null;
  if (!header) return false;
  const parts = Object.fromEntries(
    header.split(",").map((kv) => {
      const i = kv.indexOf("=");
      return [kv.slice(0, i).trim(), kv.slice(i + 1).trim()];
    }),
  ) as Record<string, string>;
  const ts = parts.t;
  const given = parts.v1;
  if (!ts || !given) return false;
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw", enc.encode(webhookSecret),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const sigBuf = await crypto.subtle.sign("HMAC", key, enc.encode(`${ts}.${rawBody}`));
  const hex = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, "0")).join("");
  // constant-time-ish compare
  if (hex.length !== given.length) return false;
  let diff = 0;
  for (let i = 0; i < hex.length; i++) diff |= hex.charCodeAt(i) ^ given.charCodeAt(i);
  return diff === 0;
}

// Pull the order/booking id the event is about, from the various payload shapes
// Duffel uses across products.
function objectId(data: Record<string, unknown>): string | null {
  const d = (data.object ?? data) as Record<string, unknown>;
  const cand = d.order_id ?? d.booking_id ?? d.id;
  return cand ? String(cand) : null;
}

// Best-effort sync of a local booking row. Never throws — a failed match still
// returns 200 so Duffel considers the event delivered.
async function syncBooking(type: string, oid: string | null): Promise<boolean> {
  if (!oid) return false;
  try {
    if (type === "order.created") {
      const { count } = await admin.from("flight_bookings")
        .update({ status: "confirmed" }, { count: "exact" })
        .eq("duffel_order_id", oid);
      return (count ?? 0) > 0;
    }
    if (type === "order_cancellation.confirmed" || type === "order.cancelled") {
      const { count } = await admin.from("flight_bookings")
        .update({ status: "cancelled", cancelled_at: new Date().toISOString() }, { count: "exact" })
        .eq("duffel_order_id", oid);
      return (count ?? 0) > 0;
    }
    if (type === "stays.booking.created") {
      const { count } = await admin.from("stay_bookings")
        .update({ status: "confirmed" }, { count: "exact" })
        .eq("duffel_booking_id", oid);
      return (count ?? 0) > 0;
    }
    if (type === "stays.booking.cancelled") {
      const { count } = await admin.from("stay_bookings")
        .update({ status: "cancelled" }, { count: "exact" })
        .eq("duffel_booking_id", oid);
      return (count ?? 0) > 0;
    }
    if (type === "cars.booking.created") {
      const { count } = await admin.from("car_bookings")
        .update({ status: "confirmed" }, { count: "exact" })
        .eq("duffel_booking_id", oid);
      return (count ?? 0) > 0;
    }
    if (type === "cars.booking.cancelled") {
      const { count } = await admin.from("car_bookings")
        .update({ status: "cancelled" }, { count: "exact" })
        .eq("duffel_booking_id", oid);
      return (count ?? 0) > 0;
    }
  } catch (_e) {
    // swallow — logged below, still ack
  }
  return false;
}

Deno.serve(async (req) => {
  if (req.method === "GET" || req.method === "HEAD") {
    // A browser/health check — confirm the endpoint is live.
    return json({ ok: true, service: "duffel-webhook" });
  }
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const rawBody = await req.text();
  const sigHeader = req.headers.get("X-Duffel-Signature") ?? req.headers.get("x-duffel-signature");
  const sigOk = await verifySignature(rawBody, sigHeader);

  // A configured secret that fails to verify → reject (someone spoofing). When
  // no secret is set yet (sigOk === null) we accept, so the Duffel "test webhook"
  // ping succeeds before you've wired the secret.
  if (sigOk === false) return json({ error: "invalid_signature" }, 401);

  let evt: Record<string, unknown> = {};
  try {
    evt = JSON.parse(rawBody) as Record<string, unknown>;
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const type = String(evt.type ?? "unknown");
  const eventId = evt.id ? String(evt.id) : null;
  const data = (evt.data ?? {}) as Record<string, unknown>;
  const oid = objectId(data);

  const handled = await syncBooking(type, oid);

  // Log (upsert on duffel_event_id so Duffel retries don't duplicate rows).
  try {
    await admin.from("duffel_webhook_events").upsert({
      duffel_event_id: eventId,
      type,
      object_id: oid,
      signature_ok: sigOk,
      handled,
      payload: evt,
    }, { onConflict: "duffel_event_id", ignoreDuplicates: true });
  } catch (_e) {
    // audit log failure shouldn't fail the ack
  }

  return json({ received: true, type, handled });
});
