import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/saved_trip.dart';

class TripPersistenceService {
  static SupabaseClient get _client => Supabase.instance.client;

  static Future<String> saveTrip({
    required String userId,
    String? title,
    String? rootPlaceId,
    int? totalDays,
    required Map<String, dynamic> itineraryJson,
  }) async {
    final data = await _client
        .from('trips')
        .insert({
          'user_id': userId,
          if (title != null) 'title': title,
          if (rootPlaceId != null) 'root_place_id': rootPlaceId,
          if (totalDays != null) 'total_days': totalDays,
          'itinerary_json': itineraryJson,
          'status': 'draft',
          'visibility': 'private',
        })
        .select('id')
        .single();
    return data['id'] as String;
  }

  static Future<List<SavedTrip>> fetchUserTrips(String userId) async {
    final data = await _client
        .from('trips')
        .select()
        .eq('user_id', userId)
        .inFilter('status', ['draft', 'upcoming', 'active'])
        .order('created_at', ascending: false);
    return (data as List)
        .map((row) => SavedTrip.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  static Future<void> updateTripStatus(String tripId, String status) async {
    await _client
        .from('trips')
        .update({'status': status})
        .eq('id', tripId);
  }

  static Future<void> deleteTrip(String tripId) async {
    await _client.from('trips').delete().eq('id', tripId);
  }
}
