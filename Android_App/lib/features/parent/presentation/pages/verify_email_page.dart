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

/// State for email verification screen.
class VerifyEmailState {
  const VerifyEmailState({
    required this.email,
    this.code = '',
    this.codeError,
    this.isSending = false,
    this.isVerifying = false,
    this.devCode,
    this.resendCooldownSec = 0,
    this.isVerified = false,
    this.errorMessage,
  });

  final String email;
  final String code;
  final String? codeError;
  final bool isSending;
  final bool isVerifying;
  final String? devCode;
  final int resendCooldownSec;
  final bool isVerified;
  final String? errorMessage;

  VerifyEmailState copyWith({
    String? email,
    String? code,
    String? Function()? codeError,
    bool? isSending,
    bool? isVerifying,
    String? Function()? devCode,
    int? resendCooldownSec,
    bool? isVerified,
    String? Function()? errorMessage,
  }) {
    return VerifyEmailState(
      email: email ?? this.email,
      code: code ?? this.code,
      codeError: codeError != null ? codeError() : this.codeError,
      isSending: isSending ?? this.isSending,
      isVerifying: isVerifying ?? this.isVerifying,
      devCode: devCode != null ? devCode() : this.devCode,
      resendCooldownSec: resendCooldownSec ?? this.resendCooldownSec,
      isVerified: isVerified ?? this.isVerified,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller for email verification.
class VerifyEmailController extends StateNotifier<VerifyEmailState> {
  VerifyEmailController({
    required String email,
    required dynamic repository,
  })  : _repository = repository,
        super(VerifyEmailState(email: email)) {
    sendCode();
  }

  final dynamic _repository;
  Timer? _cooldownTimer;

  void onCodeChanged(String value) {
    final clean = value.trim().toUpperCase();
    String? error;
    if (clean.isNotEmpty && clean.length != 6) {
      error = 'Verification code must be exactly 6 characters.';
    }
    state = state.copyWith(
      code: clean,
      codeError: () => error,
      errorMessage: () => null,
    );
  }

  Future<void> sendCode() async {
    if (state.email.isEmpty || state.resendCooldownSec > 0 || state.isSending) {
      return;
    }

    state = state.copyWith(isSending: true, errorMessage: () => null);
    final result = await _repository.sendEmailCode(state.email);

    if (result is ApiSuccess<EmailVerificationSendResponse>) {
      state = state.copyWith(
        isSending: false,
        devCode: () => kDebugMode ? result.data.code : null,
        resendCooldownSec: 60,
      );
      _startCooldown();
    } else if (result is ApiFailure<EmailVerificationSendResponse>) {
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

  Future<bool> verify([String? codeOverride]) async {
    final code = (codeOverride ?? state.code).trim().toUpperCase();
    if (code.length != 6) {
      state = state.copyWith(
        codeError: () => 'Verification code must be 6 alphanumeric characters.',
      );
      return false;
    }
    if (state.isVerifying) return false;

    state = state.copyWith(
      code: code,
      isVerifying: true,
      errorMessage: () => null,
    );
    final result = await _repository.confirmEmailCode(state.email, code);

    if (result is ApiSuccess<VerificationResponse>) {
      if (result.data.verified) {
        _cooldownTimer?.cancel();
        state = state.copyWith(isVerifying: false, isVerified: true);
        return true;
      }
      state = state.copyWith(
        isVerifying: false,
        isVerified: false,
        errorMessage: () =>
            result.data.message ?? 'Invalid or expired verification code.',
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

final verifyEmailControllerProvider = StateNotifierProvider.autoDispose
    .family<VerifyEmailController, VerifyEmailState, String>((ref, email) {
  final repo = ref.watch(parentRepositoryProvider);
  return VerifyEmailController(email: email, repository: repo);
});

/// Verify Email Page matching web wizard verification step & auto-submit UX.
class VerifyEmailPage extends ConsumerWidget {
  const VerifyEmailPage({
    super.key,
    required this.email,
    this.phone = '',
  });

  final String email;
  final String phone;

  String _maskEmail(String raw) {
    if (!raw.contains('@')) return raw;
    final parts = raw.split('@');
    final name = parts[0];
    final domain = parts[1];
    if (name.length <= 2) return '$name***@$domain';
    return '${name[0]}***${name[name.length - 1]}@$domain';
  }

  Future<void> _submitAndProceed(
    BuildContext context,
    VerifyEmailController controller, [
    String? overrideCode,
  ]) async {
    final ok = await controller.verify(overrideCode);
    if (!ok || !context.mounted) return;

    if (phone.trim().isNotEmpty) {
      context.go(
        Uri(
          path: AppRoutes.parentVerifyPhone,
          queryParameters: {'phone': phone.trim()},
        ).toString(),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account verified — log in')),
      );
      context.go(AppRoutes.parentLogin);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verifyEmailControllerProvider(email));
    final controller = ref.read(verifyEmailControllerProvider(email).notifier);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Verify Email'),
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
                        Icons.mark_email_read_rounded,
                        size: 48,
                        color: EklavyaColors.primaryStrong,
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),
                      const Text(
                        'Check Your Email',
                        style: EklavyaTypography.h2,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: EklavyaSpacing.s2),
                      Text(
                        'We sent a 6-character verification code to:\n${_maskEmail(state.email)}',
                        style: EklavyaTypography.bodySmall.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: EklavyaSpacing.s2),
                      Center(
                        child: TextButton(
                          onPressed: () => context.go(AppRoutes.parentRegister),
                          child: const Text('Change email'),
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.s4),

                      if (kDebugMode && state.devCode != null) ...[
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
                                  'Code: ${state.devCode}',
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
                        label: '6-Character Code',
                        value: state.code,
                        errorText: state.codeError,
                        enabled: !state.isVerifying,
                        onChanged: controller.onCodeChanged,
                        onCompleted: (code) =>
                            _submitAndProceed(context, controller, code),
                      ),
                      const SizedBox(height: EklavyaSpacing.s6),

                      GlassButton(
                        text: 'Verify Email',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        isLoading: state.isVerifying,
                        onPressed: state.isVerifying
                            ? null
                            : () => _submitAndProceed(context, controller),
                      ),
                      const SizedBox(height: EklavyaSpacing.s3),

                      GlassButton(
                        text: state.resendCooldownSec > 0
                            ? 'Resend Code (${state.resendCooldownSec}s)'
                            : 'Resend Code',
                        variant: GlassButtonVariant.secondary,
                        fullWidth: true,
                        isLoading: state.isSending,
                        onPressed: state.resendCooldownSec > 0 || state.isSending
                            ? null
                            : controller.sendCode,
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
