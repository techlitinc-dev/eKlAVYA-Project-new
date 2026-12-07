import 'package:dio/dio.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../domain/repositories/diagnostic_test_repository.dart';
import '../datasources/diagnostic_test_remote_data_source.dart';
import '../dto/child_home_dtos.dart';
import '../dto/diagnostic_test_dtos.dart';

/// Concrete implementation of [DiagnosticTestRepository] with capability gate handling.
class DiagnosticTestRepositoryImpl implements DiagnosticTestRepository {
  const DiagnosticTestRepositoryImpl({
    required DiagnosticTestRemoteDataSource remoteDataSource,
  }) : _remote = remoteDataSource;

  final DiagnosticTestRemoteDataSource _remote;

  /// Helper to check if an [ApiError] matches the capability gate (§6):
  /// HTTP 501, or HTTP 500 TypeError ("string indices must be integers"), or HTTP 404.
  static bool isCapabilityBlocked(ApiError error) {
    if (error.httpStatus == 501 || error.httpStatus == 404) {
      return true;
    }
    if (error.httpStatus == 500) {
      final code = error.code.toLowerCase();
      final msg = error.message.toLowerCase();
      final details = error.details?.toString().toLowerCase() ?? '';
      if (code == 'typeerror' ||
          msg.contains('string indices must be integers') ||
          details.contains('string indices must be integers') ||
          details.contains('typeerror')) {
        return true;
      }
    }
    return false;
  }

  /// Maps an error to `TEST_UNAVAILABLE_BACKEND_PENDING` if it meets capability block criteria.
  static ApiError mapCapabilityError(ApiError error) {
    if (isCapabilityBlocked(error)) {
      return ApiError(
        code: 'TEST_UNAVAILABLE_BACKEND_PENDING',
        message: 'Test unavailable — backend change pending',
        httpStatus: error.httpStatus,
        type: ApiErrorType.server,
        details: 'Backend router defect (Gap #4 / Gap #7): TypeError on auth string bypass.',
        requestId: error.requestId,
      );
    }
    return error;
  }

  @override
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId) async {
    try {
      final test = await _remote.getTest(testId);
      return ApiSuccess(test);
    } on DioException catch (e) {
      final apiError = ApiErrorMapper.fromDioException(e);
      return ApiFailure(mapCapabilityError(apiError));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'DECODE_ERROR',
          message: 'Malformed test response: $e',
          httpStatus: 200,
          type: ApiErrorType.decode,
        ),
      );
    }
  }

  @override
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId) async {
    try {
      final meta = await _remote.getTestMetadata(testId);
      return ApiSuccess(meta);
    } on DioException catch (e) {
      final apiError = ApiErrorMapper.fromDioException(e);
      return ApiFailure(mapCapabilityError(apiError));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'DECODE_ERROR',
          message: 'Malformed metadata response: $e',
          httpStatus: 200,
          type: ApiErrorType.decode,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId) async {
    try {
      final status = await _remote.getTestStatus(testId);
      return ApiSuccess(status);
    } on DioException catch (e) {
      final apiError = ApiErrorMapper.fromDioException(e);
      return ApiFailure(mapCapabilityError(apiError));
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
  Future<ApiResult<TestStartResponse>> startTest({
    required String testId,
    required String studentId,
  }) async {
    try {
      final res = await _remote.startTest(testId: testId, studentId: studentId);
      return ApiSuccess(res);
    } on DioException catch (e) {
      final apiError = ApiErrorMapper.fromDioException(e);
      return ApiFailure(mapCapabilityError(apiError));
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
  Future<ApiResult<TestResults>> submitTest({
    required String testId,
    required TestSubmissionRequest request,
  }) async {
    try {
      final results = await _remote.submitTest(testId: testId, request: request);
      return ApiSuccess(results);
    } on DioException catch (e) {
      final apiError = ApiErrorMapper.fromDioException(e);
      // Check duplicate / already submitted per §4
      if (apiError.httpStatus == 409 ||
          apiError.code == 'RESOURCE_CONFLICT' ||
          (apiError.httpStatus >= 400 &&
              apiError.httpStatus < 500 &&
              apiError.message.toLowerCase().contains('invalid state transition'))) {
        return ApiFailure(
          ApiError(
            code: 'ALREADY_SUBMITTED',
            message: 'Test has already been submitted.',
            httpStatus: 409,
            type: ApiErrorType.conflict,
            requestId: apiError.requestId,
          ),
        );
      }
      return ApiFailure(mapCapabilityError(apiError));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'DECODE_ERROR',
          message: 'Malformed submission response: $e',
          httpStatus: 200,
          type: ApiErrorType.decode,
        ),
      );
    }
  }

  @override
  Future<ApiResult<TestResults>> fetchResults(String testId) async {
    try {
      final results = await _remote.getTestResults(testId);
      return ApiSuccess(results);
    } on DioException catch (e) {
      final apiError = ApiErrorMapper.fromDioException(e);
      return ApiFailure(mapCapabilityError(apiError));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'DECODE_ERROR',
          message: 'Malformed test results response: $e',
          httpStatus: 200,
          type: ApiErrorType.decode,
        ),
      );
    }
  }
}
