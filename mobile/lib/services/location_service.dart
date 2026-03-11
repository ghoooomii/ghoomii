import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';

class LocationService {
  static Future<List<dynamic>> autocomplete(String query) async {
    final res = await http.get(Uri.parse("${ApiConfig.autocomplete}?q=$query"));

    if (res.statusCode != 200) {
      throw Exception("Autocomplete failed");
    }

    return json.decode(res.body);
  }
}
