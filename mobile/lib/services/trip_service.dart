import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../models/trip_models.dart';
import 'auth_service.dart';
import 'trip_persistence_service.dart';

class TripService {
  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (AuthService.accessToken != null)
          'Authorization': 'Bearer ${AuthService.accessToken}',
      };

  static Future<TripItinerary> generateItinerary({
    required String rootPlaceId,
    String? startPlaceId,
    double? startLatitude,
    double? startLongitude,
    required int days,
    List<String> includeIds = const [],
    List<String> excludeIds = const [],
  }) async {
    assert(
      (startPlaceId != null) || (startLatitude != null && startLongitude != null),
      'Provide startPlaceId or startLatitude + startLongitude',
    );
    final res = await http.post(
      Uri.parse(ApiConfig.tripGenerate),
      headers: _headers,
      body: jsonEncode({
        'root_place_id': rootPlaceId,
        'days': days,
        if (startPlaceId != null) 'start_place_id': startPlaceId,
        if (startLatitude != null) 'start_latitude': startLatitude,
        if (startLongitude != null) 'start_longitude': startLongitude,
        if (includeIds.isNotEmpty) 'include_place_ids': includeIds,
        if (excludeIds.isNotEmpty) 'exclude_place_ids': excludeIds,
      }),
    );

    if (res.statusCode != 200) {
      throw Exception(_extractErrorMessage(res, 'Trip generation failed'));
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid response format');
    }

    final itinerary = TripItinerary.fromJson(decoded);

    final userId = AuthService.currentUser?.id;
    if (userId != null) {
      TripPersistenceService.saveTrip(
        userId: userId,
        rootPlaceId: rootPlaceId,
        totalDays: days,
        itineraryJson: decoded,
      ).catchError((_) => '');
    }

    return itinerary;
  }

  static Future<List<PlaceChild>> fetchChildren({
    required String parentPlaceId,
    required String nodeKind,
  }) async {
    final res = await http.post(
      Uri.parse(ApiConfig.regionChildren),
      headers: _headers,
      body: jsonEncode({'parent_place_id': parentPlaceId, 'node_kind': nodeKind}),
    );

    if (res.statusCode != 200) {
      throw Exception(_extractErrorMessage(res, 'Failed to fetch children'));
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid response format');
    }

    if (decoded['status'] == 'needs_discovery') return [];

    final children = decoded['children'] as List? ?? [];
    return children
        .map((c) => PlaceChild.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  static String _extractErrorMessage(http.Response response, String fallback) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['error'] is String) {
        return decoded['error'] as String;
      }
    } catch (_) {}
    return fallback;
  }
}
