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
    // Send verification code on screen entry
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
    state = state.copyWith(code: clean, codeError: () => error, errorMessage: () => null);
  }

  Future<void> sendCode() async {
    if (state.email.isEmpty || state.resendCooldownSec > 0 || state.isSending) return;

    state = state.copyWith(isSending: true, errorMessage: () => null);
    final result = await _repository.sendEmailCode(state.email);

    if (result is ApiSuccess<EmailVerificationSendResponse>) {
      state = state.copyWith(
        isSending: false,
        devCode: () => result.data.code,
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
      if (state.resendCooldownSec <= 1) {
        timer.cancel();
        state = state.copyWith(resendCooldownSec: 0);
      } else {
        state = state.copyWith(resendCooldownSec: state.resendCooldownSec - 1);
      }
    });
  }

  Future<bool> verify() async {
    if (state.code.length != 6) {
      state = state.copyWith(
        codeError: () => 'Verification code must be 6 alphanumeric characters.',
      );
      return false;
    }

    state = state.copyWith(isVerifying: true, errorMessage: () => null);
    final result = await _repository.confirmEmailCode(state.email, state.code);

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

final verifyEmailControllerProvider = StateNotifierProvider.autoDispose
    .family<VerifyEmailController, VerifyEmailState, String>((ref, email) {
  final repo = ref.watch(parentRepositoryProvider);
  return VerifyEmailController(email: email, repository: repo);
});

/// Verify Email Page specified in Phase 05 text.md §7.3.
class VerifyEmailPage extends ConsumerWidget {
  const VerifyEmailPage({super.key, required this.email});

  final String email;

  String _maskEmail(String raw) {
    if (!raw.contains('@')) return raw;
    final parts = raw.split('@');
    final name = parts[0];
    final domain = parts[1];
    if (name.length <= 2) return '$name***@$domain';
    return '${name[0]}***${name[name.length - 1]}@$domain';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verifyEmailControllerProvider(email));
    final controller = ref.read(verifyEmailControllerProvider(email).notifier);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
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
                        Icons.mark_email_read_rounded,
                        size: 48,
                        color: DesignTokens.electricCyan,
                      ),
                      const SizedBox(height: DesignTokens.spacing16),
                      Text(
                        'Check Your Email',
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: DesignTokens.textPrimaryDark,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.spacing8),
                      Text(
                        'We sent a 6-character verification code to:\n${_maskEmail(state.email)}',
                        style: textTheme.bodyMedium?.copyWith(
                          color: DesignTokens.textSecondaryDark,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // DEV ONLY Code Banner (debug mode only per text.md §7.3)
                      if (kDebugMode && state.devCode != null) ...[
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
                                  'Code: ${state.devCode}',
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

                      // Error message if any
                      if (state.errorMessage != null) ...[
                        ErrorState(
                          title: 'Verification Error',
                          message: state.errorMessage!,
                        ),
                        const SizedBox(height: DesignTokens.spacing16),
                      ],

                      // Code Input
                      GlassTextField(
                        label: '6-Character Code',
                        hint: 'e.g. A3B7C9',
                        prefixIcon: Icons.security_rounded,
                        errorText: state.codeError,
                        onChanged: controller.onCodeChanged,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) async {
                          final ok = await controller.verify();
                          if (ok && context.mounted) {
                            context.go(AppRoutes.parentLogin);
                          }
                        },
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // Verify Submit Button
                      GlassButton(
                        text: 'Verify Email',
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

                      // Resend Code Button with Cooldown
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
                      const SizedBox(height: DesignTokens.spacing12),

                      // Skip for now (Simple registration option)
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
