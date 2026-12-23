import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/session/session_scope.dart';
import '../../data/dto/child_profile_dtos.dart';
import '../../domain/child_profile_validators.dart';
import '../../domain/repositories/child_profile_repository.dart';
import '../providers/child_profile_providers.dart';

/// State for child profile editing per Phase 06 text.md §10.3.
@immutable
class ChildProfileEditState {
  const ChildProfileEditState({
    required this.initialProfile,
    this.name = '',
    this.age = '',
    this.grade = 11,
    this.currentLevel = 'intermediate',
    this.nameError,
    this.ageError,
    this.gradeError,
    this.levelError,
    this.errorMessage,
    this.isSaving = false,
  });

  final ChildProfileResponse initialProfile;
  final String name;
  final String age;
  final int grade;
  final String currentLevel;

  final String? nameError;
  final String? ageError;
  final String? gradeError;
  final String? levelError;
  final String? errorMessage;

  final bool isSaving;

  bool get isDirty =>
      name.trim() != initialProfile.name.trim() ||
      int.tryParse(age.trim()) != initialProfile.age ||
      grade != initialProfile.grade ||
      currentLevel != initialProfile.currentLevel;

  ChildProfileEditState copyWith({
    String? name,
    String? age,
    int? grade,
    String? currentLevel,
    String? Function()? nameError,
    String? Function()? ageError,
    String? Function()? gradeError,
    String? Function()? levelError,
    String? Function()? errorMessage,
    bool? isSaving,
  }) {
    return ChildProfileEditState(
      initialProfile: initialProfile,
      name: name ?? this.name,
      age: age ?? this.age,
      grade: grade ?? this.grade,
      currentLevel: currentLevel ?? this.currentLevel,
      nameError: nameError != null ? nameError() : this.nameError,
      ageError: ageError != null ? ageError() : this.ageError,
      gradeError: gradeError != null ? gradeError() : this.gradeError,
      levelError: levelError != null ? levelError() : this.levelError,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

/// Controller managing child profile updates (PUT /api/onboarding/child/{child_id}).
class ChildProfileEditController extends StateNotifier<ChildProfileEditState> {
  ChildProfileEditController({
    required ChildProfileResponse profile,
    required ChildProfileRepository repository,
    required SessionManager sessionManager,
  })  : _repository = repository,
        _sessionManager = sessionManager,
        super(ChildProfileEditState(
          initialProfile: profile,
          name: profile.name,
          age: profile.age.toString(),
          grade: profile.grade,
          currentLevel: profile.currentLevel,
        ));

  final ChildProfileRepository _repository;
  final SessionManager _sessionManager;

  void onNameChanged(String value) {
    state = state.copyWith(
      name: value,
      nameError: () => null,
      errorMessage: () => null,
    );
  }

  void onAgeChanged(String value) {
    state = state.copyWith(
      age: value,
      ageError: () => null,
      errorMessage: () => null,
    );
  }

  void onGradeChanged(int value) {
    state = state.copyWith(
      grade: value,
      gradeError: () => null,
      errorMessage: () => null,
    );
  }

  void onLevelChanged(String value) {
    state = state.copyWith(
      currentLevel: value,
      levelError: () => null,
      errorMessage: () => null,
    );
  }

  bool validateAll() {
    final nameErr = ChildProfileValidators.validateName(state.name);
    final ageErr = ChildProfileValidators.validateAge(state.age);
    final gradeErr = ChildProfileValidators.validateGrade(state.grade);
    final levelErr = ChildProfileValidators.validateLevel(state.currentLevel);

    state = state.copyWith(
      nameError: () => nameErr,
      ageError: () => ageErr,
      gradeError: () => gradeErr,
      levelError: () => levelErr,
    );

    return nameErr == null && ageErr == null && gradeErr == null && levelErr == null;
  }

  /// Submits the PUT update. Returns updated [ChildProfileResponse] on success, null on failure.
  Future<ChildProfileResponse?> save() async {
    if (!validateAll()) {
      return null;
    }

    // If nothing changed, return initial profile without sending empty update (text.md §10.3)
    if (!state.isDirty) {
      return state.initialProfile;
    }

    final parentSession = await _sessionManager.getSession(Role.parent);
    if (!mounted) return null;
    final parentId = parentSession?.actorId ?? _sessionManager.currentSession?.actorId;

    if (parentId == null || parentId.isEmpty) {
      state = state.copyWith(
        errorMessage: () => 'Active parent session not found. Please log in again.',
      );
      return null;
    }

    state = state.copyWith(isSaving: true, errorMessage: () => null);

    final update = ChildProfileUpdate(
      name: state.name.trim() != state.initialProfile.name ? state.name.trim() : null,
      age: int.tryParse(state.age.trim()) != state.initialProfile.age
          ? int.tryParse(state.age.trim())
          : null,
      grade: state.grade != state.initialProfile.grade ? state.grade : null,
      currentLevel: state.currentLevel != state.initialProfile.currentLevel
          ? state.currentLevel
          : null,
    );

    final result = await _repository.updateChildProfile(
      parentId: parentId,
      childId: state.initialProfile.childId,
      update: update,
    );
    if (!mounted) return null;

    switch (result) {
      case ApiSuccess(:final data):
        state = state.copyWith(isSaving: false);
        return data;

      case ApiFailure(:final error):
        // 400 "No fields provided to update" -> treat as "nothing changed"
        if (error.httpStatus == 400 &&
            error.message.toLowerCase().contains('no fields provided')) {
          state = state.copyWith(isSaving: false);
          return state.initialProfile;
        }

        state = state.copyWith(
          isSaving: false,
          errorMessage: () => error.message,
        );
        return null;
    }
  }
}

/// Family provider for [ChildProfileEditController] parameterized by [ChildProfileResponse].
final childProfileEditControllerProvider = StateNotifierProvider.autoDispose
    .family<ChildProfileEditController, ChildProfileEditState, ChildProfileResponse>(
  (ref, profile) {
    final repository = ref.watch(childProfileRepositoryProvider);
    final sessionManager = ref.watch(sessionManagerProvider);

    return ChildProfileEditController(
      profile: profile,
      repository: repository,
      sessionManager: sessionManager,
    );
  },
);
