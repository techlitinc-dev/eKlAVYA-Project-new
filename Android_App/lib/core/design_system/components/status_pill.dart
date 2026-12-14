import 'package:material_ui/material_ui.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Semantic status categories for test, schedule, and system states.
enum EklavyaStatus {
  scheduled,
  inProgress,
  completed,
  failed,
  pending,
  info;

  Color get color => switch (this) {
        EklavyaStatus.scheduled => EklavyaColors.primaryVariant,
        EklavyaStatus.inProgress => EklavyaColors.secondary,
        EklavyaStatus.completed => EklavyaColors.success,
        EklavyaStatus.failed => EklavyaColors.error,
        EklavyaStatus.pending => EklavyaColors.warning,
        EklavyaStatus.info => EklavyaColors.primaryVariant,
      };

  IconData get icon => switch (this) {
        EklavyaStatus.scheduled => Icons.schedule_outlined,
        EklavyaStatus.inProgress => Icons.play_arrow_rounded,
        EklavyaStatus.completed => Icons.check_circle_outline_rounded,
        EklavyaStatus.failed => Icons.error_outline_rounded,
        EklavyaStatus.pending => Icons.hourglass_top_rounded,
        EklavyaStatus.info => Icons.info_outline_rounded,
      };

  /// Parses backend string into an [EklavyaStatus], gracefully falling back to info for unknown values.
  static EklavyaStatus fromString(String? value) {
    if (value == null) return EklavyaStatus.info;
    return switch (value.toLowerCase().trim()) {
      'scheduled' => EklavyaStatus.scheduled,
      'in_progress' || 'active' => EklavyaStatus.inProgress,
      'completed' => EklavyaStatus.completed,
      'failed' || 'expired' || 'abandoned' => EklavyaStatus.failed,
      'pending' => EklavyaStatus.pending,
      _ => EklavyaStatus.info,
    };
  }
}

/// Category types for status pill styling.
enum StatusPillType {
  success(EklavyaStatus.completed),
  warning(EklavyaStatus.pending),
  error(EklavyaStatus.failed),
  info(EklavyaStatus.info),
  neutral(EklavyaStatus.info);

  const StatusPillType(this.status);
  final EklavyaStatus status;
}

/// Compact status pill rendering both an icon and textual label.
/// Ensures status is never communicated via color alone (text.md §1.3, §4.8).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    this.status = EklavyaStatus.info,
    this.type,
    required this.label,
  });

  final EklavyaStatus status;
  final StatusPillType? type;
  final String label;

  EklavyaStatus get effectiveStatus => type?.status ?? status;

  @override
  Widget build(BuildContext context) {
    final statusColor = effectiveStatus.color;
    // 12% alpha: 0.12 * 255 ≈ 31 (0x1F)
    final bgAlphaColor = statusColor.withAlpha(0x1F);

    return Semantics(
      label: 'Status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: EklavyaSpacing.space2,
          vertical: EklavyaSpacing.space1,
        ),
        decoration: BoxDecoration(
          color: bgAlphaColor,
          borderRadius: EklavyaShapes.borderRadiusS,
          border: Border.all(color: statusColor, width: 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              effectiveStatus.icon,
              size: 16.0,
              color: statusColor,
            ),
            const SizedBox(width: EklavyaSpacing.space1),
            Text(
              label,
              style: EklavyaTypography.caption.copyWith(
                color: EklavyaColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

