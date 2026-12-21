import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../design_system/glass_capabilities.dart';
import '../design_system/tokens/motion.dart';

/// GoRouter-level and sheet motion primitives aligned with `tokens.css`
/// (`Task 14.1`).
abstract final class EklavyaPageTransitions {
  /// Standard page entrance: fade + 8 px upward rise over [EklavyaMotion.base]
  /// (`250 ms`, `EklavyaMotion.standard`).
  static CustomTransitionPage<T> fadeRisePage<T>({
    required LocalKey key,
    required Widget child,
    String? name,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      name: name,
      child: child,
      transitionDuration: EklavyaMotion.base,
      reverseTransitionDuration: EklavyaMotion.fast,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (GlassCapabilities.isReducedMotion(context)) {
          return child;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: EklavyaMotion.standard,
        );
        return FadeTransition(
          opacity: curved,
          child: AnimatedBuilder(
            animation: curved,
            builder: (context, c) => Transform.translate(
              offset: Offset(0, 8.0 * (1.0 - curved.value)),
              child: c,
            ),
            child: child,
          ),
        );
      },
    );
  }

  /// Shared-axis transition for bottom-nav / shell tab switches.
  static CustomTransitionPage<T> sharedAxisTabPage<T>({
    required LocalKey key,
    required Widget child,
    String? name,
  }) {
    return CustomTransitionPage<T>(
      key: key,
      name: name,
      child: child,
      transitionDuration: EklavyaMotion.base,
      reverseTransitionDuration: EklavyaMotion.fast,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (GlassCapabilities.isReducedMotion(context)) {
          return child;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: EklavyaMotion.standard,
        );
        return FadeTransition(
          opacity: curved,
          child: AnimatedBuilder(
            animation: curved,
            builder: (context, c) => Transform.translate(
              offset: Offset(12.0 * (1.0 - curved.value), 0),
              child: c,
            ),
            child: child,
          ),
        );
      },
    );
  }
}

/// Sheet entrance wrapper: 24 px slide + scrim fade (`150 ms` `EklavyaMotion.fast`).
class EklavyaSheetTransition extends StatelessWidget {
  const EklavyaSheetTransition({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (GlassCapabilities.isReducedMotion(context)) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: EklavyaMotion.standard,
    );
    return FadeTransition(
      opacity: curved,
      child: AnimatedBuilder(
        animation: curved,
        builder: (context, c) => Transform.translate(
          offset: Offset(0, 24.0 * (1.0 - curved.value)),
          child: c,
        ),
        child: child,
      ),
    );
  }
}
