// cancel-call-notification — Sends a data-only FCM message to dismiss a ringing call
// on the recipient's device. The app handles type=call_cancelled by calling endAllCalls().

// deno-lint-ignore-file
declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};

// @ts-ignore: Deno ESM import
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const supabaseServiceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const admin = createClient(supabaseUrl, supabaseServiceRoleKey);

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// ── Google OAuth2 token generation ──────────────────────────────────────────

function base64UrlEncode(data: Uint8Array): string {
  return btoa(String.fromCharCode(...data))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

async function getAccessToken(serviceAccount: {
  client_email: string;
  private_key: string;
  token_uri: string;
}): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "RS256", typ: "JWT" };
  const payload = {
    iss: serviceAccount.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: serviceAccount.token_uri,
    iat: now,
    exp: now + 3600,
  };

  const enc = new TextEncoder();
  const headerB64 = base64UrlEncode(enc.encode(JSON.stringify(header)));
  const payloadB64 = base64UrlEncode(enc.encode(JSON.stringify(payload)));
  const unsignedJwt = `${headerB64}.${payloadB64}`;

  const pemBody = serviceAccount.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\n/g, "");
  const binaryKey = Uint8Array.from(atob(pemBody), (c) => c.charCodeAt(0));

  const key = await crypto.subtle.importKey(
    "pkcs8",
    binaryKey,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const signature = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(unsignedJwt))
  );
  const jwt = `${unsignedJwt}.${base64UrlEncode(signature)}`;

  const tokenRes = await fetch(serviceAccount.token_uri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });

  if (!tokenRes.ok) {
    const err = await tokenRes.text();
    throw new Error(`Token exchange failed: ${err}`);
  }

  const { access_token } = await tokenRes.json();
  return access_token;
}

function getServiceAccount() {
  const b64 = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_B64");
  if (!b64) throw new Error("FIREBASE_SERVICE_ACCOUNT_B64 not set");
  return JSON.parse(atob(b64));
}

// ── APNs VoIP push (PushKit → CallKit cancel on iOS) ────────────────────────
// A silent content-available FCM cancel is dropped by iOS when the app is
// terminated, so the ring hangs to its ~60s timeout. Sending the cancel as a
// VoIP push wakes the app reliably; the native handler reports the call to
// CallKit (iOS requires this for every VoIP push) and ends it immediately.
// Reuses the same APNs VoIP secrets as send-call-notification.
async function apnsProviderJwt(): Promise<string> {
  const keyId = Deno.env.get("APNS_KEY_ID");
  const teamId = Deno.env.get("APNS_TEAM_ID");
  const p8 = Deno.env.get("APNS_VOIP_KEY");
  if (!keyId || !teamId || !p8) throw new Error("APNS VoIP secrets not set");

  const now = Math.floor(Date.now() / 1000);
  const enc = new TextEncoder();
  const header = base64UrlEncode(enc.encode(JSON.stringify({ alg: "ES256", kid: keyId })));
  const payload = base64UrlEncode(enc.encode(JSON.stringify({ iss: teamId, iat: now })));
  const unsigned = `${header}.${payload}`;

  const pemBody = p8
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const binaryKey = Uint8Array.from(atob(pemBody), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", binaryKey, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, enc.encode(unsigned))
  );
  return `${unsigned}.${base64UrlEncode(sig)}`;
}

async function sendVoipCancel(voipToken: string, callId: string): Promise<Response> {
  const jwt = await apnsProviderJwt();
  const bundle = Deno.env.get("APNS_BUNDLE_ID") ?? "com.sevendash.app";
  const prod = (Deno.env.get("APNS_PRODUCTION") ?? "true") === "true";
  const host = prod ? "api.push.apple.com" : "api.sandbox.push.apple.com";
  return await fetch(`https://${host}/3/device/${voipToken}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${jwt}`,
      "apns-topic": `${bundle}.voip`,
      "apns-push-type": "voip",
      "apns-priority": "10",
      "content-type": "application/json",
    },
    body: JSON.stringify({
      type: "call_cancelled",
      cancel: "true",
      call_id: callId,
      aps: {},
    }),
  });
}

// ── Main handler ────────────────────────────────────────────────────────────

// APNs reasons that mean this VoIP token will never work again (wrong app /
// wrong environment / app removed). Clearing it stops every later call from
// being routed to a dead or foreign device; the app re-saves a fresh token on
// its next launch or login.
const DEAD_VOIP_REASONS = new Set(["BadDeviceToken", "Unregistered", "DeviceTokenNotForTopic"]);

async function clearDeadVoipToken(
  // deno-lint-ignore no-explicit-any
  db: any, userId: string, token: string, status: number, body: string,
): Promise<void> {
  let reason = "";
  try { reason = JSON.parse(body)?.reason ?? ""; } catch { /* non-JSON body */ }
  if (status !== 410 && !DEAD_VOIP_REASONS.has(reason)) return;
  // Only clear if it's still the same token (a fresh one may have been saved).
  await db.from("users").update({ voip_token: null })
    .eq("id", userId).eq("voip_token", token);
  console.warn(`Cleared dead VoIP token for ${userId} (${status} ${reason})`);
}


Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("authorization") ?? "";
    if (!authHeader) {
      return json({ error: "Missing authorization header" }, 401);
    }

    const { recipientUserId, callId } = await req.json();

    if (!recipientUserId || !callId) {
      return json({ error: "recipientUserId and callId are required" }, 400);
    }

    // Fetch recipient FCM + VoIP tokens
    const { data: user, error: userError } = await admin
      .from("users")
      .select("fcm_token, voip_token")
      .eq("id", recipientUserId)
      .maybeSingle();

    if (userError) {
      return json({ error: "User lookup failed" }, 500);
    }

    if (!user?.fcm_token && !user?.voip_token) {
      return json({ error: "Recipient has no push token" }, 404);
    }

    // iOS: cancel over the VoIP channel the ring came in on. The silent FCM
    // content-available below is unreliable on a terminated iPhone, so without
    // this the CallKit UI keeps ringing until its ~60s timeout. The native
    // handler reports the call (iOS requirement) and ends it at once.
    if (user.voip_token) {
      try {
        const voipRes = await sendVoipCancel(user.voip_token as string, callId);
        if (voipRes.ok) {
          console.log(`VoIP cancel sent: callId=${callId} recipient=${recipientUserId}`);
          // Also fire the FCM cancel below (best-effort) so a FOREGROUND iOS app
          // or a second (Android) device still gets endAllCalls; but if there's
          // no FCM token, we're done.
          if (!user.fcm_token) {
            return json({ success: true, via: "voip", status: voipRes.status });
          }
        } else {
          const voipBody = await voipRes.text();
          console.warn(`VoIP cancel failed (${voipRes.status}): ${voipBody} — falling back to FCM`);
          await clearDeadVoipToken(admin, recipientUserId, user.voip_token as string, voipRes.status, voipBody);
        }
      } catch (e) {
        console.warn(`VoIP cancel error (${e instanceof Error ? e.message : e}) — falling back to FCM`);
      }
    }

    if (!user.fcm_token) {
      return json({ error: "VoIP cancel failed and no FCM token to fall back to" }, 502);
    }

    // Send data-only cancellation message (Android killed-app path + iOS foreground)
    const sa = getServiceAccount();
    const accessToken = await getAccessToken(sa);

    const fcmPayload = {
      message: {
        token: user.fcm_token,
        data: {
          type: "call_cancelled",
          call_id: callId,
        },
        android: {
          priority: "high",
        },
        apns: {
          payload: {
            aps: { "content-available": 1 },
          },
          headers: { "apns-priority": "10" },
        },
      },
    };

    const fcmRes = await fetch(
      `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(fcmPayload),
      }
    );

    const fcmResult = await fcmRes.json();
    if (!fcmRes.ok) {
      throw new Error(`FCM send failed: ${JSON.stringify(fcmResult)}`);
    }

    console.log(`Call cancelled: callId=${callId} recipient=${recipientUserId}`);
    return json({ success: true, result: fcmResult });
  } catch (e: unknown) {
    const msg = e instanceof Error ? e.message : String(e);
    console.error("cancel-call-notification error:", msg);
    return json({ error: msg }, 500);
  }
});
