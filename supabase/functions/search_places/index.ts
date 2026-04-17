import type { TablesInsert } from "../../../types/database.types.ts";

import { requireGooglePlacesApiKey } from "../_shared/env.ts";
import { parseCityStateCountry } from "../_shared/google_helper.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";
import { supabase } from "../_shared/supabase_client.ts";

const GOOGLE_API_KEY = requireGooglePlacesApiKey();

const GOOGLE_TEXT_SEARCH_URL =
  "https://maps.googleapis.com/maps/api/place/textsearch/json";
const GOOGLE_PLACE_DETAILS_URL =
  "https://maps.googleapis.com/maps/api/place/details/json";
const MIN_QUERY_LENGTH = 2;
const QUERY_RESULT_LIMIT = 10;
const GOOGLE_RESULT_LIMIT = 5;

type SearchPlacesBody = {
  place_id?: string;
  query?: string;
};

type GooglePlaceSearchResult = {
  place_id?: string;
};

type GooglePlaceDetailsResponse = {
  result?: GooglePlaceDetailsResult;
  status?: string;
};

type GooglePlaceDetailsResult = {
  place_id?: string;
  name?: string;
  formatted_address?: string;
  address_components?: Array<{
    long_name: string;
    short_name: string;
    types: string[];
  }>;
  geometry?: {
    location?: {
      lat?: number;
      lng?: number;
    };
  };
  rating?: number;
};

function normalizeQuery(value: unknown): string | null {
  if (typeof value !== "string") {
    return null;
  }

  const trimmed = value.trim();
  return trimmed.length >= MIN_QUERY_LENGTH ? trimmed : null;
}

function normalizePlaceId(value: unknown): string | null {
  if (typeof value !== "string") {
    return null;
  }

  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : null;
}

function buildLocation(longitude: number, latitude: number): string {
  return `SRID=4326;POINT(${longitude} ${latitude})`;
}

function buildLikeQuery(query: string): string {
  return `%${query.replaceAll(",", " ").trim()}%`;
}

function normalizePlaceRecord(
  place: GooglePlaceDetailsResult,
): TablesInsert<"places"> | null {
  const googlePlaceId = normalizePlaceId(place.place_id);
  const name = place.name?.trim();
  const latitude = place.geometry?.location?.lat;
  const longitude = place.geometry?.location?.lng;

  if (!googlePlaceId || !name || latitude == null || longitude == null) {
    return null;
  }

  const { city, state, country } = parseCityStateCountry(
    place.address_components ?? [],
  );

  return {
    google_place_id: googlePlaceId,
    name,
    description: place.formatted_address ?? null,
    tier: null,
    latitude,
    longitude,
    location: buildLocation(longitude, latitude),
    city,
    state,
    country,
    rating: place.rating ?? null,
    popularity_score: 0,
  };
}

async function fetchGooglePlaceDetails(
  placeId: string,
): Promise<GooglePlaceDetailsResult | null> {
  const detailsUrl = new URL(GOOGLE_PLACE_DETAILS_URL);
  detailsUrl.searchParams.set("place_id", placeId);
  detailsUrl.searchParams.set(
    "fields",
    "place_id,name,formatted_address,address_component,geometry,rating",
  );
  detailsUrl.searchParams.set("key", GOOGLE_API_KEY);

  const response = await fetch(detailsUrl);

  if (!response.ok) {
    throw new Error(`Google Place Details request failed with ${response.status}`);
  }

  const payload = await response.json() as GooglePlaceDetailsResponse;

  if (!payload.result) {
    console.error("Google Place Details error:", payload.status);
    return null;
  }

  return payload.result;
}

async function resolveByPlaceId(placeId: string) {
  const { data: cachedPlace, error: dbError } = await supabase
    .from("places")
    .select("*")
    .eq("google_place_id", placeId)
    .maybeSingle();

  if (dbError) {
    throw new Error(`Database read failed: ${dbError.message}`);
  }

  if (cachedPlace) {
    return [cachedPlace];
  }

  const googlePlace = await fetchGooglePlaceDetails(placeId);

  if (!googlePlace) {
    return [];
  }

  const normalizedPlace = normalizePlaceRecord(googlePlace);

  if (!normalizedPlace) {
    return [];
  }

  const { data: insertedPlace, error: upsertError } = await supabase
    .from("places")
    .upsert(normalizedPlace, {
      onConflict: "google_place_id",
      ignoreDuplicates: false,
    })
    .select("*")
    .maybeSingle();

  if (upsertError) {
    throw new Error(`Database write failed: ${upsertError.message}`);
  }

  return insertedPlace ? [insertedPlace] : [];
}

async function resolveByQuery(query: string) {
  const likeQuery = buildLikeQuery(query);

  const { data: cachedPlaces, error: dbError } = await supabase
    .from("places")
    .select("*")
    .or(
      `name.ilike.${likeQuery},city.ilike.${likeQuery},state.ilike.${likeQuery},country.ilike.${likeQuery}`,
    )
    .limit(QUERY_RESULT_LIMIT);

  if (dbError) {
    throw new Error(`Database read failed: ${dbError.message}`);
  }

  if (cachedPlaces && cachedPlaces.length > 0) {
    return cachedPlaces;
  }

  const textSearchUrl = new URL(GOOGLE_TEXT_SEARCH_URL);
  textSearchUrl.searchParams.set("query", query);
  textSearchUrl.searchParams.set("key", GOOGLE_API_KEY);

  const response = await fetch(textSearchUrl);

  if (!response.ok) {
    throw new Error(`Google Text Search request failed with ${response.status}`);
  }

  const payload = await response.json() as {
    results?: GooglePlaceSearchResult[];
    status?: string;
  };

  if (!payload.results || payload.results.length === 0) {
    if (payload.status && payload.status !== "ZERO_RESULTS") {
      console.error("Google Text Search error:", payload.status);
    }
    return [];
  }

  const placeIds = payload.results
    .map((result) => normalizePlaceId(result.place_id))
    .filter((value): value is string => Boolean(value))
    .slice(0, GOOGLE_RESULT_LIMIT);

  const googlePlaces = await Promise.all(
    placeIds.map(async (placeId) => {
      try {
        return await fetchGooglePlaceDetails(placeId);
      } catch (error) {
        console.error("Google details fetch failed:", error);
        return null;
      }
    }),
  );

  const normalizedPlaces = googlePlaces
    .map((place) => (place ? normalizePlaceRecord(place) : null))
    .filter((place): place is TablesInsert<"places"> => Boolean(place));

  if (normalizedPlaces.length === 0) {
    return [];
  }

  const { data: insertedPlaces, error: upsertError } = await supabase
    .from("places")
    .upsert(normalizedPlaces, {
      onConflict: "google_place_id",
      ignoreDuplicates: false,
    })
    .select("*");

  if (upsertError) {
    throw new Error(`Database write failed: ${upsertError.message}`);
  }

  return insertedPlaces ?? [];
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return errorResponse("Method not allowed", 405);
  }

  try {
    const body = await req.json().catch(() => ({})) as SearchPlacesBody;
    const placeId = normalizePlaceId(body.place_id);
    const query = normalizeQuery(body.query);

    if (!placeId && !query) {
      return errorResponse(
        "Provide either a valid place_id or a query with at least 2 characters",
        400,
      );
    }

    let results = placeId ? await resolveByPlaceId(placeId) : [];

    if (results.length === 0 && query) {
      results = await resolveByQuery(query);
    }

    return jsonResponse(results);
  } catch (err) {
    console.error("search_places failed:", err);

    if (err instanceof Error) {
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
