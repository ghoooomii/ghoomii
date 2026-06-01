class UserProfile {
  const UserProfile({
    required this.id,
    required this.displayName,
    this.avatarUrl,
    this.age,
    this.homeCity,
    this.homeCityPlaceId,
    this.travelStyle,
    this.travelPersona,
    this.preferences,
    required this.onboardingComplete,
  });

  final String id;
  final String displayName;
  final String? avatarUrl;
  final int? age;
  final String? homeCity;
  final String? homeCityPlaceId;
  final List<String>? travelStyle;
  final List<String>? travelPersona;
  final Map<String, dynamic>? preferences;
  final bool onboardingComplete;

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'] as String,
        displayName: json['display_name'] as String,
        avatarUrl: json['avatar_url'] as String?,
        age: json['age'] as int?,
        homeCity: json['home_city'] as String?,
        homeCityPlaceId: json['home_city_place_id'] as String?,
        travelStyle: (json['travel_style'] as List?)?.cast<String>(),
        travelPersona: (json['travel_persona'] as List?)?.cast<String>(),
        preferences: json['preferences'] as Map<String, dynamic>?,
        onboardingComplete: json['onboarding_complete'] as bool? ?? false,
      );

  UserProfile copyWith({
    String? displayName,
    String? avatarUrl,
    int? age,
    String? homeCity,
    String? homeCityPlaceId,
    List<String>? travelStyle,
    List<String>? travelPersona,
    Map<String, dynamic>? preferences,
    bool? onboardingComplete,
  }) =>
      UserProfile(
        id: id,
        displayName: displayName ?? this.displayName,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        age: age ?? this.age,
        homeCity: homeCity ?? this.homeCity,
        homeCityPlaceId: homeCityPlaceId ?? this.homeCityPlaceId,
        travelStyle: travelStyle ?? this.travelStyle,
        travelPersona: travelPersona ?? this.travelPersona,
        preferences: preferences ?? this.preferences,
        onboardingComplete: onboardingComplete ?? this.onboardingComplete,
      );
}
