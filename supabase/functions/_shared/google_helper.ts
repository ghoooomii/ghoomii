export interface GoogleAddressComponent {
  long_name: string;
  short_name: string;
  types: string[];
}

export type GeographicLabels = {
  locality: string | null;
  city: string | null;
  cityCandidates: string[];
  state: string | null;
  country: string | null;
};

export function extractAddressComponent(
  components: GoogleAddressComponent[],
  type: string,
): string | null {
  const match = components.find((c) => c.types.includes(type));
  return match?.long_name ?? null;
}

function uniqueNonEmpty(values: Array<string | null | undefined>) {
  const seen = new Set<string>();
  const result: string[] = [];

  for (const value of values) {
    const trimmed = value?.trim();

    if (!trimmed) {
      continue;
    }

    const normalized = trimmed.toLowerCase();

    if (seen.has(normalized)) {
      continue;
    }

    seen.add(normalized);
    result.push(trimmed);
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

  const cityCandidates = uniqueNonEmpty([
    postalTown,
    localityFromComponents,
    subDistrict,
    fallback.broaderCity,
    district,
    fallback.locality,
  ]);

  return {
    locality: locality ?? fallback.locality,
    city: cityCandidates[0] ?? null,
    cityCandidates,
    state: state ?? fallback.state,
    country: country ?? fallback.country,
  };
}
