import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';

import 'support/button_finders.dart';

import 'package:flutter_json_tree/src/widgets/json_table.dart'
    show resolveJsonTableColumnWidth;

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 900, height: 600, child: child)),
);

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..loadValue(data);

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
      final session = JsonTableSession(document: controller);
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
      expect(session.searchMatches.single.columnId.segments, contains('name'));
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
      final session = JsonTableSession(document: controller);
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
      expect(session.columns, hasLength(2));
      final nested = session.columns
          .singleWhere(
            (column) =>
                column.segments.length == 2 &&
                column.segments[0] == 'a' &&
                column.segments[1] == 'b',
          )
          .id;
      expect(session.setSearchColumn(nested).succeeded, isTrue);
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
      final session = JsonTableSession(document: controller);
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
      final deep = session.columns
          .singleWhere(
            (column) =>
                column.segments.length == 2 &&
                column.segments[0] == 'nested' &&
                column.segments[1] == 'deep',
          )
          .id;
      expect(session.setSearchColumn(deep).succeeded, isTrue);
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
      final session = JsonTableSession(document: controller);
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
      expect(zzMatches.first.columnId.segments, contains('name'));
      expect(zzMatches.last.columnId.segments, contains('tag'));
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
      await tester.tap(buttonLabeled('Replace all'));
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
      await tester.tap(buttonLabeled('Replace all'));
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
            // Deny the second row's name cell via canEdit to force a
            // failed batch.
            canEdit: (node, action) =>
                !(action == JsonEditAction.editValue &&
                    node.key == 'name' &&
                    node.value == 'x2'),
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
      await tester.tap(buttonLabeled('Replace all'));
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
      await tester.tap(buttonLabeled('Replace all'));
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
      expect(buttonLabeled('Replace all'), findsNothing);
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
      await tester.tap(buttonLabeled('Replace all'));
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
    testWidgets('searchMatches is one immutable snapshot per replacement', (
      tester,
    ) async {
      final document = _controller([
        {'name': 'a'},
        {'name': 'b'},
      ]);
      addTearDown(document.dispose);
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: document, session: session)),
      );
      await tester.pump();
      final columnId = session.columns.single.id;
      final first = JsonTableSearchMatch(
        rowId: const JsonNodeId(1),
        columnId: columnId,
      );
      final second = JsonTableSearchMatch(
        rowId: const JsonNodeId(2),
        columnId: columnId,
      );

      session.updateSearchMatchesSilently([first], null);
      final before = session.searchMatches;
      expect(before, [first]);
      expect(identical(before, session.searchMatches), isTrue);

      session.updateSearchMatchesSilently([first, second], null);
      expect(before, [first]);
      expect(session.searchMatches, [first, second]);
    });
  });

  group('column width validation', () {
    test('CORE-05 rejects non-finite, zero and negative widths', () {
      expect(() => resolveJsonTableColumnWidth(0), throwsArgumentError);
      expect(() => resolveJsonTableColumnWidth(-1), throwsArgumentError);
      expect(
        () => resolveJsonTableColumnWidth(double.nan),
        throwsArgumentError,
      );
      expect(
        () => resolveJsonTableColumnWidth(double.infinity),
        throwsArgumentError,
      );
    });

    test('clamps valid widths to the 64 pixel minimum', () {
      expect(resolveJsonTableColumnWidth(1), 64);
      expect(resolveJsonTableColumnWidth(160), 160);
    });

    test('invalid values fail the debug assertion at construction', () {
      expect(() => JsonTableOptions(columnWidth: 0), throwsAssertionError);
      expect(
        () => JsonTableOptions(columnWidth: double.nan),
        throwsAssertionError,
      );
    });

    testWidgets('a valid width builds without error', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const JsonTable(
            data: [
              {'id': 1},
            ],
            options: JsonTableOptions(columnWidth: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
  group('G6 public Table and search contract', () {
    testWidgets('VIEW-01 Table snippet selects, sorts, scopes and searches', (
      tester,
    ) async {
      final document = _controller({
        'items': [
          {'name': 'Zoe', 'price': 3},
          {'name': 'Ada', 'price': 1},
        ],
      });
      addTearDown(document.dispose);
      final editor = JsonEditorController(
        document: document,
        initialMode: JsonEditorMode.table,
      );
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonEditor.controlled(
            controller: editor,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      final table = editor.tableSession;
      expect(table.isMounted, isTrue);
      final result = table.selectTarget(['items']);
      expect(result.succeeded, isTrue);
      expect(result.failure, isNull);
      expect(result.targetPath, ['items']);
      expect(
        () => table.columns.add(table.columns.first),
        throwsUnsupportedError,
      );
      final price = table.columns.singleWhere(
        (column) =>
            column.segments.length == 1 && column.segments.first == 'price',
      );
      expect(price.label, 'price');
      expect(table.setSort(price.id, ascending: true).succeeded, isTrue);
      expect(table.setSearchColumn(price.id).succeeded, isTrue);
      table.search('3');
      expect(table.searchMatchCount, 1);
      expect(table.currentSearchMatch?.columnId, price.id);
      expect(table.sortColumnId, price.id);
      expect(table.searchColumnId, price.id);
      // Selecting the current path is a no-op success that preserves state.
      expect(table.selectTarget(['items']).succeeded, isTrue);
      expect(table.sortColumnId, price.id);
      expect(table.searchColumnId, price.id);
      await tester.pump();
      expect(
        tester.getTopLeft(find.text('Ada')).dy,
        lessThan(tester.getTopLeft(find.text('Zoe')).dy),
      );
    });

    testWidgets('VIEW-01 target failures preserve the previous target', (
      tester,
    ) async {
      final document = _controller({
        'items': [
          {'name': 'Zoe', 'price': 3},
          {'name': 'Ada', 'price': 1},
        ],
        'other': [
          {'x': 1},
        ],
        'scalars': [1, 2],
      });
      addTearDown(document.dispose);
      final fixedSession = JsonTableSession(document: document);
      addTearDown(fixedSession.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            key: const ValueKey('fixed'),
            document: document,
            session: fixedSession,
            readOnly: true,
            options: const JsonTableOptions(targetPath: ['items']),
          ),
        ),
      );
      await tester.pump();
      expect(
        fixedSession.selectTarget(['other']).failure,
        JsonTableTargetFailure.fixedByOptions,
      );
      expect(fixedSession.targetPath, ['items']);

      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            key: const ValueKey('normal'),
            document: document,
            session: session,
            readOnly: false,
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      expect(session.targetPath, ['items']);
      final price = session.columns.singleWhere(
        (column) =>
            column.segments.length == 1 && column.segments.first == 'price',
      );
      expect(session.setSort(price.id, ascending: true).succeeded, isTrue);
      expect(session.setSearchColumn(price.id).succeeded, isTrue);
      expect(
        session.selectTarget(['missing']).failure,
        JsonTableTargetFailure.notFound,
      );
      expect(
        session.selectTarget(['scalars']).failure,
        JsonTableTargetFailure.notTabular,
      );
      expect(
        session.selectTarget(['items', 0]).failure,
        JsonTableTargetFailure.notTabular,
      );
      expect(session.targetPath, ['items']);
      expect(session.sortColumnId, price.id);
      expect(session.searchColumnId, price.id);

      // An invalid open cell draft blocks the switch and keeps the draft.
      await tester.tap(find.text('3'));
      await tester.pump();
      final field = find.byKey(const ValueKey('jsonTableCellField'));
      expect(field, findsOneWidget);
      await tester.enterText(field, 'not-a-number');
      await tester.pump();
      expect(
        session.selectTarget(['other']).failure,
        JsonTableTargetFailure.blockedByEdit,
      );
      expect(session.targetPath, ['items']);
      expect(field, findsOneWidget);
      expect(document.nodeAtPath(['items', 0, 'price'])!.value, 3);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
    });

    testWidgets('VIEW-01 target change clears scoped state and retains query', (
      tester,
    ) async {
      final document = _controller({
        'items': [
          {'name': 'cat', 'price': 3},
          {'name': 'dog', 'price': 1},
        ],
        'other': [
          {'name': 'cat', 'price': 2},
        ],
      });
      addTearDown(document.dispose);
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: document,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      expect(session.selectTarget(['items']).succeeded, isTrue);
      final price = session.columns.singleWhere(
        (column) =>
            column.segments.length == 1 && column.segments.first == 'price',
      );
      expect(session.setSort(price.id, ascending: true).succeeded, isTrue);
      expect(session.setSearchColumn(price.id).succeeded, isTrue);
      final row = document.document.nodeAtPath(['items', 0])!;
      session
        ..setActiveRow(row.id)
        ..selectRows([row.id]);
      session.search('3');
      expect(session.searchMatchCount, 1);

      final switched = session.selectTarget(['other']);
      expect(switched.succeeded, isTrue);
      expect(switched.targetPath, ['other']);
      expect(session.sortColumnId, isNull);
      expect(session.sortAscending, isTrue);
      expect(session.searchColumnId, isNull);
      expect(session.activeRowId, isNull);
      expect(session.selectedRowCount, 0);
      expect(session.searchQuery, '3');
      expect(session.searchMatchCount, 0);
      expect(
        session.setSort(price.id, ascending: true).failure,
        JsonTableColumnFailure.invalidColumn,
      );
      expect(
        session.setSearchColumn(price.id).failure,
        JsonTableColumnFailure.invalidColumn,
      );
      expect(session.sortColumnId, isNull);
      expect(session.searchColumnId, isNull);
    });

    testWidgets(
      'VIEW-02 typed column IDs are unique and reject foreign/stale IDs',
      (tester) async {
        final document = _controller({
          'items': [
            {
              'a.b': 'literal dotted',
              'a': {'b': 'nested'},
              '0': 'numeric string',
              'list': ['index zero'],
              'price': 1,
            },
          ],
          'other': [
            {'price': 2, 'a.b': 'x'},
          ],
        });
        addTearDown(document.dispose);
        final session = JsonTableSession(document: document);
        addTearDown(session.dispose);
        await tester.pumpWidget(
          _wrap(JsonTable.controlled(document: document, session: session)),
        );
        await tester.pump();
        expect(session.selectTarget(['items']).succeeded, isTrue);
        JsonTableColumn columnWith(List<Object> segments) =>
            session.columns.singleWhere(
              (column) =>
                  column.segments.length == segments.length &&
                  [
                    for (var i = 0; i < segments.length; i++)
                      column.segments[i] == segments[i] &&
                          column.segments[i].runtimeType ==
                              segments[i].runtimeType,
                  ].every((same) => same),
            );
        final literal = columnWith(['a.b']);
        final nested = columnWith(['a', 'b']);
        final numericString = columnWith(['0']);
        final indexZero = columnWith(['list', 0]);
        final ids = {literal.id, nested.id, numericString.id, indexZero.id};
        expect(ids, hasLength(4));
        expect(nested.segments, ['a', 'b']);
        expect(numericString.segments.single, isA<String>());
        expect(indexZero.segments.last, 0);
        expect(indexZero.segments.last, isA<int>());
        expect(nested.label, 'a.b');
        expect(literal.label, isNot(nested.label));
        expect(indexZero.label, 'list[0]');

        final itemsPrice = columnWith(['price']).id;
        expect(session.selectTarget(['other']).succeeded, isTrue);
        expect(session.columns, hasLength(2));
        expect(
          session.setSort(itemsPrice, ascending: true).failure,
          JsonTableColumnFailure.invalidColumn,
        );
        expect(
          session.setSearchColumn(itemsPrice).failure,
          JsonTableColumnFailure.invalidColumn,
        );
        expect(session.sortColumnId, isNull);
        expect(session.searchColumnId, isNull);

        final otherPrice = session.columns
            .singleWhere(
              (column) =>
                  column.segments.length == 1 &&
                  column.segments.first == 'price',
            )
            .id;
        expect(session.setSort(otherPrice, ascending: true).succeeded, isTrue);
        document.loadValue({
          'items': [
            {'price': 1},
          ],
          'other': [
            {'price': 2},
          ],
        });
        await tester.pump();
        expect(session.selectTarget(['other']).succeeded, isTrue);
        expect(
          session.setSort(otherPrice, ascending: true).failure,
          JsonTableColumnFailure.invalidColumn,
        );
        expect(session.sortColumnId, isNull);
      },
    );

    testWidgets('VIEW-03 Table immediate search, navigation and clear', (
      tester,
    ) async {
      final document = _controller([
        {'name': '😀 alpha'},
        {'name': 'beta'},
      ]);
      addTearDown(document.dispose);
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: document,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(showRowActions: false),
          ),
        ),
      );
      await tester.pump();
      session.setSearchOptions(const JsonSearchOptions(caseSensitive: true));
      session.search('alpha');
      expect(session.searchQuery, 'alpha');
      expect(session.searchMatchCount, 1);
      expect(session.searchMatches.single.columnId.segments, ['name']);
      expect(session.currentSearchMatchIndex, 0);
      expect(session.nextMatch(), isTrue);
      expect(session.previousMatch(), isTrue);
      expect(session.nextMatch(), isTrue);
      session.setFilterToMatches(true);
      expect(session.filterToMatches, isTrue);
      expect(session.displayedRowCount, 1);
      session.clearSearch();
      expect(session.searchQuery, isEmpty);
      expect(session.searchMatchCount, 0);
      expect(session.currentSearchMatchIndex, -1);
      expect(session.searchOptions.caseSensitive, isTrue);
      expect(session.displayedRowCount, 2);
      expect(session.nextMatch(), isFalse);
      expect(session.previousMatch(), isFalse);
      session.setFilterToMatches(false);
    });
  });
}
