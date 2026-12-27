import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  JsonDocumentController load(String source) {
    final document = JsonDocumentController()..load(source);
    addTearDown(document.dispose);
    return document;
  }

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1200, 700),
    TargetPlatform platform = TargetPlatform.linux,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('JsonMoveEdit', () {
    test('has a place in objects too', () {
      final document = load('{"a": 1, "b": {"x": 1, "y": 2}, "c": 3}');
      JsonNodeId id(List<Object> path) => document.nodeAtPath(path)!.id;
      final root = document.document.root!.id;
      document.move(id(['c']), root, index: 0);
      expect(document.encode(), '{"c":3,"a":1,"b":{"x":1,"y":2}}');
      document.move(id(['c']), id(['b']), index: 1);
      expect(document.encode(), '{"a":1,"b":{"x":1,"c":3,"y":2}}');
      document.move(id(['a']), root);
      expect(document.encode(), '{"b":{"x":1,"c":3,"y":2},"a":1}');
      expect(
        document.move(id(['a']), root, index: 5).validation.code,
        JsonEditErrorCode.indexOutOfRange,
      );
      while (document.canUndo) {
        document.undo();
      }
      expect(document.encode(), '{"a":1,"b":{"x":1,"y":2},"c":3}');
    });
  });

  group('Tree', () {
    late JsonTreeSession session;

    Future<JsonDocumentController> tree(
      WidgetTester tester,
      String source, {
      JsonEditorCanEdit? canEdit,
      Size size = const Size(1200, 700),
      TargetPlatform platform = TargetPlatform.linux,
    }) async {
      final document = load(source);
      session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      await pump(
        tester,
        JsonTree.controlled(
          document: document,
          session: session,
          readOnly: false,
          canEdit: canEdit,
          options: const JsonTreeOptions(
            rowActionsVisibility: JsonEditorRowActionsVisibility.always,
            enableSelection: true,
          ),
        ),
        size: size,
        platform: platform,
      );
      return document;
    }

    final handles = find.byIcon(Icons.drag_indicator_rounded);

    Finder rowOf(JsonDocumentController document, List<Object> path) =>
        find.byKey(ValueKey(document.nodeAtPath(path)!.id));
    Finder handleOf(JsonDocumentController document, List<Object> path) =>
        find.descendant(of: rowOf(document, path), matching: handles);

    /// Drags the handle of [path] to just below ([after]) or above a row.
    Future<TestGesture> hold(
      WidgetTester tester,
      JsonDocumentController document,
      List<Object> path,
      Finder to, {
      bool after = false,
      PointerDeviceKind kind = PointerDeviceKind.mouse,
    }) async {
      final gesture = await tester.startGesture(
        tester.getCenter(handleOf(document, path)),
        kind: kind,
      );
      await tester.pump();
      final box = tester.getRect(to);
      final target = Offset(100, after ? box.bottom - 2 : box.top + 2);
      await gesture.moveBy(const Offset(0, 25));
      await gesture.moveTo(target);
      await tester.pump();
      return gesture;
    }

    testWidgets('reorders the items of an array', (tester) async {
      final document = await tree(tester, '["a", "b", "c", "d"]');
      final gesture = await hold(
        tester,
        document,
        [0],
        rowOf(document, [2]),
        after: true,
      );
      expect(document.canUndo, isFalse);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(document.encode(), '["b","c","a","d"]');
      expect(document.undoCount, 1);
      // Dropped where it already is.
      await (await hold(tester, document, [1], rowOf(document, [2]))).up();
      await tester.pumpAndSettle();
      expect(document.undoCount, 1);
    });

    testWidgets('reorders keys and moves between collections', (tester) async {
      final document = await tree(
        tester,
        '{"a": 1, "list": [1], "b": 2, "o": {"a": 3}}',
      );
      await (await hold(tester, document, ['b'], rowOf(document, ['a']))).up();
      await tester.pumpAndSettle();
      expect(document.encode(), '{"b":2,"a":1,"list":[1],"o":{"a":3}}');
      // Below the last item, above the closing bracket.
      await (await hold(
        tester,
        document,
        ['b'],
        rowOf(document, ['list', 0]),
        after: true,
      )).up();
      await tester.pumpAndSettle();
      expect(document.encode(), '{"a":1,"list":[1,2],"o":{"a":3}}');
      // A key that is taken gets a new name, an item gets one.
      await (await hold(tester, document, [
        'a',
      ], rowOf(document, ['o', 'a']))).up();
      await tester.pumpAndSettle();
      expect(document.encode(), '{"list":[1,2],"o":{"a_copy":1,"a":3}}');
      await (await hold(
        tester,
        document,
        ['list', 0],
        rowOf(document, ['o', 'a']),
        after: true,
      )).up();
      await tester.pumpAndSettle();
      expect(document.encode(), '{"list":[2],"o":{"a_copy":1,"a":3,"key":1}}');
    });

    testWidgets('never into itself, and Escape cancels', (tester) async {
      final document = await tree(tester, '{"o": {"x": 1, "y": 2}, "z": 3}');
      await (await hold(tester, document, [
        'o',
      ], rowOf(document, ['o', 'y']))).up();
      await tester.pumpAndSettle();
      final gesture = await hold(tester, document, [
        'z',
      ], rowOf(document, ['o']));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(document.canUndo, isFalse);
    });

    testWidgets('moves a whole selection as one step', (tester) async {
      final document = await tree(tester, '[0, 1, 2, 3, 4]');
      for (final i in [1, 3]) {
        session.toggleSelected(document.nodeAtPath([i])!);
      }
      await tester.pumpAndSettle();
      await (await hold(tester, document, [3], rowOf(document, [0]))).up();
      await tester.pumpAndSettle();
      expect(document.encode(), '[1,3,0,2,4]');
      expect(document.undoCount, 1);
    });

    testWidgets('scrolls at the edge while dragging', (tester) async {
      final document = await tree(
        tester,
        '[${[for (var i = 0; i < 200; i++) '$i'].join(',')}]',
      );
      final gesture = await tester.startGesture(
        tester.getCenter(handleOf(document, [0])),
        kind: PointerDeviceKind.touch,
      );
      await gesture.moveBy(const Offset(0, 30));
      await gesture.moveTo(const Offset(100, 690));
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      // The row it started from is long gone.
      expect(rowOf(document, [0]), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(document.document.root!.childCount, 200);
      final at = [
        for (final node in document.document.childrenOf(
          document.document.root!,
        ))
          node.value,
      ].indexOf(0);
      expect(at, greaterThan(20));
    });

    testWidgets('keyboard and menus move by one', (tester) async {
      final document = await tree(tester, '{"a": 1, "b": 2, "c": 3}');
      Future<void> alt(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
      }

      await tester.tapAt(
        tester.getTopLeft(rowOf(document, ['a'])) + const Offset(60, 10),
      );
      await tester.pumpAndSettle();
      await alt(LogicalKeyboardKey.arrowDown);
      expect(document.encode(), '{"b":2,"a":1,"c":3}');
      await alt(LogicalKeyboardKey.arrowDown);
      expect(document.encode(), '{"b":2,"c":3,"a":1}');
      await alt(LogicalKeyboardKey.arrowDown);
      expect(document.undoCount, 2);
      await alt(LogicalKeyboardKey.arrowUp);
      expect(document.encode(), '{"b":2,"a":1,"c":3}');

      await tester.tap(rowOf(document, ['b']), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.text('Move up'), findsNothing);
      await tester.tap(find.text('Move down'));
      await tester.pumpAndSettle();
      expect(document.encode(), '{"a":1,"b":2,"c":3}');
    });

    testWidgets('asks canEdit', (tester) async {
      final asked = <JsonEditAction>{};
      final document = await tree(
        tester,
        '{"list": [1, 2], "fixed": 0}',
        canEdit: (node, action) {
          asked.add(action);
          return action != JsonEditAction.cut &&
              !(action == JsonEditAction.move && node.key == 'fixed');
        },
      );
      expect(asked, contains(JsonEditAction.move));
      expect(handleOf(document, ['fixed']), findsNothing);
      // Out of its array is a cut.
      await (await hold(tester, document, [
        'list',
        0,
      ], rowOf(document, ['fixed']))).up();
      await tester.pumpAndSettle();
      expect(document.canUndo, isFalse);
      await (await hold(
        tester,
        document,
        ['list', 0],
        rowOf(document, ['list', 1]),
        after: true,
      )).up();
      await tester.pumpAndSettle();
      expect(document.encode(), '{"list":[2,1],"fixed":0}');
      expect(session.canUndo, isTrue);
    });

    testWidgets('no handles while reading or on a closing bracket', (
      tester,
    ) async {
      final document = await tree(tester, '[[1]]');
      expect(handles, findsNWidgets(2));
      await pump(tester, JsonTree.controlled(document: document));
      expect(handles, findsNothing);
    });
  });

  group('Table', () {
    late JsonTableSession session;

    Future<JsonDocumentController> table(
      WidgetTester tester,
      String source, {
      bool readOnly = false,
      JsonTableOptions options = const JsonTableOptions(enableSelection: true),
      TargetPlatform platform = TargetPlatform.linux,
      TextDirection direction = TextDirection.ltr,
    }) async {
      final document = load(source);
      session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      await pump(
        tester,
        Directionality(
          textDirection: direction,
          child: JsonTable.controlled(
            document: document,
            session: session,
            readOnly: readOnly,
            options: options,
          ),
        ),
        platform: platform,
      );
      return document;
    }

    Finder rowOf(JsonDocumentController document, int index) => find.byKey(
      ValueKey('jsonTableRow-${document.nodeAtPath([index])!.id.index}'),
    );
    Finder numberOf(JsonDocumentController document, int index) =>
        find.descendant(
          of: rowOf(document, index),
          matching: find.byKey(const ValueKey('jsonTableRowIndex')),
        );
    String order(JsonDocumentController document) => [
      for (final row in document.document.childrenOf(document.document.root!))
        document.document.childrenOf(row).first.value,
    ].join();

    const rows = '[{"id": 0}, {"id": 1}, {"id": 2}, {"id": 3}]';

    testWidgets('the row number drags a row', (tester) async {
      final document = await table(tester, rows);
      final gesture = await tester.startGesture(
        tester.getCenter(numberOf(document, 0)),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, 20));
      await gesture.moveTo(
        tester.getBottomLeft(rowOf(document, 2)) - const Offset(-10, 3),
      );
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(order(document), '1203');
      expect(document.undoCount, 1);
      // A tap still opens the menu.
      await tester.tap(numberOf(document, 1), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move up'));
      await tester.pumpAndSettle();
      expect(order(document), '2103');
    });

    testWidgets('a finger holds the number first', (tester) async {
      final document = await table(
        tester,
        rows,
        platform: TargetPlatform.android,
      );
      final gesture = await tester.startGesture(
        tester.getCenter(numberOf(document, 3)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveTo(tester.getTopLeft(rowOf(document, 1)));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(order(document), '0312');
    });

    testWidgets('selected rows go together', (tester) async {
      final document = await table(tester, rows);
      session.selectRows([
        for (final i in [0, 2]) document.nodeAtPath([i])!.id,
      ]);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(numberOf(document, 0)),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, 20));
      await gesture.moveTo(
        tester.getBottomLeft(rowOf(document, 3)) + const Offset(10, 90),
      );
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(order(document), '1302');
      expect(document.undoCount, 1);
      expect(session.selectionCount, 2);
    });

    testWidgets('Alt with an arrow moves the row of a cell', (tester) async {
      final document = await table(tester, rows);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      Future<void> alt(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
      }

      session.setActiveRow(document.nodeAtPath([1])!.id);
      await tester.tapAt(const Offset(1000, 600));
      await tester.pumpAndSettle();
      await alt(LogicalKeyboardKey.arrowDown);
      expect(order(document), '0213');
      await alt(LogicalKeyboardKey.arrowUp);
      await alt(LogicalKeyboardKey.arrowUp);
      expect(order(document), '1023');
      await alt(LogicalKeyboardKey.arrowUp);
      expect(document.undoCount, 3);
    });

    testWidgets('sorted or filtered rows stay', (tester) async {
      final document = await table(tester, rows);
      session.setSort(session.columns.single.id, ascending: false);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(numberOf(document, 0)),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, -80));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(document.canUndo, isFalse);
    });

    Finder header(String label) =>
        find.byKey(ValueKey('jsonTableHeader-$label'));
    Offset edge(WidgetTester tester, String label) =>
        tester.getTopRight(header(label)) + const Offset(-3, 10);

    const people =
        '[{"id": 1, "name": "A rather long name for a person", "x": 1}]';

    testWidgets('dragging a header edge resizes the column', (tester) async {
      final document = await table(tester, people, readOnly: true);
      final before = tester.getSize(header('id')).width;
      await tester.dragFrom(
        edge(tester, 'id'),
        const Offset(50, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(header('id')).width, before + 50);
      expect(session.columnWidths, {'id': before + 50});
      expect(session.sortColumnId, isNull);
      // Cells follow.
      final cell = find.textContaining('A rather');
      expect(
        tester.getTopLeft(cell).dx,
        greaterThan(tester.getTopLeft(header('name')).dx),
      );
      // Not narrower than the limit, and new data keeps it.
      await tester.dragFrom(edge(tester, 'id'), const Offset(-900, 0));
      await tester.pumpAndSettle();
      expect(session.columnWidths['id'], 48);
      document.load('[{"id": 5, "other": 1}]');
      await tester.pumpAndSettle();
      expect(tester.getSize(header('id')).width, 48);
      session.setColumnWidths({});
      await tester.pumpAndSettle();
      expect(tester.getSize(header('id')).width, before);
    });

    testWidgets('a double tap fits the content', (tester) async {
      await table(tester, people);
      final at = edge(tester, 'name');
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(session.columnWidths['name'], greaterThan(300));
      final x = edge(tester, 'x');
      await tester.tapAt(x);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(x);
      await tester.pumpAndSettle();
      expect(session.columnWidths['x'], lessThan(120));
    });

    testWidgets('keyboard, right to left, and switched off', (tester) async {
      await table(tester, people, direction: TextDirection.rtl);
      final before = tester.getSize(header('id')).width;
      await tester.dragFrom(
        tester.getTopLeft(header('id')) + const Offset(3, 10),
        const Offset(-40, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(session.columnWidths['id'], before + 40);
      Focus.of(
        tester.element(
          find.descendant(of: header('id'), matching: find.text('id')),
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(session.columnWidths['id'], before + 24);
      await table(
        tester,
        people,
        options: const JsonTableOptions(resizableColumns: false),
      );
      expect(header('id'), findsNothing);
    });

    testWidgets('many columns of different widths', (tester) async {
      final wide = [for (var i = 0; i < 120; i++) '"c$i": $i'].join(',');
      final document = await table(
        tester,
        '[{$wide}]',
        options: const JsonTableOptions(maxColumns: 200),
      );
      session.setColumnWidths({'c0': 600, 'c3': 50, 'c119': 400});
      await tester.pumpAndSettle();
      final row = document.nodeAtPath([0])!;
      await tester.drag(find.text('c1'), const Offset(-40000, 0));
      await tester.pumpAndSettle();
      expect(row.childCount, 120);
      expect(header('c119'), findsOne);
      expect(tester.getSize(header('c119')).width, 400);
      expect(
        tester.getTopLeft(find.text('119')).dx,
        greaterThan(tester.getTopLeft(header('c119')).dx),
      );
      // The last column ends where the table does.
      expect(tester.getTopRight(header('c119')).dx, closeTo(1200, 1));
    });

    test('widths are checked', () {
      final document = load('[]');
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      var changes = 0;
      session.addListener(() => changes++);
      session
        ..setColumnWidth('a', 100)
        ..setColumnWidth('a', 100)
        ..setColumnWidth('b', 99999)
        ..setColumnWidths({'a': 100, 'b': 2000});
      expect(changes, 2);
      session.setColumnWidth('b', null);
      expect(session.columnWidths, {'a': 100});
      expect(
        () => session.setColumnWidth('a', double.nan),
        throwsArgumentError,
      );
      expect(() => session.setColumnWidth('a', 0), throwsArgumentError);
    });
  });
}
