import type { TablesInsert } from "../../../types/database.types.ts";
import {
  parseCityStateCountry,
  type GoogleAddressComponent,
} from "./google_helper.ts";

export const TYPE_WEIGHTS: Record<string, number> = {
  locality: 100,
  administrative_area_level_1: 90,
  landmark: 85,
  tourist_attraction: 80,
  natural_feature: 75,
  museum: 70,
  park: 60,
  restaurant: 30,
  cafe: 20,
  store: 10,
};

const CITY_TYPES = new Set([
  "locality",
  "postal_town",
  "administrative_area_level_2",
]);

const HIGH_IMPORTANCE_TYPES = new Set([
  "landmark",
  "tourist_attraction",
  "natural_feature",
  "museum",
  "park",
]);

export type PlaceNodeKind = "country" | "state" | "city" | "place";

export type GooglePlaceDetailsInput = {
  place_id?: string;
  name?: string;
  formatted_address?: string;
  types?: string[];
  rating?: number;
  address_components?: GoogleAddressComponent[];
  geometry?: {
    location?: {
      lat?: number;
      lng?: number;
    };
  };
};

export type HierarchyDescriptor = {
  nodeKind: Exclude<PlaceNodeKind, "place">;
  name: string;
  parentNodeKind: Exclude<PlaceNodeKind, "place"> | null;
  parentName: string | null;
  city: string | null;
  state: string | null;
  country: string | null;
};

export type ParentRequirement = {
  nodeKind: PlaceNodeKind | null;
  name: string | null;
  fallbackNodeKinds: PlaceNodeKind[];
};

export type EnrichedPlaceRow = Omit<TablesInsert<"places">, "location"> & {
  location: string | null;
  node_kind: PlaceNodeKind;
};

export type EnrichedPlaceDetails = {
  normalized: EnrichedPlaceRow;
  hierarchy: HierarchyDescriptor[];
  parentRequirement: ParentRequirement;
  geographicLabels: {
    city: string | null;
    state: string | null;
    country: string | null;
  };
  scoreBreakdown: {
    typeScore: number;
    ratingScore: number;
    geoImportanceScore: number;
    tierScore: number;
  };
  issues: string[];
  isValid: boolean;
};

function normalizeName(value: string | undefined): string | null {
  const trimmed = value?.trim();
  return trimmed ? trimmed : null;
}

function normalizePlaceId(value: string | undefined): string | null {
  const trimmed = value?.trim();
  return trimmed ? trimmed : null;
}

function hasHighImportanceType(types: string[]) {
  return types.some((type) => HIGH_IMPORTANCE_TYPES.has(type));
}

function classifyNodeKind(types: string[]): PlaceNodeKind {
  if (types.includes("country")) {
    return "country";
  }

  if (types.includes("administrative_area_level_1")) {
    return "state";
  }

  if (types.some((type) => CITY_TYPES.has(type))) {
    return "city";
  }

  return "place";
}

function isValidCoordinate(value: number | undefined) {
  return typeof value === "number" && Number.isFinite(value);
}

function buildLocation(longitude: number | null, latitude: number | null) {
  if (longitude == null || latitude == null) {
    return null;
  }

  return `SRID=4326;POINT(${longitude} ${latitude})`;
}

export function normalizeGooglePlace(place: GooglePlaceDetailsInput) {
  const name = normalizeName(place.name);
  const googlePlaceId = normalizePlaceId(place.place_id);
  const latitude = isValidCoordinate(place.geometry?.location?.lat)
    ? place.geometry?.location?.lat ?? null
    : null;
  const longitude = isValidCoordinate(place.geometry?.location?.lng)
    ? place.geometry?.location?.lng ?? null
    : null;
  const types = Array.isArray(place.types)
    ? place.types.filter((type): type is string => typeof type === "string")
    : [];
  const geographicLabels = parseCityStateCountry(
    place.address_components ?? [],
    place.formatted_address,
    name,
  );

  return {
    googlePlaceId,
    name,
    description: place.formatted_address?.trim() || null,
    latitude,
    longitude,
    location: buildLocation(longitude, latitude),
    rating: typeof place.rating === "number" ? place.rating : null,
    types,
    geographicLabels,
  };
}

export function getPlaceType(types: string[]) {
  let bestType: string | null = null;
  let bestWeight = 0;

  for (const type of types) {
    const weight = TYPE_WEIGHTS[type] ?? 0;

    if (weight > bestWeight) {
      bestType = type;
      bestWeight = weight;
    }
  }

  return {
    type: bestType,
    weight: bestWeight,
  };
}

export function computeTierScore(place: GooglePlaceDetailsInput) {
  const normalized = normalizeGooglePlace(place);
  const nodeKind = classifyNodeKind(normalized.types);
  const typeScore = getPlaceType(normalized.types).weight;
  const ratingScore = (normalized.rating ?? 0) * 10;
  const geoImportanceScore = nodeKind === "city"
    ? 100
    : hasHighImportanceType(normalized.types)
    ? 70
    : 30;

  return {
    nodeKind,
    typeScore,
    ratingScore,
    geoImportanceScore,
    tierScore: typeScore + ratingScore + geoImportanceScore,
  };
}

export function determineTier(place: GooglePlaceDetailsInput): 1 | 2 | 3 | null {
  const { nodeKind, tierScore } = computeTierScore(place);

  if (nodeKind === "country" || nodeKind === "state") {
    return null;
  }

  if (nodeKind === "city" || tierScore >= 180) {
    return 1;
  }

  if (tierScore >= 100) {
    return 2;
  }

  return 3;
}

export function computePopularityScore(place: GooglePlaceDetailsInput) {
  return (normalizeGooglePlace(place).rating ?? 0) * 20;
}

export function buildHierarchyDescriptors(place: GooglePlaceDetailsInput) {
  const normalized = normalizeGooglePlace(place);
  const nodeKind = classifyNodeKind(normalized.types);
  const { city, state, country } = normalized.geographicLabels;
  const hierarchy: HierarchyDescriptor[] = [];

  if (country && nodeKind !== "country") {
    hierarchy.push({
      nodeKind: "country",
      name: country,
      parentNodeKind: null,
      parentName: null,
      city,
      state,
      country,
    });
  }

  if (state && nodeKind !== "country" && nodeKind !== "state") {
    hierarchy.push({
      nodeKind: "state",
      name: state,
      parentNodeKind: "country",
      parentName: country,
      city,
      state,
      country,
    });
  }

  if (city && nodeKind === "place") {
    hierarchy.push({
      nodeKind: "city",
      name: city,
      parentNodeKind: state ? "state" : country ? "country" : null,
      parentName: state ?? country,
      city,
      state,
      country,
    });
  }

  return hierarchy;
}

export function enrichPlaceDetails(place: GooglePlaceDetailsInput): EnrichedPlaceDetails {
  const normalized = normalizeGooglePlace(place);
  const scoreBreakdown = computeTierScore(place);
  const tier = determineTier(place);
  const hierarchy = buildHierarchyDescriptors(place);
  const nodeKind = scoreBreakdown.nodeKind;
  const issues: string[] = [];

  if (!normalized.name) {
    issues.push("Missing place name");
  }

  if (nodeKind === "place" && !normalized.googlePlaceId) {
    issues.push("Missing Google place id for place node");
  }

  if ((nodeKind === "place" || nodeKind === "city") &&
    (normalized.latitude == null || normalized.longitude == null)) {
    issues.push("Missing coordinates for place or city node");
  }

  if (!normalized.geographicLabels.country) {
    issues.push("Missing country");
  }

  if (nodeKind === "place" && !normalized.geographicLabels.city) {
    issues.push("Missing city for place node");
  }

  let parentRequirement: ParentRequirement = {
    nodeKind: null,
    name: null,
    fallbackNodeKinds: [],
  };

  if (nodeKind === "state") {
    parentRequirement = {
      nodeKind: "country",
      name: normalized.geographicLabels.country,
      fallbackNodeKinds: [],
    };
  } else if (nodeKind === "city") {
    parentRequirement = {
      nodeKind: normalized.geographicLabels.state ? "state" : "country",
      name: normalized.geographicLabels.state ?? normalized.geographicLabels.country,
      fallbackNodeKinds: normalized.geographicLabels.state ? ["country"] : [],
    };
  } else if (nodeKind === "place") {
    parentRequirement = {
      nodeKind: normalized.geographicLabels.city
        ? "city"
        : normalized.geographicLabels.state
        ? "state"
        : normalized.geographicLabels.country
        ? "country"
        : null,
      name: normalized.geographicLabels.city ??
        normalized.geographicLabels.state ??
        normalized.geographicLabels.country,
      fallbackNodeKinds: normalized.geographicLabels.city
        ? ["state", "country"]
        : normalized.geographicLabels.state
        ? ["country"]
        : [],
    };
  }

  return {
    normalized: {
      google_place_id: normalized.googlePlaceId,
      name: normalized.name ?? "",
      description: normalized.description,
      tier,
      parent_place_id: null,
      latitude: normalized.latitude,
      longitude: normalized.longitude,
      location: normalized.location,
      city: normalized.geographicLabels.city,
      state: normalized.geographicLabels.state,
      country: normalized.geographicLabels.country,
      rating: normalized.rating,
      popularity_score: computePopularityScore(place),
      node_kind: nodeKind,
    },
    hierarchy,
    parentRequirement,
    geographicLabels: normalized.geographicLabels,
    scoreBreakdown,
    issues,
    isValid: issues.length === 0,
  };
}
