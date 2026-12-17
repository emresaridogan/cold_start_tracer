import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../export/cold_start_benchmark_report.dart';

/// Parsed package and launch activity extracted from an APK or Gradle project.
final class AndroidAppIdentity {
  /// Creates an app identity pair.
  const AndroidAppIdentity({this.packageName, this.activityName});

  /// Android `applicationId` / package name.
  final String? packageName;

  /// Launchable activity class name (full or `.MainActivity` shorthand).
  final String? activityName;

  /// Combines [packageName] and [activityName] into an `am start -n` component.
  String? get componentName {
    final pkg = packageName;
    final act = activityName;
    if (pkg == null || pkg.isEmpty || act == null || act.isEmpty) return null;
    if (act.contains('/')) return act;
    return '$pkg/$act';
  }
}

/// Best-effort Git metadata from the project repository.
final class GitMetadata {
  /// Creates git metadata.
  const GitMetadata({this.branch, this.commit, this.isDirty = false});

  /// Current branch name.
  final String? branch;

  /// Short commit hash.
  final String? commit;

  /// Whether the working tree has uncommitted changes.
  final bool isDirty;
}

/// Exception thrown when building or inspecting the Android project fails.
final class AndroidProjectException implements Exception {
  /// Creates a project error.
  const AndroidProjectException(this.message);

  /// Error message.
  final String message;

  @override
  String toString() => message;
}

/// Flutter APK builder and Android project/APK metadata inspector.
final class AndroidProjectTools {
  /// Creates project tools bound to [projectDir].
  AndroidProjectTools({required this.projectDir, this.verbose = false});

  /// Root directory of the Flutter project.
  final String projectDir;

  /// Whether to mirror build stdout/stderr lines.
  final bool verbose;

  /// Builds the Android APK with `--dart-define=COLD_START_TRACER_CLI=true`
  /// (unless [injectCliDefine] is false) and returns the built APK path.
  Future<String> buildApk({
    required ColdStartBuildMode buildMode,
    String? flavor,
    String? target,
    List<String> dartDefines = const <String>[],
    bool injectCliDefine = true,
    void Function(String line)? onLog,
  }) async {
    final modeFlag = switch (buildMode) {
      ColdStartBuildMode.release => '--release',
      ColdStartBuildMode.profile => '--profile',
      ColdStartBuildMode.debug => '--debug',
      ColdStartBuildMode.unknown => '--release',
    };

    final args = <String>[
      'build',
      'apk',
      modeFlag,
      if (flavor != null && flavor.isNotEmpty) ...<String>['--flavor', flavor],
      if (target != null && target.isNotEmpty) ...<String>['-t', target],
      if (injectCliDefine) '--dart-define=COLD_START_TRACER_CLI=true',
      for (final def in dartDefines) '--dart-define=$def',
    ];

    final Process process;
    try {
      process = await Process.start(
        Platform.isWindows ? 'flutter.bat' : 'flutter',
        args,
        workingDirectory: projectDir,
      );
    } on ProcessException catch (e) {
      throw AndroidProjectException(
        'Failed to start "flutter ${args.join(' ')}": ${e.message}.',
      );
    }

    final stdoutLines = <String>[];
    final stderrLines = <String>[];

    final outDone =
        process.stdout
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .listen((line) {
              stdoutLines.add(line);
              if (verbose) onLog?.call(line);
            })
            .asFuture<void>();

    final errDone =
        process.stderr
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .listen((line) {
              stderrLines.add(line);
              if (verbose) onLog?.call(line);
            })
            .asFuture<void>();

    final exitCode = await process.exitCode;
    await Future.wait(<Future<void>>[outDone, errDone]);

    if (exitCode != 0) {
      final tail = <String>[
        ...stderrLines,
        if (stderrLines.isEmpty) ...stdoutLines,
      ];
      final excerpt = tail.length > 25 ? tail.sublist(tail.length - 25) : tail;
      throw AndroidProjectException(
        'flutter ${args.join(' ')} failed (exit $exitCode):\n'
        '${excerpt.join('\n')}',
      );
    }

    final parsedPath = parseFlutterBuildApkPath(stdoutLines.join('\n'));
    if (parsedPath != null) {
      final candidate = _resolveRelative(parsedPath);
      if (File(candidate).existsSync()) return candidate;
    }

    final fallback = _findFallbackApk(buildMode: buildMode, flavor: flavor);
    if (fallback != null) return fallback;

    throw const AndroidProjectException(
      'flutter build apk succeeded but no APK file was found. '
      'Pass --apk <path> explicitly.',
    );
  }

  /// Inspects [apkPath] using `aapt2` or `aapt` if available in Android SDK.
  Future<AndroidAppIdentity> inspectApk(String apkPath) async {
    final tool = findAaptExecutable();
    if (tool == null) return const AndroidAppIdentity();
    try {
      final result = await Process.run(tool, <String>[
        'dump',
        'badging',
        apkPath,
      ]);
      if (result.exitCode != 0) return const AndroidAppIdentity();
      return parseAapt2Badging(result.stdout.toString());
    } on ProcessException {
      return const AndroidAppIdentity();
    }
  }

  /// Inspects `android/app/build.gradle(.kts)` and `AndroidManifest.xml`.
  AndroidAppIdentity inspectGradleProject({String? flavor}) {
    String? packageName;
    for (final name in const <String>['build.gradle.kts', 'build.gradle']) {
      final file = File(
        '$projectDir${Platform.pathSeparator}android'
        '${Platform.pathSeparator}app${Platform.pathSeparator}$name',
      );
      if (file.existsSync()) {
        packageName = parseGradleApplicationId(
          file.readAsStringSync(),
          flavor: flavor,
        );
        if (packageName != null) break;
      }
    }

    String? activityName;
    final manifest = File(
      '$projectDir${Platform.pathSeparator}android'
      '${Platform.pathSeparator}app${Platform.pathSeparator}src'
      '${Platform.pathSeparator}main${Platform.pathSeparator}AndroidManifest.xml',
    );
    if (manifest.existsSync()) {
      activityName = parseManifestLauncherActivity(manifest.readAsStringSync());
    }

    return AndroidAppIdentity(
      packageName: packageName,
      activityName: activityName,
    );
  }

  /// Reads best-effort git branch/commit/dirty state.
  Future<GitMetadata> readGitMetadata() async {
    try {
      final branchRes = await Process.run('git', const <String>[
        'rev-parse',
        '--abbrev-ref',
        'HEAD',
      ], workingDirectory: projectDir);
      final commitRes = await Process.run('git', const <String>[
        'rev-parse',
        '--short',
        'HEAD',
      ], workingDirectory: projectDir);
      if (commitRes.exitCode != 0) return const GitMetadata();
      final statusRes = await Process.run('git', const <String>[
        'status',
        '--porcelain',
      ], workingDirectory: projectDir);
      final branch =
          branchRes.exitCode == 0 ? branchRes.stdout.toString().trim() : null;
      final commit = commitRes.stdout.toString().trim();
      final isDirty =
          statusRes.exitCode == 0 &&
          statusRes.stdout.toString().trim().isNotEmpty;
      return GitMetadata(
        branch: (branch == null || branch.isEmpty) ? null : branch,
        commit: commit.isEmpty ? null : commit,
        isDirty: isDirty,
      );
    } on ProcessException {
      return const GitMetadata();
    }
  }

  String _resolveRelative(String path) {
    final file = File(path);
    if (file.isAbsolute) return path;
    return '$projectDir${Platform.pathSeparator}$path';
  }

  String? _findFallbackApk({
    required ColdStartBuildMode buildMode,
    String? flavor,
  }) {
    final modeName = switch (buildMode) {
      ColdStartBuildMode.release => 'release',
      ColdStartBuildMode.profile => 'profile',
      ColdStartBuildMode.debug => 'debug',
      ColdStartBuildMode.unknown => 'release',
    };
    final sep = Platform.pathSeparator;
    final dir = Directory(
      '$projectDir${sep}build${sep}app${sep}outputs${sep}flutter-apk',
    );
    if (!dir.existsSync()) return null;

    final expectedName =
        (flavor != null && flavor.isNotEmpty)
            ? 'app-${flavor.toLowerCase()}-$modeName.apk'
            : 'app-$modeName.apk';
    final exact = File('${dir.path}$sep$expectedName');
    if (exact.existsSync()) return exact.path;

    final apks =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.apk'))
            .toList()
          ..sort(
            (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
          );
    return apks.isEmpty ? null : apks.first.path;
  }

  /// Locates `aapt2` or `aapt` under `$ANDROID_HOME/build-tools/` if present.
  static String? findAaptExecutable() {
    final env = Platform.environment;
    final sdkRoot = env['ANDROID_HOME'] ?? env['ANDROID_SDK_ROOT'];
    final ext = Platform.isWindows ? '.exe' : '';
    if (sdkRoot != null && sdkRoot.isNotEmpty) {
      final buildTools = Directory(
        '$sdkRoot${Platform.pathSeparator}build-tools',
      );
      if (buildTools.existsSync()) {
        final versions =
            buildTools.listSync().whereType<Directory>().toList()
              ..sort((a, b) => b.path.compareTo(a.path));
        for (final dir in versions) {
          for (final binary in <String>['aapt2$ext', 'aapt$ext']) {
            final candidate = File(
              '${dir.path}${Platform.pathSeparator}$binary',
            );
            if (candidate.existsSync()) return candidate.path;
          }
        }
      }
    }
    return null;
  }
}

/// Extracts the built APK path from `flutter build apk` stdout.
String? parseFlutterBuildApkPath(String stdout) {
  final match = RegExp(r'Built\s+(\S+\.apk)\b').firstMatch(stdout);
  return match?.group(1);
}

/// Parses `aapt2 dump badging <apk>` output for package and launchable activity.
AndroidAppIdentity parseAapt2Badging(String output) {
  final pkgMatch = RegExp(r"package:\s+name='([^']+)'").firstMatch(output);
  final actMatch = RegExp(
    r"launchable-activity:\s+name='([^']+)'",
  ).firstMatch(output);
  return AndroidAppIdentity(
    packageName: pkgMatch?.group(1),
    activityName: actMatch?.group(1),
  );
}

/// Parses `applicationId` (and optional flavor `applicationIdSuffix`) from
/// `android/app/build.gradle` or `android/app/build.gradle.kts`.
String? parseGradleApplicationId(String content, {String? flavor}) {
  final baseMatch = RegExp(
    r'''applicationId\s*=?\s*["']([^"']+)["']''',
  ).firstMatch(content);
  final baseId = baseMatch?.group(1);
  if (baseId == null || flavor == null || flavor.trim().isEmpty) {
    return baseId;
  }

  // Best-effort lookup for flavor block overrides or suffixes.
  final escapedFlavor = RegExp.escape(flavor.trim());
  final blockPattern = RegExp(
    '(?:create\\(["\']$escapedFlavor["\']\\)|\\b$escapedFlavor\\b)\\s*\\{([^{}]*)\\}',
    multiLine: true,
  );
  final blockMatch = blockPattern.firstMatch(content);
  if (blockMatch == null) return baseId;
  final body = blockMatch.group(1)!;

  final overrideId = RegExp(
    r'''applicationId\s*=?\s*["']([^"']+)["']''',
  ).firstMatch(body)?.group(1);
  if (overrideId != null) return overrideId;

  final suffix = RegExp(
    r'''applicationIdSuffix\s*=?\s*["']([^"']+)["']''',
  ).firstMatch(body)?.group(1);
  if (suffix != null) return '$baseId$suffix';

  return baseId;
}

/// Parses `AndroidManifest.xml` to locate the activity with MAIN + LAUNCHER.
String? parseManifestLauncherActivity(String xml) {
  final stripped = xml.replaceAll(
    RegExp(r'''<activity\b(?:"[^"]*"|'[^']*'|[^>"'])*/>'''),
    '',
  );
  final activityPattern = RegExp(
    r'''<activity\b((?:"[^"]*"|'[^']*'|[^>"'])*)>([\s\S]*?)</activity>''',
    multiLine: true,
  );
  for (final match in activityPattern.allMatches(stripped)) {
    final attrs = match.group(1) ?? '';
    final body = match.group(2) ?? '';
    if (!body.contains('android.intent.action.MAIN') ||
        !body.contains('android.intent.category.LAUNCHER')) {
      continue;
    }
    final nameMatch = RegExp(
      r'''android:name\s*=\s*["']([^"']+)["']''',
    ).firstMatch(attrs);
    if (nameMatch != null) return nameMatch.group(1);
  }
  return null;
}
