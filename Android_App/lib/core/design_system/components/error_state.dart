import 'package:material_ui/material_ui.dart';
import '../tokens/colors.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'glass_button.dart';

/// Error display widget with live region accessibility announcement.
///
/// Requires real endpoint error [message].
/// Never provides fabricated error reasons or fallback dummy states.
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
    return Semantics(
      liveRegion: true,
      label: '$title: $message',
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(EklavyaSpacing.space6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: EklavyaColors.error,
              ),
              const SizedBox(height: EklavyaSpacing.space4),
              Text(
                title,
                style: EklavyaTypography.h2.copyWith(
                  color: EklavyaColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: EklavyaSpacing.space2),
              Text(
                message,
                style: EklavyaTypography.body.copyWith(
                  color: EklavyaColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              if (onRetry != null) ...[
                const SizedBox(height: EklavyaSpacing.space6),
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
    );
  }
}

