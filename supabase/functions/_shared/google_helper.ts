export interface GoogleAddressComponent {
    long_name: string;
    short_name: string;
    types: string[];
}

export function extractAddressComponent(
    components: GoogleAddressComponent[],
    type: string,
): string | null {
    const match = components.find((c) => c.types.includes(type));

    return match?.long_name ?? null;
}

function parseFormattedAddress(
    formattedAddress: string | null | undefined,
    placeName?: string | null,
) {
    if (!formattedAddress) {
        return { city: null, state: null, country: null };
    }

    const parts = formattedAddress
        .split(",")
        .map((part) => part.trim())
        .filter(Boolean);

    if (parts.length === 0) {
        return { city: null, state: null, country: null };
    }

    const country = parts.at(-1) ?? null;
    const state = parts.length >= 2 ? parts.at(-2) ?? null : null;

    let city = parts.length >= 3 ? parts.at(-3) ?? null : null;

    if (parts.length >= 2 && (!city || city === placeName)) {
        city = parts[0] ?? null;
    }

    if (city === placeName && parts.length >= 2) {
        city = parts[1] ?? null;
    }

    return { city, state, country };
}

export function parseCityStateCountry(
    components: GoogleAddressComponent[],
    formattedAddress?: string | null,
    placeName?: string | null,
) {
    const cityFromComponents = extractAddressComponent(components, "locality") ??
        extractAddressComponent(components, "postal_town") ??
        extractAddressComponent(components, "sublocality") ??
        extractAddressComponent(components, "administrative_area_level_2");

    const state = extractAddressComponent(
        components,
        "administrative_area_level_1",
    );

    const country = extractAddressComponent(components, "country");
    const fallback = parseFormattedAddress(formattedAddress, placeName);

    return {
        city: cityFromComponents ?? fallback.city,
        state: state ?? fallback.state,
        country: country ?? fallback.country,
    };
}
