import 'dart:io';

import '../export/cold_start_benchmark_report.dart';
import 'cli_args.dart';

/// Loads and merges CI budget limits from an optional JSON file and CLI flags.
final class BudgetLoader {
  const BudgetLoader._();

  /// Resolves the effective [ColdStartBenchmarkBudget] from [options],
  /// returning `null` if no budget file or inline limits were specified.
  static ColdStartBenchmarkBudget? load(CliOptions options) {
    ColdStartBenchmarkBudget? base;
    final path = options.budgetPath;
    if (path != null && path.trim().isNotEmpty) {
      final file = File(path);
      if (!file.existsSync()) {
        throw CliUsageException('Budget file not found: $path');
      }
      try {
        base = ColdStartBenchmarkBudget.fromJsonString(file.readAsStringSync());
      } on FormatException catch (e) {
        throw CliUsageException('Invalid budget file "$path": ${e.message}');
      }
    }

    final inline = options.inlineBudget;
    if (base == null) {
      return inline.isEmpty ? null : inline;
    }
    return base.mergeWith(inline, overrideStat: options.hasExplicitBudgetStat);
  }
}
