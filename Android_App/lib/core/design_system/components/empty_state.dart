import 'package:material_ui/material_ui.dart';
import '../../motion/fade_rise_entrance.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'glass_button.dart';
import 'glass_card.dart';

/// Empty state widget with soft-3d pearl icon tile and optional primary CTA.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.title,
    String? message,
    String? description,
    this.actionLabel,
    this.onAction,
  }) : message = message ?? description ?? '';

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return FadeRiseEntrance(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              GlassCard(
                variant: GlassCardVariant.soft3d,
                borderRadius: EklavyaShapes.borderRadiusM,
                padding: const EdgeInsets.all(EklavyaSpacing.s4),
                child: Icon(
                  icon,
                  size: 32,
                  color: EklavyaColors.primaryStrong,
                ),
              ),
              const SizedBox(height: EklavyaSpacing.s4),
              Text(
                title,
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: EklavyaSpacing.s2),
              Text(
                message,
                style: EklavyaTypography.body.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...<Widget>[
                const SizedBox(height: EklavyaSpacing.s6),
                GlassButton(
                  label: actionLabel!,
                  onPressed: onAction,
                  kind: GlassButtonKind.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
