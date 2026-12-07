/// DTOs for the Phase 09 parent onboarding wizard.
///
/// Hand-written JSON serialization (no build_runner step required); field
/// names mirror the FastAPI contracts exactly.
library;

/// Request body for POST `/api/onboarding/preferences?parent_id=<id>`.
///
/// Contract (Backend/models/preferences_models.py): `language` is restricted
/// to en/hi/mr and `teaching_involvement` to high/medium/low.
class PreferencesRequest {
  const PreferencesRequest({
    required this.language,
    required this.emailNotifications,
    required this.smsNotifications,
    required this.pushNotifications,
    required this.teachingInvolvement,
  });

  final String language;
  final bool emailNotifications;
  final bool smsNotifications;
  final bool pushNotifications;
  final String teachingInvolvement;

  Map<String, dynamic> toJson() => {
        'language': language,
        'email_notifications': emailNotifications,
        'sms_notifications': smsNotifications,
        'push_notifications': pushNotifications,
        'teaching_involvement': teachingInvolvement,
      };
}

/// Lenient response for POST `/api/onboarding/preferences` — the backend
/// echoes the stored preference document, whose exact shape may evolve.
class PreferencesResponse {
  const PreferencesResponse({this.parentId, this.language});

  final String? parentId;
  final String? language;

  factory PreferencesResponse.fromJson(Map<String, dynamic> json) =>
      PreferencesResponse(
        parentId: json['parent_id']?.toString(),
        language: json['language']?.toString(),
      );
}

/// Response for POST `/api/hermes/admin/seed-topics`.
class SeedTopicsResponse {
  const SeedTopicsResponse({
    this.alreadySeeded = false,
    this.microTopicsCount = 0,
    this.exams = const [],
  });

  final bool alreadySeeded;
  final int microTopicsCount;
  final List<String> exams;

  factory SeedTopicsResponse.fromJson(Map<String, dynamic> json) =>
      SeedTopicsResponse(
        alreadySeeded: json['already_seeded'] == true,
        microTopicsCount: json['micro_topics_count'] is int
            ? json['micro_topics_count'] as int
            : int.tryParse('${json['micro_topics_count'] ?? 0}') ?? 0,
        exams: json['exams'] is List
            ? (json['exams'] as List).map((e) => e.toString()).toList()
            : const [],
      );
}
