import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _options = JsonCodeOptions(autoApply: true);
const _pause = Duration(milliseconds: 400);

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(2000, 800);
    addTearDown(view.reset);
  });

  late JsonDocumentController document;
  late JsonCodeSession session;

  void create(String source, {JsonEditValidator? validator}) {
    document = JsonDocumentController(validator: validator)..load(source);
    session = JsonCodeSession(document: document);
    addTearDown(() {
      session.dispose();
      document.dispose();
    });
  }

  Widget app(Widget child) => MaterialApp(
    theme: ThemeData(platform: TargetPlatform.linux),
    home: Scaffold(body: child),
  );

  Widget code({bool showStatusBar = true, bool showToolbar = true}) =>
      JsonCode.controlled(
        document: document,
        session: session,
        readOnly: false,
        options: _options,
        showStatusBar: showStatusBar,
        showToolbar: showToolbar,
      );

  final field = find.byKey(const ValueKey('jsonCodeField'));
  TextEditingValue value(WidgetTester tester) =>
      tester.widget<TextField>(field).controller!.value;

  /// Types [text] over the first [old], leaving the caret behind it.
  Future<void> type(WidgetTester tester, String old, String text) async {
    await tester.showKeyboard(field);
    final before = value(tester).text;
    final start = before.indexOf(old);
    expect(start, isNonNegative);
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: before.replaceRange(start, start + old.length, text),
        selection: TextSelection.collapsed(offset: start + text.length),
      ),
    );
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
  }

  testWidgets('typing reaches the document after a pause', (tester) async {
    create('{"a": 1, "b": 2}');
    await tester.pumpWidget(
      app(
        Row(
          children: [
            Expanded(child: code()),
            Expanded(child: JsonTree.controlled(document: document)),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await type(tester, '1', '12');
    expect(find.text('Apply'), findsNothing);
    expect(find.byTooltip('Apply'), findsNothing);
    await type(tester, '12', '123');
    expect(document.encode(), '{"a":1,"b":2}');
    await tester.pump(_pause);
    expect(document.encode(), '{"a":123,"b":2}');
    expect(find.textContaining('123', findRichText: true), findsNWidgets(2));
    // The editor keeps the text, the caret, and the focus.
    expect(value(tester).text, '{\n  "a": 123,\n  "b": 2\n}');
    expect(value(tester).selection.extentOffset, 12);
    expect(session.isDiverged, isFalse);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('a change edits only its own node', (tester) async {
    final edits = <JsonEdit>[];
    create(
      '{"list": [{"x": 1, "y": 2}, {"x": 3}], "z": null}',
      validator: (document, edit) {
        edits.add(edit);
        return const JsonEditValidationResult.valid();
      },
    );
    await tester.pumpWidget(app(code()));
    await type(tester, '3', '30');
    await tester.pump(_pause);
    final x = document.nodeAtPath(['list', 1, 'x'])!;
    expect(edits.single, JsonSetValueEdit(targetId: x.id, value: 30));
    // A renamed key changes its object.
    await type(tester, '"y"', '"why"');
    await tester.pump(_pause);
    expect(
      edits.last,
      JsonSetValueEdit(
        targetId: document.nodeAtPath(['list', 0])!.id,
        value: const {'x': 1, 'why': 2},
      ),
    );
    // Formatting changes nothing.
    await type(tester, '"why": 2', '"why":    2');
    await tester.pump(_pause);
    expect(edits, hasLength(2));
    expect(session.isDiverged, isFalse);
  });

  testWidgets('text that is not JSON waits until it is fixed', (tester) async {
    create('{"a": 1}');
    await tester.pumpWidget(app(code()));
    await type(tester, '1', '1,');
    // Nobody finishes a line in one go: nothing changes right away.
    expect(find.byTooltip('Revert'), findsNothing);
    await tester.pump(_pause);
    expect(document.encode(), '{"a":1}');
    expect(find.byKey(const ValueKey('jsonCodeError')), findsNothing);
    expect(find.textContaining('Extra comma before }'), findsOne);
    expect(find.text('Revert'), findsOne);
    expect(find.text('Repair'), findsOne);
    await type(tester, '1,', '1, "b": 2');
    expect(find.text('Revert'), findsOne);
    await tester.pump(_pause);
    expect(document.encode(), '{"a":1,"b":2}');
    await tester.pump();
    expect(find.text('Revert'), findsNothing);

    await type(tester, '2', '2,');
    await tester.pump(_pause);
    await tester.tap(find.text('Repair'));
    await tester.pump(_pause);
    expect(value(tester).text, isNot(contains('2,')));
    expect(session.isDiverged, isFalse);

    await type(tester, '2', '');
    await tester.pump(_pause);
    await tester.tap(find.text('Revert'));
    await tester.pump(_pause);
    expect(document.encode(), '{"a":1,"b":2}');
    expect(session.isDiverged, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('opened text that is broken shows a notice', (tester) async {
    create('null');
    await tester.pumpWidget(app(code()));
    session.setDraft('{a: 1');
    await tester.pump();
    await tester.pump(_pause);
    await tester.pump();
    final notice = find.byKey(const ValueKey('jsonCodeError'));
    expect(notice, findsOne);
    expect(find.text('Repair'), findsOne);
    await type(tester, 'a', '"a"');
    expect(notice, findsOne);
    await tester.pump(_pause);
    expect(find.text('Missing closing } (Ln 1, Col 8)'), findsOne);
    await tester.tap(find.text('Repair'));
    await tester.pump(_pause);
    await tester.pump();
    expect(document.encode(), '{"a":1}');
    expect(notice, findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('without its bars, Code still says what is wrong', (
    tester,
  ) async {
    create('{"a": 1}');
    await tester.pumpWidget(
      app(code(showStatusBar: false, showToolbar: false)),
    );
    await type(tester, '1', '');
    await tester.pump();
    expect(find.byKey(const ValueKey('jsonCodeCommitStrip')), findsNothing);
    await tester.pump(_pause);
    await tester.pump();
    expect(find.byKey(const ValueKey('jsonCodeCommitStrip')), findsOne);
    expect(find.byKey(const ValueKey('jsonCodeError')), findsOne);
    await type(tester, '"a": ', '"a": 5');
    await tester.pump(_pause);
    await tester.pump();
    expect(document.encode(), '{"a":5}');
    expect(find.byKey(const ValueKey('jsonCodeCommitStrip')), findsNothing);
    expect(find.byKey(const ValueKey('jsonCodeError')), findsNothing);
  });

  testWidgets('an emptied editor does not empty the document', (tester) async {
    create('{"a": 1}');
    await tester.pumpWidget(app(code()));
    await type(tester, value(tester).text, '');
    await tester.pump(_pause);
    expect(document.encode(), '{"a":1}');
    await tester.showKeyboard(field);
    await tester.enterText(field, '[1]');
    await tester.pump(_pause);
    expect(document.encode(), '[1]');
  });

  testWidgets('starts an empty document', (tester) async {
    create('null');
    document.setDocument(JsonDocument.empty());
    await tester.pumpWidget(app(code()));
    await tester.enterText(field, '{"new": true}');
    await tester.pump(_pause);
    expect(document.encode(), '{"new":true}');
  });

  testWidgets('each pause is one undo step, with the text as typed', (
    tester,
  ) async {
    create('{"a": 1, "b": 2}');
    await tester.pumpWidget(app(code()));
    await type(tester, '  "a": 1', '"a" :7');
    await tester.pump(_pause);
    await type(tester, '2', '20');
    await type(tester, '20', '200');
    await tester.pump(_pause);
    expect(document.undoCount, 2);
    await press(tester, LogicalKeyboardKey.keyZ);
    expect(document.encode(), '{"a":7,"b":2}');
    expect(value(tester).text, '{\n"a" :7,\n  "b": 2\n}');
    expect(
      value(tester).selection.extentOffset,
      value(tester).text.indexOf('2') + 1,
    );
    await press(tester, LogicalKeyboardKey.keyZ);
    expect(document.encode(), '{"a":1,"b":2}');
    await press(tester, LogicalKeyboardKey.keyY);
    await press(tester, LogicalKeyboardKey.keyY);
    expect(value(tester).text, '{\n"a" :7,\n  "b": 200\n}');
    expect(document.encode(), '{"a":7,"b":200}');
    // Undo before the pause takes back what was just typed.
    await type(tester, '200', '2001');
    await press(tester, LogicalKeyboardKey.keyZ);
    expect(document.encode(), '{"a":7,"b":200}');
    expect(value(tester).text, '{\n"a" :7,\n  "b": 200\n}');
    await press(tester, LogicalKeyboardKey.keyY);
    expect(document.encode(), '{"a":7,"b":2001}');
    await tester.pumpAndSettle();
  });

  testWidgets('a refused value waits with its reason', (tester) async {
    create(
      '{"age": 5}',
      validator: (document, edit) =>
          edit is JsonSetValueEdit && (edit.value as num) > 100
          ? const JsonEditValidationResult.invalid('Too old')
          : const JsonEditValidationResult.valid(),
    );
    final rejected = <JsonEditResult>[];
    await tester.pumpWidget(
      app(
        JsonCode.controlled(
          document: document,
          session: session,
          readOnly: false,
          options: _options,
          onEditRejected: rejected.add,
        ),
      ),
    );
    await type(tester, '5', '500');
    await tester.pump(_pause);
    await tester.pump(_pause);
    expect(rejected, hasLength(1));
    expect(find.text('Too old'), findsOne);
    expect(find.text('Repair'), findsNothing);
    await type(tester, '500', '50');
    expect(find.text('Too old'), findsOne);
    await tester.pump(_pause);
    await tester.pump();
    expect(find.text('Too old'), findsNothing);
    expect(document.encode(), '{"age":50}');
  });

  testWidgets('leaving the editor or the pane does not wait', (tester) async {
    create('{"a": 1}');
    final other = FocusNode();
    addTearDown(other.dispose);
    Widget page({required bool showCode}) => app(
      Column(
        children: [
          TextField(focusNode: other),
          if (showCode) Expanded(child: code()),
        ],
      ),
    );
    await tester.pumpWidget(page(showCode: true));
    await type(tester, '1', '2');
    other.requestFocus();
    await tester.pump();
    expect(document.encode(), '{"a":2}');

    await type(tester, '2', '3');
    await tester.pumpWidget(page(showCode: false));
    expect(document.encode(), '{"a":3}');
    expect(session.isDiverged, isFalse);
    await tester.pumpWidget(page(showCode: true));
    await tester.pumpAndSettle();
    expect(value(tester).text, contains('3'));

    await type(tester, '3', '4');
    await press(tester, LogicalKeyboardKey.enter);
    expect(document.encode(), '{"a":4}');
    expect(session.commitEdits(), isTrue);
  });

  testWidgets('works in JsonEditor across modes and when it goes away', (
    tester,
  ) async {
    create('{"a": 1}');
    final controller = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.code,
    );
    await tester.pumpWidget(
      app(
        JsonEditor.controlled(
          controller: controller,
          readOnly: false,
          codeOptions: _options,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await type(tester, '1', '2');
    controller.requestMode(JsonEditorMode.tree);
    await tester.pumpAndSettle();
    expect(controller.document.encode(), '{"a":2}');
    expect(controller.hasPendingCodeDraft, isFalse);
    controller.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();
    // Only text that needs the user counts as pending.
    await type(tester, '2', '');
    expect(controller.hasPendingCodeDraft, isFalse);
    controller.requestMode(JsonEditorMode.tree);
    await tester.pumpAndSettle();
    expect(controller.hasPendingCodeDraft, isTrue);
    controller.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();
    await type(tester, '"a": ', '"a": 3');
    await tester.pumpWidget(const SizedBox());
    expect(document.encode(), '{"a":3}');
    controller.dispose();
  });

  testWidgets('follows other edits with its caret and folds', (tester) async {
    create('{"first": [1, 2], "a": 1, "last": [3, 4]}');
    await tester.pumpWidget(app(code()));
    await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('jsonCodeFold-6')));
    await tester.pump();
    expect(session.collapsedFolds, {1, 6});
    await type(tester, '"last"', '"end"');
    await tester.pump(_pause);
    final a = document.nodeAtPath(['a'])!;
    document.applyEdit(JsonSetValueEdit(targetId: a.id, value: const [1]));
    await tester.pump();
    final text = value(tester).text;
    expect(text, contains('"end"'));
    expect(value(tester).selection.extentOffset, text.indexOf('"end"') + 5);
    // The array that took a new line moved the fold below it.
    expect(session.collapsedFolds, {1, 8});
    await tester.pumpAndSettle();
  });

  testWidgets('keeps comparison marks in place while typing', (tester) async {
    create('{"a": 1, "b": 2, "c": 3}');
    final other = JsonDocumentController()..load('{"a": 1, "b": 0, "c": 3}');
    final compare = JsonCompareController(left: other, right: document);
    addTearDown(() {
      compare.dispose();
      other.dispose();
    });
    await tester.pumpWidget(app(code()));
    await tester.pumpAndSettle();
    double? marked() {
      final boxes = find.descendant(
        of: find.byKey(const ValueKey('jsonCodeList')),
        matching: find.byWidgetPredicate(
          (box) => box is ColoredBox && box.color.a > 0.1 && box.color.a < 0.4,
        ),
      );
      return boxes.evaluate().isEmpty ? null : tester.getTopLeft(boxes).dy;
    }

    final before = marked()!;
    final line = tester.getSize(field).height / 5;
    await type(tester, '{', '{\n\n');
    expect(marked(), closeTo(before + 2 * line, 2));
    await type(tester, '"a": 1', '"a": ');
    expect(marked(), closeTo(before + 2 * line, 2));
    await tester.pump(_pause);
    await type(tester, '"a": ', '"a": 5');
    await tester.pump(_pause);
    // Now the changed line has its own, joined with the one below.
    await tester.pump(_pause);
    expect(marked(), closeTo(before + line, 2));
    await tester.pumpAndSettle();
  });

  testWidgets('a conflict still asks first', (tester) async {
    create('{"a": 1, "b": 2}');
    await tester.pumpWidget(app(code()));
    await type(tester, '1', '');
    await tester.pump(_pause);
    final b = document.nodeAtPath(['b'])!;
    document.applyEdit(JsonSetValueEdit(targetId: b.id, value: 3));
    await tester.pump();
    expect(find.byKey(const ValueKey('jsonCodeError')), findsOne);
    await type(tester, '"a": ', '"a": 5');
    await tester.pump(_pause);
    expect(document.encode(), '{"a":1,"b":3}');
    expect(find.text('Replace document with draft'), findsOne);
    await tester.tap(find.text('Revert'));
    await tester.pump(_pause);
    expect(value(tester).text, '{\n  "a": 1,\n  "b": 3\n}');
  });

  test('options', () {
    expect(const JsonCodeOptions().autoApply, isFalse);
    expect(const JsonCodeOptions().copyWith(autoApply: true), _options);
    expect(_options == const JsonCodeOptions(), isFalse);
    expect(_options.hashCode, const JsonCodeOptions(autoApply: true).hashCode);
  });
}
