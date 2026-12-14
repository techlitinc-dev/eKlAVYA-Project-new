import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';
import '../tokens/motion.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Progress bar on strong glass surface.
///
/// Features:
/// - 4px track height on `glassSurfaceStrong`
/// - Primary color for determinate progress
/// - Secondary color for indeterminate indicator
/// - Accessible value semantics
/// - Optional accompanying text label
class GlassProgress extends StatefulWidget {
  const GlassProgress({
    super.key,
    this.value,
    this.label,
    this.height = 4.0,
  }) : assert(value == null || (value >= 0.0 && value <= 1.0), 'Value must be between 0.0 and 1.0');

  /// Determinate progress in [0.0, 1.0]. If null, renders indeterminate progress.
  final double? value;

  /// Optional caption label displayed adjacent to progress bar.
  final String? label;

  /// Height of the progress track. Default 4px per text.md §4.7.
  final double height;

  @override
  State<GlassProgress> createState() => _GlassProgressState();
}

class _GlassProgressState extends State<GlassProgress> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: EklavyaMotion.motionSlow * 3, // smooth looping indeterminate wave
    );
    if (widget.value == null) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant GlassProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == null && !_controller.isAnimating) {
      _controller.repeat();
    } else if (widget.value != null && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isReduced = GlassCapabilities.isReducedMotion(context);
    final isIndeterminate = widget.value == null;
    final percentInt = widget.value != null ? (widget.value! * 100).round() : null;
    final semanticsValue = percentInt != null ? '$percentInt%' : 'In progress';

    return Semantics(
      label: widget.label ?? 'Progress',
      value: semanticsValue,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.label != null) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.label!,
                  style: EklavyaTypography.caption.copyWith(
                    color: EklavyaColors.textSecondary,
                  ),
                ),
                if (percentInt != null)
                  Text(
                    '$percentInt%',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textPrimary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: EklavyaSpacing.space1),
          ],
          Container(
            height: widget.height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: EklavyaColors.glassSurfaceStrong,
              borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
            ),
            child: isIndeterminate
                ? (isReduced
                    ? Container(color: EklavyaColors.secondary)
                    : AnimatedBuilder(
                        animation: _controller,
                        builder: (context, child) {
                          return LayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.maxWidth;
                              final barWidth = width * 0.4;
                              final x = (_controller.value * (width + barWidth)) - barWidth;
                              return Stack(
                                children: [
                                  Positioned(
                                    left: x,
                                    top: 0,
                                    bottom: 0,
                                    width: barWidth,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: EklavyaColors.secondary,
                                        borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ))
                : AnimatedFractionallySizedBox(
                    duration: isReduced ? Duration.zero : EklavyaMotion.motionBase,
                    curve: EklavyaMotion.motionEasing,
                    alignment: Alignment.centerLeft,
                    widthFactor: widget.value!.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: EklavyaColors.primary,
                        borderRadius: BorderRadius.circular(EklavyaShapes.radiusS),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
