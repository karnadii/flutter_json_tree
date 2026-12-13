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
        ..load({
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
      final controller = JsonDocumentController(schema: schema)..load({'a': 1});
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
      final controller = JsonDocumentController()..load({'a': 1});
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
      final controller = JsonDocumentController()..load({'a': 1});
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
      final pending = controller.loadAsync({'b': 2});
      controller.load({'c': 3});
      await pending;
      expect(controller.toJson(), {'c': 3});
      expect(controller.loadGeneration, generation + 1);
    });
  });

  group('two tree sessions over one core', () {
    test('isolated view state, shared history and edits', () {
      final document = JsonDocumentController()
        ..load({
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
        ..load({'a': 1, 'list': <Object?>[]});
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
      final document = JsonDocumentController()..load({'a': 1});
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: document, readOnly: true)),
      );
      await tester.pump();
      expect(document.boundSessions, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('JsonTable mount creates no tree session', (tester) async {
      final document = JsonDocumentController()
        ..load([
          {'name': 'Ada'},
        ]);
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(JsonTable.controlled(document: document, readOnly: true)),
      );
      await tester.pump();
      expect(document.boundSessions, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('JsonEditor in code/table mode creates no tree session', (
      tester,
    ) async {
      final document = JsonDocumentController()..load({'a': 1});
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
      expect(document.boundSessions, isEmpty);

      editor.requestMode(JsonEditorMode.table);
      await tester.pump();
      expect(editor.hasTreeSession, isFalse);
      expect(document.boundSessions, isEmpty);

      editor.requestMode(JsonEditorMode.tree);
      await tester.pump();
      expect(editor.hasTreeSession, isTrue);
      expect(document.boundSessions, hasLength(1));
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
      final document = JsonDocumentController()..load({'a': 1});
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
      final session = JsonCodeSession();
      addTearDown(session.dispose);
      const source = '{"a":"needle","b":"needle"}';

      session.updateSearch(
        query: 'needle',
        options: JsonTreeSearchOptions.defaults,
        source: source,
      );
      expect(session.searchComputationCount, 1);
      expect(session.searchMatchCount, 2);

      // Identical source instance: zero recomputation.
      session.updateSearch(
        query: 'needle',
        options: JsonTreeSearchOptions.defaults,
        source: source,
      );
      expect(session.searchComputationCount, 1);

      // A new source string instance (same content) rescans.
      final copy = String.fromCharCodes(source.codeUnits);
      session.updateSearch(
        query: 'needle',
        options: JsonTreeSearchOptions.defaults,
        source: copy,
      );
      expect(session.searchComputationCount, 2);
    });

    testWidgets('table rebuild with unchanged inputs recomputes nothing', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..load([
          {'name': 'Ada'},
          {'name': 'Bob'},
        ]);
      addTearDown(document.dispose);
      final session = JsonTableSession()..setSearchQuery('Ada');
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
      expect(afterMount, greaterThan(0));
      expect(session.searchMatchCount, 1);

      // Rebuilds that change no derivation input (new widget instances,
      // same document/session/options) perform zero match recomputation.
      await tester.pumpWidget(table());
      await tester.pump();
      await tester.pumpWidget(table());
      await tester.pump();
      expect(state.tableSearchMatchComputations, afterMount);

      // A changed query does recompute.
      session.setSearchQuery('Bob');
      await tester.pump();
      expect(
        state.tableSearchMatchComputations as int,
        greaterThan(afterMount),
      );
      expect(session.searchMatchCount, 1);
    });

    testWidgets('code rebuild with unchanged source recomputes nothing', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..load({'a': 'needle', 'b': 'needle'});
      addTearDown(document.dispose);
      final session = JsonCodeSession();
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
        options: JsonTreeSearchOptions.defaults,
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
}
