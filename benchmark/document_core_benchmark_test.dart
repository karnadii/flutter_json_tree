import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';

/// ~11 nodes per record, same shape as large_json_benchmark_test.dart.
List<Map<String, Object?>> _buildData(int items) {
  return List.generate(
    items,
    (i) => {
      'id': i,
      'label': 'Item #$i',
      'type': i.isEven ? 'even' : 'odd',
      'data': {
        'value': i * 100,
        'flag': i % 10 == 0,
        'needle': i == items - 1 ? 'needle' : 'haystack',
      },
    },
  );
}

({double avgMs, double minMs}) _timed(int iterations, void Function(int) run) {
  var totalUs = 0;
  var minUs = 1 << 62;
  for (var i = 0; i < iterations; i++) {
    final watch = Stopwatch()..start();
    run(i);
    watch.stop();
    totalUs += watch.elapsedMicroseconds;
    if (watch.elapsedMicroseconds < minUs) minUs = watch.elapsedMicroseconds;
  }
  return (avgMs: totalUs / iterations / 1000, minMs: minUs / 1000);
}

JsonDocument _parseAny(
  Object? data, {
  int maxDepth = kMaxJsonDepth,
  int maxNodes = kMaxJsonNodes,
  bool parseNestedJsonStrings = false,
  int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
}) => data is String
    ? JsonDocument.parse(
        data,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
        parseNestedJsonStrings: parseNestedJsonStrings,
        nestedJsonStringMaxLength: nestedJsonStringMaxLength,
      )
    : JsonDocument.fromValue(
        data,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
        parseNestedJsonStrings: parseNestedJsonStrings,
        nestedJsonStringMaxLength: nestedJsonStringMaxLength,
      );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('document core edit timing: raw vs controller 0/1/2 sessions', () {
    const items = 30_000;
    const iterations = 20;
    final document = _parseAny(_buildData(items));
    // Leaf ids spread across the document.
    final allValues = [
      for (final node in document.nodes)
        if (node.key == 'value') node.id,
    ];
    final leafIds = [
      for (var i = 0; i < iterations; i++)
        allValues[i * allValues.length ~/ iterations],
    ];
    expect(leafIds, hasLength(iterations));

    // Warm up + raw JsonDocument edit baseline (no controller involved).
    document.setValue(leafIds.first, -1);
    final raw = _timed(
      iterations,
      (i) => document.setValue(leafIds[i % leafIds.length], i),
    );
    // ignore: avoid_print
    print(
      'rawApplyEdit nodes=${document.length} '
      'avg=${raw.avgMs.toStringAsFixed(2)}ms min=${raw.minMs.toStringAsFixed(2)}ms',
    );

    double? zeroSessionMinMs;
    for (final sessionCount in [0, 1, 2]) {
      final controller = JsonDocumentController()..setDocument(document);
      final sessions = [
        for (var i = 0; i < sessionCount; i++)
          JsonTreeSession(document: controller),
      ];
      // Structural: a bare controller creates no session engine.
      expect(controller.boundSessions, hasLength(sessionCount));
      controller.setValue(leafIds.first, -1);
      expect(controller.undo(), isTrue);
      final timed = _timed(
        iterations,
        (i) => controller.setValue(leafIds[i % leafIds.length], i),
      );
      // ignore: avoid_print
      print(
        'controllerSessions=$sessionCount '
        'avg=${timed.avgMs.toStringAsFixed(2)}ms min=${timed.minMs.toStringAsFixed(2)}ms '
        'ratioToRawMin=${(timed.minMs / raw.minMs).toStringAsFixed(2)}x',
      );
      if (sessionCount == 0) zeroSessionMinMs = timed.minMs;
      for (final session in sessions) {
        session.dispose();
      }
      controller.dispose();
    }
    // Best-of timing is robust against GC pauses; allow 1ms slack.
    expect(
      zeroSessionMinMs,
      lessThanOrEqualTo(raw.minMs * 2 + 1),
      reason: 'bare controller setValue within ~2x of raw applyEdit',
    );
  });

  test('document core edit timing with schema: 0/1/2 sessions', () {
    const iterations = 10;
    final document = _parseAny(_buildData(10_000));
    final schema = <String, Object?>{
      'type': 'array',
      'items': {
        'type': 'object',
        'required': ['id', 'label', 'data'],
        'properties': {
          'id': {'type': 'integer'},
          'label': {'type': 'string'},
          'data': {
            'type': 'object',
            'properties': {
              'value': {'type': 'number'},
            },
          },
        },
      },
    };
    final allValues = [
      for (final node in document.nodes)
        if (node.key == 'value') node.id,
    ];
    final leafIds = [
      for (var i = 0; i < iterations; i++)
        allValues[i * allValues.length ~/ iterations],
    ];

    for (final sessionCount in [0, 1, 2]) {
      final controller = JsonDocumentController(schema: schema)
        ..setDocument(document);
      final sessions = [
        for (var i = 0; i < sessionCount; i++)
          JsonTreeSession(document: controller),
      ];
      controller.setValue(leafIds.first, -1);
      expect(controller.undo(), isTrue);
      final timed = _timed(
        iterations,
        (i) => controller.setValue(leafIds[i % leafIds.length], i),
      );
      // ignore: avoid_print
      print(
        'schemaControllerSessions=$sessionCount nodes=${document.length} '
        'avg=${timed.avgMs.toStringAsFixed(2)}ms min=${timed.minMs.toStringAsFixed(2)}ms',
      );
      for (final session in sessions) {
        session.dispose();
      }
      controller.dispose();
    }
  });
}
