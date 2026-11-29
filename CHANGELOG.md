## 0.1.0

Initial release.

- True cold start in pure Dart: `preMainMs` (OS process creation to `main()`) via `sysctl` on iOS/macOS and `/proc` on Android/Linux. No native plugin code.
- Raster-accurate TTID and TTFD from engine `FrameTiming` wall-clock stamps, not frame build callbacks.
- `ttidFromProcessStartMs` / `ttfdFromProcessStartMs` for the cold start numbers users actually feel.
- Reliability flags: iOS prewarming, backgrounding during startup, implausible pre-main (`ColdStartAnomaly`, `isReliable`).
- Custom span waterfall with `startSpan`/`endSpan`, `traceSync` and `traceAsync`.
- Exporters: JSON (analytics-ready), console waterfall, Chrome Trace Event / Perfetto.
- Spans show up in the DevTools Performance view.
- `ColdStartBudget` for regression checks in tests and CI.
- Declarative TTFD with `TtfdScope` / `TtfdBoundary` / `TtfdController`.
- Bounded memory, zero dependencies beyond Flutter, all six platforms.
