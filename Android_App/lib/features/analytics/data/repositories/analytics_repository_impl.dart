import 'package:dio/dio.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../domain/repositories/analytics_repository.dart';
import '../datasources/analytics_local_data_source.dart';
import '../datasources/analytics_remote_data_source.dart';
import '../dto/analytics_dtos.dart';

/// Concrete repository implementation implementing [ChildAnalyticsRepository] and [AnalyticsRepository].
class AnalyticsRepositoryImpl implements ChildAnalyticsRepository {
  const AnalyticsRepositoryImpl({
    required AnalyticsRemoteDataSource remoteDataSource,
    required AnalyticsLocalDataSource localDataSource,
  })  : _remote = remoteDataSource,
        _local = localDataSource;

  final AnalyticsRemoteDataSource _remote;
  final AnalyticsLocalDataSource _local;

  @override
  Future<ApiResult<AnalyticsResponse>> triggerAnalysis({
    required String testId,
    required String studentId,
    required Map<String, String> answers,
    bool includeAiInsights = true,
    bool useCache = true,
  }) async {
    try {
      final req = AnalyticsRequest(
        testId: testId,
        studentId: studentId,
        answers: answers,
        includeAiInsights: includeAiInsights,
        useCache: useCache,
      );
      final response = await _remote.generateAnalytics(req);
      if (response.analyticsId.isNotEmpty) {
        await _local.saveLastAnalyticsId(testId, response.analyticsId);
      }
      return ApiSuccess(response);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'GENERATE_FAILED',
          message: 'Failed to initiate analytics: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async {
    try {
      final report = await _remote.getReport(analyticsId);
      await _local.cacheReport(report);
      return ApiSuccess(report);
    } on DioException catch (e) {
      final error = ApiErrorMapper.fromDioException(e);
      // If network is offline, check local cache
      if (error.type == ApiErrorType.network) {
        final cached = await _local.getCachedReport(analyticsId);
        if (cached != null) {
          return ApiSuccess(cached);
        }
      }
      return ApiFailure(error);
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'DECODE_ERROR',
          message: 'Failed to parse report: $e',
          httpStatus: 200,
          type: ApiErrorType.decode,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async {
    try {
      final reports = await _remote.getStudentHistory(
        studentId,
        limit: limit,
        offset: offset,
      );
      return ApiSuccess(reports);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'FETCH_ERROR',
          message: 'Failed to retrieve student history: $e',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );
    }
  }

  @override
  Future<ApiResult<AnalyticsInsights?>> getInsights(String analyticsId) async {
    try {
      final insights = await _remote.getInsights(analyticsId);
      return ApiSuccess(insights);
    } on DioException catch (e) {
      final error = ApiErrorMapper.fromDioException(e);
      // Per text.md §1.5: 404 indicates insights are not generated for this report.
      // Return ApiSuccess(null) rather than showing an error.
      if (error.httpStatus == 404 || error.code == 'NOT_FOUND') {
        return const ApiSuccess(null);
      }
      return ApiFailure(error);
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'DECODE_ERROR',
          message: 'Failed to parse insights: $e',
          httpStatus: 200,
          type: ApiErrorType.decode,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(String analyticsId) async {
    try {
      final topics = await _remote.getWeakTopics(analyticsId);
      return ApiSuccess(topics);
    } on DioException catch (e) {
      final error = ApiErrorMapper.fromDioException(e);
      if (error.httpStatus == 404 || error.code == 'NOT_FOUND') {
        return const ApiSuccess([]);
      }
      return ApiFailure(error);
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'DECODE_ERROR',
          message: 'Failed to parse weak topics: $e',
          httpStatus: 200,
          type: ApiErrorType.decode,
        ),
      );
    }
  }
}
