/// Runs the memory measurement harness with the Dart VM service enabled.
///
/// `flutter test` only exposes the VM service in `--start-paused` mode, so
/// this runner starts the harness paused, reads the service URI from the
/// output, resumes it, and streams the harness output. Everything it prints
/// comes from `memory_profile_test.dart`.
///
/// Usage (from the package root):
///
/// ```sh
/// dart benchmark/run_memory_profile.dart
/// ```
///
/// The harness measures Dart heap usage through the VM service; no Flutter
/// app is built and no macOS integration target is used.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'vm_service_client.dart';

Future<void> main(List<String> args) async {
  final watch = Stopwatch()..start();
  final target = args.isEmpty
      ? 'benchmark/memory_profile_test.dart'
      : args.first;
  final flutter = Platform.environment['FLUTTER_ROOT'] == null
      ? 'flutter'
      : '${Platform.environment['FLUTTER_ROOT']}/bin/flutter';
  final process = await Process.start(flutter, <String>[
    'test',
    '--start-paused',
    target,
  ], workingDirectory: Directory.current.path);
  final serviceUriPattern = RegExp(r'http://127\.0\.0\.1:\d+/\S+?=/');
  var resumed = false;

  /// Resumes the paused test isolate.
  ///
  /// The service can be reachable a moment before it accepts `resume`, so
  /// every attempt re-reads the isolate state and only resumes isolates that
  /// are actually paused.
  Future<void> resume(Uri serviceUri) async {
    for (var attempt = 1; attempt <= 10; attempt++) {
      VmServiceClient? client;
      try {
        client = await VmServiceClient.connect(
          serviceUri,
          timeout: const Duration(seconds: 5),
        );
        var paused = 0;
        for (final isolateId in await client.isolateIds()) {
          final isolate = await client.call('getIsolate', <String, Object?>{
            'isolateId': isolateId,
          });
          final pauseEvent = (isolate['pauseEvent'] as Map?)
              ?.cast<String, Object?>();
          final kind = pauseEvent?['kind'] as String? ?? '';
          if (!kind.startsWith('Pause')) continue;
          paused++;
          await client.call('resume', <String, Object?>{
            'isolateId': isolateId,
          });
        }
        if (paused > 0) {
          stdout.writeln(
            '[runner] resumed $target at $serviceUri '
            '(+${watch.elapsedMilliseconds}ms)',
          );
          return;
        }
        if (attempt > 1) {
          stdout.writeln(
            '[runner] no paused isolate left; continuing '
            '(+${watch.elapsedMilliseconds}ms)',
          );
          return;
        }
      } on Object catch (error) {
        stderr.writeln('[runner] resume attempt $attempt failed: $error');
      } finally {
        await client?.close();
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    stderr.writeln('[runner] could not resume $target; stopping it');
    process.kill();
  }

  final stdoutDone = process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen((line) {
        stdout.writeln(line);
        if (resumed) return;
        final match = serviceUriPattern.firstMatch(line);
        if (match == null) return;
        resumed = true;
        unawaited(
          resume(Uri.parse(match.group(0)!)).catchError((Object error) {
            stderr.writeln('[runner] resume failed: $error');
            process.kill();
          }),
        );
      })
      .asFuture<void>();
  final stderrDone = process.stderr
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen(stderr.writeln)
      .asFuture<void>();

  final exitCode = await process.exitCode;
  await Future.wait<void>(<Future<void>>[stdoutDone, stderrDone]);
  if (!resumed) {
    stderr.writeln(
      '[runner] never saw a VM service URI; was the harness paused?',
    );
  }
  exit(exitCode);
}
