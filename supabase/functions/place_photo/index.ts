import { errorResponse } from "../_shared/http.ts";
import { requireGooglePlacesApiKey } from "../_shared/env.ts";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204 });

  const url = new URL(req.url);
  const photoReference = url.searchParams.get("photo_reference");
  if (!photoReference) return errorResponse("photo_reference is required", 400);

  const apiKey = requireGooglePlacesApiKey();

  const photoUrl = `https://maps.googleapis.com/maps/api/place/photo?maxwidth=800&photo_reference=${encodeURIComponent(photoReference)}&key=${apiKey}`;
  const photoRes = await fetch(photoUrl);
  if (!photoRes.ok) return errorResponse("Photo fetch failed", 502);

  const contentType = photoRes.headers.get("content-type") ?? "image/jpeg";
  const body = await photoRes.arrayBuffer();

  return new Response(body, {
    status: 200,
    headers: {
      "Content-Type": contentType,
      "Cache-Control": "public, max-age=86400",
      "Access-Control-Allow-Origin": "*",
    },
  });
});
