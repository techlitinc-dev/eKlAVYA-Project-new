import 'package:dio/dio.dart';
import '../dtos/pyq_dtos.dart';

/// Filters accepted by GET `/api/cpyqb/questions` (verified in Phase 05).
class PyqQuery {
  const PyqQuery({
    this.examId,
    this.subjectId,
    this.chapterId,
    this.qType,
    this.revisionZone,
    this.years,
    this.offset = 0,
    this.limit = 50,
  });

  final String? examId;
  final String? subjectId;
  final String? chapterId;
  final String? qType;
  final String? revisionZone;
  final String? years; // comma-separated YYYY list
  final int offset;
  final int limit;

  Map<String, dynamic> toQueryParameters() => {
        if (examId != null && examId!.isNotEmpty) 'examId': examId,
        if (subjectId != null && subjectId!.isNotEmpty) 'subjectId': subjectId,
        if (chapterId != null && chapterId!.isNotEmpty) 'chapterId': chapterId,
        if (qType != null && qType!.isNotEmpty) 'qType': qType,
        if (revisionZone != null && revisionZone!.isNotEmpty)
          'revisionZone': revisionZone,
        if (years != null && years!.isNotEmpty) 'years': years,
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

class PyqRemoteDataSourceImpl implements PyqRemoteDataSource {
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
        if (selectedOption != null) 'selectedOption': selectedOption,
        if (numericalAnswer != null) 'numericalAnswer': numericalAnswer,
        'timeSpentSeconds': timeSpentSeconds,
      },
    );
    return PracticeResultDto.fromJson(response.data ?? const {});
  }

  @override
  Future<List<SimilarQuestionDto>> generateSimilarQuestions({
    required String questionId,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/ai-hub/qa/generate-similar-questions',
      data: {
        'questionId': questionId,
        'subject': subject,
        'chapter': chapter,
        'difficulty': difficulty,
        'count': count,
      },
    );
    final data = response.data ?? const {};
    final raw = data['generatedQuestions'] ?? data['questions'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(SimilarQuestionDto.fromJson)
          .toList();
    }
    return const [];
  }

  @override
  Future<List<NotebookSummaryDto>> getNotebooks() async {
    final response =
        await _dio.get<Map<String, dynamic>>('/api/notebook');
    final raw = response.data?['notebooks'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(NotebookSummaryDto.fromJson)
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
    await _dio.post<Map<String, dynamic>>(
      '/api/notebook/question',
      data: {
        'questionId': questionId,
        'notebookId': notebookId,
        if (personalNote != null) 'personalNote': personalNote,
      },
    );
  }
}
