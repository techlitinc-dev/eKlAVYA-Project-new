import '../../../../core/network/api_result.dart';
import '../../data/dto/child_profile_dtos.dart';

/// Domain contract for child profile CRUD and onboarding status per Phase 06 text.md §1-§6.
abstract interface class ChildProfileRepository {
  /// E1: Creates child profile and login credentials.
  Future<ApiResult<ChildProfileResponse>> createChildProfile({
    required String parentId,
    required ChildProfileRequest request,
  });

  /// E2: Fetches child profile for the parent.
  Future<ApiResult<ChildProfileResponse>> getChildProfile({
    required String parentId,
  });

  /// E3: Updates child profile fields.
  Future<ApiResult<ChildProfileResponse>> updateChildProfile({
    required String parentId,
    required String childId,
    required ChildProfileUpdate update,
  });

  /// E4: Deletes child profile.
  Future<ApiResult<ChildProfileDeleteResponse>> deleteChildProfile({
    required String parentId,
    required String childId,
  });

  /// E5: Fetches onboarding status flags.
  Future<ApiResult<OnboardingStatusResponse>> getOnboardingStatus({
    required String parentId,
  });
}
