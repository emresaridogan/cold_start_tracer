# cold_start_tracer

[![pub package](https://img.shields.io/pub/v/cold_start_tracer.svg)](https://pub.dev/packages/cold_start_tracer)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/emresaridogan/cold_start_tracer/blob/main/LICENSE)

**True cold start, TTID, TTFD, one-command Android CLI & offline HTML reports for Flutter — in pure Dart.**

Measures from the moment the OS created your process to the frame the GPU
actually finished, breaks the time in between into a waterfall (or tracks TTID
& TTFD alone), compares Before-vs-After builds with alternating ABBA runs and
screen-recorded filmstrips, and exports self-contained HTML reports and CI
budget gates.

```text
╔═════════════════════════════════════════════════════════════════════════════╗
║ Cold Start Report                                                           ║
╠═════════════════════════════════════════════════════════════════════════════╣
║ Pre-main: 187.2 ms  │  TTID: 96.4 ms  │  TTFD: 412.8 ms  │  Total: 412.8 ms ║
╟─────────────────────────────────────────────────────────────────────────────╢
║ binding    flutter_binding  completed  │█·······················│   14.2 ms ║
║ bootstrap  firebase_init    completed  │███·····················│   46.5 ms ║
║ ttid       first_frame      completed  │·····█··················│    0.0 ms ║
║ custom     load_feed        completed  │·····█████████████████··│  297.6 ms ║
║ ttfd       feed_ttfd        completed  │·······················█│    0.0 ms ║
╚═════════════════════════════════════════════════════════════════════════════╝
```

## Why this package

| | `Stopwatch` in `main()` + `addPostFrameCallback` | **cold_start_tracer** |
|---|---|---|
| Time before `main()` (process, engine, Dart VM) | invisible | **measured** (`preMainMs`) |
| First frame endpoint | frame *built* | frame *rasterized* (engine `FrameTiming`) |
| Prewarmed / backgrounded launches | silently skew data | **flagged** (`isReliable`) |
| Where the time went | one number | **waterfall of your own spans** |
| Native code / plugin setup | none | **none** — pure Dart + `dart:ffi` |
| One-command Android benchmark & HTML | — | **`dart run cold_start_tracer`** |
| Before vs After A/B filmstrip compare | — | **ABBA + Visual TTFD (`compare`)** |
| Perfetto / DevTools | — | **trace export + Timeline events** |
| Regression gate in CI | — | **`ColdStartBudget` + CLI exit codes** |

- **Pre-main without native code.** Reads the OS process start via `sysctl`
  (iOS/macOS) and `/proc` + `CLOCK_BOOTTIME` (Android/Linux) through `dart:ffi`.
  No Kotlin, Swift, `ContentProvider` or `AppDelegate` changes.
- **Raster-accurate.** TTID and TTFD use the engine's raster-finish wall-clock
  stamp of the exact frame, so batching of timing reports and UI-thread delays
  do not leak into the number. Frames held by `deferFirstFrame()` (e.g. a
  preserved native splash) are not counted.
- **Honest data.** iOS prewarming, going to background before TTFD, and
  processes started long before `main()` (push, service) are reported as
  `ColdStartAnomaly` instead of polluting your percentiles.
- **One-command Android CLI & HTML reports.** Run `dart run cold_start_tracer`
  to build, launch on Android, and open a self-contained offline HTML report —
  even with **zero app setup** (Basic OS mode) or **Before vs After ABBA
  filmstrip comparison** (`compare`).
- **Vendor-neutral.** Reports go nowhere by default. Send the JSON map to
  Firebase Analytics, Datadog, Sentry, your backend, or a log line.
- **Production-safe.** Zero third-party dependencies beyond Flutter, bounded
  memory, works in release builds, never throws during startup.

## Platform support

| Platform | Pre-main (process start) | TTID / TTFD | CLI Runner |
|---|---|---|---|
| Android | Yes (`/proc`, 10 ms resolution) | Yes | **Yes** (`run`, `compare`, `report`) |
| iOS | Yes (`sysctl`, µs) + prewarm detection | Yes | Offline `report` / `compare` |
| macOS | Yes (`sysctl`, µs) | Yes | Offline `report` / `compare` |
| Linux | Yes (`/proc`, 10 ms resolution) | Yes | Offline `report` / `compare` |
| Windows | — (`preMainMs` is `null`) | Yes | Offline `report` / `compare` |
| Web | — (`preMainMs` is `null`) | Yes | Offline `report` / `compare` |

## Install

```bash
flutter pub add cold_start_tracer
```

Or if you only want to run the Android CLI in CI/dev without keeping runtime
tracing in production, add it under `dev_dependencies` (Basic OS mode & ABBA
`compare` work with zero code changes).

## Quick start (in-app tracing)

```dart
import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter/widgets.dart';

final tracer = ColdStartTracer();

void main() {
  tracer.startSession(); // First line of main().
  tracer.traceSync(
    name: 'flutter_binding',
    phase: ColdStartPhase.binding,
    action: WidgetsFlutterBinding.ensureInitialized,
  );
  ColdStartTtidObserver(tracer: tracer).attach(spanName: 'first_frame');

  runApp(const MyApp());
}
```

That is enough for **pre-main** and **TTID**. Add TTFD where your first screen
has real content:

```dart
TtfdBoundary(
  controller: _ttfdController, // or provide it above with TtfdScope
  isDataReady: items != null,
  spanName: 'feed_ttfd',
  child: FeedView(items: items),
)
```

```dart
// In the State that owns the screen.
late final _ttfdController = TtfdController(tracer: tracer);

@override
void dispose() {
  _ttfdController.dispose();
  super.dispose();
}
```

Prefer imperative code? Call `_ttfdController.markReady(spanName: 'feed_ttfd')`
right after the `setState` that shows the data; TTFD is taken from the raster
end of the next frame.

### TTID & TTFD only (without custom span names)

If you only want Pre-main, TTID, and TTFD without defining span names:

```dart
void main() {
  tracer.startSession();
  WidgetsFlutterBinding.ensureInitialized();
  ColdStartTtidObserver(tracer: tracer).attach();
  runApp(const MyApp());
}

// Once your first screen shows real data:
_ttfdController.markReady();
```

Run with `--no-spans` to hide span waterfalls and tables in the HTML report.

## One-command Android CLI & HTML reports

Run an Android cold start benchmark and automatically open a self-contained
offline HTML report in your browser:

```bash
# Default: builds release APK, runs 1 cold launch on Android, writes JSON + HTML, opens browser
dart run cold_start_tracer

# Multi-run benchmark with warmup, baseline diff, and CI budget gate
dart run cold_start_tracer run \
  --runs 5 \
  --warmup 1 \
  --baseline previous/report.json \
  --budget cold_start_budget.json \
  --budget-stat p50 \
  --output cold_start_report/report.html

# TTID & TTFD focused report (hide custom span waterfall/tables)
dart run cold_start_tracer run --runs 5 --no-spans

# Disable auto-opening the browser (also disabled automatically when CI=true)
dart run cold_start_tracer --no-open
```

### Before vs After A/B comparison (`compare`)

Compare a store APK vs a new build, two installed packages, or two saved JSON
reports using alternating **ABBA** launches (`A, B, B, A, ...` to cancel thermal
drift), Android `screenrecord` filmstrip thumbnails, zero-code **Visual TTFD**,
and `--lang en|tr` HTML output:

```bash
# Two APKs (auto uninstall + install when sharing the same applicationId)
dart run cold_start_tracer compare \
  --before store.apk \
  --after build/app/outputs/flutter-apk/app-release.apk \
  --before-label "Store" \
  --after-label "New build" \
  --runs 5 \
  --record-seconds 8 \
  --frame-interval 0.5 \
  --lang tr

# Store APK vs current Flutter project (builds current project automatically)
dart run cold_start_tracer compare --before store.apk --runs 5

# Two already-installed packages (no reinstall between ABBA turns)
dart run cold_start_tracer compare \
  --before-package com.example.app \
  --after-package com.example.app.dev \
  --runs 5

# Offline comparison from two saved JSON reports
dart run cold_start_tracer compare before.json after.json --lang en
```

> **Filmstrip & Visual TTFD host requirements:** On macOS, frame extraction and
> Visual TTFD use the built-in `swift` (`AVFoundation`) toolchain with zero
> extra installs. On Linux/Windows, install `ffmpeg` on `PATH` (or pass
> `--no-filmstrip`).

### Automatic Full vs zero-setup Basic mode

- **Full mode (automatic):** `dart run cold_start_tracer` passes
  `--dart-define=COLD_START_TRACER_CLI=true` to `flutter build apk`. When
  `ColdStartTracer` is present in your app, it emits chunked `START`/`TTID`/`TTFD`
  reports over `logcat` with zero boilerplate (tree-shaken away in normal builds).
- **Basic mode (zero setup):** If `ColdStartTracer` is not integrated (e.g. a
  Play Store APK or `--mode basic`), the CLI falls back to Android OS launch
  timings (`adb shell am start -W` `TotalTime`/`WaitTime`, `LaunchState`,
  `Displayed`, and `Fully drawn`), plus optional `--filmstrip` Visual TTFD.

### Offline JSON → HTML, baseline diff & CI budgets (`report`)

Render HTML from any saved single `ColdStartReport` JSON, multi-run CLI JSON,
or comparison JSON without connecting a device:

```bash
dart run cold_start_tracer report current.json \
  --baseline main_branch.json \
  --budget cold_start_budget.json \
  --output report.html \
  --no-open
```

Example `cold_start_budget.json`:

```json
{
  "stat": "p50",
  "preMainMs": 250,
  "ttidFromProcessStartMs": 1000,
  "ttfdFromProcessStartMs": 1800,
  "osTotalTimeMs": 900,
  "spanMs": {
    "firebase_init": 150
  }
}
```

CLI exit codes:
- `0`: Success and all budgets passed.
- `1`: One or more CI budget violations (HTML and JSON files are still written).
- `2`: Invalid usage, build failure, or ADB error.

You can also generate HTML programmatically in Dart or tests:

```dart
final html = const ColdStartHtmlExporter().formatReport(tracer.getReport());
```

## The metrics

```text
 OS creates process        main()            first frame on GPU      full content on GPU
        │──── preMainMs ─────│                       │                          │
        │                    │──────── ttidMs ───────│                          │
        │                    │──────────────────── ttfdMs ──────────────────────│
        │─────────── ttidFromProcessStartMs ─────────│                          │
        │──────────────────────── ttfdFromProcessStartMs ───────────────────────│
```

| Field | Meaning |
|---|---|
| `preMainMs` | OS process creation → `startSession()`. Native, engine and Dart VM startup. |
| `ttidMs` | `startSession()` → first rasterized frame. |
| `ttfdMs` | `startSession()` → rasterized frame with full content. |
| `ttidFromProcessStartMs` | **The cold start users feel** (`preMainMs + ttidMs`). |
| `ttfdFromProcessStartMs` | Process start → full content. |
| `anomalies` / `isReliable` | Why a launch should be excluded from statistics. |
| `spans` | Your startup waterfall. |

## Custom spans

```dart
// Synchronous work.
final prefs = tracer.traceSync(
  name: 'read_prefs',
  phase: ColdStartPhase.bootstrap,
  action: () => cache.readSync(),
);

// Async work; failures mark the span as failed and rethrow.
await tracer.traceAsync(
  name: 'firebase_init',
  phase: ColdStartPhase.bootstrap,
  metadata: const {'region': 'eu'}, // never put PII here
  action: () => Firebase.initializeApp(),
);

// Manual control.
final id = tracer.startSpan(name: 'warm_cache', phase: ColdStartPhase.custom);
// ...
tracer.endSpan(id);
```

## Send to analytics

```dart
tracer.watchReport()
    .firstWhere((report) => report.ttfdMs != null)
    .then((report) {
      if (!report.isReliable) return; // prewarmed, backgrounded, ...
      myBackend.track(
        'cold_start',
        const ColdStartJsonExporter().toJsonMap(report),
      );
    });
```

The JSON contains timings, span names/phases/status and your metadata only —
no device identifiers or user data. For flat analytics events (e.g. Firebase
Analytics), pick the fields you need, such as `report.ttidFromProcessStartMs`.

## Performance budgets in tests

Fail an `integration_test` (or unit test) when startup regresses:

```dart
final report = await tracer.watchReport().firstWhere((r) => r.ttfdMs != null);

const budget = ColdStartBudget(
  ttidFromProcessStartMs: 1200,
  ttfdMs: 2000,
  spanMs: {'firebase_init': 150},
);
expect(budget.evaluate(report), isEmpty);
```

Each violation reads like `firebase_init: 212.4 ms (budget 150.0 ms)`. A
budgeted metric that was never recorded is a violation too.

## Perfetto and DevTools

```dart
final trace = const ColdStartTraceEventExporter().toJsonString(tracer.getReport());
// Save to a .json file and open it in https://ui.perfetto.dev or chrome://tracing.
```

Every span becomes its own track, starting at process creation when pre-main
is known. In debug and profile builds, spans are also emitted as Timeline
events, so they appear in the **DevTools Performance** view next to Flutter's
own frames (disable with `emitTimelineEvents: false`). The HTML report also
includes a one-click **Perfetto Trace** download button.

## Console output and localization

```dart
debugPrint(
  const ColdStartConsoleExporter().format(tracer.getReport()),
);
```

English labels are used by default; pass `labels: TracerExportLabels(...)` to
render the console report with your app's l10n strings.

## Accuracy notes

- **Call `startSession()` first in `main()`.** `preMainMs` ends there, and all
  other times start there.
- **Measure release builds on real devices.** Debug mode is several times
  slower; profile mode changes the shares between phases.
- **Discard the first launch after install.** Use `--warmup 1` in CLI
  benchmarks; the first launch after install warms caches and AOT artifacts.
- **Android/Linux pre-main has 10 ms resolution** (kernel clock ticks). On
  Android the origin is the zygote fork; on iOS it is process exec.
- **Only the first session is a cold start.** After `reset()` +
  `startSession()`, `preMainMs` is `null`.
- **Widget tests do not rasterize frames.** TTID is not recorded in widget
  tests; TTFD falls back to the frame build time after
  `TracerLimits.rasterTimingTimeout`.

## How it works

```mermaid
flowchart LR
  A["main(): tracer.startSession()"] --> T[(ColdStartTracer)]
  P["ProcessStartProbe<br/>pre-main"] --> T
  S["traceSync / traceAsync<br/>custom spans"] --> T
  O["ColdStartTtidObserver<br/>first frame"] -->|markTtid| T
  B["TtfdBoundary / TtfdController<br/>full content"] -->|markTtfd| T
  T -->|getReport / watchReport| R[ColdStartReport]
  R --> X["Exporters<br/>HTML, console, JSON, Perfetto"]
  R --> G["ColdStartBudget<br/>CI limits"]
  CLI["CLI (run / compare / report)<br/>ADB + ABBA + screenrecord"] --> X
```

```text
bin/
└── cold_start_tracer.dart   Android CLI entrypoint (`dart run cold_start_tracer`)
lib/src/
├── core/                    ColdStartTracer, ColdStartReport, TraceSpan, ColdStartBudget
├── process_start/           ProcessStartProbe and its per-platform readers
├── flutter/                 ColdStartTtidObserver, TtfdController, TtfdScope, TtfdBoundary
├── export/                  HTML (single + ABBA compare), console, JSON, Perfetto exporters
└── cli/                     ADB runner, APK/Gradle discovery, screenrecord analyzer, budgets
```

`ProcessStartProbe` is the only interface; fake it in tests.

## Example

See the runnable Android project in [`example/`](https://github.com/emresaridogan/cold_start_tracer/tree/main/example)
([`example/README.md`](https://github.com/emresaridogan/cold_start_tracer/blob/main/example/README.md)):

```bash
cd example
flutter pub get
dart run cold_start_tracer
```

## License

This package is licensed under the **MIT License** — see the
[`LICENSE`](https://github.com/emresaridogan/cold_start_tracer/blob/main/LICENSE)
file for the full license text.

```text
MIT License — Copyright (c) 2026 Yunus Emre Sarıdoğan
```
