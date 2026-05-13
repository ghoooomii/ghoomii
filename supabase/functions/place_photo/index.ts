import { errorResponse } from "../_shared/http.ts";
import { requireGooglePlacesApiKey } from "../_shared/env.ts";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204 });

  const url = new URL(req.url);
  const googlePlaceId = url.searchParams.get("google_place_id");
  if (!googlePlaceId) return errorResponse("google_place_id is required", 400);

  const apiKey = requireGooglePlacesApiKey();

  // Fetch first photo reference from Places Details API
  const detailsUrl = `https://maps.googleapis.com/maps/api/place/details/json?place_id=${encodeURIComponent(googlePlaceId)}&fields=photos&key=${apiKey}`;
  const detailsRes = await fetch(detailsUrl);
  if (!detailsRes.ok) return errorResponse("Places API error", 502);

  const detailsData = await detailsRes.json();
  const photoRef: string | undefined = detailsData?.result?.photos?.[0]?.photo_reference;
  if (!photoRef) return errorResponse("No photo available", 404);

  // Proxy the photo image back to the client
  const photoUrl = `https://maps.googleapis.com/maps/api/place/photo?maxwidth=800&photo_reference=${encodeURIComponent(photoRef)}&key=${apiKey}`;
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
