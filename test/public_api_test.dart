// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 700, height: 500, child: child)),
  ),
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
    expect(const JsonCodeOptions().indentSpaces, 4);
  });

  testWidgets('all four entry points render with owned data', (tester) async {
    await tester.pumpWidget(_wrap(JsonTree(data: {'a': 1})));
    await tester.pumpAndSettle();
    expect(find.textContaining('a'), findsWidgets);

    await tester.pumpWidget(_wrap(JsonCode(data: {'a': 1})));
    await tester.pumpAndSettle();
    expect(find.textContaining('"a"'), findsWidgets);
    expect(find.byType(TextField), findsNothing); // read-only by default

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

  testWidgets('controlled forms share one document across panes', (
    tester,
  ) async {
    final document = JsonDocumentController()..load({'a': 1});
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
}
