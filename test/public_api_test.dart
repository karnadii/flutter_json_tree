// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 700, height: 500, child: child)),
  ),
);

Widget _paneHost(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 700, height: 500, child: child)),
);

void main() {
  test('typed options are immutable value objects', () {
    const tree = JsonTreeOptions(enableSelection: true);
    const code = JsonCodeOptions(indentSpaces: 2);
    const table = JsonTableOptions(flattenNested: false, columnWidth: 200);
    expect(tree.copyWith(enableSelection: false).enableSelection, isFalse);
    expect(code.indent, '  ');
    expect(code.copyWith(indentSpaces: 4).indentSpaces, 4);
    expect(table.copyWith(maxColumns: 8).maxColumns, 8);
    expect(const JsonCodeOptions().indentSpaces, 2);
  });

  testWidgets('API-01 all four entry points render with owned data', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(JsonTree(data: {'a': 1})));
    await tester.pumpAndSettle();
    expect(find.textContaining('a'), findsWidgets);

    await tester.pumpWidget(_wrap(JsonCode(data: {'a': 1})));
    await tester.pumpAndSettle();
    expect(find.textContaining('"a"'), findsWidgets);
    // Read-only by default.
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);

    await tester.pumpWidget(
      _wrap(
        JsonTable(
          data: [
            {'a': 1},
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('a'), findsWidgets);
    expect(find.byType(TextField), findsNothing);

    await tester.pumpWidget(_wrap(JsonEditor(data: {'a': 1})));
    await tester.pumpAndSettle();
    expect(find.byType(JsonTree), findsOneWidget);
    expect(find.byType(JsonModeToggle), findsOneWidget);
  });

  testWidgets('API-01 controlled forms share one document across panes', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(document.dispose);
    final session = JsonTreeSession(document: document);
    addTearDown(session.dispose);
    final editor = JsonEditorController(document: document);
    addTearDown(editor.dispose);

    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            JsonModeToggle.controlled(controller: editor),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: JsonTree.controlled(
                      document: document,
                      session: session,
                    ),
                  ),
                  Expanded(child: JsonCode.controlled(document: document)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(JsonTree), findsOneWidget);
    expect(find.byType(JsonCode), findsOneWidget);

    // One history: an edit through the document is visible in both panes
    // and undoes once.
    final aNode = document.document.nodeAtPath(['a'])!;
    document.setValue(aNode.id, 9);
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath(['a'])!.value, 9);
    expect(document.undo(), isTrue);
    expect(document.document.nodeAtPath(['a'])!.value, 1);
  });

  group('G3 public surface', () {
    testWidgets('API-01 owned forms render synchronously on the first frame', (
      tester,
    ) async {
      await tester.pumpWidget(
        _paneHost(
          JsonTree(
            data: {
              'a': [1, 2],
            },
          ),
        ),
      );
      expect(find.textContaining('a'), findsWidgets);

      await tester.pumpWidget(_paneHost(JsonCode(data: {'a': 1})));
      expect(find.textContaining('"a"'), findsWidgets);

      await tester.pumpWidget(
        _paneHost(
          JsonTable(
            data: [
              {'a': 1},
            ],
          ),
        ),
      );
      expect(find.text('a'), findsWidgets);

      await tester.pumpWidget(_paneHost(JsonEditor(data: {'a': 1})));
      expect(find.byType(JsonTree), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'API-01 controlled forms borrow resources and never dispose them',
      (tester) async {
        final document = JsonDocumentController()..loadValue({'a': 1});
        addTearDown(document.dispose);
        final session = JsonTreeSession(document: document);
        addTearDown(session.dispose);
        final editor = JsonEditorController(document: document);
        addTearDown(editor.dispose);

        await tester.pumpWidget(
          _paneHost(JsonTree.controlled(document: document, session: session)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(JsonTree), findsOneWidget);
        expect(find.textContaining('a :'), findsWidgets);

        await tester.pumpWidget(
          _paneHost(JsonCode.controlled(document: document)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(JsonCode), findsOneWidget);

        await tester.pumpWidget(
          _paneHost(JsonTable.controlled(document: document)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(JsonTable), findsOneWidget);

        await tester.pumpWidget(
          _paneHost(JsonEditor.controlled(controller: editor)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(JsonEditor), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(_paneHost(const SizedBox.shrink()));
        await tester.pumpAndSettle();

        // Everything caller-owned must still be usable after unmount.
        expect(() => session.addListener(() {}), returnsNormally);
        expect(() => document.addListener(() {}), returnsNormally);
        expect(() => editor.addListener(() {}), returnsNormally);
        final a = document.document.nodeAtPath(['a'])!;
        expect(document.setValue(a.id, 2).applied, isTrue);
        expect(session.document.nodeAtPath(['a'])!.value, 2);
        expect(editor.requestMode(JsonEditorMode.code), isTrue);
      },
    );

    testWidgets('API-04 data stays literal while .source parses on all four', (
      tester,
    ) async {
      const source = '[{"name":"Ada"}]';

      // JsonTree: source creates a real row key; data stays one string root.
      await tester.pumpWidget(_paneHost(JsonTree.source(source: source)));
      expect(find.textContaining('name :'), findsWidgets);
      await tester.pumpWidget(_paneHost(const JsonTree(data: source)));
      expect(find.textContaining('name :'), findsNothing);

      // JsonCode: source renders pretty JSON; data renders a JSON string.
      await tester.pumpWidget(_paneHost(JsonCode.source(source: source)));
      expect(find.textContaining('"name": "Ada"'), findsWidgets);
      await tester.pumpWidget(_paneHost(const JsonCode(data: source)));
      expect(find.textContaining('"name": "Ada"'), findsNothing);
      expect(find.textContaining(r'\"name\"'), findsWidgets);

      // JsonTable: source produces a column; data is not tabular.
      await tester.pumpWidget(_paneHost(JsonTable.source(source: source)));
      expect(find.text('name'), findsWidgets);
      await tester.pumpWidget(_paneHost(const JsonTable(data: source)));
      expect(find.text('name'), findsNothing);

      // JsonEditor starts in Tree: same split as JsonTree.
      await tester.pumpWidget(_paneHost(JsonEditor.source(source: source)));
      expect(find.textContaining('name :'), findsWidgets);
      await tester.pumpWidget(_paneHost(const JsonEditor(data: source)));
      expect(find.textContaining('name :'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('API-04 switching owned and controlled forms with one key', (
      tester,
    ) async {
      const key = ValueKey('pane');
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);

      await tester.pumpWidget(
        _paneHost(
          JsonTree.controlled(key: key, document: document, session: session),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('a :'), findsWidgets);

      await tester.pumpWidget(
        _paneHost(const JsonTree(key: key, data: {'b': 2})),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('b :'), findsWidgets);
      expect(() => session.addListener(() {}), returnsNormally);
      final a = document.document.nodeAtPath(['a'])!;
      expect(document.setValue(a.id, 9).applied, isTrue);
      expect(session.document.nodeAtPath(['a'])!.value, 9);

      await tester.pumpWidget(
        _paneHost(
          JsonTree.controlled(key: key, document: document, session: session),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('a :'), findsWidgets);
      expect(find.textContaining('9'), findsWidgets);

      // Editor: owned -> controlled -> owned with the same key.
      const editorKey = ValueKey('editor');
      final editorDoc = JsonDocumentController()..loadValue({'x': 1});
      addTearDown(editorDoc.dispose);
      final editor = JsonEditorController(document: editorDoc);
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _paneHost(const JsonEditor(key: editorKey, data: {'x': 1})),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _paneHost(JsonEditor.controlled(key: editorKey, controller: editor)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTree), findsOneWidget);
      expect(
        () => editorDoc.setValue(editorDoc.document.nodeAtPath(['x'])!.id, 5),
        returnsNormally,
      );
      await tester.pumpWidget(
        _paneHost(const JsonEditor(key: editorKey, data: {'y': 2})),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('y :'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Code and Table controlled -> owned -> controlled with one key.
      const codeKey = ValueKey('code');
      await tester.pumpWidget(
        _paneHost(JsonCode.controlled(key: codeKey, document: editorDoc)),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _paneHost(const JsonCode(key: codeKey, data: {'x': 1})),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _paneHost(JsonCode.controlled(key: codeKey, document: editorDoc)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonCode), findsOneWidget);

      const tableKey = ValueKey('table');
      await tester.pumpWidget(
        _paneHost(JsonTable.controlled(key: tableKey, document: editorDoc)),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _paneHost(
          const JsonTable(
            key: tableKey,
            data: [
              {'x': 1},
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _paneHost(JsonTable.controlled(key: tableKey, document: editorDoc)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTable), findsOneWidget);
      expect(
        editorDoc.setValue(editorDoc.document.root!.id, 6).applied,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('controlled empty content follows borrowed loads', (
      tester,
    ) async {
      final document = JsonDocumentController();
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _paneHost(
          JsonTree.controlled(
            document: document,
            emptyBuilder: (_) => const Text('BORROWED-EMPTY'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('BORROWED-EMPTY'), findsOneWidget);

      document.loadValue({'loaded': true});
      await tester.pumpAndSettle();
      expect(find.textContaining('loaded :'), findsWidgets);
      expect(find.text('BORROWED-EMPTY'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a supplied tree session must belong to the document', (
      tester,
    ) async {
      final first = JsonDocumentController()..loadValue({'a': 1});
      final second = JsonDocumentController()..loadValue({'b': 2});
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final session = JsonTreeSession(document: first);
      addTearDown(session.dispose);

      await tester.pumpWidget(
        _paneHost(JsonTree.controlled(document: second, session: session)),
      );
      expect(
        tester.takeException(),
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('must be bound to the supplied document'),
        ),
      );
    });
  });
}
