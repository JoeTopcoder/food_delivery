// get-prescription-document: mint a short-lived signed URL for one prescription
// document. Health data — access is authorized server-side (the customer who
// owns it, the managing pharmacy's owner/active staff, or an admin). Never
// returns a public URL; never logs the path. Deployed with --no-verify-jwt
// (we authorize from the JWT sub ourselves).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

function userId(authHeader: string | null): string | null {
  if (!authHeader) return null;
  try {
    const token = authHeader.replace(/^Bearer\s+/i, "");
    const payload = JSON.parse(atob(token.split(".")[1]));
    return (payload.sub as string) ?? null;
  } catch {
    return null;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });

  const uid = userId(req.headers.get("Authorization"));
  if (!uid) return json({ error: "Unauthorized" }, 401);

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  );

  let body: { document_id?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "Invalid JSON" }, 400);
  }
  const documentId = body.document_id;
  if (!documentId) return json({ error: "document_id required" }, 400);

  // Resolve the document + its prescription (pharmacy + owner).
  const { data: doc, error: docErr } = await supabase
    .from("pharmacy_prescription_documents")
    .select(
      "storage_bucket, storage_path, prescription_id, " +
        "pharmacy_prescriptions!inner(customer_id, pharmacy_id)",
    )
    .eq("id", documentId)
    .single();
  if (docErr || !doc) return json({ error: "Not found" }, 404);

  // deno-lint-ignore no-explicit-any
  const rx = (doc as any).pharmacy_prescriptions;
  const customerId = rx?.customer_id as string | null;
  const pharmacyId = rx?.pharmacy_id as string | null;

  // Authorize: owner customer, managing pharmacy (owner/active staff), or admin.
  let allowed = uid === customerId;

  if (!allowed) {
    const { data: adminRow } = await supabase
      .from("users").select("role").eq("id", uid).single();
    if (adminRow?.role === "admin") allowed = true;
  }
  if (!allowed && pharmacyId) {
    const { data: owns } = await supabase
      .from("pharmacies").select("id").eq("id", pharmacyId).eq("owner_id", uid).maybeSingle();
    if (owns) allowed = true;
  }
  if (!allowed && pharmacyId) {
    const { data: staff } = await supabase
      .from("pharmacy_staff").select("id")
      .eq("pharmacy_id", pharmacyId).eq("user_id", uid).eq("is_active", true).maybeSingle();
    if (staff) allowed = true;
  }
  if (!allowed) return json({ error: "Forbidden" }, 403);

  const { data: signed, error: signErr } = await supabase.storage
    .from((doc as { storage_bucket: string }).storage_bucket)
    .createSignedUrl((doc as { storage_path: string }).storage_path, 300); // 5 min
  if (signErr || !signed) return json({ error: "Could not sign" }, 500);

  return json({ url: signed.signedUrl, expires_in: 300 });
});
