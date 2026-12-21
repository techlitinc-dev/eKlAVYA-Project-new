import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../parent/presentation/widgets/otp_code_input.dart';
import '../controllers/link_child_controller.dart';
import '../providers/child_providers.dart';

/// Parent workflow for linking an existing student account via 6-digit OTP
/// (`/parent/children/link`).
///
/// Enforces `GAP-006`: never displays, expects, or logs any server-side OTP.
class LinkChildPage extends ConsumerStatefulWidget {
  const LinkChildPage({super.key});

  @override
  ConsumerState<LinkChildPage> createState() => _LinkChildPageState();
}

class _LinkChildPageState extends ConsumerState<LinkChildPage> {
  final _identifierController = TextEditingController();

  @override
  void dispose() {
    _identifierController.dispose();
    super.dispose();
  }

  Future<void> _verifyAndFinish(
    LinkChildController controller, [
    String? overrideOtp,
  ]) async {
    final outcome = await controller.verifyOtp(overrideOtp);
    if (!mounted || outcome == null) return;

    await ref.read(childProfilesControllerProvider.notifier).refresh();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${outcome.name} linked to your account')),
    );

    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(AppRoutes.parentChildren);
      }
    } else {
      Navigator.of(context).maybePop();
    }
  }

  String _errorTitle(LinkErrorKind kind) {
    return switch (kind) {
      LinkErrorKind.studentNotFound => 'Student Not Found',
      LinkErrorKind.wrongCode => 'Invalid Verification Code',
      LinkErrorKind.expiredCode => 'Code Expired',
      LinkErrorKind.alreadyLinked => 'Already Linked',
      LinkErrorKind.rateLimited => 'Too Many Requests',
      LinkErrorKind.generic || LinkErrorKind.none => 'Linking Failed',
    };
  }

  String _errorMessage(LinkChildState state) {
    final base = state.error?.message ?? 'Could not verify student.';
    if (state.errorKind == LinkErrorKind.wrongCode &&
        state.attemptsRemaining != null &&
        !base.toLowerCase().contains('attempt')) {
      final count = state.attemptsRemaining!;
      final unit = count == 1 ? 'attempt' : 'attempts';
      return '$base ($count $unit remaining.)';
    }
    if (state.errorKind == LinkErrorKind.expiredCode &&
        !base.toLowerCase().contains('resend')) {
      return '$base Request a new code below.';
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(linkChildControllerProvider);
    final controller = ref.read(linkChildControllerProvider.notifier);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Link Existing Student'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: EklavyaSpacing.s5,
                vertical: EklavyaSpacing.s4,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: GlassCard(
                  variant: GlassCardVariant.strong,
                  padding: const EdgeInsets.all(EklavyaSpacing.s6),
                  child: switch (state.step) {
                    LinkChildStep.enterIdentifier =>
                      _buildIdentifierStep(state, controller),
                    LinkChildStep.verifyOtp ||
                    LinkChildStep.linked =>
                      _buildOtpStep(state, controller),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIdentifierStep(
    LinkChildState state,
    LinkChildController controller,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.link_rounded,
          size: 48,
          color: EklavyaColors.primaryStrong,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        const Text(
          'Link Existing Student',
          style: EklavyaTypography.h2,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        Text(
          'Enter your child’s registered username or email. A 6-digit verification code will be sent directly to the student.',
          style: EklavyaTypography.bodySmall.copyWith(
            color: EklavyaColors.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s5),
        if (state.error != null) ...[
          ErrorState(
            title: _errorTitle(state.errorKind),
            message: _errorMessage(state),
          ),
          const SizedBox(height: EklavyaSpacing.s4),
        ],
        GlassTextField(
          key: const Key('link_student_identifier_field'),
          controller: _identifierController,
          label: 'Student Username or Email',
          hint: 'e.g. aarav@example.com or aarav_jee',
          prefixIcon: Icons.alternate_email_rounded,
          keyboardType: TextInputType.emailAddress,
          isEnabled: !state.isRequestingOtp,
          errorText: state.identifierError,
          onChanged: controller.onIdentifierChanged,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => controller.requestOtp(),
        ),
        const SizedBox(height: EklavyaSpacing.s6),
        GlassButton(
          key: const Key('request_link_otp_button'),
          text: 'Send Verification Code',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          isLoading: state.isRequestingOtp,
          onPressed: state.isRequestingOtp ? null : controller.requestOtp,
        ),
      ],
    );
  }

  Widget _buildOtpStep(
    LinkChildState state,
    LinkChildController controller,
  ) {
    final target = state.challenge?.studentEmail ?? state.studentIdentifier;
    final expiresMin = state.challenge?.expiresInMinutes ?? 10;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.verified_user_rounded,
          size: 48,
          color: EklavyaColors.primaryStrong,
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        const Text(
          'Enter Student OTP',
          style: EklavyaTypography.h2,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        Text(
          'A 6-digit verification code was sent to $target (valid for $expiresMin min). Ask the student for the code.',
          style: EklavyaTypography.bodySmall.copyWith(
            color: EklavyaColors.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: EklavyaSpacing.s2),
        Center(
          child: TextButton(
            key: const Key('change_link_student_button'),
            onPressed: state.isVerifying ? null : controller.backToIdentifierStep,
            child: const Text('Change student'),
          ),
        ),
        const SizedBox(height: EklavyaSpacing.s3),
        Container(
          padding: const EdgeInsets.all(EklavyaSpacing.s3),
          decoration: BoxDecoration(
            color: EklavyaColors.glassSurface,
            borderRadius: EklavyaShapes.borderRadiusS,
            border: Border.all(color: EklavyaColors.glassBorder),
          ),
          child: Text(
            'For student privacy, the verification code is never displayed in this app.',
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: EklavyaSpacing.s4),
        if (state.error != null) ...[
          ErrorState(
            title: _errorTitle(state.errorKind),
            message: _errorMessage(state),
          ),
          const SizedBox(height: EklavyaSpacing.s4),
        ],
        OtpCodeInput(
          key: const Key('link_otp_input'),
          label: '6-Digit Verification Code',
          digitsOnly: true,
          value: state.otp,
          errorText: state.otpError,
          enabled: !state.isVerifying,
          onChanged: controller.onOtpChanged,
          onCompleted: (code) => unawaited(_verifyAndFinish(controller, code)),
        ),
        const SizedBox(height: EklavyaSpacing.s6),
        GlassButton(
          key: const Key('verify_link_otp_button'),
          text: 'Verify & Link Student',
          variant: GlassButtonVariant.primary,
          fullWidth: true,
          isLoading: state.isVerifying,
          onPressed: state.isVerifying
              ? null
              : () => unawaited(_verifyAndFinish(controller)),
        ),
        const SizedBox(height: EklavyaSpacing.s3),
        GlassButton(
          key: const Key('resend_link_otp_button'),
          text: state.resendInSeconds > 0
              ? 'Resend Code (${state.resendInSeconds}s)'
              : 'Resend Code',
          variant: GlassButtonVariant.secondary,
          fullWidth: true,
          isLoading: state.isRequestingOtp,
          onPressed: state.resendInSeconds > 0 || state.isRequestingOtp
              ? null
              : controller.resendOtp,
        ),
      ],
    );
  }
}
