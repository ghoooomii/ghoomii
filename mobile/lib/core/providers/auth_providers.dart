import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/user_models.dart';
import '../../models/saved_trip.dart';
import '../../services/user_profile_service.dart';
import '../../services/trip_persistence_service.dart';

final authStateProvider = StreamProvider<AuthState>((ref) =>
    Supabase.instance.client.auth.onAuthStateChange);

final currentUserProvider = Provider<User?>((ref) =>
    ref.watch(authStateProvider).value?.session?.user);

final userProfileProvider = FutureProvider.autoDispose<UserProfile?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return UserProfileService.fetchProfile(user.id);
});

final savedTripsProvider = FutureProvider.autoDispose<List<SavedTrip>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return [];
  return TripPersistenceService.fetchUserTrips(user.id);
});
