import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 900, height: 600, child: child)),
);

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..load(data);

Future<void> _openFind(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Find'));
  await tester.tap(find.text('Find'));
  await tester.pump();
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(find.byKey(const ValueKey('jsonFindField')), query);
  await tester.pump();
  await tester.pump();
}

void main() {
  group('Phase 6: Table search', () {
    testWidgets('matches off-screen rows and counts primitive cells', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = [
        for (var i = 0; i < 40; i++) {'id': i, 'name': 'person-$i'},
        {'id': 99, 'name': 'needle'},
      ];
      final controller = _controller(data);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: controller, readOnly: true)),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'needle');
      expect(find.text('1 of 1'), findsOneWidget);
      // The matched row was revealed by scrolling (the find field's own
      // text also matches 'needle').
      expect(find.text('needle'), findsWidgets);
    });

    testWidgets('excludes headers, missing, collections, hidden columns', (
      tester,
    ) async {
      final controller = _controller([
        {
          'name': 'Ada',
          'meta': {'score': 10},
          'secretA': 'needle',
          'secretB': 'needle',
        },
        {'name': 'Bob'}, // missing meta.score and secrets
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(maxColumns: 2),
          ),
        ),
      );
      await tester.pump();
      await _openFind(tester);
      // 'name' is a header word and also appears as values would; search
      // the header label itself: headers are excluded but values match.
      await _search(tester, 'meta.score');
      expect(find.text('No matches'), findsOneWidget);
      await _search(tester, 'needle');
      // secretA/secretB columns are hidden by maxColumns=2.
      expect(find.text('No matches'), findsOneWidget);
      expect(find.textContaining('+2 hidden'), findsOneWidget);
      expect(session.searchMatches, isEmpty);
      // Collection summaries are excluded: only the primitive 10 matches.
      await _search(tester, 'Ada');
      expect(find.text('1 of 1'), findsOneWidget);
      expect(session.searchMatches.single.columnIdentity, contains('name'));
    });

    testWidgets('scope resolves by segments with dotted keys', (tester) async {
      final controller = _controller([
        {
          'a.b': 'needle',
          'a': {'b': 'hay'},
        },
        {
          'a.b': 'hay',
          'a': {'b': 'needle'},
        },
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'needle');
      expect(find.text('1 of 2'), findsOneWidget);
      // Scope to the nested a.b column only: one match (second row).
      final identities = session.searchMatches
          .map((m) => m.columnIdentity)
          .toSet();
      expect(identities, hasLength(2));
      final nested = identities.firstWhere((id) => id.contains('"a","b"'));
      session.setSearchColumn(nested);
      // Rebuild with the same widget tree (state preserved) so the new
      // scope recomputes matches.
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      expect(session.searchMatchCount, 1);
      final row = controller.document.nodeById(
        session.searchMatches.single.rowId,
      );
      expect(row?.arrayIndex, 1);
    });

    testWidgets('scoped search resolves flattened nested columns', (
      tester,
    ) async {
      final controller = _controller([
        {
          'first': 'needle',
          'nested': {'deep': 'hay'},
        },
        {
          'first': 'hay',
          'nested': {'deep': 'needle'},
        },
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession();
      addTearDown(session.dispose);
      Widget table() => _wrap(
        JsonTable.controlled(
          document: controller,
          session: session,
          readOnly: true,
        ),
      );
      await tester.pumpWidget(table());
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'needle');
      expect(session.searchMatchCount, 2);
      final deep = session.searchMatches
          .map((m) => m.columnIdentity)
          .firstWhere((id) => id.contains('"nested","deep"'));
      session.setSearchColumn(deep);
      await tester.pumpWidget(table());
      await tester.pump();
      expect(session.searchMatchCount, 1);
      expect(
        controller.document
            .nodeById(session.searchMatches.single.rowId)
            ?.arrayIndex,
        1,
      );
    });

    testWidgets('filter matching rows keeps only matching rows', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
        {'name': 'Ada Junior'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: controller, readOnly: true)),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'Ada');
      expect(find.text('Bob'), findsOneWidget);
      await tester.tap(find.byTooltip('Show only matches'));
      await tester.pump();
      expect(find.text('Bob'), findsNothing);
      // 'Ada' also matches the find field's own text.
      expect(find.text('Ada'), findsWidgets);
      expect(find.text('Ada Junior'), findsOneWidget);
    });

    testWidgets('results follow sorted order then column order', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'zz-needle', 'tag': 'needle'},
        {'name': 'aa-needle', 'tag': 'hay'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('name'));
      await tester.pump(); // sort ascending by name: aa row first
      await _openFind(tester);
      await _search(tester, 'needle');
      expect(session.searchMatchCount, 3);
      final firstRow = controller.document.nodeById(
        session.searchMatches.first.rowId,
      );
      expect(firstRow?.arrayIndex, 1); // aa-needle row sorted first
      // Within the aa row, name precedes tag (tag has no match there);
      // within zz row, name match precedes tag match in column order.
      final zzMatches = session.searchMatches
          .where((m) => m.rowId != session.searchMatches.first.rowId)
          .toList();
      expect(zzMatches, hasLength(2));
      expect(zzMatches.first.columnIdentity, contains('name'));
      expect(zzMatches.last.columnIdentity, contains('tag'));
    });

    testWidgets('replace all is one atomic batch and undoes once', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'cat', 'count': 1},
        {'name': 'cat', 'count': 2},
      ]);
      addTearDown(controller.dispose);
      var changes = 0;
      controller.documentListenable.addListener(() => changes++);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: controller, readOnly: false)),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'cat');
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        'dog',
      );
      await tester.pump();
      final before = changes;
      await tester.tap(find.text('Replace all'));
      await tester.pump();
      expect(changes, before + 1); // exactly one change notification batch
      expect(controller.toJson(), [
        {'name': 'dog', 'count': 1},
        {'name': 'dog', 'count': 2},
      ]);
      expect(controller.undoCount, 1);
      controller.undo();
      await tester.pump();
      expect(controller.toJson(), [
        {'name': 'cat', 'count': 1},
        {'name': 'cat', 'count': 2},
      ]);
      // Matches recomputed after undo.
      expect(find.text('1 of 2'), findsOneWidget);
    });

    testWidgets('replace all keeps out-of-range capture references literal', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'a12'},
        {'name': 'b3'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: controller, readOnly: false)),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, r'(\d+)');
      await tester.tap(find.byTooltip('Regex'));
      await tester.pump();
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        r'<$9>',
      );
      await tester.pump();
      await tester.tap(find.text('Replace all'));
      await tester.pump();
      expect(controller.toJson(), [
        {'name': r'a<$9>'},
        {'name': r'b<$9>'},
      ]);
    });

    testWidgets('failed batch changes nothing and reports the cell', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'x1', 'count': '10'},
        {'name': 'x2', 'count': '20'},
      ]);
      addTearDown(controller.dispose);
      JsonEditResult? rejected;
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            readOnly: false,
            onEditRejected: (result) => rejected = result,
            options: JsonTableOptions(
              // Deny the second row's name cell via canEdit to force a
              // failed batch.
              canEdit: (node, action) =>
                  !(action == JsonEditAction.editValue &&
                      node.key == 'name' &&
                      node.value == 'x2'),
            ),
          ),
        ),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'x');
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        'y',
      );
      await tester.pump();
      await tester.tap(find.text('Replace all'));
      await tester.pump();
      // Nothing changed; the offending cell (row 2) is reported.
      expect(controller.toJson(), [
        {'name': 'x1', 'count': '10'},
        {'name': 'x2', 'count': '20'},
      ]);
      expect(find.textContaining('row 2'), findsOneWidget);
      expect(rejected, isNull);
      // Query is preserved.
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);
    });

    testWidgets('invalid typed replacement changes nothing', (tester) async {
      final controller = _controller([
        {'count': 10},
        {'count': 20},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: controller, readOnly: false)),
      );
      await tester.pump();
      await _openFind(tester);
      // '0' hits both numbers; replacement 'x' cannot stay a number under
      // preserve typing, so the whole batch must be rejected.
      await _search(tester, '0');
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        'x',
      );
      await tester.pump();
      await tester.tap(find.text('Replace all'));
      await tester.pump();
      expect(controller.toJson(), [
        {'count': 10},
        {'count': 20},
      ]);
      expect(find.textContaining('Cannot replace'), findsOneWidget);
    });

    testWidgets('replace all respects canEdit in read-only gate', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'cat'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: controller, readOnly: true)),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'cat');
      expect(find.byTooltip('Toggle replace'), findsNothing);
      expect(find.text('Replace all'), findsNothing);
    });

    testWidgets('Ctrl+F toggles table find', (tester) async {
      final controller = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: controller, readOnly: true)),
      );
      await tester.pump();
      // Tab to a focusable control first so key events reach the pane.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);
    });

    testWidgets('search state is independent of tree and code sessions', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'alpha'},
      ]);
      addTearDown(controller.dispose);
      final editor = JsonEditorController(
        document: controller,
        initialMode: JsonEditorMode.table,
      );
      addTearDown(editor.dispose);
      editor.treeSession.search('tree-q');
      editor.codeSession.updateSearch(
        query: 'code-q',
        options: JsonSearchOptions.defaults,
        source: 'code-q',
      );
      await tester.pumpWidget(
        _wrap(JsonEditor.controlled(controller: editor, readOnly: true)),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'alpha');
      expect(editor.tableSession.searchQuery, 'alpha');
      expect(editor.treeSession.searchQuery, 'tree-q');
      expect(editor.codeSession.searchQuery, 'code-q');
    });

    testWidgets('replace all fires onChanged exactly once', (tester) async {
      var changes = 0;
      await tester.pumpWidget(
        _wrap(
          JsonTable(
            data: [
              {'name': 'cat', 'count': 1},
              {'name': 'cat', 'count': 2},
            ],
            readOnly: false,
            onChanged: (_) => changes++,
          ),
        ),
      );
      await tester.pump();
      await _openFind(tester);
      await _search(tester, 'cat');
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        'dog',
      );
      await tester.pump();
      expect(changes, 0);
      await tester.tap(find.text('Replace all'));
      await tester.pump();
      // The whole batch is one document change, reported once through the
      // owned widget's onChanged callback (not just listenable ticks).
      expect(changes, 1);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Text && widget.data == 'dog',
        ),
        findsNWidgets(2),
      );
    });

    testWidgets(
      'revealing a match in an off-screen column scrolls horizontally',
      (tester) async {
        tester.view.physicalSize = const Size(900, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = _controller([
          {
            'c0': 'v0',
            'c1': 'v1',
            'c2': 'v2',
            'c3': 'v3',
            'c4': 'v4',
            'c5': 'v5',
            'c6': 'v6',
            'c7': 'v7',
            'c8': 'v8',
            'c9': 'needle-col',
          },
        ]);
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(JsonTable.controlled(document: controller, readOnly: true)),
        );
        await tester.pump();
        // The needle cell starts off-screen to the right: it exists in the
        // tree but cannot be hit at its center inside the viewport.
        final needleCell = find.byWidgetPredicate(
          (widget) => widget is Text && widget.data == 'needle-col',
        );
        expect(needleCell, findsOneWidget);
        expect(needleCell.hitTestable(), findsNothing);
        await _openFind(tester);
        await _search(tester, 'needle-col');
        await tester.pump();
        expect(find.text('1 of 1'), findsOneWidget);
        // Reveal scrolled horizontally: the cell is now hit-testable at its
        // center within the 900px viewport.
        expect(needleCell.hitTestable(), findsOneWidget);
        final center = tester.getCenter(needleCell.hitTestable());
        expect(center.dx, greaterThan(0));
        expect(center.dx, lessThan(900));
      },
    );
  });

  group('match snapshots', () {
    test('searchMatches is one immutable snapshot per replacement', () {
      final session = JsonTableSession();
      addTearDown(session.dispose);
      const first = JsonTableSearchMatch(
        rowId: JsonNodeId(1),
        columnIdentity: 'name',
      );
      const second = JsonTableSearchMatch(
        rowId: JsonNodeId(2),
        columnIdentity: 'name',
      );

      session.updateSearchMatchesSilently(const [first], null);
      final before = session.searchMatches;
      expect(before, const [first]);
      expect(identical(before, session.searchMatches), isTrue);

      session.updateSearchMatchesSilently(const [first, second], null);
      expect(before, const [first]);
      expect(session.searchMatches, const [first, second]);
    });
  });
}
