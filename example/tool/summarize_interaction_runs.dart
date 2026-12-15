import 'dart:convert';
import 'dart:io';

/// Summarizes several `build/interaction_profile.json` runs by median.
///
/// Usage (from `example/`):
///
/// ```sh
/// dart tool/summarize_interaction_runs.dart build/interaction_runs/*.json
/// ```
///
/// Every sample set (a map with `samples` and `p50`) found in any scenario is
/// reported as the median across runs of its avg, p50, p90 and max, with the
/// worst count above the 8.33 and 16.67 ms budgets. Compare runs from the
/// same machine and configuration only; the run metadata is printed first so
/// mixed revisions or hardware are visible.
void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'usage: dart tool/summarize_interaction_runs.dart <run.json>...',
    );
    exitCode = 64;
    return;
  }
  final runs = [
    for (final path in args)
      if (jsonDecode(File(path).readAsStringSync())
          case final Map<String, Object?> run)
        run,
  ];
  for (final run in runs) {
    final meta = run['meta'];
    if (meta is Map) {
      stdout.writeln(
        '# ${meta['runLabel']} revision=${meta['revision']} '
        'hardware=${meta['hardware']} at ${meta['timestamp']}',
      );
    }
  }
  final series = <String, List<Map<String, Object?>>>{};
  for (final run in runs) {
    _collect(run, '', series);
  }
  stdout.writeln('series\truns\tsamples\tavg\tp50\tp90\tmax\tover16_67');
  for (final name in series.keys.toList()..sort()) {
    final stats = series[name]!;
    double? pick(String key) => _median([
      for (final stat in stats)
        if (stat[key] case final num value) value.toDouble(),
    ]);
    final over = [
      for (final stat in stats)
        if (stat['over16_67'] case final num value) value.toInt(),
    ];
    stdout.writeln(
      '$name\t${stats.length}\t${stats.first['samples']}\t'
      '${_cell(pick('avg'))}\t${_cell(pick('p50'))}\t${_cell(pick('p90'))}\t'
      '${_cell(pick('max'))}\t'
      '${over.isEmpty ? '-' : over.reduce((a, b) => a > b ? a : b)}',
    );
  }
}

void _collect(
  Object? node,
  String path,
  Map<String, List<Map<String, Object?>>> series,
) {
  if (node is! Map) return;
  if (node['samples'] is num && node.containsKey('p50')) {
    series.putIfAbsent(path, () => []).add(node.cast<String, Object?>());
    return;
  }
  for (final entry in node.entries) {
    if (path.isEmpty && entry.key == 'meta') continue;
    final key = '${entry.key}';
    _collect(entry.value, path.isEmpty ? key : '$path.$key', series);
  }
}

double? _median(List<double> values) {
  if (values.isEmpty) return null;
  values.sort();
  final middle = values.length ~/ 2;
  return values.length.isOdd
      ? values[middle]
      : (values[middle - 1] + values[middle]) / 2;
}

String _cell(double? value) =>
    value == null ? '-' : value.toStringAsFixed(2).padLeft(8);
