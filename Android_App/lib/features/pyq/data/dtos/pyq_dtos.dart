/// DTOs for the Phase 12 PYQ bank feature (J4).
///
/// Field names mirror the live FastAPI contracts verified in Phase 05:
/// - `GET /api/cpyqb/questions`           → [PyqQuestionDto] (+ [PyqListResponseDto])
/// - `POST /api/solving-modes/practice/start` → [PracticeResultDto]
/// - `POST /api/ai-hub/qa/generate-similar-questions` → [SimilarQuestionDto]
library;

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

class PyqOptionDto {
  const PyqOptionDto({required this.key, required this.html});

  final String key;
  final String html;

  factory PyqOptionDto.fromJson(Map<String, dynamic> json) => PyqOptionDto(
        key: json['key']?.toString() ?? '',
        html: json['html']?.toString() ?? '',
      );
}

class PyqUserAttemptDto {
  const PyqUserAttemptDto({
    required this.status,
    this.selectedOption,
    this.numericalAnswer,
    required this.isStarred,
  });

  final String status; // unattempted | correct | incorrect
  final String? selectedOption;
  final double? numericalAnswer;
  final bool isStarred;

  factory PyqUserAttemptDto.fromJson(Map<String, dynamic> json) =>
      PyqUserAttemptDto(
        status: json['status']?.toString() ?? 'unattempted',
        selectedOption: json['selectedOption']?.toString(),
        numericalAnswer: json['numericalAnswer'] is num
            ? (json['numericalAnswer'] as num).toDouble()
            : null,
        isStarred: json['isStarred'] == true,
      );
}

/// One PYQ list item from GET `/api/cpyqb/questions`.
///
/// The list endpoint deliberately omits the answer key — grading happens via
/// `POST /api/solving-modes/practice/start`.
class PyqQuestionDto {
  const PyqQuestionDto({
    required this.id,
    required this.examId,
    required this.exam,
    required this.subjectId,
    required this.subject,
    required this.chapterId,
    required this.chapter,
    required this.topic,
    required this.year,
    required this.shift,
    required this.type, // MCQ | NAT
    required this.difficulty,
    required this.revisionZone,
    required this.statementHtml,
    this.ncertPages = '',
    required this.options,
    required this.userAttempt,
  });

  final String id;
  final String examId;
  final String exam;
  final String subjectId;
  final String subject;
  final String chapterId;
  final String chapter;
  final String topic;
  final int year;
  final String shift;
  final String type;
  final String difficulty;
  final String revisionZone;
  final String statementHtml;
  final String ncertPages;
  final List<PyqOptionDto> options;
  final PyqUserAttemptDto userAttempt;

  factory PyqQuestionDto.fromJson(Map<String, dynamic> json) =>
      PyqQuestionDto(
        id: json['id']?.toString() ?? '',
        examId: json['examId']?.toString() ?? '',
        exam: json['exam']?.toString() ?? '',
        subjectId: json['subjectId']?.toString() ?? '',
        subject: json['subject']?.toString() ?? '',
        chapterId: json['chapterId']?.toString() ?? '',
        chapter: json['chapter']?.toString() ?? '',
        topic: json['topic']?.toString() ?? '',
        year: _toInt(json['year']),
        shift: json['shift']?.toString() ?? '',
        type: json['type']?.toString() ?? 'MCQ',
        difficulty: json['difficulty']?.toString() ?? 'medium',
        revisionZone: json['revisionZone']?.toString() ?? 'high_yield',
        statementHtml: json['statementHtml']?.toString() ?? '',
        ncertPages: json['ncertPages']?.toString() ?? '',
        options: json['options'] is List
            ? (json['options'] as List)
                .whereType<Map<String, dynamic>>()
                .map(PyqOptionDto.fromJson)
                .toList()
            : const [],
        userAttempt: json['userAttempt'] is Map<String, dynamic>
            ? PyqUserAttemptDto.fromJson(
                json['userAttempt'] as Map<String, dynamic>)
            : const PyqUserAttemptDto(status: 'unattempted', isStarred: false),
      );
}

class PyqListResponseDto {
  const PyqListResponseDto({required this.totalCount, required this.questions});

  final int totalCount;
  final List<PyqQuestionDto> questions;

  factory PyqListResponseDto.fromJson(Map<String, dynamic> json) =>
      PyqListResponseDto(
        totalCount: _toInt(json['totalCount'] ?? json['total_count']),
        questions: json['questions'] is List
            ? (json['questions'] as List)
                .whereType<Map<String, dynamic>>()
                .map(PyqQuestionDto.fromJson)
                .toList()
            : const [],
      );
}

/// Result of POST `/api/solving-modes/practice/start`.
class PracticeResultDto {
  const PracticeResultDto({
    required this.questionId,
    required this.isCorrect,
    this.correctOption,
    this.correctNumericalAnswer,
    required this.marksAwarded,
    required this.solutionHtml,
    required this.userPointsEarned,
    required this.loggedToErrorNotebook,
    this.errorId,
  });

  final String questionId;
  final bool isCorrect;
  final String? correctOption;
  final double? correctNumericalAnswer;
  final int marksAwarded;
  final String solutionHtml;
  final int userPointsEarned;
  final bool loggedToErrorNotebook;
  final String? errorId;

  factory PracticeResultDto.fromJson(Map<String, dynamic> json) =>
      PracticeResultDto(
        questionId: json['questionId']?.toString() ??
            json['question_id']?.toString() ??
            '',
        isCorrect: json['isCorrect'] == true || json['is_correct'] == true,
        correctOption: json['correctOption']?.toString() ??
            json['correct_option']?.toString(),
        correctNumericalAnswer:
            json['correctNumericalAnswer'] is num
                ? (json['correctNumericalAnswer'] as num).toDouble()
                : json['correct_numerical_answer'] is num
                    ? (json['correct_numerical_answer'] as num).toDouble()
                    : null,
        marksAwarded: _toInt(json['marksAwarded'] ?? json['marks_awarded']),
        solutionHtml: json['solutionHtml']?.toString() ??
            json['solution_html']?.toString() ??
            '',
        userPointsEarned:
            _toInt(json['userPointsEarned'] ?? json['user_points_earned']),
        loggedToErrorNotebook: json['loggedToErrorNotebook'] == true ||
            json['logged_to_error_notebook'] == true,
        errorId: json['errorId']?.toString() ?? json['error_id']?.toString(),
      );
}

/// One AI-generated twin question from the similar-questions endpoint.
class SimilarQuestionDto {
  const SimilarQuestionDto({
    required this.id,
    required this.questionText,
    required this.correctOption,
    required this.explanation,
  });

  final String id;
  final String questionText;
  final String correctOption;
  final String explanation;

  factory SimilarQuestionDto.fromJson(Map<String, dynamic> json) =>
      SimilarQuestionDto(
        id: json['id']?.toString() ?? '',
        questionText: json['questionText']?.toString() ??
            json['question_text']?.toString() ??
            '',
        correctOption: json['correctOption']?.toString() ??
            json['correct_option']?.toString() ??
            '',
        explanation: json['explanation']?.toString() ?? '',
      );
}

/// Minimal notebook summary for the bookmark default-notebook lookup.
class NotebookSummaryDto {
  const NotebookSummaryDto({required this.notebookId, required this.title});

  final String notebookId;
  final String title;

  factory NotebookSummaryDto.fromJson(Map<String, dynamic> json) =>
      NotebookSummaryDto(
        notebookId:
            json['notebookId']?.toString() ?? json['notebook_id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
      );
}
