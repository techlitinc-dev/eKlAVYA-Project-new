import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_error.dart';
import '../../../auth/presentation/controllers/cooldown_ticker.dart';
import '../../domain/models/child_profile.dart';
import '../../domain/repositories/child_repository.dart';

/// Active wizard step for linking an existing student via OTP.
enum LinkChildStep {
  enterIdentifier,
  verifyOtp,
  linked,
}

/// Typed classification of link-flow errors for clear UI states.
enum LinkErrorKind {
  none,
  studentNotFound,
  wrongCode,
  expiredCode,
  alreadyLinked,
  rateLimited,
  generic,
}

/// Immutable state for [LinkChildController].
/// Never stores or exposes any OTP code returned by the server (`GAP-006`).
@immutable
class LinkChildState {
  const LinkChildState({
    this.step = LinkChildStep.enterIdentifier,
    this.studentIdentifier = '',
    this.otp = '',
    this.identifierError,
    this.otpError,
    this.isRequestingOtp = false,
    this.isVerifying = false,
    this.resendInSeconds = 0,
    this.challenge,
    this.attemptsRemaining,
    this.error,
    this.errorKind = LinkErrorKind.none,
    this.linkedOutcome,
  });

  final LinkChildStep step;
  final String studentIdentifier;
  final String otp;
  final String? identifierError;
  final String? otpError;
  final bool isRequestingOtp;
  final bool isVerifying;
  final int resendInSeconds;
  final LinkOtpChallenge? challenge;
  final int? attemptsRemaining;
  final ApiError? error;
  final LinkErrorKind errorKind;
  final LinkChildOutcome? linkedOutcome;

  LinkChildState copyWith({
    LinkChildStep? step,
    String? studentIdentifier,
    String? otp,
    String? Function()? identifierError,
    String? Function()? otpError,
    bool? isRequestingOtp,
    bool? isVerifying,
    int? resendInSeconds,
    LinkOtpChallenge? Function()? challenge,
    int? Function()? attemptsRemaining,
    ApiError? Function()? error,
    LinkErrorKind? errorKind,
    LinkChildOutcome? Function()? linkedOutcome,
  }) {
    return LinkChildState(
      step: step ?? this.step,
      studentIdentifier: studentIdentifier ?? this.studentIdentifier,
      otp: otp ?? this.otp,
      identifierError:
          identifierError != null ? identifierError() : this.identifierError,
      otpError: otpError != null ? otpError() : this.otpError,
      isRequestingOtp: isRequestingOtp ?? this.isRequestingOtp,
      isVerifying: isVerifying ?? this.isVerifying,
      resendInSeconds: resendInSeconds ?? this.resendInSeconds,
      challenge: challenge != null ? challenge() : this.challenge,
      attemptsRemaining: attemptsRemaining != null
          ? attemptsRemaining()
          : this.attemptsRemaining,
      error: error != null ? error() : this.error,
      errorKind: errorKind ?? this.errorKind,
      linkedOutcome:
          linkedOutcome != null ? linkedOutcome() : this.linkedOutcome,
    );
  }
}

/// Controller for parent OTP linking of an existing student account (Task 5.4).
class LinkChildController extends StateNotifier<LinkChildState> {
  LinkChildController({
    required ChildRepository repository,
    required String? Function() parentIdReader,
    int cooldownDurationSeconds = 60,
    CooldownTicker? ticker,
  })  : _repository = repository,
        _parentIdReader = parentIdReader,
        _cooldownDurationSeconds = cooldownDurationSeconds,
        _ticker = ticker ?? CooldownTicker(),
        super(const LinkChildState());

  final ChildRepository _repository;
  final String? Function() _parentIdReader;
  final int _cooldownDurationSeconds;
  final CooldownTicker _ticker;

  static final RegExp _identifierRegExp = RegExp(r'^[A-Za-z0-9_@.+-]{3,254}$');
  static final RegExp _otpRegExp = RegExp(r'^\d{6}$');
  static final RegExp _attemptsMessageRegExp =
      RegExp(r'(\d+)\s+attempts?\s+(?:remaining|left)', caseSensitive: false);

  void onIdentifierChanged(String value) {
    final trimmed = value.trim();
    String? err;
    if (trimmed.isNotEmpty && !_identifierRegExp.hasMatch(trimmed)) {
      err = 'Enter a valid student username or email (min 3 characters).';
    }
    state = state.copyWith(
      studentIdentifier: trimmed,
      identifierError: () => err,
      error: () => null,
      errorKind: LinkErrorKind.none,
    );
  }

  void onOtpChanged(String value) {
    final clean = value.trim();
    String? err;
    if (clean.isNotEmpty && (clean.length != 6 || !_otpRegExp.hasMatch(clean))) {
      err = 'OTP must be exactly 6 digits.';
    }
    state = state.copyWith(
      otp: clean,
      otpError: () => err,
      error: () => null,
      errorKind: LinkErrorKind.none,
    );
  }

  void backToIdentifierStep() {
    _ticker.stop();
    state = state.copyWith(
      step: LinkChildStep.enterIdentifier,
      otp: '',
      otpError: () => null,
      resendInSeconds: 0,
      attemptsRemaining: () => null,
      error: () => null,
      errorKind: LinkErrorKind.none,
    );
  }

  String? _requireParentId() {
    final parentId = (_parentIdReader() ?? '').trim();
    if (parentId.isEmpty) {
      state = state.copyWith(
        isRequestingOtp: false,
        isVerifying: false,
        error: () => const ApiError(
          code: 'UNAUTHENTICATED',
          message: 'Parent session not found. Please log in again.',
          type: ApiErrorType.authentication,
        ),
        errorKind: LinkErrorKind.generic,
      );
      return null;
    }
    return parentId;
  }

  Future<bool> requestOtp() async {
    final identifier = state.studentIdentifier.trim();
    if (identifier.isEmpty || !_identifierRegExp.hasMatch(identifier)) {
      state = state.copyWith(
        identifierError: () =>
            'Please enter a valid student username or email address.',
      );
      return false;
    }
    if (state.isRequestingOtp || state.resendInSeconds > 0) return false;

    final parentId = _requireParentId();
    if (parentId == null) return false;

    state = state.copyWith(
      isRequestingOtp: true,
      identifierError: () => null,
      error: () => null,
      errorKind: LinkErrorKind.none,
      attemptsRemaining: () => null,
    );

    final result = await _repository.requestLinkOtp(
      parentId: parentId,
      studentEmail: identifier,
    );
    if (!mounted) return false;

    return result.when(
      success: (challenge) {
        state = state.copyWith(
          isRequestingOtp: false,
          step: LinkChildStep.verifyOtp,
          challenge: () => challenge,
          otp: '',
          otpError: () => null,
        );
        _startCooldown(_cooldownDurationSeconds);
        return true;
      },
      failure: (err) {
        final kind = _classifyError(err);
        if (kind == LinkErrorKind.rateLimited) {
          _startCooldown(err.retryAfterSeconds ?? _cooldownDurationSeconds);
        }
        state = state.copyWith(
          isRequestingOtp: false,
          error: () => err,
          errorKind: kind,
        );
        return false;
      },
    );
  }

  Future<bool> resendOtp() async {
    if (state.resendInSeconds > 0 || state.isRequestingOtp) return false;
    return requestOtp();
  }

  Future<LinkChildOutcome?> verifyOtp([String? overrideOtp]) async {
    final code = (overrideOtp ?? state.otp).trim();
    if (!_otpRegExp.hasMatch(code)) {
      state = state.copyWith(
        otpError: () => 'Please enter the 6-digit verification code.',
      );
      return null;
    }
    if (state.isVerifying) return null;

    final parentId = _requireParentId();
    if (parentId == null) return null;

    final target = state.challenge?.studentEmail ?? state.studentIdentifier;

    state = state.copyWith(
      isVerifying: true,
      otp: code,
      otpError: () => null,
      error: () => null,
      errorKind: LinkErrorKind.none,
    );

    final result = await _repository.verifyLinkOtp(
      parentId: parentId,
      studentEmail: target,
      otp: code,
    );
    if (!mounted) return null;

    return result.when(
      success: (outcome) {
        _ticker.stop();
        state = state.copyWith(
          isVerifying: false,
          step: LinkChildStep.linked,
          resendInSeconds: 0,
          linkedOutcome: () => outcome,
          attemptsRemaining: () => null,
        );
        return outcome;
      },
      failure: (err) {
        final kind = _classifyError(err);
        final remaining = _extractAttemptsRemaining(err);
        state = state.copyWith(
          isVerifying: false,
          error: () => err,
          errorKind: kind,
          attemptsRemaining: () => remaining,
        );
        return null;
      },
    );
  }

  void _startCooldown(int seconds) {
    _ticker.start(seconds, (remaining) {
      if (!mounted) return;
      state = state.copyWith(resendInSeconds: remaining);
    });
  }

  static LinkErrorKind _classifyError(ApiError error) {
    if (error.isNotFound ||
        error.message.toLowerCase().contains('no student account found') ||
        error.message.toLowerCase().contains('not found')) {
      return LinkErrorKind.studentNotFound;
    }
    if (error.isRateLimited) {
      return LinkErrorKind.rateLimited;
    }
    final msg = error.message.toLowerCase();
    if (msg.contains('expired')) {
      return LinkErrorKind.expiredCode;
    }
    if (msg.contains('already linked')) {
      return LinkErrorKind.alreadyLinked;
    }
    if (msg.contains('invalid verification code') ||
        msg.contains('invalid otp') ||
        msg.contains('wrong') ||
        msg.contains('attempt')) {
      return LinkErrorKind.wrongCode;
    }
    return LinkErrorKind.generic;
  }

  static int? _extractAttemptsRemaining(ApiError error) {
    final details = error.details;
    if (details is Map) {
      final raw = details['attempts_remaining'] ?? details['attemptsRemaining'];
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      if (raw is String) {
        final parsed = int.tryParse(raw);
        if (parsed != null) return parsed;
      }
    }
    final match = _attemptsMessageRegExp.firstMatch(error.message);
    if (match != null) {
      return int.tryParse(match.group(1) ?? '');
    }
    return null;
  }

  @override
  void dispose() {
    _ticker.stop();
    super.dispose();
  }
}
