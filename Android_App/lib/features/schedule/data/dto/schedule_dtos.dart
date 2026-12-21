import 'package:json_annotation/json_annotation.dart';

part 'schedule_dtos.g.dart';

int _toInt(dynamic val) {
  if (val == null) return 0;
  if (val is int) return val;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val) ?? 0;
  return 0;
}

double _toDouble(dynamic val) {
  if (val == null) return 0.0;
  if (val is double) return val;
  if (val is num) return val.toDouble();
  if (val is String) return double.tryParse(val) ?? 0.0;
  return 0.0;
}

bool _toBool(dynamic val) {
  if (val == null) return false;
  if (val is bool) return val;
  if (val is String) return val.toLowerCase() == 'true';
  return false;
}

List<String> _toStringList(dynamic val) {
  if (val == null || val is! List) return const [];
  return val.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).toList();
}

List<int> _toIntList(dynamic val) {
  if (val == null || val is! List) return const [];
  return val.map((e) => _toInt(e)).toList();
}

List<Map<String, dynamic>> _toMapList(dynamic val) {
  if (val == null || val is! List) return const [];
  return val
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
}

/// Request payload for POST `/api/schedule/generate` (Phase 11 text.md §2.1).
@JsonSerializable()
class ScheduleRequest {
  const ScheduleRequest({
    required this.studentId,
    required this.analyticsId,
    required this.examType,
    required this.examDate,
    this.dailyStudyHours = 4.0,
    this.preferences,
  });

  factory ScheduleRequest.fromJson(Map<String, dynamic> json) =>
      _$ScheduleRequestFromJson(json);

  Map<String, dynamic> toJson() => _$ScheduleRequestToJson(this);

  @JsonKey(name: 'student_id')
  final String studentId;

  @JsonKey(name: 'analytics_id')
  final String analyticsId;

  @JsonKey(name: 'exam_type')
  final String examType;

  @JsonKey(name: 'exam_date')
  final String examDate;

  @JsonKey(name: 'daily_study_hours', fromJson: _toDouble)
  final double dailyStudyHours;

  final Map<String, dynamic>? preferences;
}

/// Priority and metadata for a topic in the schedule (Phase 11 text.md §3).
@JsonSerializable()
class TopicPriority {
  const TopicPriority({
    required this.topic,
    required this.subject,
    required this.priorityScore,
    required this.currentAccuracy,
    this.targetAccuracy = 80.0,
    required this.weightage,
    required this.estimatedHours,
    required this.difficulty,
    required this.priorityLevel,
  });

  factory TopicPriority.fromJson(Map<String, dynamic> json) =>
      _$TopicPriorityFromJson(json);

  Map<String, dynamic> toJson() => _$TopicPriorityToJson(this);

  final String topic;
  final String subject;

  @JsonKey(name: 'priority_score', fromJson: _toDouble)
  final double priorityScore;

  @JsonKey(name: 'current_accuracy', fromJson: _toDouble)
  final double currentAccuracy;

  @JsonKey(name: 'target_accuracy', fromJson: _toDouble)
  final double targetAccuracy;

  @JsonKey(fromJson: _toDouble)
  final double weightage;

  @JsonKey(name: 'estimated_hours', fromJson: _toDouble)
  final double estimatedHours;

  final String difficulty;

  @JsonKey(name: 'priority_level')
  final String priorityLevel;
}

/// Topic details for a specific day in the schedule (Phase 11 text.md §3).
@JsonSerializable()
class DailyTopic {
  const DailyTopic({
    required this.topic,
    required this.subject,
    required this.priority,
    required this.estimatedHours,
    this.subtopics = const [],
    this.resources = const [],
    this.goals = const [],
  });

  factory DailyTopic.fromJson(Map<String, dynamic> json) =>
      _$DailyTopicFromJson(json);

  Map<String, dynamic> toJson() => _$DailyTopicToJson(this);

  final String topic;
  final String subject;
  final String priority;

  @JsonKey(name: 'estimated_hours', fromJson: _toDouble)
  final double estimatedHours;

  @JsonKey(fromJson: _toStringList)
  final List<String> subtopics;

  @JsonKey(fromJson: _toStringList)
  final List<String> resources;

  @JsonKey(fromJson: _toStringList)
  final List<String> goals;
}

/// Complete study plan for a single day (Phase 11 text.md §3).
@JsonSerializable()
class ScheduleDay {
  const ScheduleDay({
    required this.dayNumber,
    required this.scheduleDate,
    this.subjects = const [],
    this.topics = const [],
    required this.totalHours,
    this.milestones = const [],
    this.completed = false,
    this.completionPercentage = 0.0,
  });

  factory ScheduleDay.fromJson(Map<String, dynamic> json) =>
      _$ScheduleDayFromJson(json);

  Map<String, dynamic> toJson() => _$ScheduleDayToJson(this);

  @JsonKey(name: 'day_number', fromJson: _toInt)
  final int dayNumber;

  @JsonKey(name: 'schedule_date')
  final String scheduleDate;

  @JsonKey(fromJson: _toStringList)
  final List<String> subjects;

  final List<DailyTopic> topics;

  @JsonKey(name: 'total_hours', fromJson: _toDouble)
  final double totalHours;

  @JsonKey(fromJson: _toStringList)
  final List<String> milestones;

  @JsonKey(fromJson: _toBool)
  final bool completed;

  @JsonKey(name: 'completion_percentage', fromJson: _toDouble)
  final double completionPercentage;

  ScheduleDay copyWith({
    int? dayNumber,
    String? scheduleDate,
    List<String>? subjects,
    List<DailyTopic>? topics,
    double? totalHours,
    List<String>? milestones,
    bool? completed,
    double? completionPercentage,
  }) {
    return ScheduleDay(
      dayNumber: dayNumber ?? this.dayNumber,
      scheduleDate: scheduleDate ?? this.scheduleDate,
      subjects: subjects ?? this.subjects,
      topics: topics ?? this.topics,
      totalHours: totalHours ?? this.totalHours,
      milestones: milestones ?? this.milestones,
      completed: completed ?? this.completed,
      completionPercentage: completionPercentage ?? this.completionPercentage,
    );
  }
}

/// Complete AI-generated study schedule with all days and metadata (Phase 11 text.md §3).
@JsonSerializable()
class Schedule {
  const Schedule({
    required this.scheduleId,
    required this.studentId,
    required this.analyticsId,
    required this.examType,
    required this.examDate,
    required this.generatedDate,
    required this.totalDays,
    required this.dailyStudyHours,
    this.status = 'active',
    this.days = const [],
    this.revisionDays = const [],
    this.practiceTestDays = const [],
    this.bufferDays = const [],
    this.priorityTopics = const [],
    this.source,
  });

  factory Schedule.fromJson(Map<String, dynamic> json) =>
      _$ScheduleFromJson(json);

  Map<String, dynamic> toJson() => _$ScheduleToJson(this);

  @JsonKey(name: 'schedule_id')
  final String scheduleId;

  @JsonKey(name: 'student_id')
  final String studentId;

  @JsonKey(name: 'analytics_id')
  final String analyticsId;

  @JsonKey(name: 'exam_type')
  final String examType;

  @JsonKey(name: 'exam_date')
  final String examDate;

  @JsonKey(name: 'generated_date')
  final String generatedDate;

  @JsonKey(name: 'total_days', fromJson: _toInt)
  final int totalDays;

  @JsonKey(name: 'daily_study_hours', fromJson: _toDouble)
  final double dailyStudyHours;

  final String status;

  final List<ScheduleDay> days;

  @JsonKey(name: 'revision_days', fromJson: _toIntList)
  final List<int> revisionDays;

  @JsonKey(name: 'practice_test_days', fromJson: _toIntList)
  final List<int> practiceTestDays;

  @JsonKey(name: 'buffer_days', fromJson: _toIntList)
  final List<int> bufferDays;

  @JsonKey(name: 'priority_topics')
  final List<TopicPriority> priorityTopics;

  final String? source;

  Schedule copyWith({
    String? scheduleId,
    String? studentId,
    String? analyticsId,
    String? examType,
    String? examDate,
    String? generatedDate,
    int? totalDays,
    double? dailyStudyHours,
    String? status,
    List<ScheduleDay>? days,
    List<int>? revisionDays,
    List<int>? practiceTestDays,
    List<int>? bufferDays,
    List<TopicPriority>? priorityTopics,
    String? source,
  }) {
    return Schedule(
      scheduleId: scheduleId ?? this.scheduleId,
      studentId: studentId ?? this.studentId,
      analyticsId: analyticsId ?? this.analyticsId,
      examType: examType ?? this.examType,
      examDate: examDate ?? this.examDate,
      generatedDate: generatedDate ?? this.generatedDate,
      totalDays: totalDays ?? this.totalDays,
      dailyStudyHours: dailyStudyHours ?? this.dailyStudyHours,
      status: status ?? this.status,
      days: days ?? this.days,
      revisionDays: revisionDays ?? this.revisionDays,
      practiceTestDays: practiceTestDays ?? this.practiceTestDays,
      bufferDays: bufferDays ?? this.bufferDays,
      priorityTopics: priorityTopics ?? this.priorityTopics,
      source: source ?? this.source,
    );
  }
}

/// Daily topic completion item inside [ProgressUpdate] (Phase 11 text.md §2.8).
@JsonSerializable()
class ProgressTopicItem {
  const ProgressTopicItem({
    required this.topic,
    this.timeSpent = 0.0,
    this.completionPercentage = 0.0,
    this.notes,
  });

  factory ProgressTopicItem.fromJson(Map<String, dynamic> json) =>
      _$ProgressTopicItemFromJson(json);

  Map<String, dynamic> toJson() => _$ProgressTopicItemToJson(this);

  final String topic;

  @JsonKey(name: 'time_spent', fromJson: _toDouble)
  final double timeSpent;

  @JsonKey(name: 'completion_percentage', fromJson: _toDouble)
  final double completionPercentage;

  final String? notes;
}

/// Request and response body for POST `/api/schedule/progress/update` (Phase 11 text.md §2.8).
@JsonSerializable()
class ProgressUpdate {
  const ProgressUpdate({
    required this.scheduleId,
    required this.dayNumber,
    required this.updateDate,
    required this.status,
    this.topicsCompleted = const [],
    this.totalTimeSpent = 0.0,
    this.completionPercentage = 0.0,
    this.nextDayAdjustments = const [],
  });

  factory ProgressUpdate.fromJson(Map<String, dynamic> json) =>
      _$ProgressUpdateFromJson(json);

  Map<String, dynamic> toJson() => _$ProgressUpdateToJson(this);

  @JsonKey(name: 'schedule_id')
  final String scheduleId;

  @JsonKey(name: 'day_number', fromJson: _toInt)
  final int dayNumber;

  @JsonKey(name: 'update_date')
  final String updateDate;

  final String status;

  @JsonKey(name: 'topics_completed', fromJson: _toMapList)
  final List<Map<String, dynamic>> topicsCompleted;

  @JsonKey(name: 'total_time_spent', fromJson: _toDouble)
  final double totalTimeSpent;

  @JsonKey(name: 'completion_percentage', fromJson: _toDouble)
  final double completionPercentage;

  @JsonKey(name: 'next_day_adjustments', fromJson: _toStringList)
  final List<String> nextDayAdjustments;
}

/// Progress summary dictionary from GET `/api/schedule/progress/{schedule_id}` (Phase 11 text.md §2.9).
@JsonSerializable()
class ProgressSummary {
  const ProgressSummary({
    this.scheduleId,
    this.totalDays = 0,
    this.daysCompleted = 0,
    this.daysRemaining = 0,
    this.totalTopics = 0,
    this.topicsCompleted = 0,
    this.topicsRemaining = 0,
    this.totalHoursStudied = 0.0,
    this.completionPercentage = 0.0,
    this.daysBehind = 0,
    this.daysAhead = 0,
    this.averageDailyStudyTime = 0.0,
    this.currentStudyStreak = 0,
    this.status,
    this.examDate,
    this.daysUntilExam = 0,
  });

  factory ProgressSummary.fromJson(Map<String, dynamic> json) =>
      _$ProgressSummaryFromJson(json);

  Map<String, dynamic> toJson() => _$ProgressSummaryToJson(this);

  @JsonKey(name: 'schedule_id')
  final String? scheduleId;

  @JsonKey(name: 'total_days', fromJson: _toInt)
  final int totalDays;

  @JsonKey(name: 'days_completed', fromJson: _toInt)
  final int daysCompleted;

  @JsonKey(name: 'days_remaining', fromJson: _toInt)
  final int daysRemaining;

  @JsonKey(name: 'total_topics', fromJson: _toInt)
  final int totalTopics;

  @JsonKey(name: 'topics_completed', fromJson: _toInt)
  final int topicsCompleted;

  @JsonKey(name: 'topics_remaining', fromJson: _toInt)
  final int topicsRemaining;

  @JsonKey(name: 'total_hours_studied', fromJson: _toDouble)
  final double totalHoursStudied;

  @JsonKey(name: 'completion_percentage', fromJson: _toDouble)
  final double completionPercentage;

  @JsonKey(name: 'days_behind', fromJson: _toInt)
  final int daysBehind;

  @JsonKey(name: 'days_ahead', fromJson: _toInt)
  final int daysAhead;

  @JsonKey(name: 'average_daily_study_time', fromJson: _toDouble)
  final double averageDailyStudyTime;

  @JsonKey(name: 'current_study_streak', fromJson: _toInt)
  final int currentStudyStreak;

  final String? status;

  @JsonKey(name: 'exam_date')
  final String? examDate;

  @JsonKey(name: 'days_until_exam', fromJson: _toInt)
  final int daysUntilExam;
}

/// Request body for POST `/api/schedule/{schedule_id}/regenerate` (Phase 11 text.md §2.5).
@JsonSerializable()
class RegenerateRequest {
  const RegenerateRequest({
    required this.currentDay,
    this.reason,
  });

  factory RegenerateRequest.fromJson(Map<String, dynamic> json) =>
      _$RegenerateRequestFromJson(json);

  Map<String, dynamic> toJson() => _$RegenerateRequestToJson(this);

  @JsonKey(name: 'current_day', fromJson: _toInt)
  final int currentDay;

  final String? reason;
}

/// Request body for PUT `/api/schedule/{schedule_id}` (Phase 11 text.md §2.6).
@JsonSerializable()
class UpdateScheduleRequest {
  const UpdateScheduleRequest({
    required this.updates,
  });

  factory UpdateScheduleRequest.fromJson(Map<String, dynamic> json) =>
      _$UpdateScheduleRequestFromJson(json);

  Map<String, dynamic> toJson() => _$UpdateScheduleRequestToJson(this);

  final Map<String, dynamic> updates;
}

/// Enriched topic for GET `/api/schedule/progress/today?schedule_id=` (Phase 11 text.md §2.10).
@JsonSerializable()
class TodayTopicItem {
  const TodayTopicItem({
    required this.topic,
    required this.subject,
    required this.estimatedHours,
    this.subtopics = const [],
    this.resources = const [],
    this.goals = const [],
    this.priority,
    this.difficulty,
  });

  factory TodayTopicItem.fromJson(Map<String, dynamic> json) =>
      _$TodayTopicItemFromJson(json);

  Map<String, dynamic> toJson() => _$TodayTopicItemToJson(this);

  final String topic;
  final String subject;

  @JsonKey(name: 'estimated_hours', fromJson: _toDouble)
  final double estimatedHours;

  @JsonKey(fromJson: _toStringList)
  final List<String> subtopics;

  @JsonKey(fromJson: _toStringList)
  final List<String> resources;

  @JsonKey(fromJson: _toStringList)
  final List<String> goals;

  final String? priority;
  final String? difficulty;
}
