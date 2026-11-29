# cold_start_tracer

[![pub package](https://img.shields.io/pub/v/cold_start_tracer.svg)](https://pub.dev/packages/cold_start_tracer)
[![CI](https://github.com/emresaridogan/cold_start_tracer/actions/workflows/ci.yaml/badge.svg)](https://github.com/emresaridogan/cold_start_tracer/actions/workflows/ci.yaml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/emresaridogan/cold_start_tracer/blob/main/LICENSE)

**True cold start, TTID and TTFD for Flutter — in pure Dart.**

Measures from the moment the OS created your process to the frame the GPU
actually finished, breaks the time in between into a waterfall of your own
startup steps, and tells you when a number should not be trusted.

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
| Perfetto / DevTools | — | **trace export + Timeline events** |
| Regression gate in CI | — | **`ColdStartBudget`** |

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
- **Your startup, not just Flutter's.** `traceSync` / `traceAsync` /
  `startSpan` turn Firebase init, DI, remote config, auth checks into a
  waterfall.
- **Vendor-neutral.** Reports go nowhere by default. Send the JSON map to
  Firebase Analytics, Datadog, Sentry, your backend, or a log line.
- **Production-safe.** Zero dependencies beyond Flutter, bounded memory,
  works in release builds, never throws during startup.

## Platform support

| Platform | Pre-main (process start) | TTID / TTFD |
|---|---|---|
| Android | Yes (`/proc`, 10 ms resolution) | Yes |
| iOS | Yes (`sysctl`, µs) + prewarm detection | Yes |
| macOS | Yes (`sysctl`, µs) | Yes |
| Linux | Yes (`/proc`, 10 ms resolution) | Yes |
| Windows | — (`preMainMs` is `null`) | Yes |
| Web | — (`preMainMs` is `null`) | Yes |

## Install

```bash
flutter pub add cold_start_tracer
```

## Quick start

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

## Performance budgets in CI

Fail an `integration_test` (or any test) when startup regresses:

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
own frames (disable with `emitTimelineEvents: false`).

## Console output and localization

```dart
debugPrint(
  const ColdStartConsoleExporter().format(tracer.getReport()),
);
```

English labels are used by default; pass `labels: TracerExportLabels(...)` to render the report with your app's
l10n strings.

## Accuracy notes

- **Call `startSession()` first in `main()`.** `preMainMs` ends there, and all
  other times start there.
- **Measure release builds on real devices.** Debug mode is several times
  slower; profile mode changes the shares between phases.
- **Discard the first launch after install.** It is typically much slower
  while caches and ahead-of-time optimizations warm up.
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
  R --> X["Exporters<br/>console, JSON, Perfetto"]
  R --> G["ColdStartBudget<br/>CI limits"]
```

```text
lib/src/
├── core/           ColdStartTracer, ColdStartReport, TraceSpan, ColdStartBudget
├── process_start/  ProcessStartProbe and its per-platform readers
├── flutter/        ColdStartTtidObserver, TtfdController, TtfdScope, TtfdBoundary
└── export/         console, JSON and Perfetto exporters, TracerExportLabels
```

`ProcessStartProbe` is the only interface; fake it in tests.

## Example

See [`example/lib/main.dart`](https://github.com/emresaridogan/cold_start_tracer/blob/main/example/lib/main.dart).
To run it: `cd example && flutter create . && flutter run --release`.

## License

MIT
