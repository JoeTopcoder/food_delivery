// Admin Lookup Edge Function
// Handles card, order, and customer lookups that require service_role access
// SECURITY: service_role key stays server-side, never exposed in client code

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
const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const supabaseServiceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function sanitize(q: string): string {
  return q.replace(/[%_\\]/g, "");
}

// ---------------------------------------------------------------------------
// Host metrics via Supabase's privileged Prometheus endpoint.
// ---------------------------------------------------------------------------
const METRICS_URL = `${supabaseUrl}/customer/v1/privileged/metrics`;

// Minimal Prometheus text parser → map of "name{sortedlabels}" sample values,
// plus a by-name accumulator for summing across label sets.
function parseProm(text: string): Array<{ name: string; labels: Record<string, string>; value: number }> {
  const out: Array<{ name: string; labels: Record<string, string>; value: number }> = [];
  for (const raw of text.split("\n")) {
    const line = raw.trim();
    if (!line || line.startsWith("#")) continue;
    // name{labels} value   OR   name value
    const m = line.match(/^([a-zA-Z_:][a-zA-Z0-9_:]*)(\{[^}]*\})?\s+([-+0-9.eExXnafiNA]+)$/);
    if (!m) continue;
    const name = m[1];
    const value = Number(m[3]);
    if (!isFinite(value)) continue;
    const labels: Record<string, string> = {};
    if (m[2]) {
      for (const pair of m[2].slice(1, -1).split(",")) {
        const i = pair.indexOf("=");
        if (i < 0) continue;
        const k = pair.slice(0, i).trim();
        const v = pair.slice(i + 1).trim().replace(/^"|"$/g, "");
        if (k) labels[k] = v;
      }
    }
    out.push({ name, labels, value });
  }
  return out;
}

async function scrape(): Promise<Array<{ name: string; labels: Record<string, string>; value: number }>> {
  const auth = "Basic " + btoa(`service_role:${supabaseServiceRoleKey}`);
  const res = await fetch(METRICS_URL, { headers: { Authorization: auth } });
  if (!res.ok) {
    throw new Error(`metrics endpoint ${res.status}`);
  }
  return parseProm(await res.text());
}

function sumBy(
  samples: Array<{ name: string; labels: Record<string, string>; value: number }>,
  name: string,
  where?: (l: Record<string, string>) => boolean,
): number {
  let s = 0;
  for (const x of samples) {
    if (x.name === name && (!where || where(x.labels))) s += x.value;
  }
  return s;
}

function round1(n: number): number {
  return Math.round(n * 10) / 10;
}

async function hostMetrics(): Promise<Record<string, unknown>> {
  try {
    const s2 = await scrape();

    // CPU: the metrics endpoint serves cached scrape values, so counter deltas
    // across two close reads are usually zero. Use the 1-minute load average
    // divided by the core count instead — a real instantaneous saturation
    // signal (this is what a "98% / High CPU" reading reflects).
    const ncpu = Math.max(
      1,
      new Set(s2.filter((x) => x.name === "node_cpu_seconds_total")
        .map((x) => x.labels.cpu)).size,
    );
    const load1 = sumBy(s2, "node_load1");
    let cpuPct: number | null = null;
    if (load1 > 0 || sumBy(s2, "node_cpu_online") > 0) {
      cpuPct = round1(Math.max(0, Math.min(100, (load1 / ncpu) * 100)));
    }

    // Memory: match Supabase's "Memory usage" — `free`-style used, i.e.
    // Total - Free - Buffers - Cached - SReclaimable (reclaimable cache is NOT
    // counted as used). Using (1 - MemAvailable/Total) overstates it ~6 points.
    const memTotal = sumBy(s2, "node_memory_MemTotal_bytes");
    const memFree = sumBy(s2, "node_memory_MemFree_bytes");
    const memBuffers = sumBy(s2, "node_memory_Buffers_bytes");
    const memCached = sumBy(s2, "node_memory_Cached_bytes");
    const memSReclaim = sumBy(s2, "node_memory_SReclaimable_bytes");
    let memPct: number | null = null;
    if (memTotal > 0) {
      const used = memTotal - memFree - memBuffers - memCached - memSReclaim;
      memPct = round1(Math.max(0, Math.min(100, (used / memTotal) * 100)));
    }

    // Disk: use the Postgres DATA volume (mountpoint "/data"), NOT the OS root
    // "/" (which is ~80% full with the OS image). This matches the Supabase
    // dashboard's Disk gauge. used% = (size - avail) / size.
    const dataFs = s2.filter((x) =>
      x.name === "node_filesystem_size_bytes" && x.labels.mountpoint === "/data");
    // Fallback: largest non-root real filesystem.
    const fsPool = dataFs.length ? dataFs : s2.filter((x) =>
      x.name === "node_filesystem_size_bytes" &&
      x.labels.mountpoint !== "/" &&
      x.labels.fstype !== "tmpfs" && x.labels.fstype !== "overlay" &&
      x.labels.fstype !== "ramfs" && (x.labels.device ?? "").startsWith("/"));
    let diskPct: number | null = null;
    let diskTotalBytes = 0;
    if (fsPool.length) {
      fsPool.sort((a, b) => b.value - a.value);
      const target = fsPool[0];
      diskTotalBytes = target.value;
      const avail = s2.find((x) =>
        x.name === "node_filesystem_avail_bytes" &&
        x.labels.mountpoint === target.labels.mountpoint &&
        x.labels.device === target.labels.device)?.value ?? 0;
      if (target.value > 0) {
        diskPct = round1(Math.max(0, Math.min(100, ((target.value - avail) / target.value) * 100)));
      }
    }

    return {
      available: cpuPct !== null || memPct !== null || diskPct !== null,
      cpu_pct: cpuPct,
      cpu_cores: ncpu,
      load1: round1(load1),
      memory_pct: memPct,
      memory_total_bytes: memTotal || null,
      disk_pct: diskPct,
      disk_total_bytes: diskTotalBytes || null,
    };
  } catch (e) {
    return { available: false, error: (e as Error).message ?? "metrics unavailable" };
  }
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    // 1. Verify calling user is admin
    const authHeader = request.headers.get("Authorization") ?? "";
    const anonClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const {
      data: { user: caller },
      error: authError,
    } = await anonClient.auth.getUser();

    if (authError || !caller) {
      return json({ error: "Unauthorized" }, 401);
    }

    const adminClient = createClient(supabaseUrl, supabaseServiceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const { data: callerProfile } = await adminClient
      .from("users")
      .select("role")
      .eq("id", caller.id)
      .single();

    if (!callerProfile || callerProfile.role !== "admin") {
      return json({ error: "Forbidden — admin only" }, 403);
    }

    // 2. Parse request
    const body = await request.json();
    const { action, query } = body;

    // ---- Host metrics (super-admin only): CPU / RAM / disk from Supabase's
    // privileged Prometheus endpoint. Postgres can't read host metrics, so this
    // is the only in-app source. No `query` needed.
    if (action === "host_metrics") {
      const { data: su } = await adminClient
        .from("users")
        .select("is_super_admin")
        .eq("id", caller.id)
        .maybeSingle();
      if (!su?.is_super_admin) {
        return json({ error: "Forbidden — super-admin only" }, 403);
      }
      return json(await hostMetrics());
    }

    if (!action || !query) {
      return json({ error: "Missing action or query" }, 400);
    }

    const sanitized = sanitize(query).trim();
    if (!sanitized) {
      return json({ error: "Empty query" }, 400);
    }

    // 3. Route by action
    if (action === "card") {
      const digits = sanitized.replace(/\D/g, "");
      if (!digits) return json([]);

      const cards = await adminClient
        .from("saved_cards")
        .select(
          "id, user_id, card_brand, last_four, cardholder_name, email, phone, is_default, created_at"
        )
        .eq("last_four", digits);

      if (!cards.data?.length) return json([]);

      const results = [];
      for (const card of cards.data) {
        const userId = card.user_id;
        const { data: user } = await adminClient
          .from("users")
          .select("id, name, email, phone, role, is_active, created_at")
          .eq("id", userId)
          .maybeSingle();

        const { data: orders } = await adminClient
          .from("orders")
          .select(
            "id, total_amount, status, payment_method, payment_status, ordered_at"
          )
          .eq("user_id", userId)
          .order("ordered_at", { ascending: false })
          .limit(5);

        results.push({ card, customer: user, recent_orders: orders ?? [] });
      }
      return json(results);
    }

    if (action === "order") {
      let order = null;
      const { data: exact } = await adminClient
        .from("orders")
        .select()
        .eq("id", sanitized)
        .maybeSingle();

      if (exact) {
        order = exact;
      } else {
        const { data: partial } = await adminClient
          .from("orders")
          .select()
          .ilike("id", `${sanitized}%`)
          .limit(1);
        if (partial?.length) order = partial[0];
      }

      if (!order) return json(null);

      const userId = order.user_id;
      let customer = null;
      if (userId) {
        const { data } = await adminClient
          .from("users")
          .select("id, name, email, phone, role, is_active")
          .eq("id", userId)
          .maybeSingle();
        customer = data;
      }

      const { data: payment } = await adminClient
        .from("payments")
        .select()
        .eq("order_id", order.id)
        .maybeSingle();

      const restaurantId = order.restaurant_id;
      let restaurant = null;
      if (restaurantId) {
        const { data } = await adminClient
          .from("restaurants")
          .select("id, name, phone, address")
          .eq("id", restaurantId)
          .maybeSingle();
        restaurant = data;
      }

      const driverId = order.driver_id;
      let driver = null;
      if (driverId) {
        const { data } = await adminClient
          .from("drivers")
          .select("id, user_id, vehicle_type, vehicle_number, rating")
          .eq("id", driverId)
          .maybeSingle();
        driver = data;
      }

      return json({ order, customer, payment, restaurant, driver });
    }

    if (action === "customer") {
      const { data: users } = await adminClient
        .from("users")
        .select("id, name, email, phone, role, is_active, created_at")
        .or(
          `email.ilike.%${sanitized}%,phone.ilike.%${sanitized}%,name.ilike.%${sanitized}%`
        )
        .limit(5);

      if (!users?.length) return json(null);

      const user = users[0];
      const userId = user.id;

      const { data: orders } = await adminClient
        .from("orders")
        .select(
          "id, total_amount, status, payment_method, payment_status, ordered_at, delivery_address"
        )
        .eq("user_id", userId)
        .order("ordered_at", { ascending: false })
        .limit(20);

      let cards: unknown[] = [];
      try {
        const { data } = await adminClient
          .from("saved_cards")
          .select(
            "id, card_brand, last_four, cardholder_name, is_default, created_at"
          )
          .eq("user_id", userId);
        cards = data ?? [];
      } catch (_) {
        // saved_cards may not exist
      }

      let wallet = null;
      try {
        const { data } = await adminClient
          .from("wallets")
          .select("balance, cashback_balance")
          .eq("user_id", userId)
          .maybeSingle();
        wallet = data;
      } catch (_) {
        // wallet may not exist
      }

      return json({
        customer: user,
        all_matches: users,
        orders: orders ?? [],
        saved_cards: cards,
        wallet,
      });
    }

    return json({ error: `Unknown action: ${action}` }, 400);
  } catch (e) {
    console.error("admin-lookup error:", e);
    return json({ error: (e as Error).message ?? "Internal error" }, 500);
  }
});
