# Spec 05: Auth & User System

## Overview

Adds full authentication and a user identity layer to Ghoomii. Users can sign up and log in via **email/password** (active at launch). **Google OAuth**, **Phone OTP**, and **Apple Sign In** are built into the service layer but hidden in the UI until external providers are configured. After signup, users are routed through a **3-screen onboarding flow** (Home City → Travel Style → Travel Persona) that is **skippable at any point** — preferences are captured progressively, not as a gate. Trips auto-save on successful generation and are scoped to the authenticated user. Profile screen is replaced with a live, data-driven view.

---

## Depends On

- Spec 03 (trip planning Flutter screens) — `TripService.generateItinerary()` is the call site where auto-save hooks in
- `trips` table (initial schema migration) — already has `user_id uuid references auth.users(id)`
- Supabase project with Auth enabled (Email provider on by default; Google OAuth requires dashboard config)

---

## What Is Not In This Spec

| Feature | Status |
|---|---|
| Memories / Scrapbook | Deferred — user-specific, built in a later spec |
| Social feeds, followers, following | Future scope — DB designed today to support it cheaply |
| Trip sharing (share link / deep link) | Future scope |
| Preference-driven trip generation | Deferred — fields captured, not wired to `trip_generate` yet |
| Google OAuth UI | Built in service layer, hidden until Google Cloud Console + Supabase dashboard configured |
| Phone OTP UI | Built in service layer, hidden in login screen |
| Apple Sign In UI | Built in service layer, hidden until Apple Developer config done |
| Push notifications | Out of scope |
| Avatar upload | Deferred — use Google photo URL or placeholder for MVP |

---

## Database Changes

### New Table: `user_profiles`

```sql
create table user_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  avatar_url text,
  age integer,
  home_city text,
  home_city_place_id uuid references places(id) on delete set null,
  travel_style text check (travel_style in (
    'adventure', 'relaxed', 'cultural', 'foodie', 'nature', 'spiritual'
  )),
  travel_persona text check (travel_persona in (
    'solo', 'couple', 'family', 'group'
  )),
  preferences jsonb,
  onboarding_complete boolean not null default false,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
```

**Design notes:**
- `id` mirrors `auth.users.id` — one profile per user, created automatically via DB trigger on signup.
- `travel_style` and `travel_persona` are `null` if user skipped onboarding — `trip_generate` uses its existing defaults (8hr day budget, balanced scoring) when preferences are absent.
- `preferences jsonb` is a catch-all for future preference keys (pace, budget, interests, etc.) — add new keys without migrations.
- `home_city_place_id` nullable FK to `places` — set when user picks a city from autocomplete; `home_city` stores the display string as a fallback.

### Auto-create Profile on Signup (DB trigger)

```sql
create or replace function handle_new_user()
returns trigger language plpgsql security definer as $$
begin
  insert into user_profiles (id, display_name)
  values (
    new.id,
    coalesce(
      new.raw_user_meta_data->>'display_name',
      split_part(new.email, '@', 1)
    )
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();
```

Fires for all auth methods (email, Google, phone, Apple). No Flutter-side profile creation needed.

### `trips` Table Changes

```sql
alter table trips
  add column status text not null default 'draft'
    check (status in ('draft', 'upcoming', 'active', 'completed')),
  add column title text,
  add column root_place_id uuid references places(id) on delete set null,
  add column total_days integer,
  add column start_date date,
  add column end_date date,
  add column itinerary_json jsonb,
  add column visibility text not null default 'private'
    check (visibility in ('private', 'public'));
```

**`visibility` column:** Defaults to `'private'`. MVP RLS only exposes a user's own rows so this has no functional effect yet. When social features launch, RLS policies are updated to also allow `SELECT WHERE visibility = 'public'` — no data migration, no schema change.

**`status` semantics:**
| Status | Meaning |
|---|---|
| `draft` | Auto-saved on generation; no start date set |
| `upcoming` | Start date set, trip hasn't begun |
| `active` | Trip is currently in progress |
| `completed` | End date passed or user manually marked complete |

`itinerary_json` stores the raw `trip_generate` response (`{ days: [...], unscheduled: [...] }`). `trip_stops` / `trip_segments` tables are not used yet — normalization is future work.

### RLS Policies

```sql
-- user_profiles: users own their own row
alter table user_profiles enable row level security;

create policy "users can read own profile"
  on user_profiles for select using (auth.uid() = id);

create policy "users can update own profile"
  on user_profiles for update using (auth.uid() = id);

-- trips: users own their own trips (MVP: private only)
alter table trips enable row level security;

create policy "users can read own trips"
  on trips for select using (auth.uid() = user_id);

create policy "users can insert own trips"
  on trips for insert with check (auth.uid() = user_id);

create policy "users can update own trips"
  on trips for update using (auth.uid() = user_id);

create policy "users can delete own trips"
  on trips for delete using (auth.uid() = user_id);
```

Edge Functions continue running with `verify_jwt = false` (backend utility calls). Trip-saving from Flutter passes the user JWT; RLS enforces ownership.

---

## Flutter Architecture

### New Package Dependencies

```yaml
supabase_flutter: ^2.x        # Supabase client + auth
sign_in_with_apple: ^6.x      # Apple Sign In (built, hidden in UI)
# google_sign_in: ^6.x        # deferred — add when Google Cloud Console configured
```

### Supabase Initialization (`main.dart`)

```dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );
  runApp(const ProviderScope(child: GhoomiiApp()));
}
```

Supabase URL and anon key go in `lib/core/config/app_config.dart` (new file, separate from `api_config.dart`).

### Service Layer

**`lib/services/auth_service.dart`**

```
signUpWithEmail(email, password, displayName) → User
signInWithEmail(email, password) → User
signInWithGoogle() → User         // built, not exposed in UI (deferred)
signInWithApple() → User          // built, not exposed in UI
signInWithPhone(phone) → void     // sends OTP, not exposed in UI
verifyOtp(phone, token) → User    // not exposed in UI
signOut() → void
get currentUser → User?
get accessToken → String?
```

No screen touches `supabase.auth` directly. All auth goes through this class.

**`lib/services/user_profile_service.dart`**

```
fetchProfile(userId) → UserProfile
updateProfile(userId, fields) → UserProfile
saveOnboardingData(userId, {homeCity?, homeCityPlaceId?, travelStyle?, travelPersona?}) → void
completeOnboarding(userId) → void   // sets onboarding_complete = true
```

Called by onboarding whether user fills everything in or skips — `completeOnboarding` is always called at the end so the router guard doesn't fire again.

**`lib/services/trip_persistence_service.dart`**

```
saveTrip({userId, title, rootPlaceId, days, itineraryJson}) → String tripId
fetchUserTrips(userId) → List<SavedTrip>
updateTripStatus(tripId, status) → void
deleteTrip(tripId) → void
```

### Riverpod Providers (`lib/core/providers/auth_providers.dart`)

```dart
// Streams Supabase auth state
final authStateProvider = StreamProvider<AuthState>((ref) =>
  Supabase.instance.client.auth.onAuthStateChange);

// Derived: current user
final currentUserProvider = Provider<User?>((ref) =>
  ref.watch(authStateProvider).valueOrNull?.session?.user);

// User profile — fetched after auth
final userProfileProvider = FutureProvider<UserProfile?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return UserProfileService.fetchProfile(user.id);
});
```

### HTTP Service Updates

Both `TripService` and `LocationService` add the auth token to every request:

```dart
static Map<String, String> get _headers => {
  'Content-Type': 'application/json',
  if (AuthService.accessToken != null)
    'Authorization': 'Bearer ${AuthService.accessToken}',
};
```

---

## Auth Flows

### Screen Map

```
App start
  └─ authStateProvider
       ├─ no session → /login
       └─ session exists
            ├─ onboarding_complete = false → /onboarding
            └─ onboarding_complete = true  → /  (home)

/login
  ├─ email + password → signInWithEmail → router redirect
  └─ "Don't have an account?" → /signup

/signup
  └─ display name + email + password → signUpWithEmail → /onboarding

/onboarding  (skippable — "Skip for Now" on every page)
  ├─ Page 1: Home City
  ├─ Page 2: Travel Style
  ├─ Page 3: Travel Persona + "Let's Go" CTA
  └─ Any skip or final CTA → saveOnboardingData (partial) + completeOnboarding → /
```

### Router Guard

```dart
redirect: (context, state) {
  final session = ref.read(authStateProvider).valueOrNull?.session;
  final isAuthRoute = ['/login', '/signup'].contains(state.matchedLocation);
  final isOnboarding = state.matchedLocation.startsWith('/onboarding');

  if (session == null) {
    return isAuthRoute ? null : '/login';
  }
  final profile = ref.read(userProfileProvider).valueOrNull;
  if (profile != null && !profile.onboardingComplete && !isOnboarding) {
    return '/onboarding';
  }
  if (isAuthRoute) return '/';
  return null;
},
```

---

## Screens

### `/login` — LoginScreen

- Ghoomii logo + tagline
- Email + Password fields
- "Forgot password?" → `supabase.auth.resetPasswordForEmail` (deep link handling is future work)
- "Sign In" button
- ~~"Continue with Google"~~ hidden (deferred — needs Google Cloud Console config)
- ~~"Continue with Apple"~~ hidden
- ~~"Continue with Phone"~~ hidden
- "Don't have an account? **Sign up**" → `/signup`

### `/signup` — SignupScreen

- Display Name + Email + Password + Confirm Password fields
- "Create Account" button
- "Already have an account? **Sign in**" → `/login`
- Inline validation; snackbar for Supabase errors

### `/onboarding` — OnboardingFlow

`PageView` with 3 pages. Progress dots at top. **"Skip for Now" link top-right on every page.**

Skipping at any point: saves whatever data has been filled so far, calls `completeOnboarding()`, routes to `/`. User can fill remaining preferences later in Profile → Settings.

**Page 1 — Home City**
- "Where do you call home?"
- Autocomplete search (reuses `LocationService.autocomplete`)
- Selected city shown as chip
- "Next →" / "Skip for Now"

**Page 2 — Travel Style**
- "How do you like to travel?"
- 2×3 grid of selectable tiles:

| Value | Label | Icon |
|---|---|---|
| `adventure` | Adventure | terrain |
| `relaxed` | Relaxed | beach_access |
| `cultural` | Cultural | museum |
| `foodie` | Foodie | restaurant |
| `nature` | Nature | park |
| `spiritual` | Spiritual | self_improvement |

- Single select
- "Next →" / "Skip for Now"

**Page 3 — Travel Persona**
- "Who do you usually travel with?"
- 4 large selectable cards:

| Value | Label | Description |
|---|---|---|
| `solo` | Solo Explorer | "Just me and the road" |
| `couple` | Couple | "Travel makes us closer" |
| `family` | Family | "Creating memories together" |
| `group` | Group | "Better with the squad" |

- "Let's Go →" CTA (or "Skip for Now" → same action)

### `/profile` — ProfileScreen (rewrite)

Strip the placeholder social stats (followers/following — those are future). Replace with:

- Avatar (Google photo URL if Google auth, else placeholder)
- Display name + home city
- Travel style chip + travel persona chip (tappable → settings)
- Stats row: **Trips** count | **Places Visited** count
- **My Trips** list — `SavedTrip` cards (status badge, title, day count)
  - Tapping a card → `/itinerary` with hydrated `ItineraryScreenArgs`
- "Edit Profile" → bottom sheet (display name, age, home city)
- "Sign Out" button (destructive)
- Achievements section — keep visual, placeholder data for now

---

## Trip Auto-Save

Hooked into `TripService.generateItinerary()` after a successful response:

```dart
final userId = AuthService.currentUser?.id;
if (userId != null) {
  await TripPersistenceService.saveTrip(
    userId: userId,
    title: '$destinationName · $days Days',
    rootPlaceId: rootPlaceId,
    days: days,
    itineraryJson: decoded,
  ).catchError((_) {}); // silent failure — user still gets their itinerary
}
```

Silent failure is intentional. The UI always receives the generated itinerary regardless of DB save outcome.

Re-hydrating a saved trip: `TripItinerary.fromJson(savedTrip.itineraryJson)`.

### My Trips on Home Screen

Replace hardcoded `TripCard` list in `HomeContent._buildContinueTripsSection` with live data via `TripPersistenceService.fetchUserTrips`. Show draft + upcoming + active trips. Completed trips surface in the Memories tab (future spec).

---

## New Routes

| Route | Screen | Guard |
|---|---|---|
| `/login` | LoginScreen | Public |
| `/signup` | SignupScreen | Public |
| `/onboarding` | OnboardingFlow | Authenticated only |

All existing routes become protected — unauthenticated users are redirected to `/login`.

---

## New Models

**`lib/models/user_models.dart`**
```dart
class UserProfile {
  final String id;
  final String displayName;
  final String? avatarUrl;
  final int? age;
  final String? homeCity;
  final String? homeCityPlaceId;
  final String? travelStyle;
  final String? travelPersona;
  final Map<String, dynamic>? preferences;
  final bool onboardingComplete;
}
```

**`lib/models/saved_trip.dart`**
```dart
class SavedTrip {
  final String id;
  final String? title;
  final String? rootPlaceId;
  final String status;
  final int? totalDays;
  final DateTime? startDate;
  final DateTime? endDate;
  final Map<String, dynamic>? itineraryJson;
  final String visibility;   // 'private' | 'public'
  final DateTime createdAt;
}
```

---

## Files Created / Modified

### New files
| File | Purpose |
|---|---|
| `supabase/migrations/20260519_auth_user_profiles.sql` | user_profiles + trigger + trips columns + RLS |
| `mobile/lib/core/config/app_config.dart` | Supabase URL + anon key |
| `mobile/lib/core/providers/auth_providers.dart` | authStateProvider, currentUserProvider, userProfileProvider |
| `mobile/lib/services/auth_service.dart` | All auth operations |
| `mobile/lib/services/user_profile_service.dart` | Profile CRUD + onboarding save |
| `mobile/lib/services/trip_persistence_service.dart` | Trip save / fetch / update |
| `mobile/lib/models/user_models.dart` | UserProfile |
| `mobile/lib/models/saved_trip.dart` | SavedTrip |
| `mobile/lib/features/auth/login_screen.dart` | Login UI |
| `mobile/lib/features/auth/signup_screen.dart` | Signup UI |
| `mobile/lib/features/onboarding/onboarding_flow.dart` | 3-page onboarding (skippable) |

### Modified files
| File | Change |
|---|---|
| `mobile/pubspec.yaml` | Add supabase_flutter, sign_in_with_apple |
| `mobile/lib/main.dart` | Supabase.initialize() |
| `mobile/lib/core/router/app_router.dart` | /login, /signup, /onboarding routes + redirect guard |
| `mobile/lib/features/profile/profile_screen.dart` | Live data, strip placeholder social stats |
| `mobile/lib/features/home/home_screen.dart` | Live SavedTrip list |
| `mobile/lib/services/trip_service.dart` | Auth header + auto-save |
| `mobile/lib/services/location_service.dart` | Auth header |

---

## Open Questions / Future Decisions

1. **Preference-driven trip generation** — `travelStyle` and `travelPersona` are stored but `trip_generate` ignores them for now. Future spec will add optional params to `trip_generate` that influence spoke scoring and day pacing.

2. **Trip status transitions** — trips auto-save as `draft`. Setting `upcoming` (date picker in itinerary screen) and `active`/`completed` (time-based or user-triggered) are future work.

3. **Password reset deep links** — `resetPasswordForEmail` works but the redirect URL handling (Universal Links on iOS, App Links on Android) needs manifest setup. Stub the button, full flow is future work.

4. **Google OAuth (deferred)** — service method `signInWithGoogle()` is built but not wired to UI. To activate later:
   - Add `google_sign_in: ^6.x` to `pubspec.yaml`
   - Add `google-services.json` (Android) + `GoogleService-Info.plist` (iOS)
   - Register SHA-1 fingerprint in Google Cloud Console
   - Register OAuth client ID in Supabase dashboard → Auth → Providers → Google
   - Un-hide the "Continue with Google" button in `login_screen.dart`

5. **Public trips feed** — `visibility` column is ready. When social launches: update RLS to allow `SELECT WHERE visibility = 'public'`, add a feed query, add a toggle in the itinerary screen. No schema changes needed.

6. **Memories** — completed trips (status = `completed`) will surface in MemoriesScreen in a future spec. The `itinerary_json` blob already has everything needed for the scrapbook view.
