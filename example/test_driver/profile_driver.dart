import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

/// Aggregates timeline event durations by name per scenario into
/// `build/scroll_profile.txt` (top 40 by total self-inclusive time).
Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    final out = StringBuffer();
    for (final entry in data.entries) {
      final events =
          ((entry.value as Map<String, dynamic>)['traceEvents'] as List)
              .cast<Map<String, dynamic>>();
      final open = <String, List<int>>{};
      final total = <String, int>{};
      final count = <String, int>{};
      for (final e in events) {
        final name = e['name'] as String? ?? '?';
        final ts = (e['ts'] as num?)?.toInt() ?? 0;
        final key = '${e['tid']}|$name';
        switch (e['ph']) {
          case 'B':
            (open[key] ??= []).add(ts);
          case 'E':
            final stack = open[key];
            if (stack == null || stack.isEmpty) break;
            final start = stack.removeLast();
            total[name] = (total[name] ?? 0) + ts - start;
            count[name] = (count[name] ?? 0) + 1;
          case 'X':
            total[name] =
                (total[name] ?? 0) + ((e['dur'] as num?)?.toInt() ?? 0);
            count[name] = (count[name] ?? 0) + 1;
        }
      }
      final sorted = total.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      out.writeln('== ${entry.key}');
      for (final e in sorted.take(45)) {
        out.writeln(
          '${(e.value / 1000).toStringAsFixed(1).padLeft(9)} ms  '
          '${count[e.key].toString().padLeft(6)}x  ${e.key}',
        );
      }
    }
    await Directory('build').create(recursive: true);
    await File('build/scroll_profile.txt').writeAsString(out.toString());
    stdout.write(out);
  },
);
