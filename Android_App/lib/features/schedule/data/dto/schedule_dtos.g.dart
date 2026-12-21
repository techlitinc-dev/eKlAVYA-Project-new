// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'schedule_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ScheduleRequest _$ScheduleRequestFromJson(Map<String, dynamic> json) =>
    ScheduleRequest(
      studentId: json['student_id'] as String,
      analyticsId: json['analytics_id'] as String,
      examType: json['exam_type'] as String,
      examDate: json['exam_date'] as String,
      dailyStudyHours: json['daily_study_hours'] == null
          ? 4.0
          : _toDouble(json['daily_study_hours']),
      preferences: json['preferences'] as Map<String, dynamic>?,
    );

Map<String, dynamic> _$ScheduleRequestToJson(ScheduleRequest instance) =>
    <String, dynamic>{
      'student_id': instance.studentId,
      'analytics_id': instance.analyticsId,
      'exam_type': instance.examType,
      'exam_date': instance.examDate,
      'daily_study_hours': instance.dailyStudyHours,
      'preferences': instance.preferences,
    };

TopicPriority _$TopicPriorityFromJson(Map<String, dynamic> json) =>
    TopicPriority(
      topic: json['topic'] as String,
      subject: json['subject'] as String,
      priorityScore: _toDouble(json['priority_score']),
      currentAccuracy: _toDouble(json['current_accuracy']),
      targetAccuracy: json['target_accuracy'] == null
          ? 80.0
          : _toDouble(json['target_accuracy']),
      weightage: _toDouble(json['weightage']),
      estimatedHours: _toDouble(json['estimated_hours']),
      difficulty: json['difficulty'] as String,
      priorityLevel: json['priority_level'] as String,
    );

Map<String, dynamic> _$TopicPriorityToJson(TopicPriority instance) =>
    <String, dynamic>{
      'topic': instance.topic,
      'subject': instance.subject,
      'priority_score': instance.priorityScore,
      'current_accuracy': instance.currentAccuracy,
      'target_accuracy': instance.targetAccuracy,
      'weightage': instance.weightage,
      'estimated_hours': instance.estimatedHours,
      'difficulty': instance.difficulty,
      'priority_level': instance.priorityLevel,
    };

DailyTopic _$DailyTopicFromJson(Map<String, dynamic> json) => DailyTopic(
  topic: json['topic'] as String,
  subject: json['subject'] as String,
  priority: json['priority'] as String,
  estimatedHours: _toDouble(json['estimated_hours']),
  subtopics: json['subtopics'] == null
      ? const []
      : _toStringList(json['subtopics']),
  resources: json['resources'] == null
      ? const []
      : _toStringList(json['resources']),
  goals: json['goals'] == null ? const [] : _toStringList(json['goals']),
);

Map<String, dynamic> _$DailyTopicToJson(DailyTopic instance) =>
    <String, dynamic>{
      'topic': instance.topic,
      'subject': instance.subject,
      'priority': instance.priority,
      'estimated_hours': instance.estimatedHours,
      'subtopics': instance.subtopics,
      'resources': instance.resources,
      'goals': instance.goals,
    };

ScheduleDay _$ScheduleDayFromJson(Map<String, dynamic> json) => ScheduleDay(
  dayNumber: _toInt(json['day_number']),
  scheduleDate: json['schedule_date'] as String,
  subjects: json['subjects'] == null
      ? const []
      : _toStringList(json['subjects']),
  topics:
      (json['topics'] as List<dynamic>?)
          ?.map((e) => DailyTopic.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  totalHours: _toDouble(json['total_hours']),
  milestones: json['milestones'] == null
      ? const []
      : _toStringList(json['milestones']),
  completed: json['completed'] == null ? false : _toBool(json['completed']),
  completionPercentage: json['completion_percentage'] == null
      ? 0.0
      : _toDouble(json['completion_percentage']),
);

Map<String, dynamic> _$ScheduleDayToJson(ScheduleDay instance) =>
    <String, dynamic>{
      'day_number': instance.dayNumber,
      'schedule_date': instance.scheduleDate,
      'subjects': instance.subjects,
      'topics': instance.topics,
      'total_hours': instance.totalHours,
      'milestones': instance.milestones,
      'completed': instance.completed,
      'completion_percentage': instance.completionPercentage,
    };

Schedule _$ScheduleFromJson(Map<String, dynamic> json) => Schedule(
  scheduleId: json['schedule_id'] as String,
  studentId: json['student_id'] as String,
  analyticsId: json['analytics_id'] as String,
  examType: json['exam_type'] as String,
  examDate: json['exam_date'] as String,
  generatedDate: json['generated_date'] as String,
  totalDays: _toInt(json['total_days']),
  dailyStudyHours: _toDouble(json['daily_study_hours']),
  status: json['status'] as String? ?? 'active',
  days:
      (json['days'] as List<dynamic>?)
          ?.map((e) => ScheduleDay.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  revisionDays: json['revision_days'] == null
      ? const []
      : _toIntList(json['revision_days']),
  practiceTestDays: json['practice_test_days'] == null
      ? const []
      : _toIntList(json['practice_test_days']),
  bufferDays: json['buffer_days'] == null
      ? const []
      : _toIntList(json['buffer_days']),
  priorityTopics:
      (json['priority_topics'] as List<dynamic>?)
          ?.map((e) => TopicPriority.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  source: json['source'] as String? ?? json['generation_source'] as String?,
);

Map<String, dynamic> _$ScheduleToJson(Schedule instance) => <String, dynamic>{
  'schedule_id': instance.scheduleId,
  'student_id': instance.studentId,
  'analytics_id': instance.analyticsId,
  'exam_type': instance.examType,
  'exam_date': instance.examDate,
  'generated_date': instance.generatedDate,
  'total_days': instance.totalDays,
  'daily_study_hours': instance.dailyStudyHours,
  'status': instance.status,
  'days': instance.days,
  'revision_days': instance.revisionDays,
  'practice_test_days': instance.practiceTestDays,
  'buffer_days': instance.bufferDays,
  'priority_topics': instance.priorityTopics,
  if (instance.source != null) 'source': instance.source,
};

ProgressTopicItem _$ProgressTopicItemFromJson(Map<String, dynamic> json) =>
    ProgressTopicItem(
      topic: json['topic'] as String,
      timeSpent: json['time_spent'] == null
          ? 0.0
          : _toDouble(json['time_spent']),
      completionPercentage: json['completion_percentage'] == null
          ? 0.0
          : _toDouble(json['completion_percentage']),
      notes: json['notes'] as String?,
    );

Map<String, dynamic> _$ProgressTopicItemToJson(ProgressTopicItem instance) =>
    <String, dynamic>{
      'topic': instance.topic,
      'time_spent': instance.timeSpent,
      'completion_percentage': instance.completionPercentage,
      'notes': instance.notes,
    };

ProgressUpdate _$ProgressUpdateFromJson(Map<String, dynamic> json) =>
    ProgressUpdate(
      scheduleId: json['schedule_id'] as String,
      dayNumber: _toInt(json['day_number']),
      updateDate: json['update_date'] as String,
      status: json['status'] as String,
      topicsCompleted: json['topics_completed'] == null
          ? const []
          : _toMapList(json['topics_completed']),
      totalTimeSpent: json['total_time_spent'] == null
          ? 0.0
          : _toDouble(json['total_time_spent']),
      completionPercentage: json['completion_percentage'] == null
          ? 0.0
          : _toDouble(json['completion_percentage']),
      nextDayAdjustments: json['next_day_adjustments'] == null
          ? const []
          : _toStringList(json['next_day_adjustments']),
    );

Map<String, dynamic> _$ProgressUpdateToJson(ProgressUpdate instance) =>
    <String, dynamic>{
      'schedule_id': instance.scheduleId,
      'day_number': instance.dayNumber,
      'update_date': instance.updateDate,
      'status': instance.status,
      'topics_completed': instance.topicsCompleted,
      'total_time_spent': instance.totalTimeSpent,
      'completion_percentage': instance.completionPercentage,
      'next_day_adjustments': instance.nextDayAdjustments,
    };

ProgressSummary _$ProgressSummaryFromJson(Map<String, dynamic> json) =>
    ProgressSummary(
      scheduleId: json['schedule_id'] as String?,
      totalDays: json['total_days'] == null ? 0 : _toInt(json['total_days']),
      daysCompleted: json['days_completed'] == null
          ? 0
          : _toInt(json['days_completed']),
      daysRemaining: json['days_remaining'] == null
          ? 0
          : _toInt(json['days_remaining']),
      totalTopics: json['total_topics'] == null
          ? 0
          : _toInt(json['total_topics']),
      topicsCompleted: json['topics_completed'] == null
          ? 0
          : _toInt(json['topics_completed']),
      topicsRemaining: json['topics_remaining'] == null
          ? 0
          : _toInt(json['topics_remaining']),
      totalHoursStudied: json['total_hours_studied'] == null
          ? 0.0
          : _toDouble(json['total_hours_studied']),
      completionPercentage: json['completion_percentage'] == null
          ? 0.0
          : _toDouble(json['completion_percentage']),
      daysBehind: json['days_behind'] == null ? 0 : _toInt(json['days_behind']),
      daysAhead: json['days_ahead'] == null ? 0 : _toInt(json['days_ahead']),
      averageDailyStudyTime: json['average_daily_study_time'] == null
          ? 0.0
          : _toDouble(json['average_daily_study_time']),
      currentStudyStreak: json['current_study_streak'] == null
          ? 0
          : _toInt(json['current_study_streak']),
      status: json['status'] as String?,
      examDate: json['exam_date'] as String?,
      daysUntilExam: json['days_until_exam'] == null
          ? 0
          : _toInt(json['days_until_exam']),
    );

Map<String, dynamic> _$ProgressSummaryToJson(ProgressSummary instance) =>
    <String, dynamic>{
      'schedule_id': instance.scheduleId,
      'total_days': instance.totalDays,
      'days_completed': instance.daysCompleted,
      'days_remaining': instance.daysRemaining,
      'total_topics': instance.totalTopics,
      'topics_completed': instance.topicsCompleted,
      'topics_remaining': instance.topicsRemaining,
      'total_hours_studied': instance.totalHoursStudied,
      'completion_percentage': instance.completionPercentage,
      'days_behind': instance.daysBehind,
      'days_ahead': instance.daysAhead,
      'average_daily_study_time': instance.averageDailyStudyTime,
      'current_study_streak': instance.currentStudyStreak,
      'status': instance.status,
      'exam_date': instance.examDate,
      'days_until_exam': instance.daysUntilExam,
    };

RegenerateRequest _$RegenerateRequestFromJson(Map<String, dynamic> json) =>
    RegenerateRequest(
      currentDay: _toInt(json['current_day']),
      reason: json['reason'] as String?,
    );

Map<String, dynamic> _$RegenerateRequestToJson(RegenerateRequest instance) =>
    <String, dynamic>{
      'current_day': instance.currentDay,
      if (instance.reason != null) 'reason': instance.reason,
    };

UpdateScheduleRequest _$UpdateScheduleRequestFromJson(
  Map<String, dynamic> json,
) => UpdateScheduleRequest(updates: json['updates'] as Map<String, dynamic>);

Map<String, dynamic> _$UpdateScheduleRequestToJson(
  UpdateScheduleRequest instance,
) => <String, dynamic>{'updates': instance.updates};

TodayTopicItem _$TodayTopicItemFromJson(Map<String, dynamic> json) =>
    TodayTopicItem(
      topic: json['topic'] as String,
      subject: json['subject'] as String,
      estimatedHours: _toDouble(json['estimated_hours']),
      subtopics: json['subtopics'] == null
          ? const []
          : _toStringList(json['subtopics']),
      resources: json['resources'] == null
          ? const []
          : _toStringList(json['resources']),
      goals: json['goals'] == null ? const [] : _toStringList(json['goals']),
      priority: json['priority'] as String?,
      difficulty: json['difficulty'] as String?,
    );

Map<String, dynamic> _$TodayTopicItemToJson(TodayTopicItem instance) =>
    <String, dynamic>{
      'topic': instance.topic,
      'subject': instance.subject,
      'estimated_hours': instance.estimatedHours,
      'subtopics': instance.subtopics,
      'resources': instance.resources,
      'goals': instance.goals,
      'priority': instance.priority,
      'difficulty': instance.difficulty,
    };
