import 'package:material_ui/material_ui.dart';

/// Design tokens for spacing and layout dimensions specified in Phase 03 text.md §2.5, §2.8.
abstract final class EklavyaSpacing {
  static const double space1 = 4.0;
  static const double space2 = 8.0;
  static const double space3 = 12.0;
  static const double space4 = 16.0;
  static const double space6 = 24.0;
  static const double space8 = 32.0;
  static const double space12 = 48.0;

  /// Minimum accessible touch target per WCAG / Material guidelines: 48 logical pixels.
  static const double minTouchTarget = 48.0;

  // --- Common Insets ---
  static const EdgeInsets insets1 = EdgeInsets.all(space1);
  static const EdgeInsets insets2 = EdgeInsets.all(space2);
  static const EdgeInsets insets3 = EdgeInsets.all(space3);
  static const EdgeInsets insets4 = EdgeInsets.all(space4);
  static const EdgeInsets insets6 = EdgeInsets.all(space6);
  static const EdgeInsets insets8 = EdgeInsets.all(space8);
  static const EdgeInsets insets12 = EdgeInsets.all(space12);
}

