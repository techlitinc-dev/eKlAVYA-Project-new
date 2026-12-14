import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';
import '../tokens/motion.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

enum GlassButtonKind {
  primary,
  secondary,
  ghost,
  danger,
}

typedef GlassButtonVariant = GlassButtonKind;

/// Accessible glass button component supporting primary, secondary, ghost, and danger kinds.
/// Enforces a minimum 48 logical-pixel touch target per WCAG guidelines.
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    this.label = '',
    this.text,
    this.onPressed,
    this.kind = GlassButtonKind.primary,
    this.variant,
    this.icon,
    this.isLoading = false,
    this.loading = false,
    this.isEnabled = true,
    this.enabled = true,
    this.isFullWidth = false,
    this.fullWidth,
  });

  final String label;
  final String? text;
  final VoidCallback? onPressed;
  final GlassButtonKind kind;
  final GlassButtonKind? variant;
  final IconData? icon;
  final bool isLoading;
  final bool loading;
  final bool isEnabled;
  final bool enabled;
  final bool isFullWidth;
  final bool? fullWidth;

  String get effectiveLabel => text ?? label;
  GlassButtonKind get effectiveKind => variant ?? kind;
  bool get effectiveFullWidth => fullWidth ?? isFullWidth;

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _isPressed = false;
  bool _isFocused = false;

  bool get _effectiveLoading => widget.isLoading || widget.loading;
  bool get _effectiveEnabled =>
      widget.isEnabled && widget.enabled && !_effectiveLoading && widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final enabled = _effectiveEnabled;
    final duration = GlassCapabilities.getDuration(context, EklavyaMotion.motionFast);

    Color bg;
    Color border;
    Color text;

    switch (widget.effectiveKind) {
      case GlassButtonKind.primary:
        bg = enabled ? EklavyaColors.primary : EklavyaColors.primary.withAlpha(0x60);
        border = enabled ? EklavyaColors.primaryVariant : EklavyaColors.primaryVariant.withAlpha(0x40);
        text = enabled ? EklavyaColors.textPrimary : EklavyaColors.textDisabled;
      case GlassButtonKind.secondary:
        bg = enabled ? EklavyaColors.glassSurfaceStrong : EklavyaColors.glassSurface;
        border = enabled ? EklavyaColors.primaryVariant : EklavyaColors.glassBorder.withAlpha(0x20);
        text = enabled ? EklavyaColors.textPrimary : EklavyaColors.textDisabled;
      case GlassButtonKind.ghost:
        bg = enabled ? Colors.transparent : Colors.transparent;
        border = enabled ? EklavyaColors.glassBorder : EklavyaColors.glassBorder.withAlpha(0x20);
        text = enabled ? EklavyaColors.primaryVariant : EklavyaColors.textDisabled;
      case GlassButtonKind.danger:
        bg = enabled ? EklavyaColors.error.withAlpha(0x3D) : EklavyaColors.error.withAlpha(0x1F);
        border = enabled ? EklavyaColors.error : EklavyaColors.error.withAlpha(0x40);
        text = enabled ? EklavyaColors.textPrimary : EklavyaColors.textDisabled;
    }

    if (_isPressed && enabled) {
      bg = Color.alphaBlend(EklavyaColors.pressedOverlay, bg);
    }

    Widget content;
    if (_effectiveLoading) {
      content = Semantics(
        liveRegion: true,
        label: 'Loading',
        child: SizedBox(
          width: 20.0,
          height: 20.0,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation<Color>(text),
          ),
        ),
      );
    } else {
      content = Row(
        mainAxisSize: widget.effectiveFullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: 20.0, color: text),
            const SizedBox(width: EklavyaSpacing.space2),
          ],
          Flexible(
            child: Text(
              widget.effectiveLabel,
              style: EklavyaTypography.button.copyWith(color: text),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }

    return Semantics(
      button: true,
      enabled: enabled,
      child: FocusableActionDetector(
        enabled: enabled,
        onFocusChange: (f) => setState(() => _isFocused = f),
        child: GestureDetector(
          onTapDown: enabled ? (_) => setState(() => _isPressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _isPressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _isPressed = false) : null,
          onTap: enabled ? widget.onPressed : null,
          child: AnimatedContainer(
            duration: duration,
            constraints: const BoxConstraints(
              minHeight: EklavyaSpacing.minTouchTarget,
              minWidth: EklavyaSpacing.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.space4,
              vertical: EklavyaSpacing.space3,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: EklavyaShapes.borderRadiusM,
              border: Border.all(
                color: _isFocused ? EklavyaColors.focusRing : border,
                width: _isFocused ? 2.0 : 1.0,
              ),
              boxShadow: enabled
                  ? const [
                      BoxShadow(
                        color: EklavyaColors.shadow,
                        offset: Offset(0, EklavyaShapes.elevationMedium),
                        blurRadius: EklavyaShapes.elevationMedium * 2,
                      ),
                    ]
                  : null,
            ),
            child: Center(
              widthFactor: widget.isFullWidth ? null : 1.0,
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// Accessible glass icon button with mandatory semantics label and 48px touch target.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    this.semanticsLabel,
    this.tooltip,
    this.onPressed,
    this.isEnabled = true,
    this.enabled = true,
    this.isLoading = false,
    this.loading = false,
  }) : assert(semanticsLabel != null || tooltip != null, 'Must provide semanticsLabel or tooltip');

  final IconData icon;
  final String? semanticsLabel;
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool isEnabled;
  final bool enabled;
  final bool isLoading;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final effectiveLabel = semanticsLabel ?? tooltip ?? '';
    final isBtnEnabled = isEnabled && enabled && !isLoading && !loading && onPressed != null;

    return Semantics(
      button: true,
      enabled: isBtnEnabled,
      label: effectiveLabel,
      child: GestureDetector(
        onTap: isBtnEnabled ? onPressed : null,
        child: Container(
          width: EklavyaSpacing.minTouchTarget,
          height: EklavyaSpacing.minTouchTarget,
          decoration: BoxDecoration(
            color: isBtnEnabled ? EklavyaColors.glassSurfaceStrong : EklavyaColors.glassSurface,
            borderRadius: EklavyaShapes.borderRadiusM,
            border: Border.all(
              color: isBtnEnabled ? EklavyaColors.glassBorder : EklavyaColors.glassBorder.withAlpha(0x20),
            ),
          ),
          child: Center(
            child: (isLoading || loading)
                ? const SizedBox(
                    width: 20.0,
                    height: 20.0,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.0,
                      valueColor: AlwaysStoppedAnimation<Color>(EklavyaColors.textPrimary),
                    ),
                  )
                : Icon(
                    icon,
                    size: 20.0,
                    color: isBtnEnabled ? EklavyaColors.textPrimary : EklavyaColors.textDisabled,
                  ),
          ),
        ),
      ),
    );
  }
}
