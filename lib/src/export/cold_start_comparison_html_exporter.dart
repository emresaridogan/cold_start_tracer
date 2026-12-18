import 'dart:convert';

import 'cold_start_benchmark_report.dart';
import 'cold_start_comparison_report.dart';

/// Produces a self-contained, offline Before-vs-After A/B comparison HTML report
/// with hero comparison cards, aligned filmstrip strips (with green TTFD frame
/// borders), and a median/P90 improvement table in English or Turkish.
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
  --bg: #ffffff;
  --surface: #ffffff;
  --surface-subtle: #f8fafc;
  --border: #d8dee6;
  --border-soft: #e5e7eb;
  --ink: #111827;
  --ink-muted: #4b5563;
  --ink-subtle: #6b7280;
  --ink-faint: #9ca3af;
  --good: #15803d;
  --good-border: #16a34a;
  --good-bg: #f0fdf4;
  --bad: #dc2626;
  --bad-border: #ef4444;
  --bad-bg: #fef2f2;
  --sans: -apple-system, BlinkMacSystemFont, "Segoe UI", Inter, Roboto, Helvetica, Arial, sans-serif;
  --mono: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}

:root[data-theme="dark"] {
  --bg: #0b1120;
  --surface: #111827;
  --surface-subtle: #1e293b;
  --border: #263244;
  --border-soft: #1f2937;
  --ink: #f3f4f6;
  --ink-muted: #cbd5e1;
  --ink-subtle: #94a3b8;
  --ink-faint: #64748b;
  --good: #4ade80;
  --good-border: #22c55e;
  --good-bg: rgba(34, 197, 94, 0.14);
  --bad: #f87171;
  --bad-border: #ef4444;
  --bad-bg: rgba(239, 68, 68, 0.14);
}

* { box-sizing: border-box; }

body {
  margin: 0;
  background: var(--bg);
  color: var(--ink);
  font-family: var(--sans);
  font-size: 14px;
  line-height: 1.45;
  -webkit-font-smoothing: antialiased;
}

.num { font-variant-numeric: tabular-nums; }
.mono { font-family: var(--mono); font-variant-numeric: tabular-nums; }

.page {
  max-width: 1220px;
  margin: 0 auto;
  padding: 26px 24px 48px;
}

.noscript {
  padding: 14px;
  border-radius: 8px;
  border: 1px solid var(--border);
  background: var(--surface-subtle);
}

/* Header */
.top-bar {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 16px;
  margin-bottom: 18px;
}

.title {
  margin: 0 0 6px;
  font-size: 24px;
  font-weight: 700;
  letter-spacing: -0.02em;
  line-height: 1.2;
}

.subtitle {
  margin: 0;
  font-size: 13.5px;
  color: var(--ink-muted);
}

.top-actions {
  display: flex;
  gap: 8px;
  flex-shrink: 0;
}

.btn {
  appearance: none;
  border: 1px solid var(--border);
  background: var(--surface);
  color: var(--ink);
  font-family: var(--sans);
  font-size: 12px;
  font-weight: 600;
  padding: 6px 11px;
  border-radius: 7px;
  cursor: pointer;
}

.btn:hover { background: var(--surface-subtle); }

/* Budget Banner */
.budget-banner {
  border: 1px solid var(--border);
  border-radius: 10px;
  padding: 12px 16px;
  margin-bottom: 18px;
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 10px;
}

.budget-banner.pass { background: var(--good-bg); border-color: var(--good-border); }
.budget-banner.fail { background: var(--bad-bg); border-color: var(--bad-border); }
.budget-checks { display: flex; flex-wrap: wrap; gap: 10px; font-size: 12.5px; }

/* Hero Metric Cards */
.hero-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
  gap: 14px;
  margin-bottom: 24px;
}

.hero-card {
  border: 1px solid var(--border);
  border-radius: 11px;
  padding: 16px 20px;
  background: var(--surface);
}

.hero-kicker {
  font-size: 13.5px;
  font-weight: 600;
  color: var(--ink-muted);
  margin-bottom: 8px;
}

.hero-values {
  display: flex;
  align-items: baseline;
  gap: 9px;
  flex-wrap: wrap;
  margin-bottom: 5px;
}

.hero-old {
  font-size: 24px;
  font-weight: 600;
  color: var(--ink-faint);
  text-decoration: line-through;
  text-decoration-thickness: 2px;
}

.hero-arrow {
  font-size: 20px;
  color: var(--ink-subtle);
}

.hero-new {
  font-size: 26px;
  font-weight: 700;
  color: var(--ink);
  letter-spacing: -0.02em;
}

.hero-delta {
  font-size: 15px;
  font-weight: 700;
  margin-bottom: 6px;
}

.hero-delta.good { color: var(--good); }
.hero-delta.bad { color: var(--bad); }
.hero-delta.neutral { color: var(--ink-subtle); }

.hero-caption {
  font-size: 12px;
  color: var(--ink-subtle);
}

/* Filmstrip Timeline */
.filmstrip-section {
  display: flex;
  flex-direction: column;
  gap: 20px;
  margin-bottom: 24px;
}

.strip-row {
  display: grid;
  grid-template-columns: 176px 1fr;
  gap: 14px;
  align-items: center;
}

.strip-meta {
  display: flex;
  flex-direction: column;
  gap: 3px;
}

.strip-kicker {
  font-size: 13px;
  font-weight: 700;
  color: var(--ink);
}

.strip-kicker span {
  font-weight: 500;
  color: var(--ink-muted);
}

.strip-metric {
  font-size: 18px;
  font-weight: 700;
  color: var(--ink);
  letter-spacing: -0.01em;
}

.strip-sub {
  font-size: 12px;
  color: var(--ink-subtle);
}

.strip-select {
  margin-top: 6px;
  font-size: 11.5px;
  padding: 4px 6px;
  border-radius: 6px;
  border: 1px solid var(--border);
  background: var(--surface-subtle);
  color: var(--ink);
  max-width: 165px;
}

.strip-frames {
  display: flex;
  gap: 8px;
  overflow-x: auto;
  padding: 4px 2px 6px;
}

.frame-col {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 5px;
  flex-shrink: 0;
  width: var(--frame-w, 118px);
}

.frame-box {
  width: 100%;
  border-radius: 10px;
  overflow: hidden;
  border: 1.5px solid var(--border);
  background: var(--surface-subtle);
  cursor: pointer;
  transition: transform 0.12s ease, box-shadow 0.12s ease;
  display: block;
  padding: 0;
}

.frame-box:hover {
  transform: translateY(-1px);
  box-shadow: 0 4px 12px rgba(0, 0, 0, 0.12);
}

.frame-box.settled {
  border: 3px solid var(--good-border);
  box-shadow: 0 0 0 1px rgba(22, 163, 74, 0.18);
}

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
  font-size: 12px;
  color: var(--ink-muted);
}

/* Comparison Table */
.table-wrap {
  overflow-x: auto;
  margin-bottom: 14px;
}

table.cmp-table {
  border-collapse: collapse;
  width: auto;
  min-width: 680px;
  font-size: 13.5px;
  border: 1px solid var(--border);
}

.cmp-table th, .cmp-table td {
  padding: 8px 14px;
  border: 1px solid var(--border-soft);
  text-align: right;
  white-space: nowrap;
}

.cmp-table th {
  background: var(--surface-subtle);
  color: var(--ink);
  font-weight: 700;
  font-size: 13px;
}

.cmp-table th:first-child,
.cmp-table td:first-child {
  text-align: left;
  font-weight: 500;
}

.delta-good { color: var(--good); font-weight: 700; }
.delta-bad { color: var(--bad); font-weight: 700; }
.delta-neutral { color: var(--ink-muted); font-weight: 600; }

/* Footnote */
.footnote {
  font-size: 12.5px;
  color: var(--ink-subtle);
  line-height: 1.55;
  margin: 0;
  max-width: 980px;
}

/* Lightbox Modal */
.modal-backdrop {
  position: fixed;
  inset: 0;
  background: rgba(0, 0, 0, 0.72);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 999;
  padding: 20px;
}

.modal-card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: 14px;
  padding: 18px 20px;
  max-width: 760px;
  width: 100%;
  max-height: 92vh;
  overflow: auto;
}

.modal-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 14px;
}

.modal-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 16px;
}

.modal-pane {
  text-align: center;
}

.modal-pane h4 {
  margin: 0 0 8px;
  font-size: 13.5px;
}

.modal-pane img {
  max-width: 100%;
  max-height: 68vh;
  border-radius: 10px;
  border: 2px solid var(--border);
}

.modal-pane img.settled {
  border: 3px solid var(--good-border);
}

@media (max-width: 760px) {
  .strip-row { grid-template-columns: 1fr; }
  .modal-grid { grid-template-columns: 1fr; }
}

@media print {
  .top-actions, .strip-select { display: none !important; }
  .page { padding: 10px; }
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
      srcScreenRecord: 'Screen recording: launch → first settled screen (median)',
      srcTracerTtfd: 'ColdStartTracer: process start → full display frame (median)',
      srcOsFullyDrawn: "Android 'reportFullyDrawn()' (median)",
      srcAmStart: "Android 'am start -W' TotalTime (median)",
      srcTracerTtid: 'ColdStartTracer: first rasterized frame (median)',
      srcPreMain: 'OS process creation → main() (median)',
      notRecorded: 'Not recorded',
      runLabel: function (idx, isRep) {
        return 'run #' + idx + (isRep ? ' (closest to median)' : '');
      },
      warmupLabel: function (idx) { return 'warmup #' + idx; },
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
      schedSequential: 'sequential (Before → After)',
      schedAbba: 'alternating (ABBA) A/B',
      schedOffline: 'offline comparison',
      runsCount: function (a, b) { return a + '/' + b + ' runs'; },
      emulator: 'emulator',
      buildSuffix: 'build',
      downloadJson: 'Download JSON',
      darkTheme: 'Dark',
      lightTheme: 'Light',
      close: 'Close',
      frameAt: function (t) { return 'Frame at ' + t; },
      budgetPass: 'CI Budget (After): PASSED',
      budgetFail: 'CI Budget (After): FAILED',
      footnoteFilmstrip: 'Frames show what appears on screen at each time offset after launch begins; the green border marks when the first usable screen has settled.',
      footnoteSameMethod: 'Both builds were measured using the exact same method.',
      footnoteNoCode: 'Both builds were measured without adding code to either app.',
      footnoteEmulator: 'Absolute durations on an emulator differ from physical devices; focus on the relative improvement percentage.'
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
      srcScreenRecord: 'Ekran kaydı: pencere açılışı → ilk ekranın oturduğu kare (medyan)',
      srcTracerTtfd: 'ColdStartTracer: süreç başlangıcı → ilk dolu içerik karesi (medyan)',
      srcOsFullyDrawn: "Android 'reportFullyDrawn()' (medyan)",
      srcAmStart: "Android 'am start -W' TotalTime (medyan)",
      srcTracerTtid: 'ColdStartTracer: ilk rasterize kare (medyan)',
      srcPreMain: 'OS süreç oluşturma → main() (medyan)',
      notRecorded: 'Ölçülmedi',
      runLabel: function (idx, isRep) {
        return 'ölçüm #' + idx + (isRep ? ' (medyana en yakın)' : '');
      },
      warmupLabel: function (idx) { return 'ısınma #' + idx; },
      colMetric: 'Metrik',
      colBeforeP50: 'Önce medyan',
      colAfterP50: 'Sonra medyan',
      colImp: 'İyileşme',
      colBeforeP90: 'Önce p90',
      colAfterP90: 'Sonra p90',
      colImpP90: 'İyileşme (p90)',
      rowTtfd: 'TTFD',
      rowTtidAm: 'TTID (am TotalTime)',
      rowTtidTracer: 'TTID',
      rowPreMain: 'Pre-main',
      schedSequential: 'sıralı (Önce → Sonra)',
      schedAbba: 'dönüşümlü (ABBA) A/B',
      schedOffline: 'çevrimdışı karşılaştırma',
      runsCount: function (a, b) { return a + '/' + b + ' ölçüm'; },
      emulator: 'emülatörü',
      buildSuffix: 'build',
      downloadJson: 'JSON İndir',
      darkTheme: 'Koyu',
      lightTheme: 'Açık',
      close: 'Kapat',
      frameAt: function (t) { return t + ' anındaki kare'; },
      budgetPass: 'CI Bütçe (Sonra): GEÇTİ',
      budgetFail: 'CI Bütçe (Sonra): KALDI',
      footnoteFilmstrip: 'Kareler, açılış başladıktan sonraki saniyelerde ekranın ne gösterdiğini gösterir; yeşil çerçeve ilk ekranın oturduğu anı işaretler.',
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
    const parts = [];
    const devBase = [env.deviceManufacturer, env.deviceModel].filter(Boolean).join(' ').trim() || env.deviceId || '';
    if (devBase) {
      const emuText = env.isEmulator ? (' ' + T.emulator) : '';
      const osText = env.apiLevel
        ? ' (Android ' + (env.osVersion ? env.osVersion + ' / API ' + env.apiLevel : env.apiLevel) + ')'
        : (env.osVersion ? ' (Android ' + env.osVersion + ')' : '');
      parts.push(devBase + emuText + osText);
    }
    if (env.buildMode && env.buildMode !== 'unknown') {
      parts.push(env.buildMode + ' ' + T.buildSuffix);
    }
    const bCount = (before.summary && before.summary.measuredRuns) || beforeRuns.filter(function (r) { return !r.isWarmup; }).length;
    const aCount = (after.summary && after.summary.measuredRuns) || afterRuns.filter(function (r) { return !r.isWarmup; }).length;
    parts.push(T.runsCount(bCount, aCount));
    parts.push(
      cmp.schedule === 'abba'
        ? T.schedAbba
        : (cmp.schedule === 'offline' ? T.schedOffline : T.schedSequential)
    );
    if (cmp.subtitle) parts.push(cmp.subtitle);

    let html = '<header class="top-bar"><div>';
    html += '<h1 class="title">' + esc(payload.title || 'Cold Start Comparison') + '</h1>';
    html += '<p class="subtitle">' + esc(parts.join(' · ')) + '</p>';
    html += '</div><div class="top-actions">';
    html += '<button class="btn" id="btn-json">' + esc(T.downloadJson) + '</button>';
    html += '<button class="btn" id="btn-theme">' + esc(state.theme === 'dark' ? T.lightTheme : T.darkTheme) + '</button>';
    html += '</div></header>';
    return html;
  }

  function renderBudget() {
    if (!budget || !Array.isArray(budget.checks) || budget.checks.length === 0) return '';
    const cls = budget.passed ? 'pass' : 'fail';
    let html = '<div class="budget-banner ' + cls + '"><strong>' + esc(budget.passed ? T.budgetPass : T.budgetFail) + '</strong>';
    html += '<div class="budget-checks mono">';
    for (const c of budget.checks) {
      const val = c.isMissing ? '—' : (Math.round(c.actualMs) + ' ms');
      html += '<span>' + (c.passed ? '✓' : '✕') + ' ' + esc(c.label) + ': ' + val + ' / ' + Math.round(c.budgetMs) + ' ms</span>';
    }
    html += '</div></div>';
    return html;
  }

  function renderHeroCard(titleText, row) {
    const bVal = row && row.before ? row.before.p50 : null;
    const aVal = row && row.after ? row.after.p50 : null;
    const maxVal = Math.max(bVal || 0, aVal || 0);
    const useSec = maxVal >= 1000;
    const imp = row && typeof row.p50ImprovementPercent === 'number' ? row.p50ImprovementPercent : null;

    let deltaText = T.notRecorded;
    let deltaCls = 'neutral';
    if (imp != null) {
      if (imp > 0.5) {
        deltaText = T.faster(imp);
        deltaCls = 'good';
      } else if (imp < -0.5) {
        deltaText = T.slower(Math.abs(imp));
        deltaCls = 'bad';
      } else {
        deltaText = T.unchanged;
        deltaCls = 'neutral';
      }
    }

    let html = '<div class="hero-card">';
    html += '<div class="hero-kicker">' + esc(titleText) + '</div>';
    html += '<div class="hero-values num">';
    if (bVal != null || aVal != null) {
      html += '<span class="hero-old">' + esc(fmtHeroValue(bVal, useSec)) + '</span>';
      html += '<span class="hero-arrow">→</span>';
      html += '<span class="hero-new">' + esc(fmtHeroValue(aVal, useSec)) + '</span>';
    } else {
      html += '<span class="hero-new">' + esc(T.notRecorded) + '</span>';
    }
    html += '</div>';
    html += '<div class="hero-delta ' + deltaCls + '">' + esc(deltaText) + '</div>';
    html += '<div class="hero-caption">' + esc(sourceCaption(row)) + '</div>';
    html += '</div>';
    return html;
  }

  function renderHeroCards() {
    let html = '<section class="hero-grid">';
    html += renderHeroCard(T.ttfdTitle, metrics.ttfd);
    html += renderHeroCard(T.ttidTitle, metrics.ttid);
    if (metrics.preMain) {
      html += renderHeroCard(T.preMainTitle, metrics.preMain);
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
      // Show frames up through the first full tick after the slower TTFD (plus 1 tick margin).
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
    // If the recording stopped earlier after the screen already settled (VFR),
    // hold the final settled frame rather than showing a blank gap.
    const last = list[list.length - 1];
    if (last && targetMs > last.offsetMs && (ttfdMs == null || last.offsetMs >= ttfdMs - 25)) {
      return last;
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
    const primaryVal = ttfd != null ? ttfd : ttid;
    const primaryPrefix = ttfd != null ? 'TTFD ' : 'TTID ';
    const useSec = (primaryVal || 0) >= 1000;

    let subText = '';
    if (run) {
      subText = run.isWarmup
        ? T.warmupLabel(run.index)
        : T.runLabel(run.index, selectedIdx === repIdx && runList.length > 1);
    }

    const frameWidth = offsets.length > 9 ? 104 : (offsets.length > 6 ? 124 : 142);

    let html = '<div class="strip-row">';
    html += '<div class="strip-meta">';
    html += '<div class="strip-kicker">' + esc(tag) + ' <span>· ' + esc(labelText) + '</span></div>';
    html += '<div class="strip-metric num">' + esc(primaryPrefix + fmtHeroValue(primaryVal, useSec)) + '</div>';
    html += '<div class="strip-sub">' + esc(subText) + '</div>';
    if (runList.length > 1) {
      html += '<select class="strip-select mono" data-side-select="' + side + '">';
      runList.forEach(function (r, idx) {
        const v = runTtfdMs(bench, r) ?? runTtidMs(bench, r);
        const lbl = (r.isWarmup ? T.warmupLabel(r.index) : ('#' + r.index)) +
          (idx === repIdx ? ' (P50)' : '') +
          (typeof v === 'number' ? ' · ' + fmtHeroValue(v, v >= 1000) : '');
        html += '<option value="' + idx + '"' + (idx === selectedIdx ? ' selected' : '') + '>' + esc(lbl) + '</option>';
      });
      html += '</select>';
    }
    html += '</div>';

    html += '<div class="strip-frames" style="--frame-w:' + frameWidth + 'px">';
    for (const offsetMs of offsets) {
      const frame = findFrameForOffset(run, offsetMs, ttfd);
      const isSettled = ttfd != null && offsetMs >= (ttfd - 25);
      html += '<div class="frame-col">';
      if (frame) {
        html += '<button type="button" class="frame-box' + (isSettled ? ' settled' : '') + '" data-open-offset="' + offsetMs + '">';
        html += '<img src="data:image/jpeg;base64,' + frame.jpegBase64 + '" alt="' + esc(fmtOffsetLabel(offsetMs)) + '" loading="lazy">';
        html += '</button>';
      } else {
        html += '<div class="frame-box"><div class="frame-empty">—</div></div>';
      }
      html += '<span class="frame-time num">' + esc(fmtOffsetLabel(offsetMs)) + '</span>';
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

    let html = '<section class="filmstrip-section">';
    html += renderStripRow('before', before, beforeRuns, state.beforeIdx, cmp.beforeLabel || T.beforeTag, offsets);
    html += renderStripRow('after', after, afterRuns, state.afterIdx, cmp.afterLabel || T.afterTag, offsets);
    html += '</section>';
    return html;
  }

  function renderImpCell(pct) {
    if (typeof pct !== 'number' || !Number.isFinite(pct)) return '<td>—</td>';
    if (pct > 0.5) return '<td class="delta-good num">' + esc(T.pctFmt(pct)) + '</td>';
    if (pct < -0.5) return '<td class="delta-bad num">-' + esc(T.pctFmt(Math.abs(pct))) + '</td>';
    return '<td class="delta-neutral num">' + esc(T.pctFmt(pct)) + '</td>';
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

    let html = '<div class="table-wrap"><table class="cmp-table"><thead><tr>';
    html += '<th>' + esc(T.colMetric) + '</th>';
    html += '<th>' + esc(T.colBeforeP50) + '</th>';
    html += '<th>' + esc(T.colAfterP50) + '</th>';
    html += '<th>' + esc(T.colImp) + '</th>';
    html += '<th>' + esc(T.colBeforeP90) + '</th>';
    html += '<th>' + esc(T.colAfterP90) + '</th>';
    html += '<th>' + esc(T.colImpP90) + '</th>';
    html += '</tr></thead><tbody>';

    for (const item of rows) {
      const r = item.row;
      html += '<tr>';
      html += '<td>' + esc(item.label) + '</td>';
      html += '<td class="num">' + esc(fmtTableMs(r.before && r.before.p50)) + '</td>';
      html += '<td class="num">' + esc(fmtTableMs(r.after && r.after.p50)) + '</td>';
      html += renderImpCell(r.p50ImprovementPercent);
      html += '<td class="num">' + esc(fmtTableMs(r.before && r.before.p90)) + '</td>';
      html += '<td class="num">' + esc(fmtTableMs(r.after && r.after.p90)) + '</td>';
      html += renderImpCell(r.p90ImprovementPercent);
      html += '</tr>';
    }
    html += '</tbody></table></div>';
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
    return '<p class="footnote">' + esc(notes.join(' ')) + '</p>';
  }

  function renderModal() {
    if (state.modalOffsetMs == null) return '';
    const offsetMs = state.modalOffsetMs;
    const bRun = beforeRuns[state.beforeIdx];
    const aRun = afterRuns[state.afterIdx];
    const bTtfd = runTtfdMs(before, bRun);
    const aTtfd = runTtfdMs(after, aRun);
    const bFrame = findFrameForOffset(bRun, offsetMs, bTtfd);
    const aFrame = findFrameForOffset(aRun, offsetMs, aTtfd);
    const bSettled = bTtfd != null && offsetMs >= (bTtfd - 25);
    const aSettled = aTtfd != null && offsetMs >= (aTtfd - 25);

    let html = '<div class="modal-backdrop" id="modal-backdrop"><div class="modal-card">';
    html += '<div class="modal-head"><strong>' + esc(T.frameAt(fmtOffsetLabel(offsetMs))) + '</strong>';
    html += '<button class="btn" id="btn-close-modal">' + esc(T.close) + '</button></div>';
    html += '<div class="modal-grid">';
    html += '<div class="modal-pane"><h4>' + esc(T.beforeTag + ' · ' + (cmp.beforeLabel || '')) + '</h4>';
    html += bFrame ? ('<img class="' + (bSettled ? 'settled' : '') + '" src="data:image/jpeg;base64,' + bFrame.jpegBase64 + '">') : '<p>—</p>';
    html += '</div>';
    html += '<div class="modal-pane"><h4>' + esc(T.afterTag + ' · ' + (cmp.afterLabel || '')) + '</h4>';
    html += aFrame ? ('<img class="' + (aSettled ? 'settled' : '') + '" src="data:image/jpeg;base64,' + aFrame.jpegBase64 + '">') : '<p>—</p>';
    html += '</div></div></div></div>';
    return html;
  }

  function bindEvents() {
    const themeBtn = document.getElementById('btn-theme');
    if (themeBtn) themeBtn.addEventListener('click', toggleTheme);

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

  function render() {
    root.innerHTML =
      renderHeader() +
      renderBudget() +
      renderHeroCards() +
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
