import 'dart:math' as math;

import 'cold_start_report.dart';

/// Metric checked by a [ColdStartBudget].
enum ColdStartMetric {
  /// [ColdStartReport.preMainMs].
  preMain,

  /// [ColdStartReport.ttidMs].
  ttid,

  /// [ColdStartReport.ttfdMs].
  ttfd,

  /// [ColdStartReport.ttidFromProcessStartMs].
  ttidFromProcessStart,

  /// [ColdStartReport.ttfdFromProcessStartMs].
  ttfdFromProcessStart,

  /// Duration of a named span.
  span,
}

/// A budgeted metric that was missing or over its limit.
final class ColdStartBudgetViolation {
  /// Creates a violation.
  const ColdStartBudgetViolation({
    required this.metric,
    required this.budgetMs,
    this.actualMs,
    this.spanName,
  });

  /// Violated metric.
  final ColdStartMetric metric;

  /// Allowed maximum in milliseconds.
  final double budgetMs;

  /// Measured value, or `null` when the metric was never recorded.
  final double? actualMs;

  /// Span name when [metric] is [ColdStartMetric.span].
  final String? spanName;

  /// Whether the metric was never recorded.
  bool get isMissing => actualMs == null;

  @override
  String toString() {
    final actual = actualMs;
    final measured =
        actual == null ? 'not recorded' : '${actual.toStringAsFixed(1)} ms';
    return '${spanName ?? metric.name}: $measured '
        '(budget ${budgetMs.toStringAsFixed(1)} ms)';
  }
}

/// Performance budget for regression checks in tests and CI.
///
/// Every non-null limit must be recorded and within budget; a missing metric
/// counts as a violation.
final class ColdStartBudget {
  /// Creates a budget; `null` limits are not checked.
  const ColdStartBudget({
    this.preMainMs,
    this.ttidMs,
    this.ttfdMs,
    this.ttidFromProcessStartMs,
    this.ttfdFromProcessStartMs,
    this.spanMs = const <String, double>{},
  });

  /// Limit for [ColdStartReport.preMainMs].
  final double? preMainMs;

  /// Limit for [ColdStartReport.ttidMs].
  final double? ttidMs;

  /// Limit for [ColdStartReport.ttfdMs].
  final double? ttfdMs;

  /// Limit for [ColdStartReport.ttidFromProcessStartMs].
  final double? ttidFromProcessStartMs;

  /// Limit for [ColdStartReport.ttfdFromProcessStartMs].
  final double? ttfdFromProcessStartMs;

  /// Limits for the slowest completed span with the given name.
  final Map<String, double> spanMs;

  /// Returns every violated limit; empty when the report is within budget.
  List<ColdStartBudgetViolation> evaluate(ColdStartReport report) {
    final violations = <ColdStartBudgetViolation>[];
    void check(
      ColdStartMetric metric,
      double? budget,
      double? actual, [
      String? spanName,
    ]) {
      if (budget == null || (actual != null && actual <= budget)) return;
      violations.add(
        ColdStartBudgetViolation(
          metric: metric,
          budgetMs: budget,
          actualMs: actual,
          spanName: spanName,
        ),
      );
    }

    check(ColdStartMetric.preMain, preMainMs, report.preMainMs);
    check(ColdStartMetric.ttid, ttidMs, report.ttidMs);
    check(ColdStartMetric.ttfd, ttfdMs, report.ttfdMs);
    check(
      ColdStartMetric.ttidFromProcessStart,
      ttidFromProcessStartMs,
      report.ttidFromProcessStartMs,
    );
    check(
      ColdStartMetric.ttfdFromProcessStart,
      ttfdFromProcessStartMs,
      report.ttfdFromProcessStartMs,
    );
    for (final MapEntry(key: name, value: budget) in spanMs.entries) {
      double? slowest;
      for (final span in report.spans) {
        final duration = span.durationMs;
        if (span.name == name && duration != null) {
          slowest = math.max(slowest ?? 0, duration);
        }
      }
      check(ColdStartMetric.span, budget, slowest, name);
    }
    return violations;
  }
}
