import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/pyq_remote_data_source.dart';
import '../../data/dtos/pyq_dtos.dart';
import '../../domain/repositories/pyq_repository.dart';

class PyqRepositoryImpl implements PyqRepository {
  PyqRepositoryImpl({required PyqRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final PyqRemoteDataSource _remote;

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
  Future<ApiResult<PyqListResponseDto>> getQuestions(PyqQuery query) =>
      _guard(() => _remote.getQuestions(query));

  @override
  Future<ApiResult<PracticeResultDto>> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  }) =>
      _guard(() => _remote.submitPracticeAttempt(
            questionId: questionId,
            selectedOption: selectedOption,
            numericalAnswer: numericalAnswer,
            timeSpentSeconds: timeSpentSeconds,
          ));

  @override
  Future<ApiResult<List<SimilarQuestionDto>>> generateSimilarQuestions({
    required String questionId,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) =>
      _guard(() => _remote.generateSimilarQuestions(
            questionId: questionId,
            subject: subject,
            chapter: chapter,
            difficulty: difficulty,
            count: count,
          ));

  @override
  Future<ApiResult<List<NotebookSummaryDto>>> getNotebooks() =>
      _guard(() => _remote.getNotebooks());

  @override
  Future<ApiResult<void>> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  }) =>
      _guard(() => _remote.bookmarkQuestion(
            questionId: questionId,
            notebookId: notebookId,
            personalNote: personalNote,
          ));
}
