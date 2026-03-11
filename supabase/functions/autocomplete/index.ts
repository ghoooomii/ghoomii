import { errorResponse, jsonResponse } from "../_shared/http.ts";

const GOOGLE_API_KEY = Deno.env.get("GOOGLE_PLACES_API_KEY") ||
  "AIzaSyBStgxGzYwitLeXHTSSWMaguJ4pxsnD-dk";

if (!GOOGLE_API_KEY) {
  throw new Error("Missing GOOGLE API KEY");
}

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

    const googleRes = await fetch(
      `${GOOGLE_AUTOCOMPLETE_URI}?input=${
        encodeURIComponent(query)
      }&key=${GOOGLE_API_KEY}&components=country:in`,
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
