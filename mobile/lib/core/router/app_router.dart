// import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/location/location_search_screen.dart';
// Feature screens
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
import '../../models/trip_models.dart';

class AppRouter {
  AppRouter._();

  static final router = GoRouter(
    initialLocation: '/',
    routes: [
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
