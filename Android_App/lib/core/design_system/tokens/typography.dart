import 'package:material_ui/material_ui.dart';
import 'colors.dart';

/// Design tokens for typography specified in Phase 03 text.md §2.6.
/// Uses system font without network dependencies.
abstract final class EklavyaTypography {
  /// Display: 32 / 40 / 700 (Bold)
  static const TextStyle display = TextStyle(
    fontSize: 32.0,
    height: 40.0 / 32.0,
    fontWeight: FontWeight.w700,
    color: EklavyaColors.textPrimary,
  );

  /// H1: 24 / 32 / 600 (SemiBold)
  static const TextStyle h1 = TextStyle(
    fontSize: 24.0,
    height: 32.0 / 24.0,
    fontWeight: FontWeight.w600,
    color: EklavyaColors.textPrimary,
  );

  /// H2: 20 / 28 / 600 (SemiBold)
  static const TextStyle h2 = TextStyle(
    fontSize: 20.0,
    height: 28.0 / 20.0,
    fontWeight: FontWeight.w600,
    color: EklavyaColors.textPrimary,
  );

  /// Body: 16 / 24 / 400 (Regular)
  static const TextStyle body = TextStyle(
    fontSize: 16.0,
    height: 24.0 / 16.0,
    fontWeight: FontWeight.w400,
    color: EklavyaColors.textPrimary,
  );

  /// BodySmall: 14 / 20 / 400 (Regular)
  static const TextStyle bodySmall = TextStyle(
    fontSize: 14.0,
    height: 20.0 / 14.0,
    fontWeight: FontWeight.w400,
    color: EklavyaColors.textSecondary,
  );

  /// Caption: 12 / 16 / 500 (Medium)
  static const TextStyle caption = TextStyle(
    fontSize: 12.0,
    height: 16.0 / 12.0,
    fontWeight: FontWeight.w500,
    color: EklavyaColors.textSecondary,
  );

  /// Button: 14 / 20 / 600 (SemiBold)
  static const TextStyle button = TextStyle(
    fontSize: 14.0,
    height: 20.0 / 14.0,
    fontWeight: FontWeight.w600,
    color: EklavyaColors.textPrimary,
  );
}

