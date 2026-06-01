import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_models.dart';

class UserProfileService {
  static SupabaseClient get _client => Supabase.instance.client;

  static Future<UserProfile> fetchProfile(String userId) async {
    final data = await _client
        .from('user_profiles')
        .select()
        .eq('id', userId)
        .single();
    return UserProfile.fromJson(data);
  }

  static Future<UserProfile> updateProfile(
    String userId,
    Map<String, dynamic> fields,
  ) async {
    final data = await _client
        .from('user_profiles')
        .update({...fields, 'updated_at': DateTime.now().toIso8601String()})
        .eq('id', userId)
        .select()
        .single();
    return UserProfile.fromJson(data);
  }

  static Future<void> saveOnboardingData(
    String userId, {
    String? homeCity,
    String? homeCityPlaceId,
    List<String>? travelStyle,
    List<String>? travelPersona,
  }) async {
    final fields = <String, dynamic>{};
    if (homeCity != null) fields['home_city'] = homeCity;
    if (homeCityPlaceId != null) fields['home_city_place_id'] = homeCityPlaceId;
    if (travelStyle != null && travelStyle.isNotEmpty) fields['travel_style'] = travelStyle;
    if (travelPersona != null && travelPersona.isNotEmpty) fields['travel_persona'] = travelPersona;
    if (fields.isEmpty) return;
    await _client
        .from('user_profiles')
        .update({...fields, 'updated_at': DateTime.now().toIso8601String()})
        .eq('id', userId);
  }

  static Future<void> completeOnboarding(String userId) async {
    await _client
        .from('user_profiles')
        .update({
          'onboarding_complete': true,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', userId);
  }
}
