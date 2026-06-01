# Session Handoff
_Generated: 2026-06-02_

## Goal

Complete and verify the auth + user system for Ghoomii (Spec 05). This session focused on debugging and fixing the full signup → onboarding → home flow that was already coded but not working.

---

## Current State

**Auth flow is fully working end-to-end.**

- Signup → onboarding (3 pages) → home ✓
- Login → home (skips onboarding for returning users) ✓
- Logout (Profile screen "Sign Out" button) → login screen ✓
- Onboarding: single-select home city, multi-select travel style (max 3), multi-select persona ✓
- Skip for Now and Let's Go both navigate correctly ✓
- `handle_new_user` trigger creates `user_profiles` row on signup ✓

**Debug print still in router** — remove before merging:
`mobile/lib/core/router/app_router.dart` — `_redirect` function has a `debugPrint('[redirect] ...')` line that was added for diagnosis. Remove it.

---

## Files Being Edited

- `mobile/lib/core/router/app_router.dart` — added `refresh()` method to `GoRouterAuthNotifier`; added debug print in `_redirect` (**remove the debugPrint**)
- `mobile/lib/main.dart` — added `ref.listen(userProfileProvider, ...)` in `build` to re-trigger router when profile loads; added `auth_providers.dart` import
- `mobile/lib/features/onboarding/onboarding_flow.dart` — multi-select styles/personas, single city, fixed `_saveAndFinish` to use `Supabase.instance.client.auth.currentUser` + `ref.invalidate(userProfileProvider)` before navigating
- `mobile/lib/models/user_models.dart` — `travelStyle` and `travelPersona` changed from `String?` to `List<String>?`
- `mobile/lib/services/user_profile_service.dart` — `saveOnboardingData` accepts `List<String>?` for style/persona
- `mobile/lib/features/profile/profile_screen.dart` — preference chips changed from single value to `Wrap` of list items
- `supabase/migrations/20260601_auth_user_profiles.sql` — added `SET search_path = public` to `handle_new_user` function (critical bug fix)
- `supabase/migrations/20260602_onboarding_multiselect.sql` — new migration: `travel_style` and `travel_persona` changed from `text` to `text[]`

---

## What We Tried That Failed

- **`ref.read(currentUserProvider)` in `_saveAndFinish`** — `currentUserProvider` reads from `authStateProvider` (a StreamProvider). Right after signup the stream hasn't emitted yet, so it returns null and the function exits early. Fixed by reading directly from `Supabase.instance.client.auth.currentUser`.

- **Router redirect firing too early** — On signup, the auth state change fires immediately, redirect runs, but `userProfileProvider` is still `AsyncLoading` so `.value` is null, `profile != null` is false, user falls through to home without hitting onboarding. Fixed by adding `ref.listen(userProfileProvider, ...)` in `GhoomiiApp.build` to call `_authNotifier.refresh()` when profile data arrives.

- **Redirect loop after completing onboarding** — After `completeOnboarding()`, `context.goNamed('home')` ran but the cached `userProfileProvider` still had `onboarding_complete = false`, causing the redirect to immediately send the user back to onboarding. Fixed by calling `ref.invalidate(userProfileProvider)` before navigating.

- **`handle_new_user` trigger: "database error saving new user"** — Trigger runs in the `auth` schema context. Without `SET search_path = public`, it can't find the `user_profiles` table (which is in `public`). Fixed by adding `SET search_path = public` to the function definition.

---

## Next Step

**Remove the debug print** from `mobile/lib/core/router/app_router.dart` in `_redirect`:
```dart
debugPrint('[redirect] loc=$loc profileState=...');  // delete this line
```

Then commit all auth work to `dev` and move to the next feature. Candidates:
- Trip auto-save after generation (writes to `trips` + `itinerary_json` on `TripService.generateItinerary`)
- "Continue Trip" on home screen (reads saved trips from `savedTripsProvider`)
- Memory saving on `LocationReachedScreen`

---

## Additional Context

- `supabase db reset` must be run to apply the two new migrations before testing on a fresh DB
- `travel_style` and `travel_persona` are now `text[]` columns — the Supabase Flutter client serialises `List<String>` directly, no manual JSON needed
- The onboarding city search hits the `autocomplete` edge function — needs `supabase functions serve` running to work; skipping city is fine without it
- `types/database.types.ts` has NOT been regenerated after the new migrations — run `supabase gen types typescript --local 2>/dev/null > types/database.types.ts` if any TS edge function touches `user_profiles`
