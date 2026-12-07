import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../../parent/presentation/providers/exam_providers.dart';
import '../../data/datasources/onboarding_wizard_remote_data_source.dart';
import '../../data/repositories/onboarding_wizard_repository_impl.dart';
import '../../domain/repositories/onboarding_wizard_repository.dart';
import '../controllers/onboarding_controller.dart';

/// Provider for [OnboardingWizardRemoteDataSource].
final onboardingWizardRemoteDataSourceProvider =
    Provider<OnboardingWizardRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return OnboardingWizardRemoteDataSourceImpl(dio: dio);
});

/// Provider for [OnboardingWizardRepository].
final onboardingWizardRepositoryProvider = Provider<OnboardingWizardRepository>((ref) {
  final remote = ref.watch(onboardingWizardRemoteDataSourceProvider);
  return OnboardingWizardRepositoryImpl(remoteDataSource: remote);
});

/// Provider for the Phase 09 onboarding wizard controller.
final onboardingControllerProvider =
    StateNotifierProvider.autoDispose<OnboardingController, OnboardingState>((ref) {
  final wizard = ref.watch(onboardingWizardRepositoryProvider);
  final exams = ref.watch(examRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return OnboardingController(
    wizardRepository: wizard,
    examRepository: exams,
    sessionManager: sessionManager,
  );
});
