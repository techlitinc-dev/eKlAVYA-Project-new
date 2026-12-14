import 'package:material_ui/material_ui.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Interactive selectable chip with glass styling and accessibility semantics.
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    this.isSelected,
    this.selected,
    this.onSelected,
    this.onDeleted,
    this.leadingIcon,
    this.isEnabled = true,
    this.enabled = true,
  });

  final String label;
  final bool? isSelected;
  final bool? selected;
  final ValueChanged<bool>? onSelected;
  final VoidCallback? onDeleted;
  final IconData? leadingIcon;
  final bool isEnabled;
  final bool enabled;

  bool get _effectiveSelected => isSelected ?? selected ?? false;
  bool get _effectiveEnabled => isEnabled && enabled && (onSelected != null || onDeleted != null);

  @override
  Widget build(BuildContext context) {
    final sel = _effectiveSelected;
    final en = _effectiveEnabled;

    final bg = sel
        ? EklavyaColors.primary.withAlpha(0x3D) // 24% primary
        : (en ? EklavyaColors.glassSurfaceStrong : EklavyaColors.glassSurface);

    final border = sel
        ? EklavyaColors.primaryVariant
        : (en ? EklavyaColors.glassBorder : EklavyaColors.glassBorder.withAlpha(0x20));

    final textColor = en
        ? EklavyaColors.textPrimary
        : EklavyaColors.textDisabled;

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
            horizontal: EklavyaSpacing.space3,
            vertical: EklavyaSpacing.space1,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: EklavyaShapes.borderRadiusS,
            border: Border.all(color: border, width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (sel) ...[
                Icon(Icons.check, size: 16.0, color: textColor),
                const SizedBox(width: EklavyaSpacing.space1),
              ] else if (leadingIcon != null) ...[
                Icon(leadingIcon, size: 16.0, color: textColor),
                const SizedBox(width: EklavyaSpacing.space1),
              ],
              Text(
                label,
                style: EklavyaTypography.bodySmall.copyWith(
                  color: textColor,
                  fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (onDeleted != null) ...[
                const SizedBox(width: EklavyaSpacing.space1),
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

/// Filter chip variant with clear/delete affordance and accessible semantics.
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
  bool get _effectiveEnabled => isEnabled && enabled && (onSelected != null || onDeleted != null);

  @override
  Widget build(BuildContext context) {
    final sel = _effectiveSelected;
    final en = _effectiveEnabled;

    final bg = sel
        ? EklavyaColors.primary.withAlpha(0x3D)
        : (en ? EklavyaColors.glassSurfaceStrong : EklavyaColors.glassSurface);

    final border = sel
        ? EklavyaColors.primaryVariant
        : (en ? EklavyaColors.glassBorder : EklavyaColors.glassBorder.withAlpha(0x20));

    final textColor = en
        ? EklavyaColors.textPrimary
        : EklavyaColors.textDisabled;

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
            horizontal: EklavyaSpacing.space3,
            vertical: EklavyaSpacing.space1,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: EklavyaShapes.borderRadiusS,
            border: Border.all(color: border, width: 1.0),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: EklavyaTypography.bodySmall.copyWith(
                  color: textColor,
                  fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (onDeleted != null) ...[
                const SizedBox(width: EklavyaSpacing.space1),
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
