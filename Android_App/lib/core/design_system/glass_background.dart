import 'package:flutter/widgets.dart';
import 'tokens/colors.dart';

/// Full-screen fixed 3-stop vertical gradient backdrop for the eKlAVYA application.
/// Ensures all glass surfaces have consistent background contrast.
class GlassBackground extends StatelessWidget {
  const GlassBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0.0, 0.5, 1.0],
          colors: [
            EklavyaColors.glassBgGradientStart,
            EklavyaColors.glassBgGradientMid,
            EklavyaColors.glassBgGradientEnd,
          ],
        ),
      ),
      child: child,
    );
  }
}

