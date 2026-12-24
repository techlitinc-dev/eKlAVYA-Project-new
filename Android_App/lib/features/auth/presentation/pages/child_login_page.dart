import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design_system/components/error_state.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/glass_text_field.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../controllers/child_login_controller.dart';
import '../widgets/auth_debug_banner.dart';

/// Screen for child/student login per Phase 07 text.md §10.1.
class ChildLoginPage extends ConsumerStatefulWidget {
  const ChildLoginPage({super.key});

  @override
  ConsumerState<ChildLoginPage> createState() => _ChildLoginPageState();
}

class _ChildLoginPageState extends ConsumerState<ChildLoginPage> {
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(childLoginControllerProvider);
    final controller = ref.read(childLoginControllerProvider.notifier);

    // Navigate to child dashboard on real authentication success
    ref.listen<ChildLoginState>(childLoginControllerProvider, (_, next) {
      if (next.isSuccess && next.isStudent) {
        context.go(AppRoutes.childDashboard);
      }
    });

    if (state.isMaintenanceMode) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Student Sign-In'),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: GlassBackground(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(EklavyaSpacing.s6),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: GlassCard(
                    variant: GlassCardVariant.strong,
                    padding: const EdgeInsets.all(EklavyaSpacing.s6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const StatusPill(
                          label: 'Maintenance Mode',
                          type: StatusPillType.warning,
                        ),
                        const SizedBox(height: EklavyaSpacing.s5),
                        const Icon(
                          Icons.engineering_rounded,
                          size: 56,
                          color: EklavyaColors.warning,
                        ),
                        const SizedBox(height: EklavyaSpacing.s4),
                        const Text(
                          'Scheduled Maintenance',
                          style: EklavyaTypography.h2,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: EklavyaSpacing.s2),
                        Text(
                          state.maintenanceMessage ??
                              'eKlAVYA is temporarily unavailable for scheduled maintenance. Please check back shortly.',
                          style: EklavyaTypography.bodySmall.copyWith(
                            color: EklavyaColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: EklavyaSpacing.s6),
                        GlassButton(
                          text: 'Try Again',
                          variant: GlassButtonVariant.primary,
                          fullWidth: true,
                          onPressed: controller.exitMaintenanceMode,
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Sign-In'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to Role Selection',
          onPressed: () => context.go(AppRoutes.parentWelcome),
        ),
      ),
      body: GlassBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.space4,
              vertical: EklavyaSpacing.space6,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AuthDebugBanner(),
                // Header badge
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: EklavyaColors.primary.withAlpha(0x28),
                      border: Border.all(
                        color: EklavyaColors.primary,
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.school_rounded,
                      color: EklavyaColors.primaryVariant,
                      size: 38,
                    ),
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space4),
                Text(
                  'Welcome Back!',
                  style: EklavyaTypography.h1.copyWith(
                    color: EklavyaColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: EklavyaSpacing.space1),
                Text(
                  'Sign in with the student account credentials set up by your parent.',
                  style: EklavyaTypography.bodySmall.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: EklavyaSpacing.space6),

                // Error State Banner
                if (state.errorMessage != null) ...[
                  ErrorState(
                    title: 'Sign-In Failed',
                    message: state.errorMessage!,
                  ),
                  const SizedBox(height: EklavyaSpacing.space4),
                ],

                // Form GlassCard
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GlassTextField(
                        key: const Key('child_login_name_field'),
                        label: 'Student Name (Optional)',
                        hintText: 'e.g. Aarav Sharma',
                        controller: _nameController,
                        prefixIcon: const Icon(Icons.badge_outlined),
                        onChanged: controller.onStudentNameChanged,
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassTextField(
                        key: const Key('child_login_username_field'),
                        label: 'Student Email or Username',
                        hintText: 'e.g. aarav_jee2026 or rohan@eklavya.ai',
                        controller: _usernameController,
                        errorText: state.usernameError,
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        onChanged: controller.onUsernameChanged,
                      ),
                      const SizedBox(height: EklavyaSpacing.space4),
                      GlassTextField(
                        key: const Key('child_login_password_field'),
                        label: 'Password',
                        hintText: 'Enter student password',
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        errorText: state.passwordError,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: EklavyaColors.textSecondary,
                          ),
                          tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                        onChanged: controller.onPasswordChanged,
                      ),
                      const SizedBox(height: EklavyaSpacing.space3),
                      Text(
                        'Duplicate student names are allowed; your email or username uniquely identifies your account.',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const Key('child_login_forgot_password_link'),
                          onPressed: () =>
                              context.push(AppRoutes.childForgotPassword),
                          child: const Text('Forgot Password?'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: EklavyaSpacing.space6),

                // Submit Button
                GlassButton(
                  key: const Key('child_login_submit_button'),
                  text: 'Sign In as Student',
                  variant: GlassButtonVariant.primary,
                  icon: Icons.login_rounded,
                  isLoading: state.isSubmitting,
                  onPressed: state.isSubmitting
                      ? null
                      : () async {
                          await controller.submit();
                        },
                ),
                const SizedBox(height: EklavyaSpacing.space4),

                // Parent-managed hint & role selection navigation (Task 5.5)
                GlassCard(
                  padding: const EdgeInsets.all(EklavyaSpacing.space4),
                  child: Column(
                    children: [
                      Text(
                        'A parent manages this account',
                        style: EklavyaTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.w600,
                          color: EklavyaColors.textPrimary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: EklavyaSpacing.space1),
                      Text(
                        'Sharing a device? Sign out in Settings before signing in as another student.',
                        style: EklavyaTypography.caption.copyWith(
                          color: EklavyaColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: EklavyaSpacing.space2),
                      TextButton.icon(
                        key: const Key('child_login_parent_welcome_link'),
                        icon: const Icon(Icons.arrow_back_rounded, size: 16),
                        label: const Text('Back to Role Selection'),
                        onPressed: () => context.go(AppRoutes.parentWelcome),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
