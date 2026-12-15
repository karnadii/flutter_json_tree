import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  double width = 900,
  double height = 700,
}) => MaterialApp(
  home: Directionality(
    textDirection: direction,
    child: Scaffold(
      body: Center(
        child: SizedBox(width: width, height: height, child: child),
      ),
    ),
  ),
);

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

JsonTreeSession _controller(Object? data) {
  final document = JsonDocumentController()..loadValue(data);
  final controller = JsonTreeSession(document: document);
  addTearDown(() {
    controller.dispose();
    controller.documentController.dispose();
  });
  return controller;
}

JsonNode _node(JsonTreeSession controller, String key) =>
    controller.document.nodes.firstWhere((node) => node.key == key);

Finder _row(JsonNode node) => find.byKey(ValueKey(node.id));

Finder get _inlineField => find.byType(TextField);

Future<void> _pumpTree(
  WidgetTester tester,
  JsonTreeSession controller, {
  bool readOnly = false,
  bool showToolbar = true,
  JsonValueTyping valueTyping = JsonValueTyping.preserve,
  bool enableTextSelection = false,
  bool enableSelection = false,
  TextDirection direction = TextDirection.ltr,
}) async {
  await tester.pumpWidget(
    _wrap(
      JsonTree.controlled(
        document: controller.documentController,
        session: controller,
        readOnly: readOnly,
        showToolbar: showToolbar,
        options: JsonTreeOptions(
          valueTyping: valueTyping,
          enableTextSelection: enableTextSelection,
          enableSelection: enableSelection,
        ),
      ),
      direction: direction,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapRow(WidgetTester tester, JsonNode node) async {
  await tester.tap(_row(node));
  await tester.pumpAndSettle();
}

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
  bool control = false,
}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await tester.pumpAndSettle();
}

RenderParagraph _rowParagraph(WidgetTester tester, JsonNode node) {
  final richText = find.descendant(
    of: _row(node),
    matching: find.byType(RichText),
  );
  return tester.renderObject<RenderParagraph>(richText.first);
}

Future<void> _doubleTapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position, kind: PointerDeviceKind.mouse);
  await tester.pump();
  await tester.tapAt(position, kind: PointerDeviceKind.mouse);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Enter and F2 triggers', () {
    testWidgets('inline edit commits and cancels without the toolbar', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller, showToolbar: false);
      expect(find.byType(JsonEditorToolbar), findsNothing);

      // Enter commits the inline draft; Escape cancels the next one.
      // Neither route depends on the (hidden) toolbar.
      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_inlineField, findsOneWidget);
      await tester.enterText(_inlineField, '7');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_node(controller, 'a').value, 7);
      expect(controller.documentController.undoCount, 1);

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_inlineField, findsOneWidget);
      await tester.enterText(_inlineField, '9');
      await _press(tester, LogicalKeyboardKey.escape);
      expect(_inlineField, findsNothing);
      expect(_node(controller, 'a').value, 7);
      expect(controller.documentController.undoCount, 1);
    });

    testWidgets('Enter edits primitives, toggles collections, and toggles '
        'booleans', (tester) async {
      final controller = _controller({
        'a': 1,
        'flag': true,
        'list': [1, 2],
      });
      await _pumpTree(tester, controller);

      // Primitive: opens the value editor.
      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_inlineField, findsOneWidget);
      await tester.enterText(_inlineField, '7');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_node(controller, 'a').value, 7);
      expect(controller.documentController.undoCount, 1);

      // Boolean: toggles immediately, no editor.
      await _tapRow(tester, _node(controller, 'flag'));
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_inlineField, findsNothing);
      expect(_node(controller, 'flag').value, false);

      // Collection: keeps toggling expansion.
      final list = _node(controller, 'list');
      await _tapRow(tester, list);
      final expandedBefore = controller.isExpanded(list);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_inlineField, findsNothing);
      expect(controller.isExpanded(list), !expandedBefore);
    });

    testWidgets('F2 edits keys on keyed nodes and values on array primitives', (
      tester,
    ) async {
      final controller = _controller({
        'a': 1,
        'arr': [10, 20],
      });
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.f2);
      expect(_inlineField, findsOneWidget);
      expect(tester.widget<TextField>(_inlineField).controller!.text, 'a');
      await tester.enterText(_inlineField, 'renamed');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_node(controller, 'renamed').value, 1);

      final item = controller.document.nodes.firstWhere(
        (node) => node.arrayIndex == 0 && node.depth == 2,
      );
      await _tapRow(tester, item);
      await _press(tester, LogicalKeyboardKey.f2);
      expect(_inlineField, findsOneWidget);
      expect(tester.widget<TextField>(_inlineField).controller!.text, '10');
    });
  });

  group('manual double click', () {
    testWidgets('key and value hit-testing works in LTR', (tester) async {
      final controller = _controller({'key': 'a-very-long-value'});
      await _pumpTree(tester, controller);
      final node = _node(controller, 'key');
      final paragraph = _rowParagraph(tester, node);
      final topLeft = paragraph.localToGlobal(Offset.zero);
      final size = paragraph.size;

      await _doubleTapAt(tester, topLeft + Offset(4, size.height / 2));
      expect(controller.editingTarget, isNotNull);
      expect(controller.editingTarget!.field, JsonTreeEditField.key);

      await _press(tester, LogicalKeyboardKey.escape);
      expect(controller.editingTarget, isNull);

      await _doubleTapAt(
        tester,
        topLeft + Offset(size.width - 4, size.height / 2),
      );
      expect(controller.editingTarget, isNotNull);
      expect(controller.editingTarget!.field, JsonTreeEditField.value);
    });

    testWidgets('key and value hit-testing works in RTL', (tester) async {
      final controller = _controller({'key': 'a-very-long-value'});
      await _pumpTree(tester, controller, direction: TextDirection.rtl);
      final node = _node(controller, 'key');
      final paragraph = _rowParagraph(tester, node);
      final topLeft = paragraph.localToGlobal(Offset.zero);
      final size = paragraph.size;

      // In RTL the logical start (the key) sits at the right edge.
      await _doubleTapAt(
        tester,
        topLeft + Offset(size.width - 4, size.height / 2),
      );
      expect(controller.editingTarget, isNotNull);
      expect(controller.editingTarget!.field, JsonTreeEditField.key);

      await _press(tester, LogicalKeyboardKey.escape);
      // Mid-row is well past the short key in RTL, so it maps to the value.
      await _doubleTapAt(
        tester,
        topLeft + Offset(size.width / 2, size.height / 2),
      );
      expect(controller.editingTarget, isNotNull);
      expect(controller.editingTarget!.field, JsonTreeEditField.value);
    });

    testWidgets('single tap responds immediately without a double-tap delay', (
      tester,
    ) async {
      final controller = _controller({
        'list': [1, 2],
      });
      await _pumpTree(tester, controller);
      final list = _node(controller, 'list');
      final expandedBefore = controller.isExpanded(list);

      await tester.tap(_row(list));
      // One frame only: a 300ms double-tap timeout would not have elapsed.
      await tester.pump();
      expect(controller.isExpanded(list), !expandedBefore);
    });

    testWidgets('double click to edit is disabled with text selection', (
      tester,
    ) async {
      final controller = _controller({'key': 'value'});
      await _pumpTree(tester, controller, enableTextSelection: true);
      final node = _node(controller, 'key');
      final paragraph = _rowParagraph(tester, node);
      final topLeft = paragraph.localToGlobal(Offset.zero);
      final size = paragraph.size;

      await _doubleTapAt(tester, topLeft + Offset(4, size.height / 2));
      expect(controller.editingTarget, isNull);
    });

    testWidgets(
      'double click on boolean key edits key; double click on value toggles',
      (tester) async {
        final controller = _controller({'flag': true});
        await _pumpTree(tester, controller);
        final flag = _node(controller, 'flag');
        final paragraph = _rowParagraph(tester, flag);

        // Double-clicking the key starts inline key rename without toggling.
        await _doubleTapAt(
          tester,
          paragraph.localToGlobal(Offset.zero) +
              Offset(4, paragraph.size.height / 2),
        );
        expect(
          controller.editingTarget,
          JsonTreeEditingTarget(nodeId: flag.id, field: JsonTreeEditField.key),
        );
        expect(_node(controller, 'flag').value, true);

        controller.cancelEdit();
        await tester.pumpAndSettle();

        // Double-clicking the boolean value toggles it immediately.
        final valueParagraph = _rowParagraph(tester, flag);
        final valueOffset = valueParagraph.text.toPlainText().indexOf('true');
        final valueBox = valueParagraph
            .getBoxesForSelection(
              TextSelection(
                baseOffset: valueOffset,
                extentOffset: valueOffset + 4,
              ),
            )
            .first
            .toRect();
        await _doubleTapAt(
          tester,
          valueParagraph.localToGlobal(valueBox.center),
        );
        expect(_node(controller, 'flag').value, false);
        expect(controller.documentController.undoCount, 1);
      },
    );

    testWidgets('double click on a collection restores expansion and edits '
        'the key', (tester) async {
      final controller = _controller({
        'list': [1, 2],
      });
      await _pumpTree(tester, controller);
      final list = _node(controller, 'list');
      final expandedBefore = controller.isExpanded(list);
      final paragraph = _rowParagraph(tester, list);

      await _doubleTapAt(
        tester,
        paragraph.localToGlobal(Offset.zero) +
            Offset(4, paragraph.size.height / 2),
      );
      expect(controller.isExpanded(list), expandedBefore);
      expect(controller.editingTarget!.field, JsonTreeEditField.key);
    });
  });

  group('single edit session', () {
    testWidgets('Tab moves key to value without committing and Shift+Tab '
        'moves back', (tester) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.f2);
      await tester.enterText(_inlineField, 'b');
      await _press(tester, LogicalKeyboardKey.tab);

      expect(controller.editingTarget, isNotNull);
      expect(
        tester.widget<JsonTreeRow>(_row(_node(controller, 'a'))).inlineField,
        JsonTreeEditField.value,
      );
      // Nothing is committed while the session is open.
      expect(_node(controller, 'a').key, 'a');

      await _press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(
        tester.widget<JsonTreeRow>(_row(_node(controller, 'a'))).inlineField,
        JsonTreeEditField.key,
      );

      // Tab from key goes back to value, and Tab from value commits.
      await _press(tester, LogicalKeyboardKey.tab);
      expect(
        tester.widget<JsonTreeRow>(_row(_node(controller, 'a'))).inlineField,
        JsonTreeEditField.value,
      );
      await _press(tester, LogicalKeyboardKey.tab);
      expect(controller.editingTarget, isNull);
      expect(_node(controller, 'b'), isNotNull);
    });

    testWidgets('Enter commits rename and value change as one undo step', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.f2);
      await tester.enterText(_inlineField, 'b');
      await _press(tester, LogicalKeyboardKey.tab);
      await tester.enterText(_inlineField, '2');
      await _press(tester, LogicalKeyboardKey.enter);

      expect(controller.documentController.undoCount, 1);
      expect(_node(controller, 'b').value, 2);
      expect(controller.documentController.undo(), isTrue);
      expect(_node(controller, 'a').value, 1);
    });

    testWidgets('Escape cancels without clearing search or selection', (
      tester,
    ) async {
      final controller = _controller({'a': 1, 'b': 2});
      await _pumpTree(tester, controller, enableSelection: true);
      final a = _node(controller, 'a');
      controller
        ..toggleSelected(a)
        ..search('a');
      await tester.pumpAndSettle();
      expect(controller.hasSearchQuery, isTrue);
      expect(controller.hasSelection, isTrue);

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.f2);
      await tester.enterText(_inlineField, 'zzz');
      await _press(tester, LogicalKeyboardKey.escape);

      expect(controller.editingTarget, isNull);
      expect(controller.hasSearchQuery, isTrue);
      expect(controller.hasSelection, isTrue);
      expect(_node(controller, 'a').key, 'a');
    });

    testWidgets('blur commits a valid draft and cancels an invalid one', (
      tester,
    ) async {
      final controller = _controller({'a': 1, 'b': 2});
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, '5');
      await _tapRow(tester, _node(controller, 'b'));
      expect(controller.editingTarget, isNull);
      expect(_node(controller, 'a').value, 5);

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, 'abc');
      await _tapRow(tester, _node(controller, 'b'));
      expect(controller.editingTarget, isNull);
      expect(_node(controller, 'a').value, 5);
    });

    testWidgets('Tab from a collection key commits the rename', (tester) async {
      final controller = _controller({
        'list': [1],
      });
      await _pumpTree(tester, controller);
      await _tapRow(tester, _node(controller, 'list'));
      await _press(tester, LogicalKeyboardKey.f2);
      await tester.enterText(_inlineField, 'renamed');
      await _press(tester, LogicalKeyboardKey.tab);

      expect(controller.editingTarget, isNull);
      expect(_node(controller, 'renamed').isCollection, isTrue);
    });

    testWidgets('a duplicate key shows an inline error and Tab stays on the '
        'key', (tester) async {
      final controller = _controller({'a': 1, 'b': 2});
      await _pumpTree(tester, controller);
      final a = _node(controller, 'a');
      await _tapRow(tester, a);
      await _press(tester, LogicalKeyboardKey.f2);
      await tester.enterText(_inlineField, 'b');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();

      expect(find.text('A sibling already uses that key.'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.tab);
      expect(
        tester.widget<JsonTreeRow>(_row(a)).inlineField,
        JsonTreeEditField.key,
      );
      expect(_node(controller, 'a').key, 'a');
    });

    testWidgets('an empty key is valid JSON and commits', (tester) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.f2);
      await tester.enterText(_inlineField, '');
      await _press(tester, LogicalKeyboardKey.enter);

      expect(controller.document.root!.childCount, 1);
      expect(
        controller.document.childrenOf(controller.document.root!).single.key,
        '',
      );
    });
  });

  group('value typing', () {
    testWidgets('preserve keeps "123" as a string', (tester) async {
      final controller = _controller({'s': 'x'});
      await _pumpTree(tester, controller);
      await _tapRow(tester, _node(controller, 's'));
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, '123');
      await _press(tester, LogicalKeyboardKey.enter);

      final node = _node(controller, 's');
      expect(node.kind, JsonNodeKind.string);
      expect(node.value, '123');
    });

    testWidgets('preserve rejects an invalid number and keeps the fixed row '
        'extent', (tester) async {
      _useTallSurface(tester);
      final controller = _controller({'n': 1});
      await _pumpTree(tester, controller);
      final n = _node(controller, 'n');
      final heightBefore = tester.getSize(_row(n)).height;

      await _tapRow(tester, n);
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, 'abc');
      await tester.pump(const Duration(milliseconds: 200));
      // The error overlay is shown from a post-frame callback, so it needs one
      // more frame to build.
      await tester.pump();

      expect(find.text('Enter a valid number'), findsOneWidget);
      expect(tester.getSize(_row(n)).height, heightBefore);
      expect(_node(controller, 'n').value, 1);
      await _press(tester, LogicalKeyboardKey.escape);
    });

    testWidgets('null nodes infer {} / [] / 42 / true / null', (tester) async {
      _useTallSurface(tester);
      final controller = _controller({
        'object': null,
        'array': null,
        'number': null,
        'boolean': null,
        'nil': null,
      });
      await _pumpTree(tester, controller);

      Future<void> typeInto(String key, String text) async {
        await _tapRow(tester, _node(controller, key));
        await _press(tester, LogicalKeyboardKey.enter);
        await tester.enterText(_inlineField, text);
        await _press(tester, LogicalKeyboardKey.enter);
      }

      await typeInto('object', '{}');
      await typeInto('array', '[]');
      await typeInto('number', '42');
      await typeInto('boolean', 'true');
      await typeInto('nil', 'null');

      expect(_node(controller, 'object').kind, JsonNodeKind.object);
      expect(_node(controller, 'object').childCount, 0);
      expect(_node(controller, 'array').kind, JsonNodeKind.array);
      expect(_node(controller, 'number').value, 42);
      expect(_node(controller, 'boolean').value, true);
      expect(_node(controller, 'nil').value, isNull);
    });

    testWidgets('provisional inserts always infer their type', (tester) async {
      _useTallSurface(tester);
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      await _tapRow(tester, _node(controller, 'a'));

      await _press(tester, LogicalKeyboardKey.insert);
      await tester.enterText(_inlineField, 'b');
      await _press(tester, LogicalKeyboardKey.tab);
      await tester.enterText(_inlineField, '42');
      await _press(tester, LogicalKeyboardKey.enter);

      final b = _node(controller, 'b');
      expect(b.kind, JsonNodeKind.number);
      expect(b.value, 42);
    });

    testWidgets('infer mode infers types on all primitives', (tester) async {
      final controller = _controller({'s': 'x', 'n': 1});
      await _pumpTree(tester, controller, valueTyping: JsonValueTyping.infer);

      await _tapRow(tester, _node(controller, 's'));
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, '42');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_node(controller, 's').kind, JsonNodeKind.number);
      expect(_node(controller, 's').value, 42);

      await _tapRow(tester, _node(controller, 'n'));
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, 'true');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_node(controller, 'n').value, true);

      // The string node is now a number, so Enter still opens its editor.
      await _tapRow(tester, _node(controller, 's'));
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, '"quoted"');
      await _press(tester, LogicalKeyboardKey.enter);
      expect(_node(controller, 's').value, 'quoted');
    });
  });

  group('key isolation', () {
    testWidgets('Delete, Ctrl+Z, Space, and arrows do not trigger tree '
        'shortcuts while editing', (tester) async {
      final controller = _controller({'a': 1, 'flag': true});
      await _pumpTree(tester, controller);
      // Give the history something to undo that must survive Ctrl+Z.
      controller.documentController.setValue(
        _node(controller, 'flag').id,
        false,
      );
      await tester.pumpAndSettle();

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);
      final nodeCount = controller.document.nodes.length;
      final undoCount = controller.documentController.undoCount;

      await _press(tester, LogicalKeyboardKey.delete);
      expect(controller.document.nodes.length, nodeCount);

      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(controller.editingTarget, isNotNull);

      await _press(tester, LogicalKeyboardKey.space);
      expect(_node(controller, 'flag').value, false);

      await _press(tester, LogicalKeyboardKey.keyZ, control: true);
      expect(_node(controller, 'flag').value, false);
      expect(controller.documentController.undoCount, undoCount);
      expect(controller.editingTarget, isNotNull);
    });
  });

  group('provisional insert', () {
    testWidgets('Insert opens inline editing; Escape discards without history '
        'and Enter commits one undo step', (tester) async {
      _useTallSurface(tester);
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      final childCount = controller.document.root!.childCount;

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.insert);
      expect(_inlineField, findsOneWidget);
      expect(controller.document.root!.childCount, childCount + 1);
      expect(controller.documentController.canUndo, isFalse);
      expect(controller.documentController.isDirty, isFalse);
      expect(controller.editingTarget!.field, JsonTreeEditField.key);
      final field = tester.widget<TextField>(_inlineField);
      expect(field.controller!.selection.baseOffset, 0);
      expect(
        field.controller!.selection.extentOffset,
        field.controller!.text.length,
      );

      await _press(tester, LogicalKeyboardKey.escape);
      expect(controller.document.root!.childCount, childCount);
      expect(controller.documentController.canUndo, isFalse);
      expect(controller.documentController.isDirty, isFalse);
      expect(controller.editingTarget, isNull);

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.insert);
      await tester.enterText(_inlineField, 'b');
      await _press(tester, LogicalKeyboardKey.tab);
      await tester.enterText(_inlineField, '42');
      await _press(tester, LogicalKeyboardKey.enter);

      expect(controller.documentController.undoCount, 1);
      expect(_node(controller, 'b').value, 42);
      expect(controller.documentController.isDirty, isTrue);
      expect(controller.documentController.undo(), isTrue);
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, childCount);
    });
  });

  group('empty string affordance', () {
    testWidgets('empty strings render a clickable chip that opens editing', (
      tester,
    ) async {
      final controller = _controller({'s': ''});
      await _pumpTree(tester, controller);
      final s = _node(controller, 's');
      expect(find.text('""'), findsOneWidget);

      await tester.tap(find.text('""'));
      await tester.pumpAndSettle();
      expect(controller.editingTarget?.nodeId, s.id);
      expect(controller.editingTarget?.field, JsonTreeEditField.value);
    });
  });

  group('keep alive', () {
    testWidgets('scrolling the editing row away keeps its draft and session', (
      tester,
    ) async {
      final controller = _controller([for (var i = 0; i < 100; i++) i]);
      await _pumpTree(tester, controller);
      final first = controller.document.nodes.firstWhere(
        (node) => node.arrayIndex == 0,
      );
      await _tapRow(tester, first);
      await _press(tester, LogicalKeyboardKey.f2);
      await tester.enterText(_inlineField, 'draft');
      expect(controller.editingTarget, isNotNull);

      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();

      final kept = find.byType(TextField, skipOffstage: false);
      expect(kept, findsOneWidget);
      expect(tester.widget<TextField>(kept).controller!.text, 'draft');
      expect(controller.editingTarget!.nodeId, first.id);

      await tester.drag(find.byType(ListView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_inlineField).controller!.text, 'draft');
    });
  });

  group('app lifecycle', () {
    testWidgets('inactive window blur does not commit or cancel the draft', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, '5');

      // ignore: invalid_use_of_protected_member
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      addTearDown(() {
        // ignore: invalid_use_of_protected_member
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      });
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      expect(controller.editingTarget, isNotNull);
      expect(_node(controller, 'a').value, 1);
      expect(tester.widget<TextField>(_inlineField).controller!.text, '5');

      // ignore: invalid_use_of_protected_member
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(controller.editingTarget, isNotNull);
      expect(tester.widget<TextField>(_inlineField).controller!.text, '5');
    });
  });

  group('readOnly safety', () {
    testWidgets('beginEdit on a read-only tree does not trap keyboard '
        'navigation', (tester) async {
      final controller = _controller({'a': 1, 'b': 2});
      await _pumpTree(tester, controller, readOnly: true);
      final a = _node(controller, 'a');
      await _tapRow(tester, a);

      controller.beginEdit(a.id);
      await tester.pumpAndSettle();

      expect(controller.editingTarget, isNull);
      expect(_inlineField, findsNothing);

      await _press(tester, LogicalKeyboardKey.arrowDown);
      final focused = tester.widget<JsonTreeRow>(
        find.byWidgetPredicate(
          (widget) =>
              widget is JsonTreeRow && (widget.focusNode?.hasFocus ?? false),
        ),
      );
      expect(focused.node.key, 'b');
    });

    testWidgets('flipping readOnly mid-edit cancels instead of freezing', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);
      await tester.enterText(_inlineField, '5');
      expect(controller.editingTarget, isNotNull);

      await _pumpTree(tester, controller, readOnly: true);
      expect(controller.editingTarget, isNull);
      expect(_inlineField, findsNothing);
      // The draft is discarded, never committed into the read-only tree.
      expect(_node(controller, 'a').value, 1);
      expect(controller.documentController.undoCount, 0);

      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(tester.takeException(), isNull);
    });
  });

  group('IME composition', () {
    testWidgets('Enter while composing does not commit the edit', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.enter);

      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'か',
          composing: TextRange(start: 0, end: 1),
        ),
      );
      await tester.pump();
      expect(tester.widget<TextField>(_inlineField).controller!.text, 'か');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(controller.editingTarget, isNotNull);
      expect(_node(controller, 'a').value, 1);
      expect(tester.widget<TextField>(_inlineField).controller!.text, 'か');
    });
  });

  group('provisional blur', () {
    testWidgets('blurring an untouched provisional insert discards it', (
      tester,
    ) async {
      _useTallSurface(tester);
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      final childCount = controller.document.root!.childCount;

      await _tapRow(tester, _node(controller, 'a'));
      await _press(tester, LogicalKeyboardKey.insert);
      expect(_inlineField, findsOneWidget);
      expect(controller.document.root!.childCount, childCount + 1);

      // Clicking another row blurs the placeholder without any typed draft.
      await _tapRow(tester, _node(controller, 'a'));
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, childCount);
      expect(controller.documentController.canUndo, isFalse);
      expect(controller.documentController.isDirty, isFalse);
      expect(controller.editingTarget, isNull);
    });

    testWidgets(
      'arrowRight and arrowLeft sub-focus leaf key/value and Enter edits key',
      (tester) async {
        final controller = _controller({'a': 'hello'});
        await _pumpTree(tester, controller);
        final a = _node(controller, 'a');

        await _tapRow(tester, a);
        // Pointer tap keeps focus ring hidden until keyboard navigation.
        expect(tester.widget<JsonTreeRow>(_row(a)).showFocusRing, isFalse);

        // First arrowRight enables keyboard focus ring and focuses key.
        await _press(tester, LogicalKeyboardKey.arrowRight);
        expect(tester.widget<JsonTreeRow>(_row(a)).showFocusRing, isTrue);

        // Enter while key is sub-focused edits the key, not the value.
        await _press(tester, LogicalKeyboardKey.enter);
        expect(controller.editingTarget?.field, JsonTreeEditField.key);
        await _press(tester, LogicalKeyboardKey.escape);
        expect(controller.editingTarget, isNull);

        // arrowRight twice moves from key to value; Enter edits value.
        await _press(tester, LogicalKeyboardKey.arrowRight);
        await _press(tester, LogicalKeyboardKey.arrowRight);
        await _press(tester, LogicalKeyboardKey.enter);
        expect(controller.editingTarget?.field, JsonTreeEditField.value);
      },
    );
  });

  test('valueTyping defaults to preserve and is configurable', () {
    expect(
      const JsonTree(data: {}).options.valueTyping,
      JsonValueTyping.preserve,
    );
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      controller.documentController.dispose();
    });
    final tree = JsonTree.controlled(
      document: controller.documentController,
      session: controller,
      options: const JsonTreeOptions(valueTyping: JsonValueTyping.infer),
    );
    expect(tree.options.valueTyping, JsonValueTyping.infer);
  });

  group('Edit toolbar and expanded full editor', () {
    testWidgets(
      'inline edit shows edit toolbar with path, badge, Apply, and Cancel',
      (tester) async {
        final controller = _controller({'title': 'hello'});
        await _pumpTree(tester, controller);
        expect(find.byType(JsonEditorToolbar), findsOneWidget);

        await _tapRow(tester, _node(controller, 'title'));
        await _press(tester, LogicalKeyboardKey.enter);
        expect(_inlineField, findsOneWidget);
        expect(find.byType(JsonEditorToolbar), findsNothing);
        expect(find.text(r'$.title'), findsWidgets);
        expect(find.text('String'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('jsonTreeExpandEditor')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('jsonTreeEditCancel')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('jsonTreeEditApply')), findsOneWidget);

        // Edit and Cancel discards without committing.
        await tester.enterText(_inlineField, 'draft');
        await tester.tap(find.byKey(const ValueKey('jsonTreeEditCancel')));
        await tester.pumpAndSettle();
        expect(_inlineField, findsNothing);
        expect(find.byType(JsonEditorToolbar), findsOneWidget);
        expect(_node(controller, 'title').value, 'hello');

        // Edit and Apply commits the change.
        await _tapRow(tester, _node(controller, 'title'));
        await _press(tester, LogicalKeyboardKey.enter);
        await tester.enterText(_inlineField, 'world');
        await tester.tap(find.byKey(const ValueKey('jsonTreeEditApply')));
        await tester.pumpAndSettle();
        expect(_inlineField, findsNothing);
        expect(find.byType(JsonEditorToolbar), findsOneWidget);
        expect(_node(controller, 'title').value, 'world');
      },
    );

    testWidgets(
      'expand button toggles multiline editor, preserves draft, and commits '
      'multiline text',
      (tester) async {
        final controller = _controller({'note': 'short'});
        await _pumpTree(tester, controller);

        await _tapRow(tester, _node(controller, 'note'));
        await _press(tester, LogicalKeyboardKey.enter);
        await tester.enterText(_inlineField, 'line 1');
        await tester.pump();

        // Expand switches from the row field to the multiline expanded field.
        await tester.tap(find.byKey(const ValueKey('jsonTreeExpandEditor')));
        await tester.pumpAndSettle();
        final expandedFinder = find.byKey(
          const ValueKey('jsonTreeExpandedField'),
        );
        expect(expandedFinder, findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(
          tester.widget<TextField>(expandedFinder).controller?.text,
          'line 1',
        );

        // Type multiline text and collapse back: draft stays intact.
        await tester.enterText(expandedFinder, 'line 1\nline 2');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('jsonTreeExpandEditor')));
        await tester.pumpAndSettle();
        expect(expandedFinder, findsNothing);
        expect(_inlineField, findsOneWidget);
        expect(
          tester.widget<TextField>(_inlineField).controller?.text,
          'line 1\nline 2',
        );

        // Expand again and commit with Apply.
        await tester.tap(find.byKey(const ValueKey('jsonTreeExpandEditor')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('jsonTreeEditApply')));
        await tester.pumpAndSettle();
        expect(expandedFinder, findsNothing);
        expect(_node(controller, 'note').value, 'line 1\nline 2');
      },
    );

    testWidgets(
      'expanded editor commits with Ctrl+Enter and cancels on Escape',
      (tester) async {
        final controller = _controller({'note': 'initial'});
        await _pumpTree(tester, controller);

        await _tapRow(tester, _node(controller, 'note'));
        await _press(tester, LogicalKeyboardKey.enter);
        await tester.tap(find.byKey(const ValueKey('jsonTreeExpandEditor')));
        await tester.pumpAndSettle();

        final expandedFinder = find.byKey(
          const ValueKey('jsonTreeExpandedField'),
        );
        await tester.enterText(expandedFinder, 'changed');
        await _press(tester, LogicalKeyboardKey.escape);
        expect(expandedFinder, findsNothing);
        expect(_node(controller, 'note').value, 'initial');

        // Re-open, edit, and commit with Ctrl+Enter.
        await _tapRow(tester, _node(controller, 'note'));
        await _press(tester, LogicalKeyboardKey.enter);
        await tester.tap(find.byKey(const ValueKey('jsonTreeExpandEditor')));
        await tester.pumpAndSettle();
        await tester.enterText(expandedFinder, 'committed\ntext');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await _press(tester, LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(expandedFinder, findsNothing);
        expect(_node(controller, 'note').value, 'committed\ntext');
      },
    );
  });
}
