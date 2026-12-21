import 'package:eklavya_app/core/design_system/tokens/colors.dart';
import 'package:eklavya_app/core/design_system/tokens/elevation.dart';
import 'package:eklavya_app/core/design_system/tokens/motion.dart';
import 'package:eklavya_app/core/design_system/tokens/shapes.dart';
import 'package:eklavya_app/core/design_system/tokens/spacing.dart';
import 'package:eklavya_app/core/design_system/tokens/typography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Color tokens exactness per tokens.css', () {
    test('exact ARGB hex values including alpha channels', () {
      expect(EklavyaColors.glassBgGradientStart.toARGB32(), equals(0xFFFAF8FF));
      expect(EklavyaColors.glassBgGradientMid.toARGB32(), equals(0xFFF8F5FF));
      expect(EklavyaColors.glassBgGradientEnd.toARGB32(), equals(0xFFF1EAFF));
      expect(EklavyaColors.primary.toARGB32(), equals(0xFFA78BFA));
      expect(EklavyaColors.primaryStrong.toARGB32(), equals(0xFF6D45C6));
      expect(EklavyaColors.primaryVariant.toARGB32(), equals(0xFF6D45C6));
      expect(EklavyaColors.secondary.toARGB32(), equals(0xFF7C3AED));
      expect(EklavyaColors.success.toARGB32(), equals(0xFF059669));
      expect(EklavyaColors.warning.toARGB32(), equals(0xFFB45309));
      expect(EklavyaColors.error.toARGB32(), equals(0xFFE11D48));
      expect(EklavyaColors.glassSurface.toARGB32(), equals(0x9EFFFFFF));
      expect(EklavyaColors.glassSurfaceStrong.toARGB32(), equals(0xD6FFFFFF));
      expect(EklavyaColors.glassBorder.toARGB32(), equals(0x42A78BFA));
      expect(EklavyaColors.glassHighlight.toARGB32(), equals(0xF2FFFFFF));
      expect(EklavyaColors.textPrimary.toARGB32(), equals(0xFF30204F));
      expect(EklavyaColors.textSecondary.toARGB32(), equals(0xFF6B5B85));
      expect(EklavyaColors.textMuted.toARGB32(), equals(0xFF807394));
      expect(EklavyaColors.textDisabled.toARGB32(), equals(0x7A807394));
      expect(EklavyaColors.glassFallbackSolid.toARGB32(), equals(0xFFFBF9FF));
      expect(EklavyaColors.pressedOverlay.toARGB32(), equals(0x1AA78BFA));
      expect(EklavyaColors.focusRing.toARGB32(), equals(0x478B5CF6));
      expect(EklavyaColors.shadow.toARGB32(), equals(0x1A6D45C6));
      expect(EklavyaColors.scrim.toARGB32(), equals(0x4230204F));
    });
  });

  group('Spacing tokens (4 px grid)', () {
    test('s1..s12, backward-compatible aliases, and 48px touch target', () {
      expect(EklavyaSpacing.s1, equals(4.0));
      expect(EklavyaSpacing.s2, equals(8.0));
      expect(EklavyaSpacing.s3, equals(12.0));
      expect(EklavyaSpacing.s4, equals(16.0));
      expect(EklavyaSpacing.s5, equals(20.0));
      expect(EklavyaSpacing.s6, equals(24.0));
      expect(EklavyaSpacing.s8, equals(32.0));
      expect(EklavyaSpacing.s12, equals(48.0));

      expect(EklavyaSpacing.space1, equals(4.0));
      expect(EklavyaSpacing.space2, equals(8.0));
      expect(EklavyaSpacing.space3, equals(12.0));
      expect(EklavyaSpacing.space4, equals(16.0));
      expect(EklavyaSpacing.space5, equals(20.0));
      expect(EklavyaSpacing.space6, equals(24.0));
      expect(EklavyaSpacing.space8, equals(32.0));
      expect(EklavyaSpacing.space12, equals(48.0));
      expect(EklavyaSpacing.minTouchTarget, equals(48.0));
    });
  });

  group('Shape, blur, and Material elevation tokens', () {
    test('radii values (s, m, l, xl, chip)', () {
      expect(EklavyaShapes.s, equals(8.0));
      expect(EklavyaShapes.m, equals(16.0));
      expect(EklavyaShapes.l, equals(24.0));
      expect(EklavyaShapes.xl, equals(32.0));
      expect(EklavyaShapes.chip, equals(999.0));

      expect(EklavyaShapes.radiusS, equals(8.0));
      expect(EklavyaShapes.radiusM, equals(16.0));
      expect(EklavyaShapes.radiusL, equals(24.0));
      expect(EklavyaShapes.radiusXL, equals(32.0));
      expect(EklavyaShapes.radiusChip, equals(999.0));
    });

    test('blur values', () {
      expect(EklavyaShapes.blurSmall, equals(8.0));
      expect(EklavyaShapes.blurMedium, equals(16.0));
      expect(EklavyaShapes.blurLarge, equals(24.0));
    });

    test('Material elevation levels', () {
      expect(EklavyaShapes.elevationLow, equals(2.0));
      expect(EklavyaShapes.elevationMedium, equals(6.0));
      expect(EklavyaShapes.elevationHigh, equals(12.0));
    });
  });

  group('Elevation shadow tokens per tokens.css', () {
    test('sm, md, lg, xl, and glowPurple BoxShadow offsets, blur, spread, and colors', () {
      expect(EklavyaElevation.sm.offset, equals(const Offset(0, 2)));
      expect(EklavyaElevation.sm.blurRadius, equals(8.0));
      expect(EklavyaElevation.sm.spreadRadius, equals(-2.0));
      expect(
        EklavyaElevation.sm.color.toARGB32(),
        equals(const Color(0xFF6D45C6).withValues(alpha: 0.07).toARGB32()),
      );

      expect(EklavyaElevation.md.offset, equals(const Offset(0, 6)));
      expect(EklavyaElevation.md.blurRadius, equals(20.0));
      expect(EklavyaElevation.md.spreadRadius, equals(-6.0));
      expect(
        EklavyaElevation.md.color.toARGB32(),
        equals(const Color(0xFF6D45C6).withValues(alpha: 0.10).toARGB32()),
      );

      expect(EklavyaElevation.lg.offset, equals(const Offset(0, 14)));
      expect(EklavyaElevation.lg.blurRadius, equals(36.0));
      expect(EklavyaElevation.lg.spreadRadius, equals(-12.0));
      expect(
        EklavyaElevation.lg.color.toARGB32(),
        equals(const Color(0xFF6D45C6).withValues(alpha: 0.15).toARGB32()),
      );

      expect(EklavyaElevation.xl.offset, equals(const Offset(0, 22)));
      expect(EklavyaElevation.xl.blurRadius, equals(48.0));
      expect(EklavyaElevation.xl.spreadRadius, equals(-16.0));
      expect(
        EklavyaElevation.xl.color.toARGB32(),
        equals(const Color(0xFF6D45C6).withValues(alpha: 0.18).toARGB32()),
      );

      expect(EklavyaElevation.glowPurple.offset, equals(const Offset(0, 6)));
      expect(EklavyaElevation.glowPurple.blurRadius, equals(22.0));
      expect(EklavyaElevation.glowPurple.spreadRadius, equals(-5.0));
      expect(
        EklavyaElevation.glowPurple.color.toARGB32(),
        equals(const Color(0xFF8B5CF6).withValues(alpha: 0.38).toARGB32()),
      );
    });
  });

  group('Motion tokens per tokens.css', () {
    test('durations and Cubic(0.2, 0, 0, 1) standard curve', () {
      expect(EklavyaMotion.fast, equals(const Duration(milliseconds: 150)));
      expect(EklavyaMotion.base, equals(const Duration(milliseconds: 250)));
      expect(EklavyaMotion.slow, equals(const Duration(milliseconds: 400)));
      expect(EklavyaMotion.motionFast, equals(const Duration(milliseconds: 150)));
      expect(EklavyaMotion.motionBase, equals(const Duration(milliseconds: 250)));
      expect(EklavyaMotion.motionSlow, equals(const Duration(milliseconds: 400)));
      expect(EklavyaMotion.instant, equals(Duration.zero));
      expect(EklavyaMotion.standard, equals(const Cubic(0.2, 0, 0, 1)));
      expect(EklavyaMotion.motionEasing, equals(const Cubic(0.2, 0, 0, 1)));
    });
  });

  group('Typography tokens (Inter-equivalent Light Lavender scale)', () {
    test('font family, sizes, weights, line heights, and textPrimary defaults', () {
      expect(EklavyaTypography.fontFamily, equals('Inter'));

      expect(EklavyaTypography.display.fontSize, equals(32.0));
      expect(EklavyaTypography.display.fontWeight, equals(FontWeight.w700));
      expect(EklavyaTypography.display.height, closeTo(40.0 / 32.0, 0.001));
      expect(EklavyaTypography.display.color, equals(EklavyaColors.textPrimary));

      expect(EklavyaTypography.h1.fontSize, equals(28.0));
      expect(EklavyaTypography.h1.fontWeight, equals(FontWeight.w700));
      expect(EklavyaTypography.h1.height, closeTo(36.0 / 28.0, 0.001));
      expect(EklavyaTypography.h1.color, equals(EklavyaColors.textPrimary));

      expect(EklavyaTypography.h2.fontSize, equals(22.0));
      expect(EklavyaTypography.h2.fontWeight, equals(FontWeight.w600));
      expect(EklavyaTypography.h2.height, closeTo(30.0 / 22.0, 0.001));
      expect(EklavyaTypography.h2.color, equals(EklavyaColors.textPrimary));

      expect(EklavyaTypography.h3.fontSize, equals(18.0));
      expect(EklavyaTypography.h3.fontWeight, equals(FontWeight.w600));
      expect(EklavyaTypography.h3.height, closeTo(26.0 / 18.0, 0.001));
      expect(EklavyaTypography.h3.color, equals(EklavyaColors.textPrimary));

      expect(EklavyaTypography.body.fontSize, equals(16.0));
      expect(EklavyaTypography.body.fontWeight, equals(FontWeight.w400));
      expect(EklavyaTypography.body.height, closeTo(24.0 / 16.0, 0.001));
      expect(EklavyaTypography.body.color, equals(EklavyaColors.textPrimary));

      expect(EklavyaTypography.bodySmall.fontSize, equals(14.0));
      expect(EklavyaTypography.bodySmall.fontWeight, equals(FontWeight.w400));
      expect(EklavyaTypography.bodySmall.height, closeTo(20.0 / 14.0, 0.001));
      expect(EklavyaTypography.bodySmall.color, equals(EklavyaColors.textPrimary));

      expect(EklavyaTypography.caption.fontSize, equals(12.0));
      expect(EklavyaTypography.caption.fontWeight, equals(FontWeight.w500));
      expect(EklavyaTypography.caption.height, closeTo(16.0 / 12.0, 0.001));
      expect(EklavyaTypography.caption.color, equals(EklavyaColors.textPrimary));

      expect(EklavyaTypography.button.fontSize, equals(16.0));
      expect(EklavyaTypography.button.fontWeight, equals(FontWeight.w600));
      expect(EklavyaTypography.button.height, closeTo(24.0 / 16.0, 0.001));
      expect(EklavyaTypography.button.color, equals(EklavyaColors.textPrimary));
    });
  });
}
