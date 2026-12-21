import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design_system/glass_capabilities.dart';
import '../design_system/tokens/colors.dart';

/// Lightweight, dependency-free 1.2 s lavender celebration burst
/// (`<= 40` particles, once per trigger, disabled under reduced motion; `Task 14.1`).
class CelebrationBurst extends StatefulWidget {
  const CelebrationBurst({
    super.key,
    this.trigger = true,
    this.particleCount = 32,
  }) : assert(particleCount <= 40, 'Keep particleCount <= 40 for 60fps budget');

  final bool trigger;
  final int particleCount;

  @override
  State<CelebrationBurst> createState() => _CelebrationBurstState();
}

class _CelebrationBurstState extends State<CelebrationBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Particle> _particles;
  bool _hasPlayed = false;

  static const _palette = <Color>[
    EklavyaColors.primary,
    EklavyaColors.primaryStrong,
    EklavyaColors.secondary,
    EklavyaColors.success,
    EklavyaColors.warning,
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    final rng = math.Random(42);
    _particles = List<_Particle>.generate(widget.particleCount, (i) {
      final angle = -math.pi + rng.nextDouble() * math.pi;
      final speed = 60.0 + rng.nextDouble() * 140.0;
      return _Particle(
        angle: angle,
        speed: speed,
        radius: 3.0 + rng.nextDouble() * 3.5,
        color: _palette[i % _palette.length],
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybePlay();
  }

  @override
  void didUpdateWidget(covariant CelebrationBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.trigger && widget.trigger) {
      _hasPlayed = false;
      _maybePlay();
    }
  }

  void _maybePlay() {
    if (!widget.trigger || _hasPlayed) return;
    if (GlassCapabilities.isReducedMotion(context)) {
      _hasPlayed = true;
      _controller.stop();
      return;
    }
    _hasPlayed = true;
    _controller
      ..reset()
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (GlassCapabilities.isReducedMotion(context) || !widget.trigger) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              if (!_controller.isAnimating && _controller.value == 0.0) {
                return const SizedBox.shrink();
              }
              return CustomPaint(
                key: const Key('celebration_burst_paint'),
                painter: _BurstPainter(
                  progress: _controller.value,
                  particles: _particles,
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

class _Particle {
  const _Particle({
    required this.angle,
    required this.speed,
    required this.radius,
    required this.color,
  });

  final double angle;
  final double speed;
  final double radius;
  final Color color;
}

class _BurstPainter extends CustomPainter {
  const _BurstPainter({
    required this.progress,
    required this.particles,
  });

  final double progress;
  final List<_Particle> particles;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final origin = Offset(size.width / 2, size.height * 0.35);
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    final paint = Paint();

    for (final p in particles) {
      final dist = p.speed * progress;
      final dx = math.cos(p.angle) * dist;
      final dy = math.sin(p.angle) * dist + (90.0 * progress * progress);
      paint.color = p.color.withValues(alpha: opacity * 0.85);
      canvas.drawCircle(origin + Offset(dx, dy), p.radius, paint);
    }
  }

  @override
  bool shouldRepaint(_BurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
