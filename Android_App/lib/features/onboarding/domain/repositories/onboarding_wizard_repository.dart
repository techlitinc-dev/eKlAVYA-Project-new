import '../../../../core/network/api_result.dart';
import '../../data/dtos/onboarding_wizard_dtos.dart';

/// Repository contract for the parent onboarding wizard (Phase 09).
abstract interface class OnboardingWizardRepository {
  /// Persists language & notification preferences (wizard step 1).
  Future<ApiResult<PreferencesResponse>> savePreferences({
    required String parentId,
    required PreferencesRequest request,
  });

  /// Seeds Hermes micro-topics after exam selection (wizard step 3).
  Future<ApiResult<SeedTopicsResponse>> seedTopics();
}
