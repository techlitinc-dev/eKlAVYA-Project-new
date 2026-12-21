import 'package:dio/dio.dart';

import '../dtos/pyq_dtos.dart';

/// Filters accepted by GET `/api/cpyqb/questions` (`PHASE_10` Task 10.1/10.2).
class PyqQuery {
  const PyqQuery({
    this.examId,
    this.subjectId,
    this.chapterId,
    this.topicId,
    this.pyqFilter = 'all',
    this.qType,
    this.revisionZone,
    this.years,
    this.difficulty,
    this.offset = 0,
    this.limit = 20,
  });

  final String? examId;
  final String? subjectId;
  final String? chapterId;
  final String? topicId;
  final String pyqFilter; // all | unattempted | incorrect | correct | starred
  final String? qType;
  final String? revisionZone;
  final String? years; // comma-separated YYYY list
  final String? difficulty;
  final int offset;
  final int limit;

  /// Canonical cache key covering all filter parameters and pagination slice.
  String get cacheKey => [
        examId ?? '',
        subjectId ?? '',
        chapterId ?? '',
        topicId ?? '',
        pyqFilter,
        qType ?? '',
        revisionZone ?? '',
        years ?? '',
        difficulty ?? '',
        '$offset',
        '$limit',
      ].join('|');

  Map<String, dynamic> toQueryParameters() => {
        if (examId != null && examId!.isNotEmpty) 'examId': examId,
        if (subjectId != null && subjectId!.isNotEmpty) 'subjectId': subjectId,
        if (chapterId != null && chapterId!.isNotEmpty) 'chapterId': chapterId,
        if (topicId != null && topicId!.isNotEmpty) 'topicId': topicId,
        if (pyqFilter.isNotEmpty && pyqFilter != 'all') 'pyqFilter': pyqFilter,
        if (qType != null && qType!.isNotEmpty) 'qType': qType,
        if (revisionZone != null && revisionZone!.isNotEmpty)
          'revisionZone': revisionZone,
        if (years != null && years!.isNotEmpty) 'years': years,
        if (difficulty != null && difficulty!.isNotEmpty)
          'difficulty': difficulty,
        'offset': offset,
        'limit': limit,
      };
}

/// Remote data source for the Phase 12 PYQ bank (J4).
abstract interface class PyqRemoteDataSource {
  /// GET `/api/cpyqb/questions` — filtered PYQ list (no answer key exposed).
  Future<PyqListResponseDto> getQuestions(PyqQuery query);

  /// POST `/api/solving-modes/practice/start` — server grading + error logging.
  Future<PracticeResultDto> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  });

  /// POST `/api/ai-hub/qa/generate-similar-questions` — 3 isomorphic twins.
  Future<List<SimilarQuestionDto>> generateSimilarQuestions({
    required String questionId,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  });

  /// GET `/api/notebook` — smart notebook list (for the bookmark target).
  Future<List<NotebookSummaryDto>> getNotebooks();

  /// POST `/api/notebook/question` — bookmark a question.
  Future<void> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  });
}

/// Extended Phase 10 PYQ Bank & NCERT data source contract (`Task 10.2–10.5`).
abstract interface class PyqBankRemoteDataSource
    implements PyqRemoteDataSource {
  /// GET `/api/cpyqb/filter-metadata` — independent chapters & years (`F042`).
  Future<PyqFilterMetadataDto> getFilterMetadata({
    String? examId,
    String? subjectId,
  });

  /// GET `/api/cpyqb/stats` — PYQ accuracy & attempted summary.
  Future<PyqStatsDto> getStats();

  /// POST `/api/cpyqb/questions/{questionId}/report` — report question issue.
  Future<String> reportQuestion({
    required String questionId,
    required String reason,
    String? note,
  });

  /// GET `/api/neet/ncert/subject/{subjectId}/modules` — NEET NCERT modules.
  Future<NcertModuleListDto> getNcertModules(String subjectId);

  /// Statement-aware similar question fetch (`GAP-019` / `GAP-049` mock badge).
  Future<SimilarQuestionsResultDto> generateSimilarQuestionsWithStatement({
    required String questionId,
    required String questionText,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  });
}

class PyqRemoteDataSourceImpl implements PyqBankRemoteDataSource {
  PyqRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<PyqListResponseDto> getQuestions(PyqQuery query) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/cpyqb/questions',
      queryParameters: query.toQueryParameters(),
    );
    return PyqListResponseDto.fromJson(response.data ?? const {});
  }

  @override
  Future<PyqFilterMetadataDto> getFilterMetadata({
    String? examId,
    String? subjectId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/cpyqb/filter-metadata',
      queryParameters: {
        if (examId != null && examId.isNotEmpty) 'examId': examId,
        if (subjectId != null && subjectId.isNotEmpty) 'subjectId': subjectId,
      },
    );
    return PyqFilterMetadataDto.fromJson(response.data ?? const {});
  }

  @override
  Future<PyqStatsDto> getStats() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/api/cpyqb/stats');
    return PyqStatsDto.fromJson(response.data ?? const {});
  }

  @override
  Future<PracticeResultDto> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/solving-modes/practice/start',
      data: {
        'questionId': questionId,
        'selectedOption': ?selectedOption,
        'numericalAnswer': ?numericalAnswer,
        'timeSpentSeconds': timeSpentSeconds,
      },
    );
    return PracticeResultDto.fromJson(response.data ?? const {});
  }

  @override
  Future<SimilarQuestionsResultDto> generateSimilarQuestionsWithStatement({
    required String questionId,
    required String questionText,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/ai-hub/qa/generate-similar-questions',
      data: {
        'questionId': questionId,
        if (questionText.trim().isNotEmpty) 'questionText': questionText.trim(),
        'subject': subject,
        'chapter': chapter,
        'difficulty': difficulty,
        'count': count,
      },
    );
    return SimilarQuestionsResultDto.fromJson(response.data ?? const {});
  }

  @override
  Future<List<SimilarQuestionDto>> generateSimilarQuestions({
    required String questionId,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) async {
    final result = await generateSimilarQuestionsWithStatement(
      questionId: questionId,
      questionText: '',
      subject: subject,
      chapter: chapter,
      difficulty: difficulty,
      count: count,
    );
    return result.questions;
  }

  @override
  Future<String> reportQuestion({
    required String questionId,
    required String reason,
    String? note,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/cpyqb/questions/$questionId/report',
      data: {
        'reason': reason,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return response.data?['message']?.toString() ??
        'Report submitted. Our team will review this question.';
  }

  @override
  Future<NcertModuleListDto> getNcertModules(String subjectId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/neet/ncert/subject/${Uri.encodeComponent(subjectId.toLowerCase())}/modules',
    );
    return NcertModuleListDto.fromJson(response.data ?? const {});
  }

  @override
  Future<List<NotebookSummaryDto>> getNotebooks() async {
    final response = await _dio.get<Map<String, dynamic>>('/api/notebook');
    final raw = response.data?['notebooks'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map(
            (e) => NotebookSummaryDto.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();
    }
    return const [];
  }

  @override
  Future<void> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  }) async {
    await _dio.post<dynamic>(
      '/api/notebook/question',
      data: {
        'questionId': questionId,
        'notebookId': notebookId,
        'personalNote': ?personalNote,
      },
    );
  }
}
