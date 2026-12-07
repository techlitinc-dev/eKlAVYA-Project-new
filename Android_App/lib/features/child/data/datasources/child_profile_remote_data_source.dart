import 'package:dio/dio.dart';
import '../dto/child_profile_dtos.dart';

/// Remote data source contract for Child Profile & Onboarding endpoints (E1–E5).
/// All operations strictly require [parentId] and/or [childId] provided from session state.
abstract interface class ChildProfileRemoteDataSource {
  /// E1: POST `/api/onboarding/child?parent_id=<parent_id>`
  Future<ChildProfileResponse> createChildProfile({
    required String parentId,
    required ChildProfileRequest request,
  });

  /// E2: GET `/api/onboarding/child?parent_id=<parent_id>`
  Future<ChildProfileResponse> getChildProfile({
    required String parentId,
  });

  /// E3: PUT `/api/onboarding/child/{child_id}?parent_id=<parent_id>`
  Future<ChildProfileResponse> updateChildProfile({
    required String parentId,
    required String childId,
    required ChildProfileUpdate update,
  });

  /// E4: DELETE `/api/onboarding/child/{child_id}?parent_id=<parent_id>`
  Future<ChildProfileDeleteResponse> deleteChildProfile({
    required String parentId,
    required String childId,
  });

  /// E5: GET `/api/onboarding/status?parent_id=<parent_id>`
  Future<OnboardingStatusResponse> getOnboardingStatus({
    required String parentId,
  });
}

/// Concrete implementation of [ChildProfileRemoteDataSource] using [Dio].
class ChildProfileRemoteDataSourceImpl implements ChildProfileRemoteDataSource {
  const ChildProfileRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<ChildProfileResponse> createChildProfile({
    required String parentId,
    required ChildProfileRequest request,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/onboarding/child',
      queryParameters: {'parent_id': parentId},
      data: request.toJson(),
    );
    return ChildProfileResponse.fromJson(response.data!);
  }

  @override
  Future<ChildProfileResponse> getChildProfile({
    required String parentId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/onboarding/child',
      queryParameters: {'parent_id': parentId},
    );
    return ChildProfileResponse.fromJson(response.data!);
  }

  @override
  Future<ChildProfileResponse> updateChildProfile({
    required String parentId,
    required String childId,
    required ChildProfileUpdate update,
  }) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/api/onboarding/child/$childId',
      queryParameters: {'parent_id': parentId},
      data: update.toJson(),
    );
    return ChildProfileResponse.fromJson(response.data!);
  }

  @override
  Future<ChildProfileDeleteResponse> deleteChildProfile({
    required String parentId,
    required String childId,
  }) async {
    final response = await _dio.delete<Map<String, dynamic>>(
      '/api/onboarding/child/$childId',
      queryParameters: {'parent_id': parentId},
    );
    return ChildProfileDeleteResponse.fromJson(response.data!);
  }

  @override
  Future<OnboardingStatusResponse> getOnboardingStatus({
    required String parentId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/onboarding/status',
      queryParameters: {'parent_id': parentId},
    );
    return OnboardingStatusResponse.fromJson(response.data!);
  }
}
