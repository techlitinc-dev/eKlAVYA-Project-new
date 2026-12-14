import 'package:material_ui/material_ui.dart';

/// Design tokens for radii, elevation, and blur specified in Phase 03 text.md §2.2, §2.3, §2.5.
abstract final class EklavyaShapes {
  // --- Radii (logical pixels) ---
  static const double radiusS = 8.0;
  static const double radiusM = 16.0;
  static const double radiusL = 24.0;
  static const double radiusXL = 32.0;

  // --- BorderRadius constants ---
  static const BorderRadius borderRadiusS = BorderRadius.all(Radius.circular(radiusS));
  static const BorderRadius borderRadiusM = BorderRadius.all(Radius.circular(radiusM));
  static const BorderRadius borderRadiusL = BorderRadius.all(Radius.circular(radiusL));
  static const BorderRadius borderRadiusXL = BorderRadius.all(Radius.circular(radiusXL));

  // --- Elevations (logical pixels) ---
  /// Chips / inputs elevation: 2
  static const double elevationLow = 2.0;

  /// Cards / buttons elevation: 6
  static const double elevationMedium = 6.0;

  /// Dialogs / sheets elevation: 12
  static const double elevationHigh = 12.0;

  // --- Blur radii (logical pixels) ---
  /// Chips / inputs blur: 8
  static const double blurSmall = 8.0;

  /// Cards / dialogs blur: 16
  static const double blurMedium = 16.0;

  /// Sheets / modals blur: 24
  static const double blurLarge = 24.0;
}

