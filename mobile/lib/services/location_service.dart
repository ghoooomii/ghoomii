import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import 'auth_service.dart';

class LocationService {
  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (AuthService.accessToken != null)
          'Authorization': 'Bearer ${AuthService.accessToken}',
      };

  static Future<List<Map<String, dynamic>>> autocomplete(String query) async {
    final res = await http.get(
      Uri.parse("${ApiConfig.autocomplete}?q=$query"),
      headers: _headers,
    );

    if (res.statusCode != 200) {
      throw Exception(_extractErrorMessage(res, 'Autocomplete failed'));
    }

    return _decodeList(res.body);
  }

  static Future<List<Map<String, dynamic>>> autocompleteStart(String query) async {
    final res = await http.get(
      Uri.parse("${ApiConfig.autocomplete}?q=$query&mode=start"),
      headers: _headers,
    );

    if (res.statusCode != 200) {
      throw Exception(_extractErrorMessage(res, 'Autocomplete failed'));
    }

    return _decodeList(res.body);
  }

  static Future<List<Map<String, dynamic>>> searchPlaces({
    String? placeId,
    String? query,
  }) async {
    final payload = <String, String>{};

    if (placeId != null && placeId.trim().isNotEmpty) {
      payload['place_id'] = placeId.trim();
    }

    if (query != null && query.trim().isNotEmpty) {
      payload['query'] = query.trim();
    }

    final res = await http.post(
      Uri.parse(ApiConfig.searchPlaces),
      headers: _headers,
      body: jsonEncode(payload),
    );

    if (res.statusCode != 200) {
      throw Exception(_extractErrorMessage(res, 'Search failed'));
    }

    return _decodeList(res.body);
  }

  static List<Map<String, dynamic>> _decodeList(String body) {
    final decoded = jsonDecode(body);

    if (decoded is! List) {
      throw Exception('Invalid response format');
    }

    return decoded
        .whereType<Map>()
        .map(
          (item) => item.map(
            (key, value) => MapEntry(key.toString(), value),
          ),
        )
        .toList();
  }

  static String _extractErrorMessage(http.Response response, String fallback) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['error'] is String) {
        return decoded['error'] as String;
      }
    } catch (_) {
      // Ignore invalid JSON and fall back to the provided message.
    }

    return fallback;
  }
}
