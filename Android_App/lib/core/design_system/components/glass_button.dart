import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';
import '../tokens/elevation.dart';
import '../tokens/motion.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
export 'glass_icon_button.dart';

enum GlassButtonKind {
  primary,
  secondary,
  ghost,
  danger,
}

typedef GlassButtonVariant = GlassButtonKind;

/// Accessible glass button component supporting primary (CTA gradient + glow),
/// secondary (outlined lavender), ghost, and danger kinds.
/// Disabled state uses desaturated lavender (`#EDE9FE -> #E3D9FA`, `#71648C` text).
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
  static const Color _disabledGradStart = Color(0xFFEDE9FE);
  static const Color _disabledGradEnd = Color(0xFFE3D9FA);
  static const Color _disabledTextColor = Color(0xFF71648C);

  bool _isPressed = false;
  bool _isFocused = false;

  bool get _effectiveLoading => widget.isLoading || widget.loading;
  bool get _effectiveEnabled =>
      widget.isEnabled &&
      widget.enabled &&
      !_effectiveLoading &&
      widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final enabled = _effectiveEnabled;
    final kind = widget.effectiveKind;
    final duration = GlassCapabilities.getDuration(context, EklavyaMotion.fast);

    Color? bg;
    Gradient? gradient;
    Color border;
    Color text;
    List<BoxShadow>? shadows;

    if (!enabled) {
      // Disabled buttons never turn grey — use soft desaturated lavender fill.
      gradient = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[_disabledGradStart, _disabledGradEnd],
      );
      border = EklavyaColors.glassBorder;
      text = _disabledTextColor;
      shadows = null;
    } else {
      switch (kind) {
        case GlassButtonKind.primary:
          gradient = EklavyaColors.ctaGradient;
          border = EklavyaColors.pearl.withValues(alpha: 0.50);
          text = EklavyaColors.pearl;
          shadows = EklavyaElevation.glowPurpleShadow;
        case GlassButtonKind.secondary:
          bg = EklavyaColors.glassSurfaceStrong;
          border = EklavyaColors.primaryStrong;
          text = EklavyaColors.textPrimary;
          shadows = EklavyaElevation.smShadow;
        case GlassButtonKind.ghost:
          bg = Colors.transparent;
          border = Colors.transparent;
          text = EklavyaColors.textSecondary;
          shadows = null;
        case GlassButtonKind.danger:
          bg = EklavyaColors.error.withValues(alpha: 0.10);
          border = EklavyaColors.error.withValues(alpha: 0.35);
          text = EklavyaColors.dangerText;
          shadows = null;
      }

      if (_isPressed && bg != null) {
        bg = Color.alphaBlend(EklavyaColors.pressedOverlay, bg);
      }
    }

    Widget content;
    if (_effectiveLoading) {
      content = Semantics(
        liveRegion: true,
        label: 'Loading',
        child: SizedBox(
          width: 16.0,
          height: 16.0,
          child: CircularProgressIndicator(
            strokeWidth: 2.0,
            valueColor: AlwaysStoppedAnimation<Color>(text),
          ),
        ),
      );
    } else {
      content = Row(
        mainAxisSize:
            widget.effectiveFullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (widget.icon != null) ...<Widget>[
            Icon(widget.icon, size: 18.0, color: text),
            const SizedBox(width: EklavyaSpacing.s2),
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

    final liftY = (enabled && _isPressed && kind == GlassButtonKind.primary)
        ? -1.5
        : 0.0;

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
            curve: EklavyaMotion.standard,
            transform: Matrix4.translationValues(0.0, liftY, 0.0),
            constraints: const BoxConstraints(
              minHeight: EklavyaSpacing.minTouchTarget,
              minWidth: EklavyaSpacing.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: EklavyaSpacing.s4,
              vertical: EklavyaSpacing.s3,
            ),
            decoration: BoxDecoration(
              color: gradient == null ? bg : null,
              gradient: gradient,
              borderRadius: EklavyaShapes.borderRadiusM,
              border: Border.all(
                color: _isFocused ? EklavyaColors.focusRing : border,
                width: _isFocused ? 2.0 : 1.0,
              ),
              boxShadow: shadows,
            ),
            child: Center(
              widthFactor: widget.effectiveFullWidth ? null : 1.0,
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
