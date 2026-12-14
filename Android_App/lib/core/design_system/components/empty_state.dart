import 'package:material_ui/material_ui.dart';
import '../tokens/colors.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'glass_button.dart';

/// Empty state widget for genuine empty endpoint results.
///
/// Requires caller-provided [title] and [message].
/// Never supplies fake fallback records.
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(EklavyaSpacing.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 48,
              color: EklavyaColors.textSecondary,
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
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: EklavyaSpacing.space6),
              GlassButton(
                label: actionLabel!,
                onPressed: onAction,
                kind: GlassButtonKind.primary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

