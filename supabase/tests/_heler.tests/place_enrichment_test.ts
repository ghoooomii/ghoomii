import { assertEquals, assertFalse, assertStrictEquals } from "jsr:@std/assert";

import {
  buildHierarchyDescriptors,
  computePopularityScore,
  computeTierScore,
  determineTier,
  enrichPlaceDetails,
} from "../../supabase/functions/_shared/place_enrichment.ts";
import { parseCityStateCountry } from "../../supabase/functions/_shared/google_helper.ts";

Deno.test("determineTier marks localities as tier 1 cities", () => {
  const result = enrichPlaceDetails({
    place_id: "city-1",
    name: "Kullu",
    formatted_address: "Kullu, Himachal Pradesh, India",
    types: ["locality", "political"],
    rating: 4.2,
    geometry: {
      location: {
        lat: 31.9579,
        lng: 77.1095,
      },
    },
    address_components: [
      { long_name: "Kullu", short_name: "Kullu", types: ["locality"] },
      {
        long_name: "Himachal Pradesh",
        short_name: "HP",
        types: ["administrative_area_level_1"],
      },
      { long_name: "India", short_name: "IN", types: ["country"] },
    ],
  });

  assertStrictEquals(result.normalized.node_kind, "city");
  assertStrictEquals(result.normalized.place_class, "city_anchor");
  assertStrictEquals(result.normalized.tier, 1);
  assertEquals(result.parentRequirement.nodeKind, "state");
  assertEquals(result.parentRequirement.name, "Himachal Pradesh");
});

Deno.test("major attractions become tier 2 when they have prominence", () => {
  const input = {
    place_id: "poi-1",
    name: "Museum of Art",
    formatted_address: "Museum of Art, Delhi, India",
    types: ["museum", "point_of_interest"],
    rating: 4.8,
    user_ratings_total: 3200,
    geometry: {
      location: {
        lat: 28.61,
        lng: 77.2,
      },
    },
  };
  const score = computeTierScore(input);

  assertStrictEquals(score.nodeKind, "place");
  assertStrictEquals(score.placeClass, "major_attraction");
  assertEquals(score.primaryType, "museum");
  assertEquals(score.prominenceScore, 42);
  assertEquals(score.tripDriverScore, 45);
  assertEquals(score.utilityPenalty, 0);
  assertEquals(score.tierScore, 87);
  assertStrictEquals(determineTier(input), 2);
});

Deno.test("supporting utility POIs stay tier 3", () => {
  const result = enrichPlaceDetails({
    place_id: "poi-utility-1",
    name: "Hadimba Devi Temple Parking",
    formatted_address: "Siyal, Manali, Himachal Pradesh, India",
    types: ["parking", "point_of_interest"],
    rating: 4.3,
    user_ratings_total: 180,
    geometry: {
      location: {
        lat: 32.248,
        lng: 77.181,
      },
    },
    address_components: [
      { long_name: "Manali", short_name: "Manali", types: ["locality"] },
      {
        long_name: "Himachal Pradesh",
        short_name: "HP",
        types: ["administrative_area_level_1"],
      },
      { long_name: "India", short_name: "IN", types: ["country"] },
    ],
  });

  assertStrictEquals(result.normalized.place_class, "transport_utility");
  assertStrictEquals(result.normalized.tier, 3);
});

Deno.test("low-prominence attractions stay tier 3", () => {
  const result = enrichPlaceDetails({
    place_id: "poi-secondary-1",
    name: "Small Hill Viewpoint",
    formatted_address: "Small Hill Viewpoint, Kullu, Himachal Pradesh, India",
    types: ["tourist_attraction", "point_of_interest"],
    rating: 4.4,
    user_ratings_total: 18,
    geometry: {
      location: {
        lat: 31.95,
        lng: 77.11,
      },
    },
    address_components: [
      { long_name: "Kullu", short_name: "Kullu", types: ["locality"] },
      {
        long_name: "Himachal Pradesh",
        short_name: "HP",
        types: ["administrative_area_level_1"],
      },
      { long_name: "India", short_name: "IN", types: ["country"] },
    ],
  });

  assertStrictEquals(result.normalized.place_class, "secondary_attraction");
  assertStrictEquals(result.normalized.tier, 3);
});

Deno.test("buildHierarchyDescriptors returns country, state, and city chain for place nodes", () => {
  const hierarchy = buildHierarchyDescriptors({
    place_id: "poi-2",
    name: "Hadimba Temple",
    formatted_address: "Hadimba Temple, Manali, Himachal Pradesh, India",
    types: ["tourist_attraction", "place_of_worship"],
    rating: 4.7,
    geometry: {
      location: {
        lat: 32.2396,
        lng: 77.1887,
      },
    },
    address_components: [
      { long_name: "Manali", short_name: "Manali", types: ["locality"] },
      {
        long_name: "Himachal Pradesh",
        short_name: "HP",
        types: ["administrative_area_level_1"],
      },
      { long_name: "India", short_name: "IN", types: ["country"] },
    ],
  });

  assertEquals(
    hierarchy.map((entry) => `${entry.nodeKind}:${entry.name}`),
    ["country:India", "state:Himachal Pradesh", "city:Manali"],
  );
});

Deno.test("geographic parsing keeps micro-locality separate from anchor city", () => {
  const labels = parseCityStateCountry(
    [
      { long_name: "Kharal", short_name: "Kharal", types: ["locality"] },
      {
        long_name: "Kullu",
        short_name: "Kullu",
        types: ["postal_town"],
      },
      {
        long_name: "Kullu",
        short_name: "Kullu",
        types: ["administrative_area_level_2"],
      },
      {
        long_name: "Himachal Pradesh",
        short_name: "HP",
        types: ["administrative_area_level_1"],
      },
      { long_name: "India", short_name: "IN", types: ["country"] },
    ],
    "Bijli Mahadev, Kharal, Kullu, Himachal Pradesh, India",
    "Bijli Mahadev",
  );

  assertEquals(labels.locality, "Kharal");
  assertEquals(labels.city, "Kullu");
  assertEquals(labels.citySource, "postal_town");
  assertEquals(labels.cityCandidates[0]?.name, "Kullu");
});

Deno.test("administrative districts do not become city nodes by themselves", () => {
  const result = enrichPlaceDetails({
    place_id: "district-1",
    name: "Kullu District",
    formatted_address: "Kullu, Himachal Pradesh, India",
    types: ["administrative_area_level_2", "political"],
    address_components: [
      {
        long_name: "Kullu",
        short_name: "Kullu",
        types: ["administrative_area_level_2"],
      },
      {
        long_name: "Himachal Pradesh",
        short_name: "HP",
        types: ["administrative_area_level_1"],
      },
      { long_name: "India", short_name: "IN", types: ["country"] },
    ],
  });

  assertStrictEquals(result.normalized.node_kind, "place");
  assertStrictEquals(result.normalized.place_class, "secondary_attraction");
  assertStrictEquals(result.normalized.tier, 3);
});

Deno.test("fallback parsing populates geographic labels when address components are missing", () => {
  const result = enrichPlaceDetails({
    place_id: "poi-3",
    name: "Gateway Arch",
    formatted_address: "Gateway Arch, St. Louis, Missouri, United States",
    types: ["tourist_attraction"],
    rating: 4.5,
    user_ratings_total: 2000,
    geometry: {
      location: {
        lat: 38.6247,
        lng: -90.1848,
      },
    },
  });

  assertEquals(result.geographicLabels.city, "St. Louis");
  assertEquals(result.geographicLabels.locality, null);
  assertEquals(result.geographicLabels.state, "Missouri");
  assertEquals(result.geographicLabels.country, "United States");
  assertEquals(computePopularityScore({ rating: 4.5, user_ratings_total: 2000 }), 34);
});

Deno.test("invalid place nodes surface issues instead of pretending they are valid", () => {
  const result = enrichPlaceDetails({
    name: "Unknown Spot",
    formatted_address: "Unknown Spot, Somewhere, India",
    types: ["tourist_attraction"],
  });

  assertFalse(result.isValid);
  assertEquals(result.issues, [
    "Missing Google place id for place node",
    "Missing coordinates for place or city node",
  ]);
});
