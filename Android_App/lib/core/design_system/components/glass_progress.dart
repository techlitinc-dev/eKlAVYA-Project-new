import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';
import '../tokens/motion.dart';
import '../tokens/shapes.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Progress indicator supporting a linear lavender-sheen bar (`progressSheen`:
/// 200% wide gradient on a 2.8 s loop) and a circular variant.
class GlassProgress extends StatefulWidget {
  const GlassProgress({
    super.key,
    this.value,
    this.label,
    this.height = 4.0,
    this.isCircular = false,
    this.size = 36.0,
  }) : assert(
          value == null || (value >= 0.0 && value <= 1.0),
          'Value must be between 0.0 and 1.0',
        );

  const GlassProgress.circular({
    super.key,
    this.value,
    this.label,
    this.size = 36.0,
  })  : isCircular = true,
        height = 4.0,
        assert(
          value == null || (value >= 0.0 && value <= 1.0),
          'Value must be between 0.0 and 1.0',
        );

  final double? value;
  final String? label;
  final double height;
  final bool isCircular;
  final double size;

  @override
  State<GlassProgress> createState() => _GlassProgressState();
}

class _GlassProgressState extends State<GlassProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheenController;

  static const List<Color> _sheenColors = <Color>[
    EklavyaColors.primary,
    EklavyaColors.primaryMid,
    Color(0xFFC4B5FD),
    EklavyaColors.primaryMid,
    EklavyaColors.primaryStrong,
  ];

  @override
  void initState() {
    super.initState();
    _sheenController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant GlassProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final reduced = GlassCapabilities.isReducedMotion(context);
    if (reduced || widget.isCircular && widget.value != null) {
      _sheenController.stop();
    } else if (!_sheenController.isAnimating) {
      _sheenController.repeat();
    }
  }

  @override
  void dispose() {
    _sheenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isReduced = GlassCapabilities.isReducedMotion(context);
    final isIndeterminate = widget.value == null;
    final percentInt =
        widget.value != null ? (widget.value! * 100).round() : null;
    final semanticsValue = percentInt != null ? '$percentInt%' : 'In progress';

    if (widget.isCircular) {
      return Semantics(
        label: widget.label ?? 'Progress',
        value: semanticsValue,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: CircularProgressIndicator(
            value: widget.value,
            strokeWidth: 3.5,
            backgroundColor: EklavyaColors.glassSurfaceStrong,
            valueColor: const AlwaysStoppedAnimation<Color>(
              EklavyaColors.primaryMid,
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: widget.label ?? 'Progress',
      value: semanticsValue,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.label != null) ...<Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Text(
                    widget.label!,
                    overflow: TextOverflow.ellipsis,
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textSecondary,
                    ),
                  ),
                ),
                if (percentInt != null) ...<Widget>[
                  const SizedBox(width: EklavyaSpacing.s2),
                  Text(
                    '$percentInt%',
                    style: EklavyaTypography.caption.copyWith(
                      color: EklavyaColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: EklavyaSpacing.s1),
          ],
          Container(
            height: widget.height,
            clipBehavior: Clip.antiAlias,
            decoration: const BoxDecoration(
              color: EklavyaColors.glassSurfaceStrong,
              borderRadius: EklavyaShapes.borderRadiusChip,
            ),
            child: isIndeterminate
                ? (isReduced
                    ? Container(color: EklavyaColors.primaryMid)
                    : AnimatedBuilder(
                        animation: _sheenController,
                        builder: (context, child) {
                          return LayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.maxWidth;
                              final barWidth = width * 0.42;
                              final x = (_sheenController.value * (width + barWidth)) -
                                  barWidth;
                              return Stack(
                                children: <Widget>[
                                  Positioned(
                                    left: x,
                                    top: 0,
                                    bottom: 0,
                                    width: barWidth,
                                    child: const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: _sheenColors,
                                        ),
                                        borderRadius: EklavyaShapes.borderRadiusChip,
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
                    duration: isReduced ? Duration.zero : EklavyaMotion.base,
                    curve: EklavyaMotion.standard,
                    alignment: Alignment.centerLeft,
                    widthFactor: widget.value!.clamp(0.0, 1.0),
                    child: isReduced
                        ? Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: <Color>[
                                  EklavyaColors.primary,
                                  EklavyaColors.primaryMid,
                                  EklavyaColors.primaryStrong,
                                ],
                              ),
                            ),
                          )
                        : AnimatedBuilder(
                            animation: _sheenController,
                            builder: (context, child) {
                              final shift = 1.0 - (_sheenController.value * 2.0);
                              return DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment(-1.0 + shift, 0.0),
                                    end: Alignment(1.0 + shift, 0.0),
                                    colors: _sheenColors,
                                    stops: const <double>[
                                      0.0,
                                      0.40,
                                      0.50,
                                      0.60,
                                      1.0,
                                    ],
                                    tileMode: TileMode.mirror,
                                  ),
                                  borderRadius: EklavyaShapes.borderRadiusChip,
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
