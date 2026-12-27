import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _copied = <String>[];

Future<({JsonDocumentController document, JsonTableSession table})> _pump(
  WidgetTester tester, {
  Object? data,
  bool readOnly = false,
  bool enableSelection = false,
  JsonEditorCanEdit? canEdit,
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view.physicalSize = const Size(700, 400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _copied.clear();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      _copied.add((call.arguments as Map)['text'] as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  final document = JsonDocumentController()
    ..loadValue(
      data ??
          [
            {'name': 'Ada', 'age': 36, 'ok': true},
            {'name': 'Bob', 'age': 41, 'ok': false},
            {'name': 'Cy', 'age': 7, 'ok': true},
          ],
    );
  final table = JsonTableSession(document: document);
  addTearDown(() {
    table.dispose();
    document.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: TargetPlatform.linux),
      home: Scaffold(
        body: Directionality(
          textDirection: direction,
          child: JsonTable.controlled(
            document: document,
            session: table,
            readOnly: readOnly,
            canEdit: canEdit,
            options: JsonTableOptions(enableSelection: enableSelection),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (document: document, table: table);
}

Future<void> _key(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
  bool shift = false,
}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Future<void> _focus(WidgetTester tester, String text) async {
  Focus.of(tester.element(find.text(text))).requestFocus();
  await tester.pumpAndSettle();
}

/// Text of the focused cell.
String? _focusedText() {
  String? text;
  void visit(Element element) {
    final widget = element.widget;
    if (text == null && widget is Text) text = widget.data;
    element.visitChildren(visit);
  }

  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return null;
  (context as Element).visitChildren(visit);
  return text;
}

const _editor = ValueKey('jsonTableCellField');

void main() {
  testWidgets('arrows move between cells and stop at the edges', (
    tester,
  ) async {
    await _pump(tester);
    await _focus(tester, 'Ada');
    expect(_focusedText(), 'Ada');
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(_focusedText(), '36');
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(_focusedText(), '41');
    await _key(tester, LogicalKeyboardKey.arrowLeft);
    expect(_focusedText(), 'Bob');
    await _key(tester, LogicalKeyboardKey.arrowLeft);
    expect(_focusedText(), 'Bob');
    await _key(tester, LogicalKeyboardKey.arrowUp);
    await _key(tester, LogicalKeyboardKey.arrowUp);
    expect(_focusedText(), 'Ada');
  });

  testWidgets('arrows follow the reading direction', (tester) async {
    await _pump(tester, direction: TextDirection.rtl);
    await _focus(tester, 'Ada');
    await _key(tester, LogicalKeyboardKey.arrowLeft);
    expect(_focusedText(), '36');
  });

  testWidgets('arrows skip cells that cannot be edited', (tester) async {
    await _pump(tester, canEdit: (node, _) => node.key != 'age');
    await _focus(tester, 'Ada');
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(_focusedText(), 'true');
  });

  testWidgets('arrows reach rows and columns that are not on screen', (
    tester,
  ) async {
    await _pump(
      tester,
      data: [
        for (var row = 0; row < 60; row++)
          {
            for (var column = 0; column < 12; column++)
              'c$column': '$row/$column',
          },
      ],
    );
    await _focus(tester, '0/0');
    for (var column = 1; column < 12; column++) {
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(_focusedText(), '0/$column');
      final cell = tester.getRect(find.text('0/$column'));
      expect(cell.left, greaterThanOrEqualTo(0));
      expect(cell.right, lessThanOrEqualTo(700));
    }
    for (var row = 1; row < 30; row++) {
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(_focusedText(), '$row/11');
      expect(tester.getRect(find.text('$row/11')).bottom, lessThan(400));
    }
    for (var column = 10; column >= 0; column--) {
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(_focusedText(), '29/$column');
    }
    // Not hidden behind the row numbers.
    final index = tester.getRect(find.text('30').first);
    expect(tester.getRect(find.text('29/0')).left, greaterThan(index.right));
  });

  testWidgets('typing replaces a value, and the cell gets the focus back', (
    tester,
  ) async {
    final (:document, :table) = await _pump(tester);
    await _focus(tester, 'Ada');
    await _key(tester, LogicalKeyboardKey.keyE);
    final field = find.descendant(
      of: find.byKey(_editor),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(field).controller.text, 'e');
    await tester.enterText(find.byKey(_editor), 'eve');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath([0, 'name'])!.value, 'eve');
    expect(_focusedText(), 'eve');

    // F2 keeps the value; Escape changes nothing.
    await _key(tester, LogicalKeyboardKey.f2);
    expect(tester.widget<EditableText>(field).controller.text, 'eve');
    await _key(tester, LogicalKeyboardKey.escape);
    expect(find.byKey(_editor), findsNothing);
    expect(_focusedText(), 'eve');

    // Typing a letter over true or false does nothing: they have a picker.
    await _focus(tester, '41');
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(_focusedText(), 'false');
    await _key(tester, LogicalKeyboardKey.keyX);
    expect(document.undoCount, 1);
    expect(_focusedText(), 'false');
  });

  testWidgets('undo, redo, and copy work from a cell', (tester) async {
    final (:document, :table) = await _pump(tester);
    document.setValue(document.document.nodeAtPath([0, 'name'])!.id, 'Eve');
    await tester.pumpAndSettle();
    await _focus(tester, 'Eve');
    await _key(tester, LogicalKeyboardKey.keyC, control: true);
    expect(_copied, ['Eve']);
    await _key(tester, LogicalKeyboardKey.keyZ, control: true);
    expect(find.text('Ada'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.keyZ, control: true, shift: true);
    expect(find.text('Eve'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.keyZ, control: true);
    await _key(tester, LogicalKeyboardKey.keyY, control: true);
    expect(find.text('Eve'), findsOneWidget);
    expect(table.hasSelection, isFalse);
  });

  testWidgets('shortcuts act on the selected rows', (tester) async {
    final (:document, :table) = await _pump(tester, enableSelection: true);
    await _focus(tester, 'Ada');
    await _key(tester, LogicalKeyboardKey.keyA, control: true);
    expect(table.selectionCount, 3);
    await _key(tester, LogicalKeyboardKey.keyC, control: true);
    expect(_copied.single, table.encodeSelection());
    await _key(tester, LogicalKeyboardKey.escape);
    expect(table.selectionCount, 0);

    // Without a selection there is nothing to remove.
    await _key(tester, LogicalKeyboardKey.delete);
    expect(document.undoCount, 0);

    table.selectRows([
      document.document.nodeAtPath([1])!.id,
    ]);
    await tester.pumpAndSettle();
    await _key(tester, LogicalKeyboardKey.keyD, control: true);
    expect(document.document.root!.childCount, 4);
    await _key(tester, LogicalKeyboardKey.keyZ, control: true);
    table.setSelectedRows([
      document.document.nodeAtPath([1])!.id,
    ]);
    await tester.pumpAndSettle();
    await _key(tester, LogicalKeyboardKey.delete);
    expect(document.document.root!.childCount, 2);
    expect(find.text('Bob'), findsNothing);
  });

  testWidgets('a read-only table selects and copies, and changes nothing', (
    tester,
  ) async {
    final (:document, :table) = await _pump(
      tester,
      readOnly: true,
      enableSelection: true,
    );
    // A click gives the grid the focus and picks the row to copy.
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    await _key(tester, LogicalKeyboardKey.keyC, control: true);
    expect(_copied.single, contains('Bob'));
    await _key(tester, LogicalKeyboardKey.keyA, control: true);
    expect(table.selectionCount, 3);
    await _key(tester, LogicalKeyboardKey.delete);
    await _key(tester, LogicalKeyboardKey.keyD, control: true);
    expect(document.document.root!.childCount, 3);
  });
}
