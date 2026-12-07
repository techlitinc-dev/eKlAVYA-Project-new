import 'package:json_annotation/json_annotation.dart';

part 'analytics_dtos.g.dart';

int _toInt(dynamic val) {
  if (val == null) return 0;
  if (val is int) return val;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val) ?? 0;
  return 0;
}

int? _toNullableInt(dynamic val) {
  if (val == null) return null;
  if (val is int) return val;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val);
  return null;
}

double _toDouble(dynamic val) {
  if (val == null) return 0.0;
  if (val is double) return val;
  if (val is num) return val.toDouble();
  if (val is String) return double.tryParse(val) ?? 0.0;
  return 0.0;
}

double? _toNullableDouble(dynamic val) {
  if (val == null) return null;
  if (val is double) return val;
  if (val is num) return val.toDouble();
  if (val is String) return double.tryParse(val);
  return null;
}

List<String> _toStringList(dynamic val) {
  if (val == null || val is! List) return const [];
  return val.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).toList();
}

Map<String, String> _toMapStringString(dynamic val) {
  if (val == null || val is! Map) return const {};
  return val.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
}

List<Map<String, dynamic>> _toMapList(dynamic val) {
  if (val == null || val is! List) return const [];
  return val
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
}

/// Request payload for POST `/api/analytics/generate` (Phase 10 text.md §1.1).
@JsonSerializable()
class AnalyticsRequest {
  const AnalyticsRequest({
    required this.testId,
    required this.studentId,
    required this.answers,
    this.includeAiInsights = true,
    this.useCache = true,
  });

  @JsonKey(name: 'test_id')
  final String testId;

  @JsonKey(name: 'student_id')
  final String studentId;

  @JsonKey(fromJson: _toMapStringString)
  final Map<String, String> answers;

  @JsonKey(name: 'include_ai_insights')
  final bool includeAiInsights;

  @JsonKey(name: 'use_cache')
  final bool useCache;

  factory AnalyticsRequest.fromJson(Map<String, dynamic> json) =>
      _$AnalyticsRequestFromJson(json);

  Map<String, dynamic> toJson() => _$AnalyticsRequestToJson(this);
}

/// Initial 202 response from POST `/api/analytics/generate` (text.md §1.1).
@JsonSerializable()
class AnalyticsResponse {
  const AnalyticsResponse({
    required this.analyticsId,
    required this.status,
    this.message,
    this.report,
    this.error,
    this.progress,
  });

  @JsonKey(name: 'analytics_id')
  final String analyticsId;

  final String status;
  final String? message;
  final AnalyticsReport? report;
  final String? error;

  @JsonKey(fromJson: _toNullableDouble)
  final double? progress;

  factory AnalyticsResponse.fromJson(Map<String, dynamic> json) =>
      _$AnalyticsResponseFromJson(json);

  Map<String, dynamic> toJson() => _$AnalyticsResponseToJson(this);
}

/// High-level performance summary in [AnalyticsReport] (text.md §2).
@JsonSerializable()
class AnalyticsOverview {
  const AnalyticsOverview({
    required this.testId,
    required this.studentId,
    required this.examType,
    required this.totalScore,
    required this.maxScore,
    required this.percentage,
    this.percentile,
    required this.accuracy,
    this.timeTaken,
    required this.totalQuestions,
    required this.attempted,
    required this.correct,
    required this.incorrect,
    required this.unattempted,
  });

  @JsonKey(name: 'test_id')
  final String testId;

  @JsonKey(name: 'student_id')
  final String studentId;

  @JsonKey(name: 'exam_type')
  final String examType;

  @JsonKey(name: 'total_score', fromJson: _toInt)
  final int totalScore;

  @JsonKey(name: 'max_score', fromJson: _toInt)
  final int maxScore;

  @JsonKey(fromJson: _toDouble)
  final double percentage;

  @JsonKey(fromJson: _toNullableDouble)
  final double? percentile;

  @JsonKey(fromJson: _toDouble)
  final double accuracy;

  @JsonKey(name: 'time_taken', fromJson: _toNullableInt)
  final int? timeTaken;

  @JsonKey(name: 'total_questions', fromJson: _toInt)
  final int totalQuestions;

  @JsonKey(fromJson: _toInt)
  final int attempted;

  @JsonKey(fromJson: _toInt)
  final int correct;

  @JsonKey(fromJson: _toInt)
  final int incorrect;

  @JsonKey(fromJson: _toInt)
  final int unattempted;

  factory AnalyticsOverview.fromJson(Map<String, dynamic> json) =>
      _$AnalyticsOverviewFromJson(json);

  Map<String, dynamic> toJson() => _$AnalyticsOverviewToJson(this);
}

/// Detailed performance breakdown per subject (text.md §2).
@JsonSerializable()
class SubjectAnalysis {
  const SubjectAnalysis({
    required this.subject,
    required this.score,
    required this.maxScore,
    required this.percentage,
    required this.accuracy,
    required this.totalQuestions,
    required this.attempted,
    required this.correct,
    required this.incorrect,
    this.strengths = const [],
    this.weaknesses = const [],
    this.aiInsights,
    this.topTopics = const [],
    this.weakTopics = const [],
  });

  final String subject;

  @JsonKey(fromJson: _toInt)
  final int score;

  @JsonKey(name: 'max_score', fromJson: _toInt)
  final int maxScore;

  @JsonKey(fromJson: _toDouble)
  final double percentage;

  @JsonKey(fromJson: _toDouble)
  final double accuracy;

  @JsonKey(name: 'total_questions', fromJson: _toInt)
  final int totalQuestions;

  @JsonKey(fromJson: _toInt)
  final int attempted;

  @JsonKey(fromJson: _toInt)
  final int correct;

  @JsonKey(fromJson: _toInt)
  final int incorrect;

  @JsonKey(fromJson: _toStringList)
  final List<String> strengths;

  @JsonKey(fromJson: _toStringList)
  final List<String> weaknesses;

  @JsonKey(name: 'ai_insights')
  final String? aiInsights;

  @JsonKey(name: 'top_topics', fromJson: _toStringList)
  final List<String> topTopics;

  @JsonKey(name: 'weak_topics', fromJson: _toStringList)
  final List<String> weakTopics;

  factory SubjectAnalysis.fromJson(Map<String, dynamic> json) =>
      _$SubjectAnalysisFromJson(json);

  Map<String, dynamic> toJson() => _$SubjectAnalysisToJson(this);
}

/// Performance analysis per topic (text.md §2).
@JsonSerializable()
class TopicAnalysis {
  const TopicAnalysis({
    required this.topic,
    required this.subject,
    required this.accuracy,
    required this.totalQuestions,
    required this.correct,
    required this.incorrect,
    required this.priority,
    required this.estimatedHours,
    required this.recommendation,
    this.performanceLevel,
    this.gapFromBenchmark,
  });

  final String topic;
  final String subject;

  @JsonKey(fromJson: _toDouble)
  final double accuracy;

  @JsonKey(name: 'total_questions', fromJson: _toInt)
  final int totalQuestions;

  @JsonKey(fromJson: _toInt)
  final int correct;

  @JsonKey(fromJson: _toInt)
  final int incorrect;

  /// Normalized priority: HIGH, MEDIUM, LOW.
  final String priority;

  @JsonKey(name: 'estimated_hours', fromJson: _toDouble)
  final double estimatedHours;

  final String recommendation;

  @JsonKey(name: 'performance_level')
  final String? performanceLevel;

  @JsonKey(name: 'gap_from_benchmark', fromJson: _toNullableDouble)
  final double? gapFromBenchmark;

  factory TopicAnalysis.fromJson(Map<String, dynamic> json) =>
      _$TopicAnalysisFromJson(json);

  Map<String, dynamic> toJson() => _$TopicAnalysisToJson(this);
}

/// Qualitative AI insights, strengths, weaknesses, and study recommendations (text.md §2).
@JsonSerializable()
class AnalyticsInsights {
  const AnalyticsInsights({
    this.strengths = const [],
    this.weaknesses = const [],
    this.learningPatterns = const [],
    this.overallAssessment = '',
    this.studyStrategy = '',
  });

  @JsonKey(fromJson: _toMapList)
  final List<Map<String, dynamic>> strengths;

  @JsonKey(fromJson: _toMapList)
  final List<Map<String, dynamic>> weaknesses;

  @JsonKey(name: 'learning_patterns', fromJson: _toStringList)
  final List<String> learningPatterns;

  @JsonKey(name: 'overall_assessment')
  final String overallAssessment;

  @JsonKey(name: 'study_strategy')
  final String studyStrategy;

  factory AnalyticsInsights.fromJson(Map<String, dynamic> json) =>
      _$AnalyticsInsightsFromJson(json);

  Map<String, dynamic> toJson() => _$AnalyticsInsightsToJson(this);
}

/// High-priority weak topic requiring targeted study action (text.md §2).
@JsonSerializable()
class PriorityTopic {
  const PriorityTopic({
    required this.topic,
    required this.subject,
    required this.priority,
    required this.reason,
    required this.estimatedHours,
    required this.currentAccuracy,
    required this.targetAccuracy,
    this.actionItems = const [],
  });

  final String topic;
  final String subject;
  final String priority;
  final String reason;

  @JsonKey(name: 'estimated_hours', fromJson: _toDouble)
  final double estimatedHours;

  @JsonKey(name: 'current_accuracy', fromJson: _toDouble)
  final double currentAccuracy;

  @JsonKey(name: 'target_accuracy', fromJson: _toDouble)
  final double targetAccuracy;

  @JsonKey(name: 'action_items', fromJson: _toStringList)
  final List<String> actionItems;

  factory PriorityTopic.fromJson(Map<String, dynamic> json) =>
      _$PriorityTopicFromJson(json);

  Map<String, dynamic> toJson() => _$PriorityTopicToJson(this);
}

/// Visual presentation data bundles (optional, text.md §2).
@JsonSerializable()
class VisualizationData {
  const VisualizationData({
    this.accuracyBySubject,
    this.timeSpentBySubject,
    this.scoreComparison,
  });

  @JsonKey(name: 'accuracy_by_subject')
  final Map<String, dynamic>? accuracyBySubject;

  @JsonKey(name: 'time_spent_by_subject')
  final Map<String, dynamic>? timeSpentBySubject;

  @JsonKey(name: 'score_comparison')
  final Map<String, dynamic>? scoreComparison;

  factory VisualizationData.fromJson(Map<String, dynamic> json) =>
      _$VisualizationDataFromJson(json);

  Map<String, dynamic> toJson() => _$VisualizationDataToJson(this);
}

/// Complete diagnostic analytics report (bare response from GET `/api/analytics/{id}`, text.md §1.2 & §2).
@JsonSerializable()
class AnalyticsReport {
  const AnalyticsReport({
    this.analyticsId,
    required this.overview,
    this.subjectAnalysis = const [],
    this.topicAnalysis = const [],
    this.aiInsights,
    this.priorityTopics = const [],
    this.visualizationData,
    this.metadata,
    this.generatedAt,
  });

  @JsonKey(name: 'analytics_id')
  final String? analyticsId;

  final AnalyticsOverview overview;

  @JsonKey(name: 'subject_analysis')
  final List<SubjectAnalysis> subjectAnalysis;

  @JsonKey(name: 'topic_analysis')
  final List<TopicAnalysis> topicAnalysis;

  @JsonKey(name: 'ai_insights')
  final AnalyticsInsights? aiInsights;

  @JsonKey(name: 'priority_topics')
  final List<PriorityTopic> priorityTopics;

  @JsonKey(name: 'visualization_data')
  final VisualizationData? visualizationData;

  final Map<String, dynamic>? metadata;

  @JsonKey(name: 'generated_at')
  final String? generatedAt;

  factory AnalyticsReport.fromJson(Map<String, dynamic> json) =>
      _$AnalyticsReportFromJson(json);

  Map<String, dynamic> toJson() => _$AnalyticsReportToJson(this);
}
