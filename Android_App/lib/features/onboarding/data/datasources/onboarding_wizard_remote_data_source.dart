import 'package:dio/dio.dart';
import '../dtos/onboarding_wizard_dtos.dart';

/// Remote data source for the Phase 09 onboarding wizard steps that are not
/// already covered by the parent exam/child-profile data sources.
abstract interface class OnboardingWizardRemoteDataSource {
  /// POST `/api/onboarding/preferences?parent_id=<parent_id>`
  Future<PreferencesResponse> savePreferences({
    required String parentId,
    required PreferencesRequest request,
  });

  /// POST `/api/hermes/admin/seed-topics` — seeds syllabus micro-topics for
  /// the child's selected exam.
  Future<SeedTopicsResponse> seedTopics();
}

class OnboardingWizardRemoteDataSourceImpl
    implements OnboardingWizardRemoteDataSource {
  OnboardingWizardRemoteDataSourceImpl({required Dio dio}) : _dio = dio;

  final Dio _dio;

  @override
  Future<PreferencesResponse> savePreferences({
    required String parentId,
    required PreferencesRequest request,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/onboarding/preferences',
      queryParameters: {'parent_id': parentId},
      data: request.toJson(),
    );
    return PreferencesResponse.fromJson(response.data ?? const {});
  }

  @override
  Future<SeedTopicsResponse> seedTopics() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/hermes/admin/seed-topics',
    );
    return SeedTopicsResponse.fromJson(response.data ?? const {});
  }
}
