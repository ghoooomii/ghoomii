import type {
  TablesInsert,
  TablesUpdate,
} from "../../../types/database.types.ts";

import { requireGooglePlacesApiKey } from "../_shared/env.ts";
import { haversineDistance } from "../_shared/geo.ts";
import type { CityCandidateSource } from "../_shared/google_helper.ts";
import { errorResponse, jsonResponse } from "../_shared/http.ts";
import {
  enrichPlaceDetails,
  type EnrichedPlaceDetails,
  type EnrichedPlaceRow,
  type GooglePlaceDetailsInput,
  type HierarchyDescriptor,
  type PlaceNodeKind,
} from "../_shared/place_enrichment.ts";
import { supabase } from "../_shared/supabase_client.ts";

const GOOGLE_API_KEY = requireGooglePlacesApiKey();

const GOOGLE_TEXT_SEARCH_URL =
  "https://maps.googleapis.com/maps/api/place/textsearch/json";
const GOOGLE_PLACE_DETAILS_URL =
  "https://maps.googleapis.com/maps/api/place/details/json";
const CITY_ANCHOR_SEARCH_LIMIT = 50;
const CITY_ANCHOR_MAX_DISTANCE_KM = 80;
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
  types?: string[];
  user_ratings_total?: number;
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

type CityAnchorSelection = {
  name: string;
  state: string | null;
  country: string | null;
  isAnchor: boolean;
  anchorSource: "derived" | "manual" | null;
};

type PlaceRecord = {
  id: string;
  name: string;
  node_kind: string;
  tier: number | null;
  place_class?: string | null;
  primary_type?: string | null;
  parent_place_id: string | null;
  latitude: number | null;
  longitude: number | null;
  city?: string | null;
  state?: string | null;
  country?: string | null;
  locality_name?: string | null;
  anchor_city_name?: string | null;
  user_ratings_total?: number | null;
  popularity_score?: number | null;
  google_place_id?: string | null;
  is_anchor?: boolean | null;
  anchor_source?: string | null;
};

const AUTO_ANCHOR_CANDIDATE_SOURCES = new Set<CityCandidateSource>([
  "postal_town",
  "locality",
]);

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

function buildLikeQuery(query: string): string {
  return `%${query.replaceAll(",", " ").trim()}%`;
}

function normalizeNodeName(value: string) {
  return value.trim().toLowerCase();
}

function isHierarchyNodeKind(value: string): value is Exclude<PlaceNodeKind, "place"> {
  return value === "country" || value === "state" || value === "city";
}

async function findHierarchyNode(
  nodeKind: Exclude<PlaceNodeKind, "place">,
  name: string,
  parentPlaceId: string | null,
) {
  let query = supabase
    .from("places")
    .select("*")
    .eq("node_kind", nodeKind)
    .eq("name", name);

  query = parentPlaceId == null
    ? query.is("parent_place_id", null)
    : query.eq("parent_place_id", parentPlaceId);

  const { data, error } = await query.maybeSingle();

  if (error) {
    throw new Error(`Database read failed: ${error.message}`);
  }

  return data as PlaceRecord | null;
}

async function ensureHierarchyNode(
  descriptor: HierarchyDescriptor,
  parentPlaceId: string | null,
) {
  const existingNode = await findHierarchyNode(
    descriptor.nodeKind,
    descriptor.name,
    parentPlaceId,
  );

  if (existingNode) {
    if (
      descriptor.nodeKind === "city" &&
      existingNode.anchor_source === "manual" &&
      existingNode.is_anchor === false
    ) {
      return null;
    }

    if (descriptor.nodeKind === "city" && existingNode.is_anchor !== true) {
      const { data, error } = await supabase
        .from("places")
        .update({
          is_anchor: true,
          anchor_source: existingNode.anchor_source ?? "derived",
          tier: 1,
          place_class: "city_anchor",
          anchor_city_name: existingNode.name,
        } as unknown as TablesUpdate<"places">)
        .eq("id", existingNode.id)
        .select("*")
        .maybeSingle();

      if (error) {
        throw new Error(`Database write failed: ${error.message}`);
      }

      return data ?? existingNode;
    }

    return existingNode;
  }

  const row: TablesInsert<"places"> = {
    name: descriptor.name,
    description: null,
    tier: null,
    node_kind: descriptor.nodeKind,
    place_class: descriptor.nodeKind === "city" ? "city_anchor" : "admin_area",
    primary_type: null,
    user_ratings_total: 0,
    locality_name: null,
    anchor_city_name: descriptor.nodeKind === "city" ? descriptor.name : null,
    is_anchor: descriptor.nodeKind === "city",
    anchor_source: descriptor.nodeKind === "city" ? "derived" : null,
    parent_place_id: parentPlaceId,
    latitude: null,
    longitude: null,
    location: null,
    city: descriptor.city,
    state: descriptor.state,
    country: descriptor.country,
    rating: null,
    popularity_score: 0,
    google_place_id: null,
  } as TablesInsert<"places">;

  const { data, error } = await supabase
    .from("places")
    .insert(row)
    .select("*")
    .maybeSingle();

  if (error) {
    const fallbackNode = await findHierarchyNode(
      descriptor.nodeKind,
      descriptor.name,
      parentPlaceId,
    );

    if (fallbackNode) {
      return fallbackNode;
    }

    throw new Error(`Database write failed: ${error.message}`);
  }

  if (!data) {
    throw new Error("Database write failed: hierarchy node insert returned no row");
  }

  return data;
}

async function ensureHierarchyNodes(place: GooglePlaceDetailsInput) {
  const { hierarchy } = enrichPlaceDetails(place);
  const hierarchyNodeIds = new Map<string, string>();
  let parentPlaceId: string | null = null;

  for (const descriptor of hierarchy) {
    const node = await ensureHierarchyNode(descriptor, parentPlaceId);
    hierarchyNodeIds.set(
      `${descriptor.nodeKind}:${normalizeNodeName(descriptor.name)}`,
      node.id,
    );
    parentPlaceId = node.id;
  }

  return hierarchyNodeIds;
}

async function findNearestCityAnchor(enriched: EnrichedPlaceDetails) {
  const { normalized } = enriched;

  if (
    normalized.node_kind !== "place" ||
    normalized.latitude == null ||
    normalized.longitude == null ||
    !normalized.state ||
    !normalized.country
  ) {
    return null;
  }

  const { data: candidateCities, error } = await supabase
    .from("places")
    .select("*")
    .eq("is_anchor", true)
    .eq("node_kind", "city")
    .eq("state", normalized.state)
    .eq("country", normalized.country)
    .limit(CITY_ANCHOR_SEARCH_LIMIT);

  if (error) {
    throw new Error(`Database read failed: ${error.message}`);
  }

  const desiredCandidates = enriched.geographicLabels.cityCandidates
    .map((candidate) => candidate.name.trim().toLowerCase())
    .filter(Boolean);
  const exactCandidateMatch = (candidateCities as PlaceRecord[] | null)?.find((city) =>
    desiredCandidates.includes(city.name.trim().toLowerCase())
  );

  if (exactCandidateMatch) {
    return exactCandidateMatch;
  }

  const geoCandidateCities = ((candidateCities as PlaceRecord[] | null) ?? []).filter((city) =>
    city.latitude != null && city.longitude != null
  );

  if (geoCandidateCities.length === 0) {
    return null;
  }

  const rankedCities = geoCandidateCities
    .map((city) => {
      const distanceKm = haversineDistance(
        normalized.latitude!,
        normalized.longitude!,
        city.latitude!,
        city.longitude!,
      );
      return { city, distanceKm };
    })
    .filter((entry) => Number.isFinite(entry.distanceKm))
    .sort((a, b) => a.distanceKm - b.distanceKm);

  const nearest = rankedCities[0];

  if (!nearest || nearest.distanceKm > CITY_ANCHOR_MAX_DISTANCE_KM) {
    return null;
  }

  return nearest.city;
}

function applyAnchorCityOverride(
  enriched: EnrichedPlaceDetails,
  anchorCity: CityAnchorSelection | null,
) {
  if (!anchorCity || enriched.normalized.node_kind !== "place") {
    return enriched;
  }

  const cityName = anchorCity.name;
  const stateName = anchorCity.state ?? enriched.normalized.state ?? null;
  const countryName = anchorCity.country ?? enriched.normalized.country ?? null;

  const hierarchy = enriched.hierarchy.filter((entry) => entry.nodeKind !== "city");
  hierarchy.push({
    nodeKind: "city",
    name: cityName,
    parentNodeKind: stateName ? "state" : countryName ? "country" : null,
    parentName: stateName ?? countryName,
    city: cityName,
    state: stateName,
    country: countryName,
  });

  return {
    ...enriched,
    normalized: {
      ...enriched.normalized,
      city: cityName,
      anchor_city_name: cityName,
      state: stateName,
      country: countryName,
    },
    hierarchy,
    parentRequirement: {
      nodeKind: "city",
      name: cityName,
      fallbackNodeKinds: stateName ? ["state", "country"] : ["country"],
    },
    geographicLabels: {
      city: cityName,
      state: stateName,
      country: countryName,
    },
  };
}

async function resolveAnchorCity(enriched: EnrichedPlaceDetails) {
  const knownAnchorCity = await findNearestCityAnchor(enriched);

  if (knownAnchorCity) {
    return {
      name: knownAnchorCity.name,
      state: knownAnchorCity.state,
      country: knownAnchorCity.country,
      isAnchor: true,
      anchorSource: (knownAnchorCity.anchor_source as "derived" | "manual" | null) ??
        "derived",
    };
  }

  const fallbackCandidate = enriched.geographicLabels.cityCandidates.find((candidate) =>
    AUTO_ANCHOR_CANDIDATE_SOURCES.has(candidate.source)
  )?.name ?? null;

  if (!fallbackCandidate) {
    return null;
  }

  return {
    name: fallbackCandidate,
    state: enriched.normalized.state ?? null,
    country: enriched.normalized.country ?? null,
    isAnchor: true,
    anchorSource: "derived",
  };
}

async function ensureHierarchyNodesFromEnriched(enriched: EnrichedPlaceDetails) {
  const hierarchyNodeIds = new Map<string, string>();
  let parentPlaceId: string | null = null;

  for (const descriptor of enriched.hierarchy) {
    const node = await ensureHierarchyNode(descriptor, parentPlaceId);
    if (!node) {
      continue;
    }
    hierarchyNodeIds.set(
      `${descriptor.nodeKind}:${normalizeNodeName(descriptor.name)}`,
      node.id,
    );
    parentPlaceId = node.id;
  }

  return hierarchyNodeIds;
}

function getHierarchyNodeId(
  hierarchyNodeIds: Map<string, string>,
  nodeKind: Exclude<PlaceNodeKind, "place">,
  name: string | null | undefined,
) {
  if (!name) {
    return null;
  }

  return hierarchyNodeIds.get(`${nodeKind}:${normalizeNodeName(name)}`) ?? null;
}

function resolveParentPlaceId(
  normalizedPlace: EnrichedPlaceRow,
  hierarchyNodeIds: Map<string, string>,
) {
  if (normalizedPlace.node_kind === "country") {
    return null;
  }

  if (normalizedPlace.node_kind === "state") {
    return getHierarchyNodeId(hierarchyNodeIds, "country", normalizedPlace.country);
  }

  if (normalizedPlace.node_kind === "city") {
    return getHierarchyNodeId(hierarchyNodeIds, "state", normalizedPlace.state) ??
      getHierarchyNodeId(hierarchyNodeIds, "country", normalizedPlace.country);
  }

  return getHierarchyNodeId(hierarchyNodeIds, "city", normalizedPlace.city) ??
    getHierarchyNodeId(hierarchyNodeIds, "state", normalizedPlace.state) ??
    getHierarchyNodeId(hierarchyNodeIds, "country", normalizedPlace.country);
}

async function findExistingPlaceForUpsert(normalizedPlace: EnrichedPlaceRow) {
  if (normalizedPlace.google_place_id) {
    const { data, error } = await supabase
      .from("places")
      .select("*")
      .eq("google_place_id", normalizedPlace.google_place_id)
      .maybeSingle();

    if (error) {
      throw new Error(`Database read failed: ${error.message}`);
    }

    if (data) {
      return data as PlaceRecord;
    }
  }

  if (!isHierarchyNodeKind(normalizedPlace.node_kind)) {
    return null;
  }

  return await findHierarchyNode(
    normalizedPlace.node_kind,
    normalizedPlace.name,
    normalizedPlace.parent_place_id ?? null,
  );
}

async function linkSpokeToNearestHub(place: PlaceRecord): Promise<void> {
  if (place.node_kind !== "place") return;
  if (!place.latitude || !place.longitude || !place.state || !place.country) return;
  if (!place.tier || (place.tier !== 2 && place.tier !== 3)) return;

  const { data: hubs, error } = await supabase
    .from("places")
    .select("id, latitude, longitude")
    .eq("is_anchor", true)
    .eq("node_kind", "city")
    .eq("state", place.state)
    .eq("country", place.country)
    .limit(20);

  if (error || !hubs?.length) return;

  const nearest = (hubs as PlaceRecord[])
    .filter((h) => h.latitude != null && h.longitude != null)
    .map((h) => ({
      hub: h,
      distanceKm: haversineDistance(
        place.latitude!,
        place.longitude!,
        h.latitude!,
        h.longitude!,
      ),
    }))
    .filter((e) => e.distanceKm <= CITY_ANCHOR_MAX_DISTANCE_KM)
    .sort((a, b) => a.distanceKm - b.distanceKm)[0];

  if (!nearest) return;

  // Conservative speed estimate: 40 km/h effective (accounts for roads + stops)
  const travelTimeSeconds = Math.round((nearest.distanceKm / 40) * 3600);

  await supabase
    .from("hub_spokes")
    .upsert(
      {
        hub_place_id: nearest.hub.id,
        spoke_place_id: place.id,
        tier: place.tier as 2 | 3,
        travel_time_seconds: travelTimeSeconds,
        distance_km: nearest.distanceKm,
        transport_mode: "driving",
      } as never,
      { onConflict: "hub_place_id,spoke_place_id,transport_mode", ignoreDuplicates: true },
    );
}

async function upsertEnrichedPlace(place: GooglePlaceDetailsInput) {
  const enriched = enrichPlaceDetails(place);

  if (!enriched.isValid) {
    console.warn("Skipping invalid place enrichment:", enriched.issues);
    return null;
  }

  const anchorCity = await resolveAnchorCity(enriched);
  const anchoredEnriched = applyAnchorCityOverride(enriched, anchorCity);
  const hierarchyNodeIds = await ensureHierarchyNodesFromEnriched(anchoredEnriched);
  const isDerivedAnchor = anchoredEnriched.normalized.node_kind === "city";
  const normalizedPlace: EnrichedPlaceRow = {
    ...anchoredEnriched.normalized,
    parent_place_id: resolveParentPlaceId(
      anchoredEnriched.normalized,
      hierarchyNodeIds,
    ),
    is_anchor: isDerivedAnchor,
    anchor_source: isDerivedAnchor ? "derived" : null,
  };

  const existingPlace = await findExistingPlaceForUpsert(normalizedPlace);
  const row = { ...normalizedPlace } as unknown as TablesInsert<"places">;

  if (existingPlace) {
    const updateRow = {
      ...normalizedPlace,
      is_anchor: existingPlace.anchor_source === "manual"
        ? existingPlace.is_anchor
        : normalizedPlace.is_anchor,
      anchor_source: existingPlace.anchor_source === "manual"
        ? "manual"
        : normalizedPlace.anchor_source,
      tier: normalizedPlace.node_kind === "city"
        ? existingPlace.anchor_source === "manual" && !existingPlace.is_anchor
          ? null
          : 1
        : normalizedPlace.tier,
    } as unknown as TablesUpdate<"places">;
    const { data, error } = await supabase
      .from("places")
      .update(updateRow)
      .eq("id", existingPlace.id)
      .select("*")
      .maybeSingle();

    if (error) {
      throw new Error(`Database write failed: ${error.message}`);
    }

    linkSpokeToNearestHub(data as PlaceRecord).catch(() => {});
    return data;
  }

  const { data, error } = await supabase
    .from("places")
    .upsert(row, {
      onConflict: "google_place_id",
      ignoreDuplicates: false,
    })
    .select("*")
    .maybeSingle();

  if (error) {
    throw new Error(`Database write failed: ${error.message}`);
  }

  linkSpokeToNearestHub(data as PlaceRecord).catch(() => {});
  return data;
}

function cachedPlaceNeedsEnrichment(place: {
  node_kind: string;
  tier: number | null;
  popularity_score: number | null;
  parent_place_id: string | null;
  place_class?: string | null;
  primary_type?: string | null;
  user_ratings_total?: number | null;
  locality_name?: string | null;
  anchor_city_name?: string | null;
  is_anchor?: boolean | null;
  anchor_source?: string | null;
  city?: string | null;
  state?: string | null;
  country?: string | null;
}) {
  if (!place.node_kind) {
    return true;
  }

  // country/state hierarchy nodes are inserted without ratings — don't re-enrich them
  if (place.node_kind === "country" || place.node_kind === "state") {
    return false;
  }

  if (!place.place_class?.trim()) {
    return true;
  }

  if (place.user_ratings_total == null) {
    return true;
  }

  if (place.node_kind === "city" && place.is_anchor == null) {
    return true;
  }

  if (place.node_kind === "place" && !place.anchor_city_name?.trim()) {
    return true;
  }

  if (place.node_kind === "place" && !place.primary_type?.trim()) {
    return true;
  }

  if (place.popularity_score == null || place.popularity_score <= 0) {
    return true;
  }

  if (!place.country?.trim()) {
    return true;
  }

  if ((place.node_kind === "place" || place.node_kind === "city") &&
    !place.state?.trim()) {
    return true;
  }

  if (place.node_kind === "place" && !place.city?.trim()) {
    return true;
  }

  if (place.node_kind === "city" && place.anchor_source === "manual" &&
    place.is_anchor === false) {
    return false;
  }

  if (place.node_kind === "place" || place.node_kind === "city") {
    return place.parent_place_id == null || place.tier == null;
  }

  return false;
}

async function fetchGooglePlaceDetails(
  placeId: string,
): Promise<GooglePlaceDetailsResult | null> {
  const detailsUrl = new URL(GOOGLE_PLACE_DETAILS_URL);
  detailsUrl.searchParams.set("place_id", placeId);
  detailsUrl.searchParams.set(
    "fields",
    "place_id,name,formatted_address,address_component,geometry,rating,user_ratings_total,type",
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

  if (cachedPlace && !cachedPlaceNeedsEnrichment(cachedPlace)) {
    return [cachedPlace];
  }

  const googlePlace = await fetchGooglePlaceDetails(placeId);

  if (!googlePlace) {
    return [];
  }

  const insertedPlace = await upsertEnrichedPlace(googlePlace);
  return insertedPlace ? [insertedPlace] : [];
}

async function resolveByQuery(query: string) {
  const likeQuery = buildLikeQuery(query);

  // First: look for an exact geographic node (country/state/city) by name.
  // This handles queries like "India" or "Himachal Pradesh" without returning
  // every cached place that happens to be located in that region.
  const { data: hierarchyMatch, error: hierarchyError } = await supabase
    .from("places")
    .select("*")
    .in("node_kind", ["country", "state", "city"])
    .ilike("name", likeQuery)
    .limit(QUERY_RESULT_LIMIT);

  if (hierarchyError) {
    throw new Error(`Database read failed: ${hierarchyError.message}`);
  }

  if (hierarchyMatch && hierarchyMatch.length > 0) {
    const fresh = hierarchyMatch.filter((p) => !cachedPlaceNeedsEnrichment(p));
    if (fresh.length === hierarchyMatch.length) {
      return fresh;
    }
  }

  // Second: look for POIs/places by name or location labels.
  const { data: cachedPlaces, error: dbError } = await supabase
    .from("places")
    .select("*")
    .eq("node_kind", "place")
    .or(
      `name.ilike.${likeQuery},city.ilike.${likeQuery},locality_name.ilike.${likeQuery},anchor_city_name.ilike.${likeQuery}`,
    )
    .limit(QUERY_RESULT_LIMIT);

  if (dbError) {
    throw new Error(`Database read failed: ${dbError.message}`);
  }

  if (cachedPlaces && cachedPlaces.length > 0) {
    const freshCachedPlaces = cachedPlaces.filter((place) =>
      !cachedPlaceNeedsEnrichment(place)
    );

    if (freshCachedPlaces.length === cachedPlaces.length) {
      return freshCachedPlaces;
    }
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
    .filter((place): place is GooglePlaceDetailsResult => Boolean(place));

  if (normalizedPlaces.length === 0) {
    return [];
  }

  const insertedPlaces = await Promise.all(
    normalizedPlaces.map((place) => upsertEnrichedPlace(place)),
  );

  return insertedPlaces.filter((place): place is NonNullable<typeof place> => Boolean(place));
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
