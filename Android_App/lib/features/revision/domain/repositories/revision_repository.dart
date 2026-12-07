import '../../../../core/network/api_result.dart';
import '../../data/dtos/revision_dtos.dart';

/// Domain repository contract for the Revision Hub (Phase 15).
abstract interface class RevisionRepository {
  Future<ApiResult<RfcDeckDto>> getFlashcards(String subjectId, String chapterId);
  Future<ApiResult<void>> markCardMastery({
    required String cardId,
    required String masteryLevel,
  });
  Future<ApiResult<List<SmartNotebookDto>>> getNotebooks();
  Future<ApiResult<SmartNotebookDto>> createNotebook({
    required String title,
    String colorHex = '#1589EE',
    String? subjectId,
  });
  Future<ApiResult<List<NotebookQuestionDto>>> getNotebookQuestions(
      String notebookId);
  Future<ApiResult<List<ErrorNotebookItemDto>>> getErrors({
    String status = 'unresolved',
    String? mistakeType,
  });
  Future<ApiResult<void>> resolveError(String errorId);
}
