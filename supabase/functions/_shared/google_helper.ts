export interface GoogleAddressComponent {
  long_name: string;
  short_name: string;
  types: string[];
}

export type GeographicLabels = {
  locality: string | null;
  city: string | null;
  citySource: CityCandidateSource | null;
  cityCandidates: CityCandidate[];
  state: string | null;
  country: string | null;
};

export type CityCandidateSource =
  | "postal_town"
  | "locality"
  | "admin_level_3"
  | "formatted_broader_city"
  | "district"
  | "formatted_locality";

export type CityCandidate = {
  name: string;
  source: CityCandidateSource;
};

export function extractAddressComponent(
  components: GoogleAddressComponent[],
  type: string,
): string | null {
  const match = components.find((c) => c.types.includes(type));
  return match?.long_name ?? null;
}

function uniqueCityCandidates(values: Array<CityCandidate | null>) {
  const seen = new Set<string>();
  const result: CityCandidate[] = [];

  for (const value of values) {
    const trimmed = value?.name?.trim();

    if (!trimmed) {
      continue;
    }

    const normalized = trimmed.toLowerCase();

    if (seen.has(normalized)) {
      continue;
    }

    seen.add(normalized);
    result.push({
      name: trimmed,
      source: value!.source,
    });
  }

  return result;
}

function parseFormattedAddress(
  formattedAddress: string | null | undefined,
  placeName?: string | null,
) {
  if (!formattedAddress) {
    return {
      locality: null,
      broaderCity: null,
      state: null,
      country: null,
    };
  }

  const parts = formattedAddress
    .split(",")
    .map((part) => part.trim())
    .filter(Boolean);

  if (parts.length === 0) {
    return {
      locality: null,
      broaderCity: null,
      state: null,
      country: null,
    };
  }

  const country = parts.at(-1) ?? null;
  const state = parts.length >= 2 ? parts.at(-2) ?? null : null;
  const firstPart = parts[0] ?? null;
  const penultimateCity = parts.length >= 3 ? parts.at(-3) ?? null : null;

  const locality = firstPart && firstPart !== placeName ? firstPart : null;
  const broaderCity = penultimateCity && penultimateCity !== placeName
    ? penultimateCity
    : parts.length >= 4
    ? parts.at(-4) ?? null
    : locality;

  return {
    locality,
    broaderCity,
    state,
    country,
  };
}

export function parseCityStateCountry(
  components: GoogleAddressComponent[],
  formattedAddress?: string | null,
  placeName?: string | null,
): GeographicLabels {
  const locality = extractAddressComponent(components, "sublocality") ??
    extractAddressComponent(components, "sublocality_level_1") ??
    extractAddressComponent(components, "locality") ??
    extractAddressComponent(components, "postal_town") ??
    extractAddressComponent(components, "administrative_area_level_3");

  const localityFromComponents = extractAddressComponent(components, "locality");
  const postalTown = extractAddressComponent(components, "postal_town");
  const district = extractAddressComponent(
    components,
    "administrative_area_level_2",
  );
  const subDistrict = extractAddressComponent(
    components,
    "administrative_area_level_3",
  );
  const state = extractAddressComponent(
    components,
    "administrative_area_level_1",
  );
  const country = extractAddressComponent(components, "country");
  const fallback = parseFormattedAddress(formattedAddress, placeName);

  const cityCandidates = uniqueCityCandidates([
    postalTown ? { name: postalTown, source: "postal_town" } : null,
    localityFromComponents
      ? { name: localityFromComponents, source: "locality" }
      : null,
    subDistrict ? { name: subDistrict, source: "admin_level_3" } : null,
    fallback.broaderCity
      ? { name: fallback.broaderCity, source: "formatted_broader_city" }
      : null,
    district ? { name: district, source: "district" } : null,
    fallback.locality
      ? { name: fallback.locality, source: "formatted_locality" }
      : null,
  ]);

  return {
    locality: locality ?? fallback.locality,
    city: cityCandidates[0]?.name ?? null,
    citySource: cityCandidates[0]?.source ?? null,
    cityCandidates,
    state: state ?? fallback.state,
    country: country ?? fallback.country,
  };
}
