import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/dto/child_home_dtos.dart';
import '../../data/dto/dashboard_habit_dtos.dart';
import '../../domain/repositories/child_home_repository.dart';
import '../datasources/child_home_remote_data_source.dart';

/// Concrete implementation of [ChildHomeRepository] using [ChildHomeRemoteDataSource].
class ChildHomeRepositoryImpl implements ChildHomeRepository {
  const ChildHomeRepositoryImpl({
    required ChildHomeRemoteDataSource remoteDataSource,
  }) : _remote = remoteDataSource;

  final ChildHomeRemoteDataSource _remote;

  @override
  Future<ApiResult<List<TestMetadata>>> getStudentTests(
    String studentId, {
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    try {
      final tests = await _remote.getStudentTests(
        studentId,
        status: status,
        limit: limit,
        offset: offset,
      );
      return ApiSuccess(tests);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<AnalyticsReportSummary>>> getStudentAnalytics(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async {
    try {
      final analytics = await _remote.getStudentAnalytics(
        studentId,
        limit: limit,
        offset: offset,
      );
      return ApiSuccess(analytics);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<ScheduleSummary?>> getActiveSchedule(
    String studentId, {
    String statusFilter = 'active',
  }) async {
    try {
      final schedule = await _remote.getActiveSchedule(
        studentId,
        statusFilter: statusFilter,
      );
      return ApiSuccess(schedule);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<HermesTodayDto>> getHermesToday() async {
    try {
      return ApiSuccess(await _remote.getHermesToday());
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<DailyDoseDto>> getDailyDose({String examId = 'jee_main'}) async {
    try {
      return ApiSuccess(await _remote.getDailyDose(examId: examId));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<DailyDoseResultDto>> submitDailyDose(
    List<DailyDoseResponseItem> responses,
  ) async {
    try {
      return ApiSuccess(await _remote.submitDailyDose(responses));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<MonthlyHeatmapDto>> getHeatmap(String month) async {
    try {
      return ApiSuccess(await _remote.getHeatmap(month));
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }

  @override
  Future<ApiResult<LeagueStandingsDto>> getLeagueStandings() async {
    try {
      return ApiSuccess(await _remote.getLeagueStandings());
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(ApiError(code: 'INTERNAL_ERROR', message: e.toString()));
    }
  }
}
