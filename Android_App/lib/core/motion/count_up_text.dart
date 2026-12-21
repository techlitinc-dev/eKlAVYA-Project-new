import 'package:flutter/widgets.dart';

import '../design_system/glass_capabilities.dart';
import '../design_system/tokens/motion.dart';

/// Animated numeric KPI/score counter (`600 ms`, `EklavyaMotion.standard`)
/// honoring reduced motion (`Task 14.1`).
class CountUpText extends StatefulWidget {
  const CountUpText({
    super.key,
    required this.value,
    this.duration = const Duration(milliseconds: 600),
    this.fractionDigits = 0,
    this.prefix = '',
    this.suffix = '',
    this.style,
    this.textAlign,
  });

  final num value;
  final Duration duration;
  final int fractionDigits;
  final String prefix;
  final String suffix;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  State<CountUpText> createState() => _CountUpTextState();
}

class _CountUpTextState extends State<CountUpText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animation;
  double _from = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _animation = Tween<double>(
      begin: 0,
      end: widget.value.toDouble(),
    ).animate(
      CurvedAnimation(parent: _controller, curve: EklavyaMotion.standard),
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
  void didUpdateWidget(covariant CountUpText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _from = _animation.value;
      _animation = Tween<double>(
        begin: _from,
        end: widget.value.toDouble(),
      ).animate(
        CurvedAnimation(parent: _controller, curve: EklavyaMotion.standard),
      );
      if (GlassCapabilities.isReducedMotion(context)) {
        _controller.value = 1.0;
      } else {
        _controller
          ..reset()
          ..forward();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _format(double v) {
    final formatted = widget.fractionDigits > 0
        ? v.toStringAsFixed(widget.fractionDigits)
        : v.round().toString();
    return '${widget.prefix}$formatted${widget.suffix}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) => Text(
        _format(_animation.value),
        style: widget.style,
        textAlign: widget.textAlign,
      ),
    );
  }
}
