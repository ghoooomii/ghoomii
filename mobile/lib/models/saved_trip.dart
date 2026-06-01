class SavedTrip {
  const SavedTrip({
    required this.id,
    this.title,
    this.rootPlaceId,
    required this.status,
    this.totalDays,
    this.startDate,
    this.endDate,
    this.itineraryJson,
    required this.visibility,
    required this.createdAt,
  });

  final String id;
  final String? title;
  final String? rootPlaceId;
  final String status;
  final int? totalDays;
  final DateTime? startDate;
  final DateTime? endDate;
  final Map<String, dynamic>? itineraryJson;
  final String visibility;
  final DateTime createdAt;

  factory SavedTrip.fromJson(Map<String, dynamic> json) => SavedTrip(
        id: json['id'] as String,
        title: json['title'] as String?,
        rootPlaceId: json['root_place_id'] as String?,
        status: json['status'] as String? ?? 'draft',
        totalDays: json['total_days'] as int?,
        startDate: json['start_date'] != null
            ? DateTime.parse(json['start_date'] as String)
            : null,
        endDate: json['end_date'] != null
            ? DateTime.parse(json['end_date'] as String)
            : null,
        itineraryJson: json['itinerary_json'] as Map<String, dynamic>?,
        visibility: json['visibility'] as String? ?? 'private',
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}
