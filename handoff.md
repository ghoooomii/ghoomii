# Session Handoff
_Generated: 2026-05-19_

## Goal

Design and implement the full auth & user system for Ghoomii — a Flutter + Supabase travel app. This includes Supabase-based authentication (email/password + Google OAuth active at launch; phone OTP + Apple Sign In built but hidden in UI), a user profile system, mandatory-but-skippable onboarding (Home City → Travel Style → Travel Persona), trip auto-save on generation, a live profile screen, and a GoRouter auth guard. The full spec has been written and agreed upon. Nothing has been built yet — this session was purely planning and spec writing.

---

## Current State

**Spec complete. No code written yet.**

- Spec saved at: `.claude/specs/05-auth-and-user-system.md` — fully detailed, ready to implement
- Branch: `dev`
- No `supabase_flutter` package in `pubspec.yaml` yet
- No auth screens exist (`/login`, `/signup`, `/onboarding` routes don't exist)
- No router guard exists
- `trips` table exists but missing: `status`, `visibility`, `itinerary_json`, `title`, `root_place_id`, `total_days`, `start_date`, `end_date` columns
- `user_profiles` table does not exist yet
- Profile screen (`mobile/lib/features/profile/profile_screen.dart`) is a skeleton with placeholder social stats (followers/following) that need to be stripped and replaced with live data

---

## Files Being Edited

None were modified this session. The following will be created/modified when implementation begins:

**New files:**
- `supabase/migrations/20260519_auth_user_profiles.sql`
- `mobile/lib/core/config/app_config.dart`
- `mobile/lib/core/providers/auth_providers.dart`
- `mobile/lib/services/auth_service.dart`
- `mobile/lib/services/user_profile_service.dart`
- `mobile/lib/services/trip_persistence_service.dart`
- `mobile/lib/models/user_models.dart`
- `mobile/lib/models/saved_trip.dart`
- `mobile/lib/features/auth/login_screen.dart`
- `mobile/lib/features/auth/signup_screen.dart`
- `mobile/lib/features/onboarding/onboarding_flow.dart`

**Modified files:**
- `mobile/pubspec.yaml` — add supabase_flutter, google_sign_in, sign_in_with_apple
- `mobile/lib/main.dart` — Supabase.initialize() before runApp
- `mobile/lib/core/router/app_router.dart` — /login, /signup, /onboarding + redirect guard
- `mobile/lib/features/profile/profile_screen.dart` — replace skeleton with live data
- `mobile/lib/features/home/home_screen.dart` — replace hardcoded TripCards with live SavedTrip list
- `mobile/lib/services/trip_service.dart` — add auth header + auto-save after generation
- `mobile/lib/services/location_service.dart` — add auth header

---

## What We Tried That Failed

Nothing — this was a planning-only session. No dead ends.

---

## Next Step

Start implementation in this order:

1. **DB migration** — create `supabase/migrations/20260519_auth_user_profiles.sql`:
   - `user_profiles` table with trigger (see spec for full SQL)
   - `ALTER TABLE trips ADD COLUMN status / title / root_place_id / total_days / start_date / end_date / itinerary_json / visibility`
   - RLS policies on `user_profiles` and `trips`
   - Run `supabase db reset` then `supabase gen types typescript --local 2>/dev/null > types/database.types.ts`

2. **`pubspec.yaml`** — add three packages, run `flutter pub get`

3. **`app_config.dart`** — Supabase URL + anon key (values from `supabase/.env.local`)

4. **`main.dart`** — `Supabase.initialize()` before `runApp`

5. **Service layer** in order: `auth_service.dart` → `auth_providers.dart` → `user_profile_service.dart` → `trip_persistence_service.dart`

6. **Auth screens**: `login_screen.dart`, `signup_screen.dart`

7. **Router guard** + new routes in `app_router.dart`

8. **`onboarding_flow.dart`** — 3-page PageView, skippable at every step

9. **Profile screen** rewrite

10. **Home screen** live trips + auth headers on HTTP services

---

## Additional Context

**Key design decisions (do not reverse without user confirmation):**

- `visibility text DEFAULT 'private'` on `trips` from day one — future social pivot = RLS policy update only, zero schema migration needed
- Onboarding is **skippable at every step** ("Skip for Now" top-right) — progressive disclosure, not a gate. Skipping calls `completeOnboarding()` with partial data so router guard doesn't re-fire
- `preferences jsonb` column on `user_profiles` (not individual enum columns) — future preference keys are just new JSON keys, no migrations
- Phone OTP + Apple Sign In: full methods in `auth_service.dart`, zero UI exposure until external providers are configured
- Auto-save is **silent-fail** — `TripService.generateItinerary` saves to DB after success but `.catchError((_) {})` — user always gets their itinerary even if DB write fails
- `trip_generate` ignores preferences for now — falls back to existing defaults (8hr day budget, balanced scoring) when travelStyle/travelPersona are null
- Profile screen: strip placeholder followers/following stats; replace with Trips count + Places Visited count

**Auth methods at launch:**
| Method | Status |
|---|---|
| Email/password | Active — build full UI |
| Google OAuth | Active — needs Google Cloud Console config (SHA-1 fingerprint + OAuth client ID in Supabase dashboard) |
| Phone OTP | Hidden — service layer only |
| Apple Sign In | Hidden — service layer only |

**Stack reminders:**
- State: Riverpod — `ConsumerWidget` / `ConsumerStatefulWidget`
- Routing: GoRouter named routes — `context.goNamed('login')`, not string literals
- HTTP: `http` package via service files — never call APIs from widgets
- Android emulator localhost: `api_config.dart` resolves to `10.0.2.2` — don't hardcode host
- After any migration: `supabase db reset` + `supabase gen types typescript --local 2>/dev/null > types/database.types.ts`

**Full spec:** `.claude/specs/05-auth-and-user-system.md` — read this before starting. Has all SQL, all Dart snippets, complete screen specs, and the full file list.
