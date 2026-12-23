import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../../domain/repositories/session_repository.dart';
import '../providers/auth_providers.dart';

/// Validation rules for child login credentials per Phase 07 text.md §2.1.
abstract final class ChildLoginValidators {
  static final RegExp _usernameRegex = RegExp(r'^[a-zA-Z0-9_@.+-]+$');
  static final RegExp _letterRegex = RegExp(r'[a-zA-Z]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');

  static String? validateUsername(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Username or email is required';
    }
    final trimmed = value.trim();
    if (trimmed.length < 3 || trimmed.length > 100) {
      return 'Username or email must be 3–100 characters';
    }
    if (!_usernameRegex.hasMatch(trimmed)) {
      return 'Letters, numbers, _, @, +, -, and . only';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    if (value.length < 8 || value.length > 50) {
      return 'Password must be 8–50 characters';
    }
    if (!_letterRegex.hasMatch(value) || !_digitRegex.hasMatch(value)) {
      return 'Must include at least one letter and one number';
    }
    return null;
  }
}

/// State for the child login form per Phase 07 text.md §10.1 & §11.
@immutable
class ChildLoginState {
  const ChildLoginState({
    this.studentName = '',
    this.username = '',
    this.password = '',
    this.usernameError,
    this.passwordError,
    this.errorMessage,
    this.isSubmitting = false,
    this.isMaintenanceMode = false,
    this.maintenanceMessage,
    this.isSuccess = false,
    this.isStudent = false,
  });

  final String studentName;
  final String username;
  final String password;
  final String? usernameError;
  final String? passwordError;
  final String? errorMessage;
  final bool isSubmitting;
  final bool isMaintenanceMode;
  final String? maintenanceMessage;
  final bool isSuccess;
  final bool isStudent;

  bool get isValid =>
      ChildLoginValidators.validateUsername(username) == null &&
      ChildLoginValidators.validatePassword(password) == null;

  ChildLoginState copyWith({
    String? studentName,
    String? username,
    String? password,
    String? Function()? usernameError,
    String? Function()? passwordError,
    String? Function()? errorMessage,
    bool? isSubmitting,
    bool? isMaintenanceMode,
    String? Function()? maintenanceMessage,
    bool? isSuccess,
    bool? isStudent,
  }) {
    return ChildLoginState(
      studentName: studentName ?? this.studentName,
      username: username ?? this.username,
      password: password ?? this.password,
      usernameError: usernameError != null ? usernameError() : this.usernameError,
      passwordError: passwordError != null ? passwordError() : this.passwordError,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isMaintenanceMode: isMaintenanceMode ?? this.isMaintenanceMode,
      maintenanceMessage: maintenanceMessage != null
          ? maintenanceMessage()
          : this.maintenanceMessage,
      isSuccess: isSuccess ?? this.isSuccess,
      isStudent: isStudent ?? this.isStudent,
    );
  }
}

/// Controller managing child authentication flow and state transitions.
class ChildLoginController extends StateNotifier<ChildLoginState> {
  ChildLoginController({
    required SessionRepository sessionRepository,
  })  : _repository = sessionRepository,
        super(const ChildLoginState());

  final SessionRepository _repository;

  void onStudentNameChanged(String value) {
    state = state.copyWith(
      studentName: value,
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

  bool validateAll() {
    final userErr = ChildLoginValidators.validateUsername(state.username);
    final passErr = ChildLoginValidators.validatePassword(state.password);

    state = state.copyWith(
      usernameError: () => userErr,
      passwordError: () => passErr,
    );

    return userErr == null && passErr == null;
  }

  /// Submits child login request.
  /// Never logs credentials (text.md §9.5).
  /// On 401: surfaces one generic "Invalid username or password" message (text.md §2.3).
  void exitMaintenanceMode() {
    state = state.copyWith(
      isMaintenanceMode: false,
      maintenanceMessage: () => null,
      errorMessage: () => null,
    );
  }

  Future<bool> submit() async {
    if (state.isSubmitting) return false;
    if (!validateAll()) {
      return false;
    }

    state = state.copyWith(
      isSubmitting: true,
      errorMessage: () => null,
      isMaintenanceMode: false,
      maintenanceMessage: () => null,
    );

    final result = await _repository.loginChild(
      state.username.trim(),
      state.password,
      name: state.studentName.trim().isEmpty ? null : state.studentName.trim(),
    );
    if (!mounted) return false;

    switch (result) {
      case ApiSuccess<Session>(:final data):
        state = state.copyWith(
          isSubmitting: false,
          isSuccess: true,
          isStudent: data.isStudent,
          password: '', // Wipe password from state immediately
        );
        return true;

      case ApiFailure(:final error):
        if (error.isMaintenanceMode) {
          state = state.copyWith(
            isSubmitting: false,
            isMaintenanceMode: true,
            maintenanceMessage: () => error.message,
            errorMessage: () => null,
          );
          return false;
        }

        final msg = switch (error.httpStatus) {
          401 => 'Invalid username or password', // Generic message per text.md §2.3
          0 => 'Unable to connect to server. Please check your network and retry.',
          500 => 'Server error occurred. Please try again later.',
          _ => error.message,
        };

        state = state.copyWith(
          isSubmitting: false,
          errorMessage: () => msg,
        );
        return false;
    }
  }
}

/// Provider for [ChildLoginController].
final childLoginControllerProvider =
    StateNotifierProvider.autoDispose<ChildLoginController, ChildLoginState>((ref) {
  final sessionRepo = ref.watch(sessionRepositoryProvider);
  return ChildLoginController(sessionRepository: sessionRepo);
});
