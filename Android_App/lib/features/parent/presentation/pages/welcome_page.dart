import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/tokens/design_tokens.dart';
import '../../../../router/routes.dart';

/// Welcome / Role Selection screen specified in Phase 05 text.md §7.1.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: GlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.spacing24,
                vertical: DesignTokens.spacing32,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: GlassCard(
                  padding: const EdgeInsets.all(DesignTokens.spacing32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Hero Icon & App Branding
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              DesignTokens.primaryTeal.withAlpha(0xCC),
                              DesignTokens.electricCyan.withAlpha(0xCC),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: DesignTokens.electricCyan.withAlpha(0x4D),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.school_rounded,
                          size: 36,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: DesignTokens.spacing24),
                      Text(
                        'eKlAVYA',
                        style: textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: DesignTokens.textPrimaryDark,
                          letterSpacing: 1.2,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.spacing8),
                      Text(
                        'AI Mentor for JEE & NEET Preparation',
                        style: textTheme.bodyMedium?.copyWith(
                          color: DesignTokens.textSecondaryDark,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: DesignTokens.spacing32),

                      // Parent Registration (Primary)
                      GlassButton(
                        label: "I'm a Parent (Sign up)",
                        kind: GlassButtonKind.primary,
                        isFullWidth: true,
                        icon: Icons.person_add_rounded,
                        onPressed: () => context.go(AppRoutes.parentRegister),
                      ),
                      const SizedBox(height: DesignTokens.spacing16),

                      // Parent Login (Secondary)
                      GlassButton(
                        label: 'Parent Log In',
                        kind: GlassButtonKind.secondary,
                        isFullWidth: true,
                        icon: Icons.login_rounded,
                        onPressed: () => context.go(AppRoutes.parentLogin),
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // Divider
                      Row(
                        children: [
                          Expanded(
                            child: Divider(
                              color: DesignTokens.borderDark.withAlpha(0x80),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: DesignTokens.spacing12,
                            ),
                            child: Text(
                              'OR',
                              style: textTheme.bodySmall?.copyWith(
                                color: DesignTokens.textSecondaryDark,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              color: DesignTokens.borderDark.withAlpha(0x80),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: DesignTokens.spacing24),

                      // Child Sign-in (Phase 07 integration destination)
                      GlassButton(
                        label: 'Child / Student Sign-in',
                        kind: GlassButtonKind.ghost,
                        isFullWidth: true,
                        icon: Icons.backpack_rounded,
                        onPressed: () => context.go(AppRoutes.loginChild),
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
