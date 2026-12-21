import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/custom_test_remote_data_source.dart';
import '../../data/dtos/ctg_dtos.dart';
import '../../domain/repositories/custom_test_repository.dart';

class CustomTestRepositoryImpl implements CustomTestRepository {
  CustomTestRepositoryImpl({required CustomTestRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final CustomTestRemoteDataSource _remote;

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
  Future<ApiResult<CtgStep1ResponseDto>> getStep1Options() =>
      _guard(() => _remote.getStep1Options());

  @override
  Future<ApiResult<CtgStep2ResponseDto>> getStep2Chapters({
    required String examId,
    required List<String> subjectIds,
  }) =>
      _guard(() => _remote.getStep2Chapters(
          examId: examId, subjectIds: subjectIds));

  @override
  Future<ApiResult<CtgGeneratedTestDto>> generateTest({
    required String examId,
    required List<String> subjectIds,
    required List<CtgChapterAllocation> chapterAllocations,
    required int durationMinutes,
    String? title,
    String? difficulty,
  }) =>
      _guard(() => _remote.generateTest(
            examId: examId,
            subjectIds: subjectIds,
            chapterAllocations: chapterAllocations,
            durationMinutes: durationMinutes,
            title: title,
            difficulty: difficulty,
          ));

  @override
  Future<ApiResult<CtgSubmitResultDto>> submitTest({
    required String testId,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  }) =>
      _guard(() => _remote.submitTest(
            testId: testId,
            timeTakenSeconds: timeTakenSeconds,
            responses: responses,
          ));

  @override
  Future<ApiResult<CtgAnalysisDto>> getAnalysis(String testId) =>
      _guard(() => _remote.getAnalysis(testId));

  @override
  Future<ApiResult<HomeworkAssignmentDto>> getAssignment(String code) =>
      _guard(() => _remote.getAssignment(code));

  @override
  Future<ApiResult<HomeworkSubmitResultDto>> submitAssignment({
    required String code,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  }) =>
      _guard(() => _remote.submitAssignment(
            code: code,
            timeTakenSeconds: timeTakenSeconds,
            responses: responses,
          ));
}
