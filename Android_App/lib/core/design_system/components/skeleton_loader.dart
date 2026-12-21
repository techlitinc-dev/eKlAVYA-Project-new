import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';
import '../tokens/shapes.dart';

/// Shimmer skeleton loader with `glassSurfaceStrong` base and moving white 40%
/// gradient sweep; honours `MediaQuery.disableAnimations` and reduced-motion.
class SkeletonLoader extends StatefulWidget {
  const SkeletonLoader({
    super.key,
    this.width,
    this.height = 16.0,
    double? radius,
    double? borderRadius,
  }) : radius = borderRadius ?? radius ?? EklavyaShapes.s;

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonLoader> createState() => _SkeletonLoaderState();
}

class _SkeletonLoaderState extends State<SkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  void _syncAnimation() {
    final disabledByMedia = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final isReduced = disabledByMedia || GlassCapabilities.isReducedMotion(context);
    if (isReduced) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disabledByMedia = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final isReduced = disabledByMedia || GlassCapabilities.isReducedMotion(context);

    if (isReduced) {
      return Semantics(
        label: 'Loading',
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: EklavyaColors.glassSurfaceStrong,
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      );
    }

    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: EklavyaColors.glassSurfaceStrong,
              borderRadius: BorderRadius.circular(widget.radius),
              gradient: LinearGradient(
                begin: Alignment(-1.5 + (_controller.value * 3.0), -0.3),
                end: Alignment(-0.5 + (_controller.value * 3.0), 0.3),
                colors: <Color>[
                  EklavyaColors.glassSurfaceStrong,
                  Colors.white.withValues(alpha: 0.40),
                  EklavyaColors.glassSurfaceStrong,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
