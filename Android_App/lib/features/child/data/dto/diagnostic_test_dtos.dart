import 'package:json_annotation/json_annotation.dart';
import 'child_home_dtos.dart';

part 'diagnostic_test_dtos.g.dart';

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

String? _stringOrNull(dynamic val) {
  if (val == null) return null;
  return val.toString();
}

Map<String, String>? _optionsFromJson(dynamic val) {
  if (val == null || val is! Map) return null;
  return val.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
}

Map<String, SectionScore> _sectionScoresFromJson(dynamic val) {
  if (val == null || val is! Map) return {};
  return val.map((k, v) {
    final mapVal = v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    return MapEntry(k.toString(), SectionScore.fromJson(mapVal));
  });
}

Map<String, String> _answersFromJson(dynamic val) {
  if (val == null || val is! Map) return {};
  return val.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
}

/// DTO for a single question in a diagnostic test section (Phase 09 text.md §3.2).
@JsonSerializable()
class Question {
  const Question({
    required this.questionId,
    required this.questionNumber,
    required this.questionText,
    this.options,
    this.correctAnswer,
    this.questionType = 'single_correct',
    this.marks = 4,
    this.negativeMarks = -1,
    this.difficulty,
    this.topic,
    this.subject,
  });

  @JsonKey(name: 'question_id')
  final String questionId;

  @JsonKey(name: 'question_number', fromJson: _toInt)
  final int questionNumber;

  @JsonKey(name: 'question_text')
  final String questionText;

  /// MCQ options map (e.g. `{"A": "Option 1", "B": "Option 2", ...}`).
  @JsonKey(fromJson: _optionsFromJson)
  final Map<String, String>? options;

  /// Correct answer from model (client MUST NOT display or utilize).
  @JsonKey(name: 'correct_answer')
  final String? correctAnswer;

  @JsonKey(name: 'question_type')
  final String questionType;

  @JsonKey(fromJson: _toInt)
  final int marks;

  @JsonKey(name: 'negative_marks', fromJson: _toInt)
  final int negativeMarks;

  final String? difficulty;
  final String? topic;
  final String? subject;

  bool get isMcq => questionType == 'single_correct';
  bool get isMultipleCorrect => questionType == 'multiple_correct';
  bool get isNumerical => questionType == 'numerical' || questionType == 'integer';

  factory Question.fromJson(Map<String, dynamic> json) =>
      _$QuestionFromJson(json);

  Map<String, dynamic> toJson() => _$QuestionToJson(this);
}

/// DTO for a section in a diagnostic test (Phase 09 text.md §3.2).
@JsonSerializable()
class TestSection {
  const TestSection({
    required this.sectionName,
    required this.subject,
    required this.questions,
    required this.totalMarks,
    this.durationMinutes,
    this.instructions,
  });

  @JsonKey(name: 'section_name')
  final String sectionName;

  final String subject;
  final List<Question> questions;

  @JsonKey(name: 'total_marks', fromJson: _toInt)
  final int totalMarks;

  @JsonKey(name: 'duration_minutes')
  final int? durationMinutes;

  final String? instructions;

  factory TestSection.fromJson(Map<String, dynamic> json) =>
      _$TestSectionFromJson(json);

  Map<String, dynamic> toJson() => _$TestSectionToJson(this);
}

/// Full test representation returned by GET `/api/diagnostic-test/{test_id}` (Phase 09 text.md §3.2).
@JsonSerializable()
class DiagnosticTest {
  const DiagnosticTest({
    required this.testId,
    this.metadata,
    this.instructions,
    required this.sections,
    required this.totalMarks,
    required this.durationMinutes,
  });

  @JsonKey(name: 'test_id')
  final String testId;

  final TestMetadata? metadata;
  final String? instructions;
  final List<TestSection> sections;

  @JsonKey(name: 'total_marks', fromJson: _toInt)
  final int totalMarks;

  @JsonKey(name: 'duration_minutes', fromJson: _toInt)
  final int durationMinutes;

  /// Flattened list of all questions in order across all sections.
  List<Question> get allQuestions => [
        for (final s in sections) ...s.questions,
      ];

  int get totalQuestions => allQuestions.length;

  factory DiagnosticTest.fromJson(Map<String, dynamic> json) =>
      _$DiagnosticTestFromJson(json);

  Map<String, dynamic> toJson() => _$DiagnosticTestToJson(this);
}

/// Request payload for POST `/api/diagnostic-test/{test_id}/start` (Phase 09 text.md §3.4).
@JsonSerializable()
class TestStartRequest {
  const TestStartRequest({
    required this.studentId,
  });

  @JsonKey(name: 'student_id')
  final String studentId;

  factory TestStartRequest.fromJson(Map<String, dynamic> json) =>
      _$TestStartRequestFromJson(json);

  Map<String, dynamic> toJson() => _$TestStartRequestToJson(this);
}

/// Response returned by POST `/api/diagnostic-test/{test_id}/start` (Phase 09 text.md §3.4).
@JsonSerializable()
class TestStartResponse {
  const TestStartResponse({
    required this.testId,
    required this.studentId,
    this.startTime,
    required this.status,
    this.durationMinutes,
    this.totalQuestions,
  });

  @JsonKey(name: 'test_id')
  final String testId;

  @JsonKey(name: 'student_id')
  final String studentId;

  @JsonKey(name: 'start_time', fromJson: _stringOrNull)
  final String? startTime;

  final String status;

  @JsonKey(name: 'duration_minutes')
  final int? durationMinutes;

  @JsonKey(name: 'total_questions')
  final int? totalQuestions;

  factory TestStartResponse.fromJson(Map<String, dynamic> json) =>
      _$TestStartResponseFromJson(json);

  Map<String, dynamic> toJson() => _$TestStartResponseToJson(this);
}

/// Submission request body for POST `/api/diagnostic-test/{test_id}/submit` (Phase 09 text.md §3.5).
@JsonSerializable()
class TestSubmissionRequest {
  const TestSubmissionRequest({
    required this.testId,
    required this.studentId,
    required this.answers,
    required this.timeTaken,
    required this.submissionTime,
  });

  @JsonKey(name: 'test_id')
  final String testId;

  @JsonKey(name: 'student_id')
  final String studentId;

  /// Maps question number string (e.g. `"1"`) to answer value (`"A"`, `"B"`, `""`, `"42.5"`).
  @JsonKey(fromJson: _answersFromJson)
  final Map<String, String> answers;

  @JsonKey(name: 'time_taken', fromJson: _toInt)
  final int timeTaken;

  @JsonKey(name: 'submission_time')
  final String submissionTime;

  factory TestSubmissionRequest.fromJson(Map<String, dynamic> json) =>
      _$TestSubmissionRequestFromJson(json);

  Map<String, dynamic> toJson() => _$TestSubmissionRequestToJson(this);
}

/// Performance breakdown per section in [TestResults] (Phase 09 text.md §3.5).
@JsonSerializable()
class SectionScore {
  const SectionScore({
    required this.sectionName,
    required this.score,
    required this.totalMarks,
    required this.correct,
    required this.incorrect,
    required this.unattempted,
  });

  @JsonKey(name: 'section_name')
  final String sectionName;

  @JsonKey(fromJson: _toInt)
  final int score;

  @JsonKey(name: 'total_marks', fromJson: _toInt)
  final int totalMarks;

  @JsonKey(fromJson: _toInt)
  final int correct;

  @JsonKey(fromJson: _toInt)
  final int incorrect;

  @JsonKey(fromJson: _toInt)
  final int unattempted;

  factory SectionScore.fromJson(Map<String, dynamic> json) =>
      _$SectionScoreFromJson(json);

  Map<String, dynamic> toJson() => _$SectionScoreToJson(this);
}

/// Results representation from POST `/submit` and GET `/results` (Phase 09 text.md §3.5 & §3.6).
@JsonSerializable()
class TestResults {
  const TestResults({
    required this.testId,
    required this.studentId,
    required this.totalScore,
    required this.totalMarks,
    required this.percentage,
    required this.sectionScores,
    required this.correctCount,
    required this.incorrectCount,
    required this.unattemptedCount,
  });

  @JsonKey(name: 'test_id')
  final String testId;

  @JsonKey(name: 'student_id')
  final String studentId;

  @JsonKey(name: 'total_score', fromJson: _toInt)
  final int totalScore;

  @JsonKey(name: 'total_marks', fromJson: _toInt)
  final int totalMarks;

  @JsonKey(fromJson: _toDouble)
  final double percentage;

  @JsonKey(name: 'section_scores', fromJson: _sectionScoresFromJson)
  final Map<String, SectionScore> sectionScores;

  @JsonKey(name: 'correct_count', fromJson: _toInt)
  final int correctCount;

  @JsonKey(name: 'incorrect_count', fromJson: _toInt)
  final int incorrectCount;

  @JsonKey(name: 'unattempted_count', fromJson: _toInt)
  final int unattemptedCount;

  factory TestResults.fromJson(Map<String, dynamic> json) =>
      _$TestResultsFromJson(json);

  Map<String, dynamic> toJson() => _$TestResultsToJson(this);
}
