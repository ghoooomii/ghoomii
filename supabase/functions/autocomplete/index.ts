import { requireGooglePlacesApiKey } from "../_shared/env.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";

const GOOGLE_API_KEY = requireGooglePlacesApiKey();

const GOOGLE_AUTOCOMPLETE_URI =
  "https://maps.googleapis.com/maps/api/place/autocomplete/json";

type GooglePrediction = {
  place_id: string;
  structured_formatting: {
    main_text: string;
    secondary_text?: string;
  };
};

Deno.serve(async (req: Request) => {
  try {
    const url = new URL(req.url);
    const query = url.searchParams.get("q")?.trim();

    if (!query || query.length < 2) {
      return jsonResponse([]);
    }

    const mode = url.searchParams.get("mode");
    // mode=start: search all place types (hotels, landmarks, etc.) for trip start location.
    // Default: restrict to regions (countries/states/cities) for root place selection.
    const typeParam = mode === "start" ? "" : "&types=(regions)";

    const googleRes = await fetch(
      `${GOOGLE_AUTOCOMPLETE_URI}?input=${
        encodeURIComponent(query)
      }&key=${GOOGLE_API_KEY}${typeParam}&components=country:in`,
    );

    if (!googleRes.ok) {
      return errorResponse("Google API error", 502);
    }

    const googleData = await googleRes.json();

    if (!googleData.predictions) {
      return jsonResponse([]);
    }

    const results = googleData.predictions.map((p: GooglePrediction) => ({
      place_id: p.place_id,
      name: p.structured_formatting.main_text,
      secondary_text: p.structured_formatting.secondary_text ?? "India",
    }));

    return jsonResponse(results);
  } catch (err) {
    console.log(err);
    return errorResponse("Internal server error", 500);
  }
});
