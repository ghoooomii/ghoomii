import { supabase } from "../_shared/supabase_client.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";

const GOOGLE_API_KEY = Deno.env.get("GOOGLE_PLACES_API_KEY");

if (!GOOGLE_API_KEY) {
  throw new Error("Missing GOOGLE_PLACES_API_KEY secret");
}

Deno.serve(async (req: Request) => {
  if (req.method != "POST") {
    return errorResponse("Method not allowed", 405);
  }

  try {
    const { query } = await req.json().catch(() => ({}));

    if (!query) {
      return errorResponse("query is required", 400);
    }

    const { data: cachedPlaces, error: dbError } = await supabase.from("places")
      .select("*").ilike("name", `%${query}`).limit(10);

    if (dbError) {
      console.log(`Encountered error with db: ${dbError}`);
      return errorResponse("internal server error", 500);
    }

    if (cachedPlaces?.length) {
      return jsonResponse(cachedPlaces);
    }

    //use the google api if need be
    const googleResponse = await fetch(
      `https://maps.googleapis.com/maps/api/place/textsearch/json?query=${
        encodeURIComponent(query)
      }&key=${GOOGLE_API_KEY}`,
    );

    if (!googleResponse.ok) {
      throw new Error("Google API failed");
    }

    const googleData = await googleResponse.json();
    const result = googleData.results || [];

    if (result.length === 0) {
      return jsonResponse([]);
    }

    const normalizedPlaces = googleData.results.map((place: any) => ({
      name: place.name,
      description: place.formatted_address,
      tier: 2,
      latitude: place.geometry.location.lat,
      longitude: place.geometry.location.lng,
      city: "",
      state: "",
      country: "",
      rating: place.rating ?? null,
      popularity_score: 0,
      google_place_id: place.place_id,
    }));

    const { data: insertedPlaces, error: upsertError } = await supabase
      .from("places")
      .upsert(normalizedPlaces, { onConflict: "google_place_id" })
      .select();

    if (upsertError) throw upsertError;

    return jsonResponse(insertedPlaces);
  } catch (e) {
    console.log(e);
    return errorResponse("Internal server error", 500);
  }
});
