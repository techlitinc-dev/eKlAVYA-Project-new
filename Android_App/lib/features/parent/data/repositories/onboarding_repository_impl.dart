import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../auth/data/dto/auth_dtos.dart';
import '../../domain/repositories/onboarding_repository.dart';
import '../datasources/onboarding_remote_data_source.dart';
import '../dto/onboarding_dtos.dart';

/// Concrete implementation of [OnboardingRepository].
class OnboardingRepositoryImpl implements OnboardingRepository {
  OnboardingRepositoryImpl({required OnboardingRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final OnboardingRemoteDataSource _remote;

  @override
  Future<ApiResult<OnboardingStatusResponse>> getStatus(String parentId) async {
    try {
      final res = await _remote.getOnboardingStatus(parentId);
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
  Future<ApiResult<ChildProfileResponse>> getChild(String parentId) async {
    try {
      final res = await _remote.getChildProfile(parentId);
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

