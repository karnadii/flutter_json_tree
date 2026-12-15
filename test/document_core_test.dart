import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/controller/json_document_core.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 900, height: 600, child: child)),
);

void main() {
  group('document core ownership', () {
    test('bare controller creates no session engine or visible rows', () {
      final controller = JsonDocumentController()
        ..loadValue({
          'a': [1, 2, 3],
        });
      addTearDown(controller.dispose);

      expect(controller.boundSessions, isEmpty);
      expect(controller.core, isA<JsonDocumentCore>());
      expect(identical(controller.document, controller.core.document), isTrue);
      final aId = controller.document.nodeAtPath(['a'])!.id;
      expect(controller.setValue(aId, [9]).applied, isTrue);
      expect(controller.boundSessions, isEmpty);
      expect(controller.toJson(), {
        'a': [9],
      });
    });

    test('schema diagnostics computed once per change, not per session', () {
      final schema = <String, Object?>{
        'type': 'object',
        'properties': {
          'a': {'type': 'integer'},
        },
      };
      final controller = JsonDocumentController(schema: schema)
        ..loadValue({'a': 1});
      addTearDown(controller.dispose);
      expect(controller.core.schemaValidationCount, 1);

      final first = JsonTreeSession(document: controller);
      final second = JsonTreeSession(document: controller);
      addTearDown(() {
        first.dispose();
        second.dispose();
      });
      // Binding sessions never revalidates.
      expect(controller.core.schemaValidationCount, 1);

      final aId = controller.document.nodeAtPath(['a'])!.id;
      expect(controller.setValue(aId, 'text').applied, isTrue);
      // One core revalidation for the edit, however many sessions exist.
      expect(controller.core.schemaValidationCount, 2);
      expect(controller.errorCount, 1);
      expect(first.errorCount, 1);
      expect(second.diagnostics, controller.diagnostics);

      expect(controller.undo(), isTrue);
      expect(controller.core.schemaValidationCount, 3);
      expect(controller.errorCount, 0);

      // Metadata changes do not revalidate.
      controller.markClean();
      expect(controller.core.schemaValidationCount, 3);
    });

    test('metadata changes fire only the metadata channel', () {
      final controller = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(controller.dispose);
      var documentChanges = 0;
      var metadataChanges = 0;
      var facadeChanges = 0;
      controller.documentListenable.addListener(() => documentChanges++);
      controller.metadataListenable.addListener(() => metadataChanges++);
      controller.addListener(() => facadeChanges++);

      final aId = controller.document.nodeAtPath(['a'])!.id;
      expect(controller.setValue(aId, 2).applied, isTrue);
      expect(documentChanges, 1);
      expect(metadataChanges, 0);
      expect(facadeChanges, 1);
      expect(controller.contentRevision, 2);

      controller.markClean();
      expect(documentChanges, 1);
      expect(metadataChanges, 1);
      expect(facadeChanges, 2);
      expect(controller.contentRevision, 2);

      controller.clearHistory();
      expect(documentChanges, 1);
      expect(metadataChanges, 2);
      expect(controller.contentRevision, 2);
    });

    test('failed and superseded loads do not bump generation', () async {
      final controller = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(controller.dispose);
      final generation = controller.loadGeneration;
      final revision = controller.contentRevision;

      expect(
        () => controller.load('not json', maxDepth: 0),
        throwsFormatException,
      );
      expect(controller.loadGeneration, generation);
      expect(controller.contentRevision, revision);

      // Superseded async load: the newer synchronous load wins.
      final pending = controller.loadValueAsync({'b': 2});
      controller.loadValue({'c': 3});
      await pending;
      expect(controller.toJson(), {'c': 3});
      expect(controller.loadGeneration, generation + 1);
    });
  });

  group('two tree sessions over one core', () {
    test('isolated view state, shared history and edits', () {
      final document = JsonDocumentController()
        ..loadValue({
          'users': [
            {'name': 'needle'},
          ],
          'meta': {'count': 1},
        });
      addTearDown(document.dispose);
      final first = JsonTreeSession(document: document);
      final second = JsonTreeSession(document: document);
      addTearDown(() {
        first.dispose();
        second.dispose();
      });

      final users = first.document.nodeAtPath(['users'])!;
      first.setExpanded(users, false);
      expect(first.isExpanded(users), isFalse);
      expect(second.isExpanded(users), isTrue);

      final name = first.document.nodeAtPath(['users', 0, 'name'])!;
      first.setSelected(name, true);
      expect(second.selectedNodes, isEmpty);

      first.search('needle');
      expect(first.hasSearchQuery, isTrue);
      expect(second.hasSearchQuery, isFalse);

      // An edit through the controller updates both panes by stable id and
      // is a single shared undo step.
      final count = document.document.nodeAtPath(['meta', 'count'])!;
      expect(document.setValue(count.id, 2).applied, isTrue);
      expect(document.undoCount, 1);
      expect(second.document.nodeAtPath(['meta', 'count'])!.value, 2);
      expect(document.undo(), isTrue);
      expect(first.document.nodeAtPath(['meta', 'count'])!.value, 1);
      expect(second.document.nodeAtPath(['meta', 'count'])!.value, 1);
    });

    test('committing one preview discards the other session preview', () {
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'list': <Object?>[]});
      addTearDown(document.dispose);
      final first = JsonTreeSession(document: document);
      final second = JsonTreeSession(document: document);
      addTearDown(() {
        first.dispose();
        second.dispose();
      });
      final listId = document.document.nodeAtPath(['list'])!.id;

      final inserted = first.beginProvisionalInsert(
        JsonInsertEdit(parentId: listId, value: 0, index: 0),
      );
      expect(inserted.applied, isTrue);
      second.beginProvisionalInsert(
        JsonInsertEdit(parentId: listId, value: 99, index: 0),
      );

      final committed = first.commitProvisionalInsert([
        JsonSetValueEdit(targetId: inserted.affectedNodeId!, value: 7),
      ]);
      expect(committed.applied, isTrue);
      expect(document.toJson(), {
        'a': 1,
        'list': [7],
      });
      expect(document.undoCount, 1);
      // The other session's preview was discarded by the core commit.
      expect(second.document.toJson(), document.toJson());
      expect(() => second.commitProvisionalInsert(const []), throwsStateError);
    });
  });

  group('standalone panes never create tree state', () {
    testWidgets('JsonCode mount creates no tree session', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: document, readOnly: true)),
      );
      await tester.pump();
      expect(document.boundSessions.whereType<JsonTreeSession>(), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('JsonTable mount creates no tree session', (tester) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'name': 'Ada'},
        ]);
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: document, readOnly: true)),
      );
      await tester.pump();
      expect(document.boundSessions.whereType<JsonTreeSession>(), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('JsonEditor in code/table mode creates no tree session', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(
        document: document,
        initialMode: JsonEditorMode.code,
      );
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _wrap(JsonEditor.controlled(controller: editor, readOnly: true)),
      );
      await tester.pump();
      expect(editor.hasTreeSession, isFalse);
      expect(document.boundSessions.whereType<JsonTreeSession>(), isEmpty);

      editor.requestMode(JsonEditorMode.table);
      await tester.pump();
      expect(editor.hasTreeSession, isFalse);
      expect(document.boundSessions.whereType<JsonTreeSession>(), isEmpty);

      editor.requestMode(JsonEditorMode.tree);
      await tester.pump();
      expect(editor.hasTreeSession, isTrue);
      expect(document.boundSessions.whereType<JsonTreeSession>(), hasLength(1));
    });

    testWidgets('owned JsonTree parses synchronously on frame 1', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: const {'frame1': 42},
            loadingBuilder: (_) => const Text('LOADING'),
            emptyBuilder: (_) => const Text('EMPTY'),
          ),
        ),
      );
      // No extra pump: with parseInIsolate false the synchronous parse must
      // already have produced rows on the first frame (no loading state).
      expect(find.text('LOADING'), findsNothing);
      expect(find.text('EMPTY'), findsNothing);
      expect(find.byType(JsonTreeRow), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('controlled JsonTree unmount disposes nothing caller-owned', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(JsonTree.controlled(document: document, session: session)),
      );
      await tester.pump();
      await tester.pumpWidget(_wrap(const SizedBox()));
      await tester.pump();

      // Both caller-owned objects still work after the tree unmounts.
      final aId = document.document.nodeAtPath(['a'])!.id;
      expect(document.setValue(aId, 2).applied, isTrue);
      expect(session.document.nodeAtPath(['a'])!.value, 2);
      expect(session.visibleNodes, isNotEmpty);
    });
  });

  group('derivation memoization', () {
    test('code session search memoizes identical source and query', () {
      final document = JsonDocumentController();
      addTearDown(document.dispose);
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      const source = '{"a":"needle","b":"needle"}';

      session.updateSearch(
        query: 'needle',
        options: JsonSearchOptions.defaults,
        source: source,
      );
      expect(session.searchComputationCount, 1);
      expect(session.searchMatchCount, 2);

      // Identical source instance: zero recomputation.
      session.updateSearch(
        query: 'needle',
        options: JsonSearchOptions.defaults,
        source: source,
      );
      expect(session.searchComputationCount, 1);

      // A new source string instance (same content) rescans.
      final copy = String.fromCharCodes(source.codeUnits);
      session.updateSearch(
        query: 'needle',
        options: JsonSearchOptions.defaults,
        source: copy,
      );
      expect(session.searchComputationCount, 2);
    });

    testWidgets('table rebuild with unchanged inputs recomputes nothing', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'name': 'Ada'},
          {'name': 'Bob'},
        ]);
      addTearDown(document.dispose);
      final session = JsonTableSession(document: document)..search('Ada');
      addTearDown(session.dispose);

      Widget table() => _wrap(
        JsonTable.controlled(
          document: document,
          session: session,
          readOnly: true,
        ),
      );

      await tester.pumpWidget(table());
      await tester.pump();
      final state = tester.state(find.byType(JsonTable)) as dynamic;
      final afterMount = state.tableSearchMatchComputations as int;
      final columnsAfterMount = state.tableColumnDiscoveryComputations as int;
      final sortsAfterMount = state.tableSortComputations as int;
      final rowsAfterMount = state.tableRowExtractionComputations as int;
      final targetsAfterMount = state.tableTargetScanComputations as int;
      expect(afterMount, greaterThan(0));
      expect(session.searchMatchCount, 1);

      // Rebuilds that change no derivation input (new widget instances,
      // same document/session/options) perform zero match recomputation.
      await tester.pumpWidget(table());
      await tester.pump();
      await tester.pumpWidget(table());
      await tester.pump();
      expect(state.tableSearchMatchComputations, afterMount);
      expect(state.tableColumnDiscoveryComputations, columnsAfterMount);
      expect(state.tableSortComputations, sortsAfterMount);
      expect(state.tableRowExtractionComputations, rowsAfterMount);
      expect(state.tableTargetScanComputations, targetsAfterMount);

      // A changed query does recompute matches, but no columns, sorting or
      // target discovery.
      session.search('Bob');
      await tester.pump();
      expect(
        state.tableSearchMatchComputations as int,
        greaterThan(afterMount),
      );
      expect(state.tableColumnDiscoveryComputations, columnsAfterMount);
      expect(state.tableSortComputations, sortsAfterMount);
      expect(state.tableTargetScanComputations, targetsAfterMount);
      expect(session.searchMatchCount, 1);

      // A filter-only toggle reuses the match result.
      final matchesAfterQuery = state.tableSearchMatchComputations as int;
      session.setFilterToMatches(true);
      await tester.pump();
      expect(state.tableSearchMatchComputations, matchesAfterQuery);

      // Sorting re-sorts but never rediscovers columns or targets.
      final nameColumn = session.columns.singleWhere(
        (column) =>
            column.segments.length == 1 && column.segments.first == 'name',
      );
      expect(session.setSort(nameColumn.id, ascending: true).succeeded, isTrue);
      await tester.pump();
      expect(state.tableSortComputations as int, greaterThan(sortsAfterMount));
      expect(state.tableColumnDiscoveryComputations, columnsAfterMount);
      expect(state.tableTargetScanComputations, targetsAfterMount);

      // Selection-only changes recompute no stage.
      final sorted = state.tableSortComputations as int;
      final matched = state.tableSearchMatchComputations as int;
      session.toggleRowSelection(document.document.nodeAtPath([0])!.id);
      await tester.pump();
      expect(state.tableSortComputations, sorted);
      expect(state.tableSearchMatchComputations, matched);
      expect(state.tableColumnDiscoveryComputations, columnsAfterMount);
      expect(state.tableTargetScanComputations, targetsAfterMount);
    });

    testWidgets('table stages release and header avoids needless scans', (
      tester,
    ) async {
      final first = JsonDocumentController()
        ..loadValue([
          {'name': 'Ada'},
          {'name': 'Bob'},
        ]);
      addTearDown(first.dispose);
      final second = JsonDocumentController()
        ..loadValue([
          {'name': 'Cy'},
        ]);
      addTearDown(second.dispose);
      final firstSession = JsonTableSession(document: first);
      addTearDown(firstSession.dispose);
      final secondSession = JsonTableSession(document: second);
      addTearDown(secondSession.dispose);

      Widget table(
        JsonDocumentController document,
        JsonTableSession session, {
        bool selection = false,
      }) => _wrap(
        JsonTable.controlled(
          document: document,
          session: session,
          readOnly: true,
          options: JsonTableOptions(enableRowSelection: selection),
        ),
      );

      await tester.pumpWidget(table(first, firstSession));
      await tester.pump();
      final state = tester.state(find.byType(JsonTable)) as dynamic;
      expect(state.tableRetainsRowStage, isTrue);
      // Selection disabled: the header never walks the displayed rows.
      expect(state.tableHeaderScanRows, 0);

      // Swapping controllers and their bound sessions with the same load
      // generation re-derives for the new document instead of reusing the
      // old stages.
      await tester.pumpWidget(table(second, secondSession));
      await tester.pump();
      expect(state.tableRetainsRowStage, isTrue);
      expect(secondSession.rowCount, 1);

      // No tabulable target: the old rows and columns are released, and the
      // new document is scanned for targets exactly because it changed.
      final targetsBefore = state.tableTargetScanComputations as int;
      second.loadValue({'plain': 1});
      await tester.pump();
      expect(state.tableRetainsRowStage, isFalse);
      expect(
        state.tableTargetScanComputations as int,
        greaterThan(targetsBefore),
      );

      // With selection enabled but nothing selected the header still does
      // no work; a partial selection stops at the first non-selected row.
      await tester.pumpWidget(table(first, firstSession, selection: true));
      await tester.pump();
      expect(state.tableHeaderScanRows, 0);
      firstSession.selectRows([
        first.document.nodeAtPath([0])!.id,
      ]);
      await tester.pump();
      expect(state.tableHeaderScanRows, 2); // row 0 selected, row 1 not
      final row = first.document.nodeAtPath([0])!;
      firstSession.setActiveRow(row.id);
      firstSession.search('Ada');
      await tester.pump();
      expect(firstSession.searchMatchCount, 1);
      expect(first.setValue(first.document.root!.id, 42).applied, isTrue);
      await tester.pump();
      expect(firstSession.hasRowSelection, isFalse);
      expect(firstSession.activeRowId, isNull);
      expect(firstSession.searchMatchCount, 0);
      expect(firstSession.searchQuery, 'Ada');
      expect(first.undo(), isTrue);
      await tester.pump();
      expect(firstSession.searchMatchCount, 1);
    });

    testWidgets('flatten change rediscovers columns and matches', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue([
          {
            'name': 'Ada',
            'meta': {'city': 'Paris'},
          },
        ]);
      addTearDown(document.dispose);
      final session = JsonTableSession(document: document)..search('Paris');
      addTearDown(session.dispose);

      Widget table({required bool flatten}) => _wrap(
        JsonTable.controlled(
          document: document,
          session: session,
          readOnly: true,
          options: JsonTableOptions(flattenNested: flatten),
        ),
      );

      await tester.pumpWidget(table(flatten: true));
      await tester.pump();
      final state = tester.state(find.byType(JsonTable)) as dynamic;
      expect(session.searchMatchCount, 1);
      final columns = state.tableColumnDiscoveryComputations as int;
      final matches = state.tableSearchMatchComputations as int;

      await tester.pumpWidget(table(flatten: false));
      await tester.pump();
      expect(
        state.tableColumnDiscoveryComputations as int,
        greaterThan(columns),
      );
      expect(state.tableSearchMatchComputations as int, greaterThan(matches));
      expect(session.searchMatchCount, 0);
    });

    testWidgets('code rebuild with unchanged source recomputes nothing', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({'a': 'needle', 'b': 'needle'});
      addTearDown(document.dispose);
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);

      Widget code() => _wrap(
        JsonCode.controlled(
          document: document,
          session: session,
          readOnly: true,
        ),
      );

      await tester.pumpWidget(code());
      await tester.pump();
      session.updateSearch(
        query: 'needle',
        options: JsonSearchOptions.defaults,
        source: document.encode(indent: '    '),
        resetCurrent: true,
      );
      await tester.pump();
      final afterSearch = session.searchComputationCount;
      expect(afterSearch, greaterThan(0));
      expect(session.searchMatchCount, 2);

      await tester.pumpWidget(code());
      await tester.pump();
      await tester.pumpWidget(code());
      await tester.pump();
      expect(session.searchComputationCount, afterSearch);
    });
  });

  group('tree scalar-edit fast path', () {
    JsonDocumentController load() => JsonDocumentController()
      ..loadValue({
        'items': [
          for (var i = 0; i < 5; i++) {'value': i},
        ],
      });

    test('patches without a visibility recomputation and keeps views', () {
      final document = load();
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      session.expandAll();
      final value = session.document.nodeAtPath(['items', 2, 'value'])!;
      session.setSelected(value, true);
      final visibleBefore = [
        for (final node in session.visibleNodes) node.id.index,
      ];
      final recomputations = session.engine.visibilityRecomputations;

      expect(document.setValue(value.id, 42).applied, isTrue);

      expect(session.engine.visibilityRecomputations, recomputations);
      expect([
        for (final node in session.visibleNodes) node.id.index,
      ], visibleBefore);
      final after = session.document.nodeById(value.id)!;
      expect(after.value, 42);
      expect(session.visibleNodes[session.visibleIndexOf(after)], same(after));
      expect(session.isSelected(after), isTrue);
      expect(
        session.visibleNodes.where((node) => node.id == value.id),
        hasLength(1),
      );
    });

    test('two sessions on one document both see the patched value', () {
      final document = load();
      addTearDown(document.dispose);
      final first = JsonTreeSession(document: document);
      final second = JsonTreeSession(document: document);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      first.expandAll();
      second.expandAll();
      final value = document.document.nodeAtPath(['items', 3, 'value'])!;
      expect(document.setValue(value.id, 7).applied, isTrue);
      expect(first.document.nodeById(value.id)!.value, 7);
      expect(second.document.nodeById(value.id)!.value, 7);
      expect(
        first.visibleIndexOf(first.document.nodeById(value.id)!),
        greaterThanOrEqualTo(0),
      );
      expect(
        second.visibleIndexOf(second.document.nodeById(value.id)!),
        greaterThanOrEqualTo(0),
      );
    });

    test('patches by stable id after a structural edit moved rows', () {
      final document = load();
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      session.expandAll();
      final items = session.document.nodeAtPath(['items'])!;
      // Insert before the target: its stable id no longer equals its flat
      // index, so indexing nodes by id.index would find the wrong row.
      expect(
        document.insert(items.id, {'value': -1}, index: 0).applied,
        isTrue,
      );
      final value = session.document.nodeAtPath(['items', 3, 'value'])!;
      expect(value.id.index, isNot(value.flatIndex));
      final recomputations = session.engine.visibilityRecomputations;

      expect(document.setValue(value.id, 42).applied, isTrue);

      expect(session.engine.visibilityRecomputations, recomputations);
      final after = session.document.nodeById(value.id)!;
      expect(after.value, 42);
      expect(session.visibleNodes[session.visibleIndexOf(after)], same(after));
    });

    test('scalar edit leaves no stale visible references', () {
      final document = load();
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      session.expandAll();
      final value = session.document.nodeAtPath(['items', 2, 'value'])!;
      session.setSelected(value, true);

      expect(document.setValue(value.id, 99).applied, isTrue);

      for (final node in session.visibleNodes) {
        expect(identical(node, session.document.nodes[node.flatIndex]), isTrue);
      }
      expect(session.isSelected(session.document.nodeById(value.id)!), isTrue);
    });

    test('active search falls back to a full recompute', () {
      final document = load();
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      session.expandAll();
      session.search('value');
      final value = session.document.nodeAtPath(['items', 2, 'value'])!;
      final before = session.engine.visibilityRecomputations;

      expect(document.setValue(value.id, 42).applied, isTrue);

      expect(session.engine.visibilityRecomputations, greaterThan(before));
      expect(session.document.nodeById(value.id)!.value, 42);
    });

    test('collapsed subtree keeps hidden rows and reveals the new value', () {
      final document = load();
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      session.expandAll();
      final items = session.document.nodeAtPath(['items'])!;
      session.setExpanded(items, false);
      final value = session.document.nodeAtPath(['items', 1, 'value'])!;
      final visibleBefore = session.visibleNodes.length;
      expect(document.setValue(value.id, 9).applied, isTrue);
      expect(session.visibleNodes.length, visibleBefore);
      session.setExpanded(items, true);
      session.revealNode(session.document.nodeById(value.id)!);
      expect(
        session.visibleIndexOf(session.document.nodeById(value.id)!),
        greaterThanOrEqualTo(0),
      );
    });

    test('collapsed subtree is skipped by the full visibility traversal', () {
      final document = JsonDocumentController()
        ..loadValue({
          'items': [
            for (var i = 0; i < 1000; i++) {'value': i},
          ],
        });
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      session.expandAll();
      final items = session.document.nodeAtPath(['items'])!;
      session.setExpanded(items, false);
      // Force an ordinary full traversal.
      session.filterToMatches = true;
      expect(session.engine.lastTraversalVisits, lessThan(20));
      expect(session.document.length, greaterThan(2000));
    });

    test('structural and nested-string edits fall back to full recompute', () {
      final document = load();
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      session.expandAll();
      final before = session.engine.visibilityRecomputations;
      final items = session.document.nodeAtPath(['items'])!;
      expect(document.insert(items.id, {'value': 99}).applied, isTrue);
      expect(session.engine.visibilityRecomputations, greaterThan(before));

      final nested = JsonDocumentController()
        ..loadValue({'a': '{"x":1}'}, parseNestedJsonStrings: true);
      addTearDown(nested.dispose);
      final nestedSession = JsonTreeSession(document: nested);
      addTearDown(nestedSession.dispose);
      nestedSession.expandAll();
      final x = nestedSession.document.nodeAtPath(['a', 'x'])!;
      final nestedBefore = nestedSession.engine.visibilityRecomputations;
      expect(nested.setValue(x.id, 2).applied, isTrue);
      expect(
        nestedSession.engine.visibilityRecomputations,
        greaterThan(nestedBefore),
      );
      expect(nested.encode(), '{"a":"{\\"x\\":2}"}');
    });
  });
}
