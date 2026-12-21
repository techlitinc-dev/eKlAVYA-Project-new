import 'package:material_ui/material_ui.dart';
import '../../motion/fade_rise_entrance.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'glass_button.dart';
import 'glass_card.dart';

/// Error display widget with soft-3d icon tile, live region semantics, and retry CTA.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.message,
    this.title = 'Something went wrong',
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return FadeRiseEntrance(
      child: Semantics(
        liveRegion: true,
        label: '$title: $message',
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(EklavyaSpacing.s6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                GlassCard(
                  variant: GlassCardVariant.soft3d,
                  borderColor: EklavyaColors.error.withValues(alpha: 0.35),
                  borderRadius: EklavyaShapes.borderRadiusM,
                  padding: const EdgeInsets.all(EklavyaSpacing.s4),
                  child: const Icon(
                    Icons.error_outline_rounded,
                    size: 32,
                    color: EklavyaColors.error,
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
                if (onRetry != null) ...<Widget>[
                  const SizedBox(height: EklavyaSpacing.s6),
                  GlassButton(
                    label: retryLabel,
                    onPressed: onRetry,
                    kind: GlassButtonKind.secondary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
