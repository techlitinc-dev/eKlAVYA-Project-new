import 'package:material_ui/material_ui.dart';
import 'colors.dart';

/// Typography tokens aligned with the web Light Lavender system (`Manrope` scale).
///
/// Uses bundled `Manrope` font assets with offline-safe system sans-serif
/// fallbacks (`['Roboto', 'sans-serif']`) so builds and tests require no network.
abstract final class EklavyaTypography {
  static const String fontFamily = 'Manrope';
  static const List<String> fontFamilyFallback = <String>['Roboto', 'sans-serif'];

  /// Display: 32 / 40 / 700 (Bold)
  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 32.0,
    height: 40.0 / 32.0,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: EklavyaColors.textPrimary,
  );

  /// Page title / H1: 28 / 36 / 700 (Bold)
  static const TextStyle h1 = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 28.0,
    height: 36.0 / 28.0,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.25,
    color: EklavyaColors.textPrimary,
  );

  /// Section heading / H2: 22 / 30 / 600 (SemiBold)
  static const TextStyle h2 = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 22.0,
    height: 30.0 / 22.0,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.15,
    color: EklavyaColors.textPrimary,
  );

  /// Card heading / H3: 18 / 25 / 600 (SemiBold)
  static const TextStyle h3 = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 18.0,
    height: 25.0 / 18.0,
    fontWeight: FontWeight.w600,
    color: EklavyaColors.textPrimary,
  );

  /// Body text: 15.5 / 23 / 400 (Regular)
  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 15.5,
    height: 23.0 / 15.5,
    fontWeight: FontWeight.w400,
    color: EklavyaColors.textPrimary,
  );

  /// Labels & supporting text: 14 / 20 / 500 (Medium)
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 14.0,
    height: 20.0 / 14.0,
    fontWeight: FontWeight.w500,
    color: EklavyaColors.textPrimary,
  );

  /// Small metadata: 12.5 / 17 / 400 (Regular)
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 12.5,
    height: 17.0 / 12.5,
    fontWeight: FontWeight.w400,
    color: EklavyaColors.textPrimary,
  );

  /// Buttons & tabs: 15 / 20 / 600 (SemiBold)
  static const TextStyle button = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 15.0,
    height: 20.0 / 15.0,
    fontWeight: FontWeight.w600,
    color: EklavyaColors.textPrimary,
  );
}
