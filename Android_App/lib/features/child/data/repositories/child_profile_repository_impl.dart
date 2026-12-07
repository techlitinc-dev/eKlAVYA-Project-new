import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../domain/repositories/child_profile_repository.dart';
import '../datasources/child_profile_remote_data_source.dart';
import '../dto/child_profile_dtos.dart';

/// Concrete implementation of [ChildProfileRepository] using [ChildProfileRemoteDataSource].
class ChildProfileRepositoryImpl implements ChildProfileRepository {
  const ChildProfileRepositoryImpl({
    required ChildProfileRemoteDataSource remoteDataSource,
  }) : _remote = remoteDataSource;

  final ChildProfileRemoteDataSource _remote;

  @override
  Future<ApiResult<ChildProfileResponse>> createChildProfile({
    required String parentId,
    required ChildProfileRequest request,
  }) async {
    try {
      final res = await _remote.createChildProfile(
        parentId: parentId,
        request: request,
      );
      return ApiSuccess(res);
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
  Future<ApiResult<ChildProfileResponse>> getChildProfile({
    required String parentId,
  }) async {
    try {
      final res = await _remote.getChildProfile(parentId: parentId);
      return ApiSuccess(res);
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
  Future<ApiResult<ChildProfileResponse>> updateChildProfile({
    required String parentId,
    required String childId,
    required ChildProfileUpdate update,
  }) async {
    try {
      final res = await _remote.updateChildProfile(
        parentId: parentId,
        childId: childId,
        update: update,
      );
      return ApiSuccess(res);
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
  Future<ApiResult<ChildProfileDeleteResponse>> deleteChildProfile({
    required String parentId,
    required String childId,
  }) async {
    try {
      final res = await _remote.deleteChildProfile(
        parentId: parentId,
        childId: childId,
      );
      return ApiSuccess(res);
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
  Future<ApiResult<OnboardingStatusResponse>> getOnboardingStatus({
    required String parentId,
  }) async {
    try {
      final res = await _remote.getOnboardingStatus(parentId: parentId);
      return ApiSuccess(res);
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
}
