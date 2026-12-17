import '../export/cold_start_benchmark_report.dart';
import '../export/cold_start_comparison_report.dart';

/// Top-level CLI subcommand.
enum CliCommand {
  /// Build/launch the Android app, measure cold starts, and emit JSON + HTML.
  run,

  /// Run sequential Before-vs-After comparison (two APKs, two packages, or two JSONs).
  compare,

  /// Convert an existing JSON report into HTML (with optional baseline/budget).
  report,

  /// Print usage help.
  help,

  /// Print package version.
  version,
}

/// Requested collection mode for `run`.
enum CliRunMode {
  /// Auto-detect whether the app emits `ColdStartTracer` markers or fall back to basic OS timing.
  auto,

  /// Require `ColdStartTracer` markers (fail runs if missing).
  full,

  /// Zero-setup mode using Android OS launch timings (`am start -W`) only.
  basic,
}

/// Milestone waiting strategy in full tracer mode.
enum CliWaitFor {
  /// Wait for TTID, then wait up to `ttfdTimeout` for TTFD before falling back to TTID.
  auto,

  /// Finish immediately after TTID is captured.
  ttid,

  /// Wait until TTFD is captured (or fail on `timeout`).
  ttfd,
}

/// Thrown when CLI arguments are invalid or incomplete.
final class CliUsageException implements Exception {
  /// Creates a usage error.
  const CliUsageException(this.message);

  /// Human-readable reason.
  final String message;

  @override
  String toString() => message;
}

/// Parsed CLI options for `cold_start_tracer`.
final class CliOptions {
  /// Creates parsed CLI options.
  const CliOptions({
    required this.command,
    this.inputPath,
    this.secondInputPath,
    this.runs = 1,
    this.warmup = 0,
    this.deviceId,
    this.buildMode = ColdStartBuildMode.release,
    this.runMode = CliRunMode.auto,
    this.flavor,
    this.target,
    this.dartDefines = const <String>[],
    this.noBuild = false,
    this.noInstall = false,
    this.apkPath,
    this.packageName,
    this.activityName,
    this.beforeApkPath,
    this.afterApkPath,
    this.beforePackageName,
    this.afterPackageName,
    this.beforeActivityName,
    this.afterActivityName,
    this.beforeLabel,
    this.afterLabel,
    this.subtitle,
    this.language = ComparisonLanguage.en,
    this.filmstrip,
    this.recordSeconds = 8.0,
    this.frameIntervalSeconds = 0.5,
    this.waitFor = CliWaitFor.auto,
    this.ttfdTimeoutSeconds = 5,
    this.timeoutSeconds = 30,
    this.clearData = false,
    this.outputPath = 'cold_start_report/report.html',
    this.jsonOutputPath,
    this.title,
    this.baselinePath,
    this.budgetPath,
    this.budgetStat = ColdStartMetricStat.p50,
    this.hasExplicitBudgetStat = false,
    this.budgetPreMainMs,
    this.budgetTtidMs,
    this.budgetTtfdMs,
    this.budgetColdTtidMs,
    this.budgetColdTtfdMs,
    this.budgetOsTotalMs,
    this.budgetSpanMs = const <String, double>{},
    this.noSpans = false,
    this.openInBrowser,
    this.projectDir,
    this.verbose = false,
  });

  /// Selected command.
  final CliCommand command;

  /// Input JSON path for [CliCommand.report], or "before" JSON for [CliCommand.compare].
  final String? inputPath;

  /// "After" JSON path for offline [CliCommand.compare].
  final String? secondInputPath;

  /// Number of measured launches (default `1`).
  final int runs;

  /// Number of discarded warmup launches (default `0`).
  final int warmup;

  /// Target ADB device serial.
  final String? deviceId;

  /// Flutter APK build mode.
  final ColdStartBuildMode buildMode;

  /// Full, basic, or auto detection mode.
  final CliRunMode runMode;

  /// Optional Flutter build flavor.
  final String? flavor;

  /// Optional Flutter entry-point (`-t`).
  final String? target;

  /// Extra `--dart-define` entries passed to `flutter build apk`.
  final List<String> dartDefines;

  /// Skip `flutter build apk`.
  final bool noBuild;

  /// Skip `adb install`.
  final bool noInstall;

  /// Prebuilt APK path (implies skipping build).
  final String? apkPath;

  /// Explicit Android package name / applicationId.
  final String? packageName;

  /// Explicit Android launch activity.
  final String? activityName;

  /// Baseline APK path for `compare --before`.
  final String? beforeApkPath;

  /// Candidate APK path for `compare --after` (if omitted, builds current project).
  final String? afterApkPath;

  /// Baseline installed Android package for `compare --before-package`.
  final String? beforePackageName;

  /// Candidate installed Android package for `compare --after-package`.
  final String? afterPackageName;

  /// Baseline activity override for `compare --before-activity`.
  final String? beforeActivityName;

  /// Candidate activity override for `compare --after-activity`.
  final String? afterActivityName;

  /// Display label for the Before build.
  final String? beforeLabel;

  /// Display label for the After build.
  final String? afterLabel;

  /// Optional extra subtitle line shown in the comparison report header.
  final String? subtitle;

  /// Output language for comparison HTML (`en` or `tr`).
  final ComparisonLanguage language;

  /// Whether to record screen video for filmstrip & Visual TTFD
  /// (`null`: enabled by default on `compare`, off by default on `run`).
  final bool? filmstrip;

  /// Screen recording duration in seconds (default `8.0`).
  final double recordSeconds;

  /// Filmstrip frame spacing in seconds (default `0.5`).
  final double frameIntervalSeconds;

  /// Milestone waiting policy for full mode.
  final CliWaitFor waitFor;

  /// Grace period after TTID to wait for TTFD when `waitFor == auto`.
  final int ttfdTimeoutSeconds;

  /// Per-run upper timeout in seconds.
  final int timeoutSeconds;

  /// Run `adb shell pm clear` before each launch.
  final bool clearData;

  /// Target HTML file path.
  final String outputPath;

  /// Optional explicit JSON output path (defaults next to [outputPath]).
  final String? jsonOutputPath;

  /// Optional custom HTML report title.
  final String? title;

  /// Optional baseline JSON report for diffing.
  final String? baselinePath;

  /// Optional budget JSON file path.
  final String? budgetPath;

  /// Aggregate statistic evaluated by budgets and baseline diffs.
  final ColdStartMetricStat budgetStat;

  /// Whether `--budget-stat` was explicitly passed on the CLI.
  final bool hasExplicitBudgetStat;

  /// Inline budget limits.
  final double? budgetPreMainMs;
  final double? budgetTtidMs;
  final double? budgetTtfdMs;
  final double? budgetColdTtidMs;
  final double? budgetColdTtfdMs;
  final double? budgetOsTotalMs;
  final Map<String, double> budgetSpanMs;

  /// Hide custom span waterfall & tables in the HTML report (show TTID & TTFD only).
  final bool noSpans;

  /// `true` for `--open`, `false` for `--no-open`, `null` for default auto behavior.
  final bool? openInBrowser;

  /// Flutter project directory (defaults to current working directory).
  final String? projectDir;

  /// Verbose subprocess logging.
  final bool verbose;

  /// Inline CLI budget rules converted to a [ColdStartBenchmarkBudget].
  ColdStartBenchmarkBudget get inlineBudget => ColdStartBenchmarkBudget(
    stat: budgetStat,
    preMainMs: budgetPreMainMs,
    ttidMs: budgetTtidMs,
    ttfdMs: budgetTtfdMs,
    ttidFromProcessStartMs: budgetColdTtidMs,
    ttfdFromProcessStartMs: budgetColdTtfdMs,
    osTotalTimeMs: budgetOsTotalMs,
    spanMs: budgetSpanMs,
  );

  /// Resolves the JSON output path derived from [outputPath] if not set explicitly.
  String get resolvedJsonOutputPath {
    if (jsonOutputPath != null && jsonOutputPath!.trim().isNotEmpty) {
      return jsonOutputPath!.trim();
    }
    if (outputPath.toLowerCase().endsWith('.html')) {
      return '${outputPath.substring(0, outputPath.length - 5)}.json';
    }
    if (outputPath.toLowerCase().endsWith('.htm')) {
      return '${outputPath.substring(0, outputPath.length - 4)}.json';
    }
    return '$outputPath.json';
  }
}

/// Zero-dependency argument parser for `cold_start_tracer`.
final class CliArgParser {
  const CliArgParser._();

  /// CLI version string matching `pubspec.yaml`.
  static const String packageVersion = '0.1.0';

  /// Help output printed for `--help`.
  static const String usageText = '''
cold_start_tracer — Android cold start benchmark & offline HTML reporter

Usage:
  dart run cold_start_tracer [run] [options]
  dart run cold_start_tracer compare [before.json after.json] [options]
  dart run cold_start_tracer report <input.json> [options]

Commands:
  run                Build, launch on Android, measure cold starts, and emit HTML + JSON (default)
  compare            Before-vs-After comparison (Before runs first, then After) with filmstrip & Visual TTFD
  report <file>      Render HTML from a saved JSON report (single, multi-run, or comparison JSON)

Compare options:
      --before <apk>             Baseline APK (e.g. store release APK)
      --after <apk>              Candidate APK (if omitted with --before, builds current project)
      --before-package <id>      Already-installed baseline package name
      --after-package <id>       Already-installed candidate package name
      --before-activity <name>   Baseline launch activity override
      --after-activity <name>    Candidate launch activity override
      --before-label <text>      Label for Before build (default: Before / Önce)
      --after-label <text>       Label for After build (default: After / Sonra)
      --subtitle <text>          Extra metadata line in report header
      --lang <en|tr>             Comparison HTML language (default: en)
      --filmstrip / --no-filmstrip  Capture screen recording for Visual TTFD & filmstrip
                                 (default: on for compare, off for run)
      --record-seconds <sec>     Screen recording duration in seconds (default: 8)
      --frame-interval <sec>     Filmstrip frame spacing in seconds (default: 0.5)

Run options:
      --runs <N>                 Number of measured launches (default: 1)
      --warmup <N>               Discarded warmup launches before measuring (default: 0)
  -d, --device <serial>          Target Android device/emulator serial
      --release                  Build release APK (default)
      --profile                  Build profile APK
      --debug                    Build debug APK (warns in report)
      --mode <auto|full|basic>   auto (default): detect ColdStartTracer, else Android OS basic mode
      --flavor <name>            Flutter build flavor
  -t, --target <path>            Flutter entry-point file (default: lib/main.dart)
      --dart-define <k=v>        Extra dart-define passed to flutter build (repeatable)
      --no-build                 Skip flutter build apk
      --no-install               Skip adb install
      --apk <path>               Install and measure an existing APK (implies --no-build)
      --package <id>             Android applicationId override
      --activity <name>          Android launch activity override
      --wait-for <auto|ttfd|ttid> Wait policy in full mode (default: auto)
      --ttfd-timeout <sec>       Wait for TTFD after TTID in auto mode (default: 5)
      --timeout <sec>            Per-run timeout in seconds (default: 30)
      --clear-data               Run "pm clear" before each launch (default: am force-stop only)
      --project-dir <path>       Flutter project directory (default: current directory)

Output, Diff & CI Budget options (both "run" and "report"):
  -o, --output <path>            HTML output file (default: cold_start_report/report.html)
      --json-output <path>       JSON output file (default: alongside HTML output)
      --title <text>             Custom report title
      --baseline <file.json>     Compare results against a previous JSON report
      --budget <file.json>       JSON budget file for CI gating (exits 1 on violation)
      --budget-stat <stat>       p50 (default), p90, p95, max, min, mean
      --budget-pre-main <ms>     Max allowed pre-main ms
      --budget-ttid <ms>         Max allowed TTID ms
      --budget-ttfd <ms>         Max allowed TTFD ms
      --budget-cold-ttid <ms>    Max allowed cold TTID (pre-main + TTID) ms
      --budget-cold-ttfd <ms>    Max allowed cold TTFD (pre-main + TTFD) ms
      --budget-os-total <ms>     Max allowed Android OS TotalTime ms
      --budget-span <name=ms>    Max allowed duration for a named span (repeatable)
      --no-spans                 Show only TTID & TTFD in HTML (hide span waterfall/tables)
      --open / --no-open         Open HTML in default browser (default: open unless CI=true)
      --verbose                  Print detailed flutter/adb command diagnostics
  -h, --help                     Show this help message
  -v, --version                  Show version
''';

  /// Parses raw CLI [args] into [CliOptions].
  static CliOptions parse(List<String> args) {
    if (args.isEmpty) {
      return const CliOptions(command: CliCommand.run);
    }

    var command = CliCommand.run;
    var index = 0;
    final first = args.first;

    if (first == '-h' || first == '--help' || first == 'help') {
      return const CliOptions(command: CliCommand.help);
    }
    if (first == '-v' || first == '--version' || first == 'version') {
      return const CliOptions(command: CliCommand.version);
    }
    if (first == 'run') {
      command = CliCommand.run;
      index = 1;
    } else if (first == 'compare') {
      command = CliCommand.compare;
      index = 1;
    } else if (first == 'report') {
      command = CliCommand.report;
      index = 1;
    } else if (!first.startsWith('-')) {
      throw CliUsageException(
        'Unknown command "$first". Expected "run", "compare", or "report".',
      );
    }

    String? inputPath;
    String? secondInputPath;
    var runs = 1;
    var warmup = 0;
    String? deviceId;
    var buildMode = ColdStartBuildMode.release;
    var runMode = CliRunMode.auto;
    String? flavor;
    String? target;
    final dartDefines = <String>[];
    var noBuild = false;
    var noInstall = false;
    String? apkPath;
    String? packageName;
    String? activityName;
    String? beforeApkPath;
    String? afterApkPath;
    String? beforePackageName;
    String? afterPackageName;
    String? beforeActivityName;
    String? afterActivityName;
    String? beforeLabel;
    String? afterLabel;
    String? subtitle;
    var language = ComparisonLanguage.en;
    bool? filmstrip;
    var recordSeconds = 8.0;
    var frameIntervalSeconds = 0.5;
    var waitFor = CliWaitFor.auto;
    var ttfdTimeoutSeconds = 5;
    var timeoutSeconds = 30;
    var clearData = false;
    var outputPath =
        command == CliCommand.compare
            ? 'cold_start_report/comparison.html'
            : 'cold_start_report/report.html';
    String? jsonOutputPath;
    String? title;
    String? baselinePath;
    String? budgetPath;
    var budgetStat = ColdStartMetricStat.p50;
    var hasExplicitBudgetStat = false;
    double? budgetPreMainMs;
    double? budgetTtidMs;
    double? budgetTtfdMs;
    double? budgetColdTtidMs;
    double? budgetColdTtfdMs;
    double? budgetOsTotalMs;
    final budgetSpanMs = <String, double>{};
    var noSpans = false;
    bool? openInBrowser;
    String? projectDir;
    var verbose = false;

    String nextValue(String flag, String? inlineValue) {
      if (inlineValue != null) return inlineValue;
      if (index + 1 >= args.length) {
        throw CliUsageException('Missing value for $flag.');
      }
      return args[++index];
    }

    while (index < args.length) {
      final token = args[index];
      if (token == '-h' || token == '--help') {
        return const CliOptions(command: CliCommand.help);
      }
      if (token == '-v' || token == '--version') {
        return const CliOptions(command: CliCommand.version);
      }

      if (!token.startsWith('-')) {
        if (command == CliCommand.report && inputPath == null) {
          inputPath = token;
          index++;
          continue;
        }
        if (command == CliCommand.compare) {
          if (inputPath == null) {
            inputPath = token;
            index++;
            continue;
          }
          if (secondInputPath == null) {
            secondInputPath = token;
            index++;
            continue;
          }
        }
        throw CliUsageException('Unexpected argument "$token".');
      }

      String flag = token;
      String? inlineValue;
      final eqIdx = token.indexOf('=');
      if (eqIdx > 0) {
        flag = token.substring(0, eqIdx);
        inlineValue = token.substring(eqIdx + 1);
      }

      switch (flag) {
        case '--runs':
          runs = _parsePositiveInt(flag, nextValue(flag, inlineValue), min: 1);
        case '--warmup':
          warmup = _parsePositiveInt(
            flag,
            nextValue(flag, inlineValue),
            min: 0,
          );
        case '-d':
        case '--device':
          deviceId = nextValue(flag, inlineValue);
        case '--release':
          _disallowInline(flag, inlineValue);
          buildMode = ColdStartBuildMode.release;
        case '--profile':
          _disallowInline(flag, inlineValue);
          buildMode = ColdStartBuildMode.profile;
        case '--debug':
          _disallowInline(flag, inlineValue);
          buildMode = ColdStartBuildMode.debug;
        case '--mode':
          runMode = _parseRunMode(nextValue(flag, inlineValue));
        case '--flavor':
          flavor = nextValue(flag, inlineValue);
        case '-t':
        case '--target':
          target = nextValue(flag, inlineValue);
        case '--dart-define':
          dartDefines.add(nextValue(flag, inlineValue));
        case '--no-build':
          _disallowInline(flag, inlineValue);
          noBuild = true;
        case '--no-install':
          _disallowInline(flag, inlineValue);
          noInstall = true;
        case '--apk':
          apkPath = nextValue(flag, inlineValue);
          noBuild = true;
        case '--package':
          packageName = nextValue(flag, inlineValue);
        case '--activity':
          activityName = nextValue(flag, inlineValue);
        case '--before':
          beforeApkPath = nextValue(flag, inlineValue);
        case '--after':
          afterApkPath = nextValue(flag, inlineValue);
        case '--before-package':
          beforePackageName = nextValue(flag, inlineValue);
        case '--after-package':
          afterPackageName = nextValue(flag, inlineValue);
        case '--before-activity':
          beforeActivityName = nextValue(flag, inlineValue);
        case '--after-activity':
          afterActivityName = nextValue(flag, inlineValue);
        case '--before-label':
          beforeLabel = nextValue(flag, inlineValue);
        case '--after-label':
          afterLabel = nextValue(flag, inlineValue);
        case '--subtitle':
          subtitle = nextValue(flag, inlineValue);
        case '--lang':
          try {
            language = parseComparisonLanguage(nextValue(flag, inlineValue));
          } on FormatException catch (e) {
            throw CliUsageException(e.message);
          }
        case '--filmstrip':
          _disallowInline(flag, inlineValue);
          filmstrip = true;
        case '--no-filmstrip':
          _disallowInline(flag, inlineValue);
          filmstrip = false;
        case '--record-seconds':
          recordSeconds = _parsePositiveDouble(
            flag,
            nextValue(flag, inlineValue),
            min: 1.0,
          );
        case '--frame-interval':
          frameIntervalSeconds = _parsePositiveDouble(
            flag,
            nextValue(flag, inlineValue),
            min: 0.1,
          );
        case '--wait-for':
          waitFor = _parseWaitFor(nextValue(flag, inlineValue));
        case '--ttfd-timeout':
          ttfdTimeoutSeconds = _parsePositiveInt(
            flag,
            nextValue(flag, inlineValue),
            min: 1,
          );
        case '--timeout':
          timeoutSeconds = _parsePositiveInt(
            flag,
            nextValue(flag, inlineValue),
            min: 1,
          );
        case '--clear-data':
          _disallowInline(flag, inlineValue);
          clearData = true;
        case '-o':
        case '--output':
          outputPath = nextValue(flag, inlineValue);
        case '--json-output':
          jsonOutputPath = nextValue(flag, inlineValue);
        case '--title':
          title = nextValue(flag, inlineValue);
        case '--baseline':
          baselinePath = nextValue(flag, inlineValue);
        case '--budget':
          budgetPath = nextValue(flag, inlineValue);
        case '--budget-stat':
          try {
            budgetStat = parseMetricStat(nextValue(flag, inlineValue));
            hasExplicitBudgetStat = true;
          } on FormatException catch (e) {
            throw CliUsageException(e.message);
          }
        case '--budget-pre-main':
          budgetPreMainMs = _parseNonNegativeDouble(
            flag,
            nextValue(flag, inlineValue),
          );
        case '--budget-ttid':
          budgetTtidMs = _parseNonNegativeDouble(
            flag,
            nextValue(flag, inlineValue),
          );
        case '--budget-ttfd':
          budgetTtfdMs = _parseNonNegativeDouble(
            flag,
            nextValue(flag, inlineValue),
          );
        case '--budget-cold-ttid':
          budgetColdTtidMs = _parseNonNegativeDouble(
            flag,
            nextValue(flag, inlineValue),
          );
        case '--budget-cold-ttfd':
          budgetColdTtfdMs = _parseNonNegativeDouble(
            flag,
            nextValue(flag, inlineValue),
          );
        case '--budget-os-total':
          budgetOsTotalMs = _parseNonNegativeDouble(
            flag,
            nextValue(flag, inlineValue),
          );
        case '--budget-span':
          final raw = nextValue(flag, inlineValue);
          final sep = raw.indexOf('=');
          if (sep <= 0 || sep == raw.length - 1) {
            throw CliUsageException(
              'Invalid --budget-span "$raw". Expected format: name=ms (e.g. firebase_init=150).',
            );
          }
          final spanName = raw.substring(0, sep).trim();
          final spanMs = _parseNonNegativeDouble(
            flag,
            raw.substring(sep + 1).trim(),
          );
          if (spanName.isEmpty) {
            throw CliUsageException('Span name cannot be empty in $flag.');
          }
          budgetSpanMs[spanName] = spanMs;
        case '--no-spans':
          _disallowInline(flag, inlineValue);
          noSpans = true;
        case '--open':
          _disallowInline(flag, inlineValue);
          openInBrowser = true;
        case '--no-open':
          _disallowInline(flag, inlineValue);
          openInBrowser = false;
        case '--project-dir':
          projectDir = nextValue(flag, inlineValue);
        case '--verbose':
          _disallowInline(flag, inlineValue);
          verbose = true;
        default:
          throw CliUsageException('Unknown option "$flag".');
      }
      index++;
    }

    if (command == CliCommand.report &&
        (inputPath == null || inputPath.trim().isEmpty)) {
      throw const CliUsageException(
        'Missing input JSON path. Usage: dart run cold_start_tracer report <input.json>',
      );
    }

    if (command == CliCommand.compare) {
      final hasOfflinePair = inputPath != null || secondInputPath != null;
      final hasApkInputs = beforeApkPath != null || afterApkPath != null;
      final hasPkgInputs =
          beforePackageName != null || afterPackageName != null;

      if (hasOfflinePair) {
        if (inputPath == null || secondInputPath == null) {
          throw const CliUsageException(
            'Offline compare requires two JSON paths: '
            'dart run cold_start_tracer compare <before.json> <after.json>',
          );
        }
      } else if (hasPkgInputs) {
        if (beforePackageName == null || afterPackageName == null) {
          throw const CliUsageException(
            'Package compare requires both --before-package and --after-package.',
          );
        }
      } else if (!hasApkInputs) {
        throw const CliUsageException(
          'Missing compare inputs. Pass either:\n'
          '  --before <old.apk> [--after <new.apk>]\n'
          '  --before-package <pkgA> --after-package <pkgB>\n'
          '  <before.json> <after.json>',
        );
      } else if (beforeApkPath == null) {
        throw const CliUsageException(
          'APK compare requires --before <old.apk> (with optional --after <new.apk>).',
        );
      }
    }

    return CliOptions(
      command: command,
      inputPath: inputPath,
      secondInputPath: secondInputPath,
      runs: runs,
      warmup: warmup,
      deviceId: deviceId,
      buildMode: buildMode,
      runMode: runMode,
      flavor: flavor,
      target: target,
      dartDefines: List<String>.unmodifiable(dartDefines),
      noBuild: noBuild,
      noInstall: noInstall,
      apkPath: apkPath,
      packageName: packageName,
      activityName: activityName,
      beforeApkPath: beforeApkPath,
      afterApkPath: afterApkPath,
      beforePackageName: beforePackageName,
      afterPackageName: afterPackageName,
      beforeActivityName: beforeActivityName,
      afterActivityName: afterActivityName,
      beforeLabel: beforeLabel,
      afterLabel: afterLabel,
      subtitle: subtitle,
      language: language,
      filmstrip: filmstrip,
      recordSeconds: recordSeconds,
      frameIntervalSeconds: frameIntervalSeconds,
      waitFor: waitFor,
      ttfdTimeoutSeconds: ttfdTimeoutSeconds,
      timeoutSeconds: timeoutSeconds,
      clearData: clearData,
      outputPath: outputPath,
      jsonOutputPath: jsonOutputPath,
      title: title,
      baselinePath: baselinePath,
      budgetPath: budgetPath,
      budgetStat: budgetStat,
      hasExplicitBudgetStat: hasExplicitBudgetStat,
      budgetPreMainMs: budgetPreMainMs,
      budgetTtidMs: budgetTtidMs,
      budgetTtfdMs: budgetTtfdMs,
      budgetColdTtidMs: budgetColdTtidMs,
      budgetColdTtfdMs: budgetColdTtfdMs,
      budgetOsTotalMs: budgetOsTotalMs,
      budgetSpanMs: Map<String, double>.unmodifiable(budgetSpanMs),
      noSpans: noSpans,
      openInBrowser: openInBrowser,
      projectDir: projectDir,
      verbose: verbose,
    );
  }

  static void _disallowInline(String flag, String? inlineValue) {
    if (inlineValue != null) {
      throw CliUsageException('Flag "$flag" does not take a value.');
    }
  }

  static int _parsePositiveInt(String flag, String raw, {required int min}) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < min) {
      throw CliUsageException(
        'Invalid value "$raw" for $flag. Expected integer >= $min.',
      );
    }
    return parsed;
  }

  static double _parseNonNegativeDouble(String flag, String raw) {
    final parsed = double.tryParse(raw.trim());
    if (parsed == null || parsed.isNaN || parsed.isInfinite || parsed < 0) {
      throw CliUsageException(
        'Invalid value "$raw" for $flag. Expected non-negative number in ms.',
      );
    }
    return parsed;
  }

  static double _parsePositiveDouble(
    String flag,
    String raw, {
    required double min,
  }) {
    final parsed = double.tryParse(raw.trim());
    if (parsed == null || parsed.isNaN || parsed.isInfinite || parsed < min) {
      throw CliUsageException(
        'Invalid value "$raw" for $flag. Expected number >= $min.',
      );
    }
    return parsed;
  }

  static CliRunMode _parseRunMode(String raw) {
    final norm = raw.trim().toLowerCase();
    for (final value in CliRunMode.values) {
      if (value.name == norm) return value;
    }
    throw CliUsageException(
      'Invalid --mode "$raw". Expected one of: auto, full, basic.',
    );
  }

  static CliWaitFor _parseWaitFor(String raw) {
    final norm = raw.trim().toLowerCase();
    for (final value in CliWaitFor.values) {
      if (value.name == norm) return value;
    }
    throw CliUsageException(
      'Invalid --wait-for "$raw". Expected one of: auto, ttfd, ttid.',
    );
  }
}
