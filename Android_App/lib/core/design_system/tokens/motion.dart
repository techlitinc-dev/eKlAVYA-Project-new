import 'package:flutter/animation.dart';

/// Design tokens for animations, durations, and curves specified in Phase 03 text.md §2.7.
abstract final class EklavyaMotion {
  /// Fast transitions (micro-interactions, button presses): 150ms
  static const Duration motionFast = Duration(milliseconds: 150);

  /// Base transitions (cards, expansion, chips): 250ms
  static const Duration motionBase = Duration(milliseconds: 250);

  /// Slow transitions (dialogs, bottom sheets, page transforms): 400ms
  static const Duration motionSlow = Duration(milliseconds: 400);

  /// Instant transition for reduced-motion mode
  static const Duration instant = Duration.zero;

  /// Standard motion curve: Curves.fastOutSlowIn
  static const Curve motionEasing = Curves.fastOutSlowIn;
}

