# `cold_start_tracer` Example Project

Runnable Android Flutter example demonstrating every `cold_start_tracer` workflow:

- `lib/main.dart`: Full instrumentation (`Pre-main`, `TTID`, `TTFD`, custom spans, configurable `--dart-define=SIMULATED_DELAY_MS`).
- `lib/main_minimal.dart`: TTID & TTFD only, with zero custom span names.
- `cold_start_budget.json`: Sample CI performance budget config.
- `sample_reports/`: Offline `before.json` & `after.json` fixtures for testing reports and comparisons without a connected device.

All commands below assume you are inside `example/`:

```bash
cd example
flutter pub get
```

---

## 1. Single-command Android cold start report (default)

Builds a release APK with `--dart-define=COLD_START_TRACER_CLI=true`, installs it, runs 1 cold start, writes `cold_start_report/report.html` + `report.json`, and opens the browser:

```bash
dart run cold_start_tracer
```

## 2. Multi-run benchmark + warmup + CI budget

```bash
dart run cold_start_tracer run \
  --runs 5 \
  --warmup 1 \
  --budget cold_start_budget.json \
  --output cold_start_report/bench.html
```

## 3. TTID & TTFD only (no custom spans)

Uses `lib/main_minimal.dart` and hides span waterfall/tables:

```bash
dart run cold_start_tracer run \
  -t lib/main_minimal.dart \
  --runs 3 \
  --no-spans \
  --output cold_start_report/minimal.html
```

## 4. Zero-setup Basic mode + Filmstrip & Visual TTFD

Measures Android OS TTID (`am start -W`) and screen-recorded Visual TTFD without relying on Dart spans:

```bash
dart run cold_start_tracer run \
  --mode basic \
  --filmstrip \
  --record-seconds 6 \
  --frame-interval 0.5 \
  --output cold_start_report/basic.html
```

## 5. Before vs After A/B comparison (live Android + Filmstrip)

Build a simulated "slow" APK and a "fast" APK right from this example, then run a sequential Before → After comparison with filmstrip screenshots and Turkish output:

```bash
# Build simulated "before" (1800 ms delay) and "after" (300 ms delay) APKs
flutter build apk --release --dart-define=SIMULATED_DELAY_MS=1800
cp build/app/outputs/flutter-apk/app-release.apk before.apk

flutter build apk --release --dart-define=SIMULATED_DELAY_MS=300
cp build/app/outputs/flutter-apk/app-release.apk after.apk

# Run sequential Before → After comparison (finishes all Before runs, then switches once to After)
dart run cold_start_tracer compare \
  --before before.apk \
  --after after.apk \
  --before-label "Slow (1800ms)" \
  --after-label "Fast (300ms)" \
  --runs 3 \
  --record-seconds 6 \
  --frame-interval 0.5 \
  --lang tr \
  --output cold_start_report/compare_tr.html
```

*(You can also compare two already-installed packages with `--before-package` & `--after-package`, or omit `--after` to automatically build the current project.)*

## 6. Offline reports & comparisons (no Android device needed)

Generate an HTML report with baseline diff and CI budget gate from the bundled fixtures:

```bash
dart run cold_start_tracer report sample_reports/after.json \
  --baseline sample_reports/before.json \
  --budget cold_start_budget.json \
  --output cold_start_report/offline_report.html
```

Generate a Before vs After comparison HTML in Turkish or English:

```bash
dart run cold_start_tracer compare \
  sample_reports/before.json \
  sample_reports/after.json \
  --before-label "Önceki sürüm" \
  --after-label "Yeni build" \
  --lang tr \
  --output cold_start_report/offline_compare_tr.html
```
