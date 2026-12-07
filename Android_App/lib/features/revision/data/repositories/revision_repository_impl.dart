import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/revision_remote_data_source.dart';
import '../../data/dtos/revision_dtos.dart';
import '../../domain/repositories/revision_repository.dart';

class RevisionRepositoryImpl implements RevisionRepository {
  RevisionRepositoryImpl({required RevisionRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final RevisionRemoteDataSource _remote;

  Future<ApiResult<T>> _guard<T>(Future<T> Function() call) async {
    try {
      return ApiSuccess(await call());
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<RfcDeckDto>> getFlashcards(
          String subjectId, String chapterId) =>
      _guard(() => _remote.getFlashcards(subjectId, chapterId));

  @override
  Future<ApiResult<void>> markCardMastery({
    required String cardId,
    required String masteryLevel,
  }) =>
      _guard(() => _remote.markCardMastery(
          cardId: cardId, masteryLevel: masteryLevel));

  @override
  Future<ApiResult<List<SmartNotebookDto>>> getNotebooks() =>
      _guard(() => _remote.getNotebooks());

  @override
  Future<ApiResult<SmartNotebookDto>> createNotebook({
    required String title,
    String colorHex = '#1589EE',
    String? subjectId,
  }) =>
      _guard(() => _remote.createNotebook(
          title: title, colorHex: colorHex, subjectId: subjectId));

  @override
  Future<ApiResult<List<NotebookQuestionDto>>> getNotebookQuestions(
          String notebookId) =>
      _guard(() => _remote.getNotebookQuestions(notebookId));

  @override
  Future<ApiResult<List<ErrorNotebookItemDto>>> getErrors({
    String status = 'unresolved',
    String? mistakeType,
  }) =>
      _guard(() => _remote.getErrors(status: status, mistakeType: mistakeType));

  @override
  Future<ApiResult<void>> resolveError(String errorId) =>
      _guard(() => _remote.resolveError(errorId));
}
