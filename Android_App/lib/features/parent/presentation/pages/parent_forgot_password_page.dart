import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../auth/presentation/controllers/forgot_password_controller.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/widgets/auth_debug_banner.dart';
import '../widgets/otp_code_input.dart';

/// 2-step Parent/Student Forgot Password Page wired to `/api/auth/password/forgot`
/// (and `/forgot/child`) matching the web recovery flow.
class ParentForgotPasswordPage extends ConsumerStatefulWidget {
  const ParentForgotPasswordPage({super.key, this.isStudent = false});

  final bool isStudent;

  @override
  ConsumerState<ParentForgotPasswordPage> createState() =>
      _ParentForgotPasswordPageState();
}

class _ParentForgotPasswordPageState
    extends ConsumerState<ParentForgotPasswordPage> {
  static final RegExp _emailRegExp =
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');

  String _email = '';
  String? _emailError;
  String _code = '';
  String? _codeError;
  String _newPassword = '';
  String? _passwordError;
  String _confirmPassword = '';
  String? _confirmPasswordError;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  void _onEmailChanged(String value) {
    final trimmed = value.trim();
    setState(() {
      _email = trimmed;
      if (widget.isStudent) {
        _emailError = trimmed.length >= 2
            ? null
            : 'Please enter your student username or email.';
      } else {
        _emailError = _emailRegExp.hasMatch(trimmed)
            ? null
            : 'Please enter a valid email address.';
      }
    });
  }

  void _onCodeChanged(String value) {
    final clean = value.trim().toUpperCase();
    setState(() {
      _code = clean;
      _codeError = clean.isNotEmpty && clean.length != 6
          ? 'Reset code must be 6 characters.'
          : null;
    });
  }

  void _onNewPasswordChanged(String value) {
    setState(() {
      _newPassword = value;
      _passwordError = value.length < 8
          ? 'Password must be at least 8 characters long.'
          : null;
      if (_confirmPassword.isNotEmpty) {
        _confirmPasswordError =
            _confirmPassword == value ? null : 'Passwords do not match.';
      }
    });
  }

  void _onConfirmPasswordChanged(String value) {
    setState(() {
      _confirmPassword = value;
      _confirmPasswordError =
          value == _newPassword ? null : 'Passwords do not match.';
    });
  }

  Future<void> _submitEmailStep(ForgotPasswordController controller) async {
    _onEmailChanged(_email);
    if (_emailError != null || _email.isEmpty) return;
    await controller.requestResetCode(_email);
  }

  Future<void> _submitResetStep(ForgotPasswordController controller) async {
    _onCodeChanged(_code);
    _onNewPasswordChanged(_newPassword);
    _onConfirmPasswordChanged(_confirmPassword);
    if (_code.length != 6) {
      setState(() => _codeError = 'Reset code must be 6 characters.');
      return;
    }
    if (_passwordError != null || _confirmPasswordError != null) return;

    await controller.confirmReset(
      code: _code,
      newPassword: _newPassword,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = widget.isStudent
        ? childForgotPasswordControllerProvider
        : forgotPasswordControllerProvider;
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(widget.isStudent ? 'Reset Student Password' : 'Reset Password'),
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
                      child: switch (state.step) {
                        ForgotPasswordStep.enterEmail =>
                          _buildEmailStep(state, controller),
                        ForgotPasswordStep.enterCodeAndPassword =>
                          _buildResetStep(state, controller),
                        ForgotPasswordStep.done =>
                          _buildDoneStep(context, state),
                      },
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

  Widget _buildEmailStep(
    ForgotPasswordState state,
    ForgotPasswordController controller,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.lock_reset_rounded,
          size: 48,
          color: EklavyaColors.primaryStrong,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        const Text(
          'Forgot Your Password?',
          style: EklavyaTypography.h2,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        Text(
          widget.isStudent
              ? 'Enter your student username or email and we will send a 6-character reset code to your linked parent’s email.'
              : 'Enter your registered parent email and we will send a 6-character reset code.',
          style: EklavyaTypography.bodySmall.copyWith(
            color: EklavyaColors.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s6),
        if (state.error != null) ...[
          ErrorState(
            title: 'Reset Request Failed',
            message: state.error!.message,
          ),
          const SizedBox(height: EklavyaSpacing.s4),
        ],
        GlassTextField(
          label: widget.isStudent ? 'Student Username or Email' : 'Email Address',
          hint: widget.isStudent ? 'e.g. aarav_jee2026' : 'e.g. rajesh@example.com',
          prefixIcon: widget.isStudent ? Icons.person_outline_rounded : Icons.email_outlined,
          keyboardType: widget.isStudent ? TextInputType.text : TextInputType.emailAddress,
          errorText: _emailError,
          onChanged: _onEmailChanged,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitEmailStep(controller),
        ),
        const SizedBox(height: EklavyaSpacing.s6),
        GlassButton(
          text: 'Send Reset Code',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          isLoading: state.isSubmitting,
          onPressed: state.isSubmitting
              ? null
              : () => _submitEmailStep(controller),
        ),
        const SizedBox(height: EklavyaSpacing.s3),
        TextButton(
          onPressed: () => context.go(
            widget.isStudent ? AppRoutes.childLogin : AppRoutes.parentLogin,
          ),
          child: const Text('Back to Login'),
        ),
      ],
    );
  }

  Widget _buildResetStep(
    ForgotPasswordState state,
    ForgotPasswordController controller,
  ) {
    return Column(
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
          'Enter Reset Code',
          style: EklavyaTypography.h2,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        Text(
          widget.isStudent
              ? 'Reset code sent to linked parent email for ${state.email}'
              : 'Reset code sent to ${state.email}',
          style: EklavyaTypography.bodySmall.copyWith(
            color: EklavyaColors.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
        Center(
          child: TextButton(
            onPressed: controller.backToEmailStep,
            child: Text(widget.isStudent ? 'Change username' : 'Change email'),
          ),
        ),
        const SizedBox(height: EklavyaSpacing.s3),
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
        if (state.error != null) ...[
          ErrorState(
            title: 'Reset Failed',
            message: state.error!.message,
          ),
          const SizedBox(height: EklavyaSpacing.s4),
        ],
        OtpCodeInput(
          label: '6-Character Reset Code',
          value: _code,
          errorText: _codeError,
          enabled: !state.isSubmitting,
          onChanged: _onCodeChanged,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        GlassTextField(
          label: 'New Password',
          hint: 'Minimum 8 characters',
          prefixIcon: Icons.lock_outline_rounded,
          obscureText: _obscureNew,
          suffixIcon: IconButton(
            icon: Icon(
              _obscureNew
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 20,
              color: EklavyaColors.textSecondary,
            ),
            onPressed: () => setState(() => _obscureNew = !_obscureNew),
          ),
          errorText: _passwordError,
          onChanged: _onNewPasswordChanged,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        GlassTextField(
          label: 'Confirm Password',
          hint: 'Re-enter new password',
          prefixIcon: Icons.lock_reset_rounded,
          obscureText: _obscureConfirm,
          suffixIcon: IconButton(
            icon: Icon(
              _obscureConfirm
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 20,
              color: EklavyaColors.textSecondary,
            ),
            onPressed: () =>
                setState(() => _obscureConfirm = !_obscureConfirm),
          ),
          errorText: _confirmPasswordError,
          onChanged: _onConfirmPasswordChanged,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submitResetStep(controller),
        ),
        const SizedBox(height: EklavyaSpacing.s6),
        GlassButton(
          text: 'Confirm Reset',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          isLoading: state.isSubmitting,
          onPressed: state.isSubmitting
              ? null
              : () => _submitResetStep(controller),
        ),
        const SizedBox(height: EklavyaSpacing.s3),
        GlassButton(
          text: state.resendInSeconds > 0
              ? 'Resend Code (${state.resendInSeconds}s)'
              : 'Resend Code',
          variant: GlassButtonVariant.secondary,
          fullWidth: true,
          isLoading: state.isSubmitting,
          onPressed: state.canResend ? controller.resendCode : null,
        ),
      ],
    );
  }

  Widget _buildDoneStep(BuildContext context, ForgotPasswordState state) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const StatusPill(
          label: 'Password Updated',
          type: StatusPillType.success,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        const Icon(
          Icons.check_circle_outline_rounded,
          size: 56,
          color: EklavyaColors.success,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        const Text(
          'Password Reset Complete',
          style: EklavyaTypography.h2,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        Text(
          state.successMessage ?? 'Your password has been reset successfully.',
          style: EklavyaTypography.bodySmall.copyWith(
            color: EklavyaColors.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s6),
        GlassButton(
          text: 'Back to Login',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          icon: Icons.login_rounded,
          onPressed: () => context.go(
            widget.isStudent ? AppRoutes.childLogin : AppRoutes.parentLogin,
          ),
        ),
      ],
    );
  }
}
