import { createClient } from "jsr:@supabase/supabase-js";
import { errorResponse } from "../_shared/http.ts";
import { requireGooglePlacesApiKey } from "../_shared/env.ts";

const BUCKET = "place-photos";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204 });

  const url = new URL(req.url);
  const photoReference = url.searchParams.get("photo_reference");
  if (!photoReference) return errorResponse("photo_reference is required", 400);

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const publicUrl = `${supabaseUrl}/storage/v1/object/public/${BUCKET}/${encodeURIComponent(photoReference)}`;

  // Serve from cache if already stored
  const headRes = await fetch(publicUrl, { method: "HEAD" });
  if (headRes.ok) {
    return Response.redirect(publicUrl, 302);
  }

  // Fetch from Google Places
  const apiKey = requireGooglePlacesApiKey();
  const googleUrl = `https://maps.googleapis.com/maps/api/place/photo?maxwidth=800&photo_reference=${encodeURIComponent(photoReference)}&key=${apiKey}`;
  const photoRes = await fetch(googleUrl);
  if (!photoRes.ok) return errorResponse("Photo fetch failed", 502);

  const contentType = photoRes.headers.get("content-type") ?? "image/jpeg";
  const imageBytes = await photoRes.arrayBuffer();

  // Upload to storage for future requests (best-effort)
  try {
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const adminClient = createClient(supabaseUrl, serviceRoleKey);
    await adminClient.storage.from(BUCKET).upload(photoReference, imageBytes, {
      contentType,
      upsert: false,
    });
  } catch (_) {
    // Non-fatal — image is still returned below
  }

  return new Response(imageBytes, {
    status: 200,
    headers: {
      "Content-Type": contentType,
      "Cache-Control": "public, max-age=31536000",
      "Access-Control-Allow-Origin": "*",
    },
  });
});
