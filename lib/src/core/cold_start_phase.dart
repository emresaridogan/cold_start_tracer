/// Execution phase of a cold start trace span.
enum ColdStartPhase {
  /// App bootstrap work in `main()` before Flutter is initialized.
  bootstrap,

  /// Flutter binding initialization.
  binding,

  /// First rasterized frame marker.
  ttid,

  /// Full display frame marker.
  ttfd,

  /// Any app-specific startup work.
  custom,
}
