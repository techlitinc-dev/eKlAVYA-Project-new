import 'package:dio/dio.dart';
import '../dtos/revision_dtos.dart';

/// Remote data source for the Phase 15 Revision Hub (J7).
abstract interface class RevisionRemoteDataSource {
  /// GET `/api/rfc/subject/{s}/chapter/{c}/cards`
  Future<RfcDeckDto> getFlashcards(String subjectId, String chapterId);

  /// POST `/api/rfc/mastery` — `masteryLevel`: mastered | needs_revision.
  Future<void> markCardMastery({
    required String cardId,
    required String masteryLevel,
  });

  /// GET `/api/notebook/smart` — raw list of smart notebooks.
  Future<List<SmartNotebookDto>> getNotebooks();

  /// POST `/api/notebook` — create a colour-coded notebook.
  Future<SmartNotebookDto> createNotebook({
    required String title,
    String colorHex = '#1589EE',
    String? subjectId,
  });

  /// GET `/api/notebook/{notebookId}/questions`
  Future<List<NotebookQuestionDto>> getNotebookQuestions(String notebookId);

  /// GET `/api/notebook/errors?status=unresolved&mistakeType=`
  Future<List<ErrorNotebookItemDto>> getErrors({
    String status = 'unresolved',
    String? mistakeType,
  });

  /// POST `/api/notebook/errors/{errorId}/resolve` — +10 pts.
  Future<void> resolveError(String errorId);
}

class RevisionRemoteDataSourceImpl implements RevisionRemoteDataSource {
  RevisionRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<RfcDeckDto> getFlashcards(String subjectId, String chapterId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/rfc/subject/$subjectId/chapter/$chapterId/cards',
    );
    return RfcDeckDto.fromJson(response.data ?? const {});
  }

  @override
  Future<void> markCardMastery({
    required String cardId,
    required String masteryLevel,
  }) async {
    await _dio.post<Map<String, dynamic>>(
      '/api/rfc/mastery',
      data: {'cardId': cardId, 'masteryLevel': masteryLevel},
    );
  }

  @override
  Future<List<SmartNotebookDto>> getNotebooks() async {
    final response =
        await _dio.get<dynamic>('/api/notebook/smart');
    final data = response.data;
    final raw = data is List ? data : (data is Map ? data['notebooks'] : null);
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(SmartNotebookDto.fromJson)
          .toList();
    }
    return const [];
  }

  @override
  Future<SmartNotebookDto> createNotebook({
    required String title,
    String colorHex = '#1589EE',
    String? subjectId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/notebook',
      data: {
        'title': title,
        'colorHex': colorHex,
        if (subjectId != null) 'subjectId': subjectId,
      },
    );
    return SmartNotebookDto.fromJson(response.data ?? const {});
  }

  @override
  Future<List<NotebookQuestionDto>> getNotebookQuestions(
      String notebookId) async {
    final response = await _dio
        .get<Map<String, dynamic>>('/api/notebook/$notebookId/questions');
    final raw = response.data?['questions'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(NotebookQuestionDto.fromJson)
          .toList();
    }
    return const [];
  }

  @override
  Future<List<ErrorNotebookItemDto>> getErrors({
    String status = 'unresolved',
    String? mistakeType,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/notebook/errors',
      queryParameters: {
        'status': status,
        if (mistakeType != null && mistakeType.isNotEmpty)
          'mistakeType': mistakeType,
      },
    );
    final raw = response.data?['items'];
    if (raw is List) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(ErrorNotebookItemDto.fromJson)
          .toList();
    }
    return const [];
  }

  @override
  Future<void> resolveError(String errorId) async {
    await _dio.post<Map<String, dynamic>>(
      '/api/notebook/errors/$errorId/resolve',
    );
  }
}
