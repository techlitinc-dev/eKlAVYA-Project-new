// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'exam_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AvailableExam _$AvailableExamFromJson(Map<String, dynamic> json) =>
    AvailableExam(
      examType: json['exam_type'] as String,
      examName: json['exam_name'] as String,
      availableDates: (json['available_dates'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      subjects: (json['subjects'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$AvailableExamToJson(AvailableExam instance) =>
    <String, dynamic>{
      'exam_type': instance.examType,
      'exam_name': instance.examName,
      'available_dates': instance.availableDates,
      'subjects': instance.subjects,
    };

AvailableExamsResponse _$AvailableExamsResponseFromJson(
  Map<String, dynamic> json,
) => AvailableExamsResponse(
  exams: (json['exams'] as List<dynamic>)
      .map((e) => AvailableExam.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$AvailableExamsResponseToJson(
  AvailableExamsResponse instance,
) => <String, dynamic>{'exams': instance.exams};

ExamSelectionRequest _$ExamSelectionRequestFromJson(
  Map<String, dynamic> json,
) => ExamSelectionRequest(
  examType: json['exam_type'] as String,
  examDate: json['exam_date'] as String,
  subjectPreferences: Map<String, int>.from(json['subject_preferences'] as Map),
);

Map<String, dynamic> _$ExamSelectionRequestToJson(
  ExamSelectionRequest instance,
) => <String, dynamic>{
  'exam_type': instance.examType,
  'exam_date': instance.examDate,
  'subject_preferences': instance.subjectPreferences,
};

ExamSelectionResponse _$ExamSelectionResponseFromJson(
  Map<String, dynamic> json,
) => ExamSelectionResponse(
  childId: json['child_id'] as String,
  examType: json['exam_type'] as String,
  examDate: _nonNullString(json['exam_date']),
  subjectPreferences: Map<String, int>.from(json['subject_preferences'] as Map),
  daysUntilExam: _toInt(json['days_until_exam']),
  diagnosticTestId: json['diagnostic_test_id'] as String,
  createdAt: _nonNullString(json['created_at']),
);

Map<String, dynamic> _$ExamSelectionResponseToJson(
  ExamSelectionResponse instance,
) => <String, dynamic>{
  'child_id': instance.childId,
  'exam_type': instance.examType,
  'exam_date': instance.examDate,
  'subject_preferences': instance.subjectPreferences,
  'days_until_exam': instance.daysUntilExam,
  'diagnostic_test_id': instance.diagnosticTestId,
  'created_at': instance.createdAt,
};
