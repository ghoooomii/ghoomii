class ItineraryPlace {
  final String id;
  final String name;
  final int tier;
  final int travelTimeSeconds;
  final double? distanceKm;
  final String? photoReference;
  final double latitude;
  final double longitude;

  const ItineraryPlace({
    required this.id,
    required this.name,
    required this.tier,
    required this.travelTimeSeconds,
    this.distanceKm,
    this.photoReference,
    required this.latitude,
    required this.longitude,
  });

  factory ItineraryPlace.fromJson(Map<String, dynamic> json) => ItineraryPlace(
        id: json['id'] as String,
        name: json['name'] as String,
        tier: json['tier'] as int,
        travelTimeSeconds: json['travel_time_seconds'] as int,
        distanceKm: (json['distance_km'] as num?)?.toDouble(),
        photoReference: json['photo_reference'] as String?,
        latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      );
}

class ItineraryDay {
  final int day;
  final bool isTransit;
  final String hubId;
  final String hubName;
  final double hubLatitude;
  final double hubLongitude;
  final List<ItineraryPlace> places;

  const ItineraryDay({
    required this.day,
    required this.isTransit,
    required this.hubId,
    required this.hubName,
    required this.hubLatitude,
    required this.hubLongitude,
    required this.places,
  });

  factory ItineraryDay.fromJson(Map<String, dynamic> json) {
    final hub = json['hub'] as Map<String, dynamic>;
    return ItineraryDay(
      day: json['day'] as int,
      isTransit: json['is_transit'] as bool,
      hubId: hub['id'] as String,
      hubName: hub['name'] as String,
      hubLatitude: (hub['latitude'] as num?)?.toDouble() ?? 0.0,
      hubLongitude: (hub['longitude'] as num?)?.toDouble() ?? 0.0,
      places: ((json['places'] as List?) ?? [])
          .map((p) => ItineraryPlace.fromJson(p as Map<String, dynamic>))
          .toList(),
    );
  }
}

class UnscheduledPlace {
  final String id;
  final String name;
  final String reason;
  final String? photoReference;

  const UnscheduledPlace({
    required this.id,
    required this.name,
    required this.reason,
    this.photoReference,
  });

  factory UnscheduledPlace.fromJson(Map<String, dynamic> json) => UnscheduledPlace(
        id: json['id'] as String,
        name: json['name'] as String,
        reason: json['reason'] as String,
        photoReference: json['photo_reference'] as String?,
      );
}

class TripItinerary {
  final List<ItineraryDay> days;
  final List<UnscheduledPlace> unscheduled;

  const TripItinerary({required this.days, required this.unscheduled});

  factory TripItinerary.fromJson(Map<String, dynamic> json) => TripItinerary(
        days: ((json['days'] as List?) ?? [])
            .map((d) => ItineraryDay.fromJson(d as Map<String, dynamic>))
            .toList(),
        unscheduled: ((json['unscheduled'] as List?) ?? [])
            .map((u) => UnscheduledPlace.fromJson(u as Map<String, dynamic>))
            .toList(),
      );
}

class PlaceChild {
  final String id;
  final String name;
  final String nodeKind;

  const PlaceChild({required this.id, required this.name, required this.nodeKind});

  factory PlaceChild.fromJson(Map<String, dynamic> json) => PlaceChild(
        id: json['id'] as String,
        name: json['name'] as String,
        nodeKind: json['node_kind'] as String,
      );
}

class ItineraryScreenArgs {
  final String rootPlaceId;
  final String? startPlaceId;
  final double? startLatitude;
  final double? startLongitude;
  final String rootPlaceName;
  final int days;
  final List<String> includeIds;
  final List<String> excludeIds;
  final TripItinerary itinerary;

  const ItineraryScreenArgs({
    required this.rootPlaceId,
    this.startPlaceId,
    this.startLatitude,
    this.startLongitude,
    required this.rootPlaceName,
    required this.days,
    required this.includeIds,
    required this.excludeIds,
    required this.itinerary,
  });

  ItineraryScreenArgs copyWith({
    String? rootPlaceId,
    String? startPlaceId,
    double? startLatitude,
    double? startLongitude,
    String? rootPlaceName,
    int? days,
    List<String>? includeIds,
    List<String>? excludeIds,
    TripItinerary? itinerary,
  }) =>
      ItineraryScreenArgs(
        rootPlaceId: rootPlaceId ?? this.rootPlaceId,
        startPlaceId: startPlaceId ?? this.startPlaceId,
        startLatitude: startLatitude ?? this.startLatitude,
        startLongitude: startLongitude ?? this.startLongitude,
        rootPlaceName: rootPlaceName ?? this.rootPlaceName,
        days: days ?? this.days,
        includeIds: includeIds ?? this.includeIds,
        excludeIds: excludeIds ?? this.excludeIds,
        itinerary: itinerary ?? this.itinerary,
      );
}

class PlaceScopeArgs {
  final String parentPlaceId;
  final String parentName;
  final String nodeKind;
  final List<String> includeIds;
  final List<String> excludeIds;

  const PlaceScopeArgs({
    required this.parentPlaceId,
    required this.parentName,
    required this.nodeKind,
    required this.includeIds,
    required this.excludeIds,
  });
}

class PlaceScopeResult {
  final List<String> includeIds;
  final List<String> excludeIds;

  const PlaceScopeResult({required this.includeIds, required this.excludeIds});
}

class StartDayScreenArgs {
  final ItineraryDay day;
  final int dayIndex;
  final List<ItineraryDay> allDays;
  final String rootPlaceName;

  const StartDayScreenArgs({
    required this.day,
    required this.dayIndex,
    required this.allDays,
    required this.rootPlaceName,
  });
}

class LiveNavScreenArgs {
  final ItineraryDay day;
  final int dayIndex;
  final List<ItineraryDay> allDays;
  final String rootPlaceName;
  final int initialStopIndex;

  const LiveNavScreenArgs({
    required this.day,
    required this.dayIndex,
    required this.allDays,
    required this.rootPlaceName,
    this.initialStopIndex = 0,
  });
}

class LocationReachedArgs {
  final ItineraryPlace place;

  const LocationReachedArgs({required this.place});
}

class DaySummaryArgs {
  final ItineraryDay day;
  final int dayIndex;
  final List<ItineraryDay> allDays;
  final String rootPlaceName;

  const DaySummaryArgs({
    required this.day,
    required this.dayIndex,
    required this.allDays,
    required this.rootPlaceName,
  });
}
