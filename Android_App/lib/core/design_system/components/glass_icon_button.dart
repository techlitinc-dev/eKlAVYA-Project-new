import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';
import '../tokens/motion.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';

/// Accessible glass icon button with mandatory semantics label, minimum 44x44
/// (48x48 default) touch target, and [EklavyaColors.pressedOverlay] feedback.
class GlassIconButton extends StatefulWidget {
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
  }) : assert(
          semanticsLabel != null || tooltip != null,
          'Must provide semanticsLabel or tooltip',
        );

  final IconData icon;
  final String? semanticsLabel;
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool isEnabled;
  final bool enabled;
  final bool isLoading;
  final bool loading;

  @override
  State<GlassIconButton> createState() => _GlassIconButtonState();
}

class _GlassIconButtonState extends State<GlassIconButton> {
  bool _isPressed = false;

  bool get _isBtnEnabled =>
      widget.isEnabled &&
      widget.enabled &&
      !widget.isLoading &&
      !widget.loading &&
      widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final effectiveLabel = widget.semanticsLabel ?? widget.tooltip ?? '';
    final enabled = _isBtnEnabled;
    final duration = GlassCapabilities.getDuration(context, EklavyaMotion.fast);

    final baseBg =
        enabled ? EklavyaColors.glassSurfaceStrong : EklavyaColors.glassSurface;
    final bg = _isPressed && enabled
        ? Color.alphaBlend(EklavyaColors.pressedOverlay, baseBg)
        : baseBg;

    return Semantics(
      button: true,
      enabled: enabled,
      label: effectiveLabel,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _isPressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _isPressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _isPressed = false) : null,
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: duration,
          curve: EklavyaMotion.standard,
          constraints: const BoxConstraints(
            minWidth: 44.0,
            minHeight: 44.0,
          ),
          width: EklavyaSpacing.minTouchTarget,
          height: EklavyaSpacing.minTouchTarget,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: EklavyaShapes.borderRadiusM,
            border: Border.all(
              color: enabled
                  ? EklavyaColors.glassBorder
                  : EklavyaColors.glassBorder.withValues(alpha: 0.20),
            ),
          ),
          child: Center(
            child: (widget.isLoading || widget.loading)
                ? const SizedBox(
                    width: 16.0,
                    height: 16.0,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.0,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        EklavyaColors.textPrimary,
                      ),
                    ),
                  )
                : Icon(
                    widget.icon,
                    size: 20.0,
                    color: enabled
                        ? EklavyaColors.textPrimary
                        : EklavyaColors.textDisabled,
                  ),
          ),
        ),
      ),
    );
  }
}
