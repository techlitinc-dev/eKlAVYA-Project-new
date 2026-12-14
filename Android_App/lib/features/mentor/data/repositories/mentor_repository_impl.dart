import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/mentor_remote_data_source.dart';
import '../../data/dtos/mentor_dtos.dart';
import '../../domain/repositories/mentor_repository.dart';

class MentorRepositoryImpl implements MentorRepository {
  MentorRepositoryImpl({required MentorRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final MentorRemoteDataSource _remote;

  @override
  Future<ApiResult<List<MentorTopicDto>>> getTopics({String? exam}) async {
    try {
      return ApiSuccess(await _remote.getTopics(exam: exam));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<MentorProgressDto>> getProgress() async {
    try {
      return ApiSuccess(await _remote.getProgress());
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<MentorChatResponseDto>> sendChat(
    MentorChatRequest request,
  ) async {
    try {
      return ApiSuccess(await _remote.sendChat(request));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<MentorQuizResultDto>> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  ) async {
    try {
      return ApiSuccess(await _remote.submitQuizAttempt(request));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<MasteryQuizIssueResponseDto>> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  }) async {
    try {
      return ApiSuccess(await _remote.issueMasteryQuiz(microTopicId: microTopicId, count: count));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<MasteryQuizSubmitResponseDto>> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  }) async {
    try {
      return ApiSuccess(await _remote.submitMasteryQuiz(attemptId: attemptId, answers: answers));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }
}
