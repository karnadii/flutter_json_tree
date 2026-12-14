import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

/// Writes the interaction profile results to
/// `build/interaction_profile.json` (ignored build output).
Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    await Directory('build').create(recursive: true);
    await File('build/interaction_profile.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  },
);
