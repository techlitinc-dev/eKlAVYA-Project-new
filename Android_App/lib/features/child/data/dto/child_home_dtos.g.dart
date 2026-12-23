// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'child_home_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TestMetadata _$TestMetadataFromJson(Map<String, dynamic> json) => TestMetadata(
  testId: json['test_id'] as String,
  examType: json['exam_type'] as String,
  studentId: json['student_id'] as String,
  generationDate: _dateToString(json['generation_date']),
  scheduledDate: _dateToString(json['scheduled_date']),
  startDate: _dateToString(json['start_date']),
  submissionDate: _dateToString(json['submission_date']),
  status: json['status'] as String,
);

Map<String, dynamic> _$TestMetadataToJson(TestMetadata instance) =>
    <String, dynamic>{
      'test_id': instance.testId,
      'exam_type': instance.examType,
      'student_id': instance.studentId,
      'generation_date': instance.generationDate,
      'scheduled_date': instance.scheduledDate,
      'start_date': instance.startDate,
      'submission_date': instance.submissionDate,
      'status': instance.status,
    };

AnalyticsReportSummary _$AnalyticsReportSummaryFromJson(
  Map<String, dynamic> json,
) => AnalyticsReportSummary(
  analyticsId: json['analytics_id'] as String?,
  testId: json['test_id'] as String?,
  studentId: json['student_id'] as String?,
  generatedAt: _dateToString(json['generated_at']),
);

Map<String, dynamic> _$AnalyticsReportSummaryToJson(
  AnalyticsReportSummary instance,
) => <String, dynamic>{
  'analytics_id': instance.analyticsId,
  'test_id': instance.testId,
  'student_id': instance.studentId,
  'generated_at': instance.generatedAt,
};

ScheduleSummary _$ScheduleSummaryFromJson(Map<String, dynamic> json) =>
    ScheduleSummary(
      scheduleId: json['schedule_id'] as String?,
      studentId: json['student_id'] as String?,
      examType: json['exam_type'] as String?,
      totalDays: _toInt(json['total_days']),
      dailyStudyHours: _toDouble(json['daily_study_hours']),
      examDate: _dateToString(json['exam_date']),
      status: json['status'] as String?,
    );

Map<String, dynamic> _$ScheduleSummaryToJson(ScheduleSummary instance) =>
    <String, dynamic>{
      'schedule_id': instance.scheduleId,
      'student_id': instance.studentId,
      'exam_type': instance.examType,
      'total_days': instance.totalDays,
      'daily_study_hours': instance.dailyStudyHours,
      'exam_date': instance.examDate,
      'status': instance.status,
    };
