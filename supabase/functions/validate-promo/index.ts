// validate-promo — Server-authoritative promo code validation
// Checks code existence, active status, expiry, usage limits, min order amount
// Returns discount amount if valid, error if not

// deno-lint-ignore-file
declare const Deno: { env: { get(key: string): string | undefined }; serve(handler: (req: Request) => Response | Promise<Response>): void };

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const supabaseServiceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const admin = createClient(supabaseUrl, supabaseServiceRoleKey);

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

/// Caller's user id from the (verified) JWT in the Authorization header. Used to
/// enforce codes assigned to a specific customer (promo_codes.target_user_id).
function callerIdFromJwt(req: Request): string | null {
  try {
    const tok = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    if (!tok) return null;
    const part = tok.split(".")[1];
    if (!part) return null;
    const payload = JSON.parse(
      atob(part.replace(/-/g, "+").replace(/_/g, "/")),
    );
    return (payload.sub as string) ?? null;
  } catch {
    return null;
  }
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  let body: Record<string, unknown>;
  try { body = await request.json(); } catch { return json({ error: "Invalid JSON" }, 400); }

  const code = (body.code as string | undefined)?.trim().toUpperCase();
  const subtotal = body.subtotal as number | undefined;
  const restaurantId = body.restaurant_id as string | undefined;
  const deliveryFee = (body.delivery_fee as number | undefined) ?? 0;
  const taxAmount = (body.tax_amount as number | undefined) ?? 0;

  if (!code) return json({ error: "Missing promo code" }, 400);
  if (!subtotal || subtotal <= 0) return json({ error: "Missing or invalid subtotal" }, 400);

  try {
    // ── 1. Check promo_codes (no is_active filter so we can give specific errors) ──
    const { data: promo } = await admin
      .from("promo_codes")
      .select("*")
      .eq("code", code)
      .maybeSingle();

    if (promo) {
      // Already used / deactivated
      if (!promo.is_active) {
        return json({ valid: false, error: "This code has already been used." });
      }
      // Customer-specific code — only the assigned customer can redeem it.
      if (promo.target_user_id) {
        const callerId = callerIdFromJwt(request);
        if (!callerId || callerId !== promo.target_user_id) {
          return json({ valid: false, error: "This code isn't available for your account." });
        }
      }
      // Restaurant scoping — a code tied to one restaurant (e.g. a banner
      // promotion) can't be redeemed against a different one.
      if (promo.restaurant_id && restaurantId && promo.restaurant_id !== restaurantId) {
        return json({ valid: false, error: "This code isn't valid for this restaurant." });
      }
      // Expiry check
      if (promo.expires_at && new Date(promo.expires_at) < new Date()) {
        return json({ valid: false, error: "This code has expired." });
      }
      // Usage limit check (global cap across all customers)
      if (promo.max_uses !== null && promo.usage_count >= promo.max_uses) {
        return json({ valid: false, error: "This code has already been used." });
      }
      // Per-user usage limit — how many times THIS customer may redeem the code.
      // Counted from their prior non-cancelled orders carrying this code.
      if (promo.per_user_limit !== null && promo.per_user_limit !== undefined) {
        const callerId = callerIdFromJwt(request);
        if (!callerId) {
          return json({ valid: false, error: "Please sign in to use this code." });
        }
        const { count } = await admin
          .from("orders")
          .select("id", { count: "exact", head: true })
          .eq("user_id", callerId)
          .eq("promo_code", promo.code)
          .neq("status", "cancelled");
        if ((count ?? 0) >= promo.per_user_limit) {
          return json({
            valid: false,
            error: promo.per_user_limit === 1
              ? "You've already used this code."
              : `You've reached the limit of ${promo.per_user_limit} uses for this code.`,
          });
        }
      }
      // Min order amount check
      if (promo.min_order_amount && subtotal < promo.min_order_amount) {
        return json({
          valid: false,
          error: `Your cart is a little short — this code needs a minimum order of $${promo.min_order_amount} to apply.`,
        });
      }
      const appliesTo = promo.applies_to ?? "subtotal";
      const discountBase = appliesTo === "delivery_fee"
        ? deliveryFee
        : appliesTo === "total"
          ? subtotal + deliveryFee + taxAmount
          : subtotal;
      let discount = 0;
      if (promo.discount_type === "percentage") {
        discount = Math.round(discountBase * promo.discount_value / 100 * 100) / 100;
      } else {
        discount = Math.min(promo.discount_value, discountBase);
      }
      return json({
        valid: true,
        promo: {
          id: promo.id,
          code: promo.code,
          discount_type: promo.discount_type,
          applies_to: appliesTo,
          discount_value: promo.discount_value,
          discount_amount: discount,
          min_order_amount: promo.min_order_amount,
          expires_at: promo.expires_at,
        },
      });
    }

    // ── 2. Fallback: check user_coupons (AI-generated codes not yet bridged) ──
    // First check without is_used filter to detect already-used codes
    const { data: userCouponAny } = await admin
      .from("user_coupons")
      .select("*")
      .eq("code", code)
      .maybeSingle();

    if (!userCouponAny) {
      return json({ valid: false, error: "That code doesn't look right — please double-check and try again." });
    }
    if (userCouponAny.is_used) {
      return json({ valid: false, error: "This code has already been used." });
    }
    // Expiry check
    if (userCouponAny.expires_at && new Date(userCouponAny.expires_at) < new Date()) {
      return json({ valid: false, error: "This code has expired." });
    }
    // Min order check
    const minOrder = userCouponAny.min_order ?? 0;
    if (minOrder > 0 && subtotal < minOrder) {
      return json({
        valid: false,
        error: `Your cart is a little short — this code needs a minimum order of $${minOrder} to apply.`,
      });
    }
    const userCoupon = userCouponAny;
    // Bridge: insert into promo_codes so future lookups hit path 1
    const bridgeId = crypto.randomUUID();
    // Upsert so a concurrent/repeat validation doesn't error on the unique code.
    // (`.insert().onConflict().ignore()` is not valid supabase-js v2 — it threw
    // and 500'd every loyalty/user_coupon code the moment this path was hit.)
    await admin.from("promo_codes").upsert({
      id: bridgeId,
      code: userCoupon.code,
      description: userCoupon.reason ?? "AI-generated coupon",
      discount_type: "percentage",
      discount_value: userCoupon.discount_percent,
      min_order_amount: minOrder,
      max_uses: 1,
      usage_count: 0,
      is_active: true,
      expires_at: userCoupon.expires_at,
    }, { onConflict: "code", ignoreDuplicates: true });

    const discount = Math.round(subtotal * userCoupon.discount_percent / 100 * 100) / 100;
    return json({
      valid: true,
      promo: {
        id: userCoupon.id,
        code: userCoupon.code,
        discount_type: "percentage",
        discount_value: userCoupon.discount_percent,
        discount_amount: discount,
        min_order_amount: minOrder,
        expires_at: userCoupon.expires_at,
      },
    });
  } catch (err) {
    return json({ error: "Server error", details: `${err}` }, 500);
  }
});
