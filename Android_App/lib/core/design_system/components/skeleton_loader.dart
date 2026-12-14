import 'package:material_ui/material_ui.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';
import '../tokens/motion.dart';
import '../tokens/shapes.dart';

/// Shimmer skeleton loader indicating in-flight data fetching.
///
/// Features:
/// - Custom width, height, and radius
/// - Strong glass surface background
/// - Animated shimmer sweep with duration [EklavyaMotion.motionSlow] * 2
/// - Static render without animation under reduced motion
/// - Accessible busy / loading semantics
class SkeletonLoader extends StatefulWidget {
  const SkeletonLoader({
    super.key,
    this.width,
    this.height = 16.0,
    double? radius,
    double? borderRadius,
  }) : radius = borderRadius ?? radius ?? EklavyaShapes.radiusS;

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonLoader> createState() => _SkeletonLoaderState();
}

class _SkeletonLoaderState extends State<SkeletonLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isReduced = GlassCapabilities.isReducedMotion(context);

    if (isReduced) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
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

    if (!_controller.isAnimating) {
      _controller.repeat();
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
                colors: const [
                  Colors.transparent,
                  Color(0x1AFFFFFF), // soft shimmer highlight
                  Colors.transparent,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
