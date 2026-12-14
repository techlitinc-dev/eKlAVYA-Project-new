import 'package:material_ui/material_ui.dart';
import 'colors.dart';
import 'shapes.dart';
import 'spacing.dart';

/// Design tokens wrapper for layout spacing, colors, and radii across app features.
abstract final class DesignTokens {
  // Spacing
  static const double spacing4 = EklavyaSpacing.space1;
  static const double spacing8 = EklavyaSpacing.space2;
  static const double spacing12 = EklavyaSpacing.space3;
  static const double spacing16 = EklavyaSpacing.space4;
  static const double spacing20 = 20.0;
  static const double spacing24 = EklavyaSpacing.space6;
  static const double spacing32 = EklavyaSpacing.space8;
  static const double spacing48 = EklavyaSpacing.space12;
  static const double spacing80 = 80.0;

  // Insets
  static const EdgeInsets insets16 = EdgeInsets.all(spacing16);
  static const EdgeInsets insets24 = EdgeInsets.all(spacing24);

  // Colors
  static const Color primaryTeal = Color(0xFF00B894);
  static const Color electricCyan = Color(0xFF00CEC9);
  static const Color textPrimaryDark = EklavyaColors.textPrimary;
  static const Color textSecondaryDark = EklavyaColors.textSecondary;
  static const Color borderDark = EklavyaColors.glassBorder;
  static const Color primary = EklavyaColors.primary;
  static const Color secondary = EklavyaColors.secondary;
  static const Color success = EklavyaColors.success;
  static const Color error = EklavyaColors.error;
  static const Color warning = EklavyaColors.warning;
  static const Color warningAmber = Color(0xFFFFB300);

  // Radius
  static const double radiusSmall = EklavyaShapes.radiusS;
  static const double radiusMedium = EklavyaShapes.radiusM;
  static const double radiusLarge = EklavyaShapes.radiusL;
  static const double radius8 = 8.0;
  static const double radius12 = 12.0;
  static const double radius16 = 16.0;
}
