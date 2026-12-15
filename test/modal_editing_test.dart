import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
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

JsonTreeSession _controller(Object? data) {
  final document = JsonDocumentController()..loadValue(data);
  final controller = JsonTreeSession(document: document);
  addTearDown(() {
    controller.dispose();
    controller.documentController.dispose();
  });
  return controller;
}

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

JsonNode _node(JsonTreeSession controller, String key) =>
    controller.document.nodes.firstWhere((node) => node.key == key);

Finder _row(JsonNode node) => find.byKey(ValueKey(node.id));

Finder get _editor => find.byKey(const ValueKey('jsonTreeNodeEditor'));
Finder get _dialog => find.byKey(const ValueKey('jsonTreeNodeEditorDialog'));
Finder get _sheet => find.byKey(const ValueKey('jsonTreeNodeEditorSheet'));
Finder get _actionSheet => find.byKey(const ValueKey('jsonTreeActionSheet'));
Finder get _keyField =>
    find.byKey(const ValueKey('jsonTreeNodeEditorKeyField'));
Finder get _valueField =>
    find.byKey(const ValueKey('jsonTreeNodeEditorValueField'));
Finder get _typeSelector =>
    find.byKey(const ValueKey('jsonTreeNodeEditorTypeSelector'));
Finder get _saveButton => find.byKey(const ValueKey('jsonTreeNodeEditorSave'));
Finder get _cancelButton =>
    find.byKey(const ValueKey('jsonTreeNodeEditorCancel'));

Future<void> _pumpTree(
  WidgetTester tester,
  JsonTreeSession controller, {
  double width = 900,
  double height = 700,
  bool readOnly = false,
  JsonTreeEditorPresentation editorPresentation =
      JsonTreeEditorPresentation.auto,
  JsonTreeValueEditorBuilder? valueEditorBuilder,
  double narrowLayoutBreakpoint = 520,
  bool enableSelection = false,
  TextDirection direction = TextDirection.ltr,
  JsonEditorCanEdit? canEdit,
}) async {
  await tester.pumpWidget(
    _wrap(
      JsonTree.controlled(
        document: controller.documentController,
        session: controller,
        readOnly: readOnly,
        canEdit: canEdit,
        narrowLayoutBreakpoint: narrowLayoutBreakpoint,
        options: JsonTreeOptions(
          editorPresentation: editorPresentation,
          valueEditorBuilder: valueEditorBuilder,
          enableSelection: enableSelection,
        ),
      ),
      width: width,
      height: height,
      direction: direction,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _focusRow(WidgetTester tester, JsonNode node) async {
  await tester.tap(_row(node));
  await tester.pumpAndSettle();
}

Future<void> _pressEnter(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

Future<void> _pressAltEnter(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
  await tester.pumpAndSettle();
}

Future<void> _pressCtrlEnter(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await tester.pumpAndSettle();
}

Future<void> _openEditor(WidgetTester tester, JsonNode node) async {
  await _focusRow(tester, node);
  await _pressEnter(tester);
}

Future<void> _openMenu(WidgetTester tester, Finder rowText) async {
  await tester.tapAt(
    tester.getCenter(rowText),
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryButton,
  );
  await tester.pumpAndSettle();
}

Future<void> _selectType(WidgetTester tester, String label) async {
  await tester.tap(_typeSelector);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('auto presentation', () {
    testWidgets('narrow viewports open the bottom sheet editor', (
      tester,
    ) async {
      final controller = _controller({'a': 'short'});
      await _pumpTree(tester, controller, width: 400);
      await _openEditor(tester, _node(controller, 'a'));

      expect(_editor, findsOneWidget);
      expect(_sheet, findsOneWidget);
      expect(_dialog, findsNothing);
    });

    testWidgets('wide short strings stay inline', (tester) async {
      final controller = _controller({'a': 'short'});
      await _pumpTree(tester, controller);
      await _openEditor(tester, _node(controller, 'a'));

      expect(_editor, findsNothing);
      expect(_dialog, findsNothing);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('wide multiline strings open the dialog editor', (
      tester,
    ) async {
      final controller = _controller({'s': 'line one\nline two'});
      await _pumpTree(tester, controller);
      await _openEditor(tester, _node(controller, 's'));

      expect(_editor, findsOneWidget);
      expect(_dialog, findsOneWidget);
      expect(_sheet, findsNothing);
    });

    testWidgets('wide strings over the inline limit open the dialog editor', (
      tester,
    ) async {
      final controller = _controller({'s': 'x' * 257});
      await _pumpTree(tester, controller);
      await _openEditor(tester, _node(controller, 's'));

      expect(_editor, findsOneWidget);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('Alt+Enter opens the modal editor on desktop', (tester) async {
      final controller = _controller({'a': 'short'});
      await _pumpTree(tester, controller);
      await _focusRow(tester, _node(controller, 'a'));
      await _pressAltEnter(tester);

      expect(_editor, findsOneWidget);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('Edit value on a multiline string opens the dialog and keeps '
        'newlines', (tester) async {
      final controller = _controller({'s': 'line one\nline two'});
      await _pumpTree(tester, controller);
      await _openMenu(tester, find.textContaining('s :'));
      await tester.tap(find.text('Edit value'));
      await tester.pumpAndSettle();

      expect(_editor, findsOneWidget);
      expect(_dialog, findsOneWidget);
      expect(
        tester.widget<TextField>(_valueField).controller!.text,
        'line one\nline two',
      );

      await tester.enterText(_valueField, 'changed\nvalue');
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();
      expect(_node(controller, 's').value, 'changed\nvalue');
    });

    testWidgets('a direct beginEdit on a multiline string redirects to the '
        'modal', (tester) async {
      final controller = _controller({'s': 'a\nb'});
      await _pumpTree(tester, controller);
      controller.beginEdit(_node(controller, 's').id);
      await tester.pumpAndSettle();

      expect(_editor, findsOneWidget);
      expect(_dialog, findsOneWidget);
      expect(_valueField, findsOneWidget);
      expect(tester.widget<TextField>(_valueField).controller!.text, 'a\nb');
    });

    testWidgets('touch long-press opens the action sheet on a wide viewport', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();

      expect(_actionSheet, findsOneWidget);
    });

    testWidgets('mouse right-click keeps the desktop popover menu', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller);
      await tester.tapAt(
        tester.getCenter(find.textContaining('a :')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();

      expect(_actionSheet, findsNothing);
      expect(find.text('Edit value'), findsOneWidget);
    });
  });

  group('forced presentation', () {
    testWidgets('modal forces the dialog for short strings on wide viewports', (
      tester,
    ) async {
      final controller = _controller({'a': 'short'});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
      );
      await _openEditor(tester, _node(controller, 'a'));

      expect(_editor, findsOneWidget);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('inline cannot force multiline strings into the single-line '
        'row editor', (tester) async {
      final controller = _controller({'s': 'line one\nline two'});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.inline,
      );
      await _openEditor(tester, _node(controller, 's'));

      // The single-line inline field would truncate the newline, so the modal
      // editor opens instead, with the full text intact.
      expect(_editor, findsOneWidget);
      expect(_dialog, findsOneWidget);
      expect(
        tester.widget<TextField>(_valueField).controller!.text,
        'line one\nline two',
      );
    });
  });

  group('modal editor', () {
    testWidgets('saves key, type, and value as one undo step', (tester) async {
      final controller = _controller({'a': 1});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
      );
      await _openEditor(tester, _node(controller, 'a'));

      await tester.enterText(_keyField, 'b');
      await _selectType(tester, 'String');
      await tester.enterText(_valueField, 'hello');
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(_editor, findsNothing);
      final node = _node(controller, 'b');
      expect(node.kind, JsonNodeKind.string);
      expect(node.value, 'hello');
      expect(controller.documentController.undoCount, 1);
      expect(controller.documentController.undo(), isTrue);
      await tester.pumpAndSettle();
      expect(_node(controller, 'a').value, 1);
    });

    testWidgets('Ctrl+Enter saves the draft', (tester) async {
      final controller = _controller({'a': 'x'});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
      );
      await _openEditor(tester, _node(controller, 'a'));
      await tester.enterText(_valueField, 'changed');
      await _pressCtrlEnter(tester);

      expect(_editor, findsNothing);
      expect(_node(controller, 'a').value, 'changed');
      expect(controller.documentController.undoCount, 1);
    });

    testWidgets('invalid numbers show an error and keep the editor open', (
      tester,
    ) async {
      final controller = _controller({'n': 1});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
      );
      await _openEditor(tester, _node(controller, 'n'));
      await tester.enterText(_valueField, 'abc');
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid number'), findsOneWidget);
      expect(_editor, findsOneWidget);
      expect(_node(controller, 'n').value, 1);
      expect(controller.documentController.undoCount, 0);
    });

    testWidgets('duplicate keys show an error and keep the editor open', (
      tester,
    ) async {
      final controller = _controller({'a': 1, 'b': 2});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
      );
      await _openEditor(tester, _node(controller, 'a'));
      await tester.enterText(_keyField, 'b');
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(find.text('A sibling already uses that key.'), findsOneWidget);
      expect(_editor, findsOneWidget);
      expect(_node(controller, 'a').key, 'a');
      expect(controller.documentController.undoCount, 0);
    });

    testWidgets('cancel makes zero changes', (tester) async {
      final controller = _controller({'a': 1});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
      );
      await _openEditor(tester, _node(controller, 'a'));
      await tester.enterText(_keyField, 'renamed');
      await tester.enterText(_valueField, '99');
      await tester.tap(_cancelButton);
      await tester.pumpAndSettle();

      expect(_editor, findsNothing);
      expect(_node(controller, 'a').value, 1);
      expect(controller.documentController.undoCount, 0);
    });

    testWidgets('type selector lists all six JSON kinds', (tester) async {
      final controller = _controller({'a': 1});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
      );
      await _openEditor(tester, _node(controller, 'a'));
      await tester.tap(_typeSelector);
      await tester.pumpAndSettle();

      for (final label in [
        'String',
        'Number',
        'Boolean',
        'Null',
        'Object',
        'Array',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
    });

    testWidgets('canEdit disables the key field and hides the type selector', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
        canEdit: (node, action) =>
            action != JsonEditAction.editKey &&
            action != JsonEditAction.changeType,
      );
      await _openEditor(tester, _node(controller, 'a'));

      expect(_editor, findsOneWidget);
      expect(tester.widget<TextField>(_keyField).enabled, isFalse);
      expect(_typeSelector, findsNothing);
      expect(find.text('Type: Number'), findsOneWidget);
    });

    testWidgets('array elements have no key field', (tester) async {
      final controller = _controller([1, 2]);
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
      );
      final element = controller.document.nodes.firstWhere(
        (node) => node.arrayIndex == 0,
      );
      await _openEditor(tester, element);

      expect(_editor, findsOneWidget);
      expect(_keyField, findsNothing);
      expect(_valueField, findsOneWidget);
    });
  });

  group('new node', () {
    testWidgets('action sheet insert cancels without touching the document', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller, width: 400);
      final before = controller.documentController.encode();

      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insert after'));
      await tester.pumpAndSettle();

      expect(_editor, findsOneWidget);
      expect(find.text('New node'), findsOneWidget);
      await tester.tap(_cancelButton);
      await tester.pumpAndSettle();

      expect(controller.documentController.encode(), before);
      expect(controller.documentController.undoCount, 0);
      expect(controller.documentController.isDirty, isFalse);
    });

    testWidgets('action sheet insert saves in one undo step', (tester) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller, width: 400);
      final childrenBefore = controller.document.root!.childCount;

      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insert after'));
      await tester.pumpAndSettle();
      await tester.enterText(_keyField, 'b');
      await _selectType(tester, 'Number');
      await tester.enterText(_valueField, '42');
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, childrenBefore + 1);
      expect(_node(controller, 'b').value, 42);
      expect(controller.documentController.undoCount, 1);
    });

    testWidgets(
      'modal mode Insert key opens the dialog without a placeholder',
      (tester) async {
        final controller = _controller({'a': 1});
        await _pumpTree(
          tester,
          controller,
          editorPresentation: JsonTreeEditorPresentation.modal,
        );
        final childrenBefore = controller.document.root!.childCount;
        await _focusRow(tester, _node(controller, 'a'));
        await tester.sendKeyEvent(LogicalKeyboardKey.insert);
        await tester.pumpAndSettle();

        expect(_editor, findsOneWidget);
        expect(_dialog, findsOneWidget);
        // No placeholder row exists while the modal is open.
        expect(controller.document.root!.childCount, childrenBefore);
        expect(controller.documentController.undoCount, 0);

        await tester.tap(_cancelButton);
        await tester.pumpAndSettle();
        expect(controller.document.root!.childCount, childrenBefore);
        expect(controller.documentController.undoCount, 0);
      },
    );
  });

  group('valueEditorBuilder', () {
    testWidgets('receives working details and the default editor', (
      tester,
    ) async {
      final controller = _controller({'a': 'x', 'b': 'y'});
      JsonTreeValueEditorDetails? captured;
      Widget? capturedDefault;
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
        valueEditorBuilder: (context, details, defaultEditor) {
          captured = details;
          capturedDefault = defaultEditor;
          return defaultEditor;
        },
      );
      await _openEditor(tester, _node(controller, 'a'));

      expect(captured, isNotNull);
      expect(capturedDefault, isA<Widget>());
      expect(captured!.node?.key, 'a');
      expect(captured!.isNewNode, isFalse);
      expect(captured!.initial.key, 'a');
      expect(captured!.initial.kind, JsonNodeKind.string);

      // validate is a dry run: duplicate key is rejected, original is valid.
      expect(
        captured!.validate(captured!.initial.copyWith(key: () => 'b')),
        isNotNull,
      );
      expect(captured!.validate(captured!.initial), isNull);
      expect(_node(controller, 'a').key, 'a');

      // submit applies the change and closes the modal.
      final error = captured!.submit(
        captured!.initial.copyWith(value: () => 'z'),
      );
      expect(error, isNull);
      await tester.pumpAndSettle();
      expect(_editor, findsNothing);
      expect(_node(controller, 'a').value, 'z');
      expect(controller.documentController.undoCount, 1);
    });

    testWidgets('cancel from details closes without changes', (tester) async {
      final controller = _controller({'a': 'x'});
      JsonTreeValueEditorDetails? captured;
      await _pumpTree(
        tester,
        controller,
        editorPresentation: JsonTreeEditorPresentation.modal,
        valueEditorBuilder: (context, details, defaultEditor) {
          captured = details;
          return defaultEditor;
        },
      );
      await _openEditor(tester, _node(controller, 'a'));
      captured!.cancel();
      await tester.pumpAndSettle();

      expect(_editor, findsNothing);
      expect(_node(controller, 'a').value, 'x');
      expect(controller.documentController.undoCount, 0);
    });
  });

  group('mobile action sheet', () {
    testWidgets('lists edit, insert, clipboard, remove, and viewer actions', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller, width: 400);
      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();

      expect(_actionSheet, findsOneWidget);
      for (final label in [
        'Edit',
        'Insert before',
        'Insert after',
        'Duplicate',
        'Cut',
        'Copy',
        'Paste',
        'Remove',
        'Copy JSON Path',
        'Show full value',
      ]) {
        expect(
          find.descendant(of: _actionSheet, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      // Primitives have no expand/collapse or paste-inside actions.
      expect(
        find.descendant(
          of: _actionSheet,
          matching: find.text('Expand subtree'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: _actionSheet, matching: find.text('Paste inside')),
        findsNothing,
      );
    });

    testWidgets('collection rows expose insert-inside and expand actions', (
      tester,
    ) async {
      _useTallSurface(tester);
      final controller = _controller({
        'list': [1, 2],
      });
      await _pumpTree(tester, controller, width: 400, height: 1200);
      final list = _node(controller, 'list');
      await tester.longPress(find.textContaining('list :'));
      await tester.pumpAndSettle();

      expect(_actionSheet, findsOneWidget);
      expect(find.text('Insert inside'), findsOneWidget);
      expect(
        find.text(
          controller.isExpanded(list) ? 'Collapse subtree' : 'Expand subtree',
        ),
        findsOneWidget,
      );
      expect(find.text('Paste inside'), findsOneWidget);
    });

    testWidgets('respects canEdit for entries and the remove action', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      await _pumpTree(
        tester,
        controller,
        width: 400,
        canEdit: (node, action) =>
            action != JsonEditAction.remove &&
            action != JsonEditAction.insertAfter,
      );
      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: _actionSheet, matching: find.text('Remove')),
        findsNothing,
      );
      expect(
        find.descendant(of: _actionSheet, matching: find.text('Insert after')),
        findsNothing,
      );
      expect(
        find.descendant(of: _actionSheet, matching: find.text('Duplicate')),
        findsOneWidget,
      );
    });

    testWidgets('renders in RTL without layout errors', (tester) async {
      final controller = _controller({'a': 1});
      await _pumpTree(
        tester,
        controller,
        width: 400,
        direction: TextDirection.rtl,
      );
      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();

      expect(_actionSheet, findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Edit opens the bottom sheet editor', (tester) async {
      final controller = _controller({'a': 1});
      await _pumpTree(tester, controller, width: 400);
      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(_editor, findsOneWidget);
      expect(_sheet, findsOneWidget);
    });
  });

  group('draft model', () {
    test('copyWith keeps values unless explicitly cleared', () {
      const draft = JsonTreeEditDraft(
        key: 'a',
        kind: JsonNodeKind.number,
        value: 1,
      );
      expect(draft.copyWith(), draft);
      expect(draft.copyWith(key: () => 'b').key, 'b');
      expect(draft.copyWith(key: () => null).key, isNull);
      expect(draft.copyWith(value: () => null).value, isNull);
      expect(
        draft.copyWith(kind: JsonNodeKind.string).kind,
        JsonNodeKind.string,
      );
      expect(
        draft.copyWith(kind: JsonNodeKind.string),
        const JsonTreeEditDraft(key: 'a', kind: JsonNodeKind.string, value: 1),
      );
      expect(draft.hashCode, draft.copyWith().hashCode);
      expect(draft.toString(), contains('JsonTreeEditDraft'));
    });
  });

  test('editorPresentation defaults to auto and is configurable', () {
    expect(
      const JsonTree(data: {}).options.editorPresentation,
      JsonTreeEditorPresentation.auto,
    );
    expect(const JsonTree(data: {}).options.valueEditorBuilder, isNull);
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      controller.documentController.dispose();
    });
    final tree = JsonTree.controlled(
      document: controller.documentController,
      session: controller,
      options: JsonTreeOptions(
        editorPresentation: JsonTreeEditorPresentation.modal,
        valueEditorBuilder: (context, details, defaultEditor) => defaultEditor,
      ),
    );
    expect(tree.options.editorPresentation, JsonTreeEditorPresentation.modal);
    expect(tree.options.valueEditorBuilder, isNotNull);
  });
}
