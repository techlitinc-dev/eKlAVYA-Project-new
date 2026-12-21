import 'package:flutter/widgets.dart';
import 'components/floating_orbs.dart';
import 'tokens/colors.dart';

/// Signature Light Lavender Luxury canvas matching `.glass-page-bg` +
/// `.bg-abstract-grid` + `FloatingOrbs` on the web platform.
class GlassPageBackground extends StatelessWidget {
  const GlassPageBackground({
    super.key,
    required this.child,
    this.staticOrbs = false,
    this.showOrbs = true,
  });

  final Widget child;
  final bool staticOrbs;
  final bool showOrbs;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: <double>[0.0, 0.48, 1.0],
          colors: <Color>[
            EklavyaColors.glassBgGradientStart,
            EklavyaColors.glassBgGradientMid,
            EklavyaColors.glassBgGradientEnd,
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _LavenderRadialGlowsPainter(),
              ),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _DotLatticePainter(),
              ),
            ),
          ),
          if (showOrbs)
            Positioned.fill(
              child: FloatingOrbs(staticMode: staticOrbs),
            ),
          child,
        ],
      ),
    );
  }
}

class _LavenderRadialGlowsPainter extends CustomPainter {
  const _LavenderRadialGlowsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Offset.zero & size;

    // Top-left glow: #A78BFA @ 28%
    final topLeftRect = Rect.fromCenter(
      center: Offset(size.width * 0.10, -size.height * 0.05),
      width: size.width * 1.4,
      height: size.height * 0.9,
    );
    canvas.drawRect(
      fullRect,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            EklavyaColors.primary.withValues(alpha: 0.28),
            EklavyaColors.primary.withValues(alpha: 0.0),
          ],
          stops: const <double>[0.0, 0.65],
        ).createShader(topLeftRect),
    );

    // Top-right glow: #EADFFF @ 85%
    final topRightRect = Rect.fromCenter(
      center: Offset(size.width * 0.94, 0.0),
      width: size.width * 1.25,
      height: size.height * 0.9,
    );
    canvas.drawRect(
      fullRect,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            EklavyaColors.softPink.withValues(alpha: 0.85),
            EklavyaColors.softPink.withValues(alpha: 0.0),
          ],
          stops: const <double>[0.0, 0.62],
        ).createShader(topRightRect),
    );

    // Bottom glow: #C4B5FD @ 32%
    final bottomRect = Rect.fromCenter(
      center: Offset(size.width * 0.55, size.height * 1.05),
      width: size.width * 1.2,
      height: size.height * 0.9,
    );
    const softViolet = Color(0xFFC4B5FD);
    canvas.drawRect(
      fullRect,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            softViolet.withValues(alpha: 0.32),
            softViolet.withValues(alpha: 0.0),
          ],
          stops: const <double>[0.0, 0.65],
        ).createShader(bottomRect),
    );
  }

  @override
  bool shouldRepaint(covariant _LavenderRadialGlowsPainter oldDelegate) => false;
}

class _DotLatticePainter extends CustomPainter {
  const _DotLatticePainter();

  static const double _gridSpacing = 28.0;
  static const double _dotRadius = 1.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = EklavyaColors.primaryStrong.withValues(alpha: 0.055)
      ..style = PaintingStyle.fill;

    for (double y = 1.5; y < size.height; y += _gridSpacing) {
      for (double x = 1.5; x < size.width; x += _gridSpacing) {
        canvas.drawCircle(Offset(x, y), _dotRadius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotLatticePainter oldDelegate) => false;
}
