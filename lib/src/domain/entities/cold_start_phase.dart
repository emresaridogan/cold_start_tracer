/// Execution phase of a cold start trace span.
enum ColdStartPhase {
  bootstrap,
  binding,
  ttid,
  ttfd,
  custom,
}
