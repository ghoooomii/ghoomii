import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mobile/features/location/location_search_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/plan/plan_trip_screen.dart';
import '../../features/plan/place_scope_screen.dart';
import '../../features/plan/add_place_screen.dart';
import '../../features/itinerary/trip_itinerary_screen.dart';
import '../../features/navigation/start_day_screen.dart';
import '../../features/navigation/live_navigation_screen.dart';
import '../../features/completion/location_reached_screen.dart';
import '../../features/completion/day_summary_screen.dart';
import '../../features/completion/final_completion_screen.dart';
import '../../features/memories/memories_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/summary/trip_summary_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/signup_screen.dart';
import '../../features/onboarding/onboarding_flow.dart';
import '../../models/trip_models.dart';
import '../providers/auth_providers.dart';

class GoRouterAuthNotifier extends ChangeNotifier {
  GoRouterAuthNotifier() {
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      notifyListeners();
    });
  }

  late final StreamSubscription<AuthState> _sub;

  void refresh() => notifyListeners();

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

class AppRouter {
  AppRouter._();

  static GoRouter createRouter(WidgetRef ref, ChangeNotifier refreshListenable) {
    return GoRouter(
      initialLocation: '/',
      refreshListenable: refreshListenable,
      redirect: (context, state) => _redirect(ref, state),
      routes: [
        // ── Auth routes (public) ──────────────────────────────────────────
        GoRoute(
          path: '/login',
          name: 'login',
          builder: (context, state) => const LoginScreen(),
        ),
        GoRoute(
          path: '/signup',
          name: 'signup',
          builder: (context, state) => const SignupScreen(),
        ),
        GoRoute(
          path: '/onboarding',
          name: 'onboarding',
          builder: (context, state) => const OnboardingFlow(),
        ),

        // ── Main app (protected) ──────────────────────────────────────────
        GoRoute(
          path: '/',
          name: 'home',
          builder: (context, state) => const HomeScreen(),
        ),
        GoRoute(
          path: '/location',
          name: 'location',
          builder: (context, state) => const LocationSearchScreen(),
        ),
        GoRoute(
          path: '/plan',
          name: 'plan',
          builder: (context, state) =>
              TripSetupScreen(place: state.extra as Map<String, dynamic>),
        ),
        GoRoute(
          path: '/itinerary',
          name: 'itinerary',
          builder: (context, state) =>
              ItineraryScreen(args: state.extra as ItineraryScreenArgs),
        ),
        GoRoute(
          path: '/place-scope',
          name: 'place-scope',
          builder: (context, state) =>
              PlaceScopeScreen(args: state.extra as PlaceScopeArgs),
        ),
        GoRoute(
          path: '/add-place',
          name: 'add-place',
          builder: (context, state) => const AddPlaceScreen(),
        ),
        GoRoute(
          path: '/start-day',
          name: 'start-day',
          builder: (context, state) =>
              StartDayScreen(args: state.extra as StartDayScreenArgs),
        ),
        GoRoute(
          path: '/live-nav',
          name: 'live-nav',
          builder: (context, state) =>
              LiveNavigationScreen(args: state.extra as LiveNavScreenArgs),
        ),
        GoRoute(
          path: '/location-reached',
          name: 'location-reached',
          builder: (context, state) =>
              LocationReachedScreen(args: state.extra as LocationReachedArgs),
        ),
        GoRoute(
          path: '/day-summary',
          name: 'day-summary',
          builder: (context, state) =>
              DaySummaryScreen(args: state.extra as DaySummaryArgs),
        ),
        GoRoute(
          path: '/final-completion',
          name: 'final-completion',
          builder: (context, state) => const FinalCompletionScreen(),
        ),
        GoRoute(
          path: '/memories',
          name: 'memories',
          builder: (context, state) => const MemoriesScreen(),
        ),
        GoRoute(
          path: '/profile',
          name: 'profile',
          builder: (context, state) => const ProfileScreen(),
        ),
        GoRoute(
          path: '/trip-summary',
          name: 'trip-summary',
          builder: (context, state) => const TripSummaryScreen(),
        ),
        GoRoute(
          path: '/settings',
          name: 'settings',
          builder: (context, state) => const SettingsScreen(),
        ),
      ],
    );
  }

  static String? _redirect(WidgetRef ref, GoRouterState state) {
    final session = Supabase.instance.client.auth.currentSession;
    final loc = state.matchedLocation;
    final isAuthRoute = loc == '/login' || loc == '/signup';
    final isOnboarding = loc.startsWith('/onboarding');

    if (session == null) {
      return isAuthRoute ? null : '/login';
    }

    final profileState = ref.read(userProfileProvider);
    final profile = profileState.value;
    debugPrint('[redirect] loc=$loc profileState=${profileState.runtimeType} profile=$profile onboardingComplete=${profile?.onboardingComplete}');

    if (profile != null &&
        !profile.onboardingComplete &&
        !isOnboarding &&
        !isAuthRoute) {
      return '/onboarding';
    }

    if (isAuthRoute) return '/';
    return null;
  }
}
