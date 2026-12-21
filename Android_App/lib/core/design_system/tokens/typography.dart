import 'package:material_ui/material_ui.dart';
import 'colors.dart';

/// Typography tokens aligned with the web Light Lavender system (`Inter` scale).
///
/// Uses `fontFamily: 'Inter'` with offline-safe system sans-serif fallbacks
/// (`['Roboto', 'sans-serif']`) so builds and tests require no network fetch.
abstract final class EklavyaTypography {
  static const String fontFamily = 'Inter';
  static const List<String> fontFamilyFallback = <String>['Roboto', 'sans-serif'];

  /// Display: 32 / 40 / 700 (Bold)
  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 32.0,
    height: 40.0 / 32.0,
    fontWeight: FontWeight.w700,
    color: EklavyaColors.textPrimary,
  );

  /// H1: 28 / 36 / 700 (Bold)
  static const TextStyle h1 = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 28.0,
    height: 36.0 / 28.0,
    fontWeight: FontWeight.w700,
    color: EklavyaColors.textPrimary,
  );

  /// H2: 22 / 30 / 600 (SemiBold)
  static const TextStyle h2 = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 22.0,
    height: 30.0 / 22.0,
    fontWeight: FontWeight.w600,
    color: EklavyaColors.textPrimary,
  );

  /// H3: 18 / 26 / 600 (SemiBold)
  static const TextStyle h3 = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 18.0,
    height: 26.0 / 18.0,
    fontWeight: FontWeight.w600,
    color: EklavyaColors.textPrimary,
  );

  /// Body: 16 / 24 / 400 (Regular)
  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 16.0,
    height: 24.0 / 16.0,
    fontWeight: FontWeight.w400,
    color: EklavyaColors.textPrimary,
  );

  /// BodySmall: 14 / 20 / 400 (Regular)
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 14.0,
    height: 20.0 / 14.0,
    fontWeight: FontWeight.w400,
    color: EklavyaColors.textPrimary,
  );

  /// Caption: 12 / 16 / 500 (Medium)
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 12.0,
    height: 16.0 / 12.0,
    fontWeight: FontWeight.w500,
    color: EklavyaColors.textPrimary,
  );

  /// Button: 16 / 24 / 600 (SemiBold)
  static const TextStyle button = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 16.0,
    height: 24.0 / 16.0,
    fontWeight: FontWeight.w600,
    color: EklavyaColors.textPrimary,
  );
}
