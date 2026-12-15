import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_button.dart';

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

void _mockClipboard(List<String> clipboard) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      clipboard.add(call.arguments['text'] as String);
    } else if (call.method == 'Clipboard.getData') {
      return <String, dynamic>{
        'text': clipboard.isEmpty ? null : clipboard.last,
      };
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });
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

JsonTreeRow _focusedRow(WidgetTester tester) => tester.widget<JsonTreeRow>(
  find.byWidgetPredicate(
    (widget) => widget is JsonTreeRow && (widget.focusNode?.hasFocus ?? false),
  ),
);

Future<void> _sendCtrl(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester, Finder rowText) async {
  await tester.tapAt(
    tester.getCenter(rowText),
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryButton,
  );
  await tester.pumpAndSettle();
}

Future<void> _tapMenu(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('readOnly', () {
    testWidgets('defaults hide edit chrome and ignore editing input', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final before = document.encode();

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: const JsonTreeOptions(
              rowActionsVisibility: JsonEditorRowActionsVisibility.always,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(JsonEditorToolbar), findsOneWidget);
      expect(find.byTooltip('Edit'), findsNothing);
      expect(find.byTooltip('Insert'), findsNothing);
      expect(find.byTooltip('More actions'), findsNothing);
      expect(find.byTooltip('Copy Value'), findsOneWidget);
      expect(find.byTooltip('Copy JSON Path'), findsNWidgets(2));

      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await _sendCtrl(tester, LogicalKeyboardKey.keyD);
      expect(document.encode(), before);

      await _openMenu(tester, find.textContaining('a :'));
      expect(find.text('Edit value'), findsNothing);
      expect(find.text('Insert'), findsNothing);
      expect(find.text('Remove'), findsNothing);
      expect(find.text('Copy JSON Path'), findsOneWidget);
    });
  });

  group('edit bar', () {
    testWidgets('undo and redo enable reactively and dirty state tracks '
        'history', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      _useTallSurface(tester);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
          width: 1100,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(JsonEditorToolbar), findsOneWidget);
      JsonEditorButton undoButton() => tester.widget<JsonEditorButton>(
        find.ancestor(
          of: find.byIcon(Icons.undo_rounded),
          matching: find.byType(JsonEditorButton),
        ),
      );
      JsonEditorButton redoButton() => tester.widget<JsonEditorButton>(
        find.ancestor(
          of: find.byIcon(Icons.redo_rounded),
          matching: find.byType(JsonEditorButton),
        ),
      );
      expect(undoButton().onPressed, isNull);
      expect(redoButton().onPressed, isNull);

      final a = _node(controller, 'a');
      expect(document.setValue(a.id, 2).applied, isTrue);
      await tester.pumpAndSettle();
      expect(undoButton().onPressed, isNotNull);
      expect(find.text('Unsaved changes'), findsOneWidget);
      expect(find.text('Undone'), findsNothing);

      await tester.tap(find.byIcon(Icons.undo_rounded));
      await tester.pumpAndSettle();
      expect(controller.document.nodeById(a.id)!.value, 1);
      expect(redoButton().onPressed, isNotNull);
      expect(find.text('Unsaved changes'), findsNothing);
      expect(find.text('Undone'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.redo_rounded));
      await tester.pumpAndSettle();
      expect(controller.document.nodeById(a.id)!.value, 2);
      expect(find.text('Redone'), findsOneWidget);
    });

    testWidgets('markClean notifies listeners and hides the unsaved badge', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var notifications = 0;
      controller.addListener(() => notifications++);
      _useTallSurface(tester);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
          width: 1100,
        ),
      );
      await tester.pumpAndSettle();

      final a = _node(controller, 'a');
      expect(document.setValue(a.id, 2).applied, isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);

      final before = notifications;
      document.markClean();
      await tester.pumpAndSettle();

      expect(notifications, greaterThan(before));
      expect(document.isDirty, isFalse);
      expect(find.text('Unsaved changes'), findsNothing);
    });

    testWidgets('narrow layouts show a dot, builders can wrap the bar, and '
        'showEditBar hides it', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final a = _node(controller, 'a');
      document.setValue(a.id, 2);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            narrowLayoutBreakpoint: 1000,
            toolbarBuilder: (context, details, defaultEditBar) => Row(
              children: [
                Expanded(child: defaultEditBar),
                IconButton(
                  key: const Key('mark-clean'),
                  icon: const Icon(Icons.save),
                  onPressed: details.markClean,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(JsonEditorToolbar), findsOneWidget);
      expect(
        find.byKey(const ValueKey('jsonEditorToolbarDirtyDot')),
        findsOneWidget,
      );
      expect(find.text('Unsaved changes'), findsNothing);

      await tester.tap(find.byKey(const Key('mark-clean')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonEditorToolbarDirtyDot')),
        findsNothing,
      );

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showToolbar: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonEditorToolbar), findsNothing);
    });
  });

  group('edit row actions', () {
    testWidgets('fixed slots on wide rows and only more on narrow rows', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            options: const JsonTreeOptions(
              rowActionsVisibility: JsonEditorRowActionsVisibility.always,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final a = _node(controller, 'a');
      final root = controller.document.root!;
      final closing = controller.document.nodes.firstWhere(
        (node) => node.isClosingBracket,
      );

      expect(
        find.descendant(of: _row(a), matching: find.byTooltip('Edit')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _row(a), matching: find.byTooltip('Insert')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _row(a), matching: find.byTooltip('More actions')),
        findsOneWidget,
      );

      // Unkeyed collection rows keep the edit slot empty but keep insert.
      expect(
        find.descendant(of: _row(root), matching: find.byTooltip('Edit')),
        findsNothing,
      );
      expect(
        find.descendant(of: _row(root), matching: find.byTooltip('Insert')),
        findsOneWidget,
      );

      // Closing brackets only offer actions while editing.
      expect(
        find.descendant(of: _row(closing), matching: find.byTooltip('Insert')),
        findsOneWidget,
      );

      // Appending through the closing-bracket insert adds a child.
      final childrenBefore = controller.document.root!.childCount;
      await tester.tap(
        find.descendant(of: _row(closing), matching: find.byTooltip('Insert')),
      );
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, childrenBefore + 1);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            narrowLayoutBreakpoint: 1000,
            options: const JsonTreeOptions(
              rowActionsVisibility: JsonEditorRowActionsVisibility.always,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Edit'), findsNothing);
      expect(find.byTooltip('Insert'), findsNothing);
      expect(find.byTooltip('More actions'), findsWidgets);
    });

    testWidgets('canEdit gates row actions and menu entries', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            canEdit: (node, action) =>
                action != JsonEditAction.editValue &&
                action != JsonEditAction.remove,
            options: const JsonTreeOptions(
              rowActionsVisibility: JsonEditorRowActionsVisibility.always,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final a = _node(controller, 'a');
      expect(
        find.descendant(of: _row(a), matching: find.byTooltip('Edit')),
        findsNothing,
      );
      await _openMenu(tester, find.textContaining('a :'));
      expect(find.text('Edit value'), findsNothing);
      expect(find.text('Remove'), findsNothing);
      expect(find.text('Duplicate'), findsOneWidget);
    });
  });

  group('context menu editing', () {
    testWidgets('change type uses smart conversions', (tester) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()
        ..loadValue({
          's': '42',
          'c': {'x': 1},
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openMenu(tester, find.textContaining('s :'));
      expect(find.text('Edit key'), findsOneWidget);
      expect(find.text('Edit value'), findsOneWidget);
      await _tapMenu(tester, 'Change type');
      await _tapMenu(tester, 'Number');
      var node = _node(controller, 's');
      expect(node.kind, JsonNodeKind.number);
      expect(node.value, 42);

      await _openMenu(tester, find.textContaining('c :'));
      await _tapMenu(tester, 'Change type');
      await _tapMenu(tester, 'String');
      node = _node(controller, 'c');
      expect(node.kind, JsonNodeKind.string);
      expect(node.value, '{"x":1}');
    });

    testWidgets('insert before, after, and inside', (tester) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Insert');
      await _tapMenu(tester, 'Insert after');
      expect(controller.document.root!.childCount, 2);
      expect(
        controller.document
            .childrenOf(controller.document.root!)
            .map((node) => node.key),
        ['a', 'a_2'],
      );
      // Commit the provisional row before opening the next menu: blurring an
      // untouched provisional row now discards it.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Insert');
      await _tapMenu(tester, 'Insert before');
      expect(controller.document.root!.childCount, 3);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      final root = controller.document.root!;
      await _openMenu(tester, find.byKey(ValueKey(root.id)));
      await _tapMenu(tester, 'Insert');
      await _tapMenu(tester, 'Insert inside');
      expect(controller.document.root!.childCount, 4);
      expect(
        controller.document.childrenOf(controller.document.root!).last.key,
        'key',
      );
    });

    testWidgets('provisional insert rechecks its permission before commit', (
      tester,
    ) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var allowInsertInside = true;
      Widget tree(Key key) => _wrap(
        JsonTree.controlled(
          key: key,
          document: controller.documentController,
          session: controller,
          readOnly: false,
          canEdit: (node, action) =>
              action != JsonEditAction.insertInside || allowInsertInside,
        ),
      );
      await tester.pumpWidget(tree(const ValueKey('tree-a')));
      await tester.pumpAndSettle();

      final root = controller.document.root!;
      await _openMenu(tester, find.byKey(ValueKey(root.id)));
      await _tapMenu(tester, 'Insert');
      await _tapMenu(tester, 'Insert inside');
      expect(controller.document.root!.childCount, 2);
      expect(document.document.root!.childCount, 1);
      expect(document.canUndo, isFalse);

      // Rekey while the provisional row is active; the permission metadata
      // must travel with the session preview.
      await tester.pumpWidget(tree(const ValueKey('tree-b')));
      await tester.pumpAndSettle();
      allowInsertInside = false;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      // The provisional preview remains, but nothing reached the document.
      expect(document.document.root!.childCount, 1);
      expect(document.undoCount, 0);
      expect(controller.editingTarget, isNotNull);
      expect(
        find.text(JsonEditorStrings.defaults.edit.permissionRestricted),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('provisional insert permission survives a keyed rekey', (
      tester,
    ) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      Widget tree(Key key) => _wrap(
        JsonTree.controlled(
          key: key,
          document: controller.documentController,
          session: controller,
          readOnly: false,
          canEdit: (node, action) => action == JsonEditAction.insertInside,
        ),
      );
      await tester.pumpWidget(tree(const ValueKey('tree-a')));
      await tester.pumpAndSettle();
      final root = controller.document.root!;
      await _openMenu(tester, find.byKey(ValueKey(root.id)));
      await _tapMenu(tester, 'Insert');
      await _tapMenu(tester, 'Insert inside');

      await tester.pumpWidget(tree(const ValueKey('tree-b')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(document.document.root!.childCount, 2);
      expect(document.undoCount, 1);
      expect(controller.editingTarget, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('insert before and after place object properties exactly', (
      tester,
    ) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'b': 2, 'c': 3});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      List<String?> keys() => controller.document
          .childrenOf(controller.document.root!)
          .map((node) => node.key)
          .toList();

      await _openMenu(tester, find.textContaining('b :'));
      await _tapMenu(tester, 'Insert');
      await _tapMenu(tester, 'Insert before');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(keys(), ['a', 'b_2', 'b', 'c']);

      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Insert');
      await _tapMenu(tester, 'Insert after');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(keys(), ['a', 'a_2', 'b_2', 'b', 'c']);
    });

    testWidgets('an empty contextMenuBuilder list suppresses the whole menu', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            options: JsonTreeOptions(
              contextMenuBuilder: (context, node, data, defaultItems) =>
                  const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openMenu(tester, find.textContaining('a :'));
      expect(find.byType(MenuItemButton), findsNothing);
      expect(find.text('Edit value'), findsNothing);
      expect(find.text('Copy JSON Path'), findsNothing);
    });

    testWidgets('duplicate and remove are single undo steps', (tester) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Duplicate');
      expect(controller.document.root!.childCount, 2);
      expect(document.undoCount, 1);
      document.undo();
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 1);

      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Remove');
      expect(controller.document.root!.childCount, 0);
      expect(document.undoCount, 1);
      expect(find.text('Removed'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Removed'), findsNothing);
    });

    testWidgets('multi-selection remove and duplicate are atomic', (
      tester,
    ) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'b': 2, 'c': 3});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final a = _node(controller, 'a');
      final b = _node(controller, 'b');
      controller
        ..toggleSelected(a)
        ..toggleSelected(b);
      await tester.pumpAndSettle();

      await _openMenu(tester, find.textContaining('a :'));
      expect(find.text('Edit value'), findsNothing);
      expect(find.text('Remove 2'), findsOneWidget);
      expect(find.text('Duplicate 2'), findsOneWidget);
      await _tapMenu(tester, 'Remove 2');
      expect(controller.document.root!.childCount, 1);
      expect(document.undoCount, 1);

      document.undo();
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 3);

      controller
        ..toggleSelected(_node(controller, 'a'))
        ..toggleSelected(_node(controller, 'b'));
      await tester.pumpAndSettle();
      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Duplicate 2');
      expect(controller.document.root!.childCount, 5);
      expect(document.undoCount, 1);
    });

    testWidgets('cut, copy, and paste use the clipboard', (tester) async {
      _useTallSurface(tester);
      final clipboard = <String>[];
      _mockClipboard(clipboard);
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1},
          'b': 2,
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Copy');
      expect(clipboard, ['{"x":1}']);

      await _openMenu(tester, find.textContaining('b :'));
      await _tapMenu(tester, 'Cut');
      expect(clipboard.last, '2');
      expect(controller.document.root!.childCount, 1);
      expect(document.undoCount, 1);
      document.undo();
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 2);

      clipboard.add('{"p": 9}');
      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Paste');
      expect(controller.document.root!.childCount, 3);
      final pasted = controller.document
          .childrenOf(controller.document.root!)
          .last;
      expect(pasted.key, 'key');
      expect(pasted.isObject, isTrue);
    });

    testWidgets('validator rejection shows the message and calls '
        'onEditRejected', (tester) async {
      _useTallSurface(tester);
      final rejected = <JsonEditResult>[];
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      document.validator = (document, edit) =>
          const JsonEditValidationResult.invalid('Blocked by host');
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            onEditRejected: rejected.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _openMenu(tester, find.textContaining('a :'));
      await _tapMenu(tester, 'Remove');
      expect(controller.document.root!.childCount, 1);
      expect(rejected, hasLength(1));
      expect(rejected.single.validation.message, 'Blocked by host');
      expect(find.text('Blocked by host'), findsOneWidget);
    });
  });

  group('edit shortcuts', () {
    testWidgets('undo, redo, duplicate, delete and boolean toggle', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'flag': true});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await _sendCtrl(tester, LogicalKeyboardKey.keyD);
      expect(controller.document.root!.childCount, 3);
      expect(find.text('Duplicated'), findsNothing);

      await _sendCtrl(tester, LogicalKeyboardKey.keyZ);
      expect(controller.document.root!.childCount, 2);
      expect(find.text('Undone'), findsOneWidget);

      await _sendCtrl(tester, LogicalKeyboardKey.keyZ, shift: true);
      expect(controller.document.root!.childCount, 3);
      expect(find.text('Redone'), findsOneWidget);

      await tester.tap(find.textContaining('flag :'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(_node(controller, 'flag').value, false);
    });

    testWidgets('multi-selection delete and duplicate respect canEdit on '
        'every selected node', (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'b': 2, 'c': 3});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            canEdit: (node, action) =>
                node.key != 'b' ||
                (action != JsonEditAction.remove &&
                    action != JsonEditAction.duplicate),
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final a = _node(controller, 'a');
      final b = _node(controller, 'b');
      controller
        ..toggleSelected(a)
        ..toggleSelected(b);
      await tester.pumpAndSettle();
      await tester.tap(_row(a));
      await tester.pumpAndSettle();

      // The focused node allows both actions, but 'b' does not.
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 3);

      await _sendCtrl(tester, LogicalKeyboardKey.keyD);
      expect(controller.document.root!.childCount, 3);

      controller.toggleSelected(b);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 2);
    });

    testWidgets('disallowed edit shortcuts fall through instead of being '
        'swallowed', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final seen = <LogicalKeyboardKey>[];
      await tester.pumpWidget(
        _wrap(
          Focus(
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent) seen.add(event.logicalKey);
              return KeyEventResult.ignored;
            },
            child: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              readOnly: false,
              canEdit: (node, action) => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await _sendCtrl(tester, LogicalKeyboardKey.keyD);
      await _sendCtrl(tester, LogicalKeyboardKey.keyZ);

      expect(
        seen,
        containsAll([
          LogicalKeyboardKey.delete,
          LogicalKeyboardKey.f2,
          LogicalKeyboardKey.keyD,
          LogicalKeyboardKey.keyZ,
        ]),
      );
    });

    testWidgets('Delete restores focus to next, previous, then parent', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue([0, 1, 2]);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final middle = controller.document.nodes.firstWhere(
        (node) => node.arrayIndex == 1,
      );
      await tester.tap(_row(middle));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(_focusedRow(tester).node.value, 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(_focusedRow(tester).node.value, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(_focusedRow(tester).node.depth, 0);
    });

    testWidgets('shortcuts are ignored while editing or when disabled', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            options: const JsonTreeOptions(enableEditShortcuts: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 1);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final a = _node(controller, 'a');
      controller.beginEdit(a.id);
      await tester.pumpAndSettle();
      await tester.tap(_row(a));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 1);
    });
  });

  testWidgets('owned tree forwards validator and onChanged', (tester) async {
    final changes = <JsonDocumentChange>[];
    const data = {'a': 1};
    JsonEditValidationResult reject(JsonDocument document, JsonEdit edit) =>
        const JsonEditValidationResult.invalid('Blocked');

    await tester.pumpWidget(
      _wrap(
        JsonTree(
          data: data,
          readOnly: false,
          onChanged: changes.add,
          validator: reject,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(find.text('Blocked'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(JsonTree(data: data, readOnly: false, onChanged: changes.add)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(changes, hasLength(1));
  });

  testWidgets('editing chrome renders in RTL and exposes edit semantics', (
    tester,
  ) async {
    _useTallSurface(tester);
    final semantics = tester.ensureSemantics();
    final document = JsonDocumentController()..loadValue({'a': 1});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          readOnly: false,
        ),
        direction: TextDirection.rtl,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(JsonEditorToolbar), findsOneWidget);
    expect(tester.takeException(), isNull);

    final a = _node(controller, 'a');
    final rowSemantics = tester
        .widgetList<Semantics>(
          find.descendant(of: _row(a), matching: find.byType(Semantics)),
        )
        .where((widget) => widget.properties.customSemanticsActions != null)
        .toList();
    expect(rowSemantics, isNotEmpty);
    final labels = rowSemantics
        .expand((widget) => widget.properties.customSemanticsActions!.keys)
        .map((action) => action.label)
        .toList();
    expect(labels, containsAll(['Edit', 'Insert', 'Duplicate', 'Remove']));

    await _openMenu(tester, find.textContaining('a :'));
    await _tapMenu(tester, 'Edit value');
    expect(controller.editingTarget, isNotNull);
    semantics.dispose();
  });

  testWidgets(
    'context menu highlights triggering row and restores focus on dismiss',
    (tester) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final a = _node(controller, 'a');
      final b = _node(controller, 'b');

      expect(tester.widget<JsonTreeRow>(_row(a)).isContextMenuTarget, isFalse);
      expect(tester.widget<JsonTreeRow>(_row(b)).isContextMenuTarget, isFalse);

      await _openMenu(tester, find.textContaining('b :'));
      expect(tester.widget<JsonTreeRow>(_row(a)).isContextMenuTarget, isFalse);
      expect(tester.widget<JsonTreeRow>(_row(b)).isContextMenuTarget, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(tester.widget<JsonTreeRow>(_row(b)).isContextMenuTarget, isFalse);
      final bFocusNode = tester.widget<JsonTreeRow>(_row(b)).focusNode;
      expect(bFocusNode?.hasFocus, isTrue);
    },
  );

  testWidgets(
    'selection bar exposes bulk duplicate, cut, remove and floating placement',
    (tester) async {
      _useTallSurface(tester);
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'b': 2, 'c': 3});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            options: const JsonTreeOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.floating,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller
        ..toggleSelected(_node(controller, 'a'))
        ..toggleSelected(_node(controller, 'b'));
      await tester.pumpAndSettle();

      final bar = tester.widget<JsonTreeSelectionBar>(
        find.byType(JsonTreeSelectionBar),
      );
      expect(bar.placement, JsonEditorSelectionBarPlacement.floating);
      expect(bar.onDuplicateSelection, isNotNull);
      expect(bar.onCutSelection, isNotNull);
      expect(bar.onRemoveSelection, isNotNull);

      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 5);
      expect(document.undoCount, 1);

      document.undo();
      await tester.pumpAndSettle();
      expect(controller.selectionCount, 2);

      await tester.tap(find.byTooltip('Remove'));
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 1);
    },
  );
}
