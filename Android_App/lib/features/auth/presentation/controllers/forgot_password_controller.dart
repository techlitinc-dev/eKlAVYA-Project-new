import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_result.dart';
import '../../domain/models/verification_result.dart';
import '../../domain/repositories/auth_repository.dart';
import 'cooldown_ticker.dart';

enum ForgotPasswordStep { enterEmail, enterCodeAndPassword, done }

@immutable
class ForgotPasswordState {
  const ForgotPasswordState({
    this.step = ForgotPasswordStep.enterEmail,
    this.email = '',
    this.isSubmitting = false,
    this.resendInSeconds = 0,
    this.devCode,
    this.successMessage,
    this.error,
  });

  final ForgotPasswordStep step;
  final String email;
  final bool isSubmitting;
  final int resendInSeconds;
  final String? devCode;
  final String? successMessage;
  final ApiError? error;

  bool get canResend => resendInSeconds == 0 && !isSubmitting;

  ForgotPasswordState copyWith({
    ForgotPasswordStep? step,
    String? email,
    bool? isSubmitting,
    int? resendInSeconds,
    String? Function()? devCode,
    String? Function()? successMessage,
    ApiError? Function()? error,
  }) {
    return ForgotPasswordState(
      step: step ?? this.step,
      email: email ?? this.email,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      resendInSeconds: resendInSeconds ?? this.resendInSeconds,
      devCode: devCode != null ? devCode() : this.devCode,
      successMessage:
          successMessage != null ? successMessage() : this.successMessage,
      error: error != null ? error() : this.error,
    );
  }
}

/// Manages 2-step parent or student password recovery (request reset code -> confirm reset).
class ForgotPasswordController extends StateNotifier<ForgotPasswordState> {
  ForgotPasswordController({
    required AuthRepository repository,
    this.isStudent = false,
    this.cooldownSeconds = 60,
    Duration tickInterval = const Duration(seconds: 1),
  })  : _repository = repository,
        _ticker = CooldownTicker(tickInterval: tickInterval),
        super(const ForgotPasswordState());

  final AuthRepository _repository;
  final CooldownTicker _ticker;
  final bool isStudent;
  final int cooldownSeconds;

  Future<bool> requestResetCode(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || state.isSubmitting) return false;

    state = state.copyWith(
      email: normalizedEmail,
      isSubmitting: true,
      error: () => null,
    );

    final result = isStudent
        ? await _repository.forgotChildPassword(normalizedEmail)
        : await _repository.forgotPassword(normalizedEmail);
    if (!mounted) return false;
    return switch (result) {
      ApiSuccess<VerificationResult>(:final data) => () {
          state = state.copyWith(
            step: ForgotPasswordStep.enterCodeAndPassword,
            isSubmitting: false,
            devCode: () => kDebugMode ? data.devCode : null,
            successMessage: () => data.message,
            error: () => null,
          );
          _ticker.start(cooldownSeconds, (remaining) {
            if (mounted) {
              state = state.copyWith(resendInSeconds: remaining);
            }
          });
          return true;
        }(),
      ApiFailure<VerificationResult>(:final error) => () {
          state = state.copyWith(
            isSubmitting: false,
            error: () => error,
          );
          return false;
        }(),
    };
  }

  Future<bool> resendCode() async {
    if (state.email.isEmpty || state.resendInSeconds > 0 || state.isSubmitting) {
      return false;
    }
    return requestResetCode(state.email);
  }

  Future<bool> confirmReset({
    required String code,
    required String newPassword,
  }) async {
    if (state.isSubmitting) return false;

    state = state.copyWith(isSubmitting: true, error: () => null);
    final result = isStudent
        ? await _repository.resetChildPassword(
            username: state.email,
            code: code,
            newPassword: newPassword,
          )
        : await _repository.resetPassword(
            email: state.email,
            code: code,
            newPassword: newPassword,
          );
    if (!mounted) return false;

    return switch (result) {
      ApiSuccess<String>(:final data) => () {
          _ticker.stop();
          state = state.copyWith(
            step: ForgotPasswordStep.done,
            isSubmitting: false,
            successMessage: () => data,
            error: () => null,
          );
          return true;
        }(),
      ApiFailure<String>(:final error) => () {
          state = state.copyWith(
            isSubmitting: false,
            error: () => error,
          );
          return false;
        }(),
    };
  }

  void backToEmailStep() {
    _ticker.stop();
    state = state.copyWith(
      step: ForgotPasswordStep.enterEmail,
      resendInSeconds: 0,
      devCode: () => null,
      error: () => null,
    );
  }

  @override
  void dispose() {
    _ticker.stop();
    super.dispose();
  }
}
