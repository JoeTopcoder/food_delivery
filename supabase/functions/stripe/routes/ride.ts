// HotBite Rides — card payment route for the consolidated `stripe` function.
// Reached as functions.invoke('stripe/ride', { body: { action, rideId, ... } }).
//
//   authorize : hold the fare on the passenger's card at accept time
//               (manual-capture PaymentIntent, buffered by card_auth_buffer_percent).
//   capture   : at completion, capture the ACTUAL fare (<= hold) then call
//               settle_ride (service_role) which books the driver's 85% as owed.
//   void      : release the hold (ride cancelled before it started).
//
// Caller auth is done in-handler (JWT sub -> users row), exactly like payment.ts.
// settle_ride stays service_role-only; this function holds the service key.

// deno-lint-ignore-file
declare const Deno: {
  env: { get(key: string): string | undefined };
};

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const supabaseServiceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const STRIPE_SECRET_KEY =
  Deno.env.get("STRIPE_SECRET_KEY") || Deno.env.get("STRIPE_SK") || Deno.env.get("STRIPE_API_KEY") || "";

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function stripeRequest(endpoint: string, params: Record<string, string>): Promise<Record<string, unknown>> {
  const r = await fetch(`https://api.stripe.com/v1${endpoint}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${STRIPE_SECRET_KEY}`, "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams(params).toString(),
  });
  return (await r.json()) as Record<string, unknown>;
}
async function stripeGet(endpoint: string): Promise<Record<string, unknown>> {
  const r = await fetch(`https://api.stripe.com/v1${endpoint}`, {
    method: "GET", headers: { Authorization: `Bearer ${STRIPE_SECRET_KEY}` },
  });
  return (await r.json()) as Record<string, unknown>;
}

export async function handle(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!STRIPE_SECRET_KEY) return json({ error: "Stripe is not configured." }, 500);

  const authHeader = request.headers.get("Authorization");
  if (!authHeader) return json({ error: "Missing authorization header." }, 401);
  const token = authHeader.replace(/^Bearer\s+/i, "");
  let userId: string;
  try {
    const payload = JSON.parse(atob(token.split(".")[1]));
    userId = payload.sub as string;
    if (!userId) throw new Error("no sub");
  } catch {
    return json({ error: "Invalid token." }, 401);
  }

  const admin = createClient(supabaseUrl, supabaseServiceRoleKey);
  const { data: userRow } = await admin.from("users").select("id, email, name").eq("id", userId).maybeSingle();
  if (!userRow) return json({ error: "Unauthorized" }, 401);

  let body: Record<string, unknown> = {};
  try { body = await request.json(); } catch { return json({ error: "Invalid JSON body" }, 400); }

  const action = String(body.action ?? "").trim();
  const rideId = String(body.rideId ?? "").trim();
  if (!rideId) return json({ error: "rideId required" }, 400);

  // Load the ride and verify the caller is its passenger or its assigned driver.
  const { data: ride } = await admin
    .from("ride_requests")
    .select("id, customer_id, driver_id, payment_method, payment_status, ride_status, final_fare, offer_cents, stripe_payment_intent_id, settled")
    .eq("id", rideId)
    .maybeSingle();
  if (!ride) return json({ error: "Ride not found." }, 404);

  let isDriver = false;
  if (ride.driver_id) {
    const { data: drv } = await admin.from("drivers").select("user_id").eq("id", ride.driver_id).maybeSingle();
    isDriver = drv?.user_id === userId;
  }
  const isPassenger = ride.customer_id === userId;
  if (!isPassenger && !isDriver) return json({ error: "Not your ride." }, 403);

  if (ride.payment_method !== "card") return json({ error: "Ride is not a card payment." }, 400);

  const { data: settings } = await admin.from("ride_settings").select("card_auth_buffer_percent").eq("id", 1).maybeSingle();
  const buffer = Number(settings?.card_auth_buffer_percent ?? 0);
  const fareCents = Math.round(Number(ride.final_fare ?? 0) * 100) || Number(ride.offer_cents ?? 0);

  // ── authorize: place the hold on the passenger's card ─────────────────────
  if (action === "authorize") {
    if (!isPassenger) return json({ error: "Only the passenger can authorize." }, 403);
    if (!["driver_assigned", "driver_arriving", "driver_arrived"].includes(String(ride.ride_status))) {
      return json({ error: "Ride is not in an authorizable state." }, 400);
    }
    if (ride.payment_status === "authorized" && ride.stripe_payment_intent_id) {
      return json({ success: true, already: true, paymentIntentId: ride.stripe_payment_intent_id });
    }
    if (fareCents <= 0) return json({ error: "Ride has no fare to authorize." }, 400);

    const holdCents = Math.round(fareCents * (1 + buffer / 100));
    const paymentMethodId = String(body.paymentMethodId ?? "").trim();
    const { data: custRow } = await admin.from("users").select("stripe_customer_id").eq("id", userId).maybeSingle();
    const customerId = custRow?.stripe_customer_id as string | undefined;

    const params: Record<string, string> = {
      amount: String(holdCents),
      currency: "jmd",
      capture_method: "manual",
      "metadata[ride_id]": rideId,
      "metadata[user_id]": userId,
      "metadata[type]": "ride",
      description: `Ride hold ${rideId}`,
    };
    if (customerId) params["customer"] = customerId;
    if (paymentMethodId && customerId) {
      params["payment_method"] = paymentMethodId;
      params["off_session"] = "true";
      params["confirm"] = "true";
      params["payment_method_types[]"] = "card";
    } else {
      params["automatic_payment_methods[enabled]"] = "true";
    }

    const pi = await stripeRequest("/payment_intents", params);
    if (pi.error) {
      const err = pi.error as Record<string, unknown>;
      // A card needing authentication returns a client secret for the app to confirm.
      const piObj = (err.payment_intent ?? null) as Record<string, unknown> | null;
      if (piObj?.client_secret) {
        await admin.from("ride_requests").update({ stripe_payment_intent_id: piObj.id as string }).eq("id", rideId);
        return json({ requiresAction: true, clientSecret: piObj.client_secret, paymentIntentId: piObj.id });
      }
      return json({ error: err.message ?? "Authorization failed." }, 400);
    }

    await admin.from("ride_requests").update({
      stripe_payment_intent_id: pi.id as string,
      payment_status: pi.status === "requires_capture" ? "authorized" : "pending",
    }).eq("id", rideId);

    if (pi.status === "requires_capture") {
      return json({ success: true, paymentIntentId: pi.id, status: pi.status });
    }
    // Not yet held — hand the client secret back for the Payment Sheet to confirm.
    return json({ requiresAction: true, clientSecret: pi.client_secret, paymentIntentId: pi.id, status: pi.status });
  }

  // ── capture: take the actual fare at completion, then settle ──────────────
  if (action === "capture") {
    if (!ride.stripe_payment_intent_id) return json({ error: "No authorization on this ride." }, 400);
    if (String(ride.ride_status) !== "ride_completed") return json({ error: "Ride is not completed." }, 400);

    // Idempotent: if already settled, nothing to do.
    if (ride.settled) return json({ success: true, already: true });

    const pi = await stripeGet(`/payment_intents/${encodeURIComponent(ride.stripe_payment_intent_id as string)}`);
    if (pi.error) return json({ error: "Authorization not found at Stripe." }, 404);

    const piStatus = String(pi.status);
    if (piStatus === "requires_capture") {
      // Capture the ACTUAL fare (never more than the hold).
      const cap = await stripeRequest(`/payment_intents/${encodeURIComponent(ride.stripe_payment_intent_id as string)}/capture`, {
        amount_to_capture: String(fareCents),
      });
      if (cap.error) {
        const err = cap.error as Record<string, unknown>;
        return json({ error: err.message ?? "Capture failed." }, 400);
      }
    } else if (piStatus !== "succeeded") {
      return json({ error: `Authorization cannot be captured (status ${piStatus}).` }, 400);
    }

    // Book the settlement (driver 85% owed, platform 15%). Idempotent in SQL.
    const { data: s, error: sErr } = await admin.rpc("settle_ride", { p_ride_id: rideId });
    if (sErr) return json({ error: `Settlement failed: ${sErr.message}` }, 500);
    return json({ success: true, settlement: s });
  }

  // ── void: release the hold on a cancelled ride ────────────────────────────
  if (action === "void") {
    if (!ride.stripe_payment_intent_id) return json({ success: true, already: true });
    const cancel = await stripeRequest(`/payment_intents/${encodeURIComponent(ride.stripe_payment_intent_id as string)}/cancel`, {});
    if (cancel.error) {
      const err = cancel.error as Record<string, unknown>;
      // Already cancelled / uncancelable → treat as done.
      return json({ success: true, note: String(err.message ?? "already released") });
    }
    await admin.from("ride_requests").update({ payment_status: "cancelled" }).eq("id", rideId);
    return json({ success: true });
  }

  return json({ error: `Unknown action: ${action}` }, 400);
}
