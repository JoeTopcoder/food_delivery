// place-order — Server-authoritative order placement
// Handles: order creation, order items + sides, receipt number, OTP, commission, ad boost.
// Notifications are handled by DB triggers (migration 108) and are gated on payment_status.
// Deploy: supabase functions deploy place-order

// deno-lint-ignore-file
declare const Deno: { env: { get(key: string): string | undefined }; serve(handler: (req: Request) => Response | Promise<Response>): void };

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const supabaseServiceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const stripeKey = Deno.env.get("STRIPE_SECRET_KEY") ?? Deno.env.get("STRIPE_SK") ?? "";
const admin = createClient(supabaseUrl, supabaseServiceRoleKey);

async function stripePost(endpoint: string, params: Record<string, string>): Promise<Record<string, unknown>> {
  const res = await fetch(`https://api.stripe.com/v1${endpoint}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${stripeKey}`, "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams(params).toString(),
  });
  return res.json() as Promise<Record<string, unknown>>;
}

async function stripeGet(endpoint: string): Promise<Record<string, unknown>> {
  const res = await fetch(`https://api.stripe.com/v1${endpoint}`, {
    headers: { Authorization: `Bearer ${stripeKey}` },
  });
  return res.json() as Promise<Record<string, unknown>>;
}

async function getStripeCustomerId(uid: string): Promise<string | null> {
  const { data } = await admin.from("users").select("stripe_customer_id").eq("id", uid).maybeSingle();
  return (data?.stripe_customer_id as string | undefined) ?? null;
}

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function round2(n: number): number { return Math.round(n * 100) / 100; }

// Shared Member Savings split (integer JMD, mirrors SQL hotbite_member_split):
// customer_saving = floor(available/2); HotBite takes the odd JMD; the customer
// pays regular - customer_saving = store_member + hotbite_share. Store gets store_member.
function memberSplit(regular: number, storeMember: number): {
  customerPrice: number; customerSaving: number; hotbiteShare: number; storePayout: number; eligible: boolean;
} {
  const reg = Math.round(regular);
  const sm = Math.round(storeMember);
  if (!(sm > 0) || sm >= reg) {
    return { customerPrice: reg, customerSaving: 0, hotbiteShare: 0, storePayout: reg, eligible: false };
  }
  const avail = reg - sm;
  const cust = Math.floor(avail / 2);
  const hb = avail - cust;
  return { customerPrice: reg - cust, customerSaving: cust, hotbiteShare: hb, storePayout: sm, eligible: true };
}

async function notifyUser(userId: string, title: string, body: string, data: Record<string, string>) {
  try {
    const { data: user } = await admin.from("users").select("fcm_token").eq("id", userId).maybeSingle();
    if (!user?.fcm_token) return;
    await fetch(`${supabaseUrl}/functions/v1/send-fcm-notification`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "Authorization": `Bearer ${supabaseServiceRoleKey}` },
      body: JSON.stringify({ token: user.fcm_token, title, body, data }),
    });
  } catch { /* non-critical */ }
}

function haversineKm(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const R = 6371;
  const dLat = (lat2 - lat1) * Math.PI / 180;
  const dLon = (lon2 - lon1) * Math.PI / 180;
  const a = Math.sin(dLat / 2) ** 2 +
            Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) *
            Math.sin(dLon / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function generateOtp(): string {
  return String(1000 + Math.floor(Math.random() * 9000));
}

function generatePickupCode(): string {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  let code = "";
  for (let i = 0; i < 6; i++) code += chars[Math.floor(Math.random() * chars.length)];
  return code;
}

async function getConfig(key: string, fallback: number): Promise<number> {
  const { data } = await admin.from("app_config").select("value").eq("key", key).maybeSingle();
  return data ? parseFloat(data.value) : fallback;
}

async function getConfigStr(key: string): Promise<string | null> {
  const { data } = await admin.from("app_config").select("value").eq("key", key).maybeSingle();
  return data ? (data.value as string) : null;
}

/** Fraction (0..1) of the delivery fee to waive right now, from the admin
 *  delivery-discount promo (app_config delivery_discount_enabled / _percent /
 *  _until). 0 when disabled, expired, or 0%. */
async function deliveryDiscountFraction(): Promise<number> {
  const enabled = (await getConfigStr("delivery_discount_enabled")) === "true";
  if (!enabled) return 0;
  const until = (await getConfigStr("delivery_discount_until")) ?? "";
  if (until.trim() !== "") {
    const ms = Date.parse(until);
    if (!Number.isFinite(ms) || Date.now() >= ms) return 0;
  }
  const pct = parseFloat((await getConfigStr("delivery_discount_percent")) ?? "0");
  if (!Number.isFinite(pct) || pct <= 0) return 0;
  return Math.min(100, Math.max(0, pct)) / 100;
}

/** Returns effective tax rate for a delivery location using per-zone settings.
 *  Falls back to global app_config tax_rate when the zone has no override. */
async function getTaxRateForLocation(
  lat: number | null,
  lng: number | null,
  globalTaxRate: number,
): Promise<number> {
  if (!lat || !lng) return 0;

  const { data: regions } = await admin
    .from("delivery_regions")
    .select("latitude, longitude, radius_km, polygon, tax_enabled, tax_rate, is_exclusion")
    .eq("is_active", true);

  if (!regions || regions.length === 0) return 0;

  for (const region of regions) {
    if (region.is_exclusion) continue; // no-delivery areas carry no tax
    let inside = false;
    if (region.polygon && Array.isArray(region.polygon) && region.polygon.length >= 3) {
      inside = pointInPolygon(lat, lng, region.polygon as Array<{lat: number; lng: number}>);
    } else {
      const dist = haversineKm(lat, lng, region.latitude, region.longitude);
      inside = dist <= region.radius_km;
    }
    if (inside) {
      if (!region.tax_enabled) return 0;
      return region.tax_rate ?? globalTaxRate;
    }
  }
  return 0; // outside all zones → no tax
}

/** Server-authoritative delivery-zone gate. A delivery address must fall inside
 *  an active delivery_regions zone. When no zones are configured, delivery is
 *  open everywhere (returns true), matching the client-side check. */
async function addressInActiveZone(lat: number | null, lng: number | null): Promise<boolean> {
  if (lat == null || lng == null) return false; // no coordinates → not serviceable
  const { data: regions } = await admin
    .from("delivery_regions")
    .select("latitude, longitude, radius_km, polygon, is_exclusion")
    .eq("is_active", true);
  if (!regions || regions.length === 0) return true; // no zones → allow all

  const contains = (r: { polygon?: unknown; latitude: number; longitude: number; radius_km: number }) =>
    (r.polygon && Array.isArray(r.polygon) && r.polygon.length >= 3)
      ? pointInPolygon(lat, lng, r.polygon as Array<{lat: number; lng: number}>)
      : haversineKm(lat, lng, r.latitude, r.longitude) <= r.radius_km;

  // A no-delivery (exclusion) area wins over any coverage it sits inside.
  if (regions.some((r) => r.is_exclusion && contains(r))) return false;

  const coverage = regions.filter((r) => !r.is_exclusion);
  if (coverage.length === 0) return true; // only no-delivery areas → cover elsewhere
  return coverage.some((r) => contains(r));
}

function pointInPolygon(lat: number, lng: number, polygon: Array<{lat: number; lng: number}>): boolean {
  let inside = false;
  const n = polygon.length;
  for (let i = 0, j = n - 1; i < n; j = i++) {
    const xi = polygon[i].lat, yi = polygon[i].lng;
    const xj = polygon[j].lat, yj = polygon[j].lng;
    const intersect = ((yi > lng) !== (yj > lng)) &&
      (lat < (xj - xi) * (lng - yi) / (yj - yi) + xi);
    if (intersect) inside = !inside;
  }
  return inside;
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  // ── Request ID for tracing ────────────────────────────────────────────────
  const requestId = request.headers.get("x-request-id") ?? crypto.randomUUID();

  let body: Record<string, unknown>;
  try { body = await request.json(); } catch { return json({ error: "Invalid JSON", request_id: requestId }, 400); }

  const userId = body.user_id as string;
  const restaurantId = body.restaurant_id as string;
  const items = body.items as Array<{
    menu_item_id: string;
    item_name: string;
    price: number;
    quantity: number;
    subtotal: number;
    notes?: string;
    sides?: Array<{ side_name: string; side_price: number }>;
  }>;
  let subtotal = body.subtotal as number;
  let deliveryFee = body.delivery_fee as number;
  const taxAmount = (body.tax_amount as number | undefined) ?? 0;
  const discount = (body.discount as number | undefined) ?? 0;
  let totalAmount = body.total_amount as number;
  // ── Add-on integrity: never silently undercharge paid add-ons ───────────
  // Each line's `subtotal` already includes its paid add-ons (sides/options);
  // the order-level `subtotal` should equal their sum. An older client that
  // built the order subtotal from base prices only dropped paid add-ons off the
  // customer's bill (e.g. a combo's drink/extras). Trust the summed line
  // subtotals as the authoritative food total: if they exceed the reported
  // subtotal, add the shortfall — and the proportional service fee — back on.
  {
    const lineSum = round2(
      items.reduce((s, i) => {
        const sub = Number(i.subtotal);
        const base = (Number(i.price) || 0) * (Number(i.quantity) || 1);
        return s + (Number.isFinite(sub) && sub > base ? sub : base);
      }, 0),
    );
    if (lineSum > subtotal + 0.01) {
      const shortfall = round2(lineSum - subtotal);
      // Service fee as a rate of the client subtotal, applied to the shortfall
      // so the fee scales with the corrected food value (clamped 0–25%).
      const svcRate = (body.service_fee != null && subtotal > 0)
        ? Math.min(0.25, Math.max(0, Number(body.service_fee) / subtotal))
        : 0;
      const svcOnShortfall = round2(shortfall * svcRate);
      console.warn(
        `[place-order] add-on undercharge corrected: subtotal ${subtotal} -> ` +
          `${lineSum} (+${shortfall}), service +${svcOnShortfall}, requestId=${requestId}`,
      );
      subtotal = lineSum;
      if (Number.isFinite(totalAmount)) {
        totalAmount = round2(totalAmount + shortfall + svcOnShortfall);
      }
    }
  }
  let deliveryAddress = body.delivery_address as string;
  let deliveryLatitude = body.delivery_latitude as number;
  let deliveryLongitude = body.delivery_longitude as number;
  const notes = body.notes as string | undefined;
  const paymentMethod = (body.payment_method as string) ?? "cash";
  const contactlessDelivery = body.contactless_delivery === true;
  const driverTip = (body.driver_tip as number | undefined) ?? 0;
  const scheduledFor = body.scheduled_for as string | undefined;
  const isPickup = body.is_pickup === true;
  const pickupFee = body.pickup_fee as number | undefined;
  const fromAd = body.from_ad === true;
  const adId = body.ad_id as string | undefined;
  const promoCode = body.promo_code as string | undefined;
  const savedCardPaymentMethodId = body.saved_card_payment_method_id as string | undefined;
  const incomingPaymentIntentId = body.payment_intent_id as string | undefined;
  // Idempotency key — Flutter generates one UUID per order attempt and retains
  // it across retries.  Duplicate calls with the same key return the original order.
  const idempotencyKey = body.idempotency_key as string | undefined;
  // Set when a parent is sending this order to a linked student at school.
  const studentId = body.student_id as string | undefined;
  // Company-sponsored ordering: { reservation_id } from company_reserve_sponsorship.
  // company_service_fee is the UI-computed service fee the COMPANY absorbs (the
  // employee is not charged it). Everything else (eligibility, pricing, the
  // once-per-day slot) is validated/recorded server-side.
  const sponsorship = body.company_sponsorship as { reservation_id?: string } | undefined;
  const sponsorServiceFee = Math.max(0, Number(body.company_service_fee) || 0);
  let sponsored = false;
  let sponsorReservationId: string | null = null;

  if (!userId || !restaurantId || !items?.length || !deliveryAddress) {
    return json({ error: "Missing required fields", request_id: requestId }, 400);
  }

  // Server-authoritative outstanding wallet debt folded into CASH orders (below).
  const payIsCash = !["stripe", "card", "wallet"].includes(paymentMethod);
  let cashDebt = 0;

  // Blocked customers cannot place orders (admin_block_customer sets is_active=false).
  // A per-customer cash_disabled flag additionally blocks cash-on-delivery.
  {
    const { data: u } = await admin
      .from("users").select("is_active, cash_disabled, stripe_risk_level").eq("id", userId).maybeSingle();
    if (u && u.is_active === false) {
      return json({
        error:
          "Your account is currently on hold, so you can't place an order right now. Please reach out to us at sales@thehotbite.com and we'll be happy to help you get back ordering.",
        code: "ACCOUNT_SUSPENDED",
        request_id: requestId,
      }, 403);
    }
    // Fraud protection: a customer flagged 'highest' risk by Stripe Radar must
    // PREPAY (card/wallet) — cash on delivery is blocked so we're never out of
    // pocket for food + delivery on a fraudulent order. Invisible to everyone
    // else; mirrors the per-customer cash_disabled rule below.
    const highRisk = (u?.stripe_risk_level as string | undefined) === "highest";
    if (highRisk && payIsCash) {
      return json({
        error:
          "Cash on delivery isn't available for this order. Please pay by card to continue.",
        code: "CASH_NOT_ALLOWED",
        request_id: requestId,
      }, 403);
    }
    // Server-authoritative: this customer may not pay with cash on delivery.
    if (u && u.cash_disabled === true && payIsCash) {
      return json({
        error:
          "Cash on delivery isn't available for your account. Please pay by card to place your order.",
        code: "CASH_NOT_ALLOWED",
        request_id: requestId,
      }, 403);
    }

    // Outstanding wallet debt (e.g. an admin charged a cash order to the wallet)
    // is carried onto this CASH order: added to the total the driver collects and
    // cleared once the order exists. Card/wallet orders clear debt client-side
    // against the completed payment; a cash order is 'pending', so the client's
    // clear (which requires a completed order) silently fails — hence this is
    // handled server-side for cash.
    if (payIsCash) {
      const { data: w } = await admin
        .from("wallets").select("debt_balance").eq("user_id", userId).maybeSingle();
      cashDebt = Math.max(0, Number(w?.debt_balance ?? 0));
    }
  }

  // ── Company sponsorship: revalidate server-side & snap to company address ───
  if (sponsorship?.reservation_id) {
    const { data: feCfg } = await admin
      .from("app_config").select("value").eq("key", "company_sponsorship_enabled").maybeSingle();
    if (feCfg && feCfg.value !== "true" && feCfg.value !== "1") {
      return json({ error: "Company sponsorship is currently unavailable.", request_id: requestId }, 403);
    }
    const { data: resv } = await admin
      .from("company_sponsorship_usage")
      .select("id, company_id, user_id, status, expires_at")
      .eq("id", sponsorship.reservation_id)
      .maybeSingle();
    if (!resv || resv.user_id !== userId || resv.status !== "reserved" ||
        (resv.expires_at && new Date(resv.expires_at as string) < new Date())) {
      return json({ error: "Company sponsorship reservation is invalid or expired.", request_id: requestId }, 409);
    }
    const { data: company } = await admin
      .from("companies").select("*").eq("id", resv.company_id).maybeSingle();
    const { data: member } = await admin
      .from("company_members").select("status")
      .eq("company_id", resv.company_id).eq("user_id", userId).maybeSingle();
    if (!company || !company.is_active || member?.status !== "approved") {
      await admin.rpc("company_release_sponsorship", { p_reservation_id: sponsorship.reservation_id }).catch(() => {});
      return json({ error: "You are not an approved member of an active company.", request_id: requestId }, 403);
    }
    // Restaurant must be within the company's radius (server recompute).
    const { data: chk } = await admin.rpc("company_check_restaurant", {
      p_company_id: resv.company_id, p_restaurant_id: restaurantId,
    });
    if (!chk || chk.eligible !== true) {
      return json({ error: "This restaurant is outside your company's delivery area.",
                    reason: chk?.reason ?? "ineligible", request_id: requestId }, 422);
    }
    // Snap delivery to the company address — the employee cannot override it.
    sponsored = true;
    sponsorReservationId = sponsorship.reservation_id as string;
    deliveryAddress = company.delivery_address as string;
    deliveryLatitude = company.latitude as number;
    deliveryLongitude = company.longitude as number;
  }

  // ── Idempotency check ─────────────────────────────────────────────────────
  // If this request was already processed, return the cached response immediately.
  if (idempotencyKey) {
    const { data: existing } = await admin
      .from("order_idempotency_keys")
      .select("response_snapshot")
      .eq("user_id", userId)
      .eq("idempotency_key", idempotencyKey)
      .maybeSingle();
    if (existing?.response_snapshot) {
      console.log(`[place-order] Idempotency hit for key=${idempotencyKey}, requestId=${requestId}`);
      return json({ ...(existing.response_snapshot as Record<string, unknown>), idempotent: true });
    }
  }

  // ── STUDENT RECIPIENT GATE ────────────────────────────────────────────────
  // A parent may send an order to a linked student's school. Everything about
  // that — whether they are allowed to, which school, and what delivery costs —
  // is decided here and overwrites whatever the app sent.
  //
  // This function runs with verify_jwt = false and takes user_id from the body,
  // so for the student path the caller's token is verified explicitly. Without
  // that check "I am this parent" would be self-asserted, and the link check
  // below would prove nothing.
  let studentDelivery: {
    school_id: string;
    school_name: string;
    school_address: string;
    school_lat: number | null;
    school_lng: number | null;
    delivery_fee: number;
  } | null = null;

  if (studentId) {
    const authHeader = request.headers.get("Authorization") ?? "";
    const token = authHeader.toLowerCase().startsWith("bearer ")
      ? authHeader.slice(7)
      : "";
    if (!token) {
      return json({ error: "Sign in again to order for a student.", request_id: requestId }, 401);
    }
    const { data: authUser, error: authErr } = await admin.auth.getUser(token);
    if (authErr || !authUser?.user || authUser.user.id !== userId) {
      console.warn(`[place-order] student order identity mismatch, requestId=${requestId}`);
      return json({ error: "Sign in again to order for a student.", request_id: requestId }, 401);
    }

    const { data: resolved, error: resolveErr } = await admin.rpc(
      "resolve_student_delivery",
      { p_parent_id: userId, p_student_id: studentId },
    );
    if (resolveErr || !resolved) {
      return json(
        { error: resolveErr?.message ?? "Could not order for that student.", request_id: requestId },
        403,
      );
    }
    studentDelivery = resolved as typeof studentDelivery;

    // The destination and the fee come from the school record, not the request.
    const serverFee = Number(studentDelivery!.delivery_fee);
    if (Number.isFinite(serverFee) && serverFee !== deliveryFee) {
      console.warn(
        `[place-order] student fee corrected ${deliveryFee} -> ${serverFee}, requestId=${requestId}`,
      );
      totalAmount = Math.round((totalAmount - deliveryFee + serverFee) * 100) / 100;
      deliveryFee = serverFee;
    }
    deliveryAddress = studentDelivery!.school_address;
    if (studentDelivery!.school_lat != null) deliveryLatitude = studentDelivery!.school_lat;
    if (studentDelivery!.school_lng != null) deliveryLongitude = studentDelivery!.school_lng;
  }

  // ── Delivery-zone gate (server-authoritative) ──────────────────────────────
  // A delivery order must have coordinates inside an active delivery zone. This
  // mirrors the client check but cannot be bypassed. Pickup orders are exempt.
  if (!isPickup) {
    const inZone = await addressInActiveZone(deliveryLatitude, deliveryLongitude);
    if (!inZone) {
      console.warn(`[place-order] address outside delivery zone, requestId=${requestId}`);
      return json({
        error: "This delivery address is outside our delivery area.",
        code: "OUT_OF_DELIVERY_ZONE",
        request_id: requestId,
      }, 422);
    }
  }

  // ── PAYMENT GATE ───────────────────────────────────────────────────────────
  // card   → charge Stripe BEFORE insert; order only created on success
  // wallet → deduct BEFORE insert (atomic); if deduction fails, no order created
  // cash   → collected on delivery
  const isCardPayment = paymentMethod === "stripe" || paymentMethod === "card";
  const isWalletPayment = paymentMethod === "wallet";
  // Orders start as 'pending' and wait for the restaurant to ACCEPT them on their
  // device (which sets a prep time and moves the order to 'accepted'/'preparing').
  // Payment is still captured up front; 'pending' only means "awaiting the
  // restaurant", never "awaiting payment".
  const initialStatus = "pending";

  // Pre-generate the order UUID so we can pass it to wallet_pay before the insert.
  const orderId: string = crypto.randomUUID();

  try {
    // ── 1. Fetch restaurant + revalidate it is orderable ────────────────
    const { data: restaurant, error: restErr } = await admin
      .from("restaurants")
      .select("id, name, commission_rate, latitude, longitude, is_open, is_verified")
      .eq("id", restaurantId)
      .single();

    if (restErr || !restaurant) {
      return json({ error: "Restaurant not found" }, 404);
    }

    // Server-authoritative availability: an unverified store is never orderable;
    // a closed store is only orderable for a SCHEDULED order (it may be open by
    // the slot). This is re-checked at order time so a store disabled while the
    // customer was browsing cannot receive an order.
    const scheduledForBody = body.scheduled_for as string | undefined;
    const restaurantOrderable = restaurant.is_verified === true &&
      (restaurant.is_open === true || (!!scheduledForBody));
    if (!restaurantOrderable) {
      return json({
        error: `${restaurant.name ?? "This store"} isn't accepting orders right now.`,
        code: "restaurant_unavailable",
      }, 409);
    }

    // HotBite+ active membership — decided once, server-side. Drives the member
    // price floor below and the member benefits later.
    const { data: memberFlag } = await admin.rpc("is_hotbite_plus_member", { p_user_id: userId });
    const isMember = memberFlag === true;

    // Per-item member-price snapshot (menu_item_id → {regularUnit, memberDiscUnit}),
    // populated during revalidation below and used when inserting order_items so
    // each line permanently records what it cost at purchase.
    const priceSnap = new Map<string, {
      regularUnit: number; memberDiscUnit: number; storeMemberUnit: number;
      hotbiteShareUnit: number; storePayoutUnit: number;
    }>();

    // ── 1b. Revalidate every item belongs to this restaurant & is available ─
    // The client-sent prices/ids are not trusted for availability: an item
    // disabled after the cart was built, or an id from another restaurant, is
    // rejected here so no order is created for something non-orderable.
    {
      const itemIds = (items as Record<string, unknown>[])
        .map((i) => i.menu_item_id as string)
        .filter((id) => typeof id === "string" && id.length > 0);
      if (itemIds.length > 0) {
        const { data: menuRows } = await admin
          .from("menus")
          .select("id, is_available, restaurant_id, price, discount, hotbite_plus_price")
          .in("id", itemIds);
        const byId = new Map(
          (menuRows ?? []).map((m: Record<string, unknown>) => [m.id, m]),
        );
        const bad: string[] = [];
        const underpriced: string[] = [];
        for (const i of items as Record<string, unknown>[]) {
          const m = byId.get(i.menu_item_id as string);
          if (!m || m.restaurant_id !== restaurantId || m.is_available !== true) {
            bad.push((i.item_name as string) ?? String(i.menu_item_id));
            continue;
          }
          // Price integrity: reject only UNDERPAYMENT (a client price below the
          // item's real discounted price) — this catches a manipulated/stale
          // cheaper price without rejecting legitimate orders (a client that
          // sends the base price, or an equal price, always passes). Promo codes
          // discount the TOTAL, not the item, so per-item price must hold.
          const basePrice = Number(m.price) || 0;
          const disc = Number(m.discount) || 0;
          const regularUnit = disc > 0 ? basePrice * (1 - disc / 100) : basePrice;
          let dbUnit = regularUnit;
          // Shared Member Savings: an active member pays the customer price
          // (store_member + HotBite's 50% share of the saving), NOT the raw
          // store price. Store still receives only store_member_price; HotBite
          // keeps its share. Server is the sole authority for the split.
          const storeMemberUnit = Number(m.hotbite_plus_price) || 0;
          const split = memberSplit(regularUnit, storeMemberUnit);
          const memberApplies = isMember && split.eligible;
          if (memberApplies) dbUnit = split.customerPrice;
          priceSnap.set(m.id as string, {
            regularUnit: round2(regularUnit),
            memberDiscUnit: memberApplies ? split.customerSaving : 0,      // customer saving / unit
            storeMemberUnit: memberApplies ? split.storePayout : 0,
            hotbiteShareUnit: memberApplies ? split.hotbiteShare : 0,
            storePayoutUnit: memberApplies ? split.storePayout : round2(regularUnit),
          });
          const clientUnit = Number(i.price) || 0;
          if (clientUnit < dbUnit - 1) {
            underpriced.push((i.item_name as string) ?? String(i.menu_item_id));
          }
        }
        if (bad.length > 0) {
          return json({
            error:
              `These items are no longer available: ${bad.join(", ")}. ` +
              `Please review your cart.`,
            code: "items_unavailable",
          }, 409);
        }
        if (underpriced.length > 0) {
          return json({
            error:
              `Prices have changed for: ${underpriced.join(", ")}. ` +
              `Please refresh your cart and try again.`,
            code: "price_changed",
          }, 409);
        }
      }
    }

    // ── Dynamic Peak Time surcharge (server-authoritative) ──────────────
    // The client sends the peak fee it displayed. We re-derive the real peak
    // fee from get_peak_time_state and, if they differ, correct the total so
    // the customer is charged exactly the backend's amount — never a stale or
    // tampered client value. Pickup orders carry no delivery surcharge.
    const clientPeakFee = Math.max(0, Number(body.peak_fee) || 0);
    let peakFee = 0;
    if (!isPickup) {
      try {
        const { data: peakState } = await admin.rpc("get_peak_time_state");
        const serverPeakFee = Math.max(0, Number(peakState?.fee) || 0);
        peakFee = round2(serverPeakFee);
      } catch (e) {
        console.error(`[place-order] peak state lookup failed, peak fee=0: ${e}`);
        peakFee = 0;
      }
    }
    if (peakFee !== round2(clientPeakFee)) {
      // Reconcile the total to the authoritative peak fee before charging.
      totalAmount = round2(totalAmount - clientPeakFee + peakFee);
      console.log(
        `[place-order] peak fee corrected ${clientPeakFee} -> ${peakFee}, ` +
          `total now ${totalAmount}, requestId=${requestId}`,
      );
    }

    // ── Customer Priority Delivery (server-authoritative) ───────────────────
    // The client sends whether the customer chose Priority and the fee it
    // displayed. We ignore the client fee and re-derive the real one from
    // config: Priority only applies when it's enabled AND has a positive fee.
    // The total is reconciled so the customer is charged exactly what the
    // backend decides. The priority fee is a delivery-side charge and never
    // touches restaurant payout or driver float.
    const clientWantsPriority = body.is_priority === true;
    const clientPriorityFee = Math.max(0, Number(body.priority_fee) || 0);
    const { data: prioCfg } = await admin.from("app_config").select("value")
      .eq("key", "priority_delivery_enabled").maybeSingle();
    const priorityEnabled = prioCfg?.value === "true" || prioCfg?.value === "1";
    let configuredPriorityFee = await getConfig("priority_delivery_fee", 0);

    // HotBite+ member priority-fee override (when enabled): active members pay
    // the reduced member priority fee. Non-members are unaffected.
    const { data: mPrioFlag } = await admin.from("app_config").select("value")
      .eq("key", "membership_priority_enabled").maybeSingle();
    if (isMember && (mPrioFlag?.value === "true" || mPrioFlag?.value === "1")) {
      configuredPriorityFee = await getConfig("membership_priority_fee", configuredPriorityFee);
    }

    let priorityFee = 0;
    let isPriority = false;
    if (clientWantsPriority && priorityEnabled && configuredPriorityFee > 0) {
      priorityFee = round2(configuredPriorityFee);
      isPriority = true;
    }
    if (priorityFee !== round2(clientPriorityFee)) {
      totalAmount = round2(totalAmount - clientPriorityFee + priorityFee);
      console.log(
        `[place-order] priority fee corrected ${clientPriorityFee} -> ${priorityFee}, ` +
          `total now ${totalAmount}, requestId=${requestId}`,
      );
    }

    // ── Delivery fee hard cap (server-authoritative) ────────────────────────
    // The client computes the distance-based delivery fee and sends it; this
    // guards against an inflated value (stale app config or a bad/road distance)
    // ever being charged. Never raise the fee — only trim it down to the cap
    // (app_config `delivery_max_fee`, default J$1250) and lower the total by the
    // same amount. Does not apply to pickup (fee 0) or sponsored (handled later).
    {
      const maxDeliveryFee = await getConfig("delivery_max_fee", 1250);
      if (
        Number.isFinite(maxDeliveryFee) && maxDeliveryFee > 0 &&
        Number.isFinite(deliveryFee) && deliveryFee > maxDeliveryFee
      ) {
        const over = round2(deliveryFee - maxDeliveryFee);
        deliveryFee = round2(maxDeliveryFee);
        if (Number.isFinite(totalAmount)) totalAmount = round2(totalAmount - over);
        console.log(
          `[place-order] delivery fee capped -> ${deliveryFee} (max ${maxDeliveryFee}), ` +
            `trimmed ${over}, total now ${totalAmount}, requestId=${requestId}`,
        );
      }
    }

    // ── Delivery-fee discount promo (server-authoritative) ─────────────────
    // While active, reduce the delivery fee by the admin-set percent (100% =
    // free) and lower the total by the waived amount. Pickup already has no
    // fee. Delivery tax recomputes from the reduced fee below automatically.
    if (!isPickup && Number.isFinite(deliveryFee) && deliveryFee > 0) {
      const frac = await deliveryDiscountFraction();
      if (frac > 0) {
        const reduced = round2(deliveryFee * (1 - frac));
        const waived = round2(deliveryFee - reduced);
        deliveryFee = reduced;
        if (Number.isFinite(totalAmount)) totalAmount = round2(totalAmount - waived);
        console.log(
          `[place-order] delivery discount ${Math.round(frac * 100)}%: waived ${waived}, fee now ${deliveryFee}, total ${totalAmount}, requestId=${requestId}`,
        );
      }
    }

    // ── Platform service fee cap (server-authoritative) ─────────────────────
    // The customer-facing service fee grows with basket size but must never
    // exceed the cap (app_config `service_fee_cap`, default J$650). The client
    // sends the fee it displayed; we re-derive the capped amount from the same
    // formula and reconcile the total so a stale, tampered, or UNCAPPED fee
    // (e.g. from an older app build that predates the cap) is corrected down
    // before charging. Only acts when the client reports a service fee, so
    // older builds that don't send one are left exactly as today.
    if (body.service_fee !== undefined && body.service_fee !== null) {
      const clientServiceFee = Math.max(0, Number(body.service_fee) || 0);
      const sfRate = await getConfig("stripe_fee_rate", 0.029);
      const sfFixed = await getConfig("stripe_fixed_fee", 46.50);
      const sfFlat = await getConfig("platform_flat_fee", 155.00);
      const sfCap = await getConfig("service_fee_cap", 650);
      // Base matches the client: subtotal + the delivery/pickup fee it charged.
      const sfBase = subtotal + deliveryFee;
      const sfUncapped = (sfBase * sfRate + sfFixed + sfFlat) / (1 - sfRate);
      const serviceFee = round2(Math.min(sfUncapped, sfCap));
      // Downward-only: only TRIM a fee the client over-reported above the
      // capped amount. Never raise the total (so a slightly lower client fee,
      // a pickup-base difference, or a sponsored 0 can't inflate the charge).
      if (round2(clientServiceFee) > serviceFee) {
        totalAmount = round2(totalAmount - (round2(clientServiceFee) - serviceFee));
        console.log(
          `[place-order] service fee capped ${clientServiceFee} -> ${serviceFee} ` +
            `(cap ${sfCap}), total now ${totalAmount}, requestId=${requestId}`,
        );
      }
    }

    // ── HotBite+ member deal discount (server-authoritative) ────────────────
    // Compute the member discount for this business from approved deals, honour
    // usage limits, and subtract it from the total. Recorded after insert.
    let membershipDiscount = 0;
    let membershipDiscountInfo: Record<string, unknown> | null = null;
    if (isMember) {
      try {
        const { data: md } = await admin.rpc("calculate_membership_discount", {
          p_user_id: userId, p_business_id: restaurantId, p_subtotal: subtotal,
        });
        membershipDiscount = round2(Number(md?.discount_amount) || 0);
        if (membershipDiscount > 0) {
          membershipDiscountInfo = md as Record<string, unknown>;
          totalAmount = round2(Math.max(0, totalAmount - membershipDiscount));
          console.log(`[place-order] HotBite+ member discount ${membershipDiscount}, total now ${totalAmount}, requestId=${requestId}`);
        }
      } catch (e) {
        console.error(`[place-order] membership discount failed (ignored): ${e}`);
      }
    }

    const defaultCommission = await getConfig("default_commission_rate", 0.15);
    let commissionRate = restaurant.commission_rate ?? defaultCommission;

    if (fromAd) {
      commissionRate = commissionRate + 0.05;
    }

    // ── Zone-based tax (server-authoritative) ───────────────────────────
    const globalTaxRate = await getConfig("tax_rate", 0.0);
    const effectiveTaxRate = isPickup
      ? 0
      : await getTaxRateForLocation(deliveryLatitude, deliveryLongitude, globalTaxRate);
    // Tax (GCT) is charged ONLY on the delivery fee, not the food subtotal.
    let serverTaxAmount = round2(deliveryFee * effectiveTaxRate);

    // ── Company-sponsored: employee pays FOOD + personal extras only ────────
    // The company absorbs delivery, service, peak and priority. Recompute the
    // employee's charge from parts (server-authoritative) so no delivery/service
    // can leak into their bill. The company's delivery (flat daily tier) and
    // service charge are recorded by company_confirm_sponsorship after insert.
    if (sponsored) {
      deliveryFee = 0;
      peakFee = 0;
      priorityFee = 0;
      isPriority = false;
      serverTaxAmount = 0; // no delivery fee charged → no delivery tax
      totalAmount = round2(Math.max(0,
        subtotal + serverTaxAmount + driverTip - discount - membershipDiscount));
    }

    // Commission is the platform's cut of the RESTAURANT's revenue, so it is
    // charged on the food subtotal. Charging it on totalAmount billed the
    // restaurant commission on the delivery fee, tax and service fee — money
    // they never receive — which roughly doubled their cut on a typical order
    // (15% of J$1,567 rather than of J$770).
    const commissionAmount = round2(subtotal * commissionRate);

    // What the processor actually takes, recorded so margin is measurable.
    // Without it every order reports a profit far higher than reality.
    const processorRate = await getConfig("stripe_fee_rate", 0.029);
    const processorFixed = await getConfig("stripe_fixed_fee", 46.50);
    const processorFee = (isCardPayment || isWalletPayment)
      ? round2(totalAmount * processorRate + processorFixed)
      : 0;

    // ── 2. Generate OTP + receipt number ────────────────────────────────
    const otp = isPickup ? null : generateOtp();
    const pickupCode = isPickup ? generatePickupCode() : null;

    const now = new Date();
    const dateStr = `${now.getFullYear()}${String(now.getMonth() + 1).padStart(2, "0")}${String(now.getDate()).padStart(2, "0")}`;
    const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).toISOString();

    const { data: countData } = await admin
      .from("orders")
      .select("id", { count: "exact", head: true })
      .gte("ordered_at", todayStart);
    const seq = (countData?.length ?? 0) + 1;
    const receiptNumber = `FD-${dateStr}-${String(seq).padStart(4, "0")}`;

    // ── 3. Calculate distance ────────────────────────────────────────────
    let distanceKm: number | null = null;
    if (restaurant.latitude && restaurant.longitude && deliveryLatitude && deliveryLongitude) {
      distanceKm = round2(haversineKm(
        restaurant.latitude, restaurant.longitude,
        deliveryLatitude, deliveryLongitude,
      ));
    }

    // A student order skips the client's delivery-fee lookup, because its fee
    // is flat — but that lookup is also what rejects an out-of-range address.
    // Without this the flat fee would buy a driver at any distance, so the
    // range check has to happen here instead. A flat price is a pricing
    // decision, not a promise to drive any distance.
    if (studentDelivery && distanceKm !== null) {
      const maxKm = await getConfig("delivery_max_km", 30);
      if (distanceKm > maxKm) {
        return json({
          error: `That school is ${distanceKm.toFixed(1)} km from this restaurant, beyond the ${maxKm} km delivery range.`,
          request_id: requestId,
        }, 400);
      }
    }

    // ── 4a. Wallet payment gate (atomic — must succeed before order is created) ──
    // wallet_deduct has no order_id FK so it safely runs before the order row exists.
    if (isWalletPayment) {
      const { error: walletErr } = await admin.rpc("wallet_deduct", {
        p_user_id:     userId,
        p_amount:      totalAmount,
        p_description: `Food order payment`,
      });
      if (walletErr) {
        const msg = walletErr.message ?? "Wallet payment failed";
        const isInsufficient = msg.toLowerCase().includes("insufficient");
        return json(
          { error: isInsufficient ? "Insufficient wallet balance" : msg },
          isInsufficient ? 402 : 500,
        );
      }
    }

    // ── 4b. Card payment gate — charge/verify BEFORE inserting the order ───
    // This prevents ghost 'draft' orders when the Stripe charge fails.
    // Saved card: create + confirm a PaymentIntent off-session right now.
    // Payment Sheet: Flutter already confirmed the PI — verify it server-side.
    let chargedCurrency: string | null = null;
    let chargedUsd: number | null = null;
    let chargedFxRate: number | null = null;
    if (isCardPayment) {
      if (!stripeKey) {
        return json({ error: "Payment provider not configured." }, 500);
      }
      // Prices display in JMD but cards are charged in USD, converted at the
      // admin-set rate (JMD per USD). usd = jmd_total / rate.
      const fxRate = await getConfig("usd_jmd_rate", 160);
      const usdAmount = Math.round((totalAmount / (fxRate > 0 ? fxRate : 160)) * 100) / 100;
      const usdCents = Math.max(50, Math.round(usdAmount * 100)); // Stripe min US$0.50
      chargedCurrency = "usd";
      chargedUsd = usdCents / 100;
      chargedFxRate = fxRate;
      if (savedCardPaymentMethodId) {
        // Strict: the card must have completed micro-charge verification.
        // An unverified/pending card can never be used to pay for anything.
        const { data: cardRow } = await admin
          .from("saved_cards")
          .select("status")
          .eq("user_id", userId)
          .eq("stripe_payment_method_id", savedCardPaymentMethodId)
          .maybeSingle();
        if (!cardRow || cardRow.status !== "verified") {
          return json({
            error: "This card isn't verified yet. Please verify the card " +
              "(enter the small verification charge amount) before using it.",
          }, 402);
        }
        const custId = await getStripeCustomerId(userId);
        const pi = await stripePost("/payment_intents", {
          amount:              String(usdCents),
          currency:            "usd",
          payment_method:      savedCardPaymentMethodId,
          ...(custId ? { customer: custId } : {}),
          off_session:         "true",
          confirm:             "true",
          description:         "Food Order",
          "metadata[type]":    "food_order",
          "metadata[user_id]": userId,
          "metadata[jmd_total]": String(totalAmount),
          "metadata[fx_rate]":   String(fxRate),
        });
        const piStatus = pi.status as string;
        if (pi.error || (piStatus !== "succeeded" && piStatus !== "requires_capture")) {
          const errMsg = ((pi.error as Record<string, unknown>)?.message as string)
            ?? "Card charge failed. Please try a different card.";
          return json({ error: errMsg }, 402);
        }
      } else if (incomingPaymentIntentId) {
        const pi = await stripeGet(`/payment_intents/${encodeURIComponent(incomingPaymentIntentId)}`);
        const piStatus = pi.status as string;
        if (piStatus !== "succeeded" && piStatus !== "requires_capture") {
          return json({ error: "Payment not confirmed. Please complete payment first." }, 402);
        }
      } else {
        return json({ error: "Card payment information required. Please select a saved card." }, 402);
      }
    }

    // ── Multi-location routing ───────────────────────────────────────────
    // If the ordered restaurant is part of a multi-location brand (KFC, …), the
    // customer browsed the brand; route fulfillment to the location CLOSEST to
    // the delivery address. Single-location restaurants are unchanged. The menu
    // is shared across a brand's locations, so item names/prices carry over.
    let fulfillmentRestaurantId = restaurantId;
    try {
      const { data: routed } = await admin.rpc("resolve_fulfillment_store", {
        p_restaurant_id: restaurantId,
        p_lat: deliveryLatitude ?? null,
        p_lng: deliveryLongitude ?? null,
      });
      if (typeof routed === "string" && routed) fulfillmentRestaurantId = routed;
    } catch (_) { /* fall back to the browsed location */ }

    // Fold any outstanding wallet debt into the CASH order total so the driver
    // collects it; the debt is cleared right after the order is inserted.
    if (cashDebt > 0) {
      totalAmount = round2(totalAmount + cashDebt);
    }

    // ── 5. Insert order ──────────────────────────────────────────────────
    const orderData: Record<string, unknown> = {
      id: orderId,           // use pre-generated UUID (needed for wallet_pay above)
      user_id: userId,
      restaurant_id: fulfillmentRestaurantId,
      subtotal,
      tax_amount: serverTaxAmount,
      delivery_fee: deliveryFee,
      total_amount: totalAmount,
      outstanding_debt_charged: cashDebt, // NOT NULL column — 0 when no debt
      status: initialStatus,
      delivery_address: deliveryAddress,
      delivery_latitude: deliveryLatitude,
      delivery_longitude: deliveryLongitude,
      payment_method: paymentMethod,
      payment_status: (isCardPayment || isWalletPayment) ? "completed" : "pending",
      ordered_at: now.toISOString(),
      contactless_delivery: contactlessDelivery,
      delivery_otp: otp,
      pickup_code: pickupCode,
      receipt_number: receiptNumber,
      commission_rate: commissionRate,
      commission_amount: commissionAmount,
      stripe_fee_amount: processorFee,
      charged_currency: chargedCurrency,
      charged_amount_usd: chargedUsd,
      fx_rate_jmd_per_usd: chargedFxRate,
      is_pickup: isPickup,
      peak_fee: peakFee,
      is_priority: isPriority,
      priority_fee: priorityFee,
      priority_service_status: isPriority ? "requested" : "none",
      priority_selected_at: isPriority ? now.toISOString() : null,
    };

    // Who the order is for. The school is snapshotted onto the order rather
    // than joined at read time, so a later school move never rewrites where a
    // past delivery went.
    orderData.recipient_type = studentDelivery ? "student" : "self";
    if (studentDelivery) {
      orderData.student_id = studentId;
      orderData.school_id = studentDelivery.school_id;
      orderData.school_name = studentDelivery.school_name;
      orderData.school_address = studentDelivery.school_address;
    }

    if (distanceKm !== null) orderData.distance_km = distanceKm;
    if (notes) orderData.notes = notes;
    if (discount > 0) orderData.discount = discount;

    // Host Rewards: tag the order with the registered property it's delivered to,
    // but ONLY if the customer genuinely has an active referral to that property
    // (server-authoritative — a spoofed id earns nothing). The commission engine
    // does the final eligibility check on delivery.
    const hostPropertyId = (body.host_property_id as string | undefined) || null;
    if (hostPropertyId) {
      const { data: hostRef } = await admin
        .from("host_referrals")
        .select("id")
        .eq("customer_id", userId)
        .eq("property_id", hostPropertyId)
        .eq("status", "active")
        .maybeSingle();
      const { data: hostProp } = await admin
        .from("host_properties")
        .select("status")
        .eq("id", hostPropertyId)
        .maybeSingle();
      if (hostRef && hostProp?.status === "active") {
        orderData.host_property_id = hostPropertyId;
      }
    }
    if (driverTip > 0) orderData.driver_tip = driverTip;
    if (scheduledFor) {
      orderData.scheduled_for = scheduledFor;
      orderData.is_scheduled = true;
    }
    if (isPickup && pickupFee) orderData.pickup_fee = pickupFee;
    if (fromAd) orderData.from_ad = true;
    if (adId) orderData.ad_id = adId;
    if (promoCode && promoCode.trim().length > 0) {
      orderData.promo_code = promoCode.trim().toUpperCase();
      if (discount > 0) orderData.discount_amount = discount;
    }

    const { data: order, error: orderErr } = await admin
      .from("orders")
      .insert(orderData)
      .select()
      .single();

    if (orderErr || !order) {
      return json({ error: "Failed to create order", details: orderErr?.message }, 500);
    }

    // Clear the outstanding wallet debt now that the cash order carrying it
    // exists. Service-role call bypasses the completed-order gate (a cash order
    // is 'pending'); the debt was already added to total_amount above.
    if (cashDebt > 0) {
      try {
        await admin.rpc("checkout_clear_debt_direct", {
          p_user_id: userId,
          p_amount: cashDebt,
          p_reference: orderId,
        });
      } catch (e) {
        console.error(`[place-order] debt clear failed for ${orderId}: ${e instanceof Error ? e.message : e}`);
      }
    }

    // ── Company sponsorship: mark the slot placed & record company charges ───
    // The reservation was revalidated before any charge, so this bookkeeping
    // call succeeds in practice; it is idempotent. If it ever fails we keep the
    // (already-paid, already-created) order and log for reconciliation rather
    // than failing the customer's order.
    if (sponsored && sponsorReservationId) {
      try {
        await admin.rpc("company_confirm_sponsorship", {
          p_reservation_id: sponsorReservationId,
          p_order_id: orderId,
          p_service_cents: Math.round(sponsorServiceFee * 100),
        });
      } catch (e) {
        console.error(`[place-order] company_confirm_sponsorship failed for order ${orderId}: ${e}`);
      }
    }

    // ── HotBite+ member discount record (reporting / partner settlement) ─────
    if (membershipDiscount > 0 && membershipDiscountInfo) {
      try {
        const { data: mem } = await admin.rpc("get_active_membership", { p_user_id: userId });
        await admin.from("order_membership_discounts").insert({
          order_id: orderId,
          membership_id: (mem as Record<string, unknown> | null)?.["membership_id"] ?? null,
          deal_id: membershipDiscountInfo["deal_id"] ?? null,
          business_id: restaurantId,
          discount_type: membershipDiscountInfo["discount_type"] ?? null,
          discount_amount: membershipDiscount,
          business_funded_amount: Number(membershipDiscountInfo["business_funded_amount"]) || 0,
          hotbite_funded_amount: Number(membershipDiscountInfo["hotbite_funded_amount"]) || 0,
        });
      } catch (e) {
        console.error(`[place-order] membership discount record failed (non-fatal): ${e}`);
      }
    }

    // Promotion consumption is NOT done here. trg_mark_user_coupon_used already
    // fires on orders and marks the customer's coupon used; doing it again in
    // this function would be two owners of one rule, and the next person to
    // change redemption would have to find both.

    // ── 6. Batch insert order items ──────────────────────────────────────
    // Single INSERT instead of N round-trips — critical at scale.
    // We still need returned IDs to insert sides, so we use select("id, menu_item_id").
    let memberSavingsTotal = 0;
    let hotbiteShareTotal = 0;
    const itemRows = items.map((item) => {
      const snap = priceSnap.get(item.menu_item_id as string);
      const qty = Number(item.quantity) || 1;
      const memberDiscUnit = snap?.memberDiscUnit ?? 0;       // = customer saving / unit
      const hbShareUnit = snap?.hotbiteShareUnit ?? 0;
      const storeMemberUnit = snap?.storeMemberUnit ?? 0;
      const storePayoutUnit = snap?.storePayoutUnit ?? (Number(item.price) || 0);
      memberSavingsTotal += round2(memberDiscUnit * qty);
      hotbiteShareTotal += round2(hbShareUnit * qty);
      return {
        order_id: orderId,
        menu_item_id: item.menu_item_id,
        item_name: item.item_name,
        price: item.price,
        quantity: item.quantity,
        subtotal: item.subtotal,
        notes: item.notes ?? null,
        // Immutable Shared Member Savings snapshot (server-authoritative).
        regular_price: snap?.regularUnit ?? (Number(item.price) || 0),
        store_member_price: storeMemberUnit || null,
        member_discount: memberDiscUnit,             // customer saving / unit
        customer_saving: memberDiscUnit,
        hotbite_savings_share: hbShareUnit,          // HotBite share / unit
        store_payout_total: round2(storePayoutUnit * qty),
        membership_applied: memberDiscUnit > 0,
        pricing_version: 2,
      };
    });
    memberSavingsTotal = round2(memberSavingsTotal);
    hotbiteShareTotal = round2(hotbiteShareTotal);

    const { data: insertedItems } = await admin
      .from("order_items")
      .insert(itemRows)
      .select("id, menu_item_id");

    // Record the order's customer saving + HotBite savings-share revenue.
    if (memberSavingsTotal > 0 || hotbiteShareTotal > 0) {
      await admin.from("orders").update({
        member_savings: memberSavingsTotal,
        hotbite_savings_share: hotbiteShareTotal,
      }).eq("id", orderId);
    }

    // Batch insert sides — group all sides from all items into one INSERT
    const allSideRows: Array<{ order_item_id: string; side_name: string; side_price: number }> = [];
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const insertedItem = insertedItems?.[i];
      if (!insertedItem || !item.sides?.length) continue;
      for (const s of item.sides) {
        allSideRows.push({ order_item_id: insertedItem.id, side_name: s.side_name, side_price: s.side_price });
      }
    }
    if (allSideRows.length > 0) {
      await admin.from("order_item_sides").insert(allSideRows);
    }

    // ── 6. Post-create side-effects ──────────────────────────────────────
    // Restaurant / admin / driver FCM notifications are handled exclusively
    // by DB triggers (migration 108) which gate on payment_status = 'completed'.
    // We must NOT duplicate those calls here.
    //
    // Payment is confirmed before order creation for all methods (card charged
    // above, wallet deducted above, cash on delivery). Send receipt immediately.
    admin.functions.invoke("send-receipt-email", {
      body: { order_id: orderId },
    }).catch(() => {});

    // Alert the business (restaurant owner + admins + order_alert_email) that a
    // new order came in. Fire-and-forget so it never blocks order placement.
    admin.functions.invoke("send-new-order-alert", {
      body: { order_id: orderId },
    }).catch(() => {});

    // ── 7. Notify customer ───────────────────────────────────────────────
    await notifyUser(userId, '🍽️ Order Placed!', `Your order #${orderId.substring(0, 8).toUpperCase()} has been received and is being prepared.`, {
      type: 'order_placed', order_id: orderId, receipt_number: receiptNumber,
    });

    // ── 8. Build response + store idempotency snapshot ───────────────────
    const responsePayload = {
      success: true,
      request_id: requestId,
      order: {
        id: orderId,
        status: order.status,
        receipt_number: receiptNumber,
        delivery_otp: otp,
        pickup_code: pickupCode,
        total_amount: totalAmount,
        delivery_fee: deliveryFee,
        subtotal,
        tax_amount: serverTaxAmount,
        discount,
        driver_tip: driverTip,
        commission_rate: commissionRate,
        commission_amount: commissionAmount,
        is_pickup: isPickup,
        ordered_at: order.ordered_at,
      },
    };

    // Persist idempotency snapshot (fire-and-forget — don't block the response)
    if (idempotencyKey) {
      admin.from("order_idempotency_keys").upsert({
        user_id: userId,
        idempotency_key: idempotencyKey,
        order_id: orderId,
        response_snapshot: responsePayload,
      }, { onConflict: "user_id,idempotency_key" }).then(() => {}).catch(() => {});
    }

    return json(responsePayload);
  } catch (err) {
    console.error(`[place-order] requestId=${requestId} error:`, err);
    return json({ error: "Server error", details: `${err}`, request_id: requestId }, 500);
  }
});
