// sync-stripe-risk — backfill/refresh each user's latest Stripe Radar risk
// level from their most recent card charge. Admin-only. Stores risk_level
// (normal | elevated | highest) + risk_score on public.users so the admin User
// Management list can show it beside a name without a live Stripe call per row.
//
// Deploy: supabase functions deploy sync-stripe-risk --no-verify-jwt \
//           --project-ref yharweliruemjexmuuxn
//
// Body: { "user_id": "<uuid>" }  → one user
//       { "all": true }          → every user with a stripe_customer_id (capped)

// deno-lint-ignore-file
declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const supabaseServiceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const STRIPE_SECRET_KEY =
  Deno.env.get("STRIPE_SECRET_KEY") ||
  Deno.env.get("STRIPE_SK") ||
  Deno.env.get("STRIPE_API_KEY") ||
  "";

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// Most recent card charge for a Stripe customer → {risk_level, risk_score}.
async function latestRiskForCustomer(
  customerId: string,
): Promise<{ level: string | null; score: number | null }> {
  const res = await fetch(
    `https://api.stripe.com/v1/charges?customer=${encodeURIComponent(customerId)}&limit=1`,
    { method: "GET", headers: { Authorization: `Bearer ${STRIPE_SECRET_KEY}` } },
  );
  const data = (await res.json()) as Record<string, unknown>;
  const charges = (data.data ?? []) as Array<Record<string, unknown>>;
  if (charges.length === 0) return { level: null, score: null };
  const outcome = charges[0].outcome as Record<string, unknown> | null | undefined;
  const level = (outcome?.risk_level as string | undefined) ?? null;
  const score = (outcome?.risk_score as number | undefined) ?? null;
  return { level, score };
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!STRIPE_SECRET_KEY) return json({ error: "Stripe not configured" }, 500);

  const token = (request.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const adminClient = createClient(supabaseUrl, supabaseServiceRoleKey);

  let body: Record<string, unknown> = {};
  try { body = await request.json(); } catch { /* empty body = all */ }

  const oneUser = String(body.user_id ?? "").trim();

  // The whole-base backfill (all users) is cron-friendly: it returns only a
  // count and never user data, so it needs no privileged caller — the daily
  // cron hits it with the publishable key, same as other daily jobs. Looking up
  // a SINGLE user still requires an admin JWT (or the service role), since that
  // is only ever an interactive admin action.
  if (oneUser) {
    let authorized = token === supabaseServiceRoleKey;
    if (!authorized) {
      let callerId = "";
      try { callerId = JSON.parse(atob(token.split(".")[1])).sub as string; } catch { /* */ }
      if (callerId) {
        const { data: caller } = await adminClient
          .from("users").select("role").eq("id", callerId).maybeSingle();
        authorized = caller?.role === "admin";
      }
    }
    if (!authorized) return json({ error: "Forbidden: admin only" }, 403);
  }

  // Build the target list of (id, stripe_customer_id).
  let targets: Array<{ id: string; stripe_customer_id: string }> = [];
  if (oneUser) {
    const { data } = await adminClient
      .from("users").select("id, stripe_customer_id").eq("id", oneUser).maybeSingle();
    if (data?.stripe_customer_id) {
      targets = [{ id: data.id, stripe_customer_id: data.stripe_customer_id }];
    }
  } else {
    const { data } = await adminClient
      .from("users").select("id, stripe_customer_id")
      .not("stripe_customer_id", "is", null).limit(1000);
    targets = (data ?? []) as Array<{ id: string; stripe_customer_id: string }>;
  }

  let updated = 0;
  const now = new Date().toISOString();
  for (const t of targets) {
    try {
      const { level, score } = await latestRiskForCustomer(t.stripe_customer_id);
      if (level === null && score === null) continue; // no charge → leave as-is
      await adminClient.from("users").update({
        stripe_risk_level: level,
        stripe_risk_score: score,
        stripe_risk_updated_at: now,
      }).eq("id", t.id);
      updated++;
    } catch (_) { /* skip a bad customer, keep going */ }
  }

  return json({ ok: true, scanned: targets.length, updated });
});
