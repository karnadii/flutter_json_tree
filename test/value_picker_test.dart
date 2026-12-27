import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _countries = [for (var i = 0; i < 5000; i++) 'Country $i'];

Map<String, Object?> _schema(List<Object?> values) => {
  'type': 'array',
  'items': {
    'properties': {
      'place': {'enum': values},
    },
  },
};

Future<JsonDocumentController> _document(
  WidgetTester tester,
  List<Object?> values, {
  Object? value = 'Country 40',
}) async {
  tester.view.physicalSize = const Size(700, 500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final document = JsonDocumentController(schema: _schema(values))
    ..loadValue([
      {'place': value},
    ]);
  addTearDown(document.dispose);
  return document;
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: TargetPlatform.linux),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _editInTree(WidgetTester tester, String text) async {
  await tester.tap(find.textContaining(text, findRichText: true).first);
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

final _picker = find.byKey(const ValueKey('jsonValuePicker'));
final _field = find.byKey(const ValueKey('jsonValuePickerField'));

void main() {
  testWidgets('a long list in Tree can be searched and picked by keyboard', (
    tester,
  ) async {
    final document = await _document(tester, _countries);
    await _pump(
      tester,
      JsonTree.controlled(document: document, readOnly: false),
    );
    await _editInTree(tester, 'Country 40');
    await tester.tap(find.byTooltip('Allowed values'));
    await tester.pumpAndSettle();
    expect(_picker, findsOneWidget);
    // Opens at the current value, and builds only what is on screen.
    expect(
      find.descendant(of: _picker, matching: find.text('Country 40')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _picker, matching: find.byType(InkWell)).evaluate(),
      hasLength(lessThan(30)),
    );

    await tester.enterText(_field, 'TRY 499');
    await tester.pumpAndSettle();
    Finder row(String text) =>
        find.descendant(of: _picker, matching: find.text(text));
    expect(row('Country 499'), findsOneWidget);
    expect(row('Country 40'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_picker, findsNothing);

    // The edit is still open with the picked text.
    expect(document.undoCount, 0);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath([0, 'place'])!.value, 'Country 4990');
  });

  testWidgets('no match and Escape change nothing', (tester) async {
    final document = await _document(tester, _countries);
    await _pump(
      tester,
      JsonTree.controlled(document: document, readOnly: false),
    );
    await _editInTree(tester, 'Country 40');
    await tester.tap(find.byTooltip('Allowed values'));
    await tester.pumpAndSettle();
    await tester.enterText(_field, 'nowhere');
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_picker, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_picker, findsNothing);
    expect(document.undoCount, 0);
  });

  testWidgets('a short list stays a menu', (tester) async {
    final document = await _document(tester, ['a', 'b', 3], value: 'a');
    await _pump(
      tester,
      JsonTree.controlled(document: document, readOnly: false),
    );
    await _editInTree(tester, 'a');
    await tester.tap(find.byTooltip('Allowed values'));
    await tester.pumpAndSettle();
    expect(_picker, findsNothing);
    expect(find.text('3'), findsNothing, reason: 'another type');
    await tester.tap(find.text('b').last);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath([0, 'place'])!.value, 'b');
  });

  testWidgets('Table offers allowed values, and picking one ends the edit', (
    tester,
  ) async {
    final document = await _document(tester, _countries);
    await _pump(
      tester,
      JsonTable.controlled(document: document, readOnly: false),
    );
    await tester.tap(find.text('Country 40'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('jsonTableChoices')));
    await tester.pumpAndSettle();
    await tester.enterText(_field, '123');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Country 1234'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('jsonTableCellField')), findsNothing);
    expect(document.document.nodeAtPath([0, 'place'])!.value, 'Country 1234');
    expect(document.undoCount, 1);
  });

  testWidgets('the edit dialog has chips for few and a list for many', (
    tester,
  ) async {
    for (final (values, many) in [
      (['Country 40', 'Country 41'], false),
      (_countries, true),
    ]) {
      final document = await _document(tester, values);
      await _pump(
        tester,
        JsonTree.controlled(
          document: document,
          readOnly: false,
          options: const JsonTreeOptions(
            editorPresentation: JsonTreeEditorPresentation.modal,
          ),
        ),
      );
      await _editInTree(tester, 'Country 40');
      expect(
        find.byKey(const ValueKey('jsonTreeNodeEditorEnumChips')),
        many ? findsNothing : findsOneWidget,
      );
      final button = find.byKey(const ValueKey('jsonTreeNodeEditorEnumButton'));
      expect(button, many ? findsOneWidget : findsNothing);
      if (many) {
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Country 41'));
        await tester.pumpAndSettle();
      } else {
        await tester.tap(find.text('Country 41'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(document.document.nodeAtPath([0, 'place'])!.value, 'Country 41');
    }
  });

  testWidgets('the list stays on a small screen', (tester) async {
    final document = await _document(tester, _countries);
    tester.view.physicalSize = const Size(320, 260);
    await _pump(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          height: 120,
          child: JsonTree.controlled(
            document: document,
            readOnly: false,
            showStatusBar: false,
            showToolbar: false,
            options: const JsonTreeOptions(
              editorPresentation: JsonTreeEditorPresentation.inline,
            ),
          ),
        ),
      ),
    );
    await _editInTree(tester, 'Country 40');
    await tester.tap(find.byTooltip('Allowed values'));
    await tester.pumpAndSettle();
    final panel = tester.getRect(_picker);
    expect(panel.top, greaterThanOrEqualTo(8));
    expect(panel.bottom, lessThanOrEqualTo(252));
    expect(panel.left, greaterThanOrEqualTo(8));
    expect(panel.right, lessThanOrEqualTo(312));
    expect(tester.takeException(), isNull);
  });
}
