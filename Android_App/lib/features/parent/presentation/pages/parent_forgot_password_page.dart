import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/components/status_pill.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../router/routes.dart';

/// Parent Forgot Password Page handling Gap #3 per Phase 05 text.md §7.5 & §12.
/// Displays an honest backend-unavailable notice with zero simulated network requests.
class ParentForgotPasswordPage extends StatelessWidget {
  const ParentForgotPasswordPage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reset Password'),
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
                    children: [
                      const StatusPill(
                        label: 'Feature Unavailable',
                        type: StatusPillType.warning,
                      ),
                      const SizedBox(height: DesignTokens.spacing24),
                      const Icon(
                        Icons.lock_reset_rounded,
                        size: 56,
                        color: DesignTokens.warningAmber,
                      ),
                      const SizedBox(height: DesignTokens.spacing16),
                      Text(
                        'Password Reset Not Available',
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: DesignTokens.textPrimaryDark,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.spacing12),
                      Text(
                        "Self-service password reset is not supported by the backend service. "
                        "Please contact platform support to recover access to your parent account.",
                        style: textTheme.bodyMedium?.copyWith(
                          color: DesignTokens.textSecondaryDark,
                          height: 1.5,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.spacing32),
                      GlassButton(
                        text: 'Back to Login',
                        variant: GlassButtonVariant.primary,
                        fullWidth: true,
                        icon: Icons.arrow_back_rounded,
                        onPressed: () => context.go(AppRoutes.parentLogin),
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

