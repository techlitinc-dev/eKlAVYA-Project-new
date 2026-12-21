import 'package:eklavya_app/core/design_system/tokens/colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Light Lavender color tokens exactness (tokens.css parity)', () {
    test('canvas, brand, semantic, glass, and typography hex values', () {
      // Canvas gradient
      expect(EklavyaColors.glassBgGradientStart.toARGB32(), equals(0xFFFAF8FF));
      expect(EklavyaColors.glassBgGradientMid.toARGB32(), equals(0xFFF8F5FF));
      expect(EklavyaColors.glassBgGradientEnd.toARGB32(), equals(0xFFF1EAFF));

      // Base & Brand
      expect(EklavyaColors.pearl.toARGB32(), equals(0xFFFFFFFF));
      expect(EklavyaColors.softPink.toARGB32(), equals(0xFFEADFFF));
      expect(EklavyaColors.primary.toARGB32(), equals(0xFFA78BFA));
      expect(EklavyaColors.primaryMid.toARGB32(), equals(0xFF8B5CF6));
      expect(EklavyaColors.primaryStrong.toARGB32(), equals(0xFF6D45C6));
      expect(EklavyaColors.primaryVariant.toARGB32(), equals(0xFF6D45C6));
      expect(EklavyaColors.primaryDeep.toARGB32(), equals(0xFF5732A8));
      expect(EklavyaColors.secondary.toARGB32(), equals(0xFF7C3AED));
      expect(EklavyaColors.accentOrchid.toARGB32(), equals(0xFFD946EF));

      // Semantic & Status Tints
      expect(EklavyaColors.success.toARGB32(), equals(0xFF059669));
      expect(EklavyaColors.warning.toARGB32(), equals(0xFFB45309));
      expect(EklavyaColors.error.toARGB32(), equals(0xFFE11D48));
      expect(EklavyaColors.dangerText.toARGB32(), equals(0xFFBE123C));
      expect(EklavyaColors.emeraldBg.toARGB32(), equals(0xFFECFDF5));
      expect(EklavyaColors.emeraldText.toARGB32(), equals(0xFF047857));
      expect(EklavyaColors.amberBg.toARGB32(), equals(0xFFFFFBEB));
      expect(EklavyaColors.amberText.toARGB32(), equals(0xFFB45309));
      expect(EklavyaColors.roseBg.toARGB32(), equals(0xFFFFF1F2));
      expect(EklavyaColors.roseText.toARGB32(), equals(0xFFBE123C));

      // Frosted Pearl-White Glass
      expect(
        EklavyaColors.glassSurface.toARGB32(),
        equals(Colors.white.withValues(alpha: 0.62).toARGB32()),
      );
      expect(
        EklavyaColors.glassSurfaceStrong.toARGB32(),
        equals(Colors.white.withValues(alpha: 0.84).toARGB32()),
      );
      expect(
        EklavyaColors.glassBorder.toARGB32(),
        equals(const Color(0xFFA78BFA).withValues(alpha: 0.26).toARGB32()),
      );
      expect(
        EklavyaColors.glassHighlight.toARGB32(),
        equals(Colors.white.withValues(alpha: 0.95).toARGB32()),
      );

      // Typography & Interaction Overlays
      expect(EklavyaColors.textPrimary.toARGB32(), equals(0xFF30204F));
      expect(EklavyaColors.textSecondary.toARGB32(), equals(0xFF6B5B85));
      expect(EklavyaColors.textMuted.toARGB32(), equals(0xFF807394));
      expect(
        EklavyaColors.textDisabled.toARGB32(),
        equals(const Color(0xFF807394).withValues(alpha: 0.48).toARGB32()),
      );
      expect(EklavyaColors.glassFallbackSolid.toARGB32(), equals(0xFFFBF9FF));
      expect(
        EklavyaColors.pressedOverlay.toARGB32(),
        equals(const Color(0xFFA78BFA).withValues(alpha: 0.10).toARGB32()),
      );
      expect(
        EklavyaColors.focusRing.toARGB32(),
        equals(const Color(0xFF8B5CF6).withValues(alpha: 0.28).toARGB32()),
      );
      expect(
        EklavyaColors.shadow.toARGB32(),
        equals(const Color(0xFF6D45C6).withValues(alpha: 0.10).toARGB32()),
      );
      expect(
        EklavyaColors.scrim.toARGB32(),
        equals(const Color(0xFF30204F).withValues(alpha: 0.26).toARGB32()),
      );
    });

    test('CTA and lavender text gradients match tokens.css stops', () {
      final cta = EklavyaColors.ctaGradient;
      expect(cta.colors.map((c) => c.toARGB32()).toList(), equals([
        0xFFA78BFA,
        0xFF8B5CF6,
        0xFF6D45C6,
      ]));
      expect(cta.stops, equals([0.0, 0.48, 1.0]));

      final txtGrad = EklavyaColors.textGradientLavender;
      expect(txtGrad.colors.map((c) => c.toARGB32()).toList(), equals([
        0xFF6D45C6,
        0xFF8B5CF6,
        0xFFC026D3,
      ]));
      expect(txtGrad.stops, equals([0.0, 0.45, 1.0]));
    });
  });
}
