import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/design_system/components/glass_button.dart';
import '../../../../core/design_system/components/glass_card.dart';
import '../../../../core/design_system/glass_background.dart';
import '../../../../core/design_system/glass_capabilities.dart';
import '../../../../core/design_system/tokens/colors.dart';
import '../../../../core/design_system/tokens/elevation.dart';
import '../../../../core/design_system/tokens/motion.dart';
import '../../../../core/design_system/tokens/shapes.dart';
import '../../../../core/design_system/tokens/spacing.dart';
import '../../../../core/design_system/tokens/typography.dart';
import '../../../../router/routes.dart';
import '../../../auth/presentation/widgets/auth_debug_banner.dart';

/// Welcome / Role Selection screen matching the Light Lavender web landing.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final reducedMotion = GlassCapabilities.isReducedMotion(context);

    final content = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: EklavyaSpacing.s6,
            vertical: EklavyaSpacing.s8,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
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
                children: [
                  // Soft-3D Logo Tile with scale+fade reveal (Task 14.3)
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(
                      begin: reducedMotion ? 1.0 : 0.85,
                      end: 1.0,
                    ),
                    duration: reducedMotion
                        ? EklavyaMotion.instant
                        : EklavyaMotion.base,
                    curve: EklavyaMotion.standard,
                    builder: (context, scale, child) => Opacity(
                      opacity: scale.clamp(0.0, 1.0),
                      child: Transform.scale(scale: scale, child: child),
                    ),
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        borderRadius: EklavyaShapes.borderRadiusL,
                        gradient: EklavyaColors.ctaGradient,
                        border: Border.all(
                          color: EklavyaColors.glassHighlight,
                          width: 1.5,
                        ),
                        boxShadow: EklavyaElevation.glowPurpleShadow,
                      ),
                      child: const Icon(
                        Icons.school_rounded,
                        size: 36,
                        color: EklavyaColors.pearl,
                      ),
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.s5),

                  // Text-Gradient App Title
                  ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (bounds) =>
                        EklavyaColors.textGradientLavender.createShader(bounds),
                    child: Text(
                      'eKlAVYA',
                      style: EklavyaTypography.display.copyWith(
                        letterSpacing: 0.8,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: EklavyaSpacing.s2),
                  Text(
                    'AI Mentor for JEE & NEET Preparation',
                    style: EklavyaTypography.bodySmall.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: EklavyaSpacing.s5),

                  // Glass Feature Cards Row (Parent & Student Entry Highlights)
                  const Row(
                    children: [
                      Expanded(
                        child: _RoleHighlightCard(
                          icon: Icons.family_restroom_rounded,
                          title: 'Parent Portal',
                          subtitle: 'Track mastery, schedules & plans',
                        ),
                      ),
                      SizedBox(width: EklavyaSpacing.s3),
                      Expanded(
                        child: _RoleHighlightCard(
                          icon: Icons.auto_stories_rounded,
                          title: 'Student Prep',
                          subtitle: 'Hermes mentor, PYQs & CBT',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: EklavyaSpacing.s6),

                  // Parent Registration (Primary CTA)
                  GlassButton(
                    label: "I'm a Parent (Sign up)",
                    kind: GlassButtonKind.primary,
                    isFullWidth: true,
                    icon: Icons.person_add_rounded,
                    onPressed: () => context.go(AppRoutes.parentRegister),
                  ),
                  const SizedBox(height: EklavyaSpacing.s4),

                  // Parent Login (Secondary)
                  GlassButton(
                    label: 'Parent Log In',
                    kind: GlassButtonKind.secondary,
                    isFullWidth: true,
                    icon: Icons.login_rounded,
                    onPressed: () => context.go(AppRoutes.parentLogin),
                  ),
                  const SizedBox(height: EklavyaSpacing.s5),

                  // Divider
                  Row(
                    children: [
                      const Expanded(
                        child: Divider(color: EklavyaColors.glassBorder),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: EklavyaSpacing.s3,
                        ),
                        child: Text(
                          'OR',
                          style: EklavyaTypography.caption.copyWith(
                            color: EklavyaColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Expanded(
                        child: Divider(color: EklavyaColors.glassBorder),
                      ),
                    ],
                  ),
                  const SizedBox(height: EklavyaSpacing.s5),

                  // Child Sign-in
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
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlassBackground(
        child: reducedMotion
            ? content
            : TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.0, end: 1.0),
                duration: EklavyaMotion.base,
                curve: EklavyaMotion.standard,
                builder: (context, value, child) {
                  return Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, (1 - value) * 12.0),
                      child: child,
                    ),
                  );
                },
                child: content,
              ),
      ),
    );
  }
}

class _RoleHighlightCard extends StatelessWidget {
  const _RoleHighlightCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      variant: GlassCardVariant.well,
      padding: const EdgeInsets.all(EklavyaSpacing.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: EklavyaShapes.borderRadiusS,
              color: EklavyaColors.primary.withValues(alpha: 0.14),
            ),
            child: Icon(
              icon,
              size: 18,
              color: EklavyaColors.primaryStrong,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s2),
          Text(
            title,
            style: EklavyaTypography.bodySmall.copyWith(
              fontWeight: FontWeight.w600,
              color: EklavyaColors.textPrimary,
            ),
          ),
          const SizedBox(height: EklavyaSpacing.s1),
          Text(
            subtitle,
            style: EklavyaTypography.caption.copyWith(
              color: EklavyaColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
