import 'package:flutter/widgets.dart';
import 'tokens/motion.dart';

/// Centralized capabilities detector for glassmorphism effects and animations.
/// Reads accessibility settings and system capabilities without scattering
/// platform checks throughout widgets.
abstract final class GlassCapabilities {
  /// Test or benchmark override for blur capability.
  static bool? overrideBlurEnabled;

  /// Debug override for catalog toggling.
  static bool? debugBlurOverride;

  /// Test or benchmark override for reduced motion capability.
  static bool? overrideReducedMotion;

  /// Whether the glass blur effect is enabled on this device/configuration.
  /// When false, surfaces render the opaque [EklavyaColors.glassFallbackSolid] surface.
  static bool isBlurEnabled([BuildContext? context]) {
    if (debugBlurOverride != null) {
      return debugBlurOverride!;
    }
    if (overrideBlurEnabled != null) {
      return overrideBlurEnabled!;
    }
    // In Flutter, BackdropFilter is fully supported on Android, iOS, macOS, Windows, Linux.
    return true;
  }

  /// Whether the user has requested reduced motion.
  /// When true, animated widgets snap instantly to their final state.
  static bool isReducedMotion(BuildContext context) {
    if (overrideReducedMotion != null) {
      return overrideReducedMotion!;
    }
    return MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  }

  /// Returns the effective transition duration honoring accessibility preferences.
  static Duration getDuration(BuildContext context, Duration standardDuration) {
    if (isReducedMotion(context)) {
      return EklavyaMotion.instant;
    }
    return standardDuration;
  }
}
