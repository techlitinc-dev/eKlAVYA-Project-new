/// DTOs for the Phase 12 / Phase 10 PYQ bank feature (J4).
library;

import '../../../../core/design_system/components/ai_fallback_badge.dart';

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
    this.hasVideoSolution = false,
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
  final bool hasVideoSolution;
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
        hasVideoSolution: json['hasVideoSolution'] == true ||
            json['has_video_solution'] == true,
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

/// Chapter metadata entry returned by GET `/api/cpyqb/filter-metadata`.
class PyqChapterMetaDto {
  const PyqChapterMetaDto({
    required this.chapterId,
    required this.chapter,
    this.questionCount = 0,
  });

  final String chapterId;
  final String chapter;
  final int questionCount;

  factory PyqChapterMetaDto.fromJson(Map<String, dynamic> json) =>
      PyqChapterMetaDto(
        chapterId: json['chapterId']?.toString() ??
            json['chapter_id']?.toString() ??
            '',
        chapter: json['chapter']?.toString() ?? '',
        questionCount: _toInt(json['questionCount'] ?? json['question_count']),
      );
}

/// Full-bank filter metadata from GET `/api/cpyqb/filter-metadata` (`F042`).
class PyqFilterMetadataDto {
  const PyqFilterMetadataDto({
    this.totalQuestions = 0,
    this.chapters = const [],
    this.years = const [],
  });

  final int totalQuestions;
  final List<PyqChapterMetaDto> chapters;
  final List<int> years;

  factory PyqFilterMetadataDto.fromJson(Map<String, dynamic> json) =>
      PyqFilterMetadataDto(
        totalQuestions:
            _toInt(json['total_questions'] ?? json['totalQuestions']),
        chapters: json['chapters'] is List
            ? (json['chapters'] as List)
                .whereType<Map>()
                .map(
                  (e) =>
                      PyqChapterMetaDto.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList(growable: false)
            : const [],
        years: json['years'] is List
            ? (json['years'] as List).map(_toInt).where((y) => y > 0).toList()
            : const [],
      );
}

/// Performance stats from GET `/api/cpyqb/stats`.
class PyqStatsDto {
  const PyqStatsDto({
    this.totalAttempted = 0,
    this.correct = 0,
    this.incorrect = 0,
    this.accuracy = 0.0,
    this.bookmarked = 0,
  });

  final int totalAttempted;
  final int correct;
  final int incorrect;
  final double accuracy;
  final int bookmarked;

  factory PyqStatsDto.fromJson(Map<String, dynamic> json) => PyqStatsDto(
        totalAttempted:
            _toInt(json['totalAttempted'] ?? json['total_attempted']),
        correct: _toInt(json['correct']),
        incorrect: _toInt(json['incorrect']),
        accuracy: json['accuracy'] is num
            ? (json['accuracy'] as num).toDouble()
            : double.tryParse('${json['accuracy'] ?? 0}') ?? 0.0,
        bookmarked: _toInt(json['bookmarked']),
      );
}

/// Response wrapper for `POST /api/ai-hub/qa/generate-similar-questions`
/// preserving explicit `mock` fallback status (`GAP-049`).
class SimilarQuestionsResultDto {
  const SimilarQuestionsResultDto({
    this.isMockFallback = false,
    this.questions = const [],
  });

  final bool isMockFallback;
  final List<SimilarQuestionDto> questions;

  factory SimilarQuestionsResultDto.fromJson(Map<String, dynamic> json) {
    final raw = json['generatedQuestions'] ?? json['questions'];
    final list = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => SimilarQuestionDto.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <SimilarQuestionDto>[];
    return SimilarQuestionsResultDto(
      isMockFallback: isAiFallbackPayload(json),
      questions: list,
    );
  }
}

/// One NEET NCERT line-by-line module from
/// `GET /api/neet/ncert/subject/{subject_id}/modules`.
class NcertModuleDto {
  const NcertModuleDto({
    required this.moduleId,
    required this.subjectId,
    required this.book,
    required this.chapterId,
    required this.chapterName,
    required this.ncertPages,
    required this.totalQuestions,
    required this.completedQuestions,
    required this.highYieldCount,
    required this.mustReviseCount,
    required this.trapZoneCount,
  });

  final String moduleId;
  final String subjectId;
  final String book;
  final String chapterId;
  final String chapterName;
  final String ncertPages;
  final int totalQuestions;
  final int completedQuestions;
  final int highYieldCount;
  final int mustReviseCount;
  final int trapZoneCount;

  factory NcertModuleDto.fromJson(Map<String, dynamic> json) => NcertModuleDto(
        moduleId: json['moduleId']?.toString() ?? '',
        subjectId: json['subjectId']?.toString() ?? '',
        book: json['book']?.toString() ?? '',
        chapterId: json['chapterId']?.toString() ?? '',
        chapterName: json['chapterName']?.toString() ?? '',
        ncertPages: json['ncertPages']?.toString() ?? '',
        totalQuestions: _toInt(json['totalQuestions']),
        completedQuestions: _toInt(json['completedQuestions']),
        highYieldCount: _toInt(json['highYieldCount']),
        mustReviseCount: _toInt(json['mustReviseCount']),
        trapZoneCount: _toInt(json['trapZoneCount']),
      );
}

class NcertModuleListDto {
  const NcertModuleListDto({required this.subjectId, required this.modules});

  final String subjectId;
  final List<NcertModuleDto> modules;

  factory NcertModuleListDto.fromJson(Map<String, dynamic> json) =>
      NcertModuleListDto(
        subjectId: json['subjectId']?.toString() ?? '',
        modules: json['modules'] is List
            ? (json['modules'] as List)
                .whereType<Map>()
                .map((e) => NcertModuleDto.fromJson(Map<String, dynamic>.from(e)))
                .toList(growable: false)
            : const [],
      );
}
