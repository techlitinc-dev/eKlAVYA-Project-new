import 'package:material_ui/material_ui.dart';

/// Design tokens for colors specified in Phase 03 text.md §2.1.
abstract final class EklavyaColors {
  /// Gradient top: #0B1026
  static const Color glassBgGradientStart = Color(0xFF0B1026);

  /// Gradient middle: #141E3A
  static const Color glassBgGradientMid = Color(0xFF141E3A);

  /// Gradient bottom: #0B1026
  static const Color glassBgGradientEnd = Color(0xFF0B1026);

  /// Brand / actions / progress: #6C5CE7
  static const Color primary = Color(0xFF6C5CE7);

  /// Focus / links / accents: #A29BFE
  static const Color primaryVariant = Color(0xFFA29BFE);

  /// Indeterminate progress: #00CEC9
  static const Color secondary = Color(0xFF00CEC9);

  /// Semantic success: #00B894
  static const Color success = Color(0xFF00B894);

  /// Semantic warning: #FDCB6E
  static const Color warning = Color(0xFFFDCB6E);

  /// Semantic error / danger: #D63031
  static const Color error = Color(0xFFD63031);

  /// Default translucent glass surface (White 8%): #14FFFFFF
  static const Color glassSurface = Color(0x14FFFFFF);

  /// Strong glass surface for inputs, rows, chips (White 14%): #24FFFFFF
  static const Color glassSurfaceStrong = Color(0x24FFFFFF);

  /// Subtle glass border (White 25%): #40FFFFFF
  static const Color glassBorder = Color(0x40FFFFFF);

  /// Top specular highlight (White 45%): #73FFFFFF
  static const Color glassHighlight = Color(0x73FFFFFF);

  /// Primary body & heading text: #F5F6FA
  static const Color textPrimary = Color(0xFFF5F6FA);

  /// Supporting & caption text (72% alpha): #B8F5F6FA
  static const Color textSecondary = Color(0xB8F5F6FA);

  /// Inactive / disabled text (38% alpha): #61F5F6FA
  static const Color textDisabled = Color(0x61F5F6FA);

  /// Opaque fallback solid surface when blur is disabled: #1B2547
  static const Color glassFallbackSolid = Color(0xFF1B2547);

  /// Interactive press feedback overlay (White 4%): #0AFFFFFF
  static const Color pressedOverlay = Color(0x0AFFFFFF);

  /// Outer focus ring color (60% alpha): #99A29BFE
  static const Color focusRing = Color(0x99A29BFE);

  /// Elevation shadow color (Black 30%): #4D000000
  static const Color shadow = Color(0x4D000000);

  /// Scrim color for dialogs/sheets (Black 45%): #73000000
  static const Color scrim = Color(0x73000000);
}

