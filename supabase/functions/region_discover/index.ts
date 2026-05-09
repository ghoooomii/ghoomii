import { discoverHubs } from "../_shared/discover_hubs.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";

type RegionDiscoverBody = {
  parent_place_id?: string;
  force_refresh?: boolean;
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204 });
  }

  if (req.method !== "POST") {
    return errorResponse("Method not allowed", 405);
  }

  try {
    const body = await req.json().catch(() => ({})) as RegionDiscoverBody;
    const parentPlaceId = typeof body.parent_place_id === "string"
      ? body.parent_place_id.trim()
      : null;

    if (!parentPlaceId) {
      return errorResponse("parent_place_id is required", 400);
    }

    const forceRefresh = body.force_refresh === true;
    const result = await discoverHubs(parentPlaceId, forceRefresh);

    return jsonResponse(result);
  } catch (err) {
    console.error("region_discover failed:", err);

    if (err instanceof Error) {
      if (err.message.includes("not found or not a country/state")) {
        return errorResponse(err.message, 404);
      }
      if (err.message.startsWith("No LLM API key")) {
        return errorResponse("LLM unavailable", 502);
      }
      if (err.message.startsWith("Google ")) {
        return errorResponse("External API error", 502);
      }
      if (err.message.startsWith("Database ")) {
        return errorResponse("Database error", 500);
      }
    }

    return errorResponse("Internal server error", 500);
  }
});
