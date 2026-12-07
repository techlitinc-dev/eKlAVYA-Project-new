import 'package:dio/dio.dart';
import '../../../auth/data/dto/auth_dtos.dart';
import '../dto/onboarding_dtos.dart';

/// Remote data source contract for onboarding status and child profile resolution per text.md §3.6-§3.7.
abstract interface class OnboardingRemoteDataSource {
  Future<OnboardingStatusResponse> getOnboardingStatus(String parentId);
  Future<ChildProfileResponse> getChildProfile(String parentId);
}

/// Concrete implementation of [OnboardingRemoteDataSource] using configured Dio client.
class OnboardingRemoteDataSourceImpl implements OnboardingRemoteDataSource {
  OnboardingRemoteDataSourceImpl({required this.dio});

  final Dio dio;

  @override
  Future<OnboardingStatusResponse> getOnboardingStatus(String parentId) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/api/onboarding/status',
      queryParameters: {'parent_id': parentId},
    );
    return OnboardingStatusResponse.fromJson(response.data!);
  }

  @override
  Future<ChildProfileResponse> getChildProfile(String parentId) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/api/onboarding/child',
      queryParameters: {'parent_id': parentId},
    );
    return ChildProfileResponse.fromJson(response.data!);
  }
}
