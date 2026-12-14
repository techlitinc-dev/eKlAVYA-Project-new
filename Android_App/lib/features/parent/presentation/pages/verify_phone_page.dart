import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../core/network/api_result.dart';
import '../../../../router/routes.dart';
import '../../data/dto/parent_dtos.dart';
import '../providers/parent_providers.dart';

/// State for phone OTP verification screen.
class VerifyPhoneState {
  const VerifyPhoneState({
    required this.phone,
    this.otp = '',
    this.otpError,
    this.isSending = false,
    this.isVerifying = false,
    this.devOtp,
    this.resendCooldownSec = 0,
    this.isVerified = false,
    this.errorMessage,
  });

  final String phone;
  final String otp;
  final String? otpError;
  final bool isSending;
  final bool isVerifying;
  final String? devOtp;
  final int resendCooldownSec;
  final bool isVerified;
  final String? errorMessage;

  VerifyPhoneState copyWith({
    String? phone,
    String? otp,
    String? Function()? otpError,
    bool? isSending,
    bool? isVerifying,
    String? Function()? devOtp,
    int? resendCooldownSec,
    bool? isVerified,
    String? Function()? errorMessage,
  }) {
    return VerifyPhoneState(
      phone: phone ?? this.phone,
      otp: otp ?? this.otp,
      otpError: otpError != null ? otpError() : this.otpError,
      isSending: isSending ?? this.isSending,
      isVerifying: isVerifying ?? this.isVerifying,
      devOtp: devOtp != null ? devOtp() : this.devOtp,
      resendCooldownSec: resendCooldownSec ?? this.resendCooldownSec,
      isVerified: isVerified ?? this.isVerified,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller for phone OTP verification.
class VerifyPhoneController extends StateNotifier<VerifyPhoneState> {
  VerifyPhoneController({
    required String phone,
    required dynamic repository,
  })  : _repository = repository,
        super(VerifyPhoneState(phone: phone)) {
    sendOtp();
  }

  final dynamic _repository;
  Timer? _cooldownTimer;

  static final RegExp _digitsRegExp = RegExp(r'^\d{6}$');

  void onOtpChanged(String value) {
    final clean = value.trim();
    String? error;
    if (clean.isNotEmpty && (clean.length != 6 || !_digitsRegExp.hasMatch(clean))) {
      error = 'OTP must be exactly 6 digits.';
    }
    state = state.copyWith(otp: clean, otpError: () => error, errorMessage: () => null);
  }

  Future<void> sendOtp() async {
    if (state.phone.isEmpty || state.resendCooldownSec > 0 || state.isSending) return;

    state = state.copyWith(isSending: true, errorMessage: () => null);
    final result = await _repository.sendPhoneOtp(state.phone);

    if (result is ApiSuccess<PhoneOtpSendResponse>) {
      state = state.copyWith(
        isSending: false,
        devOtp: () => result.data.otp,
        resendCooldownSec: 60,
      );
      _startCooldown();
    } else if (result is ApiFailure<PhoneOtpSendResponse>) {
      state = state.copyWith(
        isSending: false,
        errorMessage: () => result.error.message,
      );
    }
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (state.resendCooldownSec <= 1) {
        timer.cancel();
        state = state.copyWith(resendCooldownSec: 0);
      } else {
        state = state.copyWith(resendCooldownSec: state.resendCooldownSec - 1);
      }
    });
  }

  Future<bool> verify() async {
    if (state.otp.length != 6 || !_digitsRegExp.hasMatch(state.otp)) {
      state = state.copyWith(
        otpError: () => 'OTP must be exactly 6 digits.',
      );
      return false;
    }

    state = state.copyWith(isVerifying: true, errorMessage: () => null);
    final result = await _repository.confirmPhoneOtp(state.phone, state.otp);

    if (result is ApiSuccess<VerificationResponse>) {
      state = state.copyWith(isVerifying: false, isVerified: true);
      return true;
    } else if (result is ApiFailure<VerificationResponse>) {
      state = state.copyWith(
        isVerifying: false,
        errorMessage: () => result.error.message,
      );
      return false;
    }

    state = state.copyWith(isVerifying: false);
    return false;
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }
}

final verifyPhoneControllerProvider = StateNotifierProvider.autoDispose
    .family<VerifyPhoneController, VerifyPhoneState, String>((ref, phone) {
  final repo = ref.watch(parentRepositoryProvider);
  return VerifyPhoneController(phone: phone, repository: repo);
});

/// Verify Phone Page specified in Phase 05 text.md §7.3.
class VerifyPhonePage extends ConsumerWidget {
  const VerifyPhonePage({super.key, required this.phone});

  final String phone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verifyPhoneControllerProvider(phone));
    final controller = ref.read(verifyPhoneControllerProvider(phone).notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Verify Phone'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.spacing24,
                vertical: DesignTokens.spacing16,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: GlassCard(
                  padding: const EdgeInsets.all(DesignTokens.spacing24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.sms_rounded,
                        size: 48,
                        color: DesignTokens.electricCyan,
                      ),
                      const SizedBox(height: DesignTokens.spacing16),
                      Text(
                        'Enter 6-Digit OTP',
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: DesignTokens.textPrimaryDark,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.spacing8),
                      Text(
                        'We sent an OTP to:\n${state.phone}',
                        style: textTheme.bodyMedium?.copyWith(
                          color: DesignTokens.textSecondaryDark,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // DEV ONLY Banner
                      if (kDebugMode && state.devOtp != null) ...[
                        Container(
                          padding: const EdgeInsets.all(DesignTokens.spacing12),
                          decoration: BoxDecoration(
                            color: DesignTokens.warningAmber.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(DesignTokens.radius12),
                            border: Border.all(
                              color: DesignTokens.warningAmber.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              const StatusPill(
                                label: 'DEV ONLY',
                                type: StatusPillType.warning,
                              ),
                              const SizedBox(width: DesignTokens.spacing8),
                              Expanded(
                                child: Text(
                                  'OTP: ${state.devOtp}',
                                  style: textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: DesignTokens.warningAmber,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: DesignTokens.spacing16),
                      ],

                      // Error banner
                      if (state.errorMessage != null) ...[
                        ErrorState(
                          title: 'Verification Error',
                          message: state.errorMessage!,
                        ),
                        const SizedBox(height: DesignTokens.spacing16),
                      ],

                      // OTP Input
                      GlassTextField(
                        label: '6-Digit OTP',
                        hint: '123456',
                        prefixIcon: Icons.lock_clock_rounded,
                        keyboardType: TextInputType.number,
                        errorText: state.otpError,
                        onChanged: controller.onOtpChanged,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) async {
                          final ok = await controller.verify();
                          if (ok && context.mounted) {
                            context.go(AppRoutes.parentLogin);
                          }
                        },
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // Verify Submit
                      GlassButton(
                        text: 'Confirm OTP',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        isLoading: state.isVerifying,
                        onPressed: state.isVerifying
                            ? null
                            : () async {
                                final ok = await controller.verify();
                                if (ok && context.mounted) {
                                  context.go(AppRoutes.parentLogin);
                                }
                              },
                      ),
                      const SizedBox(height: DesignTokens.spacing12),

                      // Resend OTP
                      GlassButton(
                        text: state.resendCooldownSec > 0
                            ? 'Resend OTP (${state.resendCooldownSec}s)'
                            : 'Resend OTP',
                        variant: GlassButtonVariant.secondary,
                        fullWidth: true,
                        isLoading: state.isSending,
                        onPressed: state.resendCooldownSec > 0 || state.isSending
                            ? null
                            : controller.sendOtp,
                      ),
                      const SizedBox(height: DesignTokens.spacing12),

                      // Skip for now
                      TextButton(
                        onPressed: () => context.go(AppRoutes.parentLogin),
                        child: const Text('Skip for now and log in'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
