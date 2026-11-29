/// High-resolution monotonic clock backed by [Stopwatch] to prevent wall-clock drift.
final class MonotonicClock {
  /// Creates a stopped clock.
  MonotonicClock() : _stopwatch = Stopwatch();

  final Stopwatch _stopwatch;

  /// Whether the clock is running.
  bool get isRunning => _stopwatch.isRunning;

  /// Starts the clock if stopped.
  void start() {
    if (!_stopwatch.isRunning) {
      _stopwatch.start();
    }
  }

  /// Resets to zero and starts.
  void restart() {
    _stopwatch
      ..reset()
      ..start();
  }

  /// Stops the clock.
  void stop() {
    if (_stopwatch.isRunning) {
      _stopwatch.stop();
    }
  }

  /// Elapsed time with microsecond resolution.
  double get elapsedMilliseconds => _stopwatch.elapsedMicroseconds / 1000.0;
}
