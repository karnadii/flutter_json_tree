import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_sticky_parents.dart';
import 'package:material_ui/material_ui.dart';

/// Generates a list of objects with roughly `items * 10` tree nodes.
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
        'needle': i == items ~/ 2 ? 'needle' : 'haystack',
      },
    },
  );
}

String _ms(Stopwatch watch) => '${watch.elapsedMilliseconds} ms';

JsonDocument _parseJsonBenchmark(Object data) => _parseAny(data);

void _expectValidTree(JsonDocument document) {
  final nodes = document.nodes;
  final ids = <JsonNodeId>{};
  for (var i = 0; i < nodes.length; i++) {
    final node = nodes[i];
    expect(node.id.index, i);
    expect(ids.add(node.id), isTrue, reason: 'duplicate id $node.id');

    if (node.isCollection) {
      expect(node.subtreeEndIndex, greaterThan(i));
      expect(node.subtreeEndIndex, lessThan(nodes.length));
      final end = nodes[node.subtreeEndIndex];
      expect(end.isClosingBracket, isTrue);
      expect(end.depth, node.depth);
      expect(document.parentOf(end), same(node));
    }

    if (node.isClosingBracket) {
      final parent = document.parentOf(node);
      expect(parent, isNotNull);
      expect(parent!.isCollection, isTrue);
      expect(parent.subtreeEndIndex, i);
    }

    final parent = document.parentOf(node);
    if (parent != null) {
      expect(parent.id.index, lessThan(i));
    }
  }
}

void _expectSortedVisible(JsonTreeSession controller) {
  for (var i = 1; i < controller.visibleNodes.length; i++) {
    expect(
      controller.visibleNodes[i].id.index,
      greaterThan(controller.visibleNodes[i - 1].id.index),
    );
  }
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

  test('json_tree benchmark', () {
    for (final items in [1_000, 10_000]) {
      final data = _buildData(items);

      final parseWatch = Stopwatch()..start();
      final document = _parseAny(data);
      parseWatch.stop();

      final widthWatch = Stopwatch()..start();
      final widestRowWidth = estimateWidestRowWidth(
        document: document,
        style: JsonEditorStyle.defaults,
        strings: JsonEditorStrings.defaults,
        textScaler: const TextScaler.linear(1),
        textDirection: TextDirection.ltr,
        enableSelection: true,
        showRowActions: true,
      );
      widthWatch.stop();

      final docController = JsonDocumentController();
      final controller = JsonTreeSession(document: docController);
      final loadWatch = Stopwatch()..start();
      docController.setDocument(document);
      loadWatch.stop();

      final collapseWatch = Stopwatch()..start();
      controller.collapseAll();
      collapseWatch.stop();

      final expandWatch = Stopwatch()..start();
      controller.expandAll();
      expandWatch.stop();

      // Selecting a parent subsumes its descendants. Use distinct leaves
      // to measure the cost of growing a selection across many records.
      final ids = document.nodes.where((node) => node.key == 'id').toList();
      final selectWatch = Stopwatch()..start();
      for (final node in ids) {
        controller.setSelected(node, true);
      }
      selectWatch.stop();
      expect(controller.selectionCount, items);
      controller.clearSelection();

      final toggleTarget = document.nodes.firstWhere(
        (node) => node.key == 'data' && node.isCollection,
      );
      final toggleWatch = Stopwatch()..start();
      for (var i = 0; i < 100; i++) {
        controller.toggleExpanded(toggleTarget);
      }
      toggleWatch.stop();

      final searchWatch = Stopwatch()..start();
      controller.search('needle');
      searchWatch.stop();

      final searchAgainWatch = Stopwatch()..start();
      controller.search('needle');
      searchAgainWatch.stop();

      controller.showBrackets = false;
      final pruneWatch = Stopwatch()..start();
      controller.filterToMatches = true;
      for (var i = 0; i < controller.visibleNodes.length; i++) {
        controller.treeGuideFlagsAt(i);
      }
      pruneWatch.stop();
      controller.filterToMatches = false;
      controller.showBrackets = true;

      final clearWatch = Stopwatch()..start();
      controller.clearSearch();
      clearWatch.stop();

      final jsonPathWatch = Stopwatch()..start();
      final pathMatches = controller.queryJsonPath(r'$..needle');
      jsonPathWatch.stop();

      final encodeWatch = Stopwatch()..start();
      final encoded = controller.encodeNode(document.root!, indent: '  ');
      encodeWatch.stop();

      final stickyWatch = Stopwatch()..start();
      var stickyTotal = 0;
      const stickyFrames = 2000;
      for (var i = 0; i < stickyFrames; i++) {
        final offset = (document.length * 0.5 + i) * 20.0;
        stickyTotal += computeStickyParents(
          controller: controller.engine,
          scrollOffset: offset,
          rowHeight: 20,
          maxParents: 5,
        ).length;
      }
      stickyWatch.stop();

      // ignore: avoid_print
      print(
        'items=$items nodes=${document.length} '
        'parse=${_ms(parseWatch)} '
        'load=${_ms(loadWatch)} '
        'collapseAll=${_ms(collapseWatch)} '
        'expandAll=${_ms(expandWatch)} '
        'selectLeaves(x$items)=${_ms(selectWatch)} '
        'toggle(x100)=${_ms(toggleWatch)} '
        'search=${_ms(searchWatch)} '
        'searchAgain=${_ms(searchAgainWatch)} '
        'pruneGuides=${_ms(pruneWatch)} '
        'clearSearch=${_ms(clearWatch)} '
        'jsonPath=${_ms(jsonPathWatch)} '
        'prettyEncode=${_ms(encodeWatch)} '
        'widestRow=${widestRowWidth.toStringAsFixed(0)} '
        'widestEstimate=${_ms(widthWatch)} '
        'stickyFrames=$stickyFrames '
        'sticky=${_ms(stickyWatch)} '
        'stickyAvgUs=${(stickyWatch.elapsedMicroseconds / stickyFrames).toStringAsFixed(1)}',
      );
      expect(widestRowWidth, greaterThan(0));
      expect(stickyTotal, greaterThan(0));

      expect(document.length, greaterThan(items * 8));
      expect(pathMatches.length, items);
      expect(encoded.length, greaterThan(items));
      expect(controller.visibleMatchCount, 0);
      _expectValidTree(document);
      _expectSortedVisible(controller);
      controller.dispose();
      docController.dispose();
    }
  });

  test('isolate parse benchmark', () async {
    final data = _buildData(10_000);

    final watch = Stopwatch()..start();
    final document = await compute<Object, JsonDocument>(
      _parseJsonBenchmark,
      data,
    );
    watch.stop();

    // ignore: avoid_print
    print('isolate parse items=10000 nodes=${document.length} ${_ms(watch)}');
    expect(document.length, greaterThan(90_000));
    _expectValidTree(document);
  });

  testWidgets('scrolling and selection benchmark', (tester) async {
    tester.view.physicalSize = const Size(1024, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final document = _parseAny(_buildData(10_000));
    final docController = JsonDocumentController()..setDocument(document);
    final controller = JsonTreeSession(document: docController);
    final vertical = ScrollController();
    final horizontal = ScrollController();
    addTearDown(() {
      controller.dispose();
      docController.dispose();
      vertical.dispose();
      horizontal.dispose();
    });

    final mountWatch = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            style: const JsonEditorStyle(
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: JsonTreeOptions(
              enableSelection: true,
              scrollController: vertical,
              horizontalScrollController: horizontal,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    mountWatch.stop();

    final maxExtent = vertical.position.maxScrollExtent;
    expect(maxExtent, greaterThan(100_000));

    var smoothScrollUs = 0;
    for (var i = 1; i <= 50; i++) {
      final frameWatch = Stopwatch()..start();
      vertical.jumpTo(vertical.offset + 84);
      await tester.pump();
      frameWatch.stop();
      smoothScrollUs += frameWatch.elapsedMicroseconds;
    }

    var jumpScrollUs = 0;
    var maxVerticalUs = 0;
    var maxRenderedRows = 0;
    for (var i = 1; i <= 50; i++) {
      final frameWatch = Stopwatch()..start();
      vertical.jumpTo(maxExtent * (i / 50));
      await tester.pump();
      frameWatch.stop();
      final elapsed = frameWatch.elapsedMicroseconds;
      jumpScrollUs += elapsed;
      if (elapsed > maxVerticalUs) maxVerticalUs = elapsed;
      final rendered = find.byType(JsonTreeRow).evaluate().length;
      if (rendered > maxRenderedRows) maxRenderedRows = rendered;
    }

    final maxH = horizontal.position.maxScrollExtent;
    final hScrollWatch = Stopwatch()..start();
    for (var i = 1; i <= 20; i++) {
      horizontal.jumpTo(maxH * (i / 20));
      await tester.pump();
    }
    hScrollWatch.stop();

    // Select 5,000 leaf items (`i = 2` hits `'id'` in each 10-node item)
    // and measure scroll performance with checkboxes.
    for (
      var i = 2;
      i < document.nodes.length && controller.selectionCount < 5000;
      i += 10
    ) {
      final node = document.nodes[i];
      if (!node.isClosingBracket && !node.isCollection) {
        controller.setSelected(node, true);
      }
    }
    expect(controller.selectionCount, 5000);
    await tester.pump();

    var selScrollUs = 0;
    for (var i = 1; i <= 20; i++) {
      final frameWatch = Stopwatch()..start();
      vertical.jumpTo(maxExtent * (i / 20));
      await tester.pump();
      frameWatch.stop();
      selScrollUs += frameWatch.elapsedMicroseconds;
    }

    final smoothAvgMs = (smoothScrollUs / 50000).toStringAsFixed(2);
    final jumpAvgMs = (jumpScrollUs / 50000).toStringAsFixed(2);
    final jumpMaxMs = (maxVerticalUs / 1000).toStringAsFixed(2);
    final hAvgMs = (hScrollWatch.elapsedMicroseconds / 20000).toStringAsFixed(
      2,
    );
    final selAvgMs = (selScrollUs / 20000).toStringAsFixed(2);
    // ignore: avoid_print
    print(
      'scroll100k mount=${_ms(mountWatch)} '
      'smoothScroll50=${(smoothScrollUs / 1000).round()} ms (avg=${smoothAvgMs}ms) '
      'jumpScroll50=${(jumpScrollUs / 1000).round()} ms (avg=${jumpAvgMs}ms max=${jumpMaxMs}ms) '
      'maxRows=$maxRenderedRows '
      'hScroll20=${_ms(hScrollWatch)} (avg=${hAvgMs}ms) '
      'selScroll20=${(selScrollUs / 1000).round()} ms (avg=${selAvgMs}ms '
      'selected=${controller.selectionCount})',
    );

    expect(maxRenderedRows, lessThan(80));
    expect(tester.takeException(), isNull);
  });
}
