// Duffel flights proxy.
//
// The Duffel API key is a server-side secret and must NEVER ship in the
// Flutter app (anything in the APK is extractable). The flight module calls
// this function; this function alone holds DUFFEL_API_KEY and talks to Duffel.
//
// Actions (POST JSON body, `{ "action": "...", ... }`):
//   search       → create an offer request and return offers
//   get_offer    → fetch the latest version of a single offer
//   seat_maps    → the seat map(s) for an offer (available seats + prices)
//   create_order → book a selected offer (passengers + payment [+ seat services])
//
// Secret required:  supabase secrets set DUFFEL_API_KEY=duffel_test_xxx
import { corsHeaders } from "../_shared/cors.ts";

const DUFFEL_BASE = "https://api.duffel.com";
const DUFFEL_VERSION = "v2";

// ── Pricing / markup ──────────────────────────────────────────────────────
// HotBite's margin on flights. The RULE lives here on the server, never in the
// app: the function returns a `sell_amount` (what the customer sees and pays)
// alongside `total_amount` (the real Duffel net we actually pay Duffel). The
// customer's card is charged the sell amount; Duffel is always paid the net, so
// the markup can never corrupt the Duffel balance payment. Margin = sell − net.
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

interface Markup {
  enabled: boolean;
  farePct: number; // on the airfare
  ancPct: number; // on seats + bags (ancillaries)
}

const DEFAULT_MARKUP: Markup = { enabled: true, farePct: 15, ancPct: 25 };

function clampNum(n: number, lo: number, hi: number): number {
  return Math.min(hi, Math.max(lo, n));
}

// Reads the markup from the shared `app_config` table (keys
// flight_markup_pct / flight_ancillary_markup_pct / flight_markup_enabled), so
// it can be tuned from admin without redeploying anything. Falls back to the
// defaults on any error, and clamps the fare markup to 0–25%.
async function loadMarkup(): Promise<Markup> {
  if (!SUPABASE_URL || !SERVICE_ROLE) return DEFAULT_MARKUP;
  try {
    const keys =
      "flight_markup_pct,flight_ancillary_markup_pct,flight_markup_enabled";
    const res = await fetch(
      `${SUPABASE_URL}/rest/v1/app_config?select=key,value&key=in.(${keys})`,
      { headers: { apikey: SERVICE_ROLE, Authorization: `Bearer ${SERVICE_ROLE}` } },
    );
    if (!res.ok) return DEFAULT_MARKUP;
    const rows = (await res.json()) as Array<{ key: string; value: string }>;
    const map: Record<string, string> = {};
    for (const r of rows) {
      map[r.key] = String(r.value ?? "").trim().replace(/^"|"$/g, "");
    }
    const num = (k: string, d: number) => {
      const n = parseFloat(map[k]);
      return Number.isFinite(n) ? n : d;
    };
    const enabled = map["flight_markup_enabled"] === undefined
      ? DEFAULT_MARKUP.enabled
      : map["flight_markup_enabled"] === "true" ||
        map["flight_markup_enabled"] === "1";
    return {
      enabled,
      farePct: clampNum(num("flight_markup_pct", DEFAULT_MARKUP.farePct), 0, 25),
      ancPct: clampNum(num("flight_ancillary_markup_pct", DEFAULT_MARKUP.ancPct), 0, 100),
    };
  } catch (_) {
    return DEFAULT_MARKUP;
  }
}

// The flat cancellation fee HotBite keeps when a customer cancels (fare
// currency). Read from app_config; 0 on any error.
async function loadCancellationFee(): Promise<number> {
  if (!SUPABASE_URL || !SERVICE_ROLE) return 0;
  try {
    const res = await fetch(
      `${SUPABASE_URL}/rest/v1/app_config?select=value&key=eq.flight_cancellation_fee`,
      { headers: { apikey: SERVICE_ROLE, Authorization: `Bearer ${SERVICE_ROLE}` } },
    );
    if (!res.ok) return 0;
    const rows = (await res.json()) as Array<{ value: string }>;
    const raw = String(rows[0]?.value ?? "").trim().replace(/^"|"$/g, "");
    const n = parseFloat(raw);
    return Number.isFinite(n) && n > 0 ? n : 0;
  } catch (_) {
    return 0;
  }
}

// The customer-facing (marked-up) price as a 2-decimal string. Returns the net
// unchanged when markup is off, zero/negative, or the amount is missing.
function sellAmount(
  amount: string | null | undefined,
  pct: number,
  enabled: boolean,
): string | null {
  if (amount === null || amount === undefined) return null;
  const n = parseFloat(String(amount));
  if (!Number.isFinite(n)) return amount;
  if (!enabled || pct <= 0) return n.toFixed(2);
  return (n * (1 + pct / 100)).toFixed(2);
}

function duffelHeaders(token: string): HeadersInit {
  return {
    Authorization: `Bearer ${token}`,
    "Duffel-Version": DUFFEL_VERSION,
    Accept: "application/json",
    "Content-Type": "application/json",
  };
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: corsHeaders });
}

// Read a Duffel response safely. Duffel Stays, when access isn't enabled on the
// account, replies with a PLAIN-TEXT body ("This feature is not enabled…"), not
// JSON — so `res.json()` throws. This reads the text first, parses when it can,
// and otherwise returns a clean, friendly error instead of a 502 SyntaxError.
async function duffelJson(
  res: Response,
): Promise<{ payload: unknown; errorResponse: Response | null }> {
  const raw = await res.text();
  let payload: unknown = null;
  try {
    payload = raw ? JSON.parse(raw) : {};
  } catch (_) {
    const notEnabled = /not enabled|feature|access|request access/i.test(raw);
    const msg = notEnabled
      ? "Stays isn't enabled on this Duffel account yet. Request access to Duffel Stays to search accommodation."
      : "The stays service is temporarily unavailable. Please try again.";
    return { payload: null, errorResponse: json({ error: msg }, 503) };
  }
  if (!res.ok) return { payload: null, errorResponse: duffelError(res.status, payload) };
  return { payload, errorResponse: null };
}

// Forward a Duffel error through with a usable shape instead of leaking a raw
// body. Duffel returns `{ errors: [{ title, message, code, ... }] }`.
function duffelError(status: number, payload: unknown): Response {
  let message = "Flight service error";
  try {
    const errs = (payload as { errors?: Array<{ message?: string; title?: string }> })?.errors;
    if (errs && errs.length > 0) {
      message = errs[0].message || errs[0].title || message;
    }
  } catch (_) {
    // keep default
  }
  return json({ error: message, status, details: payload }, status);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const token = Deno.env.get("DUFFEL_API_KEY");
  if (!token) {
    return json({ error: "DUFFEL_API_KEY is not configured" }, 500);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch (_) {
    return json({ error: "Invalid JSON body" }, 400);
  }

  const action = String(body.action ?? "");

  try {
    switch (action) {
      // ── Search: create an offer request, return offers ──────────────────
      case "search": {
        const slices = body.slices;
        const passengers = body.passengers;
        const cabinClass = body.cabin_class ?? "economy";
        if (!Array.isArray(slices) || slices.length === 0) {
          return json({ error: "slices is required" }, 400);
        }
        if (!Array.isArray(passengers) || passengers.length === 0) {
          return json({ error: "passengers is required" }, 400);
        }

        // return_offers=true gives us the offers inline with the request.
        const res = await fetch(
          `${DUFFEL_BASE}/air/offer_requests?return_offers=true`,
          {
            method: "POST",
            headers: duffelHeaders(token),
            body: JSON.stringify({
              data: {
                slices,
                passengers,
                cabin_class: cabinClass,
              },
            }),
          },
        );
        const payload = await res.json();
        if (!res.ok) return duffelError(res.status, payload);

        const data = payload.data ?? {};
        const offers = Array.isArray(data.offers) ? data.offers : [];
        const mk = await loadMarkup();
        // Trim each offer to the fields the app needs; keep the raw offer id
        // so the client can re-fetch the latest version before booking.
        return json({
          offer_request_id: data.id,
          passengers: data.passengers ?? [],
          offers: offers.map((o: unknown) => trimOffer(o, mk)),
        });
      }

      // ── Place suggestions (live city/airport search) ────────────────────
      case "places": {
        const query = String(body.query ?? "").trim();
        if (query.length < 2) return json({ places: [] });
        const res = await fetch(
          `${DUFFEL_BASE}/places/suggestions?query=${encodeURIComponent(query)}`,
          { method: "GET", headers: duffelHeaders(token) },
        );
        const payload = await res.json();
        if (!res.ok) return duffelError(res.status, payload);
        const data = Array.isArray(payload.data) ? payload.data : [];
        return json({ places: data.map(trimPlaceSuggestion) });
      }

      // ── Get a single, up-to-date offer ──────────────────────────────────
      case "get_offer": {
        const offerId = String(body.offer_id ?? "");
        if (!offerId) return json({ error: "offer_id is required" }, 400);
        const res = await fetch(
          `${DUFFEL_BASE}/air/offers/${encodeURIComponent(offerId)}?return_available_services=true`,
          { method: "GET", headers: duffelHeaders(token) },
        );
        const payload = await res.json();
        if (!res.ok) return duffelError(res.status, payload);
        const mk = await loadMarkup();
        return json({ offer: trimOffer(payload.data, mk) });
      }

      // ── Get a single order (status + available_actions) ─────────────────
      case "get_order": {
        const orderId = String(body.order_id ?? "");
        if (!orderId) return json({ error: "order_id is required" }, 400);
        const res = await fetch(
          `${DUFFEL_BASE}/air/orders/${encodeURIComponent(orderId)}`,
          { method: "GET", headers: duffelHeaders(token) },
        );
        const payload = await res.json();
        if (!res.ok) return duffelError(res.status, payload);
        const o = payload.data ?? {};
        return json({
          order: {
            id: o.id,
            booking_reference: o.booking_reference,
            available_actions: o.available_actions ?? [],
            cancelled_at: o.cancelled_at ?? null,
          },
        });
      }

      // ── Cancellation: quote the refund before confirming ────────────────
      case "cancel_quote": {
        const orderId = String(body.order_id ?? "");
        if (!orderId) return json({ error: "order_id is required" }, 400);
        const res = await fetch(`${DUFFEL_BASE}/air/order_cancellations`, {
          method: "POST",
          headers: duffelHeaders(token),
          body: JSON.stringify({ data: { order_id: orderId } }),
        });
        const payload = await res.json();
        if (!res.ok) return duffelError(res.status, payload);
        // Include our cancellation fee so the app can show the customer what
        // they'll actually get back (Duffel net refund − fee).
        return json({
          cancellation: trimCancellation(payload.data),
          cancellation_fee: await loadCancellationFee(),
        });
      }

      // ── Cancellation: confirm it (applies the refund) ───────────────────
      case "cancel_confirm": {
        const cid = String(body.cancellation_id ?? "");
        if (!cid) return json({ error: "cancellation_id is required" }, 400);
        const res = await fetch(
          `${DUFFEL_BASE}/air/order_cancellations/${encodeURIComponent(cid)}/actions/confirm`,
          { method: "POST", headers: duffelHeaders(token) },
        );
        const payload = await res.json();
        if (!res.ok) return duffelError(res.status, payload);
        return json({ cancellation: trimCancellation(payload.data) });
      }

      // ── Seat map for an offer (available seats + prices) ────────────────
      case "seat_maps": {
        const offerId = String(body.offer_id ?? "");
        if (!offerId) return json({ error: "offer_id is required" }, 400);
        const res = await fetch(
          `${DUFFEL_BASE}/air/seat_maps?offer_id=${encodeURIComponent(offerId)}`,
          { method: "GET", headers: duffelHeaders(token) },
        );
        const payload = await res.json();
        if (!res.ok) return duffelError(res.status, payload);
        const maps = Array.isArray(payload.data) ? payload.data : [];
        const mk = await loadMarkup();
        return json({ seat_maps: maps.map((m: unknown) => trimSeatMap(m, mk)) });
      }

      // ── Create an order (book) ──────────────────────────────────────────
      case "create_order": {
        const selectedOffers = body.selected_offers;
        const passengers = body.passengers;
        const payments = body.payments;
        // Optional add-on services (seats): [{ id, quantity }].
        const services = Array.isArray(body.services) ? body.services : [];
        if (!Array.isArray(selectedOffers) || selectedOffers.length === 0) {
          return json({ error: "selected_offers is required" }, 400);
        }
        if (!Array.isArray(passengers) || passengers.length === 0) {
          return json({ error: "passengers is required" }, 400);
        }
        if (!Array.isArray(payments) || payments.length === 0) {
          return json({ error: "payments is required" }, 400);
        }
        // deno-lint-ignore no-explicit-any
        const data: Record<string, any> = {
          type: "instant",
          selected_offers: selectedOffers,
          passengers,
          payments,
        };
        if (services.length > 0) data.services = services;
        const res = await fetch(`${DUFFEL_BASE}/air/orders`, {
          method: "POST",
          headers: duffelHeaders(token),
          body: JSON.stringify({ data }),
        });
        const payload = await res.json();
        if (!res.ok) return duffelError(res.status, payload);

        const order = payload.data ?? {};
        return json({
          order: {
            id: order.id,
            booking_reference: order.booking_reference,
            total_amount: order.total_amount,
            // Fare vs taxes, for the price breakdown on the booking details.
            base_amount: order.base_amount,
            tax_amount: order.tax_amount,
            total_currency: order.total_currency,
            // Full passenger manifest (name + date of birth) for the details view.
            passengers: Array.isArray(order.passengers)
              ? order.passengers.map(trimOrderPassenger)
              : [],
            slices: Array.isArray(order.slices) ? order.slices.map(trimSlice) : [],
            // Booked add-ons (seats): each carries the seat designator the pass
            // shows, and which segment/passenger it belongs to.
            services: Array.isArray(order.services)
              ? order.services.map(trimBookedService)
              : [],
            created_at: order.created_at,
          },
        });
      }

      // ══ STAYS (accommodation) ══════════════════════════════════════════════
      // Duffel Stays: search → fetch rates → quote → book. Requires Stays access
      // enabled on the Duffel account. Same key, different base path.

      // ── Place suggestions for the stays destination field ────────────────
      case "stays_suggestions": {
        const query = String(body.query ?? "").trim();
        if (query.length < 2) return json({ suggestions: [] });
        const res = await fetch(
          `${DUFFEL_BASE}/stays/accommodation/suggestions?query=${encodeURIComponent(query)}`,
          { headers: duffelHeaders(token) },
        );
        const { payload, errorResponse } = await duffelJson(res);
        if (errorResponse) return errorResponse;
        // deno-lint-ignore no-explicit-any
        const list = Array.isArray((payload as any).data) ? (payload as any).data : [];
        return json({ suggestions: list.map(trimStaySuggestion).filter(Boolean) });
      }

      // ── Search accommodation around coordinates ──────────────────────────
      case "stays_search": {
        const lat = Number(body.latitude);
        const lng = Number(body.longitude);
        const radius = Number(body.radius ?? 5);
        const rooms = Number(body.rooms ?? 1);
        const checkIn = String(body.check_in_date ?? "");
        const checkOut = String(body.check_out_date ?? "");
        const guests = Array.isArray(body.guests) ? body.guests : [];
        if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
          return json({ error: "latitude and longitude are required" }, 400);
        }
        if (!checkIn || !checkOut) {
          return json({ error: "check_in_date and check_out_date are required" }, 400);
        }
        if (guests.length === 0) return json({ error: "guests is required" }, 400);

        const mk = await loadStayMarkup();
        const res = await fetch(`${DUFFEL_BASE}/stays/search`, {
          method: "POST",
          headers: duffelHeaders(token),
          body: JSON.stringify({
            data: {
              rooms,
              check_in_date: checkIn,
              check_out_date: checkOut,
              guests,
              location: {
                radius,
                geographic_coordinates: { latitude: lat, longitude: lng },
              },
            },
          }),
        });
        const { payload, errorResponse } = await duffelJson(res);
        if (errorResponse) return errorResponse;
        // deno-lint-ignore no-explicit-any
        const results = Array.isArray((payload as any).data?.results) ? (payload as any).data.results : [];
        return json({ results: results.map((r: unknown) => trimStayResult(r, mk)).filter(Boolean) });
      }

      // ── All rooms + rates for a chosen search result ─────────────────────
      case "stays_rates": {
        const id = String(body.search_result_id ?? "");
        if (!id) return json({ error: "search_result_id is required" }, 400);
        const mk = await loadStayMarkup();
        const res = await fetch(
          `${DUFFEL_BASE}/stays/search_results/${encodeURIComponent(id)}/actions/fetch_all_rates`,
          { method: "POST", headers: duffelHeaders(token) },
        );
        const { payload, errorResponse } = await duffelJson(res);
        if (errorResponse) return errorResponse;
        // deno-lint-ignore no-explicit-any
        return json({ result: trimStayResult((payload as any).data, mk, true) });
      }

      // ── Quote a rate (re-prices + confirms availability) ─────────────────
      case "stays_quote": {
        const rateId = String(body.rate_id ?? "");
        if (!rateId) return json({ error: "rate_id is required" }, 400);
        const mk = await loadStayMarkup();
        const res = await fetch(`${DUFFEL_BASE}/stays/quotes`, {
          method: "POST",
          headers: duffelHeaders(token),
          body: JSON.stringify({ data: { rate_id: rateId } }),
        });
        const { payload, errorResponse } = await duffelJson(res);
        if (errorResponse) return errorResponse;
        // deno-lint-ignore no-explicit-any
        return json({ quote: trimStayQuote((payload as any).data, mk) });
      }

      // ── Book a quote ─────────────────────────────────────────────────────
      case "stays_book": {
        const quoteId = String(body.quote_id ?? "");
        const guests = Array.isArray(body.guests) ? body.guests : [];
        const email = String(body.email ?? "");
        const phone = String(body.phone_number ?? "");
        if (!quoteId) return json({ error: "quote_id is required" }, 400);
        if (guests.length === 0) return json({ error: "guests is required" }, 400);
        if (!email || !phone) return json({ error: "email and phone_number are required" }, 400);
        const mk = await loadStayMarkup();
        // deno-lint-ignore no-explicit-any
        const data: Record<string, any> = {
          quote_id: quoteId,
          guests,
          email,
          phone_number: phone,
        };
        if (body.accommodation_special_requests) {
          data.accommodation_special_requests = String(body.accommodation_special_requests);
        }
        const res = await fetch(`${DUFFEL_BASE}/stays/bookings`, {
          method: "POST",
          headers: duffelHeaders(token),
          body: JSON.stringify({ data }),
        });
        const { payload, errorResponse } = await duffelJson(res);
        if (errorResponse) return errorResponse;
        // deno-lint-ignore no-explicit-any
        return json({ booking: trimStayBooking((payload as any).data, mk) });
      }

      // ══ CARS (rental) ══════════════════════════════════════════════════════
      // Duffel Cars: search → quote → book. Same key; Test Drive supplier works
      // out of the box in test mode.

      case "cars_search": {
        const lat = Number(body.latitude);
        const lng = Number(body.longitude);
        const radius = Number(body.radius ?? 5);
        const pickupDate = String(body.pickup_date ?? "");
        const pickupTime = String(body.pickup_time ?? "10:00");
        const dropoffDate = String(body.dropoff_date ?? "");
        const dropoffTime = String(body.dropoff_time ?? "10:00");
        const age = Number(body.driver_age ?? 30);
        const residence = String(body.residence_country_code ?? "JM");
        if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
          return json({ error: "latitude and longitude are required" }, 400);
        }
        if (!pickupDate || !dropoffDate) {
          return json({ error: "pickup_date and dropoff_date are required" }, 400);
        }
        const loc = { radius, geographic_coordinates: { latitude: lat, longitude: lng } };
        const mk = await loadCarMarkup();
        const res = await fetch(`${DUFFEL_BASE}/cars/search`, {
          method: "POST",
          headers: duffelHeaders(token),
          body: JSON.stringify({
            data: {
              pickup_date: pickupDate,
              pickup_time: pickupTime,
              dropoff_date: dropoffDate,
              dropoff_time: dropoffTime,
              pickup_location: loc,
              dropoff_location: loc,
              driver: { age, residence_country_code: residence },
            },
          }),
        });
        const { payload, errorResponse } = await duffelJson(res);
        if (errorResponse) return errorResponse;
        // deno-lint-ignore no-explicit-any
        const d = (payload as any).data ?? {};
        const rates = Array.isArray(d.rates) ? d.rates : (Array.isArray(d.results) ? d.results : []);
        return json({ rates: rates.map((r: unknown) => trimCarRate(r, mk)).filter(Boolean) });
      }

      case "cars_quote": {
        const rateId = String(body.rate_id ?? "");
        if (!rateId) return json({ error: "rate_id is required" }, 400);
        const mk = await loadCarMarkup();
        const res = await fetch(`${DUFFEL_BASE}/cars/quotes`, {
          method: "POST",
          headers: duffelHeaders(token),
          body: JSON.stringify({ data: { rate_id: rateId } }),
        });
        const { payload, errorResponse } = await duffelJson(res);
        if (errorResponse) return errorResponse;
        // deno-lint-ignore no-explicit-any
        return json({ quote: trimCarQuote((payload as any).data, mk) });
      }

      case "cars_book": {
        const quoteId = String(body.quote_id ?? "");
        const driver = body.driver;
        if (!quoteId) return json({ error: "quote_id is required" }, 400);
        if (!Array.isArray(driver) || driver.length === 0) {
          return json({ error: "driver is required" }, 400);
        }
        const mk = await loadCarMarkup();
        const res = await fetch(`${DUFFEL_BASE}/cars/bookings`, {
          method: "POST",
          headers: duffelHeaders(token),
          body: JSON.stringify({ data: { quote_id: quoteId, driver } }),
        });
        const { payload, errorResponse } = await duffelJson(res);
        if (errorResponse) return errorResponse;
        // deno-lint-ignore no-explicit-any
        return json({ booking: trimCarBooking((payload as any).data, mk) });
      }

      default:
        return json({ error: `Unknown action: ${action}` }, 400);
    }
  } catch (e) {
    return json({ error: `Flight service request failed: ${String(e)}` }, 502);
  }
});

// ── Shapers: keep the payload the app receives small and stable ───────────

// deno-lint-ignore no-explicit-any
function trimPlaceSuggestion(p: any) {
  if (!p) return null;
  return {
    iata_code: p.iata_code,
    name: p.name,
    city_name: p.city_name ?? (p.city ? p.city.name : null),
    type: p.type, // "airport" | "city"
    country_code: p.iata_country_code,
  };
}

// deno-lint-ignore no-explicit-any
function trimOffer(o: any, mk: Markup = DEFAULT_MARKUP) {
  if (!o) return null;
  return {
    id: o.id,
    live_mode: o.live_mode ?? false,
    total_amount: o.total_amount,
    // What the customer sees and pays (fare markup applied). total_amount stays
    // the real Duffel net that the booking pays Duffel.
    sell_amount: sellAmount(o.total_amount, mk.farePct, mk.enabled),
    total_currency: o.total_currency,
    tax_amount: o.tax_amount,
    base_amount: o.base_amount,
    expires_at: o.expires_at,
    owner: o.owner
      ? { name: o.owner.name, iata_code: o.owner.iata_code, logo_symbol_url: o.owner.logo_symbol_url }
      : null,
    passenger_identity_documents_required:
      o.passenger_identity_documents_required ?? false,
    slices: Array.isArray(o.slices) ? o.slices.map(trimSlice) : [],
    // Bookable baggage add-ons (present only when the offer was fetched with
    // return_available_services=true). Seats come from seat_maps, not here.
    available_services: Array.isArray(o.available_services)
      ? o.available_services
          .filter((sv: any) => sv && sv.type === "baggage")
          .map((sv: any) => trimBaggageService(sv, mk))
      : [],
  };
}

// deno-lint-ignore no-explicit-any
function trimBaggageService(sv: any, mk: Markup = DEFAULT_MARKUP) {
  return {
    id: sv.id,
    type: sv.type,
    total_amount: sv.total_amount,
    sell_amount: sellAmount(sv.total_amount, mk.ancPct, mk.enabled),
    total_currency: sv.total_currency,
    maximum_quantity: sv.maximum_quantity ?? (sv.metadata ? sv.metadata.maximum_quantity : null),
    baggage_type: sv.metadata ? sv.metadata.type : null, // "checked" | "carry_on"
    passenger_ids: sv.passenger_ids ?? [],
    segment_ids: sv.segment_ids ?? [],
  };
}

// ── Stays markup + shapers ────────────────────────────────────────────────

// Stays margin. Reads `stay_markup_pct` from app_config; falls back to the
// flight fare markup so a single toggle governs both unless Stays is tuned on
// its own. Clamped 0–25%.
async function loadStayMarkup(): Promise<Markup> {
  const base = await loadMarkup();
  if (!SUPABASE_URL || !SERVICE_ROLE) return base;
  try {
    const res = await fetch(
      `${SUPABASE_URL}/rest/v1/app_config?select=value&key=eq.stay_markup_pct`,
      { headers: { apikey: SERVICE_ROLE, Authorization: `Bearer ${SERVICE_ROLE}` } },
    );
    if (!res.ok) return base;
    const rows = (await res.json()) as Array<{ value: string }>;
    const raw = String(rows[0]?.value ?? "").trim().replace(/^"|"$/g, "");
    const n = parseFloat(raw);
    if (!Number.isFinite(n)) return base;
    return { enabled: base.enabled, farePct: clampNum(n, 0, 25), ancPct: base.ancPct };
  } catch (_) {
    return base;
  }
}

// deno-lint-ignore no-explicit-any
function trimStaySuggestion(p: any) {
  if (!p) return null;
  const c = p.location?.geographic_coordinates ?? p.geographic_coordinates ?? {};
  return {
    id: p.id,
    name: p.name,
    type: p.type, // "accommodation" | "location"
    latitude: c.latitude ?? null,
    longitude: c.longitude ?? null,
    city_name: p.city_name ?? p.region ?? null,
    country_code: p.country_code ?? p.iata_country_code ?? null,
  };
}

// A search result, with its accommodation summary and cheapest rate. When
// [withRates] the full rooms/rates list is included (fetch_all_rates response).
// deno-lint-ignore no-explicit-any
function trimStayResult(r: any, mk: Markup = DEFAULT_MARKUP, withRates = false) {
  if (!r) return null;
  const acc = r.accommodation ?? {};
  const photos = Array.isArray(acc.photos)
    ? acc.photos.map((ph: any) => ph?.url).filter(Boolean).slice(0, 8)
    : [];
  const out: Record<string, unknown> = {
    id: r.id, // search_result_id
    check_in_date: r.check_in_date,
    check_out_date: r.check_out_date,
    rooms: r.rooms,
    cheapest_rate_total_amount: r.cheapest_rate_total_amount,
    cheapest_rate_currency: r.cheapest_rate_currency,
    cheapest_rate_sell_amount: sellAmount(r.cheapest_rate_total_amount, mk.farePct, mk.enabled),
    accommodation: {
      id: acc.id,
      name: acc.name,
      rating: acc.rating ?? null,
      review_score: acc.review_score ?? null,
      photos,
      description: acc.description ?? null,
      location: {
        address: acc.location?.address?.line_one ?? null,
        city: acc.location?.address?.city_name ?? null,
        country_code: acc.location?.address?.country_code ?? null,
        latitude: acc.location?.geographic_coordinates?.latitude ?? null,
        longitude: acc.location?.geographic_coordinates?.longitude ?? null,
      },
      amenities: Array.isArray(acc.amenities)
        ? acc.amenities.map((a: any) => a?.type ?? a?.description).filter(Boolean).slice(0, 12)
        : [],
      check_in_information: acc.check_in_information ?? null,
    },
  };
  if (withRates) {
    const rooms = Array.isArray(acc.rooms) ? acc.rooms : [];
    out.accommodation = {
      ...(out.accommodation as Record<string, unknown>),
      rooms: rooms.map((room: any) => ({
        name: room.name,
        rates: (Array.isArray(room.rates) ? room.rates : []).map((rate: any) => trimStayRate(rate, mk)),
      })),
    };
  }
  return out;
}

// deno-lint-ignore no-explicit-any
function trimStayRate(rate: any, mk: Markup = DEFAULT_MARKUP) {
  if (!rate) return null;
  return {
    id: rate.id, // rate_id
    total_amount: rate.total_amount,
    total_currency: rate.total_currency,
    sell_amount: sellAmount(rate.total_amount, mk.farePct, mk.enabled),
    base_amount: rate.base_amount ?? null,
    tax_amount: rate.tax_amount ?? null,
    board_type: rate.board_type ?? null, // "room_only" | "breakfast" | ...
    cancellation_timeline: Array.isArray(rate.cancellation_timeline)
      ? rate.cancellation_timeline.map((c: any) => ({
          refund_amount: c.refund_amount,
          currency: c.currency,
          before: c.before,
        }))
      : [],
    payment_type: rate.payment_type ?? null,
    available_payment_methods: rate.available_payment_methods ?? [],
  };
}

// deno-lint-ignore no-explicit-any
function trimStayQuote(q: any, mk: Markup = DEFAULT_MARKUP) {
  if (!q) return null;
  const acc = q.accommodation ?? {};
  return {
    id: q.id, // quote_id
    live_mode: q.live_mode ?? false,
    total_amount: q.total_amount,
    total_currency: q.total_currency,
    sell_amount: sellAmount(q.total_amount, mk.farePct, mk.enabled),
    base_amount: q.base_amount ?? null,
    tax_amount: q.tax_amount ?? null,
    check_in_date: q.check_in_date,
    check_out_date: q.check_out_date,
    board_type: q.board_type ?? null,
    accommodation_name: acc.name ?? null,
  };
}

// deno-lint-ignore no-explicit-any
function trimStayBooking(b: any, mk: Markup = DEFAULT_MARKUP) {
  if (!b) return null;
  const acc = b.accommodation ?? {};
  return {
    id: b.id,
    reference: b.reference ?? b.booking_reference ?? null,
    status: b.status ?? "confirmed",
    total_amount: b.total_amount,
    total_currency: b.total_currency,
    sell_amount: sellAmount(b.total_amount, mk.farePct, mk.enabled),
    check_in_date: b.check_in_date,
    check_out_date: b.check_out_date,
    rooms: b.rooms ?? null,
    accommodation: {
      name: acc.name ?? null,
      address: acc.location?.address?.line_one ?? null,
      city: acc.location?.address?.city_name ?? null,
      photo: Array.isArray(acc.photos) && acc.photos[0] ? acc.photos[0].url : null,
      check_in_information: acc.check_in_information ?? null,
    },
    key_collection: b.key_collection ?? null,
    guests: Array.isArray(b.guests) ? b.guests : [],
  };
}

// ── Cars markup + shapers ─────────────────────────────────────────────────

// Car-rental margin. Reads `car_markup_pct`; falls back to the flight markup.
async function loadCarMarkup(): Promise<Markup> {
  const base = await loadMarkup();
  if (!SUPABASE_URL || !SERVICE_ROLE) return base;
  try {
    const res = await fetch(
      `${SUPABASE_URL}/rest/v1/app_config?select=value&key=eq.car_markup_pct`,
      { headers: { apikey: SERVICE_ROLE, Authorization: `Bearer ${SERVICE_ROLE}` } },
    );
    if (!res.ok) return base;
    const rows = (await res.json()) as Array<{ value: string }>;
    const raw = String(rows[0]?.value ?? "").trim().replace(/^"|"$/g, "");
    const n = parseFloat(raw);
    if (!Number.isFinite(n)) return base;
    return { enabled: base.enabled, farePct: clampNum(n, 0, 25), ancPct: base.ancPct };
  } catch (_) {
    return base;
  }
}

// deno-lint-ignore no-explicit-any
function trimCarLocation(l: any) {
  if (!l) return null;
  return {
    name: l.name ?? null,
    address: l.address ?? (l.location?.address ?? null),
    phone_number: l.phone_number ?? null,
    latitude: l.geographic_coordinates?.latitude ?? null,
    longitude: l.geographic_coordinates?.longitude ?? null,
  };
}

// deno-lint-ignore no-explicit-any
function trimCarVehicle(v: any) {
  if (!v) return null;
  return {
    name: [v.make, v.model].filter(Boolean).join(" ") || v.name || "Vehicle",
    category: v.category ?? v.acriss_category ?? null,
    image_url: v.image_url ?? null,
    transmission: v.transmission_type ?? v.transmission ?? null,
    fuel_type: v.fuel_type ?? null,
    air_conditioning: v.air_conditioning ?? null,
    passenger_capacity: v.passenger_capacity ?? v.seats ?? null,
    bag_capacity: v.bag_capacity ?? null,
    door_count: v.door_count ?? v.doors ?? null,
    specification: v.specification_type ?? null, // "guaranteed" | "similar"
  };
}

// deno-lint-ignore no-explicit-any
function trimCarRate(r: any, mk: Markup = DEFAULT_MARKUP) {
  if (!r) return null;
  return {
    id: r.id, // rate_id
    live_mode: r.live_mode ?? false,
    total_amount: r.total_amount,
    total_currency: r.total_currency,
    sell_amount: sellAmount(r.total_amount, mk.farePct, mk.enabled),
    payment_type: r.payment_type ?? "postpaid", // prepaid | guarantee | postpaid
    supplier_name: r.supplier?.name ?? r.supplier_name ?? null,
    mileage_limit: r.mileage_limit ?? r.distance?.unlimited ?? null,
    vehicle: trimCarVehicle(r.vehicle),
    pickup_location: trimCarLocation(r.pickup_location ?? r.pick_up_location),
    dropoff_location: trimCarLocation(r.dropoff_location ?? r.drop_off_location),
  };
}

// deno-lint-ignore no-explicit-any
function trimCarQuote(q: any, mk: Markup = DEFAULT_MARKUP) {
  if (!q) return null;
  return {
    id: q.id, // quote_id
    live_mode: q.live_mode ?? false,
    total_amount: q.total_amount,
    total_currency: q.total_currency,
    sell_amount: sellAmount(q.total_amount, mk.farePct, mk.enabled),
    payment_type: q.payment_type ?? "postpaid",
    pickup_date: q.pickup_date ?? null,
    pickup_time: q.pickup_time ?? null,
    dropoff_date: q.dropoff_date ?? null,
    dropoff_time: q.dropoff_time ?? null,
    vehicle: trimCarVehicle(q.vehicle),
    pickup_location: trimCarLocation(q.pickup_location ?? q.pick_up_location),
    dropoff_location: trimCarLocation(q.dropoff_location ?? q.drop_off_location),
    conditions: q.conditions ?? null,
  };
}

// deno-lint-ignore no-explicit-any
function trimCarBooking(b: any, mk: Markup = DEFAULT_MARKUP) {
  if (!b) return null;
  const d = Array.isArray(b.driver) ? (b.driver[0] ?? {}) : (b.driver ?? {});
  return {
    id: b.id,
    reference: b.reference ?? null,
    status: b.status ?? "confirmed",
    confirmed_at: b.confirmed_at ?? null,
    total_amount: b.total_amount,
    total_currency: b.total_currency,
    sell_amount: sellAmount(b.total_amount, mk.farePct, mk.enabled),
    payment_type: b.payment_type ?? "postpaid",
    pickup_date: b.pickup_date ?? null,
    pickup_time: b.pickup_time ?? null,
    dropoff_date: b.dropoff_date ?? null,
    dropoff_time: b.dropoff_time ?? null,
    driver_name: [d.given_name, d.family_name].filter(Boolean).join(" ") || null,
    vehicle: trimCarVehicle(b.vehicle),
    pickup_location: trimCarLocation(b.pickup_location ?? b.pick_up_location),
    dropoff_location: trimCarLocation(b.dropoff_location ?? b.drop_off_location),
  };
}

// deno-lint-ignore no-explicit-any
function trimSlice(s: any) {
  if (!s) return null;
  return {
    origin: s.origin
      ? { iata_code: s.origin.iata_code, name: s.origin.name, city_name: s.origin.city_name }
      : null,
    destination: s.destination
      ? { iata_code: s.destination.iata_code, name: s.destination.name, city_name: s.destination.city_name }
      : null,
    duration: s.duration,
    fare_brand_name: s.fare_brand_name,
    segments: Array.isArray(s.segments) ? s.segments.map(trimSegment) : [],
  };
}

// deno-lint-ignore no-explicit-any
function trimCancellation(c: any) {
  if (!c) return null;
  return {
    id: c.id,
    order_id: c.order_id,
    refund_amount: c.refund_amount,
    refund_currency: c.refund_currency,
    refund_to: c.refund_to,
    expires_at: c.expires_at,
    confirmed_at: c.confirmed_at ?? null,
  };
}

// deno-lint-ignore no-explicit-any
function trimSeatMap(m: any, mk: Markup = DEFAULT_MARKUP) {
  if (!m) return null;
  return {
    id: m.id,
    segment_id: m.segment_id,
    slice_id: m.slice_id,
    cabins: Array.isArray(m.cabins) ? m.cabins.map((c: any) => trimCabin(c, mk)) : [],
  };
}

// deno-lint-ignore no-explicit-any
function trimCabin(c: any, mk: Markup = DEFAULT_MARKUP) {
  if (!c) return null;
  return {
    deck: c.deck,
    aisles: c.aisles,
    cabin_class: c.cabin_class,
    rows: Array.isArray(c.rows)
      ? c.rows.map((r: any) => ({
          sections: Array.isArray(r?.sections)
            ? r.sections.map((s: any) => ({
                elements: Array.isArray(s?.elements)
                  ? s.elements.map((e: any) => trimSeatElement(e, mk))
                  : [],
              }))
            : [],
        }))
      : [],
  };
}

// deno-lint-ignore no-explicit-any
function trimSeatElement(e: any, mk: Markup = DEFAULT_MARKUP) {
  if (!e) return null;
  return {
    type: e.type, // "seat" | "empty" | "exit_row" | "lavatory" | "galley" | ...
    designator: e.designator ?? null,
    name: e.name ?? null,
    available_services: Array.isArray(e.available_services)
      ? e.available_services.map((sv: any) => ({
          id: sv.id,
          passenger_id: sv.passenger_id,
          total_amount: sv.total_amount,
          sell_amount: sellAmount(sv.total_amount, mk.ancPct, mk.enabled),
          total_currency: sv.total_currency,
        }))
      : [],
  };
}

// deno-lint-ignore no-explicit-any
function trimOrderPassenger(p: any) {
  if (!p) return null;
  return {
    id: p.id,
    given_name: p.given_name,
    family_name: p.family_name,
    born_on: p.born_on ?? null,
  };
}

// deno-lint-ignore no-explicit-any
function trimBookedService(sv: any) {
  if (!sv) return null;
  return {
    id: sv.id,
    type: sv.type, // "seat", "baggage", ...
    passenger_ids: sv.passenger_ids ?? [],
    segment_ids: sv.segment_ids ?? [],
    designator: sv.metadata ? sv.metadata.designator ?? null : null,
  };
}

// deno-lint-ignore no-explicit-any
function trimSegment(seg: any) {
  if (!seg) return null;
  // Per-passenger fare detail is the same across passengers for our purposes;
  // take the first entry for the cabin/fare label and the included baggage.
  const pax = Array.isArray(seg.passengers) && seg.passengers.length > 0
    ? seg.passengers[0]
    : null;
  const baggages = pax && Array.isArray(pax.baggages)
    ? pax.baggages
        // deno-lint-ignore no-explicit-any
        .map((b: any) => ({ type: b.type, quantity: b.quantity ?? 0 }))
    : [];
  return {
    id: seg.id,
    origin: seg.origin
      ? { iata_code: seg.origin.iata_code, name: seg.origin.name, city_name: seg.origin.city_name }
      : null,
    destination: seg.destination
      ? { iata_code: seg.destination.iata_code, name: seg.destination.name, city_name: seg.destination.city_name }
      : null,
    departing_at: seg.departing_at,
    arriving_at: seg.arriving_at,
    duration: seg.duration,
    marketing_carrier: seg.marketing_carrier
      ? { name: seg.marketing_carrier.name, iata_code: seg.marketing_carrier.iata_code, logo_symbol_url: seg.marketing_carrier.logo_symbol_url }
      : null,
    marketing_carrier_flight_number: seg.marketing_carrier_flight_number,
    // The airline actually operating the metal — shown as "Operated by …" when
    // it differs from the marketing carrier (codeshare).
    operating_carrier: seg.operating_carrier
      ? { name: seg.operating_carrier.name, iata_code: seg.operating_carrier.iata_code }
      : null,
    operating_carrier_flight_number: seg.operating_carrier_flight_number ?? null,
    aircraft: seg.aircraft ? { name: seg.aircraft.name, iata_code: seg.aircraft.iata_code } : null,
    // The marketed cabin name for this leg (e.g. "Economy Basic"); Duffel's real
    // data, not Google-style amenity enrichment.
    cabin_class: pax ? pax.cabin_class ?? null : null,
    cabin_class_marketing_name: pax ? pax.cabin_class_marketing_name ?? null : null,
    // Included baggage allowance for this leg: [{ type, quantity }].
    baggages,
  };
}
