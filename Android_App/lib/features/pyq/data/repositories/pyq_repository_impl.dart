import 'package:dio/dio.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/pyq_remote_data_source.dart';
import '../../data/dtos/pyq_dtos.dart';
import '../../domain/repositories/pyq_repository.dart';

class PyqRepositoryImpl implements PyqBankRepository {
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

  PyqBankRemoteDataSource get _bankRemote {
    final remote = _remote;
    if (remote is PyqBankRemoteDataSource) {
      return remote;
    }
    throw UnsupportedError(
      'Configured PyqRemoteDataSource does not implement PyqBankRemoteDataSource',
    );
  }

  @override
  Future<ApiResult<PyqListResponseDto>> getQuestions(PyqQuery query) =>
      _guard(() => _remote.getQuestions(query));

  @override
  Future<ApiResult<PyqFilterMetadataDto>> getFilterMetadata({
    String? examId,
    String? subjectId,
  }) =>
      _guard(
        () => _bankRemote.getFilterMetadata(
          examId: examId,
          subjectId: subjectId,
        ),
      );

  @override
  Future<ApiResult<PyqStatsDto>> getStats() =>
      _guard(() => _bankRemote.getStats());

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
  Future<ApiResult<SimilarQuestionsResultDto>>
      generateSimilarQuestionsWithStatement({
    required String questionId,
    required String questionText,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) =>
      _guard(() => _bankRemote.generateSimilarQuestionsWithStatement(
            questionId: questionId,
            questionText: questionText,
            subject: subject,
            chapter: chapter,
            difficulty: difficulty,
            count: count,
          ));

  @override
  Future<ApiResult<String>> reportQuestion({
    required String questionId,
    required String reason,
    String? note,
  }) =>
      _guard(() => _bankRemote.reportQuestion(
            questionId: questionId,
            reason: reason,
            note: note,
          ));

  @override
  Future<ApiResult<NcertModuleListDto>> getNcertModules(String subjectId) =>
      _guard(() => _bankRemote.getNcertModules(subjectId));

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
