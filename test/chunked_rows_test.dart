// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

JsonTreeSession _controller(int count, {int chunkSize = 3}) {
  final document = JsonDocumentController()
    ..loadValue({
      'items': [for (var i = 0; i < count; i++) i],
    });
  final controller = JsonTreeSession(document: document, chunkSize: chunkSize);
  addTearDown(() {
    controller.dispose();
    document.dispose();
  });
  return controller;
}

List<JsonNode> _chunks(JsonTreeSession controller) =>
    controller.visibleNodes.where((n) => n.isRangeChunk).toList();

void main() {
  group('chunked visible rows', () {
    test('large expanded arrays render slice rows instead of children', () {
      final controller = _controller(10);
      final items = controller.document.nodeAtPath(['items'])!;
      // Guardrail: 10 >= 2*3, so items starts collapsed.
      expect(controller.isExpanded(items), isFalse);

      controller.setExpanded(items, true);
      final labels = [for (final c in _chunks(controller)) c.rangeLabel];
      expect(labels, ['[0 … 2]', '[3 … 5]', '[6 … 8]', '[9 … 9]']);
      // Real children stay hidden behind collapsed slices.
      expect(
        controller.visibleNodes.where((n) => n.arrayIndex != null).length,
        4,
      );
    });

    test('expanding a chunk reveals just its slice', () {
      final controller = _controller(10);
      final items = controller.document.nodeAtPath(['items'])!;
      controller.setExpanded(items, true);
      final chunk = _chunks(controller).firstWhere((c) => c.rangeStart == 3);

      controller.toggleExpanded(chunk);
      expect(controller.isExpanded(chunk), isTrue);
      final values = [
        for (final n in controller.visibleNodes)
          if (n.parentId == items.id && !n.isRangeChunk && !n.isClosingBracket)
            n.arrayIndex,
      ];
      expect(values, [3, 4, 5]);

      controller.toggleExpanded(chunk);
      expect(controller.isExpanded(chunk), isFalse);
      expect(
        controller.visibleNodes.where(
          (n) =>
              n.parentId == items.id && !n.isRangeChunk && !n.isClosingBracket,
        ),
        isEmpty,
      );
    });

    test('object chunks label entries and encode their slice', () {
      final document = JsonDocumentController()
        ..loadValue({
          'obj': {'a': 1, 'b': 2, 'c': 3, 'd': 4},
        });
      final controller = JsonTreeSession(document: document, chunkSize: 2);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final obj = controller.document.nodeAtPath(['obj'])!;
      controller.setExpanded(obj, true);
      final chunks = _chunks(controller);
      expect(
        [for (final c in chunks) c.rangeLabel],
        ['{entries 0 … 1}', '{entries 2 … 3}'],
      );
      expect(controller.encodeChunk(chunks.first), '{"a":1,"b":2}');
      expect(controller.encodeChunk(chunks.last), '{"c":3,"d":4}');
    });

    test('array chunk encodes as a JSON array slice', () {
      final controller = _controller(7);
      final items = controller.document.nodeAtPath(['items'])!;
      controller.setExpanded(items, true);
      final chunk = _chunks(controller).firstWhere((c) => c.rangeStart == 3);
      expect(controller.encodeChunk(chunk), '[3,4,5]');
    });

    test('collections at or below the chunk size are untouched', () {
      final controller = _controller(3);
      final items = controller.document.nodeAtPath(['items'])!;
      expect(controller.isExpanded(items), isTrue);
      expect(_chunks(controller), isEmpty);
      expect(controller.visibleNodes.length, greaterThan(3));
    });

    test('chunkSize null disables chunking entirely', () {
      final document = JsonDocumentController()
        ..loadValue({
          'items': [for (var i = 0; i < 50; i++) i],
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      expect(_chunks(controller), isEmpty);
    });

    test('expandAll expands chunks; collapseAll clears them', () {
      final controller = _controller(10);
      controller.expandAll();
      expect(_chunks(controller).every(controller.isExpanded), isTrue);
      final items = controller.document.nodeAtPath(['items'])!;
      expect(
        controller.visibleNodes
            .where((n) => n.parentId == items.id && !n.isClosingBracket)
            .length,
        14, // 10 children + 4 chunk rows
      );

      controller.collapseAll();
      controller.setExpanded(controller.document.root!, true);
      controller.setExpanded(items, true);
      expect(controller.isExpanded(_chunks(controller).first), isFalse);
    });

    test('revealPath expands the chunk containing the target', () {
      final controller = _controller(10);
      expect(controller.revealPath(['items', 7]), isTrue);
      final target = controller.document.nodeAtPath(['items', 7])!;
      expect(controller.visibleIndexOf(target), greaterThanOrEqualTo(0));
      final chunk = _chunks(controller).firstWhere((c) => c.rangeStart == 6);
      expect(controller.isExpanded(chunk), isTrue);
    });

    test('chunk rows are not selectable', () {
      final controller = _controller(10);
      final items = controller.document.nodeAtPath(['items'])!;
      controller.setExpanded(items, true);
      final chunk = _chunks(controller).first;
      controller.toggleSelected(chunk);
      controller.setSelected(chunk, true);
      expect(controller.hasSelection, isFalse);
    });

    test('changing chunkSize rebuilds visible rows', () {
      final controller = _controller(10);
      final items = controller.document.nodeAtPath(['items'])!;
      controller.setExpanded(items, true);
      expect(_chunks(controller), isNotEmpty);

      controller.chunkSize = null;
      expect(_chunks(controller), isEmpty);
      expect(
        controller.visibleNodes
            .where((n) => n.parentId == items.id && !n.isClosingBracket)
            .length,
        10,
      );
    });

    test('non-positive chunkSize is rejected at construction and update', () {
      final document = JsonDocumentController()
        ..loadValue({
          'items': [for (var i = 0; i < 5; i++) i],
        });
      addTearDown(document.dispose);
      expect(
        () => JsonTreeSession(document: document, chunkSize: 0),
        throwsRangeError,
      );
      expect(
        () => JsonTreeSession(document: document, chunkSize: -2),
        throwsRangeError,
      );

      final controller = JsonTreeSession(document: document, chunkSize: 2);
      addTearDown(controller.dispose);
      final visibleBefore = controller.visibleNodes;
      expect(() => controller.chunkSize = 0, throwsRangeError);
      expect(controller.chunkSize, 2);
      expect(controller.visibleNodes, same(visibleBefore));
    });
  });

  testWidgets('chunk rows render labels and expand on tap', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _controller(10);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonTree.controlled(
            document: controller.documentController,
            session: controller,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final items = controller.document.nodeAtPath(['items'])!;
    controller.setExpanded(items, true);
    await tester.pumpAndSettle();

    expect(find.text('[0 … 2]'), findsOneWidget);
    await tester.tap(find.text('[0 … 2]'));
    await tester.pumpAndSettle();
    // Slice values 0, 1, 2 are now visible as their own rows.
    expect(find.textContaining('[0]'), findsWidgets);
  });
}
