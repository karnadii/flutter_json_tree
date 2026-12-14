import 'dart:convert';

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
    JsonDocumentController()..load(data);

String _codeFieldText(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
    .controller!
    .text;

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
      final session = JsonCodeSession();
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
      expect(session.hasMountedEditor, isTrue);

      var notifications = 0;
      session.addListener(() => notifications++);

      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": "dog"}',
      );
      await tester.pump();
      expect(session.canApply, isTrue);
      expect(session.isStale, isFalse);
      expect(session.copyText, contains('"dog"'));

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
      final session = JsonCodeSession();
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

      session.setSearchQuery('cat');
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n  "a": "cat cat cat"\n}',
      );
      await tester.pump();
      expect(session.searchMatchCount, 3);

      expect(session.replaceCurrent('dog'), 1);
      await tester.pump();
      expect(_codeFieldText(tester), '{\n  "a": "dog cat cat"\n}');
      expect(controller.toJson(), {'a': 'cat cat'});

      expect(session.replaceAll('bird'), 2);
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
      final session = JsonCodeSession();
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
      final unmounted = JsonCodeSession();
      addTearDown(unmounted.dispose);
      expect(unmounted.hasMountedEditor, isFalse);
      expect(unmounted.apply().failure, JsonCodeDraftFailure.notMounted);
      expect(unmounted.revert().failure, JsonCodeDraftFailure.notMounted);
      expect(unmounted.format().failure, JsonCodeDraftFailure.notMounted);
      expect(unmounted.minify().failure, JsonCodeDraftFailure.notMounted);
      expect(
        unmounted.replaceWithDraft().failure,
        JsonCodeDraftFailure.notMounted,
      );
      expect(unmounted.replaceCurrent('x'), 0);
      expect(unmounted.replaceAll('x'), 0);
      expect(unmounted.canApply, isFalse);
      expect(unmounted.copyText, '');

      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      final session = JsonCodeSession();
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
      expect(session.replaceAll('x'), 0);
      // Read-only Copy text is the document text.
      expect(session.copyText, contains('"a": 1'));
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
      final session = JsonTableSession();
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
      expect(session.hasMountedTable, isTrue);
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
      expect(session.copyTargetText(), session.encodeActiveRow());

      session.selectAllDisplayedRows();
      await tester.pump();
      expect(session.selectedRowCount, 2);
      expect(find.text('Copy selected'), findsNothing);
      expect(jsonDecode(session.encodeSelectedRows()!), [
        {'name': 'Ada', 'v': 1},
        {'name': 'Bob', 'v': 2},
      ]);
      expect(session.copyTargetText(), session.encodeSelectedRows());
      // Compact override beats the pane copy indent.
      expect(session.encodeSelectedRows(indent: ''), startsWith('[{'));
    });

    testWidgets('duplicate/remove/replace atomically', (tester) async {
      final controller = _controller([
        {'name': 'cat', 'v': 1},
        {'name': 'cat', 'v': 2},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession();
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

      session.setSearchQuery('cat');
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
      final unmounted = JsonTableSession();
      addTearDown(unmounted.dispose);
      expect(unmounted.hasMountedTable, isFalse);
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
      final session = JsonTableSession();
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
      session.setSearchQuery('cat');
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
      expect(session.hasMountedTree, isTrue);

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
      expect(replaced.replacedCount, greaterThanOrEqualTo(1));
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
      expect(replacedAll.replacedCount, 2);
      expect(controller.document.nodeAtPath(['user', 'tags', 0])!.value, 'dog');
      expect(controller.document.nodeAtPath(['user', 'tags', 1])!.value, 'dog');

      session.setFilterToMatches(true);
      expect(session.filterToMatches, isTrue);
      session.setFilterToMatches(false);
      expect(session.focusedPath, isNotNull);

      final nameNode = controller.document.nodeAtPath(['user', 'name'])!;
      session.setSelected(nameNode, true);
      await tester.pump();
      expect(session.encodeCopyTarget(indent: '  '), contains('Grace'));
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
            showSearchBar: false,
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

      session.duplicateSelected();
      await tester.pump();
      expect(controller.document.nodeAtPath(['user'])!.childCount, 3);

      session.removeSelected();
      await tester.pump();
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
      expect(session.hasMountedTree, isFalse);
      expect(session.focusedNode, isNull);
      expect(session.encodeCopyTarget(), isNull);
      // No pane is mounted, so the permission-gated bulk edits and the
      // find-bar visibility setter cannot act on a document.
      session.duplicateSelected();
      session.removeSelected();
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
}
