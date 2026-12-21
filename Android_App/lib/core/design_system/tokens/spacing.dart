import 'package:material_ui/material_ui.dart';

/// 4 px layout spacing tokens aligned with `Frontend_Website/src/styles/tokens.css`.
abstract final class EklavyaSpacing {
  static const double s1 = 4.0;
  static const double s2 = 8.0;
  static const double s3 = 12.0;
  static const double s4 = 16.0;
  static const double s5 = 20.0;
  static const double s6 = 24.0;
  static const double s8 = 32.0;
  static const double s12 = 48.0;

  // Backward-compatible aliases used across existing features.
  static const double space1 = s1;
  static const double space2 = s2;
  static const double space3 = s3;
  static const double space4 = s4;
  static const double space5 = s5;
  static const double space6 = s6;
  static const double space8 = s8;
  static const double space12 = s12;

  /// Minimum accessible touch target per WCAG / Material guidelines: 48 logical pixels.
  static const double minTouchTarget = 48.0;

  // --- Common Insets ---
  static const EdgeInsets insets1 = EdgeInsets.all(s1);
  static const EdgeInsets insets2 = EdgeInsets.all(s2);
  static const EdgeInsets insets3 = EdgeInsets.all(s3);
  static const EdgeInsets insets4 = EdgeInsets.all(s4);
  static const EdgeInsets insets5 = EdgeInsets.all(s5);
  static const EdgeInsets insets6 = EdgeInsets.all(s6);
  static const EdgeInsets insets8 = EdgeInsets.all(s8);
  static const EdgeInsets insets12 = EdgeInsets.all(s12);
}
