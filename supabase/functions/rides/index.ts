// HotBite Rides — quote & request-creation edge function.
//
//   action "quote"  : server-computes the driving distance (OSRM, haversine
//                     fallback) and returns the official fare + floor from
//                     rides_price_quote. The app NEVER supplies distance for
//                     pricing — this function is the only trusted source.
//   action "create" : recomputes distance server-side, then calls
//                     create_ride_request AS THE USER (their JWT is forwarded,
//                     so auth.uid() pins the request to the caller and all the
//                     offer-bound / area / idempotency checks run in SQL).
//
// Deployed with the default JWT gate ON: the platform validates the caller,
// and we forward the same token to PostgREST so SECURITY DEFINER RPCs that pin
// to auth.uid() keep working.

// deno-lint-ignore-file
declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// Straight-line distance (km) — fallback when OSRM is unreachable.
function haversineKm(aLat: number, aLng: number, bLat: number, bLng: number): number {
  const R = 6371;
  const dLat = ((bLat - aLat) * Math.PI) / 180;
  const dLng = ((bLng - aLng) * Math.PI) / 180;
  const s =
    Math.sin(dLat / 2) ** 2 +
    Math.cos((aLat * Math.PI) / 180) * Math.cos((bLat * Math.PI) / 180) * Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(s), Math.sqrt(1 - s));
}

// Road distance (km) from the public OSRM demo (same endpoint the app uses).
// Returns a haversine estimate (×1.3 road factor) if OSRM fails.
async function roadDistanceKm(aLat: number, aLng: number, bLat: number, bLng: number): Promise<number> {
  const straight = haversineKm(aLat, aLng, bLat, bLng);
  try {
    const url = `https://router.project-osrm.org/route/v1/driving/${aLng},${aLat};${bLng},${bLat}?overview=false`;
    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), 6000);
    const r = await fetch(url, { signal: ctrl.signal });
    clearTimeout(t);
    const data = (await r.json()) as Record<string, unknown>;
    const routes = (data.routes ?? []) as Array<Record<string, unknown>>;
    if (routes.length > 0 && typeof routes[0].distance === "number") {
      return (routes[0].distance as number) / 1000;
    }
  } catch (_) { /* fall through */ }
  return straight * 1.3;
}

Deno.serve(async (request: Request): Promise<Response> => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const authHeader = request.headers.get("Authorization");
  if (!authHeader) return json({ error: "Missing authorization header." }, 401);

  // User-scoped client: forwards the caller's JWT so auth.uid() resolves in RPCs.
  const userClient = createClient(SUPABASE_URL, ANON_KEY, {
    global: { headers: { Authorization: authHeader } },
  });

  let body: Record<string, unknown> = {};
  try { body = await request.json(); } catch { return json({ error: "Invalid JSON body" }, 400); }

  const action = String(body.action ?? "quote").trim();
  const pLat = Number(body.pickupLat);
  const pLng = Number(body.pickupLng);
  const dLat = Number(body.destLat);
  const dLng = Number(body.destLng);
  const areaId = String(body.areaId ?? "").trim();
  const vehicleClass = String(body.vehicleClass ?? "standard").trim();

  if ([pLat, pLng, dLat, dLng].some((v) => !Number.isFinite(v))) {
    return json({ error: "pickupLat/Lng and destLat/Lng are required." }, 400);
  }
  if (!areaId) return json({ error: "areaId is required." }, 400);

  const distanceKm = Number((await roadDistanceKm(pLat, pLng, dLat, dLng)).toFixed(3));

  // ── quote ─────────────────────────────────────────────────────────────────
  if (action === "quote") {
    const { data, error } = await userClient.rpc("rides_price_quote", {
      p_area_id: areaId, p_vehicle_class: vehicleClass, p_distance_km: distanceKm,
    });
    if (error) return json({ error: `Quote failed: ${error.message}` }, 400);
    const q = (Array.isArray(data) ? data[0] : data) as Record<string, unknown> | null;
    if (!q) return json({ error: "No fare for this area." }, 404);
    return json({
      distanceKm,
      officialFareCents: q.official_fare_cents,
      floorCents: q.floor_cents,
      fareRuleId: q.fare_rule_id,
      currency: q.currency_code,
      launchReady: q.launch_ready,
    });
  }

  // ── create ──────────────────────────────────────────────────────────────
  if (action === "create") {
    const offerCents = Number(body.offerCents);
    if (!Number.isFinite(offerCents) || offerCents <= 0) {
      return json({ error: "offerCents (> 0) is required." }, 400);
    }
    const rideType = String(body.rideType ?? "city").trim();
    const paymentMethod = String(body.paymentMethod ?? "cash").trim();
    const scheduledFor = body.scheduledFor ? String(body.scheduledFor) : null;
    const requestKey = String(body.requestKey ?? crypto.randomUUID()).trim();

    const { data, error } = await userClient.rpc("create_ride_request", {
      p_pickup_address: String(body.pickupAddress ?? ""),
      p_pickup_lat: pLat, p_pickup_lng: pLng,
      p_dest_address: String(body.destAddress ?? ""),
      p_dest_lat: dLat, p_dest_lng: dLng,
      p_distance_km: distanceKm,
      p_ride_type: rideType,
      p_area_id: areaId,
      p_vehicle_class: vehicleClass,
      p_offer_cents: Math.round(offerCents),
      p_payment_method: paymentMethod,
      p_scheduled_for: scheduledFor,
      p_request_key: requestKey,
    });
    if (error) {
      // Surface the SQL guard (offer_above_official / offer_below_floor / area_not_enabled …).
      return json({ error: error.message, code: (error as { code?: string }).code ?? null }, 400);
    }
    const row = (Array.isArray(data) ? data[0] : data) as Record<string, unknown> | null;
    return json({
      rideId: row?.ride_id,
      officialFareCents: row?.official_fare_cents,
      floorCents: row?.floor_cents,
      status: row?.status,
      distanceKm,
    });
  }

  return json({ error: `Unknown action: ${action}` }, 400);
});
