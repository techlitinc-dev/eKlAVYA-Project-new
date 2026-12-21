import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Light Lavender Luxury color tokens mapped verbatim from
/// `Frontend_Website/src/styles/tokens.css`.
abstract final class EklavyaColors {
  // ─── Canvas Gradient ───
  /// Canvas gradient start: #FAF8FF
  static const Color glassBgGradientStart = Color(0xFFFAF8FF);

  /// Canvas gradient middle: #F8F5FF
  static const Color glassBgGradientMid = Color(0xFFF8F5FF);

  /// Canvas gradient end: #F1EAFF
  static const Color glassBgGradientEnd = Color(0xFFF1EAFF);

  // ─── Base & Brand ───
  /// Pearl white: #FFFFFF
  static const Color pearl = Color(0xFFFFFFFF);

  /// Soft lavender-pink wash: #EADFFF
  static const Color softPink = Color(0xFFEADFFF);

  /// Primary lavender: #A78BFA
  static const Color primary = Color(0xFFA78BFA);

  /// Primary mid violet: #8B5CF6
  static const Color primaryMid = Color(0xFF8B5CF6);

  /// Primary strong violet: #6D45C6
  static const Color primaryStrong = Color(0xFF6D45C6);

  /// Primary variant alias matching `--color-primary-variant`: #6D45C6
  static const Color primaryVariant = primaryStrong;

  /// Primary deep violet: #5732A8
  static const Color primaryDeep = Color(0xFF5732A8);

  /// Secondary violet: #7C3AED
  static const Color secondary = Color(0xFF7C3AED);

  /// Accent orchid: #D946EF
  static const Color accentOrchid = Color(0xFFD946EF);

  // ─── Semantic Status & Tints ───
  /// Semantic success: #059669
  static const Color success = Color(0xFF059669);

  /// Semantic warning: #B45309
  static const Color warning = Color(0xFFB45309);

  /// Semantic error: #E11D48
  static const Color error = Color(0xFFE11D48);

  /// AA-readable danger text on light glass: #BE123C
  static const Color dangerText = Color(0xFFBE123C);

  /// Emerald status tint background: #ECFDF5
  static const Color emeraldBg = Color(0xFFECFDF5);

  /// Emerald status tint text: #047857
  static const Color emeraldText = Color(0xFF047857);

  /// Amber status tint background: #FFFBEB
  static const Color amberBg = Color(0xFFFFFBEB);

  /// Amber status tint text: #B45309
  static const Color amberText = Color(0xFFB45309);

  /// Rose status tint background: #FFF1F2
  static const Color roseBg = Color(0xFFFFF1F2);

  /// Rose status tint text: #BE123C
  static const Color roseText = Color(0xFFBE123C);

  // ─── Frosted Pearl-White Glass Surfaces ───
  /// Glass surface (White @ 62%): #9EFFFFFF
  static const Color glassSurface = Color(0x9EFFFFFF);

  /// Strong glass surface (White @ 84%): #D6FFFFFF
  static const Color glassSurfaceStrong = Color(0xD6FFFFFF);

  /// Glass border (#A78BFA @ 26%): #42A78BFA
  static const Color glassBorder = Color(0x42A78BFA);

  /// Top specular highlight (White @ 95%): #F2FFFFFF
  static const Color glassHighlight = Color(0xF2FFFFFF);

  // ─── Typography & Interaction Overlays ───
  /// Primary text: #30204F
  static const Color textPrimary = Color(0xFF30204F);

  /// Secondary text: #6B5B85
  static const Color textSecondary = Color(0xFF6B5B85);

  /// Muted text: #807394
  static const Color textMuted = Color(0xFF807394);

  /// Disabled text (#807394 @ 48%): #7A807394
  static const Color textDisabled = Color(0x7A807394);

  /// Opaque fallback solid surface when blur is disabled: #FBF9FF
  static const Color glassFallbackSolid = Color(0xFFFBF9FF);

  /// Pressed overlay (#A78BFA @ 10%): #1AA78BFA
  static const Color pressedOverlay = Color(0x1AA78BFA);

  /// Focus ring (#8B5CF6 @ 28%): #478B5CF6
  static const Color focusRing = Color(0x478B5CF6);

  /// Elevation shadow (#6D45C6 @ 10%): #1A6D45C6
  static const Color shadow = Color(0x1A6D45C6);

  /// Dialog / sheet scrim (#30204F @ 26%): #4230204F
  static const Color scrim = Color(0x4230204F);

  // ─── Gradients ───
  /// Primary CTA gradient (135 deg: #A78BFA -> #8B5CF6 @ 48% -> #6D45C6).
  static LinearGradient get ctaGradient => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[primary, primaryMid, primaryStrong],
        stops: <double>[0.0, 0.48, 1.0],
      );

  /// Lavender display text gradient (94 deg: #6D45C6 -> #8B5CF6 @ 45% -> #C026D3).
  static LinearGradient get textGradientLavender => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        transform: GradientRotation(4 * math.pi / 180),
        colors: <Color>[primaryStrong, primaryMid, Color(0xFFC026D3)],
        stops: <double>[0.0, 0.45, 1.0],
      );
}
