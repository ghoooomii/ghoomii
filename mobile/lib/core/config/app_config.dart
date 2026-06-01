import 'package:flutter/foundation.dart';

class AppConfig {
  AppConfig._();

  static String get supabaseUrl {
    if (kIsWeb) return 'http://127.0.0.1:54321';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'http://10.0.2.2:54321';
      default:
        return 'http://127.0.0.1:54321';
    }
  }

  static const supabaseAnonKey =
      'sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH';
}
