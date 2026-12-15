import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_clipboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 900, height: 700, child: child)),
  ),
);

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _mockClipboard(
  List<String> clipboard, {
  bool failRead = false,
  bool failWrite = false,
}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      if (failWrite) {
        throw PlatformException(code: 'clipboard_error', message: 'denied');
      }
      clipboard.add(call.arguments['text'] as String);
    } else if (call.method == 'Clipboard.getData') {
      if (failRead) {
        throw PlatformException(code: 'clipboard_error', message: 'denied');
      }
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

JsonTreeSession _controller(Object? data) {
  final document = JsonDocumentController()..loadValue(data);
  final controller = JsonTreeSession(document: document);
  addTearDown(() {
    controller.dispose();
    controller.documentController.dispose();
  });
  return controller;
}

Future<void> _pumpTree(
  WidgetTester tester,
  JsonTreeSession controller, {
  bool enableSelection = false,
  JsonEditorCanEdit? canEdit,
}) async {
  await tester.pumpWidget(
    _wrap(
      JsonTree.controlled(
        document: controller.documentController,
        session: controller,
        readOnly: false,
        canEdit: canEdit,
        options: JsonTreeOptions(enableSelection: enableSelection),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

JsonNode _node(JsonTreeSession controller, String key) => controller
    .document
    .nodes
    .firstWhere((node) => node.key == key && !node.isClosingBracket);

/// Re-resolves [node] after edits; old instances keep their old flat indices.
JsonNode _fresh(JsonTreeSession controller, JsonNode node) =>
    controller.document.nodeById(node.id)!;

JsonNode _child(JsonTreeSession controller, JsonNode parent, String key) =>
    controller.document
        .childrenOf(_fresh(controller, parent))
        .firstWhere((node) => node.key == key);

JsonNode _closing(JsonTreeSession controller, JsonNode collection) =>
    controller.document.nodes.firstWhere(
      (node) => node.isClosingBracket && node.parentId == collection.id,
    );

Future<void> _tapRow(WidgetTester tester, JsonNode node) async {
  await tester.tap(find.byKey(ValueKey(node.id)));
  await tester.pumpAndSettle();
}

Future<void> _sendCtrl(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyEvent(key);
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

Future<void> _closeInlineEditor(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(resetClipboardMemo);

  group('memo key preservation', () {
    testWidgets(
      'copying an object property keeps its key and suffixes collisions',
      (tester) async {
        _useTallSurface(tester);
        final clipboard = <String>[];
        _mockClipboard(clipboard);
        final controller = _controller({
          'source': {'a': 1},
          'target': <String, Object?>{},
        });
        await _pumpTree(tester, controller);

        await _tapRow(
          tester,
          _child(controller, _node(controller, 'source'), 'a'),
        );
        await _sendCtrl(tester, LogicalKeyboardKey.keyC);
        expect(clipboard, ['1']);

        await _tapRow(
          tester,
          _closing(controller, _node(controller, 'target')),
        );
        await _sendCtrl(tester, LogicalKeyboardKey.keyV);
        expect(_child(controller, _node(controller, 'target'), 'a').value, 1);

        await _sendCtrl(tester, LogicalKeyboardKey.keyV);
        expect(
          _child(controller, _node(controller, 'target'), 'a_copy').value,
          1,
        );

        await _sendCtrl(tester, LogicalKeyboardKey.keyV);
        expect(
          _child(controller, _node(controller, 'target'), 'a_copy2').value,
          1,
        );
        expect(controller.documentController.undoCount, 3);
      },
    );

    testWidgets('cutting an object property keeps its key for paste', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>[];
      _mockClipboard(clipboard);
      final controller = _controller({
        'a': {'x': 1},
        'target': <String, Object?>{},
      });
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _sendCtrl(tester, LogicalKeyboardKey.keyX);
      expect(clipboard, ['{"x":1}']);
      expect(controller.document.root!.childCount, 1);
      expect(controller.documentController.undoCount, 1);

      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);
      final pasted = _child(controller, _node(controller, 'target'), 'a');
      expect(pasted.isObject, isTrue);
      expect(_child(controller, pasted, 'x').value, 1);
      expect(controller.documentController.undoCount, 2);

      controller.documentController.undo();
      await tester.pumpAndSettle();
      expect(
        controller.document.childrenOf(_node(controller, 'target')),
        isEmpty,
      );
      controller.documentController.undo();
      await tester.pumpAndSettle();
      expect(_node(controller, 'a').isObject, isTrue);
    });

    testWidgets(
      'a cut write that finishes after a reload does not remove reloaded nodes',
      (tester) async {
        _useTallSurface(tester);
        final writes = <String>[];
        final writeGate = Completer<void>();
        final writeStarted = Completer<void>();
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            writes.add(call.arguments['text'] as String);
            writeStarted.complete();
            await writeGate.future;
          }
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        });
        final controller = _controller({
          'a': {'x': 1},
          'b': 2,
        });
        await _pumpTree(tester, controller);

        await _tapRow(tester, _node(controller, 'a'));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
        await writeStarted.future;

        // Replace the document while the clipboard write is still pending.
        controller.documentController.loadValue({
          'a': {'x': 9},
          'b': 2,
        });
        await tester.pumpAndSettle();
        writeGate.complete();
        await tester.pumpAndSettle();

        expect(controller.document.toJson(), {
          'a': {'x': 9},
          'b': 2,
        });
        expect(controller.documentController.undoCount, 0);
        expect(writes, ['{"x":1}']);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'paste rechecks permission after the clipboard read completes',
      (tester) async {
        _useTallSurface(tester);
        final readGate = Completer<void>();
        final readStarted = Completer<void>();
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.getData') {
            readStarted.complete();
            await readGate.future;
            return <String, dynamic>{'text': '{"x":1}'};
          }
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        });
        var allowPaste = true;
        final controller = _controller({'a': 1, 'target': <String, Object?>{}});
        await _pumpTree(
          tester,
          controller,
          canEdit: (node, action) =>
              action != JsonEditAction.paste || allowPaste,
        );

        await _tapRow(
          tester,
          _closing(controller, _node(controller, 'target')),
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
        await readStarted.future;

        allowPaste = false;
        readGate.complete();
        await tester.pumpAndSettle();

        expect(
          controller.document.childrenOf(_node(controller, 'target')),
          isEmpty,
        );
        expect(controller.documentController.undoCount, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('pasting into an array drops memo keys', (tester) async {
      _useTallSurface(tester);
      final clipboard = <String>[];
      _mockClipboard(clipboard);
      final controller = _controller({
        'a': {'x': 1},
        'list': <Object?>[],
      });
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _sendCtrl(tester, LogicalKeyboardKey.keyC);

      await _tapRow(tester, _closing(controller, _node(controller, 'list')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      final inserted = controller.document
          .childrenOf(_node(controller, 'list'))
          .single;
      expect(inserted.key, isNull);
      expect(inserted.arrayIndex, 0);
      expect(inserted.isObject, isTrue);
    });
  });

  group('external clipboard', () {
    testWidgets('JSON text gets a generated key and opens key editing', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>['{"b": 2}'];
      _mockClipboard(clipboard);
      final controller = _controller({'target': <String, Object?>{}});
      await _pumpTree(tester, controller);

      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      final target = _node(controller, 'target');
      final pasted = _child(controller, target, 'key');
      expect(pasted.isObject, isTrue);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'key');
      expect(
        field.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 3),
      );

      await tester.enterText(find.byType(TextField), 'renamed');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(controller.document.childrenOf(target).single.key, 'renamed');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('scalars paste with their type and invalid JSON as a string', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>['42'];
      _mockClipboard(clipboard);
      final controller = _controller({'target': <String, Object?>{}});
      await _pumpTree(tester, controller);

      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);
      expect(_child(controller, _node(controller, 'target'), 'key').value, 42);
      await _closeInlineEditor(tester);

      clipboard
        ..clear()
        ..add('plain text');
      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);
      final pasted = _child(controller, _node(controller, 'target'), 'key2');
      expect(pasted.kind, JsonNodeKind.string);
      expect(pasted.value, 'plain text');
    });

    testWidgets('changing the system clipboard invalidates the memo', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>[];
      _mockClipboard(clipboard);
      final controller = _controller({
        'a': {'x': 1},
        'target': <String, Object?>{},
      });
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _sendCtrl(tester, LogicalKeyboardKey.keyC);
      expect(clipboard, ['{"x":1}']);

      clipboard
        ..clear()
        ..add('42');
      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      final pasted = _child(controller, _node(controller, 'target'), 'key');
      expect(pasted.kind, JsonNodeKind.number);
      expect(pasted.value, 42);
    });

    testWidgets('clipboard read errors fall back to the memo', (tester) async {
      _useTallSurface(tester);
      final clipboard = <String>[];
      _mockClipboard(clipboard, failRead: true);
      final controller = _controller({
        'a': {'x': 1},
        'target': <String, Object?>{},
      });
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _sendCtrl(tester, LogicalKeyboardKey.keyC);

      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      final pasted = _child(controller, _node(controller, 'target'), 'a');
      expect(pasted.isObject, isTrue);
      expect(_child(controller, pasted, 'x').value, 1);
    });

    testWidgets('an empty clipboard with no memo is a clean no-op', (
      tester,
    ) async {
      _useTallSurface(tester);
      _mockClipboard(<String>[]);
      final controller = _controller({'target': <String, Object?>{}});
      await _pumpTree(tester, controller);

      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);
      expect(controller.documentController.undoCount, 0);
      expect(
        controller.document.childrenOf(_node(controller, 'target')),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('multi-node paste', () {
    testWidgets('selected nodes paste in order as one undo step', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>[];
      _mockClipboard(clipboard);
      final controller = _controller({
        'a': 1,
        'b': 2,
        'target': <String, Object?>{},
      });
      await _pumpTree(tester, controller, enableSelection: true);

      final a = _node(controller, 'a');
      final b = _node(controller, 'b');
      await _tapRow(tester, a);
      controller
        ..toggleSelected(a)
        ..toggleSelected(b);
      await tester.pumpAndSettle();
      await _sendCtrl(tester, LogicalKeyboardKey.keyC);
      expect(controller.documentController.undoCount, 0);

      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      final target = _node(controller, 'target');
      expect(controller.document.childrenOf(target).map((node) => node.key), [
        'a',
        'b',
      ]);
      expect(controller.documentController.undoCount, 1);
      controller.documentController.undo();
      await tester.pumpAndSettle();
      expect(
        controller.document.childrenOf(_node(controller, 'target')),
        isEmpty,
      );
    });
  });

  group('paste placement', () {
    testWidgets('primitive and collection rows paste as the next sibling', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>['99'];
      _mockClipboard(clipboard);
      final controller = _controller({
        'primitive': 1,
        'collection': {'x': 1},
      });
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'primitive'));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);
      expect(
        controller.document.childrenOf(controller.document.root!).last.value,
        99,
      );
      await _closeInlineEditor(tester);

      await _tapRow(tester, _node(controller, 'collection'));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);
      final root = controller.document.root!;
      expect(controller.document.childrenOf(root).last.value, 99);
      expect(controller.document.childrenOf(root).length, 4);
      await _closeInlineEditor(tester);
    });

    testWidgets('array elements paste at the following index', (tester) async {
      _useTallSurface(tester);
      final clipboard = <String>['99'];
      _mockClipboard(clipboard);
      final controller = _controller({
        'list': [1, 2],
      });
      await _pumpTree(tester, controller);
      final list = _node(controller, 'list');

      await _tapRow(tester, controller.document.childrenOf(list).first);
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      expect(
        controller.document
            .childrenOf(_node(controller, 'list'))
            .map((node) => node.value),
        [1, 99, 2],
      );
    });

    testWidgets('closing brackets and root collections paste inside', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>['99'];
      _mockClipboard(clipboard);
      final controller = _controller({
        'collection': {'x': 1},
      });
      await _pumpTree(tester, controller);

      await _tapRow(
        tester,
        _closing(controller, _node(controller, 'collection')),
      );
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);
      expect(
        controller.document.childrenOf(_node(controller, 'collection')).length,
        2,
      );
      await _closeInlineEditor(tester);

      final root = controller.document.root!;
      await _tapRow(tester, root);
      controller.setExpanded(root, true);
      await tester.pumpAndSettle();
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);
      expect(
        controller.document.childrenOf(controller.document.root!).length,
        2,
      );
    });

    testWidgets('root primitives ignore paste', (tester) async {
      _useTallSurface(tester);
      final clipboard = <String>['99'];
      _mockClipboard(clipboard);
      final controller = _controller(42);
      await _pumpTree(tester, controller);
      final root = controller.document.root!;

      await _tapRow(tester, root);
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      expect(root.value, 42);
      expect(controller.documentController.undoCount, 0);
    });

    testWidgets('explicit Paste inside appends to a collection', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>['99'];
      _mockClipboard(clipboard);
      final controller = _controller({
        'collection': {'x': 1},
      });
      await _pumpTree(tester, controller);

      await _openMenu(
        tester,
        find.byKey(ValueKey(_node(controller, 'collection').id)),
      );
      await _tapMenu(tester, 'Paste inside');

      final collection = _node(controller, 'collection');
      expect(controller.document.childrenOf(collection).length, 2);
      expect(controller.document.childrenOf(collection).last.value, 99);
    });
  });

  group('clipboard limits', () {
    testWidgets('pasting JSON beyond maxNodes reports instead of pasting a '
        'string', (tester) async {
      _useTallSurface(tester);
      final clipboard = <String>['[1,2,3]'];
      _mockClipboard(clipboard);
      final rejected = <JsonEditResult>[];
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'target': 1},
            readOnly: false,
            maxParseNodes: 3,
            onEditRejected: rejected.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('target :'));
      await tester.pumpAndSettle();
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      expect(rejected, hasLength(1));
      expect(
        rejected.single.validation.code,
        JsonEditErrorCode.maxNodesExceeded,
      );
      expect(
        find.text('The edit would exceed the maximum node count.'),
        findsOneWidget,
      );
      // Nothing was inserted, in particular not the raw text as one string.
      expect(find.textContaining('[1,2,3]'), findsNothing);
    });

    testWidgets('whitespace-only clipboard does not resurrect the memo', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>[];
      _mockClipboard(clipboard);
      final controller = _controller({
        'a': {'x': 1},
        'target': <String, Object?>{},
      });
      await _pumpTree(tester, controller);

      await _tapRow(tester, _node(controller, 'a'));
      await _sendCtrl(tester, LogicalKeyboardKey.keyC);
      expect(clipboard, ['{"x":1}']);

      clipboard.add('   ');
      await _tapRow(tester, _closing(controller, _node(controller, 'target')));
      await _sendCtrl(tester, LogicalKeyboardKey.keyV);

      expect(
        controller.document.childrenOf(_node(controller, 'target')),
        isEmpty,
      );
      expect(controller.documentController.undoCount, 0);
    });
  });

  group('G6 copy success and failure contract', () {
    testWidgets('VIEW-04 reports success once and failure as a notice', (
      tester,
    ) async {
      _useTallSurface(tester);
      final clipboard = <String>[];
      _mockClipboard(clipboard);
      final copied = <String>[];
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 700,
              child: JsonTree.controlled(
                document: document,
                session: session,
                readOnly: true,
                onJsonCopied: copied.add,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final a = _node(session, 'a');
      await _tapRow(tester, a);
      await _sendCtrl(tester, LogicalKeyboardKey.keyC);
      expect(clipboard, ['1']);
      expect(copied, ['1']);
      // A failed write reports a localized notice and never fires the
      // success callback.
      _mockClipboard(clipboard, failWrite: true);
      await _sendCtrl(tester, LogicalKeyboardKey.keyC);
      expect(copied, ['1']);
      expect(find.text(JsonEditorStrings.defaults.copyFailed), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
