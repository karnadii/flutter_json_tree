import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_status_bar.dart';
import 'package:material_ui/material_ui.dart';

// Wide surface: the test font is wide and some panes measure labeled
// buttons; give headless panes room so layout never hides failures.
Widget _wrap(WidgetTester tester, Widget child) {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return MaterialApp(
    home: Scaffold(body: SizedBox(width: 1400, height: 500, child: child)),
  );
}

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..loadValue(data);

String _codeFieldText(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
    .controller!
    .text;

String controllerFieldText(WidgetTester tester, Finder field) =>
    tester.widget<TextField>(field).controller!.text;

/// Asserts no built-in bar widget of the shared chrome kinds is in the
/// tree. (The Code commit strip is a `JsonEditorToolbar` that appears
/// only while a draft diverges — also by design — so call this while
/// pristine.)
void _expectNoBuiltInBars() {
  expect(find.byType(JsonEditorToolbar), findsNothing);
  expect(find.byType(JsonFindBar), findsNothing);
  expect(find.byType(JsonEditorStatusBar), findsNothing);
}

void main() {
  group('JsonCodeSession headless', () {
    testWidgets('apply/revert/format/minify without built-in bars', (
      tester,
    ) async {
      final controller = _controller({'a': 'cat'});
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      _expectNoBuiltInBars();
      expect(session.isMounted, isTrue);

      var notifications = 0;
      session.addListener(() => notifications++);

      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": "dog"}',
      );
      await tester.pump();
      expect(session.canApply, isTrue);
      expect(session.isStale, isFalse);
      expect(session.copyTargetText(), contains('"dog"'));

      final beforeApply = notifications;
      final applied = session.apply();
      await tester.pump();
      expect(applied.succeeded, isTrue);
      expect(applied.editResult?.applied, isTrue);
      expect(controller.toJson(), {'a': 'dog'});
      expect(notifications, greaterThan(beforeApply));

      // Revert discards the draft back to the applied document.
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": "bird"}',
      );
      await tester.pump();
      final reverted = session.revert();
      await tester.pump();
      expect(reverted.succeeded, isTrue);
      expect(_codeFieldText(tester), '{\n    "a": "dog"\n}');
      expect(controller.toJson(), {'a': 'dog'});

      // Format and Minify are draft-local.
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a":"x","b":2}',
      );
      await tester.pump();
      expect(session.format().succeeded, isTrue);
      await tester.pump();
      expect(_codeFieldText(tester), contains('\n    "a": "x"'));
      expect(session.minify().succeeded, isTrue);
      await tester.pump();
      expect(_codeFieldText(tester), '{"a":"x","b":2}');
      expect(controller.toJson(), {'a': 'dog'});

      // Invalid JSON fails without touching the document.
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{oops',
      );
      await tester.pump();
      final invalid = session.apply();
      await tester.pump();
      expect(invalid.succeeded, isFalse);
      expect(invalid.failure, JsonCodeDraftFailure.invalidJson);
      expect(invalid.message, contains('Invalid JSON'));
      expect(session.errorMessage, contains('Invalid JSON'));
      expect(controller.toJson(), {'a': 'dog'});
    });

    testWidgets('replaceCurrent/replaceAll edit the draft only', (
      tester,
    ) async {
      final controller = _controller({'a': 'cat cat'});
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      _expectNoBuiltInBars();

      session.search('cat');
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n  "a": "cat cat cat"\n}',
      );
      await tester.pump();
      expect(session.searchMatchCount, 3);

      final replacedOne = session.replaceCurrent('dog');
      expect(replacedOne.succeeded, isTrue);
      expect(replacedOne.count, 1);
      await tester.pump();
      expect(_codeFieldText(tester), '{\n  "a": "dog cat cat"\n}');
      expect(controller.toJson(), {'a': 'cat cat'});

      final replacedAll = session.replaceAll('bird');
      expect(replacedAll.succeeded, isTrue);
      expect(replacedAll.count, 2);
      await tester.pump();
      expect(_codeFieldText(tester), '{\n  "a": "dog bird bird"\n}');
      expect(controller.toJson(), {'a': 'cat cat'});

      // One local typing-undo step undoes the whole Replace all.
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonCodeField')),
      );
      final undone = session.undoTypingTo(field.controller!.value);
      await tester.pump();
      expect(undone?.text, '{\n  "a": "dog cat cat"\n}');
      expect(_codeFieldText(tester), '{\n  "a": "dog cat cat"\n}');
    });

    testWidgets('replaceWithDraft overwrites a stale draft; apply refuses', (
      tester,
    ) async {
      final controller = _controller({'a': 'one'});
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(
            document: controller,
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
        '{"a": "draft"}',
      );
      await tester.pump();

      final node = controller.document.nodeAtPath(['a'])!;
      controller.setValue(node.id, 'external');
      await tester.pump();
      expect(session.isStale, isTrue);
      expect(session.hasConflict, isTrue);
      expect(session.canApply, isFalse);

      final refused = session.apply();
      await tester.pump();
      expect(refused.succeeded, isFalse);
      expect(refused.failure, JsonCodeDraftFailure.staleDraft);
      expect(controller.toJson(), {'a': 'external'});

      final overwritten = session.replaceWithDraft();
      await tester.pump();
      expect(overwritten.succeeded, isTrue);
      expect(overwritten.editResult?.applied, isTrue);
      expect(controller.toJson(), {'a': 'draft'});
      expect(session.isStale, isFalse);

      // With no stale draft there is nothing to overwrite.
      final notStale = session.replaceWithDraft();
      expect(notStale.succeeded, isFalse);
      expect(notStale.failure, JsonCodeDraftFailure.notStale);
    });

    testWidgets('actions fail gracefully read-only and unmounted', (
      tester,
    ) async {
      final unmountedDocument = JsonDocumentController();
      addTearDown(unmountedDocument.dispose);
      final unmounted = JsonCodeSession(document: unmountedDocument);
      addTearDown(unmounted.dispose);
      expect(unmounted.isMounted, isFalse);
      expect(unmounted.apply().failure, JsonCodeDraftFailure.notMounted);
      expect(unmounted.revert().failure, JsonCodeDraftFailure.notMounted);
      expect(unmounted.format().failure, JsonCodeDraftFailure.notMounted);
      expect(unmounted.minify().failure, JsonCodeDraftFailure.notMounted);
      expect(
        unmounted.replaceWithDraft().failure,
        JsonCodeDraftFailure.notMounted,
      );
      expect(
        unmounted.replaceCurrent('x').failure,
        JsonCodeDraftFailure.notMounted,
      );
      expect(
        unmounted.replaceAll('x').failure,
        JsonCodeDraftFailure.notMounted,
      );
      expect(unmounted.undo().failure, JsonCodeDraftFailure.notMounted);
      expect(unmounted.redo().failure, JsonCodeDraftFailure.notMounted);
      expect(unmounted.canUndo, isFalse);
      expect(unmounted.canRedo, isFalse);
      expect(unmounted.canApply, isFalse);
      expect(unmounted.copyTargetText(), isNull);

      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: true,
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      _expectNoBuiltInBars();
      expect(session.apply().failure, JsonCodeDraftFailure.readOnly);
      expect(session.revert().failure, JsonCodeDraftFailure.readOnly);
      expect(session.format().failure, JsonCodeDraftFailure.readOnly);
      expect(session.replaceAll('x').failure, JsonCodeDraftFailure.readOnly);
      expect(session.undo().failure, JsonCodeDraftFailure.readOnly);
      // Read-only Copy text is the document text.
      expect(session.copyTargetText(), contains('"a": 1'));
      expect(controller.toJson(), {'a': 1});
    });
  });

  group('JsonTableSession headless', () {
    testWidgets('copy/select/status without built-in bars', (tester) async {
      final controller = _controller([
        {'name': 'Ada', 'v': 1},
        {'name': 'Bob', 'v': 2},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTableOptions(
              enableRowSelection: true,
              copyIndent: '  ',
            ),
          ),
        ),
      );
      await tester.pump();
      _expectNoBuiltInBars();
      expect(session.isMounted, isTrue);
      expect(session.rowCount, 2);
      expect(session.displayedRowCount, 2);
      expect(session.formattedTargetPath, r'$');
      expect(session.targetPath, isEmpty);
      expect(session.searchMatchCount, 0);
      expect(session.currentSearchMatchIndex, -1);

      var notifications = 0;
      session.addListener(() => notifications++);

      // No selection and no active row: no copy target (never a
      // document-order fallback).
      expect(session.copyTargetText(), isNull);
      expect(session.encodeActiveRow(), isNull);

      final bob = controller.document.nodeAtPath([1])!;
      session.setActiveRow(bob.id);
      expect(session.activeRowId, bob.id);
      expect(notifications, greaterThan(0));
      expect(jsonDecode(session.encodeActiveRow()!), {'name': 'Bob', 'v': 2});
      expect(session.copyTargetText(), session.encodeActiveRow(indent: '  '));

      session.selectAllDisplayedRows();
      await tester.pump();
      expect(session.selectedRowCount, 2);
      expect(find.text('Copy selected'), findsNothing);
      expect(jsonDecode(session.encodeSelectedRows()!), [
        {'name': 'Ada', 'v': 1},
        {'name': 'Bob', 'v': 2},
      ]);
      expect(
        session.copyTargetText(),
        session.encodeSelectedRows(indent: '  '),
      );
      // Omitted indent is compact; an empty string is multiline zero-indent.
      expect(session.encodeSelectedRows(), startsWith('[{'));
      expect(session.encodeSelectedRows(indent: ''), startsWith('[\n{'));
    });

    testWidgets('duplicate/remove/replace atomically', (tester) async {
      final controller = _controller([
        {'name': 'cat', 'v': 1},
        {'name': 'cat', 'v': 2},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      _expectNoBuiltInBars();

      var notifications = 0;
      session.addListener(() => notifications++);

      final first = controller.document.nodeAtPath([0])!;
      session.selectRows([first.id]);
      final duplicated = session.duplicateSelectedRows();
      await tester.pump();
      expect(duplicated.succeeded, isTrue);
      expect(duplicated.count, 1);
      expect(notifications, greaterThan(0));
      expect(controller.toJson(), [
        {'name': 'cat', 'v': 1},
        {'name': 'cat', 'v': 1},
        {'name': 'cat', 'v': 2},
      ]);

      final second = controller.document.nodeAtPath([1])!;
      session.setSelectedRows([second.id]);
      final removed = session.removeSelectedRows();
      await tester.pump();
      expect(removed.succeeded, isTrue);
      expect(removed.count, 1);
      expect(session.selectedRowCount, 0);
      expect(controller.toJson(), [
        {'name': 'cat', 'v': 1},
        {'name': 'cat', 'v': 2},
      ]);

      session.search('cat');
      await tester.pump();
      expect(session.searchMatchCount, 2);

      final current = session.replaceCurrent('dog');
      await tester.pump();
      expect(current.succeeded, isTrue);
      expect(current.count, 1);
      expect(controller.toJson(), [
        {'name': 'dog', 'v': 1},
        {'name': 'cat', 'v': 2},
      ]);

      final all = session.replaceAll('bird');
      await tester.pump();
      expect(all.succeeded, isTrue);
      expect(all.count, 1);
      expect(controller.toJson(), [
        {'name': 'dog', 'v': 1},
        {'name': 'bird', 'v': 2},
      ]);
    });

    testWidgets('actions fail gracefully read-only and unmounted', (
      tester,
    ) async {
      final unmountedDocument = JsonDocumentController();
      addTearDown(unmountedDocument.dispose);
      final unmounted = JsonTableSession(document: unmountedDocument);
      addTearDown(unmounted.dispose);
      expect(unmounted.isMounted, isFalse);
      expect(unmounted.copyTargetText(), isNull);
      expect(unmounted.encodeSelectedRows(), isNull);
      expect(unmounted.encodeActiveRow(), isNull);
      expect(
        unmounted.duplicateSelectedRows().failure,
        JsonTableEditFailure.notMounted,
      );
      expect(
        unmounted.replaceAll('x').failure,
        JsonTableEditFailure.notMounted,
      );
      unmounted.selectAllDisplayedRows();
      expect(unmounted.selectedRowCount, 0);
      expect(unmounted.rowCount, 0);
      expect(unmounted.formattedTargetPath, isNull);

      final controller = _controller([
        {'name': 'cat'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      _expectNoBuiltInBars();
      final row = controller.document.nodeAtPath([0])!;
      session.selectRows([row.id]);
      await tester.pump();
      expect(
        session.duplicateSelectedRows().failure,
        JsonTableEditFailure.readOnly,
      );
      expect(
        session.removeSelectedRows().failure,
        JsonTableEditFailure.readOnly,
      );
      session.search('cat');
      await tester.pump();
      expect(session.replaceAll('dog').failure, JsonTableEditFailure.readOnly);
      expect(controller.toJson(), [
        {'name': 'cat'},
      ]);
    });
  });

  group('JsonTreeSession headless', () {
    testWidgets('expand/collapse/search/replace without built-in bars', (
      tester,
    ) async {
      final controller = _controller({
        'user': {
          'name': 'Ada',
          'note': 'Ada too',
          'tags': ['cat', 'cat'],
        },
        'count': 1,
      });
      addTearDown(controller.dispose);
      final session = JsonTreeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: controller,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      _expectNoBuiltInBars();
      expect(find.byType(JsonTreeSelectionBar), findsNothing);
      expect(session.isMounted, isTrue);

      var notifications = 0;
      session.addListener(() => notifications++);

      session.expandAll();
      await tester.pump();
      expect(session.areAllExpanded, isTrue);
      expect(notifications, greaterThan(0));

      session.collapseAll();
      await tester.pump();
      expect(session.areAllCollapsed, isTrue);

      session.expandAll();
      await tester.pump();
      session.search('Ada');
      await tester.pump();
      expect(session.hasSearchQuery, isTrue);
      expect(session.visibleMatchCount, 2);

      // Replace the active (first) match, then navigate: advancing
      // wraps through the remaining matches.
      final replaced = session.replaceCurrent('Grace');
      await tester.pump();
      expect(replaced.succeeded, isTrue);
      expect(replaced.count, greaterThanOrEqualTo(1));
      expect(controller.document.nodeAtPath(['user', 'name'])!.value, 'Grace');

      session.search('a');
      await tester.pump();
      final firstIndex = session.currentMatchIndex;
      session.nextMatch();
      await tester.pump();
      expect(session.currentMatchIndex, isNot(firstIndex));
      session.previousMatch();
      await tester.pump();
      expect(session.currentMatchIndex, firstIndex);

      session.search('cat');
      await tester.pump();
      final replacedAll = session.replaceAll('dog');
      await tester.pump();
      expect(replacedAll.succeeded, isTrue);
      expect(replacedAll.count, 2);
      expect(controller.document.nodeAtPath(['user', 'tags', 0])!.value, 'dog');
      expect(controller.document.nodeAtPath(['user', 'tags', 1])!.value, 'dog');

      session.setFilterToMatches(true);
      expect(session.filterToMatches, isTrue);
      session.setFilterToMatches(false);
      expect(session.focusedPath, isNotNull);

      final nameNode = controller.document.nodeAtPath(['user', 'name'])!;
      session.setSelected(nameNode, true);
      await tester.pump();
      expect(session.encodeSelection(indent: '  '), contains('Grace'));
      expect(find.byType(JsonTreeSelectionBar), findsNothing);
    });

    testWidgets('duplicate/remove selected and find visibility', (
      tester,
    ) async {
      final controller = _controller({
        'user': {'name': 'Ada', 'age': 36},
      });
      addTearDown(controller.dispose);
      final session = JsonTreeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: controller,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: true,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      session.expandAll();
      await tester.pump();

      final nameNode = controller.document.nodeAtPath(['user', 'name'])!;
      session.setSelected(nameNode, true);
      await tester.pump();
      expect(session.hasSelection, isTrue);

      final duplicated = session.duplicateSelected();
      await tester.pump();
      expect(duplicated.succeeded, isTrue);
      expect(duplicated.count, 1);
      expect(controller.document.nodeAtPath(['user'])!.childCount, 3);

      final removed = session.removeSelected();
      await tester.pump();
      expect(removed.succeeded, isTrue);
      expect(removed.count, 1);
      expect(controller.document.nodeAtPath(['user'])!.childCount, 2);
      expect(controller.document.nodeAtPath(['user', 'name']), isNull);

      // The find bar visibility is session-driven too.
      expect(session.searchVisible, isFalse);
      session.setSearchVisible(true);
      await tester.pump();
      expect(session.searchVisible, isTrue);
      expect(find.byType(JsonFindBar), findsOneWidget);
      session.setSearchVisible(false);
      await tester.pumpAndSettle();
      expect(find.byType(JsonFindBar), findsNothing);
    });

    test('unmounted tree session actions are safe no-ops', () {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      final session = JsonTreeSession(document: controller);
      addTearDown(session.dispose);
      expect(session.isMounted, isFalse);
      expect(session.focusedNode, isNull);
      expect(session.copyTargetText(), isNull);
      // No pane is mounted, so the permission-gated bulk edits are rejected
      // with a typed failure and cannot act on a document.
      expect(
        session.duplicateSelected().failure,
        JsonTreeEditFailure.notMounted,
      );
      expect(session.removeSelected().failure, JsonTreeEditFailure.notMounted);
      expect(
        session.beginEdit(controller.document.root!.id).failure,
        JsonTreeEditFailure.notMounted,
      );
      expect(controller.toJson(), {'a': 1});
      session.setSearchVisible(true);
      expect(session.searchVisible, isTrue);
    });
  });

  group('JsonEditor headless', () {
    testWidgets('modes switch and sessions drive panes with no bars', (
      tester,
    ) async {
      final controller = _controller({
        'items': [
          {'name': 'Ada'},
        ],
      });
      addTearDown(controller.dispose);
      final editor = JsonEditorController(document: controller);
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonEditor.controlled(
            controller: editor,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            tableOptions: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      _expectNoBuiltInBars();

      editor.treeSession.expandAll();
      await tester.pump();
      expect(editor.treeSession.areAllExpanded, isTrue);

      expect(editor.requestMode(JsonEditorMode.code), isTrue);
      await tester.pump();
      _expectNoBuiltInBars();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"items": [{"name": "Grace"}]}',
      );
      await tester.pump();
      expect(editor.hasPendingCodeDraft, isTrue);
      expect(editor.codeSession.apply().succeeded, isTrue);
      await tester.pump();
      expect(editor.hasPendingCodeDraft, isFalse);
      expect(controller.toJson(), {
        'items': [
          {'name': 'Grace'},
        ],
      });

      expect(editor.requestMode(JsonEditorMode.table), isTrue);
      await tester.pump();
      _expectNoBuiltInBars();
      expect(editor.tableSession.rowCount, 1);
      expect(editor.tableSession.formattedTargetPath, r'$.items');
      editor.tableSession.selectAllDisplayedRows();
      expect(editor.tableSession.selectedRowCount, 1);
      expect(jsonDecode(editor.tableSession.copyTargetText()!), [
        {'name': 'Grace'},
      ]);
    });
  });

  group('G5 permission and history contract', () {
    testWidgets('CMD-01 Tree mutations across states', (tester) async {
      final document = _controller({'a': 'x', 'b': 'x'});
      addTearDown(document.dispose);
      var changes = 0;
      document.onChanged = (_) => changes++;

      // Detached: every pane command fails with notMounted.
      final detached = JsonTreeSession(document: document);
      addTearDown(detached.dispose);
      detached.search('x');
      expect(detached.replaceAll('y').failure, JsonTreeEditFailure.notMounted);
      expect(
        detached.replaceCurrent('y').failure,
        JsonTreeEditFailure.notMounted,
      );
      expect(
        detached.duplicateSelected().failure,
        JsonTreeEditFailure.notMounted,
      );
      expect(detached.removeSelected().failure, JsonTreeEditFailure.notMounted);
      expect(
        detached.beginEdit(document.document.root!.id).failure,
        JsonTreeEditFailure.notMounted,
      );
      expect(detached.undo().failure, JsonTreeEditFailure.notMounted);
      expect(detached.redo().failure, JsonTreeEditFailure.notMounted);
      expect(detached.canUndo, isFalse);
      expect(detached.canRedo, isFalse);
      expect(document.toJson(), {'a': 'x', 'b': 'x'});

      // Allowed: replace, duplicate/remove, undo/redo.
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      Widget tree({bool readOnly = false, JsonEditorCanEdit? canEdit}) => _wrap(
        tester,
        JsonTree.controlled(
          document: document,
          session: session,
          readOnly: readOnly,
          canEdit: canEdit,
          showToolbar: false,
          showSearchBar: false,
          showSelectionBar: false,
          showStatusBar: false,
          options: const JsonTreeOptions(enableSelection: true),
        ),
      );
      await tester.pumpWidget(tree());
      await tester.pump();
      session.search('x');
      final replaced = session.replaceAll('y');
      expect(replaced.succeeded, isTrue);
      expect(replaced.count, 2);
      expect(document.toJson(), {'a': 'y', 'b': 'y'});
      expect(document.undoCount, 1);
      expect(changes, 1);

      final a = document.document.nodeAtPath(['a'])!;
      session.setSelected(a, true);
      final duplicated = session.duplicateSelected();
      expect(duplicated.succeeded, isTrue);
      expect(duplicated.count, 1);
      final removed = session.removeSelected();
      expect(removed.succeeded, isTrue);
      expect(removed.count, 1);

      final beforeUndo = document.toJson();
      expect(session.undo().succeeded, isTrue);
      expect(document.toJson(), isNot(beforeUndo));
      expect(session.canRedo, isTrue);
      expect(session.redo().succeeded, isTrue);
      expect(document.toJson(), beforeUndo);
      // Restore the removed node so the denied/read-only checks below see
      // both object keys.
      expect(session.undo().succeeded, isTrue);
      final stableJson = document.toJson();

      final liveB = document.document.nodeAtPath(['b'])!;
      final editResult = session.beginEdit(liveB.id);
      expect(editResult.succeeded, isTrue);
      expect(session.editingTarget?.nodeId, liveB.id);
      session.cancelEdit();

      // Zero matches is successful with count zero.
      session.clearSearch();
      session.search('zzz');
      final noMatches = session.replaceAll('q');
      expect(noMatches.succeeded, isTrue);
      expect(noMatches.count, 0);
      session.clearSearch();

      // Denied: a gate on the last target rejects the whole batch.
      final denied = JsonTreeSession(document: document);
      addTearDown(denied.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: denied,
            readOnly: false,
            canEdit: (node, action) =>
                node.key != 'b' ||
                (action != JsonEditAction.duplicate &&
                    action != JsonEditAction.remove &&
                    action != JsonEditAction.editKey &&
                    action != JsonEditAction.editValue),
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      final changesBeforeDenied = changes;
      final undoBeforeDenied = document.undoCount;
      final bNode = document.document.nodeAtPath(['b'])!;
      final aNode = bNode;
      denied
        ..setSelected(aNode, true)
        ..setSelected(bNode, true);
      expect(
        denied.duplicateSelected().failure,
        JsonTreeEditFailure.permissionRestricted,
      );
      expect(
        denied.removeSelected().failure,
        JsonTreeEditFailure.permissionRestricted,
      );
      expect(
        denied.beginEdit(bNode.id, field: JsonTreeEditField.key).failure,
        JsonTreeEditFailure.permissionRestricted,
      );
      denied.search('y');
      expect(
        denied.replaceAll('z').failure,
        JsonTreeEditFailure.permissionRestricted,
      );
      denied.clearSearch();
      expect(document.toJson(), stableJson);
      expect(document.undoCount, undoBeforeDenied);
      expect(changes, changesBeforeDenied);

      // Invalid target: removing the root is rejected with the edit result.
      denied
        ..clearSelection()
        ..setSelected(document.document.root!, true);
      final invalid = denied.removeSelected();
      expect(invalid.succeeded, isFalse);
      expect(invalid.failure, JsonTreeEditFailure.rejected);
      expect(invalid.editResult?.applied, isFalse);
      expect(
        invalid.editResult?.validation.code,
        JsonEditErrorCode.cannotRemoveRoot,
      );
      expect(document.toJson(), stableJson);
      expect(changes, changesBeforeDenied);

      // Read-only: replace, selection edits, beginEdit, and history fail.
      final readOnlySession = JsonTreeSession(document: document);
      addTearDown(readOnlySession.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: readOnlySession,
            readOnly: true,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      readOnlySession
        ..search('y')
        ..setSelected(aNode, true);
      expect(
        readOnlySession.replaceAll('q').failure,
        JsonTreeEditFailure.readOnly,
      );
      expect(
        readOnlySession.duplicateSelected().failure,
        JsonTreeEditFailure.readOnly,
      );
      expect(
        readOnlySession.removeSelected().failure,
        JsonTreeEditFailure.readOnly,
      );
      expect(
        readOnlySession.beginEdit(aNode.id).failure,
        JsonTreeEditFailure.readOnly,
      );
      expect(readOnlySession.undo().failure, JsonTreeEditFailure.readOnly);
      expect(readOnlySession.canUndo, isFalse);
      expect(document.toJson(), stableJson);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CMD-01 Code mutations across states', (tester) async {
      final document = _controller({'a': 'cat'});
      addTearDown(document.dispose);
      var changes = 0;
      document.onChanged = (_) => changes++;

      final detached = JsonCodeSession(document: document);
      addTearDown(detached.dispose);
      expect(detached.apply().failure, JsonCodeDraftFailure.notMounted);
      expect(detached.revert().failure, JsonCodeDraftFailure.notMounted);
      expect(detached.format().failure, JsonCodeDraftFailure.notMounted);
      expect(detached.minify().failure, JsonCodeDraftFailure.notMounted);
      expect(
        detached.replaceWithDraft().failure,
        JsonCodeDraftFailure.notMounted,
      );
      expect(
        detached.replaceCurrent('x').failure,
        JsonCodeDraftFailure.notMounted,
      );
      expect(detached.replaceAll('x').failure, JsonCodeDraftFailure.notMounted);
      expect(detached.undo().failure, JsonCodeDraftFailure.notMounted);
      expect(detached.redo().failure, JsonCodeDraftFailure.notMounted);
      expect(detached.undoTyping().failure, JsonCodeDraftFailure.notMounted);
      expect(detached.redoTyping().failure, JsonCodeDraftFailure.notMounted);

      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      Widget code({bool readOnly = false, JsonEditorCanEdit? canEdit}) => _wrap(
        tester,
        JsonCode.controlled(
          document: document,
          session: session,
          readOnly: readOnly,
          canEdit: canEdit,
          showToolbar: false,
          showSearchBar: false,
          showStatusBar: false,
        ),
      );
      await tester.pumpWidget(code());
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": "dog"}',
      );
      await tester.pump();
      final applied = session.apply();
      expect(applied.succeeded, isTrue);
      expect(applied.count, 1);
      expect(applied.editResult?.applied, isTrue);
      expect(document.toJson(), {'a': 'dog'});
      expect(changes, 1);

      // Invalid JSON rejects without changing document or history.
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{oops',
      );
      await tester.pump();
      final undoBefore = document.undoCount;
      final changesBefore = changes;
      final invalid = session.apply();
      expect(invalid.succeeded, isFalse);
      expect(invalid.failure, JsonCodeDraftFailure.invalidJson);
      expect(invalid.message, isNotNull);
      expect(document.undoCount, undoBefore);
      expect(changes, changesBefore);

      // Zero matches replace is success count zero.
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": "dog"}',
      );
      await tester.pump();
      session.search('zzz');
      await tester.pump();
      final noMatch = session.replaceAll('x');
      expect(noMatch.succeeded, isTrue);
      expect(noMatch.count, 0);
      expect(document.undoCount, undoBefore);

      // Read-only failures.
      await tester.pumpWidget(code(readOnly: true));
      await tester.pump();
      expect(session.apply().failure, JsonCodeDraftFailure.readOnly);
      expect(session.revert().failure, JsonCodeDraftFailure.readOnly);
      expect(session.format().failure, JsonCodeDraftFailure.readOnly);
      expect(session.minify().failure, JsonCodeDraftFailure.readOnly);
      expect(session.replaceAll('x').failure, JsonCodeDraftFailure.readOnly);
      expect(session.undo().failure, JsonCodeDraftFailure.readOnly);
      expect(session.canUndo, isFalse);
      expect(document.toJson(), {'a': 'dog'});

      // A permission gate locks whole-document writes with a localized,
      // announced reason distinct from explicit read-only.
      await tester.pumpWidget(code(canEdit: (node, action) => true));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonCodePermissionRestricted')),
        findsOneWidget,
      );
      for (final result in [
        session.apply(),
        session.format(),
        session.minify(),
        session.replaceAll('x'),
        session.undo(),
      ]) {
        expect(result.succeeded, isFalse);
        expect(result.failure, JsonCodeDraftFailure.permissionRestricted);
        expect(result.message, isNotNull);
      }
      expect(document.toJson(), {'a': 'dog'});
      expect(tester.takeException(), isNull);
    });

    testWidgets('CMD-01 Table mutations across states', (tester) async {
      final document = _controller([
        {'name': 'cat', 'v': 1},
        {'name': 'cat', 'v': 2},
      ]);
      addTearDown(document.dispose);
      var changes = 0;
      document.onChanged = (_) => changes++;

      final detached = JsonTableSession(document: document);
      addTearDown(detached.dispose);
      expect(
        detached.replaceAll('dog').failure,
        JsonTableEditFailure.notMounted,
      );
      expect(
        detached.replaceCurrent('dog').failure,
        JsonTableEditFailure.notMounted,
      );
      expect(
        detached.duplicateSelectedRows().failure,
        JsonTableEditFailure.notMounted,
      );
      expect(
        detached.removeSelectedRows().failure,
        JsonTableEditFailure.notMounted,
      );
      expect(detached.undo().failure, JsonTableEditFailure.notMounted);
      expect(detached.redo().failure, JsonTableEditFailure.notMounted);
      expect(detached.canUndo, isFalse);

      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      Widget table({bool readOnly = false, JsonEditorCanEdit? canEdit}) =>
          _wrap(
            tester,
            JsonTable.controlled(
              document: document,
              session: session,
              readOnly: readOnly,
              canEdit: canEdit,
              showToolbar: false,
              showSearchBar: false,
              showSelectionBar: false,
              showStatusBar: false,
              options: const JsonTableOptions(enableRowSelection: true),
            ),
          );
      await tester.pumpWidget(table());
      await tester.pump();

      // No selection is distinct from denial/zero replacements.
      expect(
        session.duplicateSelectedRows().failure,
        JsonTableEditFailure.noSelection,
      );
      expect(
        session.removeSelectedRows().failure,
        JsonTableEditFailure.noSelection,
      );

      final first = document.document.nodeAtPath([0])!;
      session.selectRows([first.id]);
      final duplicated = session.duplicateSelectedRows();
      expect(duplicated.succeeded, isTrue);
      expect(duplicated.count, 1);
      expect(document.document.root!.childCount, 3);
      expect(changes, 1);

      final second = document.document.nodeAtPath([1])!;
      session.setSelectedRows([second.id]);
      final removed = session.removeSelectedRows();
      expect(removed.succeeded, isTrue);
      expect(removed.count, 1);
      expect(document.document.root!.childCount, 2);

      session.search('cat');
      await tester.pump();
      final replaced = session.replaceAll('dog');
      expect(replaced.succeeded, isTrue);
      expect(replaced.count, 2);
      expect(document.document.nodeAtPath([0, 'name'])!.value, 'dog');

      final undoResult = session.undo();
      expect(undoResult.succeeded, isTrue);
      expect(document.document.nodeAtPath([0, 'name'])!.value, 'cat');
      final redoResult = session.redo();
      expect(redoResult.succeeded, isTrue);
      expect(document.document.nodeAtPath([0, 'name'])!.value, 'dog');

      // Zero matches succeed with count zero.
      session.search('missing');
      await tester.pump();
      final noMatches = session.replaceAll('x');
      expect(noMatches.succeeded, isTrue);
      expect(noMatches.count, 0);

      // Denied: the last target of a bulk batch denies the whole batch.
      final denied = JsonTableSession(document: document);
      addTearDown(denied.dispose);
      final beforeJson = document.toJson();
      final beforeUndo = document.undoCount;
      final beforeChanges = changes;
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: document,
            session: denied,
            readOnly: false,
            canEdit: (node, action) =>
                !(action == JsonEditAction.remove && node.arrayIndex == 1) &&
                !(action == JsonEditAction.editValue &&
                    node.key == 'name' &&
                    node.value == 'dog'),
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      final row0 = document.document.nodeAtPath([0])!;
      final row1 = document.document.nodeAtPath([1])!;
      denied.setSelectedRows([row0.id, row1.id]);
      final deniedRemove = denied.removeSelectedRows();
      expect(deniedRemove.succeeded, isFalse);
      expect(deniedRemove.failure, JsonTableEditFailure.permissionRestricted);
      expect(deniedRemove.message, isNotNull);
      expect(document.toJson(), beforeJson);
      expect(document.undoCount, beforeUndo);
      expect(changes, beforeChanges);

      denied.search('dog');
      await tester.pump();
      final deniedReplace = denied.replaceAll('bird');
      expect(deniedReplace.succeeded, isFalse);
      expect(deniedReplace.failure, JsonTableEditFailure.permissionRestricted);
      expect(document.toJson(), beforeJson);
      expect(document.undoCount, beforeUndo);
      expect(changes, beforeChanges);

      // Read-only failures.
      await tester.pumpWidget(table(readOnly: true));
      await tester.pump();
      session.search('dog');
      await tester.pump();
      expect(session.replaceAll('x').failure, JsonTableEditFailure.readOnly);
      expect(
        session.duplicateSelectedRows().failure,
        JsonTableEditFailure.readOnly,
      );
      expect(session.undo().failure, JsonTableEditFailure.readOnly);
      expect(session.canUndo, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CMD-02 read-only Tree replace/beginEdit and revoke mid-edit', (
      tester,
    ) async {
      final document = _controller({'a': 1, 'b': 2});
      addTearDown(document.dispose);
      final readOnly = JsonTreeSession(document: document);
      addTearDown(readOnly.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: readOnly,
            readOnly: true,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      readOnly.search('1');
      final a = document.document.nodeAtPath(['a'])!;
      expect(readOnly.replaceAll('9').failure, JsonTreeEditFailure.readOnly);
      expect(readOnly.beginEdit(a.id).failure, JsonTreeEditFailure.readOnly);
      expect(readOnly.editingTarget, isNull);
      expect(document.toJson(), {'a': 1, 'b': 2});
      expect(document.undoCount, 0);

      // Revoke permission while an inline edit is open: commit writes nothing.
      var allow = true;
      bool gate(JsonNode node, JsonEditAction action) => allow;
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: session,
            readOnly: false,
            canEdit: gate,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      final liveA = document.document.nodeAtPath(['a'])!;
      expect(session.beginEdit(liveA.id).succeeded, isTrue);
      await tester.pump();
      await tester.enterText(find.byType(TextField), '7');
      allow = false;
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(document.toJson(), {'a': 1, 'b': 2});
      expect(document.undoCount, 0);
      expect(session.editingTarget, isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('CMD-02 host node gate blocks Code with localized reason', (
      tester,
    ) async {
      final document = _controller({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(document: document);
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonEditor.controlled(
            controller: editor,
            readOnly: false,
            canEdit: (node, action) => action != JsonEditAction.remove,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(editor.requestMode(JsonEditorMode.code), isTrue);
      await tester.pumpAndSettle();
      final message = find.text(
        JsonEditorStrings.defaults.edit.permissionRestricted,
      );
      expect(message, findsOneWidget);
      // Live-region semantics expose the disabled reason.
      expect(
        find.ancestor(of: message, matching: find.byType(Semantics)),
        findsWidgets,
      );
      final result = editor.codeSession.apply();
      expect(result.failure, JsonCodeDraftFailure.permissionRestricted);
      expect(
        result.message,
        JsonEditorStrings.defaults.edit.permissionRestricted,
      );
      expect(document.toJson(), {'a': 1});
      expect(editor.requestMode(JsonEditorMode.tree), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CMD-03 Code undo/redo scoped to typing or document history', (
      tester,
    ) async {
      final document = _controller({'a': 1});
      addTearDown(document.dispose);
      final firstEdit = document.applyEdit(
        JsonSetValueEdit(
          targetId: document.document.nodeAtPath(['a'])!.id,
          value: 2,
        ),
      );
      expect(firstEdit.applied, isTrue);
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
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
      final field = find.byKey(const ValueKey('jsonCodeField'));
      expect(session.canUndo, isTrue);
      expect(document.undoCount, 1);

      // Typing-only commands never fall back to document history.
      final typingOnly = session.undoTyping();
      expect(typingOnly.failure, JsonCodeDraftFailure.nothingToUndo);
      expect(document.toJson(), {'a': 2});
      expect(document.undoCount, 1);

      // Typing history consumes first while diverged.
      await tester.enterText(field, '{"a": 3}');
      await tester.pump();
      expect(session.isDiverged, isTrue);
      final undo1 = session.undo();
      expect(undo1.succeeded, isTrue);
      expect(controllerFieldText(tester, field), contains('"a": 2'));
      expect(document.toJson(), {'a': 2});
      expect(document.undoCount, 1);

      await tester.enterText(field, '{"a": 4}');
      await tester.pump();
      expect(session.redoTyping().succeeded, isFalse);
      final undoneTyping = session.undoTyping();
      expect(undoneTyping.succeeded, isTrue);
      expect(controllerFieldText(tester, field), contains('"a": 2'));
      expect(document.toJson(), {'a': 2});
      expect(session.redoTyping().succeeded, isTrue);
      expect(controllerFieldText(tester, field), contains('"a": 4'));
      await tester.pump();
      expect(session.isDiverged, isTrue);

      // Exhausting the typing stack while diverged never touches document
      // history.
      session.clearTypingHistory();
      final noTyping = session.undo();
      expect(noTyping.failure, JsonCodeDraftFailure.nothingToUndo);
      expect(document.toJson(), {'a': 2});
      expect(document.undoCount, 1);

      // Revert restores the pristine current draft; document fallback resumes.
      expect(session.revert().succeeded, isTrue);
      await tester.pump();
      expect(session.isDiverged, isFalse);
      final docUndo = session.undo();
      expect(docUndo.succeeded, isTrue);
      expect(document.toJson(), {'a': 1});
      expect(document.undoCount, 0);
      expect(session.canRedo, isTrue);
      final docRedo = session.redo();
      expect(docRedo.succeeded, isTrue);
      expect(document.toJson(), {'a': 2});
      expect(tester.takeException(), isNull);
    });

    testWidgets('CMD-05 Tree and Table history commands honor gates', (
      tester,
    ) async {
      final document = _controller({'a': 1});
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(session.canUndo, isFalse);
      expect(session.undo().failure, JsonTreeEditFailure.nothingToUndo);
      final a = document.document.nodeAtPath(['a'])!;
      expect(document.setValue(a.id, 2).applied, isTrue);
      await tester.pump();
      expect(session.canUndo, isTrue);
      expect(session.undo().succeeded, isTrue);
      expect(document.toJson(), {'a': 1});
      expect(session.canRedo, isTrue);
      expect(session.redo().succeeded, isTrue);
      expect(document.toJson(), {'a': 2});

      // Under a node gate that cannot authorize the history edit, document
      // history is blocked through the pane.
      final gated = JsonTreeSession(document: document);
      addTearDown(gated.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: gated,
            readOnly: false,
            canEdit: (node, action) => action != JsonEditAction.editValue,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(gated.canUndo, isFalse);
      expect(gated.undo().failure, JsonTreeEditFailure.permissionRestricted);
      expect(document.toJson(), {'a': 2});

      final tableDoc = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(tableDoc.dispose);
      final table = JsonTableSession(document: tableDoc);
      addTearDown(table.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: tableDoc,
            session: table,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(table.canUndo, isFalse);
      expect(table.undo().failure, JsonTableEditFailure.nothingToUndo);
      final cell = tableDoc.document.nodeAtPath([0, 'name'])!;
      expect(tableDoc.setValue(cell.id, 'Grace').applied, isTrue);
      await tester.pump();
      expect(table.canUndo, isTrue);
      expect(table.undo().succeeded, isTrue);
      expect(tableDoc.toJson(), [
        {'name': 'Ada'},
      ]);
      expect(table.canRedo, isTrue);
      expect(table.redo().succeeded, isTrue);
      expect(tableDoc.toJson(), [
        {'name': 'Grace'},
      ]);

      final gatedTable = JsonTableSession(document: tableDoc);
      addTearDown(gatedTable.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: tableDoc,
            session: gatedTable,
            readOnly: false,
            canEdit: (node, action) => action != JsonEditAction.editValue,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(gatedTable.canUndo, isFalse);
      expect(
        gatedTable.undo().failure,
        JsonTableEditFailure.permissionRestricted,
      );
      expect(tableDoc.toJson(), [
        {'name': 'Grace'},
      ]);
      expect(tester.takeException(), isNull);
    });
    testWidgets('CMD-05 history authorizes the inverse undo transition', (
      tester,
    ) async {
      final document = _controller({'a': 1});
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      final denied = <JsonEditAction>{JsonEditAction.remove};
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: session,
            readOnly: false,
            canEdit: (node, action) => !denied.contains(action),
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();

      // Undoing an insertion removes the new node, not "insertInside" again.
      final root = document.document.root!;
      expect(document.document.nodeAtPath(['a']), isNotNull);
      expect(document.insert(root.id, 2, key: 'b').applied, isTrue);
      await tester.pump();
      expect(session.canUndo, isFalse);
      expect(session.undo().failure, JsonTreeEditFailure.permissionRestricted);
      expect(document.toJson(), {'a': 1, 'b': 2});

      denied
        ..clear()
        ..add(JsonEditAction.insertInside);
      expect(session.canUndo, isTrue);
      expect(session.undo().succeeded, isTrue);
      expect(document.toJson(), {'a': 1});
      expect(session.canRedo, isFalse);
      denied.clear();
      expect(session.canRedo, isTrue);
      expect(session.redo().succeeded, isTrue);
      expect(document.toJson(), {'a': 1, 'b': 2});

      // Undoing a removal reinserts the subtree: insertInside is the action
      // that matters, not the original remove.
      final b = document.document.nodeAtPath(['b'])!;
      expect(document.remove(b.id).applied, isTrue);
      await tester.pump();
      denied.add(JsonEditAction.remove);
      expect(session.canUndo, isTrue);
      expect(session.undo().succeeded, isTrue);
      expect(document.toJson(), {'a': 1, 'b': 2});
      expect(tester.takeException(), isNull);
    });

    testWidgets('CMD-05 move undo authorizes the current cut parent', (
      tester,
    ) async {
      final document = _controller({
        'src': {'child': 1},
        'dst': <String, Object?>{},
      });
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      final src = document.document.nodeAtPath(['src'])!;
      final dst = document.document.nodeAtPath(['dst'])!;
      var deniedCutParent = dst.id;
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: session,
            readOnly: false,
            canEdit: (node, action) =>
                action != JsonEditAction.cut ||
                node.parentId != deniedCutParent,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      final child = document.document.nodeAtPath(['src', 'child'])!;
      expect(document.move(child.id, dst.id).applied, isTrue);
      await tester.pump();

      // The restored document still has the child under src, but the actual
      // undo cuts it from dst; denying that source must block the undo.
      expect(session.canUndo, isFalse);
      expect(session.undo().failure, JsonTreeEditFailure.permissionRestricted);
      expect(document.toJson(), {
        'src': <String, Object?>{},
        'dst': {'child': 1},
      });

      deniedCutParent = src.id;
      expect(session.canUndo, isTrue);
      expect(session.undo().succeeded, isTrue);
      expect(document.toJson(), {
        'src': {'child': 1},
        'dst': <String, Object?>{},
      });
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'CMD-05 duplicate undo requires permission to remove the copy',
      (tester) async {
        final document = _controller({'a': 1});
        addTearDown(document.dispose);
        final session = JsonTreeSession(document: document);
        addTearDown(session.dispose);
        final denied = <JsonEditAction>{JsonEditAction.remove};
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTree.controlled(
              document: document,
              session: session,
              readOnly: false,
              canEdit: (node, action) => !denied.contains(action),
              showToolbar: false,
              showSearchBar: false,
              showSelectionBar: false,
              showStatusBar: false,
            ),
          ),
        );
        await tester.pump();
        final a = document.document.nodeAtPath(['a'])!;
        expect(document.duplicate(a.id).applied, isTrue);
        await tester.pump();
        expect(document.document.root!.childCount, 2);
        expect(session.canUndo, isFalse);
        expect(
          session.undo().failure,
          JsonTreeEditFailure.permissionRestricted,
        );
        expect(document.document.root!.childCount, 2);

        denied.clear();
        expect(session.canUndo, isTrue);
        expect(session.undo().succeeded, isTrue);
        expect(document.toJson(), {'a': 1});
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('CMD-05 move undo authorizes the restored parent', (
      tester,
    ) async {
      final document = _controller({
        'src': {'child': 1},
        'dst': <String, Object?>{},
      });
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      var deniedPasteKey = 'dst';
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: document,
            session: session,
            readOnly: false,
            canEdit: (node, action) =>
                action != JsonEditAction.paste || node.key != deniedPasteKey,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      final child = document.document.nodeAtPath(['src', 'child'])!;
      final dst = document.document.nodeAtPath(['dst'])!;
      expect(document.move(child.id, dst.id).applied, isTrue);
      await tester.pump();

      // Undo moves back into src, which is allowed even though the original
      // destination (dst) is denied for paste.
      expect(session.canUndo, isTrue);
      expect(session.undo().succeeded, isTrue);
      expect(document.toJson(), {
        'src': {'child': 1},
        'dst': <String, Object?>{},
      });

      // Redo moves to dst again; now deny that destination.
      deniedPasteKey = 'dst';
      expect(session.canRedo, isFalse);
      expect(session.redo().failure, JsonTreeEditFailure.permissionRestricted);
      deniedPasteKey = 'src';
      expect(session.canRedo, isTrue);
      expect(session.redo().succeeded, isTrue);
      expect(document.toJson(), {
        'src': <String, Object?>{},
        'dst': {'child': 1},
      });
      expect(tester.takeException(), isNull);
    });
  });
}
