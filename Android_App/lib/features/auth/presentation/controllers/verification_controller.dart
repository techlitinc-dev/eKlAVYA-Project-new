import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_result.dart';
import '../../domain/models/verification_result.dart';
import '../../domain/repositories/auth_repository.dart';
import 'cooldown_ticker.dart';

enum VerificationChannel { email, phone }

enum VerificationStatus {
  idle,
  sending,
  awaitingCode,
  verifying,
  verified,
  failure,
}

@immutable
class VerificationState {
  const VerificationState({
    required this.channel,
    required this.target,
    this.status = VerificationStatus.idle,
    this.code = '',
    this.resendInSeconds = 0,
    this.devCode,
    this.message,
    this.error,
  });

  final VerificationChannel channel;
  final String target;
  final VerificationStatus status;
  final String code;
  final int resendInSeconds;
  final String? devCode;
  final String? message;
  final ApiError? error;

  bool get canResend =>
      resendInSeconds == 0 && status != VerificationStatus.sending;

  bool get isBusy =>
      status == VerificationStatus.sending ||
      status == VerificationStatus.verifying;

  VerificationState copyWith({
    VerificationChannel? channel,
    String? target,
    VerificationStatus? status,
    String? code,
    int? resendInSeconds,
    String? Function()? devCode,
    String? Function()? message,
    ApiError? Function()? error,
  }) {
    return VerificationState(
      channel: channel ?? this.channel,
      target: target ?? this.target,
      status: status ?? this.status,
      code: code ?? this.code,
      resendInSeconds: resendInSeconds ?? this.resendInSeconds,
      devCode: devCode != null ? devCode() : this.devCode,
      message: message != null ? message() : this.message,
      error: error != null ? error() : this.error,
    );
  }
}

/// Manages email / phone verification send, resend countdown, and confirmation.
class VerificationController extends StateNotifier<VerificationState> {
  VerificationController({
    required AuthRepository repository,
    required VerificationChannel channel,
    required String target,
    this.cooldownSeconds = 60,
    Duration tickInterval = const Duration(seconds: 1),
  })  : _repository = repository,
        _ticker = CooldownTicker(tickInterval: tickInterval),
        super(VerificationState(channel: channel, target: target));

  final AuthRepository _repository;
  final CooldownTicker _ticker;
  final int cooldownSeconds;

  void updateTarget(String target) {
    _ticker.stop();
    state = state.copyWith(
      target: target.trim(),
      status: VerificationStatus.idle,
      code: '',
      resendInSeconds: 0,
      devCode: () => null,
      message: () => null,
      error: () => null,
    );
  }

  void onCodeChanged(String code) {
    state = state.copyWith(code: code.trim(), error: () => null);
  }

  Future<bool> sendCode() async {
    if (state.target.isEmpty ||
        state.resendInSeconds > 0 ||
        state.status == VerificationStatus.sending) {
      return false;
    }

    state = state.copyWith(
      status: VerificationStatus.sending,
      error: () => null,
    );

    final result = switch (state.channel) {
      VerificationChannel.email =>
        await _repository.sendEmailVerification(state.target),
      VerificationChannel.phone =>
        await _repository.sendPhoneVerification(state.target),
    };

    return switch (result) {
      ApiSuccess<VerificationResult>(:final data) => () {
          state = state.copyWith(
            status: VerificationStatus.awaitingCode,
            devCode: () => kDebugMode ? data.devCode : null,
            message: () => data.message,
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
            status: VerificationStatus.failure,
            error: () => error,
          );
          return false;
        }(),
    };
  }

  Future<bool> confirmCode([String? codeOverride]) async {
    final code = (codeOverride ?? state.code).trim();
    if (code.length != 6 || state.status == VerificationStatus.verifying) {
      return false;
    }

    state = state.copyWith(
      status: VerificationStatus.verifying,
      code: code,
      error: () => null,
    );

    final result = switch (state.channel) {
      VerificationChannel.email =>
        await _repository.confirmEmailVerification(state.target, code),
      VerificationChannel.phone =>
        await _repository.confirmPhoneVerification(state.target, code),
    };

    return switch (result) {
      ApiSuccess<VerificationResult>(:final data) when data.verified => () {
          _ticker.stop();
          state = state.copyWith(
            status: VerificationStatus.verified,
            message: () => data.message,
            error: () => null,
          );
          return true;
        }(),
      ApiSuccess<VerificationResult>(:final data) => () {
          state = state.copyWith(
            status: VerificationStatus.failure,
            error: () => ApiError(
              code: 'VERIFICATION_FAILED',
              message: data.message ?? 'Invalid or expired verification code.',
              httpStatus: 400,
              type: ApiErrorType.validation,
            ),
          );
          return false;
        }(),
      ApiFailure<VerificationResult>(:final error) => () {
          state = state.copyWith(
            status: VerificationStatus.failure,
            error: () => error,
          );
          return false;
        }(),
    };
  }

  @override
  void dispose() {
    _ticker.stop();
    super.dispose();
  }
}
