import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 1100, height: 700, child: child)),
  ),
);

Finder get _save => find.byWidgetPredicate(
  (widget) => widget is JsonEditorButton && widget.label == 'Save',
);

void main() {
  testWidgets('Save appears only for dirty editable documents', (tester) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(document.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: document,
          readOnly: false,
          onSave: (_) {},
        ),
      ),
    );
    expect(_save, findsNothing);

    document.setValue(document.document.nodes[1].id, 2);
    await tester.pumpAndSettle();
    expect(document.isDirty, isTrue);
    expect(_save, findsOneWidget);
  });

  testWidgets('without onSave no Save button is built', (tester) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(document.dispose);
    await tester.pumpWidget(
      _wrap(JsonTree.controlled(document: document, readOnly: false)),
    );
    document.setValue(document.document.nodes[1].id, 2);
    await tester.pumpAndSettle();
    expect(document.isDirty, isTrue);
    expect(_save, findsNothing);
  });

  testWidgets('Save passes the snapshot and marks the document clean', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(document.dispose);
    final saved = <String>[];
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: document,
          readOnly: false,
          onSave: (snapshot) async {
            saved.add(snapshot.encode());
            await Future<void>.delayed(const Duration(milliseconds: 10));
          },
        ),
      ),
    );
    document.setValue(document.document.nodes[1].id, 2);
    await tester.pumpAndSettle();

    await tester.tap(_save);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(saved, ['{"a":2}']);
    expect(document.isDirty, isFalse);
    expect(_save, findsNothing);
  });

  testWidgets('edits made while saving keep the document dirty', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(document.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: document,
          readOnly: false,
          onSave: (_) async {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            document.setValue(document.document.nodes[1].id, 3);
          },
        ),
      ),
    );
    document.setValue(document.document.nodes[1].id, 2);
    await tester.pumpAndSettle();

    await tester.tap(_save);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(document.isDirty, isTrue);
  });

  testWidgets('JsonEditor wires onSave into Code and Table too', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue([
        {'a': 1},
      ]);
    addTearDown(document.dispose);
    final editor = JsonEditorController(document: document);
    addTearDown(editor.dispose);
    var saves = 0;
    await tester.pumpWidget(
      _wrap(
        JsonEditor.controlled(
          controller: editor,
          readOnly: false,
          showModeToggle: false,
          onSave: (_) => saves++,
        ),
      ),
    );
    document.setValue(document.document.nodes[1].id, {'a': 2});
    await tester.pumpAndSettle();

    for (final mode in [
      JsonEditorMode.tree,
      JsonEditorMode.table,
      JsonEditorMode.code,
    ]) {
      editor.requestMode(mode);
      await tester.pumpAndSettle();
      expect(_save, findsOneWidget, reason: '$mode');
    }
    await tester.tap(_save);
    await tester.pumpAndSettle();
    expect(saves, 1);
  });

  testWidgets('Code hides Save while a draft is pending', (tester) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(document.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: document,
          readOnly: false,
          onSave: (_) {},
        ),
      ),
    );
    document.setValue(document.document.nodes[1].id, 2);
    await tester.pumpAndSettle();
    expect(_save, findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('jsonCodeField')),
      '{"a": 7}',
    );
    await tester.pumpAndSettle();
    expect(_save, findsNothing);

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is JsonEditorButton && widget.label == 'Apply',
      ),
    );
    await tester.pumpAndSettle();
    expect(document.toJson(), {'a': 7});
    expect(_save, findsOneWidget);
  });
}
