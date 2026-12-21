import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../core/network/api_result.dart';
import '../../../../router/routes.dart';
import '../../../auth/presentation/widgets/auth_debug_banner.dart';
import '../../data/dto/parent_dtos.dart';
import '../providers/parent_providers.dart';
import '../widgets/otp_code_input.dart';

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
    if (clean.isNotEmpty &&
        (clean.length != 6 || !_digitsRegExp.hasMatch(clean))) {
      error = 'OTP must be exactly 6 digits.';
    }
    state = state.copyWith(
      otp: clean,
      otpError: () => error,
      errorMessage: () => null,
    );
  }

  Future<void> sendOtp() async {
    if (state.phone.isEmpty || state.resendCooldownSec > 0 || state.isSending) {
      return;
    }

    state = state.copyWith(isSending: true, errorMessage: () => null);
    final result = await _repository.sendPhoneOtp(state.phone);

    if (result is ApiSuccess<PhoneOtpSendResponse>) {
      state = state.copyWith(
        isSending: false,
        devOtp: () => kDebugMode ? result.data.otp : null,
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
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (state.resendCooldownSec <= 1) {
        timer.cancel();
        state = state.copyWith(resendCooldownSec: 0);
      } else {
        state = state.copyWith(resendCooldownSec: state.resendCooldownSec - 1);
      }
    });
  }

  Future<bool> verify([String? otpOverride]) async {
    final otp = (otpOverride ?? state.otp).trim();
    if (otp.length != 6 || !_digitsRegExp.hasMatch(otp)) {
      state = state.copyWith(
        otpError: () => 'OTP must be exactly 6 digits.',
      );
      return false;
    }
    if (state.isVerifying) return false;

    state = state.copyWith(otp: otp, isVerifying: true, errorMessage: () => null);
    final result = await _repository.confirmPhoneOtp(state.phone, otp);

    if (result is ApiSuccess<VerificationResponse>) {
      if (result.data.verified) {
        _cooldownTimer?.cancel();
        state = state.copyWith(isVerifying: false, isVerified: true);
        return true;
      }
      state = state.copyWith(
        isVerifying: false,
        isVerified: false,
        errorMessage: () => result.data.message ?? 'Invalid or expired OTP.',
      );
      return false;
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

/// Verify Phone Page matching web OTP verification step & auto-submit UX.
class VerifyPhonePage extends ConsumerWidget {
  const VerifyPhonePage({super.key, required this.phone});

  final String phone;

  Future<void> _submitAndFinish(
    BuildContext context,
    VerifyPhoneController controller, [
    String? overrideOtp,
  ]) async {
    final ok = await controller.verify(overrideOtp);
    if (!ok || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Account verified — log in')),
    );
    context.go(AppRoutes.parentLogin);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verifyPhoneControllerProvider(phone));
    final controller = ref.read(verifyPhoneControllerProvider(phone).notifier);

    return Scaffold(
      backgroundColor: Colors.transparent,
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
                horizontal: EklavyaSpacing.s6,
                vertical: EklavyaSpacing.s4,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AuthDebugBanner(),
                    GlassCard(
                      variant: GlassCardVariant.strong,
                      padding: const EdgeInsets.all(EklavyaSpacing.s6),
                      child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.sms_rounded,
                        size: 48,
                        color: EklavyaColors.primaryStrong,
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),
                      const Text(
                        'Enter 6-Digit OTP',
                        style: EklavyaTypography.h2,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: EklavyaSpacing.s2),
                      Text(
                        'We sent an OTP to:\n${state.phone}',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: EklavyaSpacing.s2),
                      Center(
                        child: TextButton(
                          onPressed: () => context.go(AppRoutes.parentRegister),
                          child: const Text('Change phone number'),
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      if (kDebugMode && state.devOtp != null) ...[
                        Container(
                          padding: const EdgeInsets.all(EklavyaSpacing.s3),
                          decoration: BoxDecoration(
                            color: EklavyaColors.amberBg,
                            borderRadius: EklavyaShapes.borderRadiusS,
                            border: Border.all(
                              color: EklavyaColors.warning.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              const StatusPill(
                                label: 'DEV ONLY',
                                type: StatusPillType.warning,
                              ),
                              const SizedBox(width: EklavyaSpacing.s2),
                              Expanded(
                                child: Text(
                                  'OTP: ${state.devOtp}',
                                  style: EklavyaTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: EklavyaColors.amberText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: EklavyaSpacing.s4),
                      ],

                      if (state.errorMessage != null) ...[
                        ErrorState(
                          title: 'Verification Error',
                          message: state.errorMessage!,
                        ),
                        const SizedBox(height: EklavyaSpacing.s4),
                      ],

                      OtpCodeInput(
                        label: '6-Digit OTP',
                        value: state.otp,
                        digitsOnly: true,
                        errorText: state.otpError,
                        enabled: !state.isVerifying,
                        onChanged: controller.onOtpChanged,
                        onCompleted: (otp) =>
                            _submitAndFinish(context, controller, otp),
                      ),
                      const SizedBox(height: EklavyaSpacing.s6),

                      GlassButton(
                        text: 'Confirm OTP',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        isLoading: state.isVerifying,
                        onPressed: state.isVerifying
                            ? null
                            : () => _submitAndFinish(context, controller),
                      ),
                      const SizedBox(height: EklavyaSpacing.s3),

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
                      const SizedBox(height: EklavyaSpacing.s3),

                      TextButton(
                        onPressed: () => context.go(AppRoutes.parentLogin),
                        child: const Text('Skip for now and log in'),
                      ),
                    ],
                  ),
                ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
