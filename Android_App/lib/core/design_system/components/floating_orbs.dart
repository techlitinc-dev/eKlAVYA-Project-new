import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import '../glass_capabilities.dart';
import '../tokens/colors.dart';

/// Decorative ambient lavender orbs drifting on 7 s – 9 s sine loops.
///
/// Uses lightweight pre-blurred [MaskFilter.blur] circles instead of extra
/// [BackdropFilter] layers and honours [staticMode] plus reduced-motion
/// accessibility settings.
class FloatingOrbs extends StatefulWidget {
  const FloatingOrbs({
    super.key,
    this.staticMode = false,
  });

  /// When true, renders fixed initial positions without starting ticker loops.
  final bool staticMode;

  @override
  State<FloatingOrbs> createState() => _FloatingOrbsState();
}

class _FloatingOrbsState extends State<FloatingOrbs>
    with TickerProviderStateMixin {
  late final AnimationController _slowController;
  late final AnimationController _delayedController;

  @override
  void initState() {
    super.initState();
    _slowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    );
    _delayedController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationState();
  }

  @override
  void didUpdateWidget(covariant FloatingOrbs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.staticMode != widget.staticMode) {
      _syncAnimationState();
    }
  }

  void _syncAnimationState() {
    final reducedMotion = GlassCapabilities.isReducedMotion(context);
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (widget.staticMode || reducedMotion || !tickerEnabled) {
      _slowController.stop();
      _delayedController.stop();
      if (widget.staticMode || reducedMotion) {
        _slowController.value = 0.0;
        _delayedController.value = 0.0;
      }
    } else {
      if (!_slowController.isAnimating) {
        _slowController.repeat();
      }
      if (!_delayedController.isAnimating) {
        _delayedController.repeat();
      }
    }
  }

  @override
  void dispose() {
    _slowController.dispose();
    _delayedController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[
              _slowController,
              _delayedController,
            ]),
            builder: (BuildContext context, Widget? child) {
              return CustomPaint(
                painter: _FloatingOrbsPainter(
                  slowPhase: _slowController.value,
                  delayedPhase: _delayedController.value,
                ),
                size: Size.infinite,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _FloatingOrbsPainter extends CustomPainter {
  const _FloatingOrbsPainter({
    required this.slowPhase,
    required this.delayedPhase,
  });

  final double slowPhase;
  final double delayedPhase;

  @override
  void paint(Canvas canvas, Size size) {
    final slowDy = math.sin(slowPhase * 2 * math.pi) * 12.0;
    final delayedDy = math.sin((delayedPhase + 0.33) * 2 * math.pi) * 14.0;

    // 1. Top-left soft lavender orb (#A78BFA @ 28%)
    _drawOrb(
      canvas,
      center: Offset(size.width * 0.12, size.height * 0.08 + slowDy),
      radius: math.max(140.0, size.shortestSide * 0.36),
      color: EklavyaColors.primary.withValues(alpha: 0.28),
      blurSigma: 48.0,
    );

    // 2. Top-right pearl-lavender orb (#EADFFF @ 85%)
    _drawOrb(
      canvas,
      center: Offset(size.width * 0.92, size.height * 0.18 + delayedDy),
      radius: math.max(150.0, size.shortestSide * 0.38),
      color: EklavyaColors.softPink.withValues(alpha: 0.85),
      blurSigma: 54.0,
    );

    // 3. Bottom violet-lavender wash (#C4B5FD @ 32%)
    _drawOrb(
      canvas,
      center: Offset(size.width * 0.45, size.height * 0.92 - slowDy * 0.7),
      radius: math.max(160.0, size.shortestSide * 0.40),
      color: const Color(0xFFC4B5FD).withValues(alpha: 0.32),
      blurSigma: 56.0,
    );

    // 4. Mid-right subtle orchid accent (#D946EF @ 8%)
    _drawOrb(
      canvas,
      center: Offset(size.width * 0.78, size.height * 0.56 + delayedDy * 0.6),
      radius: math.max(96.0, size.shortestSide * 0.22),
      color: EklavyaColors.accentOrchid.withValues(alpha: 0.08),
      blurSigma: 40.0,
    );
  }

  void _drawOrb(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
    required double blurSigma,
  }) {
    final paint = Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blurSigma);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _FloatingOrbsPainter oldDelegate) {
    return oldDelegate.slowPhase != slowPhase ||
        oldDelegate.delayedPhase != delayedPhase;
  }
}
