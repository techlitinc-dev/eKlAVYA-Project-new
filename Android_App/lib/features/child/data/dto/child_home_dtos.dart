import 'package:json_annotation/json_annotation.dart';

part 'child_home_dtos.g.dart';

String? _dateToString(dynamic val) {
  if (val == null) return null;
  return val.toString();
}

int? _toInt(dynamic val) {
  if (val == null) return null;
  if (val is int) return val;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val);
  return null;
}

double? _toDouble(dynamic val) {
  if (val == null) return null;
  if (val is double) return val;
  if (val is num) return val.toDouble();
  if (val is String) return double.tryParse(val);
  return null;
}

/// Normalized diagnostic test metadata from GET `/api/diagnostic-test/student/{student_id}` (C5).
/// Accepts standard TestStatus members and the real-world `"scheduled"` literal (Gap #4).
@JsonSerializable()
class TestMetadata {
  const TestMetadata({
    required this.testId,
    required this.examType,
    required this.studentId,
    this.generationDate,
    this.scheduledDate,
    this.startDate,
    this.submissionDate,
    required this.status,
  });

  @JsonKey(name: 'test_id')
  final String testId;

  @JsonKey(name: 'exam_type')
  final String examType;

  @JsonKey(name: 'student_id')
  final String studentId;

  @JsonKey(name: 'generation_date', fromJson: _dateToString)
  final String? generationDate;

  @JsonKey(name: 'scheduled_date', fromJson: _dateToString)
  final String? scheduledDate;

  @JsonKey(name: 'start_date', fromJson: _dateToString)
  final String? startDate;

  @JsonKey(name: 'submission_date', fromJson: _dateToString)
  final String? submissionDate;

  /// Status string. Accepts `pending`, `scheduled`, `in_progress`, `completed`, `expired`, `cancelled`.
  final String status;

  /// Normalized lowercase status.
  String get normalizedStatus => status.toLowerCase().trim();

  /// True if test is pending, scheduled, or currently in progress.
  bool get isUpcoming =>
      normalizedStatus == 'pending' ||
      normalizedStatus == 'scheduled' ||
      normalizedStatus == 'in_progress';

  /// True if test attempt is fully completed.
  bool get isCompleted => normalizedStatus == 'completed';

  factory TestMetadata.fromJson(Map<String, dynamic> json) =>
      _$TestMetadataFromJson(json);

  Map<String, dynamic> toJson() => _$TestMetadataToJson(this);
}

/// Report presence DTO from GET `/api/analytics/student/{student_id}` (C6).
@JsonSerializable()
class AnalyticsReportSummary {
  const AnalyticsReportSummary({
    this.analyticsId,
    this.testId,
    this.studentId,
    this.generatedAt,
  });

  @JsonKey(name: 'analytics_id')
  final String? analyticsId;

  @JsonKey(name: 'test_id')
  final String? testId;

  @JsonKey(name: 'student_id')
  final String? studentId;

  @JsonKey(name: 'generated_at', fromJson: _dateToString)
  final String? generatedAt;

  factory AnalyticsReportSummary.fromJson(Map<String, dynamic> json) =>
      _$AnalyticsReportSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$AnalyticsReportSummaryToJson(this);
}

/// Active schedule presence DTO from GET `/api/schedule/student/{student_id}` (C7).
@JsonSerializable()
class ScheduleSummary {
  const ScheduleSummary({
    this.scheduleId,
    this.studentId,
    this.examType,
    this.totalDays,
    this.dailyStudyHours,
    this.examDate,
    this.status,
  });

  @JsonKey(name: 'schedule_id')
  final String? scheduleId;

  @JsonKey(name: 'student_id')
  final String? studentId;

  @JsonKey(name: 'exam_type')
  final String? examType;

  @JsonKey(name: 'total_days', fromJson: _toInt)
  final int? totalDays;

  @JsonKey(name: 'daily_study_hours', fromJson: _toDouble)
  final double? dailyStudyHours;

  @JsonKey(name: 'exam_date', fromJson: _dateToString)
  final String? examDate;

  final String? status;

  factory ScheduleSummary.fromJson(Map<String, dynamic> json) =>
      _$ScheduleSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$ScheduleSummaryToJson(this);
}
