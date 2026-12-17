import 'dart:async';
import 'dart:io';

import 'package:cold_start_tracer/src/cli/cli_runner.dart';

Future<void> main(List<String> args) async {
  final runner = CliRunner();
  StreamSubscription<ProcessSignal>? sigintSub;
  if (!Platform.isWindows) {
    sigintSub = ProcessSignal.sigint.watch().listen((_) async {
      await runner.cancel();
      exit(130);
    });
  }

  try {
    exitCode = await runner.run(args);
  } finally {
    await sigintSub?.cancel();
  }
}
