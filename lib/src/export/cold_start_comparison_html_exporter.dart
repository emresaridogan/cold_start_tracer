import 'dart:convert';

import 'cold_start_benchmark_report.dart';
import 'cold_start_comparison_report.dart';

/// Produces a self-contained, offline Before-vs-After comparison HTML report
/// with proportional metric blocks, aligned filmstrip strips (with green TTFD
/// frame indicators), keyboard-navigable frame lightbox, and a median/P90
/// improvement table in English or Turkish.
final class ColdStartComparisonHtmlExporter {
  /// Creates the comparison HTML exporter.
  const ColdStartComparisonHtmlExporter();

  /// Renders [comparison] as a standalone offline HTML document.
  String formatComparison(
    ColdStartComparisonReport comparison, {
    ComparisonLanguage language = ComparisonLanguage.en,
    ColdStartBenchmarkBudgetResult? budgetResult,
  }) {
    final pkg =
        comparison.after.environment.packageName ??
        comparison.before.environment.packageName;
    final resolvedTitle =
        (comparison.title != null && comparison.title!.trim().isNotEmpty)
            ? comparison.title!.trim()
            : (pkg != null
                ? '$pkg cold start: ${comparison.beforeLabel} vs ${comparison.afterLabel}'
                : 'Cold start: ${comparison.beforeLabel} vs ${comparison.afterLabel}');

    final payload = <String, Object?>{
      'title': resolvedTitle,
      'lang': language.name,
      'comparison': comparison.toJsonMap(),
      if (budgetResult != null) 'budgetResult': budgetResult.toJsonMap(),
    };

    final escapedTitle = _escapeHtml(resolvedTitle);
    final embeddedJson = _escapeJsonForScript(jsonEncode(payload));
    final htmlLang = language == ComparisonLanguage.tr ? 'tr' : 'en';

    return '''<!DOCTYPE html>
<html lang="$htmlLang">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$escapedTitle</title>
<style>
$_css
</style>
</head>
<body>
<div id="app" class="page">
  <noscript>
    <div class="noscript">JavaScript is required to render this Cold Start comparison report.</div>
  </noscript>
</div>
<script id="cst-compare-data" type="application/json">$embeddedJson</script>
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
  --surface-subtle: #efeee9;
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
  --good-badge: #15803d;
  --good-bg: rgba(22, 163, 74, 0.10);
  --good-border: rgba(22, 163, 74, 0.28);
  --ttid: #1d4ed8;
  --ttid-ring: #2563eb;
  --ttid-badge: #1d4ed8;
  --ttid-bg: rgba(37, 99, 235, 0.10);
  --ttid-border: rgba(37, 99, 235, 0.28);
  --bad: #c81e1e;
  --bad-bg: rgba(220, 38, 38, 0.09);
  --bad-border: rgba(220, 38, 38, 0.28);
  --bar-before: #cbc9c2;
  --shadow-sm: 0 1px 2px rgba(20, 20, 19, 0.04), 0 6px 18px -10px rgba(20, 20, 19, 0.08);
  --shadow-frame: 0 2px 6px rgba(20, 20, 19, 0.07), 0 8px 20px -12px rgba(20, 20, 19, 0.14);
  --shadow-modal: 0 24px 64px -16px rgba(15, 23, 42, 0.38);
  --radius-lg: 14px;
  --radius-md: 10px;
  --radius-sm: 8px;
  --sans: Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
  --mono: "JetBrains Mono", ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}

:root[data-theme="dark"] {
  --bg: #0b0c10;
  --surface: #13151b;
  --surface-subtle: #1b1e26;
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
  --good-badge: #15803d;
  --good-bg: rgba(34, 197, 94, 0.14);
  --good-border: rgba(74, 222, 128, 0.30);
  --ttid: #60a5fa;
  --ttid-ring: #3b82f6;
  --ttid-badge: #1d4ed8;
  --ttid-bg: rgba(59, 130, 246, 0.16);
  --ttid-border: rgba(96, 165, 250, 0.34);
  --bad: #f87171;
  --bad-bg: rgba(239, 68, 68, 0.15);
  --bad-border: rgba(248, 113, 113, 0.32);
  --bar-before: #333947;
  --shadow-sm: 0 1px 2px rgba(0, 0, 0, 0.35), 0 10px 24px -14px rgba(0, 0, 0, 0.65);
  --shadow-frame: 0 4px 12px rgba(0, 0, 0, 0.45);
  --shadow-modal: 0 28px 80px -16px rgba(0, 0, 0, 0.78);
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

.num { font-variant-numeric: tabular-nums; }
.mono { font-family: var(--mono); font-variant-numeric: tabular-nums; }

.icon {
  display: inline-block;
  width: 15px;
  height: 15px;
  flex-shrink: 0;
  vertical-align: -2px;
}

.icon-sm { width: 13px; height: 13px; }

.page {
  max-width: 1240px;
  margin: 0 auto;
  padding: 28px 24px 56px;
}

.noscript {
  padding: 16px;
  border-radius: var(--radius-md);
  border: 1px solid var(--border);
  background: var(--surface);
}

/* Header */
.top-bar {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: flex-start;
  gap: 16px 24px;
  margin-bottom: 22px;
}

.title-block {
  flex: 1 1 320px;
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

.title {
  margin: 0;
  font-size: 22px;
  font-weight: 700;
  letter-spacing: -0.025em;
  line-height: 1.25;
  text-wrap: balance;
  overflow-wrap: anywhere;
}

.meta-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
}

.meta-chip {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 3px 9px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 500;
  color: var(--ink-muted);
  background: var(--surface);
  border: 1px solid var(--border);
  max-width: 100%;
  overflow-wrap: anywhere;
}

.top-actions {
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

.btn:hover {
  background: var(--surface-subtle);
  border-color: var(--border-strong);
}

.btn:active { transform: translateY(0.5px); }
.btn:disabled { opacity: 0.42; cursor: not-allowed; pointer-events: none; }

/* Budget Banner */
.budget-banner {
  border: 1px solid var(--border);
  border-radius: var(--radius-lg);
  padding: 14px 18px;
  margin-bottom: 18px;
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 10px 18px;
  background: var(--surface);
  box-shadow: var(--shadow-sm);
}

.budget-banner.pass { border-color: var(--good-border); background: var(--good-bg); }
.budget-banner.fail { border-color: var(--bad-border); background: var(--bad-bg); }

.budget-title {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  font-weight: 700;
  font-size: 13.5px;
}

.budget-banner.pass .budget-title { color: var(--good); }
.budget-banner.fail .budget-title { color: var(--bad); }

.budget-checks {
  display: flex;
  flex-wrap: wrap;
  gap: 8px 14px;
  font-size: 12.5px;
  color: var(--ink);
}

.budget-chip {
  display: inline-flex;
  align-items: center;
  gap: 5px;
}

/* Unified Comparison Strip */
.metric-strip {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(270px, 1fr));
  gap: 1px;
  background: var(--border);
  border: 1px solid var(--border);
  border-radius: var(--radius-lg);
  overflow: hidden;
  box-shadow: var(--shadow-sm);
  margin-bottom: 22px;
}

.metric-cell {
  background: var(--surface);
  padding: 20px 22px;
  display: flex;
  flex-direction: column;
  gap: 12px;
}

.metric-head {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 10px;
  min-height: 38px;
}

.metric-name {
  font-size: 13.5px;
  font-weight: 600;
  line-height: 1.35;
  color: var(--ink-muted);
}

.delta-badge {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 3px 9px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 700;
  white-space: nowrap;
}

.delta-badge.good {
  background: var(--good-bg);
  color: var(--good);
  border: 1px solid var(--good-border);
}

.delta-badge.bad {
  background: var(--bad-bg);
  color: var(--bad);
  border: 1px solid var(--bad-border);
}

.delta-badge.neutral {
  background: var(--surface-subtle);
  color: var(--ink-subtle);
  border: 1px solid var(--border);
}

.metric-values {
  display: flex;
  align-items: baseline;
  gap: 10px;
  flex-wrap: wrap;
}

.val-old {
  font-size: 22px;
  font-weight: 500;
  color: var(--ink-faint);
  text-decoration: line-through;
  text-decoration-thickness: 1.75px;
  letter-spacing: -0.02em;
}

.val-arrow {
  color: var(--ink-faint);
  display: inline-flex;
  align-items: center;
}

.val-new {
  font-size: 30px;
  font-weight: 700;
  color: var(--ink);
  letter-spacing: -0.03em;
  line-height: 1.1;
}

.prop-bars {
  display: flex;
  flex-direction: column;
  gap: 5px;
}

.prop-row {
  display: grid;
  grid-template-columns: 50px 1fr;
  align-items: center;
  gap: 8px;
}

.prop-lbl {
  font-size: 11px;
  font-weight: 600;
  color: var(--ink-subtle);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.prop-track {
  height: 6px;
  border-radius: 999px;
  background: var(--surface-subtle);
  overflow: hidden;
}

.prop-fill {
  height: 100%;
  border-radius: 999px;
  transition: width 0.25s ease;
}

.prop-fill.before { background: var(--bar-before); }
.prop-fill.after-good { background: var(--good-ring); }
.prop-fill.after-bad { background: var(--bad); }
.prop-fill.after-neutral { background: var(--accent); }

.metric-caption {
  font-size: 12px;
  color: var(--ink-subtle);
  margin-top: auto;
}

/* Panels */
.panel {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: var(--radius-lg);
  box-shadow: var(--shadow-sm);
  margin-bottom: 22px;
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

.panel-title {
  margin: 0;
  font-size: 15px;
  font-weight: 700;
  letter-spacing: -0.015em;
}

.panel-sub {
  font-size: 12px;
  color: var(--ink-subtle);
  margin-top: 2px;
}

.tip-trigger {
  display: inline-flex;
  align-items: center;
  gap: 3px;
  border-bottom: 1px dotted var(--ink-faint);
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
  box-shadow: var(--shadow-modal);
  pointer-events: none;
  opacity: 0;
  transform: translateY(3px);
  transition: opacity 0.12s ease, transform 0.12s ease;
}

.tip-popover.visible {
  opacity: 1;
  transform: translateY(0);
}

.panel-legend-group {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px 16px;
}

.panel-legend {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  font-size: 12px;
  color: var(--ink-muted);
}

.legend-dot {
  width: 9px;
  height: 9px;
  border-radius: 999px;
  background: var(--good-ring);
  flex-shrink: 0;
}

.legend-dot.ttid { background: var(--ttid-ring); }

/* Filmstrip Timeline */
.strip-list {
  display: flex;
  flex-direction: column;
}

.strip-row {
  display: grid;
  grid-template-columns: 192px 1fr;
  gap: 18px;
  align-items: center;
  padding: 18px 20px;
}

.strip-row + .strip-row {
  border-top: 1px solid var(--border);
}

.strip-meta {
  display: flex;
  flex-direction: column;
  gap: 4px;
  min-width: 0;
}

.strip-side {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  font-size: 12.5px;
  font-weight: 700;
  color: var(--ink);
}

.side-dot {
  width: 8px;
  height: 8px;
  border-radius: 999px;
  flex-shrink: 0;
}

.side-dot.before { background: var(--ink-faint); }
.side-dot.after { background: var(--accent); }

.strip-side-label {
  font-weight: 500;
  color: var(--ink-muted);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.strip-metric {
  font-size: 20px;
  font-weight: 700;
  color: var(--ink);
  letter-spacing: -0.02em;
  line-height: 1.2;
}

.strip-ttid {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  font-size: 12px;
  font-weight: 600;
  color: var(--ttid);
}

.strip-ttid-dot {
  width: 6px;
  height: 6px;
  border-radius: 999px;
  background: var(--ttid-ring);
  flex-shrink: 0;
}

.strip-sub {
  font-size: 12px;
  color: var(--ink-subtle);
}

.strip-select-wrap {
  position: relative;
  margin-top: 6px;
  max-width: 176px;
}

.strip-select {
  appearance: none;
  width: 100%;
  font-size: 11.5px;
  font-weight: 500;
  padding: 5px 26px 5px 9px;
  border-radius: var(--radius-sm);
  border: 1px solid var(--border-strong);
  background: var(--surface-subtle);
  color: var(--ink);
  cursor: pointer;
}

.strip-select:hover { border-color: var(--ink-subtle); }

.strip-select-chevron {
  position: absolute;
  right: 8px;
  top: 50%;
  transform: translateY(-50%);
  pointer-events: none;
  color: var(--ink-subtle);
}

.strip-frames {
  display: flex;
  gap: 10px;
  overflow-x: auto;
  padding: 4px 2px 6px;
}

.frame-col {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 7px;
  flex-shrink: 0;
  width: var(--frame-w, 118px);
}

.frame-box {
  position: relative;
  width: 100%;
  border-radius: 12px;
  overflow: hidden;
  border: 1.5px solid var(--border-strong);
  background: var(--surface-subtle);
  cursor: pointer;
  padding: 0;
  display: block;
  box-shadow: var(--shadow-frame);
  transition: transform 0.16s ease, box-shadow 0.16s ease, border-color 0.16s ease;
}

.frame-box:hover {
  transform: translateY(-2px);
  box-shadow: 0 6px 20px -8px rgba(15, 23, 42, 0.25);
}

.frame-box.ttid {
  border: 2.5px solid var(--ttid-ring);
}

.frame-box.settled {
  border: 2.5px solid var(--good-ring);
}

.frame-box.ttid.settled {
  border: 2.5px solid var(--good-ring);
  box-shadow: 0 0 0 2px var(--ttid-ring), var(--shadow-frame);
}

.frame-tags {
  position: absolute;
  top: 6px;
  right: 6px;
  display: inline-flex;
  gap: 4px;
  z-index: 2;
}

.frame-tag {
  color: #ffffff;
  font-family: var(--mono);
  font-size: 9.5px;
  font-weight: 700;
  letter-spacing: 0.03em;
  padding: 2px 5px;
  border-radius: 5px;
  line-height: 1.2;
  box-shadow: 0 1px 4px rgba(0, 0, 0, 0.28);
}

.frame-tag.ttid { background: var(--ttid-badge); }
.frame-tag.ttfd { background: var(--good-badge); }

.frame-box img {
  display: block;
  width: 100%;
  height: auto;
}

.frame-empty {
  width: 100%;
  aspect-ratio: 9 / 19;
  display: flex;
  align-items: center;
  justify-content: center;
  color: var(--ink-faint);
  font-size: 12px;
}

.frame-time {
  font-size: 11.5px;
  font-weight: 600;
  color: var(--ink-subtle);
  padding: 1px 7px;
  border-radius: 999px;
}

.frame-time.ttid {
  color: var(--ttid);
  background: var(--ttid-bg);
}

.frame-time.settled {
  color: var(--good);
  background: var(--good-bg);
}

/* Table */
.table-wrap { overflow-x: auto; }

table.cmp-table {
  width: 100%;
  border-collapse: collapse;
  font-size: 13.5px;
}

.cmp-table th, .cmp-table td {
  padding: 11px 16px;
  border-bottom: 1px solid var(--border);
  text-align: right;
  white-space: nowrap;
}

.cmp-table tbody tr:last-child td { border-bottom: none; }

.cmp-table th {
  background: var(--surface-subtle);
  color: var(--ink-muted);
  font-weight: 600;
  font-size: 12px;
  letter-spacing: 0.01em;
}

.cmp-table th:first-child,
.cmp-table td:first-child {
  text-align: left;
  font-weight: 600;
  color: var(--ink);
}

.cmp-table tbody tr {
  transition: background 0.12s ease;
}

.cmp-table tbody tr:hover { background: var(--surface-hover); }

.cell-pill {
  display: inline-flex;
  align-items: center;
  padding: 2px 8px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 700;
}

.cell-pill.good { background: var(--good-bg); color: var(--good); }
.cell-pill.bad { background: var(--bad-bg); color: var(--bad); }
.cell-pill.neutral { background: var(--surface-subtle); color: var(--ink-muted); }

/* Footnote */
.footnote {
  display: flex;
  align-items: flex-start;
  gap: 8px;
  font-size: 12.5px;
  color: var(--ink-subtle);
  line-height: 1.6;
  margin: 0;
  max-width: 78ch;
}

.footnote .icon { margin-top: 2px; color: var(--ink-faint); }

/* Lightbox Modal */
.modal-backdrop {
  position: fixed;
  inset: 0;
  background: rgba(11, 12, 16, 0.72);
  backdrop-filter: blur(4px);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 999;
  padding: 20px;
}

.modal-card {
  background: var(--surface);
  border: 1px solid var(--border-strong);
  border-radius: var(--radius-lg);
  padding: 18px 20px 20px;
  max-width: 820px;
  width: 100%;
  max-height: 92vh;
  overflow: auto;
  box-shadow: var(--shadow-modal);
}

.modal-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
  margin-bottom: 16px;
}

.modal-nav {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}

.modal-title {
  font-size: 15px;
  font-weight: 700;
}

.modal-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 18px;
}

.modal-pane {
  text-align: center;
}

.modal-pane h4 {
  margin: 0 0 10px;
  font-size: 13px;
  font-weight: 600;
  color: var(--ink-muted);
}

.modal-pane img {
  max-width: 100%;
  max-height: 66vh;
  border-radius: 12px;
  border: 1.5px solid var(--border-strong);
  box-shadow: var(--shadow-frame);
}

.modal-pane img.ttid {
  border: 3px solid var(--ttid-ring);
}

.modal-pane img.settled {
  border: 3px solid var(--good-ring);
}

.modal-pane img.ttid.settled {
  border: 3px solid var(--good-ring);
  box-shadow: 0 0 0 2px var(--ttid-ring), var(--shadow-frame);
}

.modal-chip {
  display: inline-flex;
  align-items: center;
  margin-left: 6px;
  padding: 1px 6px;
  border-radius: 5px;
  font-family: var(--mono);
  font-size: 10.5px;
  font-weight: 700;
  vertical-align: middle;
}

.modal-chip.ttid { background: var(--ttid-bg); color: var(--ttid); }
.modal-chip.ttfd { background: var(--good-bg); color: var(--good); }

@media (max-width: 820px) {
  .page { padding: 18px 14px 44px; }
  .title { font-size: 19px; }
  .metric-head { min-height: 0; }
  .strip-row {
    grid-template-columns: 1fr;
    gap: 12px;
    padding: 14px 16px;
  }
  .strip-select-wrap { max-width: 100%; }
  .modal-grid { grid-template-columns: 1fr; }
}

@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after { transition: none !important; }
}

@media print {
  body { background: #ffffff; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  .top-actions, .strip-select-wrap { display: none !important; }
  .page { padding: 8px; max-width: none; }
  .panel, .metric-strip, .budget-banner { box-shadow: none; }
}
''';

  static const String _script = r'''
(function () {
  const dataEl = document.getElementById('cst-compare-data');
  const root = document.getElementById('app');
  if (!dataEl || !root) return;

  const payload = JSON.parse(dataEl.textContent || '{}');
  const cmp = payload.comparison || {};
  const before = cmp.before || {};
  const after = cmp.after || {};
  const beforeRuns = Array.isArray(before.runs) ? before.runs : [];
  const afterRuns = Array.isArray(after.runs) ? after.runs : [];
  const metrics = cmp.metrics || {};
  const budget = payload.budgetResult || null;
  const lang = payload.lang === 'tr' ? 'tr' : 'en';

  const ICON = {
    pulse: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg>',
    download: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>',
    printer: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 6 2 18 2 18 9"/><path d="M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"/><rect x="6" y="14" width="12" height="8"/></svg>',
    moon: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
    sun: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="5"/><line x1="12" y1="1" x2="12" y2="3"/><line x1="12" y1="21" x2="12" y2="23"/><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/><line x1="1" y1="12" x2="3" y2="12"/><line x1="21" y1="12" x2="23" y2="12"/><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/></svg>',
    arrowRight: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="5" y1="12" x2="19" y2="12"/><polyline points="12 5 19 12 12 19"/></svg>',
    trendDown: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="23 18 13.5 8.5 8.5 13.5 1 6"/><polyline points="17 18 23 18 23 12"/></svg>',
    trendUp: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="23 6 13.5 15.5 8.5 10.5 1 18"/><polyline points="17 6 23 6 23 12"/></svg>',
    device: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="2" width="14" height="20" rx="2"/><line x1="12" y1="18" x2="12.01" y2="18"/></svg>',
    layers: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 17 12 22 22 17"/><polyline points="2 12 12 17 22 12"/></svg>',
    check: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>',
    x: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>',
    chevronDown: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 12 15 18 9"/></svg>',
    chevronLeft: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="15 18 9 12 15 6"/></svg>',
    chevronRight: '<svg class="icon icon-sm" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="9 18 15 12 9 6"/></svg>',
    info: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>'
  };

  const I18N = {
    en: {
      unitSec: 's',
      unitMs: 'ms',
      beforeTag: 'BEFORE',
      afterTag: 'AFTER',
      ttfdTitle: 'TTFD: first usable screen',
      ttidTitle: 'TTID: first frame',
      preMainTitle: 'Pre-main: OS process → main()',
      faster: function (p) { return p.toFixed(1) + '% faster'; },
      slower: function (p) { return p.toFixed(1) + '% slower'; },
      unchanged: 'No significant change',
      pctFmt: function (p) { return p.toFixed(1) + '%'; },
      srcScreenRecord: 'Screen recording · launch to first settled screen (median)',
      srcTracerTtfd: 'ColdStartTracer · process start to full display frame (median)',
      srcOsFullyDrawn: "Android 'reportFullyDrawn()' (median)",
      srcAmStart: "Android 'am start -W' TotalTime (median)",
      srcTracerTtid: 'ColdStartTracer · first rasterized frame (median)',
      srcPreMain: 'OS process creation to main() (median)',
      notRecorded: 'Not recorded',
      runLabel: function (idx, isRep) {
        return 'run #' + idx + (isRep ? ' · closest to median' : '');
      },
      warmupLabel: function (idx) { return 'warmup #' + idx; },
      filmstripTitle: 'Launch Filmstrip',
      filmstripLegendTtid: 'Blue frame: first frame (TTID)',
      filmstripLegendTtfd: 'Green frame: settled screen (TTFD)',
      tableTitle: 'Percentile Summary',
      tableSubtitle: 'Median (P50) = typical launch · P90 = slow launch (90% of runs finish faster)',
      tipP50: 'Median (P50): Typical launch speed — half of runs are faster, half are slower.',
      tipP90: 'P90 (90th percentile): Slow-case launch — 90% of runs finish faster than this value.',
      tipImpP50: 'Speedup on typical (median / P50) launches.',
      tipImpP90: 'Speedup on slow-case (P90) launches.',
      colMetric: 'Metric',
      colBeforeP50: 'Before median',
      colAfterP50: 'After median',
      colImp: 'Improvement',
      colBeforeP90: 'Before P90',
      colAfterP90: 'After P90',
      colImpP90: 'Improvement (P90)',
      rowTtfd: 'TTFD',
      rowTtidAm: 'TTID (am TotalTime)',
      rowTtidTracer: 'TTID',
      rowPreMain: 'Pre-main',
      schedSequential: 'Sequential (Before → After)',
      schedAbba: 'Alternating (ABBA) A/B',
      schedOffline: 'Offline comparison',
      runsCount: function (a, b) { return a + '/' + b + ' runs'; },
      emulator: 'emulator',
      buildSuffix: 'build',
      downloadJson: 'JSON',
      printPdf: 'Print',
      darkTheme: 'Dark',
      lightTheme: 'Light',
      close: 'Close',
      prev: 'Prev',
      next: 'Next',
      frameAt: function (t) { return 'Frame at ' + t; },
      budgetPass: 'CI Budget (After): PASSED',
      budgetFail: 'CI Budget (After): FAILED',
      footnoteFilmstrip: 'Frames show what appears on screen at each offset after launch; the blue frame marks the first drawn frame (TTID) and the green frame marks when the first usable screen settled (TTFD).',
      footnoteSameMethod: 'Both builds were measured using the exact same method.',
      footnoteNoCode: 'Both builds were measured without adding code to either app.',
      footnoteEmulator: 'Absolute timings on an emulator differ from physical devices; focus on the relative improvement percentage.'
    },
    tr: {
      unitSec: 'sn',
      unitMs: 'ms',
      beforeTag: 'ÖNCE',
      afterTag: 'SONRA',
      ttfdTitle: 'TTFD: kullanılabilir ilk ekran',
      ttidTitle: 'TTID: ilk kare',
      preMainTitle: 'Pre-main: süreç başlangıcı → main()',
      faster: function (p) { return '%' + p.toFixed(1) + ' daha hızlı'; },
      slower: function (p) { return '%' + p.toFixed(1) + ' daha yavaş'; },
      unchanged: 'Anlamlı fark yok',
      pctFmt: function (p) { return '%' + p.toFixed(1); },
      srcScreenRecord: 'Ekran kaydı · pencere açılışından oturan ilk ekrana (medyan)',
      srcTracerTtfd: 'ColdStartTracer · süreç başlangıcından ilk dolu kareye (medyan)',
      srcOsFullyDrawn: "Android 'reportFullyDrawn()' (medyan)",
      srcAmStart: "Android 'am start -W' TotalTime (medyan)",
      srcTracerTtid: 'ColdStartTracer · ilk rasterize kare (medyan)',
      srcPreMain: 'OS süreç oluşturma → main() (medyan)',
      notRecorded: 'Ölçülmedi',
      runLabel: function (idx, isRep) {
        return 'ölçüm #' + idx + (isRep ? ' · medyana en yakın' : '');
      },
      warmupLabel: function (idx) { return 'ısınma #' + idx; },
      filmstripTitle: 'Açılış Zaman Şeridi',
      filmstripLegendTtid: 'Mavi çerçeve: ilk kare (TTID)',
      filmstripLegendTtfd: 'Yeşil çerçeve: oturan ilk ekran (TTFD)',
      tableTitle: 'Medyan ve P90 Özeti',
      tableSubtitle: 'Medyan (P50) = normal açılış · P90 = yavaş açılış (ölçümlerin %90’ı bundan hızlıdır)',
      tipP50: 'Medyan (P50): Normal açılış hızı — ölçümlerin yarısı bundan hızlı, yarısı yavaştır.',
      tipP90: 'P90 (90. yüzdelik): Yavaş/kötü açılış sınırı — ölçümlerin %90’ı bundan hızlı biter.',
      tipImpP50: 'Normal açılışlardaki (medyan / P50) hızlanma oranı.',
      tipImpP90: 'Yavaş açılışlardaki (P90) hızlanma oranı.',
      colMetric: 'Metrik',
      colBeforeP50: 'Önce medyan',
      colAfterP50: 'Sonra medyan',
      colImp: 'İyileşme',
      colBeforeP90: 'Önce P90',
      colAfterP90: 'Sonra P90',
      colImpP90: 'İyileşme (P90)',
      rowTtfd: 'TTFD',
      rowTtidAm: 'TTID (am TotalTime)',
      rowTtidTracer: 'TTID',
      rowPreMain: 'Pre-main',
      schedSequential: 'Sıralı (Önce → Sonra)',
      schedAbba: 'Dönüşümlü (ABBA) A/B',
      schedOffline: 'Çevrimdışı karşılaştırma',
      runsCount: function (a, b) { return a + '/' + b + ' ölçüm'; },
      emulator: 'emülatörü',
      buildSuffix: 'build',
      downloadJson: 'JSON',
      printPdf: 'Yazdır',
      darkTheme: 'Koyu',
      lightTheme: 'Açık',
      close: 'Kapat',
      prev: 'Önceki',
      next: 'Sonraki',
      frameAt: function (t) { return t + ' anındaki kare'; },
      budgetPass: 'CI Bütçe (Sonra): GEÇTİ',
      budgetFail: 'CI Bütçe (Sonra): KALDI',
      footnoteFilmstrip: 'Kareler, açılış başladıktan sonraki saniyelerde ekranın ne gösterdiğini gösterir; mavi çerçeve ilk kareyi (TTID), yeşil çerçeve ilk ekranın oturduğu anı (TTFD) işaretler.',
      footnoteSameMethod: 'İki sürüm de aynı yöntemle ölçüldü.',
      footnoteNoCode: 'İki uygulama da uygulamaya kod eklemeden, aynı yöntemle ölçüldü.',
      footnoteEmulator: 'Emülatörde mutlak süreler gerçek cihazdan farklıdır; karşılaştırma için iyileşme yüzdesi esas alınmalıdır.'
    }
  };
  const T = I18N[lang];

  const state = {
    beforeIdx: pickDefaultIdx(before, beforeRuns),
    afterIdx: pickDefaultIdx(after, afterRuns),
    modalOffsetMs: null,
    theme: initTheme()
  };

  function initTheme() {
    const preset = document.documentElement.dataset.theme;
    if (preset === 'dark' || preset === 'light') {
      return preset;
    }
    try {
      const saved = localStorage.getItem('cst_cmp_theme');
      if (saved === 'dark' || saved === 'light') {
        document.documentElement.dataset.theme = saved;
        return saved;
      }
    } catch (_) {}
    document.documentElement.dataset.theme = 'light';
    return 'light';
  }

  function toggleTheme() {
    state.theme = state.theme === 'dark' ? 'light' : 'dark';
    document.documentElement.dataset.theme = state.theme;
    try { localStorage.setItem('cst_cmp_theme', state.theme); } catch (_) {}
    render();
  }

  function pickDefaultIdx(bench, runList) {
    const rep = bench.summary && typeof bench.summary.representativeRunIndex === 'number'
      ? bench.summary.representativeRunIndex
      : 0;
    return runList.length > 0 ? Math.min(rep, runList.length - 1) : -1;
  }

  function esc(v) {
    return String(v == null ? '' : v)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function fmtHeroValue(ms, useSec) {
    if (typeof ms !== 'number' || !Number.isFinite(ms)) return '—';
    if (useSec) return (ms / 1000).toFixed(2) + ' ' + T.unitSec;
    return Math.round(ms) + ' ' + T.unitMs;
  }

  function fmtTableMs(ms) {
    if (typeof ms !== 'number' || !Number.isFinite(ms)) return '—';
    return Math.round(ms) + ' ms';
  }

  function fmtOffsetLabel(ms) {
    const sec = ms / 1000;
    const str = Math.abs(sec - Math.round(sec)) < 0.001
      ? String(Math.round(sec))
      : sec.toFixed(1);
    return str + ' ' + T.unitSec;
  }

  function runTtfdMs(bench, run) {
    if (!run) return null;
    const r = run.report;
    if (bench.mode === 'full' && r) {
      if (typeof r.ttfdFromProcessStartMs === 'number') return r.ttfdFromProcessStartMs;
      if (typeof r.ttfdMs === 'number') return r.ttfdMs;
    }
    if (typeof run.visualTtfdMs === 'number') return run.visualTtfdMs;
    if (typeof run.osFullyDrawnMs === 'number') return run.osFullyDrawnMs;
    return null;
  }

  function runTtidMs(bench, run) {
    if (!run) return null;
    const r = run.report;
    if (bench.mode === 'full' && r) {
      if (typeof r.ttidFromProcessStartMs === 'number') return r.ttidFromProcessStartMs;
      if (typeof r.ttidMs === 'number') return r.ttidMs;
    }
    if (typeof run.osTotalTimeMs === 'number') return run.osTotalTimeMs;
    if (typeof run.osDisplayedMs === 'number') return run.osDisplayedMs;
    return null;
  }

  function sourceCaption(row) {
    if (!row) return '';
    if (row.key === 'preMain') return T.srcPreMain;
    switch (row.source) {
      case 'screenRecording': return T.srcScreenRecord;
      case 'tracer': return row.key === 'ttfd' ? T.srcTracerTtfd : T.srcTracerTtid;
      case 'osFullyDrawn': return T.srcOsFullyDrawn;
      case 'amStartTotalTime': return T.srcAmStart;
      default: return T.notRecorded;
    }
  }

  function renderHeader() {
    const env = after.environment || before.environment || {};
    const chips = [];
    const devBase = [env.deviceManufacturer, env.deviceModel].filter(Boolean).join(' ').trim() || env.deviceId || '';
    if (devBase) {
      const emuText = env.isEmulator ? (' ' + T.emulator) : '';
      const osText = env.apiLevel
        ? ' · Android ' + (env.osVersion ? env.osVersion + ' (API ' + env.apiLevel + ')' : env.apiLevel)
        : (env.osVersion ? ' · Android ' + env.osVersion : '');
      chips.push(ICON.device + '<span>' + esc(devBase + emuText + osText) + '</span>');
    }
    if (env.buildMode && env.buildMode !== 'unknown') {
      chips.push(ICON.layers + '<span>' + esc(env.buildMode + ' ' + T.buildSuffix) + '</span>');
    }
    const bCount = (before.summary && before.summary.measuredRuns) || beforeRuns.filter(function (r) { return !r.isWarmup; }).length;
    const aCount = (after.summary && after.summary.measuredRuns) || afterRuns.filter(function (r) { return !r.isWarmup; }).length;
    chips.push('<span class="num">' + esc(T.runsCount(bCount, aCount)) + '</span>');
    const schedLabel = cmp.schedule === 'abba'
      ? T.schedAbba
      : (cmp.schedule === 'offline' ? T.schedOffline : T.schedSequential);
    chips.push('<span>' + esc(schedLabel) + '</span>');
    if (cmp.subtitle) chips.push('<span>' + esc(cmp.subtitle) + '</span>');

    let html = '<header class="top-bar"><div class="title-block">';
    html += '<div class="title-row"><span class="brand-mark" aria-hidden="true">' + ICON.pulse + '</span>';
    html += '<h1 class="title">' + esc(payload.title || 'Cold Start Comparison') + '</h1></div>';
    html += '<div class="meta-row">' + chips.map(function (c) { return '<span class="meta-chip">' + c + '</span>'; }).join('') + '</div>';
    html += '</div><div class="top-actions">';
    html += '<button type="button" class="btn" id="btn-json">' + ICON.download + '<span>' + esc(T.downloadJson) + '</span></button>';
    html += '<button type="button" class="btn" id="btn-print">' + ICON.printer + '<span>' + esc(T.printPdf) + '</span></button>';
    html += '<button type="button" class="btn" id="btn-theme" aria-label="Toggle theme">' +
      (state.theme === 'dark' ? ICON.sun : ICON.moon) +
      '<span>' + esc(state.theme === 'dark' ? T.lightTheme : T.darkTheme) + '</span></button>';
    html += '</div></header>';
    return html;
  }

  function renderBudget() {
    if (!budget || !Array.isArray(budget.checks) || budget.checks.length === 0) return '';
    const cls = budget.passed ? 'pass' : 'fail';
    let html = '<div class="budget-banner ' + cls + '"><span class="budget-title">' +
      (budget.passed ? ICON.check : ICON.x) + esc(budget.passed ? T.budgetPass : T.budgetFail) + '</span>';
    html += '<div class="budget-checks mono">';
    for (const c of budget.checks) {
      const val = c.isMissing ? '—' : (Math.round(c.actualMs) + ' ms');
      html += '<span class="budget-chip">' + (c.passed ? ICON.check : ICON.x) +
        esc(c.label) + ': ' + val + ' / ' + Math.round(c.budgetMs) + ' ms</span>';
    }
    html += '</div></div>';
    return html;
  }

  function renderMetricCell(titleText, row) {
    const bVal = row && row.before ? row.before.p50 : null;
    const aVal = row && row.after ? row.after.p50 : null;
    const maxVal = Math.max(bVal || 0, aVal || 0);
    const useSec = maxVal >= 1000;
    const imp = row && typeof row.p50ImprovementPercent === 'number' ? row.p50ImprovementPercent : null;

    let deltaText = T.notRecorded;
    let deltaCls = 'neutral';
    let deltaIcon = '';
    if (imp != null) {
      if (imp > 0.5) {
        deltaText = T.faster(imp);
        deltaCls = 'good';
        deltaIcon = ICON.trendDown;
      } else if (imp < -0.5) {
        deltaText = T.slower(Math.abs(imp));
        deltaCls = 'bad';
        deltaIcon = ICON.trendUp;
      } else {
        deltaText = T.unchanged;
        deltaCls = 'neutral';
      }
    }

    let html = '<div class="metric-cell">';
    html += '<div class="metric-head"><span class="metric-name">' + esc(titleText) + '</span>';
    html += '<span class="delta-badge ' + deltaCls + ' num">' + deltaIcon + esc(deltaText) + '</span></div>';

    html += '<div class="metric-values num">';
    if (bVal != null || aVal != null) {
      html += '<span class="val-old">' + esc(fmtHeroValue(bVal, useSec)) + '</span>';
      html += '<span class="val-arrow" aria-hidden="true">' + ICON.arrowRight + '</span>';
      html += '<span class="val-new">' + esc(fmtHeroValue(aVal, useSec)) + '</span>';
    } else {
      html += '<span class="val-new">' + esc(T.notRecorded) + '</span>';
    }
    html += '</div>';

    if (bVal != null && aVal != null && maxVal > 0) {
      const bPct = Math.max(4, (bVal / maxVal) * 100);
      const aPct = Math.max(4, (aVal / maxVal) * 100);
      const aFillCls = deltaCls === 'good' ? 'after-good' : (deltaCls === 'bad' ? 'after-bad' : 'after-neutral');
      html += '<div class="prop-bars">';
      html += '<div class="prop-row"><span class="prop-lbl">' + esc(T.beforeTag) + '</span><div class="prop-track"><div class="prop-fill before" style="width:' + bPct.toFixed(1) + '%"></div></div></div>';
      html += '<div class="prop-row"><span class="prop-lbl">' + esc(T.afterTag) + '</span><div class="prop-track"><div class="prop-fill ' + aFillCls + '" style="width:' + aPct.toFixed(1) + '%"></div></div></div>';
      html += '</div>';
    }

    html += '<div class="metric-caption">' + esc(sourceCaption(row)) + '</div>';
    html += '</div>';
    return html;
  }

  function renderHeroStrip() {
    let html = '<section class="metric-strip">';
    html += renderMetricCell(T.ttfdTitle, metrics.ttfd);
    html += renderMetricCell(T.ttidTitle, metrics.ttid);
    if (metrics.preMain) {
      html += renderMetricCell(T.preMainTitle, metrics.preMain);
    }
    html += '</section>';
    return html;
  }

  function collectAlignedOffsets(bRun, aRun) {
    const bFrames = (bRun && Array.isArray(bRun.filmstrip)) ? bRun.filmstrip : [];
    const aFrames = (aRun && Array.isArray(aRun.filmstrip)) ? aRun.filmstrip : [];
    if (bFrames.length === 0 && aFrames.length === 0) return [];

    const offsetSet = new Set();
    bFrames.forEach(function (f) { offsetSet.add(Math.round(f.offsetMs)); });
    aFrames.forEach(function (f) { offsetSet.add(Math.round(f.offsetMs)); });
    const sorted = Array.from(offsetSet).sort(function (x, y) { return x - y; });

    const bTtfd = runTtfdMs(before, bRun);
    const aTtfd = runTtfdMs(after, aRun);
    const intervalMs = Math.round((cmp.frameIntervalSeconds || 0.5) * 1000);
    const maxTtfd = Math.max(bTtfd || 0, aTtfd || 0);
    if (maxTtfd > 0) {
      const cutoff = Math.ceil(maxTtfd / intervalMs) * intervalMs + intervalMs;
      const trimmed = sorted.filter(function (ms) { return ms <= cutoff; });
      if (trimmed.length >= 2) return trimmed;
    }
    return sorted;
  }

  function findFrameForOffset(run, targetMs, ttfdMs) {
    const list = (run && Array.isArray(run.filmstrip)) ? run.filmstrip : [];
    if (list.length === 0) return null;
    let best = null;
    let bestDist = Infinity;
    for (const f of list) {
      const dist = Math.abs(f.offsetMs - targetMs);
      if (dist < bestDist && dist <= 120) {
        bestDist = dist;
        best = f;
      }
    }
    if (best) return best;
    const last = list[list.length - 1];
    if (last && targetMs > last.offsetMs && (ttfdMs == null || last.offsetMs >= ttfdMs - 25)) {
      return last;
    }
    return null;
  }

  function findTtidOffset(offsets, ttidMs) {
    if (typeof ttidMs !== 'number' || !Number.isFinite(ttidMs) || !offsets.length) return null;
    for (const ms of offsets) {
      if (ms > 0 && ms >= (ttidMs - 50)) return ms;
    }
    return null;
  }

  function renderStripRow(side, bench, runList, selectedIdx, labelText, offsets) {
    const run = runList[selectedIdx];
    const isBefore = side === 'before';
    const tag = isBefore ? T.beforeTag : T.afterTag;
    const repIdx = bench.summary && typeof bench.summary.representativeRunIndex === 'number'
      ? bench.summary.representativeRunIndex
      : -1;
    const ttfd = runTtfdMs(bench, run);
    const ttid = runTtidMs(bench, run);
    const ttidOffset = findTtidOffset(offsets, ttid);
    const primaryVal = ttfd != null ? ttfd : ttid;
    const primaryPrefix = ttfd != null ? 'TTFD ' : 'TTID ';
    const useSec = (primaryVal || 0) >= 1000;

    let subText = '';
    if (run) {
      subText = run.isWarmup
        ? T.warmupLabel(run.index)
        : T.runLabel(run.index, selectedIdx === repIdx && runList.length > 1);
    }

    const frameWidth = offsets.length > 9 ? 104 : (offsets.length > 6 ? 120 : 138);

    let html = '<div class="strip-row">';
    html += '<div class="strip-meta">';
    html += '<div class="strip-side"><span class="side-dot ' + side + '"></span>' + esc(tag) +
      ' <span class="strip-side-label">· ' + esc(labelText) + '</span></div>';
    html += '<div class="strip-metric num">' + esc(primaryPrefix + fmtHeroValue(primaryVal, useSec)) + '</div>';
    if (ttfd != null && ttid != null) {
      html += '<div class="strip-ttid num"><span class="strip-ttid-dot"></span>TTID ' + esc(fmtHeroValue(ttid, ttid >= 1000)) + '</div>';
    }
    html += '<div class="strip-sub">' + esc(subText) + '</div>';
    if (runList.length > 1) {
      html += '<div class="strip-select-wrap"><select class="strip-select mono" data-side-select="' + side + '" aria-label="' + esc(tag + ' run') + '">';
      runList.forEach(function (r, idx) {
        const v = runTtfdMs(bench, r) ?? runTtidMs(bench, r);
        const lbl = (r.isWarmup ? T.warmupLabel(r.index) : ('#' + r.index)) +
          (idx === repIdx ? ' (P50)' : '') +
          (typeof v === 'number' ? ' · ' + fmtHeroValue(v, v >= 1000) : '');
        html += '<option value="' + idx + '"' + (idx === selectedIdx ? ' selected' : '') + '>' + esc(lbl) + '</option>';
      });
      html += '</select><span class="strip-select-chevron" aria-hidden="true">' + ICON.chevronDown + '</span></div>';
    }
    html += '</div>';

    let markedFirstSettled = false;
    html += '<div class="strip-frames" style="--frame-w:' + frameWidth + 'px">';
    for (const offsetMs of offsets) {
      const frame = findFrameForOffset(run, offsetMs, ttfd);
      const isTtidFrame = ttidOffset != null && offsetMs === ttidOffset;
      const isSettled = ttfd != null && offsetMs >= (ttfd - 25);
      const isFirstSettled = isSettled && !markedFirstSettled;
      if (isFirstSettled) markedFirstSettled = true;

      const boxCls = ['frame-box', isTtidFrame ? 'ttid' : '', isSettled ? 'settled' : ''].filter(Boolean).join(' ');
      const timeCls = ['frame-time', 'num', isSettled ? 'settled' : (isTtidFrame ? 'ttid' : '')].filter(Boolean).join(' ');

      html += '<div class="frame-col">';
      if (frame) {
        html += '<button type="button" class="' + boxCls + '" data-open-offset="' + offsetMs + '" aria-label="' + esc(tag + ' ' + fmtOffsetLabel(offsetMs)) + '">';
        html += '<img src="data:image/jpeg;base64,' + frame.jpegBase64 + '" alt="' + esc(fmtOffsetLabel(offsetMs)) + '" loading="lazy">';
        if (isTtidFrame || isFirstSettled) {
          html += '<span class="frame-tags">';
          if (isTtidFrame) html += '<span class="frame-tag ttid">TTID</span>';
          if (isFirstSettled) html += '<span class="frame-tag ttfd">TTFD</span>';
          html += '</span>';
        }
        html += '</button>';
      } else {
        html += '<div class="frame-box"><div class="frame-empty">—</div></div>';
      }
      html += '<span class="' + timeCls + '">' + esc(fmtOffsetLabel(offsetMs)) + '</span>';
      html += '</div>';
    }
    html += '</div></div>';
    return html;
  }

  function renderFilmstrips() {
    const bRun = beforeRuns[state.beforeIdx];
    const aRun = afterRuns[state.afterIdx];
    const offsets = collectAlignedOffsets(bRun, aRun);
    if (offsets.length === 0) return '';

    const hasTtid = findTtidOffset(offsets, runTtidMs(before, bRun)) != null ||
      findTtidOffset(offsets, runTtidMs(after, aRun)) != null;
    const hasTtfd = runTtfdMs(before, bRun) != null || runTtfdMs(after, aRun) != null;

    let html = '<section class="panel"><div class="panel-head">';
    html += '<h2 class="panel-title">' + esc(T.filmstripTitle) + '</h2>';
    html += '<div class="panel-legend-group">';
    if (hasTtid) {
      html += '<span class="panel-legend"><span class="legend-dot ttid"></span>' + esc(T.filmstripLegendTtid) + '</span>';
    }
    if (hasTtfd) {
      html += '<span class="panel-legend"><span class="legend-dot"></span>' + esc(T.filmstripLegendTtfd) + '</span>';
    }
    html += '</div></div><div class="strip-list">';
    html += renderStripRow('before', before, beforeRuns, state.beforeIdx, cmp.beforeLabel || T.beforeTag, offsets);
    html += renderStripRow('after', after, afterRuns, state.afterIdx, cmp.afterLabel || T.afterTag, offsets);
    html += '</div></section>';
    return html;
  }

  function renderImpCell(pct) {
    if (typeof pct !== 'number' || !Number.isFinite(pct)) return '<td>—</td>';
    if (pct > 0.5) return '<td><span class="cell-pill good num">' + esc(T.pctFmt(pct)) + '</span></td>';
    if (pct < -0.5) return '<td><span class="cell-pill bad num">-' + esc(T.pctFmt(Math.abs(pct))) + '</span></td>';
    return '<td><span class="cell-pill neutral num">' + esc(T.pctFmt(pct)) + '</span></td>';
  }

  function renderTable() {
    const rows = [];
    if (metrics.ttfd && (metrics.ttfd.before || metrics.ttfd.after)) {
      rows.push({ label: T.rowTtfd, row: metrics.ttfd });
    }
    if (metrics.ttid && (metrics.ttid.before || metrics.ttid.after)) {
      const ttidLabel = metrics.ttid.source === 'amStartTotalTime' ? T.rowTtidAm : T.rowTtidTracer;
      rows.push({ label: ttidLabel, row: metrics.ttid });
    }
    if (metrics.preMain) {
      rows.push({ label: T.rowPreMain, row: metrics.preMain });
    }
    if (rows.length === 0) return '';

    let html = '<section class="panel"><div class="panel-head"><div><h2 class="panel-title">' + esc(T.tableTitle) + '</h2>';
    html += '<div class="panel-sub">' + esc(T.tableSubtitle) + '</div></div></div>';
    html += '<div class="table-wrap"><table class="cmp-table"><thead><tr>';
    html += '<th>' + esc(T.colMetric) + '</th>';
    html += '<th><span class="tip-trigger" tabindex="0" data-tip="' + esc(T.tipP50) + '">' + esc(T.colBeforeP50) + '</span></th>';
    html += '<th><span class="tip-trigger" tabindex="0" data-tip="' + esc(T.tipP50) + '">' + esc(T.colAfterP50) + '</span></th>';
    html += '<th><span class="tip-trigger" tabindex="0" data-tip="' + esc(T.tipImpP50) + '">' + esc(T.colImp) + '</span></th>';
    html += '<th><span class="tip-trigger" tabindex="0" data-tip="' + esc(T.tipP90) + '">' + esc(T.colBeforeP90) + '</span></th>';
    html += '<th><span class="tip-trigger" tabindex="0" data-tip="' + esc(T.tipP90) + '">' + esc(T.colAfterP90) + '</span></th>';
    html += '<th><span class="tip-trigger" tabindex="0" data-tip="' + esc(T.tipImpP90) + '">' + esc(T.colImpP90) + '</span></th>';
    html += '</tr></thead><tbody>';

    for (const item of rows) {
      const r = item.row;
      html += '<tr>';
      html += '<td>' + esc(item.label) + '</td>';
      html += '<td class="num">' + esc(fmtTableMs(r.before && r.before.p50)) + '</td>';
      html += '<td class="num"><strong>' + esc(fmtTableMs(r.after && r.after.p50)) + '</strong></td>';
      html += renderImpCell(r.p50ImprovementPercent);
      html += '<td class="num">' + esc(fmtTableMs(r.before && r.before.p90)) + '</td>';
      html += '<td class="num"><strong>' + esc(fmtTableMs(r.after && r.after.p90)) + '</strong></td>';
      html += renderImpCell(r.p90ImprovementPercent);
      html += '</tr>';
    }
    html += '</tbody></table></div></section>';
    return html;
  }

  function renderFootnote() {
    const notes = [];
    const bRun = beforeRuns[state.beforeIdx];
    const aRun = afterRuns[state.afterIdx];
    if (collectAlignedOffsets(bRun, aRun).length > 0) {
      notes.push(T.footnoteFilmstrip);
    }
    const zeroCode = before.mode === 'basic' && after.mode === 'basic';
    notes.push(zeroCode ? T.footnoteNoCode : T.footnoteSameMethod);
    const env = after.environment || before.environment || {};
    if (env.isEmulator) {
      notes.push(T.footnoteEmulator);
    }
    return '<p class="footnote">' + ICON.info + '<span>' + esc(notes.join(' ')) + '</span></p>';
  }

  function renderModal() {
    if (state.modalOffsetMs == null) return '';
    const offsetMs = state.modalOffsetMs;
    const bRun = beforeRuns[state.beforeIdx];
    const aRun = afterRuns[state.afterIdx];
    const offsets = collectAlignedOffsets(bRun, aRun);
    const curIdx = offsets.indexOf(offsetMs);
    const hasPrev = curIdx > 0;
    const hasNext = curIdx >= 0 && curIdx < offsets.length - 1;

    const bTtfd = runTtfdMs(before, bRun);
    const aTtfd = runTtfdMs(after, aRun);
    const bTtidOff = findTtidOffset(offsets, runTtidMs(before, bRun));
    const aTtidOff = findTtidOffset(offsets, runTtidMs(after, aRun));
    const bFrame = findFrameForOffset(bRun, offsetMs, bTtfd);
    const aFrame = findFrameForOffset(aRun, offsetMs, aTtfd);
    const bIsTtid = bTtidOff != null && offsetMs === bTtidOff;
    const aIsTtid = aTtidOff != null && offsetMs === aTtidOff;
    const bSettled = bTtfd != null && offsetMs >= (bTtfd - 25);
    const aSettled = aTtfd != null && offsetMs >= (aTtfd - 25);
    const bImgCls = [bIsTtid ? 'ttid' : '', bSettled ? 'settled' : ''].filter(Boolean).join(' ');
    const aImgCls = [aIsTtid ? 'ttid' : '', aSettled ? 'settled' : ''].filter(Boolean).join(' ');

    let html = '<div class="modal-backdrop" id="modal-backdrop" role="dialog" aria-modal="true"><div class="modal-card">';
    html += '<div class="modal-head"><span class="modal-title num">' + esc(T.frameAt(fmtOffsetLabel(offsetMs))) + '</span>';
    html += '<div class="modal-nav">';
    html += '<button type="button" class="btn" id="btn-prev-frame"' + (hasPrev ? '' : ' disabled') + '>' + ICON.chevronLeft + '<span>' + esc(T.prev) + '</span></button>';
    html += '<button type="button" class="btn" id="btn-next-frame"' + (hasNext ? '' : ' disabled') + '><span>' + esc(T.next) + '</span>' + ICON.chevronRight + '</button>';
    html += '<button type="button" class="btn" id="btn-close-modal">' + ICON.x + '<span>' + esc(T.close) + '</span></button>';
    html += '</div></div>';
    html += '<div class="modal-grid">';
    html += '<div class="modal-pane"><h4>' + esc(T.beforeTag + ' · ' + (cmp.beforeLabel || '')) +
      (bIsTtid ? '<span class="modal-chip ttid">TTID</span>' : '') +
      (bSettled ? '<span class="modal-chip ttfd">TTFD</span>' : '') + '</h4>';
    html += bFrame ? ('<img class="' + bImgCls + '" src="data:image/jpeg;base64,' + bFrame.jpegBase64 + '">') : '<p>—</p>';
    html += '</div>';
    html += '<div class="modal-pane"><h4>' + esc(T.afterTag + ' · ' + (cmp.afterLabel || '')) +
      (aIsTtid ? '<span class="modal-chip ttid">TTID</span>' : '') +
      (aSettled ? '<span class="modal-chip ttfd">TTFD</span>' : '') + '</h4>';
    html += aFrame ? ('<img class="' + aImgCls + '" src="data:image/jpeg;base64,' + aFrame.jpegBase64 + '">') : '<p>—</p>';
    html += '</div></div></div></div>';
    return html;
  }

  function stepModal(delta) {
    if (state.modalOffsetMs == null) return;
    const offsets = collectAlignedOffsets(beforeRuns[state.beforeIdx], afterRuns[state.afterIdx]);
    const idx = offsets.indexOf(state.modalOffsetMs);
    const nextIdx = idx + delta;
    if (idx >= 0 && nextIdx >= 0 && nextIdx < offsets.length) {
      state.modalOffsetMs = offsets[nextIdx];
      render();
    }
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
        const blob = new Blob([JSON.stringify(cmp, null, 2)], { type: 'application/json' });
        const url = URL.createObjectURL(blob);
        const a = document.createElement('a');
        a.href = url;
        a.download = 'cold_start_comparison.json';
        document.body.appendChild(a);
        a.click();
        document.body.removeChild(a);
        setTimeout(function () { URL.revokeObjectURL(url); }, 1000);
      });
    }

    root.querySelectorAll('[data-side-select]').forEach(function (el) {
      el.addEventListener('change', function (e) {
        const side = el.getAttribute('data-side-select');
        const idx = Number(e.target.value);
        if (side === 'before') state.beforeIdx = idx;
        else state.afterIdx = idx;
        render();
      });
    });

    root.querySelectorAll('[data-open-offset]').forEach(function (el) {
      el.addEventListener('click', function () {
        state.modalOffsetMs = Number(el.getAttribute('data-open-offset'));
        render();
      });
    });

    const prevBtn = document.getElementById('btn-prev-frame');
    if (prevBtn) prevBtn.addEventListener('click', function () { stepModal(-1); });

    const nextBtn = document.getElementById('btn-next-frame');
    if (nextBtn) nextBtn.addEventListener('click', function () { stepModal(1); });

    const closeBtn = document.getElementById('btn-close-modal');
    if (closeBtn) {
      closeBtn.addEventListener('click', function () {
        state.modalOffsetMs = null;
        render();
      });
    }

    const backdrop = document.getElementById('modal-backdrop');
    if (backdrop) {
      backdrop.addEventListener('click', function (e) {
        if (e.target === backdrop) {
          state.modalOffsetMs = null;
          render();
        }
      });
    }
  }

  if (typeof window !== 'undefined' && window.addEventListener) {
    window.addEventListener('keydown', function (e) {
      if (state.modalOffsetMs == null) return;
      if (e.key === 'Escape') {
        state.modalOffsetMs = null;
        render();
      } else if (e.key === 'ArrowLeft') {
        stepModal(-1);
      } else if (e.key === 'ArrowRight') {
        stepModal(1);
      }
    });
  }

  function render() {
    root.innerHTML =
      renderHeader() +
      renderBudget() +
      renderHeroStrip() +
      renderFilmstrips() +
      renderTable() +
      renderFootnote() +
      renderModal();
    bindEvents();
  }

  render();
})();
''';
}
