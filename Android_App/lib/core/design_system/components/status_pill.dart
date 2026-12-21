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
        EklavyaStatus.scheduled => EklavyaColors.primaryStrong,
        EklavyaStatus.inProgress => EklavyaColors.secondary,
        EklavyaStatus.completed => EklavyaColors.success,
        EklavyaStatus.failed => EklavyaColors.error,
        EklavyaStatus.pending => EklavyaColors.warning,
        EklavyaStatus.info => EklavyaColors.primaryStrong,
      };

  IconData get icon => switch (this) {
        EklavyaStatus.scheduled => Icons.schedule_outlined,
        EklavyaStatus.inProgress => Icons.play_arrow_rounded,
        EklavyaStatus.completed => Icons.check_circle_outline_rounded,
        EklavyaStatus.failed => Icons.error_outline_rounded,
        EklavyaStatus.pending => Icons.hourglass_top_rounded,
        EklavyaStatus.info => Icons.info_outline_rounded,
      };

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

/// Category types for status pill styling matching web StatusPill.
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
    final effective = effectiveStatus;
    final bool isNeutral = type == StatusPillType.neutral;

    final Color bg;
    final Color border;
    final Color textColor;
    final IconData iconData;

    if (isNeutral) {
      bg = EklavyaColors.glassSurfaceStrong;
      border = EklavyaColors.glassBorder;
      textColor = EklavyaColors.textSecondary;
      iconData = Icons.label_outline_rounded;
    } else {
      switch (effective) {
        case EklavyaStatus.completed:
          bg = EklavyaColors.emeraldBg;
          border = EklavyaColors.success;
          textColor = EklavyaColors.emeraldText;
        case EklavyaStatus.pending:
          bg = EklavyaColors.amberBg;
          border = EklavyaColors.warning;
          textColor = EklavyaColors.amberText;
        case EklavyaStatus.failed:
          bg = EklavyaColors.roseBg;
          border = EklavyaColors.error;
          textColor = EklavyaColors.roseText;
        case EklavyaStatus.inProgress:
          bg = EklavyaColors.secondary.withValues(alpha: 0.12);
          border = EklavyaColors.secondary;
          textColor = EklavyaColors.secondary;
        case EklavyaStatus.scheduled:
        case EklavyaStatus.info:
          bg = EklavyaColors.primary.withValues(alpha: 0.12);
          border = EklavyaColors.primaryStrong;
          textColor = EklavyaColors.primaryStrong;
      }
      iconData = effective.icon;
    }

    return Semantics(
      label: 'Status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: EklavyaSpacing.s2,
          vertical: EklavyaSpacing.s1,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: EklavyaShapes.borderRadiusS,
          border: Border.all(color: border, width: 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              iconData,
              size: 16.0,
              color: textColor,
            ),
            const SizedBox(width: EklavyaSpacing.s1),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EklavyaTypography.caption.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
