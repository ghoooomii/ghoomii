# Plan: Auth & User System (Spec 05)

## Context

Ghoomii has no auth today. All screens are public, trips are not persisted, and the profile screen is a hardcoded skeleton. This plan implements email/password auth via Supabase, user profiles, a 3-step skippable onboarding flow, trip auto-save on generation, and a live profile screen. Google OAuth, Apple Sign In, and Phone OTP are stubbed in the service layer but hidden in the UI.

---

## Pre-implementation Notes (from codebase exploration)

- `trips` already has a `total_days` column — the migration must **not** add it again.
- `trips` already has `user_id uuid NOT NULL references auth.users(id)` — RLS can be enabled immediately.
- No Riverpod providers exist yet — auth providers will be the first real usage.
- GoRouter has no `redirect` today — adding one requires router access to `ref`. Solution: make `GhoomiiApp` a `ConsumerStatefulWidget` and build the `GoRouter` instance in `initState` so `ref` is available.
- `sign_in_with_apple` requires iOS entitlements even when hidden — skip adding the package. Stub the method in `auth_service.dart` with `throw UnimplementedError()`.

---

## Step 1 — DB Migration

**File:** `supabase/migrations/20260601_auth_user_profiles.sql`

```sql
-- user_profiles table
create table user_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  avatar_url text,
  age integer,
  home_city text,
  home_city_place_id uuid references places(id) on delete set null,
  travel_style text check (travel_style in ('adventure','relaxed','cultural','foodie','nature','spiritual')),
  travel_persona text check (travel_persona in ('solo','couple','family','group')),
  preferences jsonb,
  onboarding_complete boolean not null default false,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- Auto-create profile on signup
create or replace function handle_new_user()
returns trigger language plpgsql security definer as $$
begin
  insert into user_profiles (id, display_name)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email, '@', 1))
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- trips: add missing columns (total_days already exists — skip it)
alter table trips
  add column status text not null default 'draft'
    check (status in ('draft','upcoming','active','completed')),
  add column title text,
  add column root_place_id uuid references places(id) on delete set null,
  add column start_date date,
  add column end_date date,
  add column itinerary_json jsonb,
  add column visibility text not null default 'private'
    check (visibility in ('private','public'));

-- RLS: user_profiles
alter table user_profiles enable row level security;
create policy "users can read own profile" on user_profiles for select using (auth.uid() = id);
create policy "users can update own profile" on user_profiles for update using (auth.uid() = id);

-- RLS: trips
alter table trips enable row level security;
create policy "users can read own trips" on trips for select using (auth.uid() = user_id);
create policy "users can insert own trips" on trips for insert with check (auth.uid() = user_id);
create policy "users can update own trips" on trips for update using (auth.uid() = user_id);
create policy "users can delete own trips" on trips for delete using (auth.uid() = user_id);
```

After writing: `supabase db reset` → `supabase gen types typescript --local 2>/dev/null > types/database.types.ts`

---

## Step 2 — pubspec.yaml

Add one package only (no `google_sign_in`, no `sign_in_with_apple`):

```yaml
supabase_flutter: ^2.8.4
```

Run `flutter pub get`.

---

## Step 3 — app_config.dart

**New file:** `mobile/lib/core/config/app_config.dart`

Read `SUPABASE_URL` and `SUPABASE_ANON_KEY` values from `supabase/.env.local` and hardcode them here (same pattern as `api_config.dart` which hardcodes the backend host).

```dart
class AppConfig {
  AppConfig._();
  static const supabaseUrl = 'http://127.0.0.1:54321';
  static const supabaseAnonKey = '<anon key from .env.local>';
}
```

---

## Step 4 — main.dart

Change `main()` to async, call `Supabase.initialize()` before `runApp`. Change `GhoomiiApp` to `ConsumerStatefulWidget` (needed for router + redirect in Step 7).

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

---

## Step 5 — Models

**`mobile/lib/models/user_models.dart`**
- `UserProfile` — id, displayName, avatarUrl, age, homeCity, homeCityPlaceId, travelStyle, travelPersona, preferences, onboardingComplete
- Named constructor `UserProfile.fromJson(Map<String, dynamic>)`

**`mobile/lib/models/saved_trip.dart`**
- `SavedTrip` — id, title, rootPlaceId, status, totalDays, startDate, endDate, itineraryJson, visibility, createdAt
- Named constructor `SavedTrip.fromJson(Map<String, dynamic>)`

---

## Step 6 — Service Layer

All services follow the static-method pattern in `trip_service.dart` / `location_service.dart`.

**`mobile/lib/services/auth_service.dart`**

Uses `Supabase.instance.client.auth` directly.

```
signUpWithEmail(email, password, displayName) → User
signInWithEmail(email, password) → User
signInWithGoogle() → throw UnimplementedError()   // deferred
signInWithApple() → throw UnimplementedError()    // deferred
signOut() → void
static User? get currentUser
static String? get accessToken
```

**`mobile/lib/services/user_profile_service.dart`**

Uses `Supabase.instance.client.from('user_profiles')`.

```
static Future<UserProfile> fetchProfile(String userId)
static Future<void> updateProfile(String userId, Map<String, dynamic> fields)
static Future<void> saveOnboardingData(String userId, {homeCity?, homeCityPlaceId?, travelStyle?, travelPersona?})
static Future<void> completeOnboarding(String userId)
```

**`mobile/lib/services/trip_persistence_service.dart`**

Uses `Supabase.instance.client.from('trips')`.

```
static Future<String> saveTrip({userId, title, rootPlaceId, totalDays, itineraryJson}) → tripId
static Future<List<SavedTrip>> fetchUserTrips(String userId)
static Future<void> updateTripStatus(String tripId, String status)
static Future<void> deleteTrip(String tripId)
```

---

## Step 7 — Riverpod Providers + Router Guard

**`mobile/lib/core/providers/auth_providers.dart`**

```dart
final authStateProvider = StreamProvider<AuthState>((ref) =>
  Supabase.instance.client.auth.onAuthStateChange);

final currentUserProvider = Provider<User?>((ref) =>
  ref.watch(authStateProvider).valueOrNull?.session?.user);

final userProfileProvider = FutureProvider.autoDispose<UserProfile?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return UserProfileService.fetchProfile(user.id);
});
```

**`mobile/lib/core/router/app_router.dart`** — refactor

- `AppRouter` stays a plain class but `createRouter(Ref ref)` becomes a static factory.
- `GhoomiiApp` becomes `ConsumerStatefulWidget`; in `initState` call `AppRouter.createRouter(ref)` and store the result.
- Add a `_GoRouterRefreshNotifier extends ChangeNotifier` that subscribes to `auth.onAuthStateChange` and calls `notifyListeners()` — used as `refreshListenable`.
- Add redirect logic:

```dart
redirect: (context, state) {
  final session = Supabase.instance.client.auth.currentSession;
  final loc = state.matchedLocation;
  final isAuthRoute = loc == '/login' || loc == '/signup';
  final isOnboarding = loc.startsWith('/onboarding');

  if (session == null) return isAuthRoute ? null : '/login';

  final profile = ref.read(userProfileProvider).valueOrNull;
  if (profile != null && !profile.onboardingComplete && !isOnboarding) {
    return '/onboarding';
  }
  if (isAuthRoute) return '/';
  return null;
},
```

- Add new routes: `/login`, `/signup`, `/onboarding`.

---

## Step 8 — Auth Screens

**`mobile/lib/features/auth/login_screen.dart`**
- Logo + "Sign in to Ghoomii" heading
- Email + Password `TextFormField`s
- "Sign In" button → `AuthService.signInWithEmail` → router redirects automatically
- "Don't have an account? Sign up" → `context.goNamed('signup')`
- Inline form validation + `SnackBar` for Supabase errors
- `StatefulWidget` (no Riverpod needed — auth state handled by router)

**`mobile/lib/features/auth/signup_screen.dart`**
- Display Name + Email + Password + Confirm Password
- "Create Account" → `AuthService.signUpWithEmail` → router redirects to `/onboarding`
- "Already have an account? Sign in" → `context.goNamed('login')`
- Inline validation + SnackBar for errors

---

## Step 9 — Onboarding Flow

**`mobile/lib/features/onboarding/onboarding_flow.dart`**

`ConsumerStatefulWidget` with a `PageController`.

- Progress dots at top (3 pages)
- "Skip for Now" `TextButton` top-right on every page
- Skip action: `_saveAndFinish()` — calls `UserProfileService.saveOnboardingData` (partial) + `completeOnboarding` → `context.goNamed('home')`

Pages:
1. **Home City** — autocomplete via `LocationService.autocomplete`, selected city shown as chip
2. **Travel Style** — 2×3 grid of selectable tiles (adventure/relaxed/cultural/foodie/nature/spiritual)
3. **Travel Persona** — 4 large cards (solo/couple/family/group) + "Let's Go →" CTA

State held in the widget: `_selectedCity`, `_selectedCityPlaceId`, `_selectedStyle`, `_selectedPersona`.

---

## Step 10 — HTTP Service Updates

**`mobile/lib/services/trip_service.dart`** and **`mobile/lib/services/location_service.dart`**:

Add a shared `_authHeaders` getter to each:

```dart
static Map<String, String> get _authHeaders => {
  'Content-Type': 'application/json',
  if (AuthService.accessToken != null)
    'Authorization': 'Bearer ${AuthService.accessToken}',
};
```

Replace all existing `{'Content-Type': 'application/json'}` header maps with `_authHeaders`.

Also hook trip auto-save into `TripService.generateItinerary()` after a successful parse:

```dart
final userId = AuthService.currentUser?.id;
if (userId != null) {
  TripPersistenceService.saveTrip(
    userId: userId,
    title: '${rootPlaceId} · $days Days',  // refine title in later spec
    rootPlaceId: rootPlaceId,
    totalDays: days,
    itineraryJson: decoded,
  ).catchError((_) {});
}
```

---

## Step 11 — Profile Screen Rewrite

**`mobile/lib/features/profile/profile_screen.dart`** → `ConsumerWidget`

Replace hardcoded skeleton with live data from `userProfileProvider`:
- Avatar: `CircleAvatar` with `NetworkImage(profile.avatarUrl)` if set, else icon placeholder
- Display name + home city text
- Travel style chip + travel persona chip (tappable → `/settings`)
- Stats row: **Trips** (from `TripPersistenceService.fetchUserTrips`) | **Places Visited** (placeholder 0 for now)
- "My Trips" `ListView` of `SavedTrip` cards — status badge + title + day count
- "Edit Profile" → `showModalBottomSheet` (display name, age, home city fields)
- "Sign Out" button → `AuthService.signOut()` → router redirects to `/login`
- Keep Achievements section as-is (placeholder data)

---

## Step 12 — Home Screen

**`mobile/lib/features/home/home_screen.dart`** → `ConsumerStatefulWidget`

In `HomeContent`, replace hardcoded `TripCard` list in `_buildContinueTripsSection` with live data:
- Watch `currentUserProvider`; if null, show empty state
- Call `TripPersistenceService.fetchUserTrips(userId)` via `FutureBuilder`
- Show draft + upcoming + active trips as `TripCard`s
- Update top bar avatar: use `userProfileProvider` → `profile.avatarUrl` or placeholder

---

## Verification

1. `supabase db reset` completes without errors
2. `supabase gen types typescript --local` produces updated `database.types.ts`
3. `flutter analyze` passes (0 errors)
4. Run app on Android emulator:
   - Cold start → redirected to `/login`
   - Sign up → redirected to `/onboarding` → skip → redirected to `/`
   - Sign up + complete onboarding → redirected to `/`
   - Restart app → stays logged in (session persisted by `supabase_flutter`)
   - Generate a trip → trip appears in "Continue Trips" on home after reload
   - Profile screen shows display name and trip count
   - Sign out → redirected to `/login`

---

## Files Summary

| File | Action |
|------|--------|
| `supabase/migrations/20260601_auth_user_profiles.sql` | Create |
| `mobile/pubspec.yaml` | Add `supabase_flutter` |
| `mobile/lib/core/config/app_config.dart` | Create |
| `mobile/lib/main.dart` | Add Supabase.initialize, ConsumerStatefulWidget |
| `mobile/lib/models/user_models.dart` | Create |
| `mobile/lib/models/saved_trip.dart` | Create |
| `mobile/lib/services/auth_service.dart` | Create |
| `mobile/lib/services/user_profile_service.dart` | Create |
| `mobile/lib/services/trip_persistence_service.dart` | Create |
| `mobile/lib/core/providers/auth_providers.dart` | Create |
| `mobile/lib/core/router/app_router.dart` | Add redirect + 3 new routes |
| `mobile/lib/features/auth/login_screen.dart` | Create |
| `mobile/lib/features/auth/signup_screen.dart` | Create |
| `mobile/lib/features/onboarding/onboarding_flow.dart` | Create |
| `mobile/lib/features/profile/profile_screen.dart` | Rewrite |
| `mobile/lib/features/home/home_screen.dart` | Add live trips + auth avatar |
| `mobile/lib/services/trip_service.dart` | Add auth header + auto-save |
| `mobile/lib/services/location_service.dart` | Add auth header |
