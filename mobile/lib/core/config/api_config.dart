import 'package:flutter/foundation.dart';

class ApiConfig {
  static String get host {
    if (kIsWeb) {
      return '127.0.0.1';
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return '10.0.2.2';
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        return '127.0.0.1';
      case TargetPlatform.fuchsia:
        return '127.0.0.1';
    }
  }

  static String get baseUrl => 'http://$host:54321/functions/v1';

  static String get autocomplete => '$baseUrl/autocomplete';

  static String get placeDetails => '$baseUrl/place-details';

  static String get searchPlaces => '$baseUrl/search_places';

  static String get tripGenerate => '$baseUrl/trip_generate';

  static String get regionChildren => '$baseUrl/region_children';

  static String placePhoto(String photoReference) =>
      '$baseUrl/place_photo?photo_reference=${Uri.encodeQueryComponent(photoReference)}';
}
