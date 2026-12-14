import 'package:material_ui/material_ui.dart';
import 'tokens/colors.dart';
import 'tokens/motion.dart';
import 'tokens/shapes.dart';
import 'tokens/spacing.dart';
import 'tokens/typography.dart';

/// Theme extension exposing all custom design tokens to widgets.
class EklavyaThemeExtension extends ThemeExtension<EklavyaThemeExtension> {
  const EklavyaThemeExtension({
    this.primary = EklavyaColors.primary,
    this.primaryVariant = EklavyaColors.primaryVariant,
    this.secondary = EklavyaColors.secondary,
    this.success = EklavyaColors.success,
    this.warning = EklavyaColors.warning,
    this.error = EklavyaColors.error,
    this.glassSurface = EklavyaColors.glassSurface,
    this.glassSurfaceStrong = EklavyaColors.glassSurfaceStrong,
    this.glassBorder = EklavyaColors.glassBorder,
    this.glassHighlight = EklavyaColors.glassHighlight,
    this.glassFallbackSolid = EklavyaColors.glassFallbackSolid,
    this.textPrimary = EklavyaColors.textPrimary,
    this.textSecondary = EklavyaColors.textSecondary,
    this.textDisabled = EklavyaColors.textDisabled,
    this.focusRing = EklavyaColors.focusRing,
    this.pressedOverlay = EklavyaColors.pressedOverlay,
    this.shadow = EklavyaColors.shadow,
    this.scrim = EklavyaColors.scrim,
    this.radiusS = EklavyaShapes.radiusS,
    this.radiusM = EklavyaShapes.radiusM,
    this.radiusL = EklavyaShapes.radiusL,
    this.radiusXL = EklavyaShapes.radiusXL,
    this.blurSmall = EklavyaShapes.blurSmall,
    this.blurMedium = EklavyaShapes.blurMedium,
    this.blurLarge = EklavyaShapes.blurLarge,
    this.elevationLow = EklavyaShapes.elevationLow,
    this.elevationMedium = EklavyaShapes.elevationMedium,
    this.elevationHigh = EklavyaShapes.elevationHigh,
    this.space1 = EklavyaSpacing.space1,
    this.space2 = EklavyaSpacing.space2,
    this.space3 = EklavyaSpacing.space3,
    this.space4 = EklavyaSpacing.space4,
    this.space6 = EklavyaSpacing.space6,
    this.space8 = EklavyaSpacing.space8,
    this.space12 = EklavyaSpacing.space12,
    this.motionFast = EklavyaMotion.motionFast,
    this.motionBase = EklavyaMotion.motionBase,
    this.motionSlow = EklavyaMotion.motionSlow,
  });

  // Color tokens
  final Color primary;
  final Color primaryVariant;
  final Color secondary;
  final Color success;
  final Color warning;
  final Color error;
  final Color glassSurface;
  final Color glassSurfaceStrong;
  final Color glassBorder;
  final Color glassHighlight;
  final Color glassFallbackSolid;
  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;
  final Color focusRing;
  final Color pressedOverlay;
  final Color shadow;
  final Color scrim;

  // Shape tokens
  final double radiusS;
  final double radiusM;
  final double radiusL;
  final double radiusXL;
  final double blurSmall;
  final double blurMedium;
  final double blurLarge;
  final double elevationLow;
  final double elevationMedium;
  final double elevationHigh;

  // Spacing tokens
  final double space1;
  final double space2;
  final double space3;
  final double space4;
  final double space6;
  final double space8;
  final double space12;

  // Motion tokens
  final Duration motionFast;
  final Duration motionBase;
  final Duration motionSlow;

  @override
  EklavyaThemeExtension copyWith({
    Color? primary,
    Color? primaryVariant,
    Color? secondary,
    Color? success,
    Color? warning,
    Color? error,
    Color? glassSurface,
    Color? glassSurfaceStrong,
    Color? glassBorder,
    Color? glassHighlight,
    Color? glassFallbackSolid,
    Color? textPrimary,
    Color? textSecondary,
    Color? textDisabled,
    Color? focusRing,
    Color? pressedOverlay,
    Color? shadow,
    Color? scrim,
    double? radiusS,
    double? radiusM,
    double? radiusL,
    double? radiusXL,
    double? blurSmall,
    double? blurMedium,
    double? blurLarge,
    double? elevationLow,
    double? elevationMedium,
    double? elevationHigh,
    double? space1,
    double? space2,
    double? space3,
    double? space4,
    double? space6,
    double? space8,
    double? space12,
    Duration? motionFast,
    Duration? motionBase,
    Duration? motionSlow,
  }) {
    return EklavyaThemeExtension(
      primary: primary ?? this.primary,
      primaryVariant: primaryVariant ?? this.primaryVariant,
      secondary: secondary ?? this.secondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      glassSurface: glassSurface ?? this.glassSurface,
      glassSurfaceStrong: glassSurfaceStrong ?? this.glassSurfaceStrong,
      glassBorder: glassBorder ?? this.glassBorder,
      glassHighlight: glassHighlight ?? this.glassHighlight,
      glassFallbackSolid: glassFallbackSolid ?? this.glassFallbackSolid,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textDisabled: textDisabled ?? this.textDisabled,
      focusRing: focusRing ?? this.focusRing,
      pressedOverlay: pressedOverlay ?? this.pressedOverlay,
      shadow: shadow ?? this.shadow,
      scrim: scrim ?? this.scrim,
      radiusS: radiusS ?? this.radiusS,
      radiusM: radiusM ?? this.radiusM,
      radiusL: radiusL ?? this.radiusL,
      radiusXL: radiusXL ?? this.radiusXL,
      blurSmall: blurSmall ?? this.blurSmall,
      blurMedium: blurMedium ?? this.blurMedium,
      blurLarge: blurLarge ?? this.blurLarge,
      elevationLow: elevationLow ?? this.elevationLow,
      elevationMedium: elevationMedium ?? this.elevationMedium,
      elevationHigh: elevationHigh ?? this.elevationHigh,
      space1: space1 ?? this.space1,
      space2: space2 ?? this.space2,
      space3: space3 ?? this.space3,
      space4: space4 ?? this.space4,
      space6: space6 ?? this.space6,
      space8: space8 ?? this.space8,
      space12: space12 ?? this.space12,
      motionFast: motionFast ?? this.motionFast,
      motionBase: motionBase ?? this.motionBase,
      motionSlow: motionSlow ?? this.motionSlow,
    );
  }

  @override
  EklavyaThemeExtension lerp(ThemeExtension<EklavyaThemeExtension>? other, double t) {
    if (other is! EklavyaThemeExtension) {
      return this;
    }
    return EklavyaThemeExtension(
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      primaryVariant: Color.lerp(primaryVariant, other.primaryVariant, t) ?? primaryVariant,
      secondary: Color.lerp(secondary, other.secondary, t) ?? secondary,
      success: Color.lerp(success, other.success, t) ?? success,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      error: Color.lerp(error, other.error, t) ?? error,
      glassSurface: Color.lerp(glassSurface, other.glassSurface, t) ?? glassSurface,
      glassSurfaceStrong: Color.lerp(glassSurfaceStrong, other.glassSurfaceStrong, t) ?? glassSurfaceStrong,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t) ?? glassBorder,
      glassHighlight: Color.lerp(glassHighlight, other.glassHighlight, t) ?? glassHighlight,
      glassFallbackSolid: Color.lerp(glassFallbackSolid, other.glassFallbackSolid, t) ?? glassFallbackSolid,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t) ?? textDisabled,
      focusRing: Color.lerp(focusRing, other.focusRing, t) ?? focusRing,
      pressedOverlay: Color.lerp(pressedOverlay, other.pressedOverlay, t) ?? pressedOverlay,
      shadow: Color.lerp(shadow, other.shadow, t) ?? shadow,
      scrim: Color.lerp(scrim, other.scrim, t) ?? scrim,
      radiusS: radiusS,
      radiusM: radiusM,
      radiusL: radiusL,
      radiusXL: radiusXL,
      blurSmall: blurSmall,
      blurMedium: blurMedium,
      blurLarge: blurLarge,
      elevationLow: elevationLow,
      elevationMedium: elevationMedium,
      elevationHigh: elevationHigh,
      space1: space1,
      space2: space2,
      space3: space3,
      space4: space4,
      space6: space6,
      space8: space8,
      space12: space12,
      motionFast: motionFast,
      motionBase: motionBase,
      motionSlow: motionSlow,
    );
  }
}

/// Provides the unified Dark Material 3 theme for eKlAVYA.
abstract final class EklavyaTheme {
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: EklavyaColors.glassBgGradientStart,
      colorScheme: const ColorScheme.dark(
        primary: EklavyaColors.primary,
        onPrimary: EklavyaColors.textPrimary,
        secondary: EklavyaColors.secondary,
        onSecondary: EklavyaColors.glassBgGradientStart,
        surface: EklavyaColors.glassFallbackSolid,
        onSurface: EklavyaColors.textPrimary,
        error: EklavyaColors.error,
        onError: EklavyaColors.textPrimary,
      ),
      textTheme: const TextTheme(
        displayLarge: EklavyaTypography.display,
        headlineMedium: EklavyaTypography.h1,
        headlineSmall: EklavyaTypography.h2,
        bodyLarge: EklavyaTypography.body,
        bodyMedium: EklavyaTypography.bodySmall,
        bodySmall: EklavyaTypography.caption,
        labelLarge: EklavyaTypography.button,
      ),
      extensions: const [
        EklavyaThemeExtension(),
      ],
    );
  }
}

/// Convenience extension on [BuildContext] to access design tokens.
extension EklavyaThemeContextX on BuildContext {
  EklavyaThemeExtension get tokens =>
      Theme.of(this).extension<EklavyaThemeExtension>() ?? const EklavyaThemeExtension();
}
