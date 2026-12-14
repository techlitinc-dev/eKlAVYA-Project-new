import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/design_system/tokens/colors.dart';
import 'package:eklavya_app/core/design_system/tokens/motion.dart';
import 'package:eklavya_app/core/design_system/tokens/shapes.dart';
import 'package:eklavya_app/core/design_system/tokens/spacing.dart';
import 'package:eklavya_app/core/design_system/tokens/typography.dart';

void main() {
  group('Color tokens exactness per text.md §2.1', () {
    test('exact ARGB hex values including alpha channels', () {
      expect(EklavyaColors.glassBgGradientStart.toARGB32(), equals(0xFF0B1026));
      expect(EklavyaColors.glassBgGradientMid.toARGB32(), equals(0xFF141E3A));
      expect(EklavyaColors.glassBgGradientEnd.toARGB32(), equals(0xFF0B1026));
      expect(EklavyaColors.primary.toARGB32(), equals(0xFF6C5CE7));
      expect(EklavyaColors.primaryVariant.toARGB32(), equals(0xFFA29BFE));
      expect(EklavyaColors.secondary.toARGB32(), equals(0xFF00CEC9));
      expect(EklavyaColors.success.toARGB32(), equals(0xFF00B894));
      expect(EklavyaColors.warning.toARGB32(), equals(0xFFFDCB6E));
      expect(EklavyaColors.error.toARGB32(), equals(0xFFD63031));
      expect(EklavyaColors.glassSurface.toARGB32(), equals(0x14FFFFFF));
      expect(EklavyaColors.glassSurfaceStrong.toARGB32(), equals(0x24FFFFFF));
      expect(EklavyaColors.glassBorder.toARGB32(), equals(0x40FFFFFF));
      expect(EklavyaColors.glassHighlight.toARGB32(), equals(0x73FFFFFF));
      expect(EklavyaColors.textPrimary.toARGB32(), equals(0xFFF5F6FA));
      expect(EklavyaColors.textSecondary.toARGB32(), equals(0xB8F5F6FA));
      expect(EklavyaColors.textDisabled.toARGB32(), equals(0x61F5F6FA));
      expect(EklavyaColors.glassFallbackSolid.toARGB32(), equals(0xFF1B2547));
      expect(EklavyaColors.pressedOverlay.toARGB32(), equals(0x0AFFFFFF));
      expect(EklavyaColors.focusRing.toARGB32(), equals(0x99A29BFE));
      expect(EklavyaColors.shadow.toARGB32(), equals(0x4D000000));
      expect(EklavyaColors.scrim.toARGB32(), equals(0x73000000));
    });
  });

  group('Shape and blur tokens per text.md §2.2 & §2.5', () {
    test('radii values', () {
      expect(EklavyaShapes.radiusS, equals(8.0));
      expect(EklavyaShapes.radiusM, equals(16.0));
      expect(EklavyaShapes.radiusL, equals(24.0));
      expect(EklavyaShapes.radiusXL, equals(32.0));
    });

    test('blur values', () {
      expect(EklavyaShapes.blurSmall, equals(8.0));
      expect(EklavyaShapes.blurMedium, equals(16.0));
      expect(EklavyaShapes.blurLarge, equals(24.0));
    });

    test('elevation values', () {
      expect(EklavyaShapes.elevationLow, equals(2.0));
      expect(EklavyaShapes.elevationMedium, equals(6.0));
      expect(EklavyaShapes.elevationHigh, equals(12.0));
    });
  });

  group('Spacing tokens per text.md §2.5 & §2.8', () {
    test('spacing increments and 48px touch target', () {
      expect(EklavyaSpacing.space1, equals(4.0));
      expect(EklavyaSpacing.space2, equals(8.0));
      expect(EklavyaSpacing.space3, equals(12.0));
      expect(EklavyaSpacing.space4, equals(16.0));
      expect(EklavyaSpacing.space6, equals(24.0));
      expect(EklavyaSpacing.space8, equals(32.0));
      expect(EklavyaSpacing.space12, equals(48.0));
      expect(EklavyaSpacing.minTouchTarget, equals(48.0));
    });
  });

  group('Motion tokens per text.md §2.7', () {
    test('durations and curve', () {
      expect(EklavyaMotion.motionFast, equals(const Duration(milliseconds: 150)));
      expect(EklavyaMotion.motionBase, equals(const Duration(milliseconds: 250)));
      expect(EklavyaMotion.motionSlow, equals(const Duration(milliseconds: 400)));
      expect(EklavyaMotion.instant, equals(Duration.zero));
      expect(EklavyaMotion.motionEasing, equals(Curves.fastOutSlowIn));
    });
  });

  group('Typography tokens per text.md §2.6', () {
    test('font sizes, weights, and line heights', () {
      expect(EklavyaTypography.display.fontSize, equals(32.0));
      expect(EklavyaTypography.display.fontWeight, equals(FontWeight.w700));
      expect(EklavyaTypography.display.height, closeTo(40.0 / 32.0, 0.001));

      expect(EklavyaTypography.h1.fontSize, equals(24.0));
      expect(EklavyaTypography.h1.fontWeight, equals(FontWeight.w600));
      expect(EklavyaTypography.h1.height, closeTo(32.0 / 24.0, 0.001));

      expect(EklavyaTypography.h2.fontSize, equals(20.0));
      expect(EklavyaTypography.h2.fontWeight, equals(FontWeight.w600));
      expect(EklavyaTypography.h2.height, closeTo(28.0 / 20.0, 0.001));

      expect(EklavyaTypography.body.fontSize, equals(16.0));
      expect(EklavyaTypography.body.fontWeight, equals(FontWeight.w400));
      expect(EklavyaTypography.body.height, closeTo(24.0 / 16.0, 0.001));

      expect(EklavyaTypography.bodySmall.fontSize, equals(14.0));
      expect(EklavyaTypography.bodySmall.fontWeight, equals(FontWeight.w400));
      expect(EklavyaTypography.bodySmall.height, closeTo(20.0 / 14.0, 0.001));

      expect(EklavyaTypography.caption.fontSize, equals(12.0));
      expect(EklavyaTypography.caption.fontWeight, equals(FontWeight.w500));
      expect(EklavyaTypography.caption.height, closeTo(16.0 / 12.0, 0.001));

      expect(EklavyaTypography.button.fontSize, equals(14.0));
      expect(EklavyaTypography.button.fontWeight, equals(FontWeight.w600));
      expect(EklavyaTypography.button.height, closeTo(20.0 / 14.0, 0.001));
    });
  });
}

