// daily-cart-nudge — one automated "Your cart's ready for you 🛒" push a day.
//
// Called by a pg_cron schedule (no admin JWT; service-role, verify_jwt=false).
// It picks an ACTIVE, PUBLIC promo code from promo_codes at send time — never a
// hardcoded one — builds the nudge around it, and pushes it to customers who
// have an FCM token.
//
// Safe auto-pick: excludes personal codes (target_user_id), restaurant-specific
// codes (restaurant_id), mock data, expired/not-yet-valid codes, and codes that
// have hit their usage_limit. An admin can pin a specific code or change the
// audience via app_config (see keys below) without redeploying.
//
// app_config keys (all optional):
//   daily_cart_nudge_enabled    'true' | 'false'            (default true)
//   daily_cart_nudge_promo_code pin a specific code         (default: auto-pick)
//   daily_cart_nudge_target     'carts' | 'all' | 'active' | 'inactive' (default 'carts')
//                               'carts' = only customers with a non-empty saved cart
//   daily_cart_nudge_cart_max_age_days  skip carts older than this (default 14)
//
// Sends only push (no DB trigger, so no FCM recursion). Returns a summary.

// deno-lint-ignore-file
declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const admin = createClient(supabaseUrl, serviceRoleKey);

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (b: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

// ── FCM auth + send (mirror of admin-broadcast) ─────────────────────────────
// The project's FCM service account is stored under this env var (same one the
// proven send-fcm-notification function uses). An earlier name mismatch meant
// the token fetch threw and NOTHING sent — this is the fix.
const FCM_SA_B64 = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_B64") ?? "";

// Dependency-free base64url (the std import broke at runtime).
function b64url(data: Uint8Array): string {
  return btoa(String.fromCharCode(...data))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function getAccessToken(): Promise<string> {
  if (!FCM_SA_B64) throw new Error("FIREBASE_SERVICE_ACCOUNT_B64 not set");
  const sa = JSON.parse(atob(FCM_SA_B64));
  const now = Math.floor(Date.now() / 1000);
  const enc = new TextEncoder();
  const header = b64url(enc.encode(JSON.stringify({ alg: "RS256", typ: "JWT" })));
  const payload = b64url(enc.encode(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: sa.token_uri ?? "https://oauth2.googleapis.com/token",
    iat: now, exp: now + 3600,
  })));
  const unsigned = `${header}.${payload}`;
  const pemBody = sa.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\n/g, "");
  const binaryKey = Uint8Array.from(atob(pemBody), (c: string) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", binaryKey,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = b64url(new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(unsigned))));
  const jwt = `${unsigned}.${sig}`;
  const tr = await fetch(sa.token_uri ?? "https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });
  const tj = await tr.json();
  if (!tj.access_token) throw new Error("OAuth: " + JSON.stringify(tj));
  return tj.access_token as string;
}

async function sendFcm(
  accessToken: string, projectId: string, fcmToken: string,
  title: string, body: string, data: Record<string, string>,
): Promise<boolean> {
  try {
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token: fcmToken,
          notification: { title, body },
          data,
          android: {
            priority: "high",
            notification: {
              channel_id: "food_driver_notifications_v3",
              sound: "order_alert",
              icon: "ic_stat_notification",
            },
          },
        },
      }),
    });
    return r.ok;
  } catch {
    return false;
  }
}

// ── app_config helpers ──────────────────────────────────────────────────────
async function cfg(key: string): Promise<string | null> {
  const { data } = await admin.from("app_config").select("value").eq("key", key).maybeSingle();
  if (!data) return null;
  return String((data as { value: unknown }).value ?? "").trim().replace(/^"|"$/g, "");
}

// ── Promo resolution ────────────────────────────────────────────────────────
interface Promo {
  code: string;
  discount_type: string;
  discount_value: number;
  min_order_amount: number | null;
  applies_to: string | null;
}

// Pick the promo to advertise: a pinned code if valid, else the newest active,
// public, non-expired, not-used-up code. Returns null when none qualifies —
// in which case we DON'T send (never invent a code).
async function resolvePromo(pinned: string | null): Promise<Promo | null> {
  const base = "code,discount_type,discount_value,min_order_amount,applies_to,is_active,is_mock_data,target_user_id,restaurant_id,valid_from,valid_until,expires_at,usage_limit,usage_count";
  const nowIso = new Date().toISOString();

  const isLive = (r: Record<string, unknown>): boolean => {
    if (r.is_active === false) return false;
    if (r.is_mock_data === true) return false;
    if (r.target_user_id) return false;      // personal code
    if (r.restaurant_id) return false;       // restaurant-specific
    const vf = r.valid_from as string | null;
    if (vf && vf > nowIso) return false;     // not yet valid
    const exp = (r.expires_at ?? r.valid_until) as string | null;
    if (exp && exp <= nowIso) return false;  // expired
    const lim = r.usage_limit as number | null;
    const used = (r.usage_count as number | null) ?? 0;
    if (lim != null && used >= lim) return false; // used up
    return true;
  };
  const shape = (r: Record<string, unknown>): Promo => ({
    code: String(r.code),
    discount_type: String(r.discount_type ?? "percentage"),
    discount_value: Number(r.discount_value ?? 0),
    min_order_amount: r.min_order_amount == null ? null : Number(r.min_order_amount),
    applies_to: (r.applies_to as string | null) ?? null,
  });

  if (pinned) {
    const { data } = await admin.from("promo_codes").select(base).eq("code", pinned).maybeSingle();
    if (data && isLive(data as Record<string, unknown>)) return shape(data as Record<string, unknown>);
    // Pinned code no longer valid → fall through to auto-pick.
  }

  const { data } = await admin
    .from("promo_codes").select(base)
    .eq("is_active", true)
    .order("created_at", { ascending: false })
    .limit(50);
  const live = (data ?? []).map((r) => r as Record<string, unknown>).filter(isLive);
  return live.length > 0 ? shape(live[0]) : null;
}

const CUR = "JMD";
function money(n: number): string {
  return `$${Math.round(n).toLocaleString("en-US")}`;
}
// "50% off delivery" / "$500 off" — a human phrase for the discount.
function discountPhrase(p: Promo): string {
  const scope = p.applies_to === "delivery_fee" ? " off delivery" : " off";
  if (p.discount_type === "fixed") return `${money(p.discount_value)}${scope}`;
  return `${p.discount_value}%${scope}`;
}

// ── Recipient resolution ────────────────────────────────────────────────────
async function recipients(target: string): Promise<string[]> {
  // Default: only customers who actually have something sitting in their cart.
  // The app deletes the customer_carts row when the cart is emptied, so a row
  // here means a real, non-empty cart. Carts older than the max-age cutoff are
  // treated as abandoned and skipped so we don't nudge the same stale cart
  // forever.
  if (target === "carts" || !target) {
    const maxAgeDays = Number((await cfg("daily_cart_nudge_cart_max_age_days")) ?? "14");
    const cutoff = new Date(Date.now() - (maxAgeDays > 0 ? maxAgeDays : 14) * 864e5).toISOString();
    const { data } = await admin
      .from("customer_carts")
      .select("user_id,item_count,updated_at")
      .gt("item_count", 0)
      .gte("updated_at", cutoff);
    return Array.from(
      new Set((data ?? []).map((c: { user_id: string }) => c.user_id)),
    ).filter(Boolean);
  }
  if (target === "active") {
    const since = new Date(Date.now() - 30 * 864e5).toISOString();
    const { data } = await admin.from("orders").select("user_id").gte("created_at", since);
    return Array.from(new Set((data ?? []).map((o: { user_id: string }) => o.user_id))).filter(Boolean);
  }
  if (target === "inactive") {
    const since = new Date(Date.now() - 30 * 864e5).toISOString();
    const [{ data: allUsers }, { data: recent }] = await Promise.all([
      admin.from("users").select("id").in("role", ["customer", "user"]),
      admin.from("orders").select("user_id").gte("created_at", since),
    ]);
    const recentSet = new Set((recent ?? []).map((o: { user_id: string }) => o.user_id));
    return (allUsers ?? []).map((u: { id: string }) => u.id).filter((id: string) => !recentSet.has(id));
  }
  const { data } = await admin.from("users").select("id").in("role", ["customer", "user"]);
  return (data ?? []).map((u: { id: string }) => u.id);
}

// ── Saved-cart personalization ──────────────────────────────────────────────
// What a customer is holding in their cart, mirrored to customer_carts by the
// app. We headline the single most valuable line (price × qty) — the customer's
// "big deal" — and note if there's more, so the push names what's waiting.
interface CartHeadline {
  item: string;   // headline item name
  more: number;   // count of OTHER distinct items in the cart
  type: string;   // 'food' | 'grocery'
}

// Returns user_id -> headline for every customer with a non-empty saved cart.
// A user with both a food and grocery cart gets the one with the pricier line.
async function cartHeadlines(): Promise<Map<string, CartHeadline>> {
  const out = new Map<string, CartHeadline>();
  const best = new Map<string, number>(); // user_id -> headline line value
  const { data } = await admin
    .from("customer_carts")
    .select("user_id,cart_type,items");
  for (const row of data ?? []) {
    const r = row as { user_id: string; cart_type: string; items: unknown };
    const items = Array.isArray(r.items) ? (r.items as Record<string, unknown>[]) : [];
    if (items.length === 0) continue;
    let topName = "";
    let topVal = -1;
    for (const line of items) {
      const mi = (line.menuItem ?? {}) as Record<string, unknown>;
      const name = String(mi.name ?? "").trim();
      if (!name) continue;
      const price = Number(mi.price ?? 0);
      const qty = Number(line.quantity ?? 1);
      const val = price * (qty > 0 ? qty : 1);
      if (val > topVal) { topVal = val; topName = name; }
    }
    if (!topName) continue;
    const distinct = new Set(
      items.map((l) => String(((l.menuItem ?? {}) as Record<string, unknown>).name ?? "")),
    ).size;
    const prev = best.get(r.user_id) ?? -1;
    if (topVal > prev) {
      best.set(r.user_id, topVal);
      out.set(r.user_id, { item: topName, more: Math.max(0, distinct - 1), type: r.cart_type });
    }
  }
  return out;
}

// A push that names the item waiting in the cart. `promoTail` carries the code +
// discount so the personal line still advertises the live promo.
function personalBody(h: CartHeadline, promoTail: string): string {
  const more = h.more === 1 ? " and 1 more item" : h.more > 1 ? ` and ${h.more} more items` : "";
  return `Your ${h.item}${more} is still in your cart 😋 ${promoTail}`;
}

// Authorize the caller: either the pg_cron schedule (matching x-cron-key secret
// held in app_config) or a signed-in admin. verify_jwt is off (the cron can't
// present an admin JWT), so WITHOUT this check anyone with the public anon key
// could trigger a blast — this is the real gate.
async function authorized(req: Request): Promise<boolean> {
  const cronKey = req.headers.get("x-cron-key");
  if (cronKey) {
    const expected = await cfg("cart_nudge_cron_key");
    if (expected && cronKey === expected) return true;
  }
  const bearer = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!bearer) return false;
  // Service-role key → allow (internal/admin tooling).
  if (serviceRoleKey && bearer === serviceRoleKey) return true;
  try {
    const { data } = await admin.auth.getUser(bearer);
    const uid = data?.user?.id;
    if (!uid) return false;
    const { data: u } = await admin.from("users").select("role").eq("id", uid).maybeSingle();
    return (u as { role?: string } | null)?.role === "admin";
  } catch {
    return false;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  if (!(await authorized(req))) {
    return json({ error: "Not authorized" }, 403);
  }

  // A dry run resolves the promo + audience and returns the exact push it WOULD
  // send, without sending anything. Lets you preview before going live.
  let dryRun = false;
  try {
    const b = await req.json();
    dryRun = b && (b.dry_run === true || b.dry_run === "true");
  } catch {
    // no/invalid body → live run
  }

  try {
    const enabled = (await cfg("daily_cart_nudge_enabled")) ?? "true";
    if (enabled === "false" || enabled === "0") {
      return json({ skipped: "disabled" });
    }

    const pinned = await cfg("daily_cart_nudge_promo_code");
    const promo = await resolvePromo(pinned && pinned.length > 0 ? pinned : null);
    if (!promo) return json({ skipped: "no_active_public_promo" });

    const minPart = promo.min_order_amount && promo.min_order_amount > 0
      ? ` (min ${money(promo.min_order_amount)} ${CUR})`
      : "";
    const title = "Hungry? Your cart has the answer! 🍕";
    const d = discountPhrase(promo);
    const c = promo.code;
    // A rotating set of bodies so the daily nudge doesn't read the same every
    // day. One is picked by the day of the year.
    const bodies = [
      `Still deciding? Your picks are waiting — use code ${c} for ${d}${minPart} and check out before they cool off. 🍴`,
      `Hungry yet? Finish your HotBite order and take ${d} with code ${c}${minPart}. Pick up right where you left off. 🛵`,
      `Your cravings are calling 📞 Tap in, drop code ${c} for ${d}${minPart}, and we'll bring it to you.`,
      `Don't let it get away — your cart's holding ${d} for you with code ${c}${minPart}. Finish up and treat yourself. ✨`,
      `Good food shouldn't wait. Code ${c} gets you ${d}${minPart} on your HotBite order — ready when you are. 😋`,
      `Make today delicious. Check out now with code ${c} for ${d}${minPart} and skip the "what's for dinner?" stress. 🍽️`,
      `That order isn't going to place itself! Use ${c} for ${d}${minPart} and we'll handle the rest. 🚀`,
    ];
    const dayOfYear = Math.floor(
      (Date.now() - Date.UTC(new Date().getUTCFullYear(), 0, 0)) / 864e5,
    );
    const genericMessage = bodies[dayOfYear % bodies.length];
    // Tail re-used by the personalized bodies so they still carry the promo.
    const promoTail = `Check out now with code ${c} for ${d}${minPart} — we'll bring it to you. 🛵`;

    const target = (await cfg("daily_cart_nudge_target")) || "carts";
    const ids = await recipients(target);

    // Per-user cart headlines → customers with something waiting get a push that
    // names THEIR item; everyone else gets the generic rotating nudge.
    const headlines = await cartHeadlines();

    // Build the message each recipient should receive.
    const bodyFor = (uid: string): string => {
      const h = headlines.get(uid);
      return h ? personalBody(h, promoTail) : genericMessage;
    };

    if (dryRun) {
      // Prove the whole chain short of actually sending: FCM auth + token count.
      let fcmAuth = "ok";
      try {
        await getAccessToken();
      } catch (e) {
        fcmAuth = `FAILED: ${String(e)}`;
      }
      let tokenCount = 0;
      let personalized = 0;
      let samplePersonal = "";
      for (let i = 0; i < ids.length; i += 500) {
        const slice = ids.slice(i, i + 500);
        const { data } = await admin.from("users").select("id,fcm_token").in("id", slice);
        for (const r of data ?? []) {
          const row = r as { id: string; fcm_token?: string | null };
          if (!row.fcm_token) continue;
          tokenCount++;
          const h = headlines.get(row.id);
          if (h) {
            personalized++;
            if (!samplePersonal) samplePersonal = personalBody(h, promoTail);
          }
        }
      }
      return json({
        dry_run: true, title, generic_message: genericMessage,
        sample_personalized: samplePersonal || null,
        promo_code: promo.code, target,
        recipients: ids.length, tokens: tokenCount,
        personalized_tokens: personalized, fcm_auth: fcmAuth, would_send: true,
      });
    }

    if (ids.length === 0) return json({ recipients: 0, push_sent: 0, promo_code: promo.code });

    // Pull (token, message) per recipient in chunks. One send per token with that
    // user's own body — dedupe by token so a shared device isn't pushed twice.
    const perToken = new Map<string, string>(); // token -> body
    for (let i = 0; i < ids.length; i += 500) {
      const slice = ids.slice(i, i + 500);
      const { data } = await admin.from("users").select("id,fcm_token").in("id", slice);
      for (const r of data ?? []) {
        const row = r as { id: string; fcm_token?: string | null };
        if (row.fcm_token && !perToken.has(row.fcm_token)) {
          perToken.set(row.fcm_token, bodyFor(row.id));
        }
      }
    }
    if (perToken.size === 0) return json({ recipients: ids.length, push_sent: 0, promo_code: promo.code });

    const accessToken = await getAccessToken();
    const projectId = JSON.parse(atob(FCM_SA_B64)).project_id;
    const data: Record<string, string> = { type: "cart_nudge", promo_code: promo.code };

    const entries = Array.from(perToken.entries());
    let pushSent = 0;
    let personalizedSent = 0;
    // Send in small concurrent batches to stay well under rate limits.
    for (let i = 0; i < entries.length; i += 100) {
      const batch = entries.slice(i, i + 100);
      const results = await Promise.all(
        batch.map(([tok, body]) => sendFcm(accessToken, projectId, tok, title, body, data)),
      );
      results.forEach((ok, j) => {
        if (ok) {
          pushSent++;
          if (batch[j][1] !== genericMessage) personalizedSent++;
        }
      });
    }

    return json({
      recipients: ids.length,
      tokens: entries.length,
      push_sent: pushSent,
      personalized_sent: personalizedSent,
      promo_code: promo.code,
      target,
    });
  } catch (e) {
    return json({ error: `daily-cart-nudge failed: ${String(e)}` }, 500);
  }
});
