import 'package:material_ui/material_ui.dart';

/// Radius, blur, and Material elevation tokens aligned with `tokens.css`.
abstract final class EklavyaShapes {
  // --- Radii (logical pixels, matching --radius-s/m/l/xl + chip) ---
  static const double s = 8.0;
  static const double m = 16.0;
  static const double l = 24.0;
  static const double xl = 32.0;
  static const double chip = 999.0;

  // Backward-compatible radius aliases.
  static const double radiusS = s;
  static const double radiusM = m;
  static const double radiusL = l;
  static const double radiusXL = xl;
  static const double radiusChip = chip;

  // --- BorderRadius constants ---
  static const BorderRadius borderRadiusS = BorderRadius.all(Radius.circular(s));
  static const BorderRadius borderRadiusM = BorderRadius.all(Radius.circular(m));
  static const BorderRadius borderRadiusL = BorderRadius.all(Radius.circular(l));
  static const BorderRadius borderRadiusXL = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius borderRadiusChip = BorderRadius.all(Radius.circular(chip));

  // --- Elevations (logical pixels) ---
  static const double elevationLow = 2.0;
  static const double elevationMedium = 6.0;
  static const double elevationHigh = 12.0;

  // --- Blur radii (logical pixels, matching --blur-sm/md/lg) ---
  static const double blurSmall = 8.0;
  static const double blurMedium = 16.0;
  static const double blurLarge = 24.0;
}
