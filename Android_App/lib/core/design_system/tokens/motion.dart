import 'package:flutter/animation.dart';

/// Animation duration and curve tokens aligned with `tokens.css` (`cubic-bezier(0.2, 0, 0, 1)`).
abstract final class EklavyaMotion {
  /// Fast transitions (micro-interactions, button presses): 150 ms
  static const Duration fast = Duration(milliseconds: 150);

  /// Base transitions (cards, expansion, chips): 250 ms
  static const Duration base = Duration(milliseconds: 250);

  /// Slow transitions (dialogs, bottom sheets, page transforms): 400 ms
  static const Duration slow = Duration(milliseconds: 400);

  /// Instant transition for reduced-motion mode
  static const Duration instant = Duration.zero;

  /// Standard easing curve: `Cubic(0.2, 0, 0, 1)`
  static const Curve standard = Cubic(0.2, 0, 0, 1);

  // Backward-compatible aliases.
  static const Duration motionFast = fast;
  static const Duration motionBase = base;
  static const Duration motionSlow = slow;
  static const Curve motionEasing = standard;
}
