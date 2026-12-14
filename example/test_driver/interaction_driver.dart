import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

/// Writes the interaction profile results to
/// `build/interaction_profile.json` (ignored build output).
///
/// The driver runs on the host, so it adds what the app cannot see: the git
/// revision (suffixed `+dirty` with uncommitted changes), Flutter version
/// and hardware. When `RUN_LABEL` is set in the environment the same result
/// is also saved as `build/interaction_runs/<label>.json` so several runs can
/// be summarized with `dart tool/summarize_interaction_runs.dart`.
Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    final meta = <String, Object?>{
      ...?(data['meta'] as Map<String, Object?>?),
      'revision':
          _git(['rev-parse', '--short', 'HEAD']) +
          (_git(['status', '--porcelain', '--untracked-files=no']).isEmpty
              ? ''
              : '+dirty'),
      'flutter': _run('flutter', ['--version', '--machine']),
      'hardware': _hardware(),
    };
    final result = <String, Object?>{...data, 'meta': meta};
    final text = const JsonEncoder.withIndent('  ').convert(result);
    await Directory('build').create(recursive: true);
    await File('build/interaction_profile.json').writeAsString(text);
    final label = Platform.environment['RUN_LABEL'];
    if (label != null && label.isNotEmpty) {
      await Directory('build/interaction_runs').create(recursive: true);
      await File('build/interaction_runs/$label.json').writeAsString(text);
    }
  },
);

String _run(String executable, List<String> arguments) {
  try {
    final result = Process.runSync(executable, arguments);
    return result.exitCode == 0 ? (result.stdout as String).trim() : 'unknown';
  } on ProcessException {
    return 'unknown';
  }
}

String _git(List<String> arguments) => _run('git', arguments);

String _hardware() {
  if (!Platform.isMacOS) return Platform.operatingSystemVersion;
  final cpu = _run('sysctl', ['-n', 'machdep.cpu.brand_string']);
  final model = _run('sysctl', ['-n', 'hw.model']);
  final memory = _run('sysctl', ['-n', 'hw.memsize']);
  final cores = _run('sysctl', ['-n', 'hw.ncpu']);
  return '$model, $cpu, $cores logical cores, $memory bytes memory';
}
