# Future — Place Descriptions & Images

## What This Feature Does

Shows real place descriptions and photos in `LocationDetailsScreen` instead of the "No description available." fallback and the gradient placeholder.

## Implementation Plan

### Backend (`search_places`)

1. Add `editorial_summary,photos` to the `fields` param in `fetchGooglePlaceDetails`.
2. Add `photo_reference?: string` to `GooglePlaceDetailsResult` type.
3. Persist `description` (from `editorial_summary.overview`) into the existing `places.description` column — no migration needed.
4. Add a `photo_reference` column via migration. Store the first photo reference from Google's `photos` array.
5. When returning results, construct a `photo_url` server-side:
   ```
   https://maps.googleapis.com/maps/api/place/photo?maxwidth=800&photo_reference=<ref>&key=<KEY>
   ```
   Return it as a computed field in the response JSON — API key stays server-side.

### Frontend (`LocationDetailsScreen`)

- Replace the gradient placeholder in `_buildSliverAppBar` with a `NetworkImage` using `place["photo_url"]`, with the gradient as a fallback.
- `_buildDescription` already reads `place["description"]` — no change needed once the backend populates it.

## Notes

- Photo references are valid as long as the place exists in Google's system — good enough for this use case.
- Storing images in Supabase Storage would give true permanence but is overkill.
- The `placeDetails` getter in `api_config.dart` (currently 404) is unrelated — don't wire it up for this; extend `search_places` directly.

## When to Do

After the core trip flow is solid, during a UI polish pass.
