import 'package:material_ui/material_ui.dart';
import 'tokens/colors.dart';
import 'tokens/motion.dart';
import 'tokens/shapes.dart';
import 'tokens/spacing.dart';
import 'tokens/typography.dart';

/// Theme extension exposing all Light Lavender design tokens to widgets.
class EklavyaThemeExtension extends ThemeExtension<EklavyaThemeExtension> {
  const EklavyaThemeExtension({
    this.primary = EklavyaColors.primary,
    this.primaryMid = EklavyaColors.primaryMid,
    this.primaryStrong = EklavyaColors.primaryStrong,
    this.primaryVariant = EklavyaColors.primaryVariant,
    this.primaryDeep = EklavyaColors.primaryDeep,
    this.secondary = EklavyaColors.secondary,
    this.accentOrchid = EklavyaColors.accentOrchid,
    this.pearl = EklavyaColors.pearl,
    this.softPink = EklavyaColors.softPink,
    this.success = EklavyaColors.success,
    this.warning = EklavyaColors.warning,
    this.error = EklavyaColors.error,
    this.dangerText = EklavyaColors.dangerText,
    this.glassSurface = EklavyaColors.glassSurface,
    this.glassSurfaceStrong = EklavyaColors.glassSurfaceStrong,
    this.glassBorder = EklavyaColors.glassBorder,
    this.glassHighlight = EklavyaColors.glassHighlight,
    this.glassFallbackSolid = EklavyaColors.glassFallbackSolid,
    this.textPrimary = EklavyaColors.textPrimary,
    this.textSecondary = EklavyaColors.textSecondary,
    this.textMuted = EklavyaColors.textMuted,
    this.textDisabled = EklavyaColors.textDisabled,
    this.focusRing = EklavyaColors.focusRing,
    this.pressedOverlay = EklavyaColors.pressedOverlay,
    this.shadow = EklavyaColors.shadow,
    this.scrim = EklavyaColors.scrim,
    this.radiusS = EklavyaShapes.s,
    this.radiusM = EklavyaShapes.m,
    this.radiusL = EklavyaShapes.l,
    this.radiusXL = EklavyaShapes.xl,
    this.radiusChip = EklavyaShapes.chip,
    this.blurSmall = EklavyaShapes.blurSmall,
    this.blurMedium = EklavyaShapes.blurMedium,
    this.blurLarge = EklavyaShapes.blurLarge,
    this.elevationLow = EklavyaShapes.elevationLow,
    this.elevationMedium = EklavyaShapes.elevationMedium,
    this.elevationHigh = EklavyaShapes.elevationHigh,
    this.space1 = EklavyaSpacing.s1,
    this.space2 = EklavyaSpacing.s2,
    this.space3 = EklavyaSpacing.s3,
    this.space4 = EklavyaSpacing.s4,
    this.space5 = EklavyaSpacing.s5,
    this.space6 = EklavyaSpacing.s6,
    this.space8 = EklavyaSpacing.s8,
    this.space12 = EklavyaSpacing.s12,
    this.motionFast = EklavyaMotion.fast,
    this.motionBase = EklavyaMotion.base,
    this.motionSlow = EklavyaMotion.slow,
  });

  // Color tokens
  final Color primary;
  final Color primaryMid;
  final Color primaryStrong;
  final Color primaryVariant;
  final Color primaryDeep;
  final Color secondary;
  final Color accentOrchid;
  final Color pearl;
  final Color softPink;
  final Color success;
  final Color warning;
  final Color error;
  final Color dangerText;
  final Color glassSurface;
  final Color glassSurfaceStrong;
  final Color glassBorder;
  final Color glassHighlight;
  final Color glassFallbackSolid;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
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
  final double radiusChip;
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
  final double space5;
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
    Color? primaryMid,
    Color? primaryStrong,
    Color? primaryVariant,
    Color? primaryDeep,
    Color? secondary,
    Color? accentOrchid,
    Color? pearl,
    Color? softPink,
    Color? success,
    Color? warning,
    Color? error,
    Color? dangerText,
    Color? glassSurface,
    Color? glassSurfaceStrong,
    Color? glassBorder,
    Color? glassHighlight,
    Color? glassFallbackSolid,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? textDisabled,
    Color? focusRing,
    Color? pressedOverlay,
    Color? shadow,
    Color? scrim,
    double? radiusS,
    double? radiusM,
    double? radiusL,
    double? radiusXL,
    double? radiusChip,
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
    double? space5,
    double? space6,
    double? space8,
    double? space12,
    Duration? motionFast,
    Duration? motionBase,
    Duration? motionSlow,
  }) {
    return EklavyaThemeExtension(
      primary: primary ?? this.primary,
      primaryMid: primaryMid ?? this.primaryMid,
      primaryStrong: primaryStrong ?? this.primaryStrong,
      primaryVariant: primaryVariant ?? this.primaryVariant,
      primaryDeep: primaryDeep ?? this.primaryDeep,
      secondary: secondary ?? this.secondary,
      accentOrchid: accentOrchid ?? this.accentOrchid,
      pearl: pearl ?? this.pearl,
      softPink: softPink ?? this.softPink,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      dangerText: dangerText ?? this.dangerText,
      glassSurface: glassSurface ?? this.glassSurface,
      glassSurfaceStrong: glassSurfaceStrong ?? this.glassSurfaceStrong,
      glassBorder: glassBorder ?? this.glassBorder,
      glassHighlight: glassHighlight ?? this.glassHighlight,
      glassFallbackSolid: glassFallbackSolid ?? this.glassFallbackSolid,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      textDisabled: textDisabled ?? this.textDisabled,
      focusRing: focusRing ?? this.focusRing,
      pressedOverlay: pressedOverlay ?? this.pressedOverlay,
      shadow: shadow ?? this.shadow,
      scrim: scrim ?? this.scrim,
      radiusS: radiusS ?? this.radiusS,
      radiusM: radiusM ?? this.radiusM,
      radiusL: radiusL ?? this.radiusL,
      radiusXL: radiusXL ?? this.radiusXL,
      radiusChip: radiusChip ?? this.radiusChip,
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
      space5: space5 ?? this.space5,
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
      primaryMid: Color.lerp(primaryMid, other.primaryMid, t) ?? primaryMid,
      primaryStrong: Color.lerp(primaryStrong, other.primaryStrong, t) ?? primaryStrong,
      primaryVariant: Color.lerp(primaryVariant, other.primaryVariant, t) ?? primaryVariant,
      primaryDeep: Color.lerp(primaryDeep, other.primaryDeep, t) ?? primaryDeep,
      secondary: Color.lerp(secondary, other.secondary, t) ?? secondary,
      accentOrchid: Color.lerp(accentOrchid, other.accentOrchid, t) ?? accentOrchid,
      pearl: Color.lerp(pearl, other.pearl, t) ?? pearl,
      softPink: Color.lerp(softPink, other.softPink, t) ?? softPink,
      success: Color.lerp(success, other.success, t) ?? success,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      error: Color.lerp(error, other.error, t) ?? error,
      dangerText: Color.lerp(dangerText, other.dangerText, t) ?? dangerText,
      glassSurface: Color.lerp(glassSurface, other.glassSurface, t) ?? glassSurface,
      glassSurfaceStrong: Color.lerp(glassSurfaceStrong, other.glassSurfaceStrong, t) ?? glassSurfaceStrong,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t) ?? glassBorder,
      glassHighlight: Color.lerp(glassHighlight, other.glassHighlight, t) ?? glassHighlight,
      glassFallbackSolid: Color.lerp(glassFallbackSolid, other.glassFallbackSolid, t) ?? glassFallbackSolid,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t) ?? textDisabled,
      focusRing: Color.lerp(focusRing, other.focusRing, t) ?? focusRing,
      pressedOverlay: Color.lerp(pressedOverlay, other.pressedOverlay, t) ?? pressedOverlay,
      shadow: Color.lerp(shadow, other.shadow, t) ?? shadow,
      scrim: Color.lerp(scrim, other.scrim, t) ?? scrim,
      radiusS: radiusS,
      radiusM: radiusM,
      radiusL: radiusL,
      radiusXL: radiusXL,
      radiusChip: radiusChip,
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
      space5: space5,
      space6: space6,
      space8: space8,
      space12: space12,
      motionFast: motionFast,
      motionBase: motionBase,
      motionSlow: motionSlow,
    );
  }
}

/// Provides the unified **Light-Only** Material 3 theme for eKlAVYA.
///
/// Decision (Phase 02 Task 2.3): `Frontend_Website` enforces `color-scheme: light`
/// (`tokens.css` Light Lavender Luxury). The Android app intentionally ships
/// light-only (`lightTheme`) with no dark mode to maintain 1:1 visual parity.
abstract final class EklavyaTheme {
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: EklavyaTypography.fontFamily,
      scaffoldBackgroundColor: Colors.transparent,
      splashColor: EklavyaColors.pressedOverlay,
      highlightColor: EklavyaColors.pressedOverlay,
      hoverColor: EklavyaColors.pressedOverlay,
      focusColor: EklavyaColors.focusRing,
      colorScheme: const ColorScheme.light(
        primary: EklavyaColors.primaryMid,
        onPrimary: EklavyaColors.pearl,
        primaryContainer: EklavyaColors.softPink,
        onPrimaryContainer: EklavyaColors.primaryDeep,
        secondary: EklavyaColors.secondary,
        onSecondary: EklavyaColors.pearl,
        surface: EklavyaColors.glassFallbackSolid,
        onSurface: EklavyaColors.textPrimary,
        error: EklavyaColors.error,
        onError: EklavyaColors.pearl,
      ),
      textTheme: const TextTheme(
        displayLarge: EklavyaTypography.display,
        headlineLarge: EklavyaTypography.h1,
        headlineMedium: EklavyaTypography.h2,
        headlineSmall: EklavyaTypography.h3,
        bodyLarge: EklavyaTypography.body,
        bodyMedium: EklavyaTypography.bodySmall,
        bodySmall: EklavyaTypography.caption,
        labelLarge: EklavyaTypography.button,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: EklavyaColors.textPrimary,
        titleTextStyle: EklavyaTypography.h3.copyWith(
          fontSize: 19.0,
          fontWeight: FontWeight.w600,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(
            EklavyaTypography.button.copyWith(fontSize: 13.5),
          ),
        ),
      ),
      extensions: const <ThemeExtension<dynamic>>[
        EklavyaThemeExtension(),
      ],
    );
  }

  /// Backward-compatible alias during the Phase 02 migration; returns [lightTheme]
  /// because the app ships light-only to match the web platform.
  @Deprecated('Use EklavyaTheme.lightTheme; dark mode removed for web parity.')
  static ThemeData get darkTheme => lightTheme;
}

/// Convenience extension on [BuildContext] to access design tokens.
extension EklavyaThemeContextX on BuildContext {
  EklavyaThemeExtension get tokens =>
      Theme.of(this).extension<EklavyaThemeExtension>() ?? const EklavyaThemeExtension();
}
