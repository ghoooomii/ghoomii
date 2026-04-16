import 'dart:convert';
import 'package:http/http.dart' as http;

const baseUrl = "http://10.0.2.2:54321";

class LocationService {
  static Future<List> autocomplete(String query) async {
    final res = await http.get(
      Uri.parse("$baseUrl/functions/v1/autocomplete?q=$query"),
    );

    if (res.statusCode != 200) {
      throw Exception("Autocomplete failed");
    }

    return jsonDecode(res.body);
  }

  static Future<List> searchPlaces(String query) async {
    final res = await http.post(
      Uri.parse("$baseUrl/functions/v1/search_places"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({"query": query}),
    );

    if (res.statusCode != 200) {
      throw Exception("Search failed");
    }

    return jsonDecode(res.body);
  }
}
