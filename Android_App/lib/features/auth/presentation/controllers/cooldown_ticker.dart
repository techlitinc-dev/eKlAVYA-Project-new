import 'dart:async';

/// Single-second countdown ticker that invokes [onTick] until reaching `0`.
class CooldownTicker {
  CooldownTicker({this.tickInterval = const Duration(seconds: 1)});

  final Duration tickInterval;
  Timer? _timer;

  void start(int seconds, void Function(int remaining) onTick) {
    stop();
    if (seconds <= 0) {
      onTick(0);
      return;
    }
    var remaining = seconds;
    onTick(remaining);
    _timer = Timer.periodic(tickInterval, (timer) {
      remaining--;
      if (remaining <= 0) {
        timer.cancel();
        _timer = null;
        onTick(0);
      } else {
        onTick(remaining);
      }
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
