import { assertEquals, assertFalse, assertStrictEquals } from "jsr:@std/assert";

import {
  buildHierarchyDescriptors,
  computePopularityScore,
  computeTierScore,
  determineTier,
  enrichPlaceDetails,
} from "../../supabase/functions/_shared/place_enrichment.ts";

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
  assertStrictEquals(result.normalized.tier, 1);
  assertEquals(result.parentRequirement.nodeKind, "state");
  assertEquals(result.parentRequirement.name, "Himachal Pradesh");
});

Deno.test("computeTierScore uses type, rating, and geo importance", () => {
  const input = {
    place_id: "poi-1",
    name: "Museum of Art",
    formatted_address: "Museum of Art, Delhi, India",
    types: ["museum", "point_of_interest"],
    rating: 4.8,
    geometry: {
      location: {
        lat: 28.61,
        lng: 77.2,
      },
    },
  };
  const score = computeTierScore(input);

  assertStrictEquals(score.nodeKind, "place");
  assertEquals(score.typeScore, 70);
  assertEquals(score.ratingScore, 48);
  assertEquals(score.geoImportanceScore, 70);
  assertEquals(score.tierScore, 188);
  assertStrictEquals(determineTier(input), 1);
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

Deno.test("fallback parsing populates geographic labels when address components are missing", () => {
  const result = enrichPlaceDetails({
    place_id: "poi-3",
    name: "Gateway Arch",
    formatted_address: "Gateway Arch, St. Louis, Missouri, United States",
    types: ["tourist_attraction"],
    rating: 4.5,
    geometry: {
      location: {
        lat: 38.6247,
        lng: -90.1848,
      },
    },
  });

  assertEquals(result.geographicLabels.city, "St. Louis");
  assertEquals(result.geographicLabels.state, "Missouri");
  assertEquals(result.geographicLabels.country, "United States");
  assertEquals(computePopularityScore({ rating: 4.5 }), 90);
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
