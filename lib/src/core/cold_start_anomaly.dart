/// Conditions that make a cold start measurement unreliable.
enum ColdStartAnomaly {
  /// iOS launched the process ahead of the user (prewarming); pre-main time is discarded.
  prewarmed,

  /// The app went to the background before TTFD, so the timings include idle time.
  backgrounded,

  /// The process started long before `main()` (e.g. by a push or service); pre-main time is discarded.
  preMainTooLong,
}
