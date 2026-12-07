// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'diagnostic_test_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Question _$QuestionFromJson(Map<String, dynamic> json) => Question(
  questionId: json['question_id'] as String,
  questionNumber: _toInt(json['question_number']),
  questionText: json['question_text'] as String,
  options: _optionsFromJson(json['options']),
  correctAnswer: json['correct_answer'] as String?,
  questionType: json['question_type'] as String? ?? 'single_correct',
  marks: json['marks'] == null ? 4 : _toInt(json['marks']),
  negativeMarks: json['negative_marks'] == null
      ? -1
      : _toInt(json['negative_marks']),
  difficulty: json['difficulty'] as String?,
  topic: json['topic'] as String?,
  subject: json['subject'] as String?,
);

Map<String, dynamic> _$QuestionToJson(Question instance) => <String, dynamic>{
  'question_id': instance.questionId,
  'question_number': instance.questionNumber,
  'question_text': instance.questionText,
  'options': instance.options,
  'correct_answer': instance.correctAnswer,
  'question_type': instance.questionType,
  'marks': instance.marks,
  'negative_marks': instance.negativeMarks,
  'difficulty': instance.difficulty,
  'topic': instance.topic,
  'subject': instance.subject,
};

TestSection _$TestSectionFromJson(Map<String, dynamic> json) => TestSection(
  sectionName: json['section_name'] as String,
  subject: json['subject'] as String,
  questions: (json['questions'] as List<dynamic>)
      .map((e) => Question.fromJson(e as Map<String, dynamic>))
      .toList(),
  totalMarks: _toInt(json['total_marks']),
  durationMinutes: (json['duration_minutes'] as num?)?.toInt(),
  instructions: json['instructions'] as String?,
);

Map<String, dynamic> _$TestSectionToJson(TestSection instance) =>
    <String, dynamic>{
      'section_name': instance.sectionName,
      'subject': instance.subject,
      'questions': instance.questions,
      'total_marks': instance.totalMarks,
      'duration_minutes': instance.durationMinutes,
      'instructions': instance.instructions,
    };

DiagnosticTest _$DiagnosticTestFromJson(Map<String, dynamic> json) =>
    DiagnosticTest(
      testId: json['test_id'] as String,
      metadata: json['metadata'] == null
          ? null
          : TestMetadata.fromJson(json['metadata'] as Map<String, dynamic>),
      instructions: json['instructions'] as String?,
      sections: (json['sections'] as List<dynamic>)
          .map((e) => TestSection.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalMarks: _toInt(json['total_marks']),
      durationMinutes: _toInt(json['duration_minutes']),
    );

Map<String, dynamic> _$DiagnosticTestToJson(DiagnosticTest instance) =>
    <String, dynamic>{
      'test_id': instance.testId,
      'metadata': instance.metadata,
      'instructions': instance.instructions,
      'sections': instance.sections,
      'total_marks': instance.totalMarks,
      'duration_minutes': instance.durationMinutes,
    };

TestStartRequest _$TestStartRequestFromJson(Map<String, dynamic> json) =>
    TestStartRequest(studentId: json['student_id'] as String);

Map<String, dynamic> _$TestStartRequestToJson(TestStartRequest instance) =>
    <String, dynamic>{'student_id': instance.studentId};

TestStartResponse _$TestStartResponseFromJson(Map<String, dynamic> json) =>
    TestStartResponse(
      testId: json['test_id'] as String,
      studentId: json['student_id'] as String,
      startTime: _stringOrNull(json['start_time']),
      status: json['status'] as String,
      durationMinutes: (json['duration_minutes'] as num?)?.toInt(),
      totalQuestions: (json['total_questions'] as num?)?.toInt(),
    );

Map<String, dynamic> _$TestStartResponseToJson(TestStartResponse instance) =>
    <String, dynamic>{
      'test_id': instance.testId,
      'student_id': instance.studentId,
      'start_time': instance.startTime,
      'status': instance.status,
      'duration_minutes': instance.durationMinutes,
      'total_questions': instance.totalQuestions,
    };

TestSubmissionRequest _$TestSubmissionRequestFromJson(
  Map<String, dynamic> json,
) => TestSubmissionRequest(
  testId: json['test_id'] as String,
  studentId: json['student_id'] as String,
  answers: _answersFromJson(json['answers']),
  timeTaken: _toInt(json['time_taken']),
  submissionTime: json['submission_time'] as String,
);

Map<String, dynamic> _$TestSubmissionRequestToJson(
  TestSubmissionRequest instance,
) => <String, dynamic>{
  'test_id': instance.testId,
  'student_id': instance.studentId,
  'answers': instance.answers,
  'time_taken': instance.timeTaken,
  'submission_time': instance.submissionTime,
};

SectionScore _$SectionScoreFromJson(Map<String, dynamic> json) => SectionScore(
  sectionName: json['section_name'] as String,
  score: _toInt(json['score']),
  totalMarks: _toInt(json['total_marks']),
  correct: _toInt(json['correct']),
  incorrect: _toInt(json['incorrect']),
  unattempted: _toInt(json['unattempted']),
);

Map<String, dynamic> _$SectionScoreToJson(SectionScore instance) =>
    <String, dynamic>{
      'section_name': instance.sectionName,
      'score': instance.score,
      'total_marks': instance.totalMarks,
      'correct': instance.correct,
      'incorrect': instance.incorrect,
      'unattempted': instance.unattempted,
    };

TestResults _$TestResultsFromJson(Map<String, dynamic> json) => TestResults(
  testId: json['test_id'] as String,
  studentId: json['student_id'] as String,
  totalScore: _toInt(json['total_score']),
  totalMarks: _toInt(json['total_marks']),
  percentage: _toDouble(json['percentage']),
  sectionScores: _sectionScoresFromJson(json['section_scores']),
  correctCount: _toInt(json['correct_count']),
  incorrectCount: _toInt(json['incorrect_count']),
  unattemptedCount: _toInt(json['unattempted_count']),
);

Map<String, dynamic> _$TestResultsToJson(TestResults instance) =>
    <String, dynamic>{
      'test_id': instance.testId,
      'student_id': instance.studentId,
      'total_score': instance.totalScore,
      'total_marks': instance.totalMarks,
      'percentage': instance.percentage,
      'section_scores': instance.sectionScores,
      'correct_count': instance.correctCount,
      'incorrect_count': instance.incorrectCount,
      'unattempted_count': instance.unattemptedCount,
    };
