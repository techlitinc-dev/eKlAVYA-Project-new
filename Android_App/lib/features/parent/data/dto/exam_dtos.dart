import 'package:json_annotation/json_annotation.dart';

part 'exam_dtos.g.dart';

String _nonNullString(dynamic val) {
  if (val == null) return '';
  return val.toString();
}

int _toInt(dynamic val) {
  if (val == null) return 0;
  if (val is int) return val;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val) ?? 0;
  return 0;
}

/// DTO for available entrance exam details from GET `/api/onboarding/exams/available` (S1).
@JsonSerializable()
class AvailableExam {
  const AvailableExam({
    required this.examType,
    required this.examName,
    required this.availableDates,
    required this.subjects,
  });

  @JsonKey(name: 'exam_type')
  final String examType;

  @JsonKey(name: 'exam_name')
  final String examName;

  @JsonKey(name: 'available_dates')
  final List<String> availableDates;

  final List<String> subjects;

  factory AvailableExam.fromJson(Map<String, dynamic> json) =>
      _$AvailableExamFromJson(json);

  Map<String, dynamic> toJson() => _$AvailableExamToJson(this);
}

/// DTO for available exams response from GET `/api/onboarding/exams/available` (S1).
@JsonSerializable()
class AvailableExamsResponse {
  const AvailableExamsResponse({
    required this.exams,
  });

  final List<AvailableExam> exams;

  factory AvailableExamsResponse.fromJson(Map<String, dynamic> json) =>
      _$AvailableExamsResponseFromJson(json);

  Map<String, dynamic> toJson() => _$AvailableExamsResponseToJson(this);
}

/// Request body for POST `/api/onboarding/exam/select` (S2).
@JsonSerializable()
class ExamSelectionRequest {
  const ExamSelectionRequest({
    required this.examType,
    required this.examDate,
    required this.subjectPreferences,
  });

  @JsonKey(name: 'exam_type')
  final String examType;

  @JsonKey(name: 'exam_date')
  final String examDate;

  @JsonKey(name: 'subject_preferences')
  final Map<String, int> subjectPreferences;

  factory ExamSelectionRequest.fromJson(Map<String, dynamic> json) =>
      _$ExamSelectionRequestFromJson(json);

  Map<String, dynamic> toJson() => _$ExamSelectionRequestToJson(this);
}

/// Response model for POST `/api/onboarding/exam/select` (S2),
/// GET `/api/onboarding/exam/preferences` (S3), and
/// PUT `/api/onboarding/exam/preferences` (S4).
@JsonSerializable()
class ExamSelectionResponse {
  const ExamSelectionResponse({
    required this.childId,
    required this.examType,
    required this.examDate,
    required this.subjectPreferences,
    required this.daysUntilExam,
    required this.diagnosticTestId,
    required this.createdAt,
  });

  @JsonKey(name: 'child_id')
  final String childId;

  @JsonKey(name: 'exam_type')
  final String examType;

  @JsonKey(name: 'exam_date', fromJson: _nonNullString)
  final String examDate;

  @JsonKey(name: 'subject_preferences')
  final Map<String, int> subjectPreferences;

  @JsonKey(name: 'days_until_exam', fromJson: _toInt)
  final int daysUntilExam;

  @JsonKey(name: 'diagnostic_test_id')
  final String diagnosticTestId;

  @JsonKey(name: 'created_at', fromJson: _nonNullString)
  final String createdAt;

  factory ExamSelectionResponse.fromJson(Map<String, dynamic> json) =>
      _$ExamSelectionResponseFromJson(json);

  Map<String, dynamic> toJson() => _$ExamSelectionResponseToJson(this);
}
