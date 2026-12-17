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
  --bg: #f6f8fb;
  --surface: #ffffff;
  --surface-muted: #f1f5f9;
  --border: #e2e8f0;
  --border-strong: #cbd5e1;
  --ink: #0f172a;
  --ink-muted: #475569;
  --ink-subtle: #64748b;
  --accent: #0f766e;
  --accent-soft: #ccfbf1;
  --good: #059669;
  --good-bg: #ecfdf5;
  --good-border: #a7f3d0;
  --bad: #dc2626;
  --bad-bg: #fef2f2;
  --bad-border: #fecaca;
  --warn: #d97706;
  --warn-bg: #fffbeb;
  --warn-border: #fde68a;
  --info: #2563eb;
  --info-bg: #eff6ff;
  --info-border: #bfdbfe;
  --phase-premain: #6366f1;
  --phase-binding: #0284c7;
  --phase-bootstrap: #d97706;
  --phase-custom: #0d9488;
  --phase-ttid: #10b981;
  --phase-ttfd: #7c3aed;
  --phase-failed: #e11d48;
  --shadow: 0 1px 2px rgba(15, 23, 42, 0.05);
  --mono: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace;
  --sans: -apple-system, BlinkMacSystemFont, "Segoe UI", Inter, Roboto, Helvetica, Arial, sans-serif;
}

:root[data-theme="dark"] {
  --bg: #0b1120;
  --surface: #111827;
  --surface-muted: #1e293b;
  --border: #1f2937;
  --border-strong: #334155;
  --ink: #f1f5f9;
  --ink-muted: #cbd5e1;
  --ink-subtle: #94a3b8;
  --accent: #2dd4bf;
  --accent-soft: #134e4a;
  --good: #34d399;
  --good-bg: rgba(16, 185, 129, 0.12);
  --good-border: rgba(52, 211, 153, 0.35);
  --bad: #f87171;
  --bad-bg: rgba(239, 68, 68, 0.14);
  --bad-border: rgba(248, 113, 113, 0.35);
  --warn: #fbbf24;
  --warn-bg: rgba(245, 158, 11, 0.14);
  --warn-border: rgba(251, 191, 36, 0.35);
  --info: #60a5fa;
  --info-bg: rgba(59, 130, 246, 0.14);
  --info-border: rgba(96, 165, 250, 0.35);
  --phase-premain: #818cf8;
  --phase-binding: #38bdf8;
  --phase-bootstrap: #fbbf24;
  --phase-custom: #2dd4bf;
  --phase-ttid: #34d399;
  --phase-ttfd: #a78bfa;
  --phase-failed: #fb7185;
  --shadow: 0 1px 2px rgba(0, 0, 0, 0.35);
}

* { box-sizing: border-box; }

body {
  margin: 0;
  background: var(--bg);
  color: var(--ink);
  font-family: var(--sans);
  font-size: 14px;
  line-height: 1.5;
  -webkit-font-smoothing: antialiased;
}

.mono {
  font-family: var(--mono);
  font-variant-numeric: tabular-nums;
}

.shell {
  max-width: 1240px;
  margin: 0 auto;
  padding: 24px 20px 56px;
}

.noscript {
  background: var(--warn-bg);
  border: 1px solid var(--warn-border);
  color: var(--warn);
  padding: 16px;
  border-radius: 10px;
}

/* Header */
.header {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: flex-start;
  gap: 16px;
  margin-bottom: 18px;
}

.header-left h1 {
  margin: 0 0 8px;
  font-size: 22px;
  font-weight: 700;
  letter-spacing: -0.02em;
}

.meta-strip {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}

.badge {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 3px 9px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 600;
  border: 1px solid var(--border);
  background: var(--surface);
  color: var(--ink-muted);
}

.badge-full { background: var(--info-bg); border-color: var(--info-border); color: var(--info); }
.badge-basic { background: var(--surface-muted); border-color: var(--border-strong); color: var(--ink-muted); }
.badge-good { background: var(--good-bg); border-color: var(--good-border); color: var(--good); }
.badge-warn { background: var(--warn-bg); border-color: var(--warn-border); color: var(--warn); }
.badge-bad { background: var(--bad-bg); border-color: var(--bad-border); color: var(--bad); }

.actions {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
}

.btn {
  appearance: none;
  border: 1px solid var(--border-strong);
  background: var(--surface);
  color: var(--ink);
  font-family: var(--sans);
  font-size: 12.5px;
  font-weight: 600;
  padding: 7px 12px;
  border-radius: 8px;
  cursor: pointer;
  transition: background 0.15s ease, border-color 0.15s ease;
}

.btn:hover { background: var(--surface-muted); }
.btn:active { transform: translateY(0.5px); }

/* Banners */
.banners {
  display: flex;
  flex-direction: column;
  gap: 10px;
  margin-bottom: 18px;
}

.banner {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 12px;
  padding: 11px 14px;
  border-radius: 10px;
  font-size: 13px;
  border: 1px solid var(--border);
  background: var(--surface);
}

.banner-warn { background: var(--warn-bg); border-color: var(--warn-border); color: var(--ink); }
.banner-bad { background: var(--bad-bg); border-color: var(--bad-border); color: var(--ink); }
.banner-info { background: var(--info-bg); border-color: var(--info-border); color: var(--ink); }
.banner strong { font-weight: 700; }

/* Cards & Panels */
.panel {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 12px;
  padding: 18px;
  margin-bottom: 18px;
  box-shadow: var(--shadow);
}

.panel-head {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
  margin-bottom: 14px;
}

.panel-title {
  margin: 0;
  font-size: 15px;
  font-weight: 700;
  letter-spacing: -0.01em;
}

.panel-sub {
  font-size: 12.5px;
  color: var(--ink-subtle);
}

/* KPI Grid */
.kpi-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(195px, 1fr));
  gap: 12px;
  margin-bottom: 18px;
}

.kpi-card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 12px;
  padding: 14px 16px;
  box-shadow: var(--shadow);
  display: flex;
  flex-direction: column;
  gap: 4px;
}

.kpi-label {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-size: 12px;
  font-weight: 600;
  color: var(--ink-subtle);
  text-transform: uppercase;
  letter-spacing: 0.04em;
}

.kpi-value {
  font-size: 26px;
  font-weight: 700;
  letter-spacing: -0.02em;
  line-height: 1.2;
}

.kpi-sub {
  font-size: 12px;
  color: var(--ink-subtle);
}

.diff-pill {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  width: fit-content;
  margin-top: 4px;
  padding: 2px 8px;
  border-radius: 999px;
  font-size: 11.5px;
  font-weight: 600;
}

.diff-improved { background: var(--good-bg); color: var(--good); border: 1px solid var(--good-border); }
.diff-regressed { background: var(--bad-bg); color: var(--bad); border: 1px solid var(--bad-border); }
.diff-neutral { background: var(--surface-muted); color: var(--ink-subtle); border: 1px solid var(--border); }

/* Budget Panel */
.budget-list {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(290px, 1fr));
  gap: 10px;
}

.budget-item {
  border: 1px solid var(--border);
  border-radius: 9px;
  padding: 10px 12px;
  background: var(--bg);
}

.budget-item.fail { border-color: var(--bad-border); background: var(--bad-bg); }
.budget-item.pass { border-color: var(--good-border); }

.budget-row {
  display: flex;
  justify-content: space-between;
  align-items: baseline;
  gap: 8px;
  margin-bottom: 6px;
  font-size: 13px;
}

.budget-bar-track {
  height: 7px;
  border-radius: 999px;
  background: var(--border);
  overflow: hidden;
}

.budget-bar-fill {
  height: 100%;
  border-radius: 999px;
  background: var(--good);
}

.budget-item.fail .budget-bar-fill { background: var(--bad); }

/* Controls */
.controls {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}

.select, .input {
  border: 1px solid var(--border-strong);
  background: var(--bg);
  color: var(--ink);
  border-radius: 8px;
  padding: 6px 10px;
  font-size: 12.5px;
  font-family: var(--sans);
}

.pill-group {
  display: inline-flex;
  flex-wrap: wrap;
  gap: 4px;
}

.pill-btn {
  border: 1px solid var(--border);
  background: var(--bg);
  color: var(--ink-muted);
  border-radius: 999px;
  padding: 4px 10px;
  font-size: 12px;
  font-weight: 600;
  cursor: pointer;
}

.pill-btn.active {
  background: var(--ink);
  color: var(--bg);
  border-color: var(--ink);
}

/* Distribution Chart */
.dist-wrap {
  width: 100%;
  overflow-x: auto;
}

.dist-svg {
  display: block;
  width: 100%;
  min-width: 420px;
  height: 170px;
}

.dist-bar { cursor: pointer; transition: opacity 0.12s ease; }
.dist-bar:hover { opacity: 0.85; }

/* Waterfall */
.wf-container {
  position: relative;
  border: 1px solid var(--border);
  border-radius: 10px;
  overflow: hidden;
  background: var(--bg);
}

.wf-ruler {
  display: grid;
  grid-template-columns: 240px 1fr 110px;
  border-bottom: 1px solid var(--border);
  background: var(--surface-muted);
  font-size: 11px;
  color: var(--ink-subtle);
}

.wf-ruler-label {
  padding: 7px 12px;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.04em;
}

.wf-ruler-axis {
  position: relative;
  height: 28px;
  border-left: 1px solid var(--border);
  border-right: 1px solid var(--border);
}

.wf-tick {
  position: absolute;
  top: 6px;
  transform: translateX(-50%);
  white-space: nowrap;
}

.wf-tick.left { transform: none; left: 6px; }
.wf-tick.right { transform: translateX(-100%); right: 6px; left: auto; }

.wf-rows {
  position: relative;
}

.wf-row {
  display: grid;
  grid-template-columns: 240px 1fr 110px;
  border-bottom: 1px solid var(--border);
  cursor: pointer;
  background: var(--surface);
  transition: background 0.1s ease;
}

.wf-row:last-child { border-bottom: none; }
.wf-row:hover { background: var(--surface-muted); }
.wf-row.selected { background: var(--info-bg); }

.wf-name {
  padding: 8px 12px;
  display: flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
}

.phase-dot {
  width: 9px;
  height: 9px;
  border-radius: 999px;
  flex-shrink: 0;
}

.wf-name-text {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  font-size: 13px;
  font-weight: 500;
}

.wf-track {
  position: relative;
  border-left: 1px solid var(--border);
  border-right: 1px solid var(--border);
  min-height: 34px;
}

.wf-guide {
  position: absolute;
  top: 0;
  bottom: 0;
  width: 1px;
  border-left: 1.5px dashed;
  pointer-events: none;
  opacity: 0.55;
  z-index: 1;
}

.wf-bar {
  position: absolute;
  top: 8px;
  height: 18px;
  border-radius: 4px;
  min-width: 3px;
  z-index: 2;
}

.wf-marker {
  position: absolute;
  top: 5px;
  width: 10px;
  height: 24px;
  margin-left: -5px;
  z-index: 3;
  display: flex;
  align-items: center;
  justify-content: center;
}

.wf-diamond {
  width: 10px;
  height: 10px;
  transform: rotate(45deg);
  border-radius: 2px;
}

.wf-dur {
  padding: 8px 12px;
  text-align: right;
  font-size: 12.5px;
  color: var(--ink-muted);
  white-space: nowrap;
}

.wf-legend {
  display: flex;
  flex-wrap: wrap;
  gap: 14px;
  margin-top: 10px;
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
  margin-top: 12px;
  padding: 12px 14px;
  border-radius: 9px;
  border: 1px solid var(--border-strong);
  background: var(--bg);
}

.inspector-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
  gap: 10px;
  margin-top: 8px;
}

.inspector-kv span {
  display: block;
  font-size: 11px;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: var(--ink-subtle);
}

.inspector-kv strong {
  font-size: 13px;
}

/* Breakdown Stacked Bar */
.stack-bar {
  display: flex;
  height: 18px;
  border-radius: 999px;
  overflow: hidden;
  background: var(--surface-muted);
  margin-bottom: 12px;
}

.stack-seg { height: 100%; min-width: 2px; }

/* Tables */
.table-wrap { overflow-x: auto; }

table {
  width: 100%;
  border-collapse: collapse;
  font-size: 13px;
}

th, td {
  padding: 9px 10px;
  border-bottom: 1px solid var(--border);
  text-align: left;
  white-space: nowrap;
}

th {
  font-size: 11.5px;
  text-transform: uppercase;
  letter-spacing: 0.04em;
  color: var(--ink-subtle);
  background: var(--surface-muted);
}

th.num, td.num { text-align: right; }
tbody tr:hover { background: var(--surface-muted); }
tbody tr.clickable { cursor: pointer; }
tbody tr.row-selected { background: var(--info-bg); }

/* Basic Mode Tip */
.code-block {
  background: var(--bg);
  border: 1px solid var(--border);
  border-radius: 8px;
  padding: 12px 14px;
  overflow-x: auto;
  font-family: var(--mono);
  font-size: 12px;
  line-height: 1.55;
  margin: 10px 0 0;
}

.empty-state {
  padding: 20px;
  text-align: center;
  color: var(--ink-subtle);
  font-size: 13px;
}

@media (max-width: 760px) {
  .wf-ruler, .wf-row {
    grid-template-columns: 155px 1fr 84px;
  }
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
    if (typeof run.osTotalTimeMs === 'number') return run.osTotalTimeMs;
    if (typeof run.osDisplayedMs === 'number') return run.osDisplayedMs;
    if (typeof run.osWaitTimeMs === 'number') return run.osWaitTimeMs;
    return null;
  }

  function renderDiffPill(metricDiff) {
    if (!metricDiff) return '';
    const sign = metricDiff.deltaMs > 0 ? '+' : '';
    const arrow = metricDiff.trend === 'improved' ? '▼' : (metricDiff.trend === 'regressed' ? '▲' : '≈');
    const pct = typeof metricDiff.deltaPercent === 'number'
      ? ' (' + sign + metricDiff.deltaPercent.toFixed(1) + '%)'
      : '';
    const cls = metricDiff.trend === 'improved'
      ? 'diff-improved'
      : (metricDiff.trend === 'regressed' ? 'diff-regressed' : 'diff-neutral');
    const title = 'Baseline: ' + fmtMs(metricDiff.baselineMs) + ' → Current: ' + fmtMs(metricDiff.currentMs);
    return '<span class="diff-pill mono ' + cls + '" title="' + esc(title) + '">' +
      arrow + ' ' + sign + metricDiff.deltaMs.toFixed(1) + ' ms' + esc(pct) + '</span>';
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
    html += '<h1>' + esc(payload.title || 'Cold Start Report') + '</h1>';
    html += '<div class="meta-strip">';
    html += '<span class="badge ' + (mode === 'full' ? 'badge-full' : 'badge-basic') + '">' +
      (mode === 'full' ? 'FULL TRACER' : 'BASIC OS MODE') + '</span>';
    if (buildMode !== 'unknown') {
      html += '<span class="badge ' + buildCls + '">' + esc(buildMode.toUpperCase()) + '</span>';
    }
    if (devParts.length > 0) {
      html += '<span class="badge">' + esc(devParts.join(' · ')) + '</span>';
    }
    if (env.isEmulator) {
      html += '<span class="badge badge-warn">EMULATOR</span>';
    }
    if (env.gitBranch || env.gitCommit) {
      const gitLabel = [env.gitBranch, env.gitCommit].filter(Boolean).join(' @ ') + (env.gitDirty ? ' *' : '');
      html += '<span class="badge mono">' + esc(gitLabel) + '</span>';
    }
    if (bench.generatedAtIso) {
      html += '<span class="badge mono">' + esc(bench.generatedAtIso.replace('T', ' ').replace(/\.\d+Z$/, ' UTC')) + '</span>';
    }
    html += '</div></div>';

    html += '<div class="actions">';
    html += '<button class="btn" id="btn-json">Download JSON</button>';
    if (hasPerfetto) {
      html += '<button class="btn" id="btn-perfetto">Perfetto Trace</button>';
    }
    html += '<button class="btn" id="btn-theme">' + (state.theme === 'dark' ? 'Light Theme' : 'Dark Theme') + '</button>';
    html += '</div></header>';
    return html;
  }

  function renderBanners() {
    const items = [];
    if (env.buildMode === 'debug') {
      items.push({ cls: 'banner-bad', text: '<strong>Debug build detected.</strong> Debug mode is dramatically slower than production; re-run with <code>--release</code> for accurate numbers.' });
    }
    if (env.isEmulator) {
      items.push({ cls: 'banner-warn', text: '<strong>Emulator run.</strong> Emulator startup timings vary heavily by host load; verify release builds on a physical device.' });
    }
    if (summary.usedUnreliableFallback) {
      items.push({ cls: 'banner-warn', text: '<strong>No reliable cold-start runs recorded.</strong> Summary metrics are computed from unreliable launches (e.g., anomaly or non-COLD launch state).' });
    }
    if (summary.failedRuns > 0) {
      items.push({ cls: 'banner-bad', text: '<strong>' + summary.failedRuns + ' run(s) failed or timed out.</strong> Inspect the Runs table below for details.' });
    }
    if (summary.measuredRuns === 1 && summary.warmupRuns === 0) {
      items.push({ cls: 'banner-info', text: '<strong>Single launch measured.</strong> Tip: run with <code>--runs 5 --warmup 1</code> to discard first-launch warmup and get stable P50/P90 percentiles.' });
    }
    if (items.length === 0) return '';
    return '<div class="banners">' + items.map(function (b) {
      return '<div class="banner ' + b.cls + '"><div>' + b.text + '</div></div>';
    }).join('') + '</div>';
  }

  function renderBudget() {
    if (!budget || !Array.isArray(budget.checks) || budget.checks.length === 0) return '';
    const passedCount = budget.checks.filter(function (c) { return c.passed; }).length;
    const badge = budget.passed
      ? '<span class="badge badge-good">PASSED (' + passedCount + '/' + budget.checks.length + ')</span>'
      : '<span class="badge badge-bad">FAILED (' + (budget.checks.length - passedCount) + ' violation' + (budget.checks.length - passedCount === 1 ? '' : 's') + ')</span>';

    let html = '<section class="panel"><div class="panel-head">';
    html += '<div><h2 class="panel-title">CI Performance Budget</h2><div class="panel-sub">Evaluated against ' + esc((budget.stat || 'p50').toUpperCase()) + '</div></div>';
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
    const cards = [];

    function statRange(m, fallbackSub) {
      if (!m) return fallbackSub;
      if (m.count > 1) {
        return 'P90 ' + fmtMs(m.p90) + ' · ' + fmtShortMs(m.min) + '–' + fmtShortMs(m.max) + ' · σ ' + m.stdDev.toFixed(1);
      }
      return fallbackSub;
    }

    function pushMetric(key, label, subHint, options) {
      const opts = options || {};
      const m = summary[key];
      if (!m && !opts.alwaysShow) return;
      const primary = m ? (m[statKey] != null ? m[statKey] : m.p50) : null;
      cards.push({
        label: label,
        tag: m ? statLabel : 'MISSING',
        value: m ? fmtMs(primary) : 'Not recorded',
        sub: m ? statRange(m, opts.subOverride || subHint || '1 launch') : (opts.missingHint || 'Not recorded'),
        diff: m && diff && diff.metrics ? diff.metrics[key] : null
      });
    }

    if (mode === 'full') {
      // Always show TTID and TTFD prominently at the front.
      if (summary.ttidFromProcessStartMs) {
        const dartTtid = summary.ttidMs ? ('main() → first frame: ' + fmtMs(summary.ttidMs[statKey] != null ? summary.ttidMs[statKey] : summary.ttidMs.p50)) : 'Process start → first frame';
        pushMetric('ttidFromProcessStartMs', 'TTID (Cold)', dartTtid, { alwaysShow: true, subOverride: dartTtid });
      } else {
        pushMetric('ttidMs', 'TTID', 'main() → first frame', { alwaysShow: true, missingHint: 'Attach ColdStartTtidObserver before runApp()' });
      }

      if (summary.ttfdFromProcessStartMs) {
        const dartTtfd = summary.ttfdMs ? ('main() → full display: ' + fmtMs(summary.ttfdMs[statKey] != null ? summary.ttfdMs[statKey] : summary.ttfdMs.p50)) : 'Process start → full content';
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
        pushMetric('visualTtfdMs', 'TTFD (Visual)', 'Screen recording: launch → settled frame', { alwaysShow: true });
      } else {
        pushMetric('osFullyDrawnMs', 'TTFD (OS)', 'Android reportFullyDrawn()', { alwaysShow: true, missingHint: 'Use --filmstrip for visual TTFD, or call reportFullyDrawn() / TtfdBoundary' });
      }
      pushMetric('osWaitTimeMs', 'OS WaitTime', 'Includes IPC wait');
    }

    const reliableText = (summary.reliableRuns || 0) + ' / ' + (summary.measuredRuns || 0);
    cards.push({
      label: 'Reliability',
      tag: (summary.warmupRuns || 0) > 0 ? ('+' + summary.warmupRuns + ' warmup') : 'COLD',
      value: reliableText,
      sub: summary.reliableRuns === summary.measuredRuns && summary.measuredRuns > 0
        ? 'All measured launches reliable'
        : 'Excluded anomalous / non-COLD runs',
      diff: null
    });

    let html = '<section class="kpi-grid">';
    for (const c of cards) {
      html += '<div class="kpi-card">';
      html += '<div class="kpi-label"><span>' + esc(c.label) + '</span><span class="mono">' + esc(c.tag) + '</span></div>';
      html += '<div class="kpi-value mono">' + esc(c.value) + '</div>';
      html += '<div class="kpi-sub mono">' + esc(c.sub) + '</div>';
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
    const yMax = maxVal * 1.15;

    const primaryMetricObj = mode === 'full'
      ? (summary.ttfdFromProcessStartMs || summary.ttidFromProcessStartMs || summary.ttfdMs || summary.ttidMs || summary.osTotalTimeMs)
      : summary.osTotalTimeMs;
    const p50 = primaryMetricObj ? primaryMetricObj.p50 : null;

    const width = Math.max(520, runs.length * 64 + 80);
    const height = 170;
    const padL = 56;
    const padR = 20;
    const padT = 18;
    const padB = 34;
    const chartW = width - padL - padR;
    const chartH = height - padT - padB;
    const step = chartW / runs.length;
    const barW = Math.min(36, Math.max(14, step * 0.56));

    let svg = '<svg class="dist-svg" viewBox="0 0 ' + width + ' ' + height + '" preserveAspectRatio="xMinYMid meet">';
    // Horizontal gridlines
    for (let g = 0; g <= 3; g++) {
      const frac = g / 3;
      const y = padT + chartH * (1 - frac);
      const label = Math.round(yMax * frac) + 'ms';
      svg += '<line x1="' + padL + '" y1="' + y.toFixed(1) + '" x2="' + (width - padR) + '" y2="' + y.toFixed(1) + '" stroke="var(--border)" stroke-width="1"/>';
      svg += '<text x="' + (padL - 8) + '" y="' + (y + 4).toFixed(1) + '" text-anchor="end" font-size="10.5" fill="var(--ink-subtle)" class="mono">' + label + '</text>';
    }

    if (typeof p50 === 'number' && yMax > 0) {
      const py = padT + chartH * (1 - p50 / yMax);
      svg += '<line x1="' + padL + '" y1="' + py.toFixed(1) + '" x2="' + (width - padR) + '" y2="' + py.toFixed(1) + '" stroke="var(--accent)" stroke-width="1.5" stroke-dasharray="4 3"/>';
      svg += '<text x="' + (width - padR) + '" y="' + (py - 4).toFixed(1) + '" text-anchor="end" font-size="10.5" font-weight="600" fill="var(--accent)" class="mono">P50 ' + p50.toFixed(0) + 'ms</text>';
    }

    runs.forEach(function (run, idx) {
      const v = values[idx];
      const cx = padL + step * idx + step / 2;
      const x = cx - barW / 2;
      const isSelected = idx === state.selectedRunIdx;
      const isBad = Boolean(run.error);
      const isWarn = !run.isWarmup && !isBad && ((run.launchState && run.launchState.toUpperCase() !== 'COLD') || (run.report && Array.isArray(run.report.anomalies) && run.report.anomalies.length > 0));

      let fill = 'var(--phase-custom)';
      if (run.isWarmup) fill = 'var(--border-strong)';
      else if (isBad) fill = 'var(--phase-failed)';
      else if (isWarn) fill = 'var(--warn)';

      if (typeof v === 'number' && yMax > 0) {
        const bh = Math.max(4, (v / yMax) * chartH);
        const y = padT + chartH - bh;
        svg += '<g class="dist-bar" data-run-idx="' + idx + '">';
        svg += '<rect x="' + x.toFixed(1) + '" y="' + y.toFixed(1) + '" width="' + barW.toFixed(1) + '" height="' + bh.toFixed(1) + '" rx="4" fill="' + fill + '" stroke="' + (isSelected ? 'var(--ink)' : 'none') + '" stroke-width="' + (isSelected ? '2' : '0') + '"/>';
        svg += '<text x="' + cx.toFixed(1) + '" y="' + (y - 4).toFixed(1) + '" text-anchor="middle" font-size="10" fill="var(--ink-muted)" class="mono">' + Math.round(v) + '</text>';
        svg += '</g>';
      } else {
        svg += '<g class="dist-bar" data-run-idx="' + idx + '">';
        svg += '<text x="' + cx.toFixed(1) + '" y="' + (padT + chartH - 8).toFixed(1) + '" text-anchor="middle" font-size="12" fill="var(--bad)" class="mono">✕</text>';
        svg += '</g>';
      }

      const shortLbl = run.isWarmup ? ('W' + run.index) : ('R' + run.index);
      svg += '<text x="' + cx.toFixed(1) + '" y="' + (height - 10) + '" text-anchor="middle" font-size="11" font-weight="' + (isSelected ? '700' : '500') + '" fill="' + (isSelected ? 'var(--ink)' : 'var(--ink-subtle)') + '" class="mono">' + shortLbl + '</text>';
    });
    svg += '</svg>';

    return '<section class="panel"><div class="panel-head"><div><h2 class="panel-title">Run Distribution</h2><div class="panel-sub">Click any launch bar to inspect it below</div></div>' +
      '<div class="wf-legend"><span class="legend-item"><span class="phase-dot" style="background:var(--phase-custom)"></span>Reliable</span>' +
      '<span class="legend-item"><span class="phase-dot" style="background:var(--border-strong)"></span>Warmup</span>' +
      '<span class="legend-item"><span class="phase-dot" style="background:var(--warn)"></span>Anomaly / Non-COLD</span></div></div>' +
      '<div class="dist-wrap">' + svg + '</div></section>';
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
      html += '<select class="select mono" id="run-select">' + optionsHtml + '</select>';
    }
    html += '<input class="input" id="span-search" type="search" placeholder="Filter spans..." value="' + esc(state.searchQuery) + '">';
    html += '</div></div>';

    html += '<div class="pill-group" style="margin-bottom:12px;">';
    for (const pair of filters) {
      html += '<button class="pill-btn' + (state.phaseFilter === pair[0] ? ' active' : '') + '" data-phase="' + pair[0] + '">' + pair[1] + '</button>';
    }
    html += '</div>';

    if (!report) {
      html += '<div class="empty-state">No tracer spans recorded for this launch.</div></section>';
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
    html += '<div class="wf-container">';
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
        const widthPct = Math.max(0.4, Math.min(100 - leftPct, ((r.endAbs - r.startAbs) / maxTimeline) * 100));
        const selectedCls = state.selectedSpanId === r.id ? ' selected' : '';
        const durLabel = r.isMarker
          ? ('@ ' + fmtMs(r.startAbs))
          : (typeof r.durationMs === 'number' ? fmtMs(r.durationMs) : 'running');

        html += '<div class="wf-row' + selectedCls + '" data-span-id="' + esc(r.id) + '">';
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
    html += '</div></div>';

    // Legend
    html += '<div class="wf-legend">';
    ['preMain', 'binding', 'bootstrap', 'custom', 'ttid', 'ttfd'].forEach(function (p) {
      html += '<span class="legend-item"><span class="phase-dot" style="background:' + PHASE_COLORS[p] + '"></span>' + PHASE_LABELS[p] + '</span>';
    });
    html += '<span class="legend-item"><span class="phase-dot" style="background:var(--phase-failed)"></span>Failed</span>';
    html += '</div>';

    // Inspector
    const inspected = rows.find(function (r) { return r.id === state.selectedSpanId; });
    if (inspected) {
      const share = typeof inspected.durationMs === 'number' && maxTimeline > 0
        ? ((inspected.durationMs / maxTimeline) * 100).toFixed(1) + '%'
        : '—';
      const metaEntries = Object.entries(inspected.metadata || {});
      html += '<div class="inspector">';
      html += '<div style="display:flex;justify-content:space-between;align-items:center;">';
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

    html += '</section>';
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
    html += '<div class="panel-sub">Phase shares from selected launch · span statistics aggregated across reliable runs</div></div></div>';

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
        html += '<div class="stack-bar">';
        for (const seg of segs) {
          const pct = (seg[1] / denom) * 100;
          html += '<div class="stack-seg" style="width:' + pct.toFixed(2) + '%;background:' + PHASE_COLORS[seg[0]] + '" title="' + esc(PHASE_LABELS[seg[0]]) + ': ' + fmtMs(seg[1]) + ' (' + pct.toFixed(1) + '%)"></div>';
        }
        html += '</div><div class="wf-legend" style="margin-bottom:16px">';
        for (const seg of segs) {
          const pct = (seg[1] / denom) * 100;
          html += '<span class="legend-item mono"><span class="phase-dot" style="background:' + PHASE_COLORS[seg[0]] + '"></span>' + esc(PHASE_LABELS[seg[0]]) + ': ' + fmtMs(seg[1]) + ' (' + pct.toFixed(0) + '%)</span>';
        }
        html += '</div>';
      }
    }

    const filteredSpanEntries = spanEntries.filter(function (pair) {
      const hasDiffForSpan = Boolean(diff && diff.spanDiffs && diff.spanDiffs[pair[0]]);
      return pair[1].max > 0 || hasDiffForSpan;
    });

    if (filteredSpanEntries.length > 0) {
      filteredSpanEntries.sort(function (a, b) { return (b[1].p50 || 0) - (a[1].p50 || 0); });
      const hasDiff = Boolean(diff && diff.spanDiffs && Object.keys(diff.spanDiffs).length > 0);
      html += '<div class="table-wrap"><table><thead><tr>';
      html += '<th>Span</th><th class="num">Runs</th><th class="num">P50</th><th class="num">P90</th><th class="num">Min – Max</th>';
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
      '<div class="panel-sub">Basic mode reads Android OS launch timings (Displayed / Fully drawn). To measure Flutter rasterized TTID & TTFD without defining any custom spans:</div></div></div>' +
      '<pre class="code-block">final tracer = ColdStartTracer();\n\n' +
      'void main() {\n' +
      '  tracer.startSession();\n' +
      '  WidgetsFlutterBinding.ensureInitialized();\n' +
      '  ColdStartTtidObserver(tracer: tracer).attach();\n' +
      '  runApp(const MyApp());\n' +
      '}\n\n' +
      '// Call once when your first screen shows real data:\n' +
      'ttfdController.markReady();</pre></section>';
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
      html += '<th class="num">TTID (OS)</th><th class="num">TTFD (OS)</th><th class="num">OS WaitTime</th>';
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
      html += '<td class="mono"><strong>' + esc(fmtRunLabel(r)) + '</strong>' + (idx === summary.representativeRunIndex && runs.length > 1 ? ' <span class="badge">P50</span>' : '') + '</td>';
      html += '<td class="mono">' + esc(r.launchState || '—') + '</td>';
      if (mode === 'full') {
        html += '<td class="num mono">' + fmtMs(rep && rep.preMainMs) + '</td>';
        html += '<td class="num mono">' + fmtMs(rep && rep.ttidMs) + '</td>';
        html += '<td class="num mono">' + fmtMs(rep && rep.ttfdMs) + '</td>';
        html += '<td class="num mono"><strong>' + fmtMs(rep && rep.ttidFromProcessStartMs) + '</strong></td>';
        html += '<td class="num mono"><strong>' + fmtMs(rep && rep.ttfdFromProcessStartMs) + '</strong></td>';
      } else {
        html += '<td class="num mono"><strong>' + fmtMs(r.osDisplayedMs != null ? r.osDisplayedMs : r.osTotalTimeMs) + '</strong></td>';
        html += '<td class="num mono"><strong>' + fmtMs(r.osFullyDrawnMs) + '</strong></td>';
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

  function bindEvents() {
    const themeBtn = document.getElementById('btn-theme');
    if (themeBtn) themeBtn.addEventListener('click', toggleTheme);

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
      el.addEventListener('click', function () {
        const id = el.getAttribute('data-span-id');
        state.selectedSpanId = state.selectedSpanId === id ? null : id;
        render();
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
