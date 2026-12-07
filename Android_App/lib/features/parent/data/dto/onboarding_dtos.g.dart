// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'onboarding_dtos.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

OnboardingStatusResponse _$OnboardingStatusResponseFromJson(
  Map<String, dynamic> json,
) => OnboardingStatusResponse(
  preferencesCompleted: json['preferences_completed'] as bool,
  childProfileCompleted: json['child_profile_completed'] as bool,
  examSelected: json['exam_selected'] as bool,
  onboardingComplete: json['onboarding_complete'] as bool,
);

Map<String, dynamic> _$OnboardingStatusResponseToJson(
  OnboardingStatusResponse instance,
) => <String, dynamic>{
  'preferences_completed': instance.preferencesCompleted,
  'child_profile_completed': instance.childProfileCompleted,
  'exam_selected': instance.examSelected,
  'onboarding_complete': instance.onboardingComplete,
};
