// menu-image-finder — AI Menu Photo Finder (HotBite, admin-only)
// ---------------------------------------------------------------------------
// Scans menu items (the table is confusingly named `menus`) that have NO image
// and, for each one, finds a clean food photo on the web via SerpAPI's Google
// Images engine, re-hosts it in our own public `menu-images` bucket (so we never
// hot-link a third-party URL that can rot), and records a PENDING suggestion in
// `menu_image_suggestions` for an admin to approve. With { autoApply: true } the
// best match is written straight onto the live item.
//
// Why re-host + review instead of blind auto-apply: a wrong dish photo looks
// WORSE than none, and hot-linked URLs break. The admin screen is the control
// surface; this function only proposes (unless autoApply is set).
//
// Request (POST, admin JWT):
//   { restaurantId?: string,   // limit to one restaurant
//     limit?: number,          // max items to process this run (default 20, max 60)
//     autoApply?: boolean,     // write winner onto menus.image_url directly
//     force?: boolean }        // also (re)search items that already have a pending suggestion
//
// Response: { scanned, found, applied, pending, failed, results: [...] }
//
// Deploy: supabase functions deploy menu-image-finder --no-verify-jwt
// Secrets used: SERPAPI_KEY, SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY

// deno-lint-ignore-file
declare const Deno: { env: { get(key: string): string | undefined } };

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const SERPAPI_KEY = Deno.env.get("SERPAPI_KEY") ?? "";
const BUCKET = "menu-images";

const admin = createClient(SUPABASE_URL, SERVICE_ROLE);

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

// Admin only — this spends the search quota and writes to the catalogue.
// The daily cron calls with the service-role key (no user JWT), so that is
// accepted too.
async function requireAdmin(request: Request): Promise<Response | null> {
  const authHeader = request.headers.get("Authorization") ?? "";
  const token = authHeader.toLowerCase().startsWith("bearer ") ? authHeader.slice(7) : "";
  if (!token) return json({ error: "Unauthorized" }, 401);
  if (SERVICE_ROLE && token === SERVICE_ROLE) return null; // trusted server/cron caller
  const { data: authUser, error } = await admin.auth.getUser(token);
  if (error || !authUser?.user) return json({ error: "Unauthorized" }, 401);
  const { data: userRow } = await admin
    .from("users").select("role").eq("id", authUser.user.id).maybeSingle();
  if (userRow?.role !== "admin") return json({ error: "Forbidden" }, 403);
  return null;
}

interface MenuItemRow {
  id: string;
  restaurant_id: string;
  name: string;
  description: string | null;
}

interface SerpImage {
  title?: string;
  source?: string;
  thumbnail?: string;
  original?: string;
  original_width?: number;
  original_height?: number;
}

// Pick the best candidate: real http(s) original, reasonable size, not a tiny
// icon, prefer landscape-ish food photos. Returns null if nothing usable.
function pickBest(images: SerpImage[]): SerpImage | null {
  const usable = images.filter(
    (r) =>
      typeof r.original === "string" &&
      r.original.startsWith("http") &&
      (r.original_width ?? 0) >= 300 &&
      (r.original_height ?? 0) >= 300,
  );
  if (usable.length === 0) {
    // fall back to any http original even without dimensions
    return images.find((r) => typeof r.original === "string" && r.original.startsWith("http")) ?? null;
  }
  // Score: bigger is better, mild penalty for extreme aspect ratios.
  usable.sort((a, b) => scoreImg(b) - scoreImg(a));
  return usable[0];
}

function scoreImg(r: SerpImage): number {
  const w = r.original_width ?? 400;
  const h = r.original_height ?? 400;
  const area = Math.min(w * h, 4_000_000); // cap so one giant image doesn't dominate
  const ratio = w / h;
  const ratioPenalty = ratio > 2.2 || ratio < 0.55 ? 0.5 : 1;
  return area * ratioPenalty;
}

function domainOf(url: string | undefined): string {
  if (!url) return "";
  try {
    return new URL(url).hostname.replace(/^www\./, "");
  } catch {
    return "";
  }
}

function extFromContentType(ct: string | null): string {
  if (!ct) return "jpg";
  if (ct.includes("png")) return "png";
  if (ct.includes("webp")) return "webp";
  if (ct.includes("gif")) return "gif";
  return "jpg";
}

async function searchImages(query: string): Promise<SerpImage[]> {
  const url = new URL("https://serpapi.com/search.json");
  url.searchParams.set("engine", "google_images");
  url.searchParams.set("q", query);
  url.searchParams.set("hl", "en");
  url.searchParams.set("safe", "active");
  url.searchParams.set("api_key", SERPAPI_KEY);
  const res = await fetch(url.toString());
  if (!res.ok) throw new Error(`SerpAPI ${res.status}`);
  const data = await res.json();
  if (data.error) throw new Error(`SerpAPI: ${data.error}`);
  return Array.isArray(data.images_results) ? data.images_results : [];
}

// Download the chosen photo and store it in our bucket. Returns the public URL
// + storage path, or null on any failure (bad bytes, too big, upload error).
async function rehost(
  originalUrl: string,
  itemId: string,
): Promise<{ publicUrl: string; path: string } | null> {
  try {
    const res = await fetch(originalUrl, {
      headers: { "User-Agent": "Mozilla/5.0 (HotBite menu image fetcher)" },
      redirect: "follow",
    });
    if (!res.ok) return null;
    const ct = res.headers.get("content-type") ?? "";
    if (!ct.startsWith("image/")) return null;
    const buf = new Uint8Array(await res.arrayBuffer());
    if (buf.byteLength < 2_000 || buf.byteLength > 8_000_000) return null; // too tiny / too big
    const ext = extFromContentType(ct);
    const path = `items/${itemId}-${Date.now()}.${ext}`;
    const { error } = await admin.storage.from(BUCKET).upload(path, buf, {
      contentType: ct,
      upsert: false, // upsert:true hits an unfixable RLS 403 in this project
    });
    if (error) return null;
    const { data } = admin.storage.from(BUCKET).getPublicUrl(path);
    return { publicUrl: data.publicUrl, path };
  } catch {
    return null;
  }
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!SERPAPI_KEY) return json({ error: "Web image search is not configured (SERPAPI_KEY)" }, 503);

  const denied = await requireAdmin(request);
  if (denied) return denied;

  let body: Record<string, unknown> = {};
  try {
    body = await request.json();
  } catch {
    body = {};
  }
  const restaurantId = (body.restaurantId as string | undefined) ?? null;
  const limit = Math.min(Math.max(Number(body.limit ?? 20), 1), 60);
  const autoApply = body.autoApply === true;
  const force = body.force === true;

  // Approved restaurant names (for building the search query + skipping removed ones).
  const { data: restaurants } = await admin
    .from("restaurants").select("id, name").eq("status", "approved");
  const restaurantNames = new Map<string, string>(
    (restaurants ?? []).map((r: { id: string; name: string }) => [r.id, r.name]),
  );

  // Items with no image.
  let q = admin
    .from("menus")
    .select("id, restaurant_id, name, description")
    .or("image_url.is.null,image_url.eq.")
    .or("is_mock_data.is.null,is_mock_data.eq.false");
  if (restaurantId) q = q.eq("restaurant_id", restaurantId);
  const { data: itemsRaw, error: itemsErr } = await q.limit(300);
  if (itemsErr) return json({ error: itemsErr.message }, 500);

  let items = ((itemsRaw ?? []) as MenuItemRow[]).filter((i) =>
    restaurantNames.has(i.restaurant_id)
  );

  // Skip items that already have a pending suggestion unless force.
  if (!force && items.length > 0) {
    const ids = items.map((i) => i.id);
    const { data: existing } = await admin
      .from("menu_image_suggestions")
      .select("menu_item_id")
      .eq("status", "pending")
      .in("menu_item_id", ids);
    const skip = new Set((existing ?? []).map((r: { menu_item_id: string }) => r.menu_item_id));
    items = items.filter((i) => !skip.has(i.id));
  }

  items = items.slice(0, limit);

  const results: Array<Record<string, unknown>> = [];
  let found = 0, applied = 0, pending = 0, failed = 0;

  for (const item of items) {
    const restName = restaurantNames.get(item.restaurant_id) ?? "";
    const query = `${item.name} ${restName} food dish`.trim();
    try {
      const images = await searchImages(query);
      const best = pickBest(images);
      if (!best?.original) {
        failed++;
        results.push({ itemId: item.id, name: item.name, status: "no_result" });
        continue;
      }
      const hosted = await rehost(best.original, item.id);
      if (!hosted) {
        failed++;
        results.push({ itemId: item.id, name: item.name, status: "download_failed" });
        continue;
      }
      found++;

      const w = best.original_width ?? null;
      const h = best.original_height ?? null;
      const confidence = Math.min(1, scoreImg(best) / 2_000_000);

      if (autoApply) {
        await admin.from("menus").update({ image_url: hosted.publicUrl }).eq("id", item.id);
        await admin.from("menu_image_suggestions").insert({
          menu_item_id: item.id,
          restaurant_id: item.restaurant_id,
          item_name: item.name,
          source: "web_search",
          source_url: best.original,
          source_domain: domainOf(best.source) || domainOf(best.original),
          storage_path: hosted.path,
          image_url: hosted.publicUrl,
          width: w,
          height: h,
          confidence,
          status: "applied",
          reviewed_at: new Date().toISOString(),
        });
        applied++;
        results.push({ itemId: item.id, name: item.name, status: "applied", imageUrl: hosted.publicUrl });
      } else {
        // Replace any stale pending row for this item (unique partial index).
        await admin.from("menu_image_suggestions")
          .delete().eq("menu_item_id", item.id).eq("status", "pending");
        const { error: insErr } = await admin.from("menu_image_suggestions").insert({
          menu_item_id: item.id,
          restaurant_id: item.restaurant_id,
          item_name: item.name,
          source: "web_search",
          source_url: best.original,
          source_domain: domainOf(best.source) || domainOf(best.original),
          storage_path: hosted.path,
          image_url: hosted.publicUrl,
          width: w,
          height: h,
          confidence,
          status: "pending",
        });
        if (insErr) {
          failed++;
          results.push({ itemId: item.id, name: item.name, status: "save_failed", error: insErr.message });
          continue;
        }
        pending++;
        results.push({ itemId: item.id, name: item.name, status: "pending", imageUrl: hosted.publicUrl });
      }
    } catch (e) {
      failed++;
      const msg = e instanceof Error ? e.message : String(e);
      results.push({ itemId: item.id, name: item.name, status: "error", error: msg });
    }
  }

  return json({
    scanned: items.length,
    found,
    applied,
    pending,
    failed,
    autoApply,
    results,
  });
});
