import 'dart:convert';
import 'dart:io';

/// Summarizes several `build/scroll_perf.json` runs by median.
///
/// Usage (from `example/`):
///
/// ```sh
/// dart tool/summarize_perf_runs.dart build/run1.json build/run2.json build/run3.json
/// ```
///
/// Each scenario reports the median across runs of the steady and jump
/// stats for the synchronous `jumpTo` work, the following pump, and their
/// total. Compare runs from the same machine, revision, and configuration;
/// alternate baseline and candidate runs when results drift.
void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: dart tool/summarize_perf_runs.dart <run.json>...');
    exitCode = 64;
    return;
  }
  final runs = [
    for (final path in args)
      _asMap(jsonDecode(File(path).readAsStringSync())) ?? <String, Object?>{},
  ];
  final scenarios = <String>{
    for (final run in runs)
      for (final key in run.keys)
        if (key != 'meta') key,
  }.toList()..sort();

  double? median(List<double> values) {
    if (values.isEmpty) return null;
    values.sort();
    final middle = values.length ~/ 2;
    return values.length.isOdd
        ? values[middle]
        : (values[middle - 1] + values[middle]) / 2;
  }

  String cell(double? value) =>
      value == null ? '-' : value.toStringAsFixed(2).padLeft(8);

  stdout.writeln('scenario\tsection\tmetric\tavg\tp90\tmax\truns\traster');

  for (final scenario in scenarios) {
    final entries = [for (final run in runs) ?_asMap(run[scenario])];
    for (final section in ['steady', 'jumps']) {
      for (final metric in ['sync', 'pump', 'total']) {
        final stats = <Map<String, Object?>>[];
        for (final entry in entries) {
          final stat = _asMap(_asMap(_asMap(entry[section])?[metric]));
          if (stat != null) stats.add(stat);
        }
        double? pick(String name) => median([
          for (final stat in stats)
            if (stat[name] case final num value) value.toDouble(),
        ]);
        stdout.writeln(
          '$scenario\t$section\t$metric\t'
          '${cell(pick('avg'))}\t${cell(pick('p90'))}\t${cell(pick('max'))}\t'
          '${stats.length}\t-',
        );
      }
    }
    final raster = <Map<String, Object?>>[];
    for (final entry in entries) {
      final stat = _asMap(entry['raster']);
      if (stat != null) raster.add(stat);
    }
    final rasterSamples = median([
      for (final stat in raster)
        if (stat['samples'] case final num value) value.toDouble(),
    ]);
    stdout.writeln(
      '$scenario\traster\tsamples\t-\t-\t-\t${entries.length}\t'
      '${rasterSamples ?? '-'}',
    );
  }
}

Map<String, Object?>? _asMap(Object? value) =>
    value is Map ? value.cast<String, Object?>() : null;
