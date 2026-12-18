import 'dart:convert';

import '../core/cold_start_report.dart';
import 'cold_start_benchmark_report.dart';

/// Produces a self-contained, offline HTML report for a single [ColdStartReport]
/// or a multi-run [ColdStartBenchmarkReport].
///
/// The generated HTML embeds all styles, scripts, and data inline with zero
/// external CDN requests, making it safe to open locally or publish as a CI
/// artifact.
final class ColdStartHtmlExporter {
  /// Creates the HTML exporter.
  const ColdStartHtmlExporter();

  /// Renders a single [ColdStartReport] as an interactive HTML document.
  String formatReport(
    ColdStartReport report, {
    String? title,
    ColdStartEnvironment environment = const ColdStartEnvironment(),
    ColdStartReport? baseline,
    ColdStartBenchmarkBudget? budget,
    bool includeSpans = true,
  }) {
    final benchmark = ColdStartBenchmarkReport.fromSingleReport(
      report,
      environment: environment,
    );
    final baselineBenchmark =
        baseline == null
            ? null
            : ColdStartBenchmarkReport.fromSingleReport(baseline);
    final budgetResult =
        (budget == null || budget.isEmpty) ? null : budget.evaluate(benchmark);
    return formatBenchmark(
      benchmark,
      title: title,
      baseline: baselineBenchmark,
      budgetResult: budgetResult,
      includeSpans: includeSpans,
    );
  }

  /// Renders a multi-run [ColdStartBenchmarkReport] as an interactive HTML document.
  String formatBenchmark(
    ColdStartBenchmarkReport benchmark, {
    String? title,
    ColdStartBenchmarkReport? baseline,
    ColdStartBaselineDiff? baselineDiff,
    ColdStartBenchmarkBudgetResult? budgetResult,
    bool includeSpans = true,
  }) {
    final effectiveDiff =
        baselineDiff ??
        (baseline == null
            ? null
            : ColdStartBaselineDiff.compare(
              current: benchmark,
              baseline: baseline,
              stat: budgetResult?.stat ?? ColdStartMetricStat.p50,
            ));

    final resolvedTitle =
        (title != null && title.trim().isNotEmpty)
            ? title.trim()
            : (benchmark.environment.packageName != null
                ? 'Cold Start Report — ${benchmark.environment.packageName}'
                : 'Cold Start Report');

    final payload = <String, Object?>{
      'title': resolvedTitle,
      'includeSpans': includeSpans,
      'benchmark': benchmark.toJsonMap(),
      if (effectiveDiff != null) 'baselineDiff': effectiveDiff.toJsonMap(),
      if (budgetResult != null) 'budgetResult': budgetResult.toJsonMap(),
    };

    final escapedTitle = _escapeHtml(resolvedTitle);
    final embeddedJson = _escapeJsonForScript(jsonEncode(payload));

    return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$escapedTitle</title>
<style>
$_css
</style>
</head>
<body>
<div id="app" class="shell">
  <noscript>
    <div class="noscript">JavaScript is required to render the interactive Cold Start Tracer report.</div>
  </noscript>
</div>
<script id="cst-data" type="application/json">$embeddedJson</script>
<script>
$_script
</script>
</body>
</html>
''';
  }

  static String _escapeHtml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  static String _escapeJsonForScript(String json) {
    return json
        .replaceAll('</', r'<\/')
        .replaceAll('<!--', r'<\!--')
        .replaceAll('\u2028', r'\u2028')
        .replaceAll('\u2029', r'\u2029');
  }

  static const String _css = r'''
:root {
  --bg: #f5f5f2;
  --surface: #ffffff;
  --surface-muted: #efeee9;
  --surface-hover: #f8f7f4;
  --border: rgba(20, 20, 19, 0.09);
  --border-strong: rgba(20, 20, 19, 0.16);
  --ink: #141413;
  --ink-muted: #52514e;
  --ink-subtle: #6b6a65;
  --ink-faint: #92908a;
  --accent: #0d7367;
  --accent-soft: rgba(13, 115, 103, 0.11);
  --good: #15803d;
  --good-ring: #16a34a;
  --good-bg: rgba(22, 163, 74, 0.10);
  --good-border: rgba(22, 163, 74, 0.28);
  --bad: #c81e1e;
  --bad-bg: rgba(220, 38, 38, 0.09);
  --bad-border: rgba(220, 38, 38, 0.28);
  --warn: #b45309;
  --warn-bg: rgba(217, 119, 6, 0.10);
  --warn-border: rgba(217, 119, 6, 0.28);
  --info: #1d4ed8;
  --info-bg: rgba(37, 99, 235, 0.09);
  --info-border: rgba(37, 99, 235, 0.26);
  --phase-premain: #5b5bd6;
  --phase-binding: #0284c7;
  --phase-bootstrap: #d97706;
  --phase-custom: #0d9488;
  --phase-ttid: #16a34a;
  --phase-ttfd: #7c3aed;
  --phase-failed: #dc2626;
  --shadow: 0 1px 2px rgba(20, 20, 19, 0.04), 0 6px 18px -10px rgba(20, 20, 19, 0.08);
  --radius-lg: 14px;
  --radius-md: 10px;
  --radius-sm: 8px;
  --mono: "JetBrains Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  --sans: Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
}

:root[data-theme="dark"] {
  --bg: #0b0c10;
  --surface: #13151b;
  --surface-muted: #1b1e26;
  --surface-hover: #181b22;
  --border: rgba(255, 255, 255, 0.08);
  --border-strong: rgba(255, 255, 255, 0.15);
  --ink: #f3f4f6;
  --ink-muted: #b0b7c6;
  --ink-subtle: #8d96a8;
  --ink-faint: #677082;
  --accent: #2dd4bf;
  --accent-soft: rgba(45, 212, 191, 0.14);
  --good: #4ade80;
  --good-ring: #22c55e;
  --good-bg: rgba(34, 197, 94, 0.14);
  --good-border: rgba(74, 222, 128, 0.30);
  --bad: #f87171;
  --bad-bg: rgba(239, 68, 68, 0.15);
  --bad-border: rgba(248, 113, 113, 0.32);
  --warn: #fbbf24;
  --warn-bg: rgba(245, 158, 11, 0.15);
  --warn-border: rgba(251, 191, 36, 0.32);
  --info: #60a5fa;
  --info-bg: rgba(59, 130, 246, 0.15);
  --info-border: rgba(96, 165, 250, 0.32);
  --phase-premain: #818cf8;
  --phase-binding: #38bdf8;
  --phase-bootstrap: #fbbf24;
  --phase-custom: #2dd4bf;
  --phase-ttid: #4ade80;
  --phase-ttfd: #a78bfa;
  --phase-failed: #fb7185;
  --shadow: 0 1px 2px rgba(0, 0, 0, 0.35), 0 10px 24px -14px rgba(0, 0, 0, 0.65);
}

*, *::before, *::after { box-sizing: border-box; }

html {
  color-scheme: light;
  scrollbar-width: thin;
  scrollbar-color: var(--border-strong) transparent;
}

html[data-theme="dark"] { color-scheme: dark; }

::selection {
  background: var(--accent-soft);
  color: var(--ink);
}

:focus-visible {
  outline: 2px solid var(--accent);
  outline-offset: 2px;
}

::-webkit-scrollbar { width: 8px; height: 8px; }
::-webkit-scrollbar-track { background: transparent; }
::-webkit-scrollbar-thumb {
  background: var(--border-strong);
  border-radius: 999px;
}

body {
  margin: 0;
  background: var(--bg);
  color: var(--ink);
  font-family: var(--sans);
  font-size: 14px;
  line-height: 1.5;
  -webkit-font-smoothing: antialiased;
  -moz-osx-font-smoothing: grayscale;
}

.mono {
  font-family: var(--mono);
  font-variant-numeric: tabular-nums;
}

.num { font-variant-numeric: tabular-nums; }

.icon {
  display: inline-block;
  width: 15px;
  height: 15px;
  flex-shrink: 0;
  vertical-align: -2px;
}

.icon-sm { width: 13px; height: 13px; }

.shell {
  max-width: 1240px;
  margin: 0 auto;
  padding: 28px 24px 56px;
}

.noscript {
  background: var(--warn-bg);
  border: 1px solid var(--warn-border);
  color: var(--warn);
  padding: 16px;
  border-radius: var(--radius-md);
}

/* Header */
.header {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: flex-start;
  gap: 16px 24px;
  margin-bottom: 22px;
}

.header-left {
  flex: 1 1 360px;
  min-width: 0;
}

.title-row {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  margin-bottom: 10px;
}

.brand-mark {
  width: 28px;
  height: 28px;
  border-radius: 8px;
  background: var(--accent-soft);
  color: var(--accent);
  display: inline-flex;
  align-items: center;
  justify-content: center;
  flex-shrink: 0;
  margin-top: 2px;
}

.header-left h1 {
  margin: 0;
  font-size: 22px;
  font-weight: 700;
  letter-spacing: -0.025em;
  line-height: 1.25;
  text-wrap: balance;
  overflow-wrap: anywhere;
}

.meta-strip {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  align-items: center;
}

.badge {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 3px 9px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 600;
  border: 1px solid var(--border);
  background: var(--surface);
  color: var(--ink-muted);
  max-width: 100%;
  overflow-wrap: anywhere;
}

.badge-full { background: var(--info-bg); border-color: var(--info-border); color: var(--info); }
.badge-basic { background: var(--surface-muted); border-color: var(--border-strong); color: var(--ink-muted); }
.badge-good { background: var(--good-bg); border-color: var(--good-border); color: var(--good); }
.badge-warn { background: var(--warn-bg); border-color: var(--warn-border); color: var(--warn); }
.badge-bad { background: var(--bad-bg); border-color: var(--bad-border); color: var(--bad); }

.actions {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  flex-shrink: 0;
}

.btn {
  appearance: none;
  display: inline-flex;
  align-items: center;
  gap: 6px;
  border: 1px solid var(--border-strong);
  background: var(--surface);
  color: var(--ink);
  font-family: var(--sans);
  font-size: 12.5px;
  font-weight: 600;
  padding: 7px 12px;
  border-radius: var(--radius-sm);
  cursor: pointer;
  transition: background 0.16s ease, border-color 0.16s ease, transform 0.12s ease;
}

.btn:hover { background: var(--surface-muted); }
.btn:active { transform: translateY(0.5px); }

/* Banners */
.banners {
  display: flex;
  flex-direction: column;
  gap: 10px;
  margin-bottom: 20px;
}

.banner {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  padding: 12px 16px;
  border-radius: var(--radius-md);
  font-size: 13px;
  border: 1px solid var(--border);
  background: var(--surface);
}

.banner .icon { margin-top: 2px; }
.banner-warn { background: var(--warn-bg); border-color: var(--warn-border); color: var(--ink); }
.banner-warn .icon { color: var(--warn); }
.banner-bad { background: var(--bad-bg); border-color: var(--bad-border); color: var(--ink); }
.banner-bad .icon { color: var(--bad); }
.banner-info { background: var(--info-bg); border-color: var(--info-border); color: var(--ink); }
.banner-info .icon { color: var(--info); }
.banner strong { font-weight: 700; }
.banner code {
  font-family: var(--mono);
  font-size: 12px;
  padding: 1px 5px;
  border-radius: 5px;
  background: var(--surface-muted);
}

/* Unified Telemetry Strip (replaces fragmented card grid) */
.kpi-strip {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(210px, 1fr));
  gap: 1px;
  background: var(--border);
  border: 1px solid var(--border);
  border-radius: var(--radius-lg);
  overflow: hidden;
  box-shadow: var(--shadow);
  margin-bottom: 22px;
}

.kpi-cell {
  background: var(--surface);
  padding: 18px 20px;
  display: flex;
  flex-direction: column;
  gap: 6px;
}

.kpi-label {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 8px;
  font-size: 12.5px;
  font-weight: 600;
  color: var(--ink-muted);
}

.kpi-tag {
  font-size: 10.5px;
  font-weight: 600;
  color: var(--ink-subtle);
  padding: 1px 6px;
  border-radius: 5px;
  background: var(--surface-muted);
}

.tip-trigger {
  border-bottom: 1px dotted var(--ink-faint);
  cursor: help;
}

.kpi-tag.tip-trigger,
.badge.tip-trigger,
.dist-p50-tag.tip-trigger {
  border-bottom: none;
  cursor: help;
}

.tip-popover {
  position: fixed;
  z-index: 1100;
  max-width: 270px;
  padding: 8px 11px;
  border-radius: var(--radius-sm);
  background: var(--ink);
  color: var(--surface);
  font-family: var(--sans);
  font-size: 12px;
  font-weight: 500;
  line-height: 1.45;
  box-shadow: 0 18px 40px -12px rgba(0, 0, 0, 0.35);
  pointer-events: none;
  opacity: 0;
  transform: translateY(3px);
  transition: opacity 0.12s ease, transform 0.12s ease;
}

.tip-popover.visible {
  opacity: 1;
  transform: translateY(0);
}

.kpi-value {
  font-size: 27px;
  font-weight: 700;
  letter-spacing: -0.03em;
  line-height: 1.15;
  color: var(--ink);
}

.kpi-value.is-missing {
  font-size: 18px;
  color: var(--ink-subtle);
  font-weight: 600;
}

.kpi-sub {
  display: flex;
  flex-wrap: wrap;
  gap: 3px 10px;
  font-size: 11.5px;
  line-height: 1.45;
  color: var(--ink-subtle);
  overflow-wrap: break-word;
}

.kpi-sub .kpi-stat-item { white-space: nowrap; }

.diff-pill {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  width: fit-content;
  margin-top: 4px;
  padding: 2px 8px;
  border-radius: 999px;
  font-size: 11.5px;
  font-weight: 700;
}

.diff-improved { background: var(--good-bg); color: var(--good); border: 1px solid var(--good-border); }
.diff-regressed { background: var(--bad-bg); color: var(--bad); border: 1px solid var(--bad-border); }
.diff-neutral { background: var(--surface-muted); color: var(--ink-subtle); border: 1px solid var(--border); }

/* Panels */
.panel {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: var(--radius-lg);
  margin-bottom: 22px;
  box-shadow: var(--shadow);
  overflow: hidden;
}

.panel-head {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 10px 16px;
  padding: 15px 20px;
  border-bottom: 1px solid var(--border);
}

.panel-body {
  padding: 18px 20px;
}

.panel-title {
  margin: 0;
  font-size: 15px;
  font-weight: 700;
  letter-spacing: -0.015em;
}

.panel-sub {
  font-size: 12.5px;
  color: var(--ink-subtle);
  margin-top: 2px;
}

/* Flat Hairline Budget List (zero nested cards) */
.budget-list {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
  gap: 1px;
  background: var(--border);
}

.budget-item {
  padding: 14px 20px;
  background: var(--surface);
}

.budget-item.fail { background: var(--bad-bg); }

.budget-row {
  display: flex;
  justify-content: space-between;
  align-items: baseline;
  gap: 10px;
  margin-bottom: 8px;
  font-size: 13px;
}

.budget-bar-track {
  height: 6px;
  border-radius: 999px;
  background: var(--surface-muted);
  overflow: hidden;
}

.budget-bar-fill {
  height: 100%;
  border-radius: 999px;
  background: var(--good-ring);
}

.budget-item.fail .budget-bar-fill { background: var(--bad); }

/* Controls */
.controls {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}

.select-wrap {
  position: relative;
  display: inline-flex;
  align-items: center;
}

.select, .input {
  border: 1px solid var(--border-strong);
  background: var(--surface-muted);
  color: var(--ink);
  border-radius: var(--radius-sm);
  padding: 6px 10px;
  font-size: 12.5px;
  font-family: var(--sans);
}

.select {
  appearance: none;
  padding-right: 28px;
  cursor: pointer;
}

.select-chevron {
  position: absolute;
  right: 8px;
  top: 50%;
  transform: translateY(-50%);
  pointer-events: none;
  color: var(--ink-subtle);
}

.input::placeholder { color: var(--ink-subtle); }

.pill-group {
  display: inline-flex;
  flex-wrap: wrap;
  gap: 5px;
}

.pill-btn {
  border: 1px solid var(--border);
  background: var(--surface-muted);
  color: var(--ink-muted);
  border-radius: 999px;
  padding: 4px 11px;
  font-size: 12px;
  font-weight: 600;
  cursor: pointer;
  transition: background 0.14s ease, color 0.14s ease, border-color 0.14s ease;
}

.pill-btn:hover { border-color: var(--border-strong); color: var(--ink); }

.pill-btn.active {
  background: var(--ink);
  color: var(--surface);
  border-color: var(--ink);
}

/* Distribution Chart */
.dist-chart {
  display: grid;
  grid-template-columns: 56px 1fr;
  gap: 10px;
  align-items: start;
}

.dist-yaxis {
  height: 156px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  text-align: right;
  font-size: 11px;
  color: var(--ink-subtle);
  padding: 18px 0 0;
  line-height: 1;
}

.dist-scroll {
  overflow-x: auto;
  padding-bottom: 4px;
}

.dist-canvas {
  position: relative;
  width: 100%;
}

.dist-plot {
  position: relative;
  height: 156px;
  padding-top: 18px;
}

.dist-grid-layer {
  position: absolute;
  inset: 18px 0 0 0;
  pointer-events: none;
}

.dist-gridline {
  position: absolute;
  left: 0;
  right: 0;
  height: 1px;
  background: var(--border);
}

.dist-p50-line {
  position: absolute;
  left: 0;
  right: 0;
  border-top: 1.5px dashed var(--accent);
  pointer-events: none;
  z-index: 3;
}

.dist-p50-tag {
  position: absolute;
  right: 0;
  bottom: 4px;
  font-size: 10.5px;
  font-weight: 700;
  color: var(--accent);
  background: var(--surface);
  padding: 1px 6px;
  border-radius: 5px;
  border: 1px solid var(--accent-soft);
  white-space: nowrap;
  pointer-events: auto;
}

.dist-bars {
  position: relative;
  z-index: 2;
  display: flex;
  align-items: flex-end;
  gap: 10px;
  height: 138px;
  padding: 0 92px 0 8px;
}

.dist-col {
  appearance: none;
  border: none;
  background: transparent;
  padding: 0;
  flex: 1 1 44px;
  max-width: 72px;
  min-width: 34px;
  height: 100%;
  display: flex;
  align-items: flex-end;
  justify-content: center;
  cursor: pointer;
}

.dist-bar-fill {
  position: relative;
  width: min(36px, 78%);
  min-height: 4px;
  border-radius: 5px 5px 2px 2px;
  transition: opacity 0.14s ease, transform 0.14s ease;
}

.dist-col:hover .dist-bar-fill { opacity: 0.85; transform: translateY(-1px); }
.dist-col.is-selected .dist-bar-fill { box-shadow: 0 0 0 2px var(--ink); }

.dist-bar-val {
  position: absolute;
  bottom: calc(100% + 4px);
  left: 50%;
  transform: translateX(-50%);
  font-size: 10.5px;
  font-weight: 600;
  color: var(--ink-muted);
  white-space: nowrap;
}

.dist-bar-err {
  font-size: 11px;
  font-weight: 700;
  color: var(--bad);
  padding-bottom: 6px;
}

.dist-xrow {
  display: flex;
  gap: 10px;
  padding: 7px 92px 0 8px;
}

.dist-xlabel {
  flex: 1 1 44px;
  max-width: 72px;
  min-width: 34px;
  text-align: center;
  font-size: 11px;
  font-weight: 500;
  color: var(--ink-subtle);
}

.dist-xlabel.is-selected {
  font-weight: 700;
  color: var(--ink);
}

/* Waterfall */
.wf-scroll {
  overflow-x: auto;
  border: 1px solid var(--border);
  border-radius: var(--radius-md);
  background: var(--surface);
}

.wf-container {
  position: relative;
  min-width: 660px;
  background: var(--surface);
}

.wf-ruler {
  display: grid;
  grid-template-columns: 236px 1fr 112px;
  border-bottom: 1px solid var(--border);
  background: var(--surface-muted);
  font-size: 11px;
  color: var(--ink-subtle);
}

.wf-ruler-label {
  padding: 8px 14px;
  font-weight: 600;
  letter-spacing: 0.02em;
}

.wf-ruler-axis {
  position: relative;
  height: 30px;
  border-left: 1px solid var(--border);
  border-right: 1px solid var(--border);
}

.wf-tick {
  position: absolute;
  top: 7px;
  transform: translateX(-50%);
  white-space: nowrap;
}

.wf-tick.left { transform: none; left: 8px; }
.wf-tick.right { transform: none; right: 8px; left: auto; }

.wf-rows { position: relative; }

.wf-row {
  display: grid;
  grid-template-columns: 236px 1fr 112px;
  border-bottom: 1px solid var(--border);
  cursor: pointer;
  background: var(--surface);
  transition: background 0.12s ease;
}

.wf-row:last-child { border-bottom: none; }
.wf-row:hover { background: var(--surface-hover); }
.wf-row.selected { background: var(--accent-soft); }

.wf-name {
  padding: 9px 14px;
  display: flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
}

.phase-dot {
  width: 8px;
  height: 8px;
  border-radius: 999px;
  flex-shrink: 0;
}

.wf-name-text {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  font-size: 12.5px;
  font-weight: 500;
}

.wf-track {
  position: relative;
  border-left: 1px solid var(--border);
  border-right: 1px solid var(--border);
  min-height: 36px;
}

.wf-guide {
  position: absolute;
  top: 0;
  bottom: 0;
  width: 1px;
  border-left: 1.5px dashed;
  pointer-events: none;
  opacity: 0.5;
  z-index: 1;
}

.wf-bar {
  position: absolute;
  top: 9px;
  height: 18px;
  border-radius: 5px;
  min-width: 4px;
  z-index: 2;
}

.wf-marker {
  position: absolute;
  top: 6px;
  width: 10px;
  height: 24px;
  margin-left: -5px;
  z-index: 3;
  display: flex;
  align-items: center;
  justify-content: center;
}

.wf-diamond {
  width: 9px;
  height: 9px;
  transform: rotate(45deg);
  border-radius: 2px;
}

.wf-dur {
  padding: 9px 14px;
  text-align: right;
  font-size: 12.5px;
  color: var(--ink-muted);
  white-space: nowrap;
}

.wf-legend {
  display: flex;
  flex-wrap: wrap;
  gap: 10px 16px;
  margin-top: 12px;
  font-size: 12px;
  color: var(--ink-subtle);
}

.legend-item {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}

/* Inspector */
.inspector {
  margin-top: 14px;
  padding: 14px 16px;
  border-radius: var(--radius-md);
  border: 1px solid var(--border-strong);
  background: var(--surface-muted);
}

.inspector-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
  gap: 10px;
  margin-top: 10px;
}

.inspector-kv span {
  display: block;
  font-size: 11px;
  color: var(--ink-subtle);
}

.inspector-kv strong { font-size: 13px; }

/* Breakdown Stacked Bar */
.stack-bar {
  display: flex;
  height: 12px;
  border-radius: 999px;
  overflow: hidden;
  background: var(--surface-muted);
  margin-bottom: 12px;
  gap: 2px;
}

.stack-seg { height: 100%; min-width: 3px; border-radius: 2px; }

/* Tables */
.table-wrap { overflow-x: auto; }

table {
  width: 100%;
  border-collapse: collapse;
  font-size: 13px;
}

th, td {
  padding: 11px 16px;
  border-bottom: 1px solid var(--border);
  text-align: left;
  white-space: nowrap;
}

tbody tr:last-child td { border-bottom: none; }

th {
  font-size: 11.5px;
  font-weight: 600;
  color: var(--ink-muted);
  background: var(--surface-muted);
}

th.num, td.num { text-align: right; }
tbody tr { transition: background 0.12s ease; }
tbody tr:hover { background: var(--surface-hover); }
tbody tr.clickable { cursor: pointer; }
tbody tr.row-selected { background: var(--accent-soft); }

/* Basic Mode Tip */
.code-block {
  background: var(--surface-muted);
  border: 1px solid var(--border);
  border-radius: var(--radius-md);
  padding: 14px 16px;
  overflow-x: auto;
  font-family: var(--mono);
  font-size: 12px;
  line-height: 1.6;
  margin: 0;
}

.empty-state {
  padding: 24px;
  text-align: center;
  color: var(--ink-subtle);
  font-size: 13px;
}

@media (max-width: 780px) {
  .shell { padding: 18px 14px 44px; }
  .header-left h1 { font-size: 19px; }
  .wf-container { min-width: 620px; }
  .wf-ruler, .wf-row { grid-template-columns: 184px 1fr 104px; }
  .panel-head, .panel-body { padding: 14px 16px; }
  .dist-chart { grid-template-columns: 48px 1fr; gap: 6px; }
  .dist-bars, .dist-xrow { padding: 0 78px 0 4px; gap: 6px; }
}

@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after { transition: none !important; }
}

@media print {
  body { background: #ffffff; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  .actions { display: none !important; }
  .panel, .kpi-strip { box-shadow: none; }
}
''';

  static const String _script = r'''
(function () {
  const dataEl = document.getElementById('cst-data');
  const root = document.getElementById('app');
  if (!dataEl || !root) return;

  const payload = JSON.parse(dataEl.textContent || '{}');
  const bench = payload.benchmark || {};
  const env = bench.environment || {};
  const summary = bench.summary || {};
  const runs = Array.isArray(bench.runs) ? bench.runs : [];
  const diff = payload.baselineDiff || null;
  const budget = payload.budgetResult || null;
  const mode = bench.mode === 'basic' ? 'basic' : 'full';
  const includeSpans = payload.includeSpans !== false;
  const hasCustomSpans = runs.some(function (r) {
    if (!r.report || !Array.isArray(r.report.spans)) return false;
    return r.report.spans.some(function (s) {
      return s.phase !== 'ttid' && s.phase !== 'ttfd';
    });
  });
  const showSpans = includeSpans && mode === 'full' && hasCustomSpans;

  const ICON = {
    pulse: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg>',
    download: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>',
    printer: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 6 2 18 2 18 9"/><path d="M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"/><rect x="6" y="14" width="12" height="8"/></svg>',
    trace: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><line x1="3" y1="6" x2="15" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="5" y1="18" x2="14" y2="18"/></svg>',
    chevronDown: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 12 15 18 9"/></svg>',
    moon: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
    sun: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="5"/><line x1="12" y1="1" x2="12" y2="3"/><line x1="12" y1="21" x2="12" y2="23"/><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/><line x1="1" y1="12" x2="3" y2="12"/><line x1="21" y1="12" x2="23" y2="12"/><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/></svg>',
    trendDown: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="23 18 13.5 8.5 8.5 13.5 1 6"/><polyline points="17 18 23 18 23 12"/></svg>',
    trendUp: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="23 6 13.5 15.5 8.5 10.5 1 18"/><polyline points="17 6 23 6 23 12"/></svg>',
    minus: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><line x1="5" y1="12" x2="19" y2="12"/></svg>',
    alert: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M10.29 3.86L1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    info: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
    device: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="2" width="14" height="20" rx="2"/><line x1="12" y1="18" x2="12.01" y2="18"/></svg>',
    git: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><line x1="6" y1="3" x2="6" y2="15"/><circle cx="18" cy="6" r="3"/><circle cx="6" cy="18" r="3"/><path d="M18 9a9 9 0 0 1-9 9"/></svg>',
    clock: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>'
  };

  const PHASE_COLORS = {
    preMain: 'var(--phase-premain)',
    binding: 'var(--phase-binding)',
    bootstrap: 'var(--phase-bootstrap)',
    custom: 'var(--phase-custom)',
    ttid: 'var(--phase-ttid)',
    ttfd: 'var(--phase-ttfd)',
    failed: 'var(--phase-failed)',
    other: 'var(--border-strong)'
  };

  const PHASE_LABELS = {
    preMain: 'Pre-main',
    binding: 'Binding',
    bootstrap: 'Bootstrap',
    custom: 'Custom',
    ttid: 'TTID',
    ttfd: 'TTFD',
    other: 'Other / Gap'
  };

  const state = {
    selectedRunIdx: typeof summary.representativeRunIndex === 'number'
      ? summary.representativeRunIndex
      : (runs.length > 0 ? 0 : -1),
    phaseFilter: 'all',
    searchQuery: '',
    selectedSpanId: null,
    theme: initTheme()
  };

  function initTheme() {
    const preset = document.documentElement.dataset.theme;
    if (preset === 'dark' || preset === 'light') {
      return preset;
    }
    try {
      const saved = localStorage.getItem('cst_theme');
      if (saved === 'dark' || saved === 'light') {
        document.documentElement.dataset.theme = saved;
        return saved;
      }
    } catch (_) {}
    const prefersDark = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
    const t = prefersDark ? 'dark' : 'light';
    document.documentElement.dataset.theme = t;
    return t;
  }

  function toggleTheme() {
    state.theme = state.theme === 'dark' ? 'light' : 'dark';
    document.documentElement.dataset.theme = state.theme;
    try { localStorage.setItem('cst_theme', state.theme); } catch (_) {}
    render();
  }

  function esc(v) {
    return String(v == null ? '' : v)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function fmtMs(v) {
    if (typeof v !== 'number' || !Number.isFinite(v)) return '—';
    return v.toFixed(1) + ' ms';
  }

  function fmtShortMs(v) {
    if (typeof v !== 'number' || !Number.isFinite(v)) return '—';
    return Math.round(v) + ' ms';
  }

  function fmtRunLabel(run) {
    return run.isWarmup ? ('Warmup #' + run.index) : ('Run #' + run.index);
  }

  function runPrimaryMs(run) {
    if (mode === 'full' && run.report) {
      const r = run.report;
      if (typeof r.ttfdFromProcessStartMs === 'number') return r.ttfdFromProcessStartMs;
      if (typeof r.ttidFromProcessStartMs === 'number') return r.ttidFromProcessStartMs;
      if (typeof r.ttfdMs === 'number') return r.ttfdMs;
      if (typeof r.ttidMs === 'number') return r.ttidMs;
    }
    if (typeof run.visualTtfdMs === 'number') return run.visualTtfdMs;
    if (typeof run.osTotalTimeMs === 'number') return run.osTotalTimeMs;
    if (typeof run.osDisplayedMs === 'number') return run.osDisplayedMs;
    if (typeof run.osWaitTimeMs === 'number') return run.osWaitTimeMs;
    return null;
  }

  function renderDiffPill(metricDiff) {
    if (!metricDiff) return '';
    const sign = metricDiff.deltaMs > 0 ? '+' : '';
    const icon = metricDiff.trend === 'improved'
      ? ICON.trendDown
      : (metricDiff.trend === 'regressed' ? ICON.trendUp : ICON.minus);
    const pct = typeof metricDiff.deltaPercent === 'number'
      ? ' (' + sign + metricDiff.deltaPercent.toFixed(1) + '%)'
      : '';
    const cls = metricDiff.trend === 'improved'
      ? 'diff-improved'
      : (metricDiff.trend === 'regressed' ? 'diff-regressed' : 'diff-neutral');
    const title = 'Baseline: ' + fmtMs(metricDiff.baselineMs) + ' → Current: ' + fmtMs(metricDiff.currentMs);
    return '<span class="diff-pill mono ' + cls + '" title="' + esc(title) + '">' +
      icon + sign + metricDiff.deltaMs.toFixed(1) + ' ms' + esc(pct) + '</span>';
  }

  function renderHeader() {
    const devParts = [];
    const devName = [env.deviceManufacturer, env.deviceModel].filter(Boolean).join(' ').trim();
    if (devName) devParts.push(devName);
    else if (env.deviceId) devParts.push(env.deviceId);
    if (env.osVersion) devParts.push('Android ' + env.osVersion + (env.apiLevel ? ' (API ' + env.apiLevel + ')' : ''));
    if (env.abi) devParts.push(env.abi);

    const buildMode = env.buildMode || 'unknown';
    const buildCls = buildMode === 'release'
      ? 'badge-good'
      : (buildMode === 'debug' ? 'badge-bad' : 'badge-basic');

    const selectedRun = runs[state.selectedRunIdx];
    const hasPerfetto = Boolean(selectedRun && selectedRun.report);

    let html = '<header class="header"><div class="header-left">';
    html += '<div class="title-row"><span class="brand-mark" aria-hidden="true">' + ICON.pulse + '</span>';
    html += '<h1>' + esc(payload.title || 'Cold Start Report') + '</h1></div>';
    html += '<div class="meta-strip">';
    html += '<span class="badge ' + (mode === 'full' ? 'badge-full' : 'badge-basic') + '">' +
      (mode === 'full' ? 'FULL TRACER' : 'BASIC OS MODE') + '</span>';
    if (buildMode !== 'unknown') {
      html += '<span class="badge ' + buildCls + '">' + esc(buildMode.toUpperCase()) + '</span>';
    }
    if (devParts.length > 0) {
      html += '<span class="badge">' + ICON.device + esc(devParts.join(' · ')) + '</span>';
    }
    if (env.isEmulator) {
      html += '<span class="badge badge-warn">EMULATOR</span>';
    }
    if (env.gitBranch || env.gitCommit) {
      const gitLabel = [env.gitBranch, env.gitCommit].filter(Boolean).join(' @ ') + (env.gitDirty ? ' *' : '');
      html += '<span class="badge mono">' + ICON.git + esc(gitLabel) + '</span>';
    }
    if (bench.generatedAtIso) {
      html += '<span class="badge mono">' + ICON.clock + esc(bench.generatedAtIso.replace('T', ' ').replace(/\.\d+Z$/, ' UTC')) + '</span>';
    }
    html += '</div></div>';

    html += '<div class="actions">';
    html += '<button type="button" class="btn" id="btn-json">' + ICON.download + '<span>JSON</span></button>';
    if (hasPerfetto) {
      html += '<button type="button" class="btn" id="btn-perfetto">' + ICON.trace + '<span>Perfetto</span></button>';
    }
    html += '<button type="button" class="btn" id="btn-print">' + ICON.printer + '<span>Print</span></button>';
    html += '<button type="button" class="btn" id="btn-theme">' +
      (state.theme === 'dark' ? ICON.sun : ICON.moon) +
      '<span>' + (state.theme === 'dark' ? 'Light' : 'Dark') + '</span></button>';
    html += '</div></header>';
    return html;
  }

  function renderBanners() {
    const items = [];
    if (env.buildMode === 'debug') {
      items.push({ cls: 'banner-bad', icon: ICON.alert, text: '<strong>Debug build detected.</strong> Debug mode is dramatically slower than production; re-run with <code>--release</code> for accurate numbers.' });
    }
    if (env.isEmulator) {
      items.push({ cls: 'banner-warn', icon: ICON.alert, text: '<strong>Emulator run.</strong> Emulator startup timings vary by host load; verify release builds on a physical device.' });
    }
    if (summary.usedUnreliableFallback) {
      items.push({ cls: 'banner-warn', icon: ICON.alert, text: '<strong>No reliable cold-start runs recorded.</strong> Summary metrics fall back to unreliable launches (anomaly or non-COLD launch state).' });
    }
    if (summary.failedRuns > 0) {
      items.push({ cls: 'banner-bad', icon: ICON.alert, text: '<strong>' + summary.failedRuns + ' run(s) failed or timed out.</strong> Inspect the Launches table below for details.' });
    }
    if (summary.measuredRuns === 1 && summary.warmupRuns === 0) {
      items.push({ cls: 'banner-info', icon: ICON.info, text: '<strong>Single launch measured.</strong> Run with <code>--runs 5 --warmup 1</code> to discard first-launch warmup and get stable P50/P90 percentiles.' });
    }
    if (items.length === 0) return '';
    return '<div class="banners">' + items.map(function (b) {
      return '<div class="banner ' + b.cls + '">' + b.icon + '<div>' + b.text + '</div></div>';
    }).join('') + '</div>';
  }

  const STAT_TIPS = {
    P50: 'P50 (median): Typical launch — half of runs are faster, half are slower.',
    P90: 'P90 (90th percentile): Slow-case launch — 90% of runs finish faster than this.',
    P95: 'P95 (95th percentile): Near-worst launch — 95% of runs finish faster than this.',
    MEAN: 'Arithmetic average across all reliable runs.',
    MAX: 'Slowest measured reliable launch.'
  };

  function statTip(label) {
    return STAT_TIPS[String(label || '').toUpperCase()] || '';
  }

  function renderBudget() {
    if (!budget || !Array.isArray(budget.checks) || budget.checks.length === 0) return '';
    const passedCount = budget.checks.filter(function (c) { return c.passed; }).length;
    const badge = budget.passed
      ? '<span class="badge badge-good">PASSED (' + passedCount + '/' + budget.checks.length + ')</span>'
      : '<span class="badge badge-bad">FAILED (' + (budget.checks.length - passedCount) + ' violation' + (budget.checks.length - passedCount === 1 ? '' : 's') + ')</span>';

    const budgetStat = (budget.stat || 'p50').toUpperCase();
    const budgetStatTip = statTip(budgetStat);
    const budgetStatHtml = budgetStatTip
      ? '<span class="tip-trigger" tabindex="0" data-tip="' + esc(budgetStatTip) + '">' + esc(budgetStat) + '</span>'
      : esc(budgetStat);

    let html = '<section class="panel"><div class="panel-head">';
    html += '<div><h2 class="panel-title">CI Performance Budget</h2><div class="panel-sub">Evaluated against ' + budgetStatHtml + '</div></div>';
    html += badge + '</div><div class="budget-list">';

    for (const c of budget.checks) {
      const ratio = c.isMissing || !c.budgetMs ? 100 : Math.min(100, Math.max(2, (c.actualMs / c.budgetMs) * 100));
      html += '<div class="budget-item ' + (c.passed ? 'pass' : 'fail') + '">';
      html += '<div class="budget-row"><strong>' + esc(c.label) + '</strong>';
      html += '<span class="mono">' + (c.isMissing ? 'not recorded' : fmtMs(c.actualMs)) + ' / ' + fmtMs(c.budgetMs) + '</span></div>';
      html += '<div class="budget-bar-track"><div class="budget-bar-fill" style="width:' + ratio.toFixed(1) + '%"></div></div>';
      html += '</div>';
    }
    html += '</div></section>';
    return html;
  }

  function renderKpis() {
    const statKey = (diff && diff.stat) || (budget && budget.stat) || 'p50';
    const statLabel = (summary.measuredRuns > 1) ? statKey.toUpperCase() : 'VALUE';
    const cells = [];

    function statSubItems(m, fallbackSub) {
      if (!m) return [{ text: fallbackSub, atomic: false }];
      if (m.count > 1) {
        return [
          { text: 'P90 ' + fmtMs(m.p90), atomic: true, tip: STAT_TIPS.P90 },
          { text: Math.round(m.min) + '–' + Math.round(m.max) + ' ms', atomic: true, tip: 'Fastest to slowest reliable run.' },
          { text: 'σ ' + m.stdDev.toFixed(1), atomic: true, tip: 'Standard deviation — lower means more consistent launches.' }
        ];
      }
      return [{ text: fallbackSub, atomic: false }];
    }

    function pushMetric(key, label, subHint, options) {
      const opts = options || {};
      const m = summary[key];
      if (!m && !opts.alwaysShow) return;
      const primary = m ? (m[statKey] != null ? m[statKey] : m.p50) : null;
      cells.push({
        label: label,
        tag: m ? statLabel : 'MISSING',
        value: m ? fmtMs(primary) : 'Not recorded',
        isMissing: !m,
        subItems: m ? statSubItems(m, opts.subOverride || subHint || '1 launch') : [{ text: opts.missingHint || 'Not recorded', atomic: false }],
        diff: m && diff && diff.metrics ? diff.metrics[key] : null
      });
    }

    if (mode === 'full') {
      if (summary.ttidFromProcessStartMs) {
        const dartTtid = summary.ttidMs ? ('main() → frame: ' + fmtMs(summary.ttidMs[statKey] != null ? summary.ttidMs[statKey] : summary.ttidMs.p50)) : 'Process start → first frame';
        pushMetric('ttidFromProcessStartMs', 'TTID (Cold)', dartTtid, { alwaysShow: true, subOverride: dartTtid });
      } else {
        pushMetric('ttidMs', 'TTID', 'main() → first frame', { alwaysShow: true, missingHint: 'Attach ColdStartTtidObserver before runApp()' });
      }

      if (summary.ttfdFromProcessStartMs) {
        const dartTtfd = summary.ttfdMs ? ('main() → ready: ' + fmtMs(summary.ttfdMs[statKey] != null ? summary.ttfdMs[statKey] : summary.ttfdMs.p50)) : 'Process start → full content';
        pushMetric('ttfdFromProcessStartMs', 'TTFD (Cold)', dartTtfd, { alwaysShow: true, subOverride: dartTtfd });
      } else {
        pushMetric('ttfdMs', 'TTFD', 'main() → full content', { alwaysShow: true, missingHint: 'Add TtfdBoundary or call markTtfd()' });
      }

      pushMetric('preMainMs', 'Pre-main', 'OS process → main()');
      if (showSpans) {
        pushMetric('osTotalTimeMs', 'OS TotalTime', 'Android am start -W');
      }
    } else {
      pushMetric('osTotalTimeMs', 'TTID (OS)', 'Android Displayed / am start -W', { alwaysShow: true, missingHint: 'Android OS launch timing unavailable' });
      if (summary.visualTtfdMs) {
        pushMetric('visualTtfdMs', 'TTFD (Visual)', 'Screen recording · settled frame', { alwaysShow: true });
      } else {
        pushMetric('osFullyDrawnMs', 'TTFD (OS)', 'Android reportFullyDrawn()', { alwaysShow: true, missingHint: 'Use --filmstrip or call reportFullyDrawn()' });
      }
      pushMetric('osWaitTimeMs', 'OS WaitTime', 'Includes IPC wait');
    }

    const reliableText = (summary.reliableRuns || 0) + ' / ' + (summary.measuredRuns || 0);
    cells.push({
      label: 'Reliability',
      tag: (summary.warmupRuns || 0) > 0 ? ('+' + summary.warmupRuns + ' warmup') : 'COLD',
      value: reliableText,
      isMissing: false,
      subItems: [
        {
          text: summary.reliableRuns === summary.measuredRuns && summary.measuredRuns > 0
            ? 'All measured launches reliable'
            : 'Excluded anomalous / non-COLD runs',
          atomic: false
        }
      ],
      diff: null
    });

    let html = '<section class="kpi-strip">';
    for (const c of cells) {
      const tagTip = statTip(c.tag);
      html += '<div class="kpi-cell">';
      html += '<div class="kpi-label"><span>' + esc(c.label) + '</span><span class="kpi-tag mono' + (tagTip ? ' tip-trigger' : '') + '"' + (tagTip ? ' tabindex="0" data-tip="' + esc(tagTip) + '"' : '') + '>' + esc(c.tag) + '</span></div>';
      html += '<div class="kpi-value mono' + (c.isMissing ? ' is-missing' : '') + '">' + esc(c.value) + '</div>';
      html += '<div class="kpi-sub mono">' + c.subItems.map(function (s) {
        const cls = [s.atomic ? 'kpi-stat-item' : '', s.tip ? 'tip-trigger' : ''].filter(Boolean).join(' ');
        return '<span' + (cls ? ' class="' + cls + '"' : '') + (s.tip ? ' tabindex="0" data-tip="' + esc(s.tip) + '"' : '') + '>' + esc(s.text) + '</span>';
      }).join('') + '</div>';
      html += renderDiffPill(c.diff);
      html += '</div>';
    }
    html += '</section>';
    return html;
  }

  function renderDistribution() {
    if (runs.length <= 1) return '';
    const values = runs.map(runPrimaryMs);
    const valid = values.filter(function (v) { return typeof v === 'number'; });
    const maxVal = Math.max.apply(null, valid.length ? valid : [100]);
    const yMax = Math.max(10, Math.ceil((maxVal * 1.15) / 10) * 10);

    const primaryMetricObj = mode === 'full'
      ? (summary.ttfdFromProcessStartMs || summary.ttidFromProcessStartMs || summary.ttfdMs || summary.ttidMs || summary.osTotalTimeMs)
      : (summary.visualTtfdMs || summary.osTotalTimeMs);
    const p50 = primaryMetricObj ? primaryMetricObj.p50 : null;

    const minCanvasW = runs.length > 6 ? (runs.length * 56 + 100) : 0;
    const canvasStyle = minCanvasW > 0 ? (' style="min-width:' + minCanvasW + 'px"') : '';

    let yAxisHtml = '<div class="dist-yaxis mono">';
    for (let g = 3; g >= 0; g--) {
      yAxisHtml += '<span>' + Math.round((yMax * g) / 3) + ' ms</span>';
    }
    yAxisHtml += '</div>';

    let gridHtml = '<div class="dist-grid-layer">';
    for (let g = 0; g <= 3; g++) {
      gridHtml += '<div class="dist-gridline" style="bottom:' + ((g / 3) * 100).toFixed(2) + '%"></div>';
    }
    if (typeof p50 === 'number' && yMax > 0) {
      const p50Pct = Math.max(0, Math.min(100, (p50 / yMax) * 100));
      gridHtml += '<div class="dist-p50-line" style="bottom:' + p50Pct.toFixed(2) + '%"><span class="dist-p50-tag mono tip-trigger" tabindex="0" data-tip="' + esc(STAT_TIPS.P50) + '">P50 ' + Math.round(p50) + ' ms</span></div>';
    }
    gridHtml += '</div>';

    let barsHtml = '<div class="dist-bars">';
    let xRowHtml = '<div class="dist-xrow mono">';
    runs.forEach(function (run, idx) {
      const v = values[idx];
      const isSelected = idx === state.selectedRunIdx;
      const isBad = Boolean(run.error);
      const isWarn = !run.isWarmup && !isBad && ((run.launchState && run.launchState.toUpperCase() !== 'COLD') || (run.report && Array.isArray(run.report.anomalies) && run.report.anomalies.length > 0));

      let fill = 'var(--accent)';
      if (run.isWarmup) fill = 'var(--ink-faint)';
      else if (isBad) fill = 'var(--phase-failed)';
      else if (isWarn) fill = 'var(--warn)';

      const shortLbl = run.isWarmup ? ('W' + run.index) : ('R' + run.index);
      const aria = fmtRunLabel(run) + (typeof v === 'number' ? ': ' + fmtMs(v) : ': failed');

      barsHtml += '<button type="button" class="dist-col' + (isSelected ? ' is-selected' : '') + '" data-run-idx="' + idx + '" aria-label="' + esc(aria) + '">';
      if (typeof v === 'number' && yMax > 0) {
        const pct = Math.max(3, Math.min(100, (v / yMax) * 100));
        barsHtml += '<div class="dist-bar-fill" style="height:' + pct.toFixed(2) + '%;background:' + fill + ';opacity:' + (run.isWarmup ? '0.52' : '0.94') + '">';
        barsHtml += '<span class="dist-bar-val mono">' + Math.round(v) + '</span></div>';
      } else {
        barsHtml += '<span class="dist-bar-err mono">err</span>';
      }
      barsHtml += '</button>';
      xRowHtml += '<span class="dist-xlabel' + (isSelected ? ' is-selected' : '') + '">' + shortLbl + '</span>';
    });
    barsHtml += '</div>';
    xRowHtml += '</div>';

    return '<section class="panel"><div class="panel-head"><div><h2 class="panel-title">Run Distribution</h2><div class="panel-sub">Click any launch bar to inspect it below</div></div>' +
      '<div class="wf-legend" style="margin-top:0"><span class="legend-item"><span class="phase-dot" style="background:var(--accent)"></span>Reliable</span>' +
      '<span class="legend-item"><span class="phase-dot" style="background:var(--ink-faint)"></span>Warmup</span>' +
      '<span class="legend-item"><span class="phase-dot" style="background:var(--warn)"></span>Anomaly / Non-COLD</span></div></div>' +
      '<div class="panel-body"><div class="dist-chart">' + yAxisHtml +
      '<div class="dist-scroll"><div class="dist-canvas"' + canvasStyle + '><div class="dist-plot">' +
      gridHtml + barsHtml + '</div>' + xRowHtml + '</div></div></div></div></section>';
  }

  function renderWaterfall() {
    if (!showSpans) return '';
    const run = runs[state.selectedRunIdx];
    const report = run && run.report;

    let optionsHtml = '';
    runs.forEach(function (r, idx) {
      const ms = runPrimaryMs(r);
      const repTag = idx === summary.representativeRunIndex && runs.length > 1 ? ' · Median' : '';
      const label = fmtRunLabel(r) + repTag + (typeof ms === 'number' ? ' (' + fmtMs(ms) + ')' : (r.error ? ' (Failed)' : ''));
      optionsHtml += '<option value="' + idx + '"' + (idx === state.selectedRunIdx ? ' selected' : '') + '>' + esc(label) + '</option>';
    });

    const filters = [
      ['all', 'All'],
      ['preMain', 'Pre-main'],
      ['binding', 'Binding'],
      ['bootstrap', 'Bootstrap'],
      ['custom', 'Custom'],
      ['milestones', 'TTID / TTFD'],
      ['failed', 'Failed']
    ];

    let html = '<section class="panel"><div class="panel-head">';
    html += '<div><h2 class="panel-title">Startup Waterfall</h2><div class="panel-sub">Timeline anchored at OS process creation when pre-main is available</div></div>';
    html += '<div class="controls">';
    if (runs.length > 1) {
      html += '<span class="select-wrap"><select class="select mono" id="run-select" aria-label="Select run">' + optionsHtml + '</select><span class="select-chevron" aria-hidden="true">' + ICON.chevronDown + '</span></span>';
    }
    html += '<input class="input" id="span-search" type="search" placeholder="Filter spans..." value="' + esc(state.searchQuery) + '">';
    html += '</div></div><div class="panel-body">';

    html += '<div class="pill-group" style="margin-bottom:14px;">';
    for (const pair of filters) {
      html += '<button type="button" class="pill-btn' + (state.phaseFilter === pair[0] ? ' active' : '') + '" data-phase="' + pair[0] + '">' + pair[1] + '</button>';
    }
    html += '</div>';

    if (!report) {
      html += '<div class="empty-state">No tracer spans recorded for this launch.</div></div></section>';
      return html;
    }

    const preMain = typeof report.preMainMs === 'number' ? report.preMainMs : 0;
    const rows = [];
    if (typeof report.preMainMs === 'number') {
      rows.push({
        id: '__pre_main__',
        name: 'pre_main (OS → main)',
        phase: 'preMain',
        status: 'completed',
        startAbs: 0,
        endAbs: preMain,
        durationMs: preMain,
        isMarker: false,
        metadata: { origin: 'OS process creation to startSession()' }
      });
    }

    const spans = Array.isArray(report.spans) ? report.spans : [];
    for (const s of spans) {
      const startAbs = preMain + (s.startMs || 0);
      const dur = typeof s.durationMs === 'number' ? s.durationMs : 0;
      const endAbs = typeof s.endMs === 'number' ? (preMain + s.endMs) : (startAbs + dur);
      rows.push({
        id: s.id,
        name: s.name,
        phase: s.phase || 'custom',
        status: s.status || 'completed',
        startAbs: startAbs,
        endAbs: endAbs,
        startRel: s.startMs,
        endRel: s.endMs,
        durationMs: s.durationMs,
        isMarker: s.phase === 'ttid' || s.phase === 'ttfd',
        metadata: s.metadata || {}
      });
    }

    let maxTimeline = preMain + (report.totalDurationMs || 0);
    for (const r of rows) {
      if (r.endAbs > maxTimeline) maxTimeline = r.endAbs;
    }
    if (maxTimeline <= 0) maxTimeline = 1;

    const query = state.searchQuery.trim().toLowerCase();
    const filtered = rows.filter(function (r) {
      if (query && r.name.toLowerCase().indexOf(query) === -1) return false;
      if (state.phaseFilter === 'all') return true;
      if (state.phaseFilter === 'failed') return r.status === 'failed';
      if (state.phaseFilter === 'milestones') return r.phase === 'ttid' || r.phase === 'ttfd';
      return r.phase === state.phaseFilter;
    });

    const ttidAbs = typeof report.ttidMs === 'number' ? preMain + report.ttidMs : null;
    const ttfdAbs = typeof report.ttfdMs === 'number' ? preMain + report.ttfdMs : null;

    function guideLinesHtml() {
      let g = '';
      if (preMain > 0) {
        const pct = (preMain / maxTimeline) * 100;
        g += '<div class="wf-guide" style="left:' + pct.toFixed(2) + '%;border-color:var(--phase-premain)" title="main() at ' + fmtMs(preMain) + '"></div>';
      }
      if (ttidAbs != null) {
        const pct = (ttidAbs / maxTimeline) * 100;
        g += '<div class="wf-guide" style="left:' + pct.toFixed(2) + '%;border-color:var(--phase-ttid)" title="TTID at ' + fmtMs(ttidAbs) + '"></div>';
      }
      if (ttfdAbs != null) {
        const pct = (ttfdAbs / maxTimeline) * 100;
        g += '<div class="wf-guide" style="left:' + pct.toFixed(2) + '%;border-color:var(--phase-ttfd)" title="TTFD at ' + fmtMs(ttfdAbs) + '"></div>';
      }
      return g;
    }

    const guides = guideLinesHtml();
    html += '<div class="wf-scroll"><div class="wf-container">';
    html += '<div class="wf-ruler"><div class="wf-ruler-label">Span</div><div class="wf-ruler-axis mono">';
    html += '<span class="wf-tick left">0 ms</span>';
    html += '<span class="wf-tick" style="left:25%">' + fmtShortMs(maxTimeline * 0.25) + '</span>';
    html += '<span class="wf-tick" style="left:50%">' + fmtShortMs(maxTimeline * 0.5) + '</span>';
    html += '<span class="wf-tick" style="left:75%">' + fmtShortMs(maxTimeline * 0.75) + '</span>';
    html += '<span class="wf-tick right">' + fmtShortMs(maxTimeline) + '</span>';
    html += '</div><div class="wf-ruler-label" style="text-align:right">Duration</div></div>';

    html += '<div class="wf-rows">';
    if (filtered.length === 0) {
      html += '<div class="empty-state">No spans match the current filter.</div>';
    } else {
      for (const r of filtered) {
        const color = r.status === 'failed' ? PHASE_COLORS.failed : (PHASE_COLORS[r.phase] || PHASE_COLORS.custom);
        const leftPct = Math.max(0, Math.min(100, (r.startAbs / maxTimeline) * 100));
        const widthPct = Math.max(0.5, Math.min(100 - leftPct, ((r.endAbs - r.startAbs) / maxTimeline) * 100));
        const selectedCls = state.selectedSpanId === r.id ? ' selected' : '';
        const durLabel = r.isMarker
          ? ('@ ' + fmtMs(r.startAbs))
          : (typeof r.durationMs === 'number' ? fmtMs(r.durationMs) : 'running');

        html += '<div class="wf-row' + selectedCls + '" data-span-id="' + esc(r.id) + '" tabindex="0">';
        html += '<div class="wf-name" title="' + esc(r.name) + '"><span class="phase-dot" style="background:' + color + '"></span>';
        html += '<span class="wf-name-text mono">' + esc(r.name) + '</span>';
        if (r.status === 'failed') html += '<span class="badge badge-bad" style="padding:1px 6px;font-size:10px">FAIL</span>';
        else if (r.status === 'running') html += '<span class="badge badge-warn" style="padding:1px 6px;font-size:10px">RUN</span>';
        html += '</div>';

        html += '<div class="wf-track">' + guides;
        if (r.isMarker) {
          html += '<div class="wf-marker" style="left:' + leftPct.toFixed(2) + '%"><div class="wf-diamond" style="background:' + color + '"></div></div>';
        } else {
          html += '<div class="wf-bar" style="left:' + leftPct.toFixed(2) + '%;width:' + widthPct.toFixed(2) + '%;background:' + color + '"></div>';
        }
        html += '</div>';
        html += '<div class="wf-dur mono">' + esc(durLabel) + '</div>';
        html += '</div>';
      }
    }
    html += '</div></div></div>';

    html += '<div class="wf-legend">';
    ['preMain', 'binding', 'bootstrap', 'custom', 'ttid', 'ttfd'].forEach(function (p) {
      html += '<span class="legend-item"><span class="phase-dot" style="background:' + PHASE_COLORS[p] + '"></span>' + PHASE_LABELS[p] + '</span>';
    });
    html += '<span class="legend-item"><span class="phase-dot" style="background:var(--phase-failed)"></span>Failed</span>';
    html += '</div>';

    const inspected = rows.find(function (r) { return r.id === state.selectedSpanId; });
    if (inspected) {
      const share = typeof inspected.durationMs === 'number' && maxTimeline > 0
        ? ((inspected.durationMs / maxTimeline) * 100).toFixed(1) + '%'
        : '—';
      const metaEntries = Object.entries(inspected.metadata || {});
      html += '<div class="inspector">';
      html += '<div style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;">';
      html += '<strong class="mono">' + esc(inspected.name) + '</strong>';
      html += '<span class="badge">' + esc(PHASE_LABELS[inspected.phase] || inspected.phase) + ' · ' + esc(inspected.status) + '</span>';
      html += '</div><div class="inspector-grid mono">';
      html += '<div class="inspector-kv"><span>Start (from t=0)</span><strong>' + fmtMs(inspected.startAbs) + '</strong></div>';
      html += '<div class="inspector-kv"><span>End (from t=0)</span><strong>' + fmtMs(inspected.endAbs) + '</strong></div>';
      html += '<div class="inspector-kv"><span>Duration</span><strong>' + (typeof inspected.durationMs === 'number' ? fmtMs(inspected.durationMs) : 'running') + '</strong></div>';
      html += '<div class="inspector-kv"><span>Share of Timeline</span><strong>' + share + '</strong></div>';
      for (const kv of metaEntries) {
        html += '<div class="inspector-kv"><span>meta: ' + esc(kv[0]) + '</span><strong>' + esc(kv[1]) + '</strong></div>';
      }
      html += '</div></div>';
    }

    html += '</div></section>';
    return html;
  }

  function renderBreakdownAndSpans() {
    if (!showSpans) return '';
    const run = runs[state.selectedRunIdx];
    const report = run && run.report;
    const spanStats = summary.spanMs || {};
    const spanEntries = Object.entries(spanStats);
    if (!report && spanEntries.length === 0) return '';

    let html = '<section class="panel"><div class="panel-head"><div><h2 class="panel-title">Phase Breakdown & Slowest Spans</h2>';
    html += '<div class="panel-sub">Phase shares from selected launch · P50 = typical launch, P90 = slow launch (90% faster)</div></div></div>';

    if (report) {
      const totals = { preMain: 0, binding: 0, bootstrap: 0, custom: 0 };
      if (typeof report.preMainMs === 'number') totals.preMain = report.preMainMs;
      for (const s of (report.spans || [])) {
        if (typeof s.durationMs !== 'number' || s.durationMs <= 0) continue;
        if (s.phase === 'binding' || s.phase === 'bootstrap' || s.phase === 'custom') {
          totals[s.phase] += s.durationMs;
        }
      }
      const totalSpanSum = totals.preMain + totals.binding + totals.bootstrap + totals.custom;
      const denom = Math.max(totalSpanSum, (typeof report.preMainMs === 'number' ? report.preMainMs : 0) + (report.totalDurationMs || 0));
      const other = Math.max(0, denom - totalSpanSum);
      const segs = [
        ['preMain', totals.preMain],
        ['binding', totals.binding],
        ['bootstrap', totals.bootstrap],
        ['custom', totals.custom],
        ['other', other]
      ].filter(function (s) { return s[1] > 0; });

      if (denom > 0 && segs.length > 0) {
        html += '<div class="panel-body" style="padding-bottom:14px"><div class="stack-bar">';
        for (const seg of segs) {
          const pct = (seg[1] / denom) * 100;
          html += '<div class="stack-seg" style="width:' + pct.toFixed(2) + '%;background:' + PHASE_COLORS[seg[0]] + '" title="' + esc(PHASE_LABELS[seg[0]]) + ': ' + fmtMs(seg[1]) + ' (' + pct.toFixed(1) + '%)"></div>';
        }
        html += '</div><div class="wf-legend" style="margin-top:0">';
        for (const seg of segs) {
          const pct = (seg[1] / denom) * 100;
          html += '<span class="legend-item mono"><span class="phase-dot" style="background:' + PHASE_COLORS[seg[0]] + '"></span>' + esc(PHASE_LABELS[seg[0]]) + ': ' + fmtMs(seg[1]) + ' (' + pct.toFixed(0) + '%)</span>';
        }
        html += '</div></div>';
      }
    }

    const filteredSpanEntries = spanEntries.filter(function (pair) {
      return pair[1].max > 0;
    });

    if (filteredSpanEntries.length > 0) {
      filteredSpanEntries.sort(function (a, b) { return (b[1].p50 || 0) - (a[1].p50 || 0); });
      const hasDiff = Boolean(diff && diff.spanDiffs && Object.keys(diff.spanDiffs).length > 0);
      html += '<div class="table-wrap" style="border-top:1px solid var(--border)"><table><thead><tr>';
      html += '<th>Span</th><th class="num">Runs</th>';
      html += '<th class="num"><span class="tip-trigger" tabindex="0" data-tip="' + esc(STAT_TIPS.P50) + '">P50</span></th>';
      html += '<th class="num"><span class="tip-trigger" tabindex="0" data-tip="' + esc(STAT_TIPS.P90) + '">P90</span></th>';
      html += '<th class="num">Min – Max</th>';
      if (hasDiff) html += '<th class="num">vs Baseline</th>';
      html += '</tr></thead><tbody>';
      for (const pair of filteredSpanEntries) {
        const name = pair[0];
        const st = pair[1];
        const sd = hasDiff ? diff.spanDiffs[name] : null;
        html += '<tr><td class="mono">' + esc(name) + '</td>';
        html += '<td class="num mono">' + st.count + '</td>';
        html += '<td class="num mono"><strong>' + fmtMs(st.p50) + '</strong></td>';
        html += '<td class="num mono">' + fmtMs(st.p90) + '</td>';
        html += '<td class="num mono">' + fmtShortMs(st.min) + ' – ' + fmtShortMs(st.max) + '</td>';
        if (hasDiff) html += '<td class="num">' + (sd ? renderDiffPill(sd) : '—') + '</td>';
        html += '</tr>';
      }
      html += '</tbody></table></div>';
    }

    html += '</section>';
    return html;
  }

  function renderBasicTip() {
    if (mode !== 'basic') return '';
    return '<section class="panel">' +
      '<div class="panel-head"><div><h2 class="panel-title">Record Raster-Accurate TTID & TTFD (No Custom Spans Needed)</h2>' +
      '<div class="panel-sub">Basic mode reads Android OS timings (Displayed / Fully drawn) or screen-recorded Visual TTFD. Add ColdStartTracer for Flutter rasterized metrics:</div></div></div>' +
      '<div class="panel-body"><pre class="code-block">final tracer = ColdStartTracer();\n\n' +
      'void main() {\n' +
      '  tracer.startSession();\n' +
      '  WidgetsFlutterBinding.ensureInitialized();\n' +
      '  ColdStartTtidObserver(tracer: tracer).attach();\n' +
      '  runApp(const MyApp());\n' +
      '}\n\n' +
      '// Call once when your first screen shows real data:\n' +
      'ttfdController.markReady();</pre></div></section>';
  }

  function renderRunsTable() {
    if (runs.length === 0) return '';
    let html = '<section class="panel"><div class="panel-head"><div><h2 class="panel-title">All Launches</h2>';
    html += '<div class="panel-sub">' + runs.length + ' total' + (showSpans ? ' · click a row to inspect' : '') + '</div></div></div>';
    html += '<div class="table-wrap"><table><thead><tr>';
    html += '<th>Launch</th><th>State</th>';
    if (mode === 'full') {
      html += '<th class="num">Pre-main</th><th class="num">TTID</th><th class="num">TTFD</th><th class="num">Cold TTID</th><th class="num">Cold TTFD</th>';
    } else {
      html += '<th class="num">TTID (OS)</th><th class="num">TTFD</th><th class="num">OS WaitTime</th>';
    }
    html += '<th>Status</th></tr></thead><tbody>';

    runs.forEach(function (r, idx) {
      const rep = r.report;
      const isSelected = idx === state.selectedRunIdx;
      const statusBadges = [];
      if (r.isWarmup) statusBadges.push('<span class="badge">Warmup</span>');
      else if (r.error) statusBadges.push('<span class="badge badge-bad">' + esc(r.error) + '</span>');
      else {
        const anomalies = (rep && Array.isArray(rep.anomalies)) ? rep.anomalies : [];
        const nonCold = r.launchState && r.launchState.toUpperCase() !== 'COLD';
        if (nonCold) statusBadges.push('<span class="badge badge-warn">Non-COLD</span>');
        anomalies.forEach(function (a) {
          statusBadges.push('<span class="badge badge-warn">' + esc(a) + '</span>');
        });
        if (statusBadges.length === 0) statusBadges.push('<span class="badge badge-good">Reliable</span>');
      }

      html += '<tr class="clickable' + (isSelected ? ' row-selected' : '') + '" data-run-idx="' + idx + '">';
      html += '<td class="mono"><strong>' + esc(fmtRunLabel(r)) + '</strong>' + (idx === summary.representativeRunIndex && runs.length > 1 ? ' <span class="badge tip-trigger" tabindex="0" data-tip="Closest launch to the median (typical run).">P50</span>' : '') + '</td>';
      html += '<td class="mono">' + esc(r.launchState || '—') + '</td>';
      if (mode === 'full') {
        html += '<td class="num mono">' + fmtMs(rep && rep.preMainMs) + '</td>';
        html += '<td class="num mono">' + fmtMs(rep && rep.ttidMs) + '</td>';
        html += '<td class="num mono">' + fmtMs(rep && rep.ttfdMs) + '</td>';
        html += '<td class="num mono"><strong>' + fmtMs(rep && rep.ttidFromProcessStartMs) + '</strong></td>';
        html += '<td class="num mono"><strong>' + fmtMs(rep && rep.ttfdFromProcessStartMs) + '</strong></td>';
      } else {
        const basicTtfd = r.visualTtfdMs != null ? r.visualTtfdMs : r.osFullyDrawnMs;
        html += '<td class="num mono"><strong>' + fmtMs(r.osDisplayedMs != null ? r.osDisplayedMs : r.osTotalTimeMs) + '</strong></td>';
        html += '<td class="num mono"><strong>' + fmtMs(basicTtfd) + '</strong></td>';
        html += '<td class="num mono">' + fmtMs(r.osWaitTimeMs) + '</td>';
      }
      html += '<td>' + statusBadges.join(' ') + '</td></tr>';
    });

    html += '</tbody></table></div></section>';
    return html;
  }

  function buildPerfettoTrace(report) {
    const pid = 1;
    const us = function (ms) { return Math.round((ms || 0) * 1000); };
    const preMainUs = us(report.preMainMs || 0);
    const events = [{ name: 'process_name', ph: 'M', pid: pid, tid: 0, args: { name: 'cold_start_tracer' } }];
    let track = 0;

    function addTrack(name) {
      track += 1;
      events.push({ name: 'thread_name', ph: 'M', pid: pid, tid: track, args: { name: name } });
      events.push({ name: 'thread_sort_index', ph: 'M', pid: pid, tid: track, args: { sort_index: track } });
      return track;
    }

    if (typeof report.preMainMs === 'number') {
      const tid = addTrack('pre_main');
      events.push({ name: 'pre_main', cat: 'preMain', ph: 'X', ts: 0, dur: preMainUs, pid: pid, tid: tid });
    }
    for (const s of (report.spans || [])) {
      const tid = addTrack(s.name);
      const isMarker = s.phase === 'ttid' || s.phase === 'ttfd';
      const ev = {
        name: s.name,
        cat: s.phase || 'custom',
        ph: isMarker ? 'i' : (typeof s.durationMs === 'number' ? 'X' : 'B'),
        ts: preMainUs + us(s.startMs),
        pid: pid,
        tid: tid,
        args: Object.assign({ status: s.status || 'completed' }, s.metadata || {})
      };
      if (isMarker) ev.s = 'g';
      if (!isMarker && typeof s.durationMs === 'number') ev.dur = us(s.durationMs);
      events.push(ev);
    }
    return { displayTimeUnit: 'ms', traceEvents: events };
  }

  function downloadJson(filename, obj) {
    const blob = new Blob([JSON.stringify(obj, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    setTimeout(function () { URL.revokeObjectURL(url); }, 1000);
  }

  let tipEl = null;
  function ensureTipEl() {
    if (!tipEl) {
      tipEl = document.createElement('div');
      tipEl.className = 'tip-popover';
      tipEl.setAttribute('role', 'tooltip');
      document.body.appendChild(tipEl);
    }
    return tipEl;
  }

  function showTip(anchor) {
    const text = anchor.getAttribute('data-tip');
    if (!text) return;
    const el = ensureTipEl();
    el.textContent = text;
    el.classList.add('visible');
    const r = anchor.getBoundingClientRect();
    const tw = el.offsetWidth;
    const th = el.offsetHeight;
    let left = r.left + r.width / 2 - tw / 2;
    left = Math.max(12, Math.min(window.innerWidth - tw - 12, left));
    let top = r.top - th - 8;
    if (top < 12) top = r.bottom + 8;
    el.style.left = Math.round(left) + 'px';
    el.style.top = Math.round(top) + 'px';
  }

  function hideTip() {
    if (tipEl) tipEl.classList.remove('visible');
  }

  window.addEventListener('scroll', hideTip, { passive: true });

  function bindEvents() {
    hideTip();
    root.querySelectorAll('[data-tip]').forEach(function (el) {
      el.addEventListener('mouseenter', function () { showTip(el); });
      el.addEventListener('mouseleave', hideTip);
      el.addEventListener('focus', function () { showTip(el); });
      el.addEventListener('blur', hideTip);
    });

    const themeBtn = document.getElementById('btn-theme');
    if (themeBtn) themeBtn.addEventListener('click', toggleTheme);

    const printBtn = document.getElementById('btn-print');
    if (printBtn) printBtn.addEventListener('click', function () { window.print(); });

    const jsonBtn = document.getElementById('btn-json');
    if (jsonBtn) {
      jsonBtn.addEventListener('click', function () {
        downloadJson('cold_start_report.json', bench);
      });
    }

    const perfBtn = document.getElementById('btn-perfetto');
    if (perfBtn) {
      perfBtn.addEventListener('click', function () {
        const run = runs[state.selectedRunIdx];
        if (run && run.report) {
          downloadJson('cold_start_perfetto_run_' + run.index + '.json', buildPerfettoTrace(run.report));
        }
      });
    }

    const runSelect = document.getElementById('run-select');
    if (runSelect) {
      runSelect.addEventListener('change', function (e) {
        state.selectedRunIdx = Number(e.target.value);
        state.selectedSpanId = null;
        render();
      });
    }

    const searchInput = document.getElementById('span-search');
    if (searchInput) {
      searchInput.addEventListener('input', function (e) {
        const pos = e.target.selectionStart;
        state.searchQuery = e.target.value;
        render();
        const nextInput = document.getElementById('span-search');
        if (nextInput) {
          nextInput.focus();
          if (typeof pos === 'number') nextInput.setSelectionRange(pos, pos);
        }
      });
    }

    root.querySelectorAll('[data-phase]').forEach(function (el) {
      el.addEventListener('click', function () {
        state.phaseFilter = el.getAttribute('data-phase') || 'all';
        render();
      });
    });

    root.querySelectorAll('[data-span-id]').forEach(function (el) {
      function selectSpan() {
        const id = el.getAttribute('data-span-id');
        state.selectedSpanId = state.selectedSpanId === id ? null : id;
        render();
      }
      el.addEventListener('click', selectSpan);
      el.addEventListener('keydown', function (e) {
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          selectSpan();
        }
      });
    });

    root.querySelectorAll('[data-run-idx]').forEach(function (el) {
      el.addEventListener('click', function () {
        const idx = Number(el.getAttribute('data-run-idx'));
        if (!Number.isNaN(idx) && idx >= 0 && idx < runs.length) {
          state.selectedRunIdx = idx;
          state.selectedSpanId = null;
          render();
        }
      });
    });
  }

  function render() {
    root.innerHTML =
      renderHeader() +
      renderBanners() +
      renderBudget() +
      renderKpis() +
      renderDistribution() +
      renderWaterfall() +
      renderBreakdownAndSpans() +
      renderBasicTip() +
      renderRunsTable();
    bindEvents();
  }

  render();
})();
''';
}
