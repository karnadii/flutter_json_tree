import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';

Widget _wrap(Widget child) => MaterialApp(
  // 1200 wide (tests that widen the view get the room the measured
  // toolbar labels need; the default 800px surface still caps the rest).
  home: Scaffold(body: SizedBox(width: 1200, height: 600, child: child)),
);

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..loadValue(data);

void main() {
  group('external session changes rebuild JsonTable', () {
    testWidgets('programmatic row selection shows checkboxes', (tester) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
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
            style: const JsonEditorStyle(
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      final firstId = controller.document.nodeAtPath([0])!.id;
      Checkbox box() => tester.widget(
        find.byKey(ValueKey('jsonTableRowCheckbox-${firstId.index}')),
      );

      session.setSelectedRows([firstId]);
      await tester.pump();
      expect(box().value, isTrue);
      expect(find.text('1 selected'), findsOneWidget);

      session.clearRowSelection();
      await tester.pump();
      expect(box().value, isFalse);
      expect(find.text('1 selected'), findsNothing);
    });

    testWidgets('programmatic sort reorders rows', (tester) async {
      final controller = _controller([
        {'name': 'b'},
        {'name': 'a'},
        {'name': 'c'},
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
      double yOf(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(yOf('b'), lessThan(yOf('a')));

      final nameColumn = session.columns.singleWhere(
        (column) =>
            column.segments.length == 1 && column.segments.first == 'name',
      );
      expect(session.setSort(nameColumn.id, ascending: true).succeeded, isTrue);
      await tester.pump();
      expect(yOf('a'), lessThan(yOf('b')));
      expect(yOf('b'), lessThan(yOf('c')));
    });

    testWidgets('programmatic target selection switches arrays', (
      tester,
    ) async {
      final controller = _controller({
        'x': [
          {'v': 1},
        ],
        'y': [
          {'v': 2},
          {'v': 3},
        ],
      });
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
      expect(find.text('1'), findsWidgets);

      final target = session.selectTarget(const ['y']);
      expect(target.succeeded, isTrue);
      expect(target.targetPath, const ['y']);
      await tester.pump();
      expect(find.text('2'), findsWidgets);
      expect(find.text('3'), findsWidgets);
    });

    testWidgets('programmatic search visibility and query update UI', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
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
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);

      session.setSearchVisible(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);

      session.search('Ada');
      await tester.pump();
      expect(find.text('1 of 1'), findsOneWidget);
      expect(session.searchMatchCount, 1);
    });

    testWidgets('session listeners notified when matches change after edit', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller)..search('Ada');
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
      expect(session.searchMatchCount, 1);

      var notifications = 0;
      session.addListener(() => notifications++);
      final nameId = controller.document.nodeAtPath([0, 'name'])!.id;
      expect(controller.setValue(nameId, 'Zed').applied, isTrue);
      await tester.pump();
      await tester.pump();

      expect(session.searchMatchCount, 0);
      expect(notifications, greaterThan(0));
    });

    testWidgets('swapping the session rebinds external updates', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(controller.dispose);
      final first = JsonTableSession(document: controller);
      addTearDown(first.dispose);
      final second = JsonTableSession(document: controller);
      addTearDown(second.dispose);

      Widget table(JsonTableSession session) => _wrap(
        JsonTable.controlled(
          document: controller,
          session: session,
          readOnly: true,
        ),
      );

      await tester.pumpWidget(table(first));
      await tester.pump();
      await tester.pumpWidget(table(second));
      await tester.pump();

      first.setSearchVisible(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);

      second.setSearchVisible(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);
    });
  });

  group('read-only toolbar history is unavailable', () {
    testWidgets('JsonCode details expose no undo in read-only mode', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      final aId = controller.document.nodeAtPath(['a'])!.id;
      expect(controller.setValue(aId, 2).applied, isTrue);
      JsonEditorToolbarDetails? captured;
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: true,
            toolbarBuilder: (context, details, defaultToolbar) {
              captured = details;
              return defaultToolbar;
            },
          ),
        ),
      );
      await tester.pump();
      expect(captured, isNotNull);
      expect(captured!.canUndo, isFalse);
      expect(captured!.canRedo, isFalse);
      captured!.undo();
      captured!.redo();
      await tester.pump();
      expect(controller.toJson(), {'a': 2});
    });

    testWidgets('JsonTable details expose no undo in read-only mode', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(controller.dispose);
      final nameId = controller.document.nodeAtPath([0, 'name'])!.id;
      expect(controller.setValue(nameId, 'Anna').applied, isTrue);
      JsonEditorToolbarDetails? captured;
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            toolbarBuilder: (context, details, defaultToolbar) {
              captured = details;
              return defaultToolbar;
            },
          ),
        ),
      );
      await tester.pump();
      expect(captured, isNotNull);
      expect(captured!.canUndo, isFalse);
      expect(captured!.canRedo, isFalse);
      captured!.undo();
      captured!.redo();
      await tester.pump();
      expect(controller.toJson(), [
        {'name': 'Anna'},
      ]);
    });

    testWidgets('Table undo while a cell editor is open cancels the draft', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(controller.dispose);
      final nameId = controller.document.nodeAtPath([0, 'name'])!.id;
      expect(controller.setValue(nameId, 'Anna').applied, isTrue);
      JsonEditorToolbarDetails? captured;
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            readOnly: false,
            toolbarBuilder: (context, details, defaultToolbar) {
              captured = details;
              return defaultToolbar;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Anna'));
      await tester.pump();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Changed');
      await tester.pump();

      captured!.undo();
      await tester.pump();

      // The cell draft was cancelled; document history was not touched.
      expect(find.byType(TextField), findsNothing);
      expect(controller.toJson(), [
        {'name': 'Anna'},
      ]);
      expect(controller.canUndo, isTrue);
    });
  });

  group('external session changes rebuild JsonCode', () {
    testWidgets('programmatic search visibility and matches update UI', (
      tester,
    ) async {
      final controller = _controller({'a': 'Ada', 'b': 'Ada Lovelace'});
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);

      session.setSearchVisible(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);

      session.updateSearch(
        query: 'Ada',
        options: JsonSearchOptions.defaults,
        source: controller.encode(indent: '    '),
        resetCurrent: true,
      );
      await tester.pump();
      expect(find.text('1 of 2'), findsOneWidget);

      session.nextMatch();
      await tester.pump();
      expect(find.text('2 of 2'), findsOneWidget);
    });
  });

  group('session document identity', () {
    testWidgets('code session binding rejects a different controller', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // Two controllers loaded once each share load generation 1.
      final first = _controller({'a': 1});
      addTearDown(first.dispose);
      final second = _controller({'b': 2});
      addTearDown(second.dispose);
      expect(first.loadGeneration, second.loadGeneration);
      final session = JsonCodeSession(document: first);
      addTearDown(session.dispose);
      final secondSession = JsonCodeSession(document: second);
      addTearDown(secondSession.dispose);

      Widget code(JsonDocumentController document, JsonCodeSession session) =>
          _wrap(
            JsonCode.controlled(
              document: document,
              session: session,
              readOnly: false,
              autofocus: true,
            ),
          );
      String fieldText() => tester
          .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
          .controller!
          .text;

      await tester.pumpWidget(code(first, session));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 9}',
      );
      await tester.pump();
      expect(session.isDiverged, isTrue);

      // Remounting the same controller restores the draft.
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      await tester.pumpWidget(code(first, session));
      await tester.pump();
      expect(fieldText(), '{"a": 9}');

      // The same session on a different controller (same generation) is
      // rejected outright instead of restoring a foreign draft.
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      await tester.pumpWidget(code(second, session));
      await tester.pump();
      expect(
        tester.takeException(),
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('must be bound to the supplied document'),
        ),
      );
      expect(session.isDiverged, isTrue);

      // A fresh session bound to the second controller shows its document;
      // the first controller and draft are untouched.
      await tester.pumpWidget(code(second, secondSession));
      await tester.pump();
      expect(fieldText(), '{\n  "b": 2\n}');
      expect(secondSession.isDiverged, isFalse);
      expect(session.isDiverged, isTrue);
      expect(second.toJson(), {'b': 2});
      expect(second.undoCount, 0);
    });

    testWidgets('table session binding rejects a different controller', (
      tester,
    ) async {
      final first = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
      ]);
      addTearDown(first.dispose);
      final second = _controller([
        {'name': 'Cid'},
        {'name': 'Dee'},
      ]);
      addTearDown(second.dispose);
      expect(first.loadGeneration, second.loadGeneration);
      final session = JsonTableSession(document: first);
      addTearDown(session.dispose);
      final secondSession = JsonTableSession(document: second);
      addTearDown(secondSession.dispose);

      Widget table(JsonDocumentController document, JsonTableSession session) =>
          _wrap(
            JsonTable.controlled(
              document: document,
              session: session,
              readOnly: true,
              style: const JsonEditorStyle(
                selectionIndicator: JsonEditorSelectionIndicator.checkbox,
              ),
              options: const JsonTableOptions(enableRowSelection: true),
            ),
          );

      await tester.pumpWidget(table(first, session));
      await tester.pump();
      final firstRowId = first.document.nodeAtPath([0])!.id;
      await tester.tap(
        find.byKey(ValueKey('jsonTableRowCheckbox-${firstRowId.index}')),
      );
      await tester.pump();
      expect(session.selectedRowCount, 1);

      // Remounting the same controller keeps the selection.
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      await tester.pumpWidget(table(first, session));
      await tester.pump();
      expect(session.selectedRowCount, 1);
      expect(find.text('1 selected'), findsOneWidget);

      // A different controller with the same generation and identical
      // node ids is rejected instead of inheriting the selection.
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      await tester.pumpWidget(table(second, session));
      await tester.pump();
      expect(
        tester.takeException(),
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('must be bound to the supplied document'),
        ),
      );
      expect(session.selectedRowCount, 1);
      expect(session.targetId, first.document.root!.id);

      await tester.pumpWidget(table(second, secondSession));
      await tester.pump();
      expect(secondSession.selectedRowCount, 0);
      expect(find.text('1 selected'), findsNothing);
      expect(secondSession.targetId, second.document.root!.id);
    });
  });

  group('G4 binding and notification contract', () {
    testWidgets('LIFE-01 rekey and GlobalKey move keep one active binding', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'items': [
            for (var i = 0; i < 40; i++) {'name': 'row-$i'},
          ],
        });
      addTearDown(document.dispose);
      final treeSession = JsonTreeSession(document: document);
      addTearDown(treeSession.dispose);
      final codeSession = JsonCodeSession(document: document);
      addTearDown(codeSession.dispose);
      final tableSession = JsonTableSession(document: document);
      addTearDown(tableSession.dispose);

      // Tree: selection survives a keyed rekey; the old state's dispose
      // cannot clear the new binding.
      Widget tree(Key key) => JsonTree.controlled(
        key: key,
        document: document,
        session: treeSession,
        readOnly: false,
        showToolbar: false,
        showSearchBar: false,
        showSelectionBar: false,
        showStatusBar: false,
      );
      await tester.pumpWidget(_wrap(tree(const ValueKey('tree-a'))));
      await tester.pump();
      final row = treeSession.document.nodeAtPath(['items', 0, 'name'])!;
      treeSession.toggleSelected(row);
      await tester.pump();
      await tester.pumpWidget(_wrap(tree(const ValueKey('tree-b'))));
      await tester.pump();
      expect(treeSession.isMounted, isTrue);
      expect(treeSession.isSelected(row), isTrue);
      expect(tester.takeException(), isNull);

      // Tree GlobalKey move retains scroll offset and selection.
      final treeKey = GlobalKey();
      await tester.pumpWidget(
        _wrap(KeyedSubtree(key: const ValueKey('p1'), child: tree(treeKey))),
      );
      await tester.pump();
      ScrollableState verticalScrollable() => tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(JsonTree),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                (widget.axisDirection == AxisDirection.down ||
                    widget.axisDirection == AxisDirection.up),
          ),
        ),
      );
      verticalScrollable().position.jumpTo(120);
      await tester.pump();
      final offsetBefore = verticalScrollable().position.pixels;
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              Expanded(
                child: KeyedSubtree(
                  key: const ValueKey('slot'),
                  child: tree(treeKey),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(treeSession.isMounted, isTrue);
      expect(treeSession.isSelected(row), isTrue);
      expect(verticalScrollable().position.pixels, offsetBefore);
      expect(tester.takeException(), isNull);

      // Code: draft survives rekey and GlobalKey move.
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      Widget code(Key key) => JsonCode.controlled(
        key: key,
        document: document,
        session: codeSession,
        readOnly: false,
        autofocus: true,
        showToolbar: false,
        showSearchBar: false,
        showStatusBar: false,
      );
      await tester.pumpWidget(_wrap(code(const ValueKey('code-a'))));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"items":[]}',
      );
      await tester.pump();
      expect(codeSession.isDiverged, isTrue);
      await tester.pumpWidget(_wrap(code(const ValueKey('code-b'))));
      await tester.pump();
      expect(codeSession.isMounted, isTrue);
      final codeField = tester
          .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
          .controller!;
      expect(codeField.text, '{"items":[]}');
      expect(codeSession.isDiverged, isTrue);
      expect(tester.takeException(), isNull);

      // Table: selection survives rekey.
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      Widget table(Key key) => JsonTable.controlled(
        key: key,
        document: document,
        session: tableSession,
        readOnly: true,
        options: const JsonTableOptions(enableRowSelection: true),
        showToolbar: false,
        showSearchBar: false,
        showSelectionBar: false,
        showStatusBar: false,
      );
      await tester.pumpWidget(_wrap(table(const ValueKey('table-a'))));
      await tester.pump();
      final firstRow = document.document.nodeAtPath(['items', 0])!;
      tableSession.setSelectedRows([firstRow.id]);
      await tester.pump();
      await tester.pumpWidget(_wrap(table(const ValueKey('table-b'))));
      await tester.pump();
      expect(tableSession.isMounted, isTrue);
      expect(tableSession.selectedRowIds, contains(firstRow.id));
      expect(tester.takeException(), isNull);
    });

    testWidgets('LIFE-01 Table rekey restores a dirty draft and scroll', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final document = _controller([
        for (var r = 0; r < 40; r++)
          {for (var c = 0; c < 40; c++) 'c$c': 'r${r}_c$c'},
      ]);
      addTearDown(document.dispose);
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      Widget table(Key key) => JsonTable.controlled(
        key: key,
        document: document,
        session: session,
        readOnly: false,
        options: const JsonTableOptions(maxColumns: 40, columnWidth: 160),
        showToolbar: false,
        showSearchBar: false,
        showSelectionBar: false,
        showStatusBar: false,
      );
      ScrollPosition position(Axis axis) {
        final states =
            tester
                .stateList<ScrollableState>(
                  find.descendant(
                    of: find.byType(JsonTable),
                    matching: find.byType(Scrollable),
                  ),
                )
                .where(
                  (state) => switch (axis) {
                    Axis.horizontal =>
                      state.axisDirection == AxisDirection.right ||
                          state.axisDirection == AxisDirection.left,
                    Axis.vertical =>
                      state.axisDirection == AxisDirection.down ||
                          state.axisDirection == AxisDirection.up,
                  },
                )
                .toList()
              ..sort(
                (a, b) => b.position.maxScrollExtent.compareTo(
                  a.position.maxScrollExtent,
                ),
              );
        return states.first.position;
      }

      await tester.pumpWidget(_wrap(table(const ValueKey('table-a'))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('r0_c0'));
      await tester.pumpAndSettle();
      final cellField = find.byKey(const ValueKey('jsonTableCellField'));
      await tester.enterText(cellField, 'draft_c0');
      await tester.pump();

      position(Axis.horizontal).jumpTo(500);
      position(Axis.vertical).jumpTo(180);
      await tester.pumpAndSettle();
      final verticalBefore = position(Axis.vertical).pixels;
      final horizontalBefore = position(Axis.horizontal).pixels;
      expect(verticalBefore, greaterThan(0));
      expect(horizontalBefore, greaterThan(0));

      await tester.pumpWidget(_wrap(table(const ValueKey('table-b'))));
      await tester.pumpAndSettle();

      expect(session.isMounted, isTrue);
      expect(position(Axis.vertical).pixels, verticalBefore);
      expect(position(Axis.horizontal).pixels, horizontalBefore);

      // The draft belongs to row 0, which is outside the restored viewport;
      // bring it back to prove the draft itself survived the rekey.
      position(Axis.vertical).jumpTo(0);
      position(Axis.horizontal).jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonTableCellField')), findsOneWidget);
      expect(tester.widget<TextField>(cellField).controller!.text, 'draft_c0');
      expect(tester.takeException(), isNull);
    });

    testWidgets('LIFE-02 replacing host A with B isolates drafts and guards', (
      tester,
    ) async {
      final documentA = JsonDocumentController()
        ..loadValue([
          {'name': 'Ada', 'age': 42},
        ]);
      addTearDown(documentA.dispose);
      final editorA = JsonEditorController(
        document: documentA,
        initialMode: JsonEditorMode.table,
      );
      addTearDown(editorA.dispose);

      final documentB = JsonDocumentController()..loadValue({'b': 1});
      addTearDown(documentB.dispose);
      final editorB = JsonEditorController(
        document: documentB,
        initialMode: JsonEditorMode.code,
      );
      addTearDown(editorB.dispose);

      Widget host(JsonEditorController controller) => JsonEditor.controlled(
        key: const ValueKey('host'),
        controller: controller,
        readOnly: false,
        showToolbar: false,
        showSearchBar: false,
        showSelectionBar: false,
        showStatusBar: false,
      );

      await tester.pumpWidget(_wrap(host(editorA)));
      await tester.pump();
      await tester.tap(find.text('42'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonTableCellField')),
        'not-a-number',
      );
      await tester.pump();
      expect(editorA.tableSession.isMounted, isTrue);

      // Replace host A with host B while A's cell is dirty.
      await tester.pumpWidget(_wrap(host(editorB)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      {
        final field = tester
            .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
            .controller!;
        await tester.enterText(
          find.byKey(const ValueKey('jsonCodeField')),
          '{"b": 9}',
        );
        await tester.pump();
        expect(field.text, '{"b": 9}');
        final focusBefore = FocusManager.instance.primaryFocus;
        final textBefore = field.text;
        final modeBefore = editorB.mode;

        // A's guard was cleared with host A; requesting a mode on A succeeds
        // and never touches B's draft, document, or focus.
        expect(editorA.requestMode(JsonEditorMode.code), isTrue);
        expect(editorA.mode, JsonEditorMode.code);
        expect(editorB.mode, modeBefore);
        expect(field.text, textBefore);
        expect(FocusManager.instance.primaryFocus, focusBefore);
        expect(documentB.toJson(), {'b': 1});
        expect(editorB.hasPendingCodeDraft, isTrue);
        expect(documentA.toJson(), [
          {'name': 'Ada', 'age': 42},
        ]);
      }
    });

    testWidgets('LIFE-03 duplicate mounts and controller mismatches reject', (
      tester,
    ) async {
      final docA = _controller({'a': 1});
      addTearDown(docA.dispose);
      final docB = _controller({'b': 2});
      addTearDown(docB.dispose);
      expect(docA.loadGeneration, docB.loadGeneration);

      final tree = JsonTreeSession(document: docA);
      addTearDown(tree.dispose);
      final tree2 = JsonTreeSession(document: docA);
      addTearDown(tree2.dispose);

      // Same session twice: second mount throws; first stays usable.
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              Expanded(
                child: JsonTree.controlled(
                  document: docA,
                  session: tree,
                  showToolbar: false,
                  showSearchBar: false,
                  showSelectionBar: false,
                  showStatusBar: false,
                ),
              ),
              Expanded(
                child: JsonTree.controlled(
                  document: docA,
                  session: tree,
                  showToolbar: false,
                  showSearchBar: false,
                  showSelectionBar: false,
                  showStatusBar: false,
                ),
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isA<StateError>());
      expect(tree.isMounted, isTrue);
      final node = tree.document.nodeAtPath(['a'])!;
      tree.setSelected(node, true);
      expect(tree.isSelected(node), isTrue);

      // Different controller (same generation) is rejected too.
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      await tester.pumpWidget(
        _wrap(JsonTree.controlled(document: docB, session: tree)),
      );
      expect(
        tester.takeException(),
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('must be bound to the supplied document'),
        ),
      );
      // The original controller binding still works.
      await tester.pumpWidget(
        _wrap(JsonTree.controlled(document: docA, session: tree)),
      );
      await tester.pump();
      expect(tree.isMounted, isTrue);
      // Two distinct sessions on one document work.
      await tester.pumpWidget(
        _wrap(
          Row(
            children: [
              Expanded(
                child: JsonTree.controlled(document: docA, session: tree),
              ),
              Expanded(
                child: JsonTree.controlled(document: docA, session: tree2),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(tree.isMounted, isTrue);
      expect(tree2.isMounted, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
    });

    testWidgets('LIFE-04 pending draft listenable transitions lazily', (
      tester,
    ) async {
      final document = _controller({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(document: document);
      addTearDown(editor.dispose);
      final pendingEvents = <bool>[];
      final editorEvents = <bool>[];
      editor.pendingCodeDraftListenable.addListener(() {
        pendingEvents.add(editor.pendingCodeDraftListenable.value);
      });
      editor.addListener(() {
        editorEvents.add(editor.hasPendingCodeDraft);
      });

      // Before Code exists: status reads never create the session.
      expect(editor.hasPendingCodeDraft, isFalse);
      expect(editor.pendingCodeDraftListenable.value, isFalse);
      expect(editor.hasCodeSession, isFalse);

      await tester.pumpWidget(
        _wrap(
          JsonEditor.controlled(
            controller: editor,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(editor.hasCodeSession, isFalse);

      expect(editor.requestMode(JsonEditorMode.code), isTrue);
      await tester.pump();
      expect(editor.hasCodeSession, isTrue);
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 5}',
      );
      await tester.pump();
      expect(editor.hasPendingCodeDraft, isTrue);
      expect(pendingEvents, [true]);

      // Further typing while pending does not re-notify the flag.
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 6}',
      );
      await tester.pump();
      expect(editor.hasPendingCodeDraft, isTrue);
      expect(pendingEvents, [true]);

      // Switching modes keeps the draft and the pending indicator.
      expect(editor.requestMode(JsonEditorMode.tree), isTrue);
      await tester.pump();
      expect(editor.mode, JsonEditorMode.tree);
      expect(editor.codeSession.isDiverged, isTrue);
      expect(editor.hasPendingCodeDraft, isTrue);

      // A new load clears the inactive draft and the pending flag.
      document.loadValue({'fresh': 7});
      await tester.pump();
      expect(editor.codeSession.draft, isNull);
      expect(editor.hasPendingCodeDraft, isFalse);
      expect(pendingEvents, [true, false]);
      expect(editorEvents, containsAllInOrder([true, false]));

      // Re-entering Code shows the fresh document.
      expect(editor.requestMode(JsonEditorMode.code), isTrue);
      await tester.pump();
      final field = tester
          .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
          .controller!;
      expect(field.text, contains('"fresh"'));
      expect(editor.hasPendingCodeDraft, isFalse);
      expect(tester.takeException(), isNull);
    });
    testWidgets('LIFE-05 session listeners observe complete state and no-ops', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'x': 1,
          'items': [for (var i = 0; i < 12; i++) i],
        });
      addTearDown(document.dispose);
      final codeSession = JsonCodeSession(document: document);
      addTearDown(codeSession.dispose);

      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: document,
            session: codeSession,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"x": 2}',
      );
      await tester.pump();
      expect(codeSession.canApply, isTrue);

      final codeLog =
          <({bool stale, bool canApply, bool mounted, SchedulerPhase phase})>[];
      codeSession.addListener(() {
        codeLog.add((
          stale: codeSession.isStale,
          canApply: codeSession.canApply,
          mounted: codeSession.isMounted,
          phase: SchedulerBinding.instance.schedulerPhase,
        ));
      });

      // An external edit turns the draft stale; the pane schedules the
      // notification after the frame, and listeners see complete values.
      expect(
        document.setValue(document.nodeAtPath(['x'])!.id, 9).applied,
        isTrue,
      );
      expect(codeLog, isEmpty);
      await tester.pump();
      expect(codeLog, isNotEmpty);
      expect(codeLog.last.stale, isTrue);
      expect(codeLog.last.canApply, isFalse);
      expect(codeLog.last.mounted, isTrue);
      expect(codeLog.last.phase, SchedulerPhase.postFrameCallbacks);
      expect(codeSession.canApply, isFalse);
      expect(codeSession.isStale, isTrue);
      expect(codeSession.apply().failure, JsonCodeDraftFailure.staleDraft);

      // No-op queries/visibility changes emit nothing.
      final countAfterEdit = codeLog.length;
      codeSession.setSearchVisible(codeSession.searchVisible);
      await tester.pump();
      expect(codeLog.length, countAfterEdit);

      // Tree pane: focus, search visibility, inline target, chunk size.
      final treeSession = JsonTreeSession(document: document);
      addTearDown(treeSession.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: document,
            session: treeSession,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTreeOptions(
              initialExpandDepth: 1,
              enableSelection: true,
            ),
          ),
        ),
      );
      await tester.pump();
      final treeLog =
          <
            ({
              String? focusedPath,
              bool searchVisible,
              JsonTreeEditingTarget? editingTarget,
              int? chunkSize,
              int visibleCount,
              SchedulerPhase phase,
            })
          >[];
      treeSession.addListener(() {
        treeLog.add((
          focusedPath: treeSession.focusedPath,
          searchVisible: treeSession.searchVisible,
          editingTarget: treeSession.editingTarget,
          chunkSize: treeSession.chunkSize,
          visibleCount: treeSession.visibleNodes.length,
          phase: SchedulerBinding.instance.schedulerPhase,
        ));
      });

      // Focus change notifies after the frame with the complete path.
      await tester.tap(find.textContaining('x :'));
      await tester.pump();
      expect(treeLog, isNotEmpty);
      expect(treeLog.last.focusedPath, r"$['x']");
      expect(treeLog.last.phase, SchedulerPhase.postFrameCallbacks);

      // Search visibility notifies once with the new value, and repeat
      // requests are no-ops.
      treeLog.clear();
      treeSession.setSearchVisible(true);
      await tester.pump();
      expect(treeLog.length, 1);
      expect(treeLog.single.searchVisible, isTrue);
      treeSession.setSearchVisible(true);
      await tester.pump();
      expect(treeLog.length, 1);

      // Inline target change is observed synchronously and complete.
      treeLog.clear();
      final xNode = treeSession.document.nodeAtPath(['x'])!;
      treeSession.beginEdit(xNode.id);
      expect(treeLog, isNotEmpty);
      expect(treeLog.last.editingTarget?.nodeId, xNode.id);
      expect(treeLog.last.editingTarget?.field, JsonTreeEditField.value);

      // Chunk size change updates state before notifying; same-size no-op
      // emits nothing.
      treeLog.clear();
      treeSession.chunkSize = 2;
      await tester.pump();
      expect(treeLog, isNotEmpty);
      expect(treeLog.last.chunkSize, 2);
      expect(treeLog.last.visibleCount, treeSession.visibleNodes.length);
      final countAfterChunk = treeLog.length;
      treeSession.chunkSize = 2;
      await tester.pump();
      expect(treeLog.length, countAfterChunk);

      // Lifecycle notifications are coalesced after the frame, never during
      // build.
      final lifecycle = JsonTreeSession(document: document);
      addTearDown(lifecycle.dispose);
      final lifecyclePhases = <SchedulerPhase>[];
      lifecycle.addListener(() {
        lifecyclePhases.add(SchedulerBinding.instance.schedulerPhase);
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: document,
            session: lifecycle,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(lifecyclePhases, isNotEmpty);
      expect(
        lifecyclePhases,
        everyElement(equals(SchedulerPhase.postFrameCallbacks)),
      );
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      expect(lifecycle.isMounted, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('LIFE-06 latest async load wins and disposal is safe', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'initial': 0});
      addTearDown(document.dispose);
      final session = JsonCodeSession(document: document);
      final oldSource = jsonEncode({
        'old': [
          for (var i = 0; i < 2000; i++) {'i': i},
        ],
      });
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: document,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"initial": 5}',
      );
      await tester.pump();
      expect(session.isDiverged, isTrue);

      late Future<void> olderLoad;
      late Future<void> newerLoad;
      await tester.runAsync(() async {
        olderLoad = document.loadAsync(oldSource);
        newerLoad = document.loadAsync('{"fresh":2}');
        await Future.wait([olderLoad, newerLoad]);
      });
      await tester.pump();
      expect(document.toJson(), {'fresh': 2});
      expect(session.isDiverged, isFalse);
      expect(session.draft?.text, contains('"fresh"'));
      expect(tester.takeException(), isNull);

      // Dispose while a lifecycle callback is pending: no callback reaches
      // the disposed session and flushing frames is clean.
      final pendingDoc = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(pendingDoc.dispose);
      final pendingSession = JsonTreeSession(document: pendingDoc);
      var calls = 0;
      pendingSession.addListener(() => calls++);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: pendingDoc,
            session: pendingSession,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      calls = 0;
      // Focus change schedules a post-frame session notification; unmount
      // and dispose before that frame flushes.
      await tester.tap(find.textContaining('a :'));
      pendingSession.dispose();
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      expect(calls, 0);
      expect(tester.takeException(), isNull);

      // Editors release borrowed documents without disposing them.
      final borrowedDoc = JsonDocumentController()..loadValue({'b': 2});
      addTearDown(borrowedDoc.dispose);
      final editor = JsonEditorController(document: borrowedDoc);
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
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      editor.dispose();
      expect(
        borrowedDoc.setValue(borrowedDoc.document.root!.id, {'c': 3}).applied,
        isTrue,
      );
      expect(borrowedDoc.toJson(), {'c': 3});
      expect(tester.takeException(), isNull);
    });

    testWidgets('Table session notifications carry complete derived state', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'items': [
            {'name': 'b'},
            {'name': 'a'},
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
            style: const JsonEditorStyle(
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: const JsonTableOptions(enableRowSelection: true),
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      final log =
          <
            ({
              JsonNodeId? targetId,
              String? formattedPath,
              int rows,
              int displayed,
              JsonTableColumnId? sort,
              bool ascending,
              JsonNodeId? active,
              int selected,
              int matches,
            })
          >[];
      session.addListener(() {
        log.add((
          targetId: session.targetId,
          formattedPath: session.formattedTargetPath,
          rows: session.rowCount,
          displayed: session.displayedRowCount,
          sort: session.sortColumnId,
          ascending: session.sortAscending,
          active: session.activeRowId,
          selected: session.selectedRowCount,
          matches: session.searchMatchCount,
        ));
      });
      final firstRow = document.document.nodeAtPath(['items', 0])!;
      final nameColumn = session.columns.singleWhere(
        (column) =>
            column.segments.length == 1 && column.segments.first == 'name',
      );

      expect(session.setSort(nameColumn.id, ascending: true).succeeded, isTrue);
      expect(log, isNotEmpty);
      final sortedSnapshot = log.last;
      expect(sortedSnapshot.sort, nameColumn.id);
      expect(sortedSnapshot.rows, 2);
      expect(sortedSnapshot.displayed, 2);
      expect(sortedSnapshot.targetId, isNotNull);
      expect(sortedSnapshot.formattedPath, isNotNull);

      session.setSort(nameColumn.id, ascending: true);
      expect(log.length, 1);

      session.setActiveRow(firstRow.id);
      expect(log.last.active, firstRow.id);
      session.setActiveRow(firstRow.id);
      expect(log.length, 2);

      session.setSelectedRows([firstRow.id]);
      expect(log.last.selected, 1);
      session.setSelectedRows([firstRow.id]);
      expect(log.length, 3);

      // Search matches publish after the frame with complete counts.
      log.clear();
      session.search('a');
      await tester.pump();
      expect(log, isNotEmpty);
      expect(log.last.matches, 1);
      expect(log.last.rows, 2);
      expect(log.last.displayed, 2);
      expect(tester.takeException(), isNull);
    });
  });
}
