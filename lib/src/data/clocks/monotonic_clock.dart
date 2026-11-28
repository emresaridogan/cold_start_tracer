/// High-resolution monotonic clock backed by [Stopwatch] to prevent wall-clock drift.
final class MonotonicClock {
  MonotonicClock() : _stopwatch = Stopwatch();

  final Stopwatch _stopwatch;

  bool get isRunning => _stopwatch.isRunning;

  void start() {
    if (!_stopwatch.isRunning) {
      _stopwatch.start();
    }
  }

  void restart() {
    _stopwatch
      ..reset()
      ..start();
  }

  void stop() {
    if (_stopwatch.isRunning) {
      _stopwatch.stop();
    }
  }

  double get elapsedMilliseconds => _stopwatch.elapsedMicroseconds / 1000.0;
}
