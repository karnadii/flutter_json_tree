import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _codeField = ValueKey('jsonCodeField');
const _cellField = ValueKey('jsonTableCellField');

void main() {
  late JsonDocumentController document;
  late JsonEditorController editor;
  late List<String> saved;

  setUp(() {
    document = JsonDocumentController()
      ..loadValue([
        {'name': 'Ada', 'age': 36},
        {'name': 'Bob', 'age': 41},
      ]);
    editor = JsonEditorController(document: document);
    saved = [];
    addTearDown(() {
      editor.dispose();
      document.dispose();
    });
  });

  Future<void> pump(
    WidgetTester tester, {
    bool readOnly = false,
    bool canSave = true,
    TargetPlatform platform = TargetPlatform.linux,
  }) async {
    tester.view.physicalSize = const Size(900, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        home: Scaffold(
          body: JsonEditor.controlled(
            controller: editor,
            readOnly: readOnly,
            treeOptions: const JsonTreeOptions(
              editorPresentation: JsonTreeEditorPresentation.inline,
            ),
            onSave: canSave ? (document) => saved.add(document.encode()) : null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> save(
    WidgetTester tester, {
    LogicalKeyboardKey modifier = LogicalKeyboardKey.controlLeft,
  }) async {
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
  }

  Future<void> openMode(WidgetTester tester, JsonEditorMode mode) async {
    expect(editor.requestMode(mode), isTrue);
    await tester.pumpAndSettle();
  }

  /// Opens the inline editor of the first age in Tree or Table.
  Future<Finder> openAge(WidgetTester tester) async {
    if (editor.mode == JsonEditorMode.tree) {
      final age = document.nodeAtPath([0, 'age'])!;
      expect(editor.treeSession.beginEdit(age.id).succeeded, isTrue);
      await tester.pumpAndSettle();
      return find.byType(TextField);
    }
    await tester.tap(find.text('36'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    return find.byKey(_cellField);
  }

  testWidgets('one set of commands drives every mode', (tester) async {
    await pump(tester);
    for (final mode in JsonEditorMode.values) {
      await openMode(tester, mode);
      final JsonPaneSession session = editor.activeSession;
      expect(session.isMounted, isTrue);
      expect(session.documentController, document);
      expect(session, switch (mode) {
        JsonEditorMode.tree => editor.treeSession,
        JsonEditorMode.code => editor.codeSession,
        JsonEditorMode.table => editor.tableSession,
      });

      document.setValue(document.nodeAtPath([0, 'age'])!.id, 1);
      await tester.pumpAndSettle();
      expect(session.canUndo, isTrue);
      final JsonPaneResult undone = session.undo();
      expect(undone.succeeded, isTrue);
      expect(document.nodeAtPath([0, 'age'])!.value, 36);
      await tester.pumpAndSettle();
      expect(session.canRedo, isTrue);

      session.search('Bob');
      await tester.pumpAndSettle();
      expect(session.searchQuery, 'Bob');
      expect(session.searchMatchCount, 1);
      expect(session.nextMatch(), isTrue);
      expect(session.currentSearchMatchIndex, 0);
      session.setSearchVisible(true);
      await tester.pumpAndSettle();
      expect(session.searchVisible, isTrue);
      session
        ..clearSearch()
        ..setSearchVisible(false);
      await tester.pumpAndSettle();
      expect(session.searchMatchCount, 0);
      expect(session.commitEdits(), isTrue);
    }
  });

  for (final mode in [JsonEditorMode.tree, JsonEditorMode.table]) {
    testWidgets('commitEdits finishes an open edit in ${mode.name}', (
      tester,
    ) async {
      await pump(tester);
      await openMode(tester, mode);
      await tester.enterText(await openAge(tester), '37');
      expect(document.nodeAtPath([0, 'age'])!.value, 36);
      expect(editor.commitEdits(), isTrue);
      await tester.pumpAndSettle();
      expect(document.nodeAtPath([0, 'age'])!.value, 37);
      expect(find.byKey(_cellField), findsNothing);
    });

    testWidgets('Ctrl+S saves what is typed in ${mode.name}', (tester) async {
      await pump(tester);
      await openMode(tester, mode);
      await tester.enterText(await openAge(tester), '37');
      await save(tester);
      expect(saved, ['[{"name":"Ada","age":37},{"name":"Bob","age":41}]']);
      expect(document.isDirty, isFalse);

      // Nothing changed since, so there is nothing to save.
      await save(tester);
      expect(saved, hasLength(1));
    });

    testWidgets('an edit that is not accepted stops the save in ${mode.name}', (
      tester,
    ) async {
      document.validator = (_, _) =>
          const JsonEditValidationResult.invalid('No ages today');
      await pump(tester);
      await openMode(tester, mode);
      final field = await openAge(tester);
      await tester.enterText(field, '37');
      await save(tester);
      expect(saved, isEmpty);
      expect(editor.commitEdits(), isFalse);
      await tester.pumpAndSettle();
      expect(field, findsOneWidget);
      expect(find.textContaining('No ages today'), findsWidgets);
    });
  }

  testWidgets('Ctrl+S applies the draft in Code, then saves', (tester) async {
    await pump(tester);
    await openMode(tester, JsonEditorMode.code);
    await tester.enterText(find.byKey(_codeField), '{"a": 1.10}');
    await tester.pumpAndSettle();
    expect(editor.hasPendingCodeDraft, isTrue);
    await save(tester);
    expect(saved, ['{"a":1.10}']);
    expect(editor.hasPendingCodeDraft, isFalse);

    await tester.enterText(find.byKey(_codeField), '{"a": ');
    await tester.pumpAndSettle();
    await save(tester);
    expect(saved, hasLength(1));
    expect(find.byKey(const ValueKey('jsonCodeError')), findsOneWidget);
    expect(editor.commitEdits(), isFalse);
  });

  testWidgets('a draft left in Code is reported from other modes', (
    tester,
  ) async {
    await pump(tester);
    await openMode(tester, JsonEditorMode.code);
    await tester.enterText(find.byKey(_codeField), '{"a": 1}');
    await tester.pumpAndSettle();
    await openMode(tester, JsonEditorMode.tree);
    expect(editor.activeSession.commitEdits(), isTrue);
    expect(editor.commitEdits(), isFalse);
    expect(editor.codeSession.commitEdits(), isFalse);

    await openMode(tester, JsonEditorMode.code);
    expect(editor.commitEdits(), isTrue);
    expect(document.encode(), '{"a":1}');
  });

  testWidgets('Cmd+S works too, and read-only or no onSave leaves it alone', (
    tester,
  ) async {
    await pump(tester, platform: TargetPlatform.macOS);
    await tester.tap(find.textContaining('name').first);
    document.setValue(document.nodeAtPath([0, 'age'])!.id, 1);
    await tester.pumpAndSettle();
    await save(tester, modifier: LogicalKeyboardKey.metaLeft);
    expect(saved, hasLength(1));

    document.setValue(document.nodeAtPath([0, 'age'])!.id, 2);
    await pump(tester, readOnly: true);
    await save(tester);
    await pump(tester, canSave: false);
    await save(tester);
    expect(saved, hasLength(1));
    expect(document.isDirty, isTrue);
  });

  test('sessions without a pane have nothing to commit', () {
    expect(editor.commitEdits(), isTrue);
    expect(editor.tableSession.commitEdits(), isTrue);
    expect(editor.codeSession.commitEdits(), isTrue);
  });
}
