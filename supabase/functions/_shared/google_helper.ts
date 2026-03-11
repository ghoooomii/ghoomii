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

export function parseCityStateCountry(components: GoogleAddressComponent[]) {
    const city = extractAddressComponent(components, "locality") ??
        extractAddressComponent(components, "sublocality") ??
        extractAddressComponent(components, "administrative_area_level_2");

    const state = extractAddressComponent(
        components,
        "administrative_area_level_1",
    );

    const country = extractAddressComponent(components, "country");

    return { city, state, country };
}
