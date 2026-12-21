import 'package:flutter/widgets.dart';
import 'glass_page_background.dart';

/// Backward-compatible alias wrapping [GlassPageBackground] with static orbs so
/// legacy feature screens inherit the Light Lavender Luxury canvas immediately
/// without impacting `pumpAndSettle()` in existing widget tests.
class GlassBackground extends StatelessWidget {
  const GlassBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassPageBackground(
      staticOrbs: true,
      child: child,
    );
  }
}
