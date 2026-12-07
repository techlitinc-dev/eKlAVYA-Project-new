import 'package:json_annotation/json_annotation.dart';

part 'onboarding_dtos.g.dart';

/// Response model for GET `/api/onboarding/status?parent_id=<id>`.
@JsonSerializable()
class OnboardingStatusResponse {
  const OnboardingStatusResponse({
    required this.preferencesCompleted,
    required this.childProfileCompleted,
    required this.examSelected,
    required this.onboardingComplete,
  });

  factory OnboardingStatusResponse.fromJson(Map<String, dynamic> json) =>
      _$OnboardingStatusResponseFromJson(json);

  @JsonKey(name: 'preferences_completed')
  final bool preferencesCompleted;

  @JsonKey(name: 'child_profile_completed')
  final bool childProfileCompleted;

  @JsonKey(name: 'exam_selected')
  final bool examSelected;

  @JsonKey(name: 'onboarding_complete')
  final bool onboardingComplete;

  Map<String, dynamic> toJson() => _$OnboardingStatusResponseToJson(this);
}
