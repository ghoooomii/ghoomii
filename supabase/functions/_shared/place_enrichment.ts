import type { TablesInsert } from "../../../types/database.types.ts";
import {
  type CityCandidate,
  type CityCandidateSource,
  type GoogleAddressComponent,
  parseCityStateCountry,
} from "./google_helper.ts";

const CITY_TYPES = new Set([
  "locality",
  "postal_town",
]);

const UTILITY_TYPES = new Set([
  "parking",
  "bus_station",
  "train_station",
  "transit_station",
  "subway_station",
  "taxi_stand",
  "gas_station",
  "lodging",
  "airport",
  "car_rental",
  "hospital",
  "pharmacy",
  "police",
]);

const AMENITY_TYPES = new Set([
  "restaurant",
  "cafe",
  "bakery",
  "bar",
  "meal_takeaway",
  "meal_delivery",
  "store",
  "shopping_mall",
  "supermarket",
  "convenience_store",
  "clothing_store",
  "spa",
  "gym",
]);

const EXPERIENCE_TYPES = new Set([
  "neighborhood",
  "sublocality",
  "premise",
  "route",
  "establishment",
]);

const LANDMARK_TYPES = new Set([
  "tourist_attraction",
  "museum",
  "art_gallery",
  "amusement_park",
  "aquarium",
  "zoo",
  "park",
  "campground",
  "rv_park",
  "hindu_temple",
  "church",
  "mosque",
  "synagogue",
  "place_of_worship",
  "landmark",
  "natural_feature",
  "stadium",
]);

const MAJOR_ATTRACTION_KEYWORDS = [
  "temple",
  "fort",
  "palace",
  "museum",
  "lake",
  "waterfall",
  "falls",
  "peak",
  "beach",
  "garden",
  "sanctuary",
  "monument",
  "view point",
  "viewpoint",
  "reserve",
  "national park",
  "wildlife",
  "cave",
  "ghat",
  "cathedral",
  "church",
  "mosque",
];

const UTILITY_KEYWORDS = [
  "parking",
  "car park",
  "bus stand",
  "bus stop",
  "petrol pump",
  "fuel station",
  "airport",
  "railway station",
  "taxi stand",
  "hospital",
];

const AMENITY_KEYWORDS = [
  "cafe",
  "restaurant",
  "hotel",
  "resort",
  "shop",
  "mall",
  "market",
  "bakery",
];

export type PlaceNodeKind = "country" | "state" | "city" | "place";
export type PlaceClass =
  | "admin_area"
  | "city_anchor"
  | "major_attraction"
  | "secondary_attraction"
  | "experience_area"
  | "amenity"
  | "transport_utility";

export type GooglePlaceDetailsInput = {
  place_id?: string;
  name?: string;
  formatted_address?: string;
  types?: string[];
  rating?: number;
  user_ratings_total?: number;
  address_components?: GoogleAddressComponent[];
  geometry?: {
    location?: {
      lat?: number;
      lng?: number;
    };
  };
  photos?: Array<{ photo_reference: string }>;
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
  place_class: PlaceClass;
  primary_type: string | null;
  user_ratings_total: number;
  locality_name: string | null;
  anchor_city_name: string | null;
  is_anchor: boolean;
  anchor_source: "derived" | "manual" | null;
  photo_reference: string | null;
};

export type EnrichedPlaceDetails = {
  normalized: EnrichedPlaceRow;
  hierarchy: HierarchyDescriptor[];
  parentRequirement: ParentRequirement;
  geographicLabels: {
    locality: string | null;
    city: string | null;
    citySource: CityCandidateSource | null;
    cityCandidates: CityCandidate[];
    state: string | null;
    country: string | null;
  };
  classification: {
    primaryType: string | null;
    placeClass: PlaceClass;
    prominenceScore: number;
    tripDriverScore: number;
    utilityPenalty: number;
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

function normalizeRatingsTotal(value: number | undefined) {
  return typeof value === "number" && Number.isFinite(value) && value >= 0
    ? Math.round(value)
    : 0;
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

function normalizeText(value: string | null) {
  return value?.trim().toLowerCase() ?? "";
}

function includesKeyword(name: string | null, keywords: string[]) {
  const normalizedName = normalizeText(name);
  return keywords.some((keyword) => normalizedName.includes(keyword));
}

function getPrimaryType(types: string[]) {
  return types.find((type) =>
    ![
      "point_of_interest",
      "establishment",
      "political",
      "premise",
      "geocode",
    ].includes(type)
  ) ?? types[0] ?? null;
}

function hasAnyType(types: string[], candidates: Set<string>) {
  return types.some((type) => candidates.has(type));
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
  const photoReference = place.photos?.[0]?.photo_reference ?? null;

  return {
    googlePlaceId,
    name,
    description: place.formatted_address?.trim() || null,
    latitude,
    longitude,
    location: buildLocation(longitude, latitude),
    rating: typeof place.rating === "number" ? place.rating : null,
    userRatingsTotal: normalizeRatingsTotal(place.user_ratings_total),
    types,
    primaryType: getPrimaryType(types),
    geographicLabels,
    photoReference,
  };
}

function scoreReviewVolume(userRatingsTotal: number) {
  if (userRatingsTotal >= 10000) return 40;
  if (userRatingsTotal >= 3000) return 32;
  if (userRatingsTotal >= 1000) return 24;
  if (userRatingsTotal >= 300) return 16;
  if (userRatingsTotal >= 100) return 10;
  if (userRatingsTotal >= 25) return 4;
  return 0;
}

function scoreRating(rating: number | null) {
  if (rating == null) return 0;
  if (rating >= 4.7) return 12;
  if (rating >= 4.5) return 10;
  if (rating >= 4.2) return 7;
  if (rating >= 4.0) return 4;
  return 1;
}

function classifyPlaceClass(place: GooglePlaceDetailsInput): PlaceClass {
  const normalized = normalizeGooglePlace(place);
  const nodeKind = classifyNodeKind(normalized.types);

  if (nodeKind === "country" || nodeKind === "state") {
    return "admin_area";
  }

  if (nodeKind === "city") {
    return "city_anchor";
  }

  if (
    hasAnyType(normalized.types, UTILITY_TYPES) ||
    includesKeyword(normalized.name, UTILITY_KEYWORDS)
  ) {
    return "transport_utility";
  }

  if (
    hasAnyType(normalized.types, AMENITY_TYPES) ||
    includesKeyword(normalized.name, AMENITY_KEYWORDS)
  ) {
    return "amenity";
  }

  if (
    hasAnyType(normalized.types, LANDMARK_TYPES) ||
    includesKeyword(normalized.name, MAJOR_ATTRACTION_KEYWORDS)
  ) {
    const prominenceScore = scoreReviewVolume(normalized.userRatingsTotal) +
      scoreRating(normalized.rating);
    return prominenceScore >= 18 ? "major_attraction" : "secondary_attraction";
  }

  if (hasAnyType(normalized.types, EXPERIENCE_TYPES)) {
    return "experience_area";
  }

  return "secondary_attraction";
}

export function computeTierScore(place: GooglePlaceDetailsInput) {
  const normalized = normalizeGooglePlace(place);
  const nodeKind = classifyNodeKind(normalized.types);
  const placeClass = classifyPlaceClass(place);
  const prominenceScore = scoreReviewVolume(normalized.userRatingsTotal) +
    scoreRating(normalized.rating);

  let tripDriverScore = 0;
  let utilityPenalty = 0;

  switch (placeClass) {
    case "city_anchor":
      tripDriverScore = 100;
      break;
    case "major_attraction":
      tripDriverScore = 45;
      break;
    case "secondary_attraction":
      tripDriverScore = 22;
      break;
    case "experience_area":
      tripDriverScore = 28;
      break;
    case "amenity":
      utilityPenalty = 25;
      break;
    case "transport_utility":
      utilityPenalty = 40;
      break;
    case "admin_area":
      break;
  }

  return {
    nodeKind,
    placeClass,
    primaryType: normalized.primaryType,
    prominenceScore,
    tripDriverScore,
    utilityPenalty,
    tierScore: prominenceScore + tripDriverScore - utilityPenalty,
  };
}

export function determineTier(place: GooglePlaceDetailsInput): 1 | 2 | 3 | null {
  const { nodeKind, placeClass, prominenceScore, tierScore } = computeTierScore(place);

  if (nodeKind === "country" || nodeKind === "state") {
    return null;
  }

  if (nodeKind === "city") {
    return 1;
  }

  if (placeClass === "transport_utility" || placeClass === "amenity") {
    return 3;
  }

  if (placeClass === "major_attraction") {
    return prominenceScore >= 18 ? 2 : 3;
  }

  if (placeClass === "experience_area") {
    return prominenceScore >= 14 ? 2 : 3;
  }

  if (placeClass === "secondary_attraction") {
    return tierScore >= 40 ? 2 : 3;
  }

  return 3;
}

export function computePopularityScore(place: GooglePlaceDetailsInput) {
  const normalized = normalizeGooglePlace(place);
  return scoreReviewVolume(normalized.userRatingsTotal) +
    scoreRating(normalized.rating);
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

export function enrichPlaceDetails(
  place: GooglePlaceDetailsInput,
): EnrichedPlaceDetails {
  const normalized = normalizeGooglePlace(place);
  const classification = computeTierScore(place);
  const tier = determineTier(place);
  const hierarchy = buildHierarchyDescriptors(place);
  const nodeKind = classification.nodeKind;
  const placeClass = classification.placeClass;
  const issues: string[] = [];

  if (!normalized.name) {
    issues.push("Missing place name");
  }

  if (nodeKind === "place" && !normalized.googlePlaceId) {
    issues.push("Missing Google place id for place node");
  }

  if (
    (nodeKind === "place" || nodeKind === "city") &&
    (normalized.latitude == null || normalized.longitude == null)
  ) {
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
      locality_name: normalized.geographicLabels.locality,
      anchor_city_name: normalized.geographicLabels.city,
      state: normalized.geographicLabels.state,
      country: normalized.geographicLabels.country,
      rating: normalized.rating,
      popularity_score: computePopularityScore(place),
      node_kind: nodeKind,
      place_class: placeClass,
      primary_type: classification.primaryType,
      user_ratings_total: normalized.userRatingsTotal,
      is_anchor: nodeKind === "city",
      anchor_source: nodeKind === "city" ? "derived" : null,
      photo_reference: normalized.photoReference,
    },
    hierarchy,
    parentRequirement,
    geographicLabels: normalized.geographicLabels,
    classification,
    issues,
    isValid: issues.length === 0,
  };
}
