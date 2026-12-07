import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../data/datasources/onboarding_wizard_remote_data_source.dart';
import '../../data/dtos/onboarding_wizard_dtos.dart';
import '../../domain/repositories/onboarding_wizard_repository.dart';

class OnboardingWizardRepositoryImpl implements OnboardingWizardRepository {
  OnboardingWizardRepositoryImpl({required OnboardingWizardRemoteDataSource remoteDataSource})
      : _remote = remoteDataSource;

  final OnboardingWizardRemoteDataSource _remote;

  @override
  Future<ApiResult<PreferencesResponse>> savePreferences({
    required String parentId,
    required PreferencesRequest request,
  }) async {
    try {
      final result = await _remote.savePreferences(parentId: parentId, request: request);
      return ApiSuccess(result);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(code: 'INTERNAL_ERROR', message: e.toString()),
      );
    }
  }

  @override
  Future<ApiResult<SeedTopicsResponse>> seedTopics() async {
    try {
      final result = await _remote.seedTopics();
      return ApiSuccess(result);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(code: 'INTERNAL_ERROR', message: e.toString()),
      );
    }
  }
}
