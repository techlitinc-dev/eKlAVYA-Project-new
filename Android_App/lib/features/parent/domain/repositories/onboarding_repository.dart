import '../../../../core/network/api_result.dart';
import '../../../auth/data/dto/auth_dtos.dart';
import '../../data/dto/onboarding_dtos.dart';

/// Contract for onboarding status and child profile resolution per text.md §3.6-§3.7.
abstract interface class OnboardingRepository {
  Future<ApiResult<OnboardingStatusResponse>> getStatus(String parentId);
  Future<ApiResult<ChildProfileResponse>> getChild(String parentId);
}

