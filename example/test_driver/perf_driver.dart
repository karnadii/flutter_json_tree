import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

/// Writes the scroll benchmark results to `build/scroll_perf.json`.
Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    await Directory('build').create(recursive: true);
    await File('build/scroll_perf.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  },
);
