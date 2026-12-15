import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:material_ui/material_ui.dart';

/// ~10 nodes per record, same shape as json_tree_benchmark_test.dart.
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

/// Records carrying a JSON-encoded string payload (nested-parse target).
List<Map<String, Object?>> _buildNestedData(int items) {
  return List.generate(
    items,
    (i) => {
      'id': i,
      'payload': '{"a": $i, "b": [$i, ${i + 1}], "c": {"d": "x"}}',
    },
  );
}

String _ms(Stopwatch watch) => '${watch.elapsedMilliseconds} ms';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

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

  test('parse benchmark: plain vs nested strings', () {
    final data = _buildData(10_000);

    var watch = Stopwatch()..start();
    final plain = _parseAny(data);
    watch.stop();
    // ignore: avoid_print
    print('parse plain10k nodes=${plain.length} ${_ms(watch)}');

    final nestedData = _buildNestedData(2_000);

    watch = Stopwatch()..start();
    final nestedOff = _parseAny(nestedData);
    watch.stop();
    // ignore: avoid_print
    print('parse nestedData OFF nodes=${nestedOff.length} ${_ms(watch)}');

    watch = Stopwatch()..start();
    final nestedOn = _parseAny(nestedData, parseNestedJsonStrings: true);
    watch.stop();
    // ignore: avoid_print
    print('parse nestedData ON nodes=${nestedOn.length} ${_ms(watch)}');

    watch = Stopwatch()..start();
    final encodedOff = nestedOff.encode();
    watch.stop();
    // ignore: avoid_print
    print('encode nestedData OFF ${encodedOff.length} chars ${_ms(watch)}');

    watch = Stopwatch()..start();
    final encodedOn = nestedOn.encode();
    watch.stop();
    // ignore: avoid_print
    print('encode nestedData ON ${encodedOn.length} chars ${_ms(watch)}');

    watch = Stopwatch()..start();
    nestedOn.toJson();
    watch.stop();
    // ignore: avoid_print
    print('toJson nestedData ON ${_ms(watch)}');

    expect(nestedOn.length, greaterThan(nestedOff.length * 2));
    // Nested encode re-serializes compactly, so it is never longer.
    expect(encodedOn.length, lessThanOrEqualTo(encodedOff.length));
  });

  test('controller ops benchmark at 100k nodes', () {
    final document = _parseAny(_buildData(10_000));
    final docController = JsonDocumentController()..setDocument(document);
    final controller = JsonTreeSession(document: docController);
    addTearDown(() {
      controller.dispose();
      docController.dispose();
    });

    var watch = Stopwatch()..start();
    controller.expandAll();
    final expandedVisible = controller.visibleNodes.length;
    watch.stop();
    // ignore: avoid_print
    print(
      'expandAll plain visible=$expandedVisible (nodes=${document.length}) '
      '${_ms(watch)}',
    );

    controller.collapseAll();
    watch = Stopwatch()..start();
    controller.setExpanded(document.root!, true);
    final rootExpandedVisible = controller.visibleNodes.length;
    watch.stop();
    // ignore: avoid_print
    print(
      'expand root (10k children) plain visible=$rootExpandedVisible '
      '${_ms(watch)}',
    );

    // Chunked: same document, chunkSize 100.
    final chunkedDocument = JsonDocumentController()..setDocument(document);
    final chunked = JsonTreeSession(document: chunkedDocument, chunkSize: 100);
    addTearDown(() {
      chunked.dispose();
      chunkedDocument.dispose();
    });
    watch = Stopwatch()..start();
    chunked.expandAll();
    final chunkedVisible = chunked.visibleNodes.length;
    final chunkRows = chunked.visibleNodes.where((n) => n.isRangeChunk).length;
    watch.stop();
    // ignore: avoid_print
    print(
      'expandAll chunked100 visible=$chunkedVisible chunkRows=$chunkRows '
      '${_ms(watch)}',
    );

    // Reveal a deep leaf inside a collapsed chunk (last record's needle) on
    // a fresh chunked controller where nothing was expanded yet.
    final freshDocument = JsonDocumentController()..setDocument(document);
    final fresh = JsonTreeSession(document: freshDocument, chunkSize: 100);
    addTearDown(() {
      fresh.dispose();
      freshDocument.dispose();
    });
    final lastRecord = document.nodes.lastWhere((n) => n.key == 'needle');
    watch = Stopwatch()..start();
    fresh.revealNode(lastRecord);
    watch.stop();
    expect(fresh.visibleIndexOf(lastRecord), greaterThanOrEqualTo(0));
    // ignore: avoid_print
    print(
      'reveal deep leaf chunked visible=${fresh.visibleNodes.length} '
      'visibleIndex=${fresh.visibleIndexOf(lastRecord)} ${_ms(watch)}',
    );
  });

  test('sort / extract / transform / filter benchmark', () {
    // Sort: 20k-key object in reverse order.
    final reversed = <String, Object?>{
      for (var i = 20_000; i >= 0; i--) 'key${i.toString().padLeft(6, '0')}': i,
    };
    final sortDoc = _parseAny(reversed);
    var watch = Stopwatch()..start();
    final sorted = sortDoc.sortChildren(sortDoc.root!.id);
    watch.stop();
    expect(sorted.applied, isTrue);
    // ignore: avoid_print
    print('sortChildren keys=20001 nodes=${sortDoc.length} ${_ms(watch)}');

    // Extract a subtree from the 100k document.
    final document = _parseAny(_buildData(10_000));
    final mid = document.nodeAtPath([5000, 'data'])!;
    watch = Stopwatch()..start();
    final extracted = document.extractSubtree(mid.id);
    watch.stop();
    expect(extracted.applied, isTrue);
    // ignore: avoid_print
    print('extractSubtree mid of 100k ${_ms(watch)}');

    // Transform + filter batched over the full 100k document.
    watch = Stopwatch()..start();
    final transformed = document.transformJsonPath(
      r'$[*].data.value',
      (value) => (value as num) + 1,
    );
    watch.stop();
    expect(transformed.applied, isTrue);
    // ignore: avoid_print
    print(
      'transformJsonPath 10000 matches nodes=${document.length} '
      '${_ms(watch)}',
    );

    watch = Stopwatch()..start();
    final filtered = document.filterJsonPath(r'$[0]');
    watch.stop();
    expect(filtered.applied, isTrue);
    expect(filtered.document.length, 12);
    expect(filtered.document.encode(), startsWith('[{"id":0,'));
    // ignore: avoid_print
    print('filterJsonPath prune 10000 -> 1 ${_ms(watch)}');
  });

  test('schema validation benchmark at 100k nodes', () {
    final document = _parseAny(_buildData(10_000));
    final schema = <String, Object?>{
      'type': 'array',
      'items': {r'$ref': '#/\$defs/record'},
      r'$defs': {
        'record': {
          'type': 'object',
          'required': ['id', 'label', 'data'],
          'properties': {
            'id': {'type': 'integer', 'minimum': 0},
            'label': {'type': 'string', 'pattern': r'^Item #'},
            'data': {
              'type': 'object',
              'properties': {
                'value': {'type': 'number', 'multipleOf': 100},
                'flag': {'type': 'boolean'},
              },
            },
          },
        },
      },
    };

    var watch = Stopwatch()..start();
    final diags = validateJsonSchema(document, schema);
    watch.stop();
    // ignore: avoid_print
    print(
      'validateJsonSchema 100k nodes=${document.length} '
      'diagnostics=${diags.length} ${_ms(watch)}',
    );
    expect(diags, isEmpty);

    // Revalidation cost rides along with a single-leaf edit commit.
    final docController = JsonDocumentController(schema: schema)
      ..setDocument(document);
    final controller = JsonTreeSession(document: docController);
    addTearDown(() {
      controller.dispose();
      docController.dispose();
    });
    final leaf = document.nodeAtPath([5000, 'data', 'value'])!;
    watch = Stopwatch()..start();
    docController.setValue(leaf.id, 500_001);
    watch.stop();
    // ignore: avoid_print
    print(
      'setValue+revalidate (1 invalid leaf) errors='
      '${controller.errorCount} ${_ms(watch)}',
    );
    expect(controller.errorCount, 1);
  });

  testWidgets('code and table scroll benchmark', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<String> jumpScroll(WidgetTester tester) async {
      final scrollable = tester
          .widgetList<Scrollable>(find.byType(Scrollable))
          .firstWhere((s) => s.axisDirection == AxisDirection.down);
      final position = tester
          .state<ScrollableState>(find.byWidget(scrollable))
          .position;
      final maxExtent = position.maxScrollExtent;
      var totalUs = 0;
      for (var i = 1; i <= 10; i++) {
        final watch = Stopwatch()..start();
        position.jumpTo(maxExtent * (i / 10));
        await tester.pump();
        watch.stop();
        totalUs += watch.elapsedMicroseconds;
      }
      return 'jump10avg=${(totalUs / 10000).toStringAsFixed(2)}ms '
          'maxExtent=${maxExtent.toStringAsFixed(0)}';
    }

    final doc = _parseAny(_buildData(2_500));
    final docController = JsonDocumentController()..setDocument(doc);
    final controller = JsonTreeSession(document: docController);
    addTearDown(() {
      controller.dispose();
      docController.dispose();
    });

    final watch = Stopwatch()..start();
    await tester.pumpWidget(
      _wrap(JsonCode.controlled(document: controller.documentController)),
    );
    await tester.pump();
    watch.stop();
    // ignore: avoid_print
    print(
      'codeView mount=${_ms(watch)} ${await jumpScroll(tester)} '
      'lines=${doc.length}',
    );

    await tester.pumpWidget(
      _wrap(JsonTable.controlled(document: controller.documentController)),
    );
    await tester.pump();
    // ignore: avoid_print
    print('tableView ${await jumpScroll(tester)} rows=2500');

    expect(tester.takeException(), isNull);
  });

  testWidgets('chunked vs plain widget expand benchmark', (tester) async {
    tester.view.physicalSize = const Size(1024, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Map<String, Object?> bigData() => {
      'items': [for (var i = 0; i < 10_000; i++) i],
    };

    Future<(int, int)> runCase({required bool chunked}) async {
      final docController = JsonDocumentController()..loadValue(bigData());
      final controller = JsonTreeSession(
        document: docController,
        chunkSize: chunked ? 100 : null,
      );
      addTearDown(() {
        controller.dispose();
        docController.dispose();
      });
      final vertical = ScrollController();
      addTearDown(vertical.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: JsonTreeOptions(scrollController: vertical),
          ),
        ),
      );
      await tester.pump();

      final items = controller.document.nodeAtPath(['items'])!;
      // Fair expand measurement: start collapsed in both modes (chunked
      // mode's guardrail already collapsed it; plain mode needs the call).
      controller.setExpanded(items, false);
      await tester.pump();
      final watch = Stopwatch()..start();
      controller.setExpanded(items, true);
      await tester.pump();
      watch.stop();
      final visible = controller.visibleNodes.length;

      // Jump-scroll a few frames at the far end.
      final maxExtent = vertical.position.maxScrollExtent;
      var scrollUs = 0;
      for (var i = 1; i <= 10; i++) {
        final frameWatch = Stopwatch()..start();
        vertical.jumpTo(maxExtent * (i / 10));
        await tester.pump();
        frameWatch.stop();
        scrollUs += frameWatch.elapsedMicroseconds;
      }
      final rendered = find.byType(JsonTreeRow).evaluate().length;
      // ignore: avoid_print
      print(
        'widget chunked=$chunked expandItems=${watch.elapsedMilliseconds}ms '
        'visible=$visible jumpScroll10avg=${(scrollUs / 10000).toStringAsFixed(2)}ms '
        'renderedRows=$rendered',
      );
      expect(rendered, lessThan(80));
      return (watch.elapsedMilliseconds, visible);
    }

    final (plainMs, plainVisible) = await runCase(chunked: false);
    final (chunkedMs, chunkedVisible) = await runCase(chunked: true);
    expect(tester.takeException(), isNull);
    // ignore: avoid_print
    print(
      'widget summary plainExpand=${plainMs}ms visible=$plainVisible | '
      'chunkedExpand=${chunkedMs}ms visible=$chunkedVisible',
    );
  });
}
