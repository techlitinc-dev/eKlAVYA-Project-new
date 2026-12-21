import 'package:flutter/widgets.dart';

import '../design_system/glass_capabilities.dart';
import '../design_system/tokens/motion.dart';

/// Subtle fade + 8 px upward rise entrance honoring reduced motion (`Task 14.2`).
class FadeRiseEntrance extends StatefulWidget {
  const FadeRiseEntrance({
    super.key,
    required this.child,
    this.duration = EklavyaMotion.base,
  });

  final Widget child;
  final Duration duration;

  @override
  State<FadeRiseEntrance> createState() => _FadeRiseEntranceState();
}

class _FadeRiseEntranceState extends State<FadeRiseEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: EklavyaMotion.standard,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GlassCapabilities.isReducedMotion(context)) {
      _controller.value = 1.0;
    } else if (_controller.status == AnimationStatus.dismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (GlassCapabilities.isReducedMotion(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _curved,
      child: AnimatedBuilder(
        animation: _curved,
        builder: (context, c) => Transform.translate(
          offset: Offset(0, 8.0 * (1.0 - _curved.value)),
          child: c,
        ),
        child: widget.child,
      ),
    );
  }
}
