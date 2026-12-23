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

/// State for child profile creation and credentials reveal per Phase 06 text.md §10.1–§10.2.
@immutable
class ChildProfileCreateState {
  const ChildProfileCreateState({
    this.name = '',
    this.age = '16',
    this.grade = 11,
    this.currentLevel = 'intermediate',
    this.username = '',
    this.password = '',
    this.nameError,
    this.ageError,
    this.gradeError,
    this.levelError,
    this.usernameError,
    this.passwordError,
    this.errorMessage,
    this.isSubmitting = false,
    this.isSuccess = false,
    this.isOneChildConflict = false,
    this.createdProfile,
    this.createdPassword,
  });

  final String name;
  final String age;
  final int grade;
  final String currentLevel;
  final String username;
  final String password;

  final String? nameError;
  final String? ageError;
  final String? gradeError;
  final String? levelError;
  final String? usernameError;
  final String? passwordError;
  final String? errorMessage;

  final bool isSubmitting;
  final bool isSuccess;
  final bool isOneChildConflict;

  final ChildProfileResponse? createdProfile;

  /// Held STRICTLY in memory for the reveal step.
  /// Never persisted to storage, never logged, and cleared when leaving the step.
  final String? createdPassword;

  bool get isValid =>
      ChildProfileValidators.validateName(name) == null &&
      ChildProfileValidators.validateAge(age) == null &&
      ChildProfileValidators.validateGrade(grade) == null &&
      ChildProfileValidators.validateLevel(currentLevel) == null &&
      ChildProfileValidators.validateUsername(username) == null &&
      ChildProfileValidators.validatePassword(password) == null;

  ChildProfileCreateState copyWith({
    String? name,
    String? age,
    int? grade,
    String? currentLevel,
    String? username,
    String? password,
    String? Function()? nameError,
    String? Function()? ageError,
    String? Function()? gradeError,
    String? Function()? levelError,
    String? Function()? usernameError,
    String? Function()? passwordError,
    String? Function()? errorMessage,
    bool? isSubmitting,
    bool? isSuccess,
    bool? isOneChildConflict,
    ChildProfileResponse? Function()? createdProfile,
    String? Function()? createdPassword,
  }) {
    return ChildProfileCreateState(
      name: name ?? this.name,
      age: age ?? this.age,
      grade: grade ?? this.grade,
      currentLevel: currentLevel ?? this.currentLevel,
      username: username ?? this.username,
      password: password ?? this.password,
      nameError: nameError != null ? nameError() : this.nameError,
      ageError: ageError != null ? ageError() : this.ageError,
      gradeError: gradeError != null ? gradeError() : this.gradeError,
      levelError: levelError != null ? levelError() : this.levelError,
      usernameError: usernameError != null ? usernameError() : this.usernameError,
      passwordError: passwordError != null ? passwordError() : this.passwordError,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isSuccess: isSuccess ?? this.isSuccess,
      isOneChildConflict: isOneChildConflict ?? this.isOneChildConflict,
      createdProfile: createdProfile != null ? createdProfile() : this.createdProfile,
      createdPassword: createdPassword != null ? createdPassword() : this.createdPassword,
    );
  }
}

/// Controller managing the child profile creation flow and one-time credentials reveal.
class ChildProfileCreateController extends StateNotifier<ChildProfileCreateState> {
  ChildProfileCreateController({
    required ChildProfileRepository repository,
    required SessionManager sessionManager,
  })  : _repository = repository,
        _sessionManager = sessionManager,
        super(const ChildProfileCreateState());

  final ChildProfileRepository _repository;
  final SessionManager _sessionManager;

  void onNameChanged(String value) {
    state = state.copyWith(
      name: value,
      nameError: () => null,
      errorMessage: () => null,
      isOneChildConflict: false,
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

  void onUsernameChanged(String value) {
    state = state.copyWith(
      username: value,
      usernameError: () => null,
      errorMessage: () => null,
    );
  }

  void onPasswordChanged(String value) {
    state = state.copyWith(
      password: value,
      passwordError: () => null,
      errorMessage: () => null,
    );
  }

  /// Validates all fields per text.md §9 and updates inline errors.
  bool validateAll() {
    final nameErr = ChildProfileValidators.validateName(state.name);
    final ageErr = ChildProfileValidators.validateAge(state.age);
    final gradeErr = ChildProfileValidators.validateGrade(state.grade);
    final levelErr = ChildProfileValidators.validateLevel(state.currentLevel);
    final usernameErr = ChildProfileValidators.validateUsername(state.username);
    final passwordErr = ChildProfileValidators.validatePassword(state.password);

    state = state.copyWith(
      nameError: () => nameErr,
      ageError: () => ageErr,
      gradeError: () => gradeErr,
      levelError: () => levelErr,
      usernameError: () => usernameErr,
      passwordError: () => passwordErr,
    );

    return nameErr == null &&
        ageErr == null &&
        gradeErr == null &&
        levelErr == null &&
        usernameErr == null &&
        passwordErr == null;
  }

  /// Submits the child profile creation request using real session parent ID.
  Future<bool> submit() async {
    if (!validateAll()) {
      return false;
    }

    final parentSession = await _sessionManager.getSession(Role.parent);
    if (!mounted) return false;
    final parentId = parentSession?.actorId ?? _sessionManager.currentSession?.actorId;

    if (parentId == null || parentId.isEmpty) {
      state = state.copyWith(
        errorMessage: () => 'Active parent session not found. Please log in again.',
      );
      return false;
    }

    state = state.copyWith(
      isSubmitting: true,
      errorMessage: () => null,
      isOneChildConflict: false,
    );

    final req = ChildProfileRequest(
      name: state.name.trim(),
      age: int.parse(state.age.trim()),
      grade: state.grade,
      currentLevel: state.currentLevel,
      username: state.username.trim(),
      password: state.password,
    );

    final result = await _repository.createChildProfile(
      parentId: parentId,
      request: req,
    );
    if (!mounted) return false;

    switch (result) {
      case ApiSuccess(:final data):
        // Save password strictly in memory for the reveal step, then blank form password
        state = state.copyWith(
          isSubmitting: false,
          isSuccess: true,
          createdProfile: () => data,
          createdPassword: () => state.password,
          password: '',
        );
        return true;

      case ApiFailure(:final error):
        final msg = error.message;
        final isOneChild = error.httpStatus == 400 &&
            msg.toLowerCase().contains('one child profile');
        final isUsernameTaken = error.httpStatus == 400 &&
            (msg.toLowerCase().contains('taken') || msg.toLowerCase().contains('username'));

        state = state.copyWith(
          isSubmitting: false,
          isOneChildConflict: isOneChild,
          usernameError: isUsernameTaken ? () => msg : null,
          errorMessage: (!isOneChild && !isUsernameTaken) ? () => msg : null,
        );
        return false;
    }
  }

  /// Securely clears sensitive credentials and resets create flow state.
  /// Called when exiting the reveal screen or navigating away.
  void clearCredentials() {
    state = const ChildProfileCreateState();
  }

  @override
  void dispose() {
    clearCredentials();
    super.dispose();
  }
}

/// Riverpod provider for [ChildProfileCreateController].
final childProfileCreateControllerProvider = StateNotifierProvider.autoDispose<
    ChildProfileCreateController, ChildProfileCreateState>((ref) {
  final repository = ref.watch(childProfileRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);

  return ChildProfileCreateController(
    repository: repository,
    sessionManager: sessionManager,
  );
});
