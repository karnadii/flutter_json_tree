// ignore_for_file: prefer_const_constructors
import 'package:flutter/services.dart';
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
        ['{entries a … b}', '{entries c … d}'],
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

  group('search', () {
    late JsonDocumentController document;
    late JsonTreeSession session;
    setUp(() {
      document = JsonDocumentController()
        ..loadValue({
          'users': {
            for (var i = 0; i < 40; i++)
              'user$i': {'n': i, 'tag': i == 27 ? 'needle' : 'hay'},
          },
        });
      session = JsonTreeSession(document: document, chunkSize: 10);
    });
    tearDown(() {
      session.dispose();
      document.dispose();
    });

    List<int?> open() => [
      for (final chunk in _chunks(session))
        if (session.isExpanded(chunk)) chunk.rangeStart,
    ];

    test('opens the slice with the match and closes it again', () {
      session.search('needle');
      expect(session.searchMatchCount, 1);
      expect(open(), [20]);
      final row = session.visibleNodes[session.visibleMatchIndices.single];
      expect(row.path, r"$['users']['user27']['tag']");
      session.clearSearch();
      expect(session.visibleNodes, hasLength(3));
      session.setExpanded(document.document.nodeAtPath(['users'])!, true);
      expect(open(), isEmpty);
    });

    test('slices opened by hand stay open', () {
      session.setExpanded(document.document.nodeAtPath(['users'])!, true);
      session.toggleExpanded(_chunks(session).first);
      session.search('needle');
      expect(open(), [0, 20]);
      session.clearSearch();
      expect(open(), [0]);
    });

    test('a longer query closes what its first letters opened', () {
      session.search('user');
      expect(open(), [0, 10, 20, 30]);
      session.search('user31');
      expect(open(), [30]);
      expect(session.searchMatchCount, 1);
    });

    test('a slice is no match, also when its first child is one', () {
      session.search('user10');
      expect(session.searchMatchCount, 1);
      expect(open(), [10]);
      session.search('entries');
      expect(session.searchMatchCount, 0);
    });

    test('works when the chunk size changes during it', () {
      session.search('needle');
      session.chunkSize = 5;
      expect(open(), [25]);
      expect(session.searchMatchCount, 1);
      session.chunkSize = null;
      expect(session.searchMatchCount, 1);
    });

    test('counts the matches of every slice', () {
      session.search('hay');
      expect(session.searchMatchCount, 39);
      expect(open(), [0, 10, 20, 30]);
    });
  });

  group('edits and selections', () {
    test('a scalar edit keeps the rows and does not rebuild them', () {
      final controller = _controller(10);
      final document = controller.documentController;
      controller.revealPath(['items', 4]);
      final target = controller.document.nodeAtPath(['items', 4])!;
      final before = [for (final node in controller.visibleNodes) node.id];
      final recomputations = controller.engine.visibilityRecomputations;
      document.setValue(target.id, 'new');
      expect(controller.engine.visibilityRecomputations, recomputations);
      expect([for (final node in controller.visibleNodes) node.id], before);
      final row = controller.document.nodeAtPath(['items', 4])!;
      expect(
        controller.visibleNodes[controller.visibleIndexOf(row)].value,
        'new',
      );

      // The first and last child of a closed slice.
      document
        ..setValue(controller.document.nodeAtPath(['items', 6])!.id, 'first')
        ..setValue(controller.document.nodeAtPath(['items', 8])!.id, 'last');
      expect([for (final node in controller.visibleNodes) node.id], before);
      controller.toggleExpanded(_chunks(controller)[2]);
      expect(
        [
          for (final node in controller.visibleNodes)
            if (!node.isRangeChunk && [6, 7, 8].contains(node.arrayIndex))
              node.value,
        ],
        ['first', 7, 'last'],
      );
    });

    test('open slices and the selection stay after other edits', () {
      final controller = _controller(10);
      final document = controller.documentController;
      controller.revealPath(['items', 7]);
      final items = controller.document.nodeAtPath(['items'])!;
      final seven = controller.document.nodeAtPath(['items', 7])!.id;
      controller.setSelected(controller.document.nodeById(seven)!, true);
      document.insert(items.id, 'first', index: 0);
      expect(controller.selectedNodes.single.value, 7);
      expect(controller.selectedNodes.single.arrayIndex, 8);
      expect(controller.visibleIndexOf(controller.selectedNodes.single), 7);
      document.undo();
      expect(controller.selectedNodes.single.arrayIndex, 7);
    });

    test('expandAncestors opens the slice', () {
      final document = JsonDocumentController()
        ..loadValue({
          for (var i = 0; i < 10; i++) 'k$i': {'n': i},
        });
      final session = JsonTreeSession(document: document, chunkSize: 3);
      addTearDown(document.dispose);
      addTearDown(session.dispose);
      final node = document.document.nodeAtPath(['k7', 'n'])!;
      expect(session.visibleIndexOf(node), -1);
      session.expandAncestors(node);
      expect(session.visibleIndexOf(node), greaterThan(0));
    });

    test('a range takes in the closed slices it crosses', () {
      final controller = _controller(12);
      controller
        ..revealPath(['items', 1])
        ..revealPath(['items', 10]);
      JsonNode item(int i) => controller.document.nodeAtPath(['items', i])!;
      controller.setSelectionAnchor(item(1));
      controller.selectRangeTo(item(10), replace: true);
      expect(
        [for (final node in controller.selectedNodes) node.arrayIndex],
        [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
      );
      expect(controller.selectionCount, 10);
      final chunks = _chunks(controller);
      expect(
        [
          for (final chunk in chunks)
            controller.engine.isRowVisuallySelected(chunk),
        ],
        [false, true, true, false],
      );
      // Up to a closed slice, and starting from one.
      controller.selectRangeTo(chunks[1], replace: true);
      expect(
        [for (final node in controller.selectedNodes) node.arrayIndex],
        [1, 2, 3, 4, 5],
      );
      controller
        ..clearSelection()
        ..setSelectionAnchor(chunks[1]);
      controller.selectRangeTo(chunks[2], replace: true);
      expect(
        [for (final node in controller.selectedNodes) node.arrayIndex],
        [3, 4, 5, 6, 7, 8],
      );
    });
  });

  test('object labels name the keys', () {
    const strings = JsonEditorStrings();
    String label(String first, String last, {int end = 9}) =>
        strings.chunkRangeLabel(
          isObject: true,
          start: 0,
          end: end,
          firstKey: first,
          lastKey: last,
        );
    expect(label('a', 'b'), '{entries a … b}');
    expect(label('a', 'a', end: 0), '{entries a}');
    expect(label('{end}', '{start}'), '{entries {end} … {start}}');
    expect(label('a\nb', 'x' * 100), '{entries a b … ${'x' * 23}…}');
    expect(
      strings.chunkRangeLabel(isObject: true, start: 0, end: 9),
      '{entries 0 … 9}',
    );
  });

  group('Tree', () {
    late JsonDocumentController document;
    late JsonTreeSession session;

    Future<void> pump(
      WidgetTester tester, {
      JsonEditorStrings strings = const JsonEditorStrings(),
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: document,
              session: session,
              readOnly: false,
              strings: strings,
              options: const JsonTreeOptions(
                chunkSize: 3,
                enableSelection: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      document = JsonDocumentController()
        ..loadValue({for (var i = 0; i < 5; i++) 'key$i': i});
      session = JsonTreeSession(document: document, chunkSize: 3);
    });
    tearDown(() {
      session.dispose();
      document.dispose();
    });

    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      LogicalKeyboardKey? hold,
    }) async {
      if (hold != null) await tester.sendKeyDownEvent(hold);
      await tester.sendKeyEvent(key);
      if (hold != null) await tester.sendKeyUpEvent(hold);
      await tester.pumpAndSettle();
    }

    String focused() => session.focusedPath ?? '';

    testWidgets('arrow keys go in and out of a slice', (tester) async {
      await pump(tester);
      await tester.tap(find.text('{entries key0 … key2}'));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focused(), r"$['key0']");
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focused(), r"$['key1']");
      // To the slice, which then closes, and to the object.
      await press(tester, LogicalKeyboardKey.arrowLeft);
      await press(tester, LogicalKeyboardKey.arrowLeft);
      expect(find.textContaining('key1', findRichText: true), findsNothing);
      await press(tester, LogicalKeyboardKey.arrowRight);
      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focused(), r"$['key0']");
    });

    testWidgets('a row moved into a closed slice stays in view', (
      tester,
    ) async {
      await pump(tester);
      session.revealPath(['key2']);
      await tester.pumpAndSettle();
      expect(focused(), r"$['key2']");
      await press(
        tester,
        LogicalKeyboardKey.arrowDown,
        hold: LogicalKeyboardKey.altLeft,
      );
      expect(
        document.encode(),
        '{"key0":0,"key1":1,"key3":3,"key2":2,"key4":4}',
      );
      expect(focused(), r"$['key2']");
      expect(
        session.visibleIndexOf(document.document.nodeAtPath(['key2'])!),
        greaterThan(0),
      );
    });

    testWidgets('Shift and an arrow key select closed slices', (tester) async {
      await pump(tester);
      session.revealPath(['key2']);
      await tester.pumpAndSettle();
      await press(
        tester,
        LogicalKeyboardKey.arrowDown,
        hold: LogicalKeyboardKey.shiftLeft,
      );
      expect(
        [for (final node in session.selectedNodes) node.key],
        ['key2', 'key3', 'key4'],
      );
      await press(tester, LogicalKeyboardKey.delete);
      expect(document.encode(), '{"key0":0,"key1":1}');
    });

    testWidgets('labels follow the language', (tester) async {
      await pump(
        tester,
        strings: const JsonEditorStrings(chunkEntriesLabel: 'entri'),
      );
      expect(find.text('{entri key0 … key2}'), findsOneWidget);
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
