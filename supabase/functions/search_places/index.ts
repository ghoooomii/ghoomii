import { supabase } from "../_shared/supabase_client.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";
import { parseCityStateCountry } from "../_shared/google_helper.ts";

// const GOOGLE_API_KEY = Deno.env.get("GOOGLE_PLACES_API_KEY");
const GOOGLE_API_KEY = "AIzaSyBStgxGzYwitLeXHTSSWMaguJ4pxsnD-dk";

if (!GOOGLE_API_KEY) {
  throw new Error("Missing GOOGLE_PLACES_API_KEY secret");
}

const GOOGLE_URL = "https://maps.googleapis.com/maps/api/place/textsearch/json";

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return errorResponse("Method not allowed", 405);
  }

  try {
    const body = await req.json().catch(() => ({}));
    // make sure that the location(spelling) entered by the user is correct (select from the fronted)
    const query: string | undefined = body.query?.trim();

    if (!query || query.length < 2) {
      return errorResponse("Invalid query", 400);
    }

    // cache check
    const { data: cachedPlaces, error: dbError } = await supabase
      .from("places")
      .select("*")
      .ilike("name", `%${query}%`)
      .limit(10);

    if (dbError) {
      console.error("Database error:", dbError);
      return errorResponse("Database error", 500);
    }

    if (cachedPlaces && cachedPlaces.length > 0) { //todo : what if the area to search isnt in the db but exists globally, fix this
      return jsonResponse(cachedPlaces);
    }

    //google check
    const googleResponse = await fetch(
      `${GOOGLE_URL}?query=${encodeURIComponent(query)}&key=${GOOGLE_API_KEY}`,
    );

    if (!googleResponse.ok) {
      console.error("Google API HTTP error");
      return errorResponse("External API error", 502);
    }

    const googleData = await googleResponse.json();

    if (!googleData.results) {
      console.log("Google API error:", googleData);
      return jsonResponse([]);
    }

    if (!googleData.results || googleData.results.length === 0) {
      return jsonResponse([]);
    }

    const normalizedPlaces = googleData.results.map((place: any) => ({
      name: place.name,
      description: null,
      tier: null,

      latitude: place.geometry.location.lat,
      longitude: place.geometry.location.lng,

      location:
        `POINT(${place.geometry.location.lng} ${place.geometry.location.lat})`,

      city: "",
      state: "",
      country: "",

      rating: place.rating ?? null,
      popularity_score: 0,

      google_place_id: place.place_id,
    }));

    const { data: insertedPlaces, error: upsertError } = await supabase
      .from("places")
      .upsert(normalizedPlaces, {
        onConflict: "google_place_id",
        ignoreDuplicates: false,
      })
      .select();

    if (upsertError) {
      console.error("Upsert error:", upsertError);
      return errorResponse("Database write failed", 500);
    }

    return jsonResponse(insertedPlaces);
  } catch (err) {
    console.error("Unhandled error:", err);
    return errorResponse("Internal server error", 500);
  }
});
