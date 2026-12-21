import 'package:material_ui/material_ui.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Filter chip variant with clear/delete affordance and Light Lavender tokens.
class GlassFilterChip extends StatelessWidget {
  const GlassFilterChip({
    super.key,
    required this.label,
    this.isSelected,
    this.selected,
    this.onSelected,
    this.onDeleted,
    this.isEnabled = true,
    this.enabled = true,
  });

  final String label;
  final bool? isSelected;
  final bool? selected;
  final ValueChanged<bool>? onSelected;
  final VoidCallback? onDeleted;
  final bool isEnabled;
  final bool enabled;

  bool get _effectiveSelected => isSelected ?? selected ?? false;
  bool get _effectiveEnabled =>
      isEnabled && enabled && (onSelected != null || onDeleted != null);

  @override
  Widget build(BuildContext context) {
    final sel = _effectiveSelected;
    final en = _effectiveEnabled;

    final bg = sel
        ? EklavyaColors.primary.withValues(alpha: 0.12)
        : EklavyaColors.glassSurface;

    final border = sel
        ? EklavyaColors.primaryStrong
        : (en
            ? EklavyaColors.glassBorder
            : EklavyaColors.glassBorder.withValues(alpha: 0.20));

    final textColor = !en
        ? EklavyaColors.textDisabled
        : (sel ? EklavyaColors.primaryStrong : EklavyaColors.textSecondary);

    return Semantics(
      button: true,
      selected: sel,
      enabled: en,
      label: label,
      child: GestureDetector(
        onTap: en && onSelected != null ? () => onSelected!(!sel) : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36.0),
          padding: const EdgeInsets.symmetric(
            horizontal: EklavyaSpacing.s3,
            vertical: EklavyaSpacing.s1,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: EklavyaShapes.borderRadiusChip,
            border: Border.all(color: border, width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                label,
                style: EklavyaTypography.bodySmall.copyWith(
                  color: textColor,
                  fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (onDeleted != null) ...<Widget>[
                const SizedBox(width: EklavyaSpacing.s1),
                GestureDetector(
                  onTap: en ? onDeleted : null,
                  child: Icon(
                    Icons.close,
                    size: 16.0,
                    color: textColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
