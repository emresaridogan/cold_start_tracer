## 0.1.0

Initial release.

- **True cold start in pure Dart:** `preMainMs` (OS process creation to `main()`) via `sysctl` on iOS/macOS and `/proc` + `CLOCK_BOOTTIME` on Android/Linux via `dart:ffi`. No native plugin code.
- **Raster-accurate TTID and TTFD:** Engine `FrameTiming` wall-clock stamps (`ttidFromProcessStartMs` / `ttfdFromProcessStartMs`), not frame build callbacks.
- **Reliability flags:** iOS prewarming, backgrounding during startup, and implausible pre-main (`ColdStartAnomaly`, `isReliable`).
- **Custom span waterfall & minimal mode:** `startSpan`/`endSpan`, `traceSync`, `traceAsync`, plus DevTools Timeline events, or TTID/TTFD-only tracking without custom spans (`TtfdScope` / `TtfdBoundary` / `TtfdController`).
- **One-command Android CLI (`dart run cold_start_tracer`):**
  - `run`: Builds/installs Android APK with `--dart-define=COLD_START_TRACER_CLI=true`, captures chunked `logcat` reports automatically (or falls back to zero-setup Android OS `TotalTime`/`Displayed`/`Fully drawn` in Basic mode), and opens an offline HTML report.
  - `compare`: Sequential Before-then-After A/B comparison across two APKs (auto `uninstall + install` once when switching), two installed packages, or two JSON files — with screen-recorded Visual TTFD, configurable filmstrip (`--record-seconds`, `--frame-interval`), and English/Turkish (`--lang en|tr`) HTML reports.
  - `report`: Renders HTML offline from saved single, multi-run, or comparison JSON with `--baseline` diffing and `--budget` CI gating (exit code `1` on violations).
- **Exporters:** Self-contained HTML (`ColdStartHtmlExporter`, `ColdStartComparisonHtmlExporter`), JSON (`ColdStartJsonExporter` encode & decode), console waterfall (`ColdStartConsoleExporter`), and Chrome Trace Event / Perfetto (`ColdStartTraceEventExporter`).
- **Production-safe:** Bounded memory, zero dependencies beyond the Flutter SDK.
