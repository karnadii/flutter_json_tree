// ignore_for_file: prefer_const_constructors
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/painters/scrollbar_match_painter.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void _mockClipboard(List<String> writes, {bool shouldThrow = false}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      if (shouldThrow) {
        throw PlatformException(code: 'clipboard_error', message: 'denied');
      }
      writes.add(call.arguments['text'] as String);
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'search bar handles Enter, Shift+Enter, hintStyle and option chips',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'needle': 1, 'match': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              JsonTreeSearchBar(
                session: controller,
                hintStyle: const TextStyle(fontSize: 11),
              ),
              Expanded(
                child: JsonTree.controlled(
                  document: controller.documentController,
                  session: controller,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'needle');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Regex'));
      await tester.pumpAndSettle();
      expect(controller.searchOptions.regex, isTrue);
      await tester.tap(find.byTooltip('Case sensitive'));
      await tester.pumpAndSettle();
      expect(controller.searchOptions.caseSensitive, isTrue);
      await tester.tap(find.byTooltip('Whole word'));
      await tester.pumpAndSettle();
      expect(controller.searchOptions.wholeWord, isTrue);
      await tester.tap(find.byTooltip('Show only matches'));
      await tester.pumpAndSettle();
      expect(controller.filterToMatches, isTrue);
    },
  );

  testWidgets('search bar swaps external controllers and text controllers', (
    tester,
  ) async {
    final firstDocument = JsonDocumentController()..loadValue({'a': 1});
    final first = JsonTreeSession(document: firstDocument);
    final secondDocument = JsonDocumentController()..loadValue({'b': 2});
    final second = JsonTreeSession(document: secondDocument);
    final text = TextEditingController();
    final focus = FocusNode();
    addTearDown(() {
      first.dispose();
      firstDocument.dispose();
      second.dispose();
      secondDocument.dispose();
      text.dispose();
      focus.dispose();
    });
    Widget build(
      JsonTreeSession controller,
      TextEditingController c,
      FocusNode f,
    ) => _wrap(
      JsonTreeSearchBar(session: controller, textController: c, focusNode: f),
    );
    await tester.pumpWidget(build(first, text, focus));
    await tester.pumpAndSettle();
    await tester.pumpWidget(build(second, text, focus));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      build(second, TextEditingController(), FocusNode()),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('custom row, action and context-menu builders are used', (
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
          options: JsonTreeOptions(
            rowBuilder: (context, node, data) => Text('CUSTOM-${node.key}'),
            rowActionsBuilder: (context, node, color) => [
              const Icon(Icons.star, key: Key('custom-action')),
            ],
            contextMenuBuilder: (context, node, data, defaultItems) => [
              JsonTreeContextMenuItem(label: 'Custom menu', onSelected: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('CUSTOM-a'), findsOneWidget);
    await tester.longPress(find.text('CUSTOM-a'));
    await tester.pumpAndSettle();
    expect(find.text('Custom menu'), findsOneWidget);
  });

  testWidgets('context menu builder returning null uses defaults', (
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
          options: JsonTreeOptions(
            contextMenuBuilder: (context, node, data, defaultItems) => null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('a :'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Copy JSON'), findsWidgets);
  });

  testWidgets('context menu builder receives and can extend defaults', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    List<String>? seenLabels;
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          options: JsonTreeOptions(
            contextMenuBuilder: (context, node, data, defaultItems) {
              seenLabels = [for (final item in defaultItems) item.label];
              return [
                if (node.key == 'a')
                  JsonTreeContextMenuItem(
                    label: 'Custom first',
                    onSelected: () {},
                  ),
                ...defaultItems,
              ];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('a :'));
    await tester.pumpAndSettle();
    // The builder saw the built-in items and its own entry was added.
    expect(seenLabels, contains('Copy Value'));
    expect(find.text('Custom first'), findsOneWidget);
    expect(find.text('Copy Value'), findsOneWidget);
  });

  testWidgets('shortcuts: context menu key, shift+space, copy and Ctrl+F', (
    tester,
  ) async {
    final writes = <String>[];
    final values = <String>[];
    final paths = <String>[];
    _mockClipboard(writes);
    // 'a' is a collection so the default context menu offers Copy JSON.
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
          showSearchBar: true,
          initiallySearchVisible: true,
          onJsonCopied: values.add,
          onPathCopied: paths.add,
          options: JsonTreeOptions(enableSelection: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();

    // Shift+Space selects the focused row (and nothing else, no anchor yet).
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pumpAndSettle();
    expect(controller.selectedNodes, [controller.document.nodes[1]]);

    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(find.text('Copy JSON'), findsOneWidget);
    expect(find.text('Copy JSON Path'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    final expected = controller.encodeSelection();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    expect(writes, [expected]);
    expect(values, [expected]);
    expect(paths, isEmpty);

    // With showSearchBar: true, Ctrl+F hides then re-shows and focuses.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    expect(find.byType(JsonTreeSearchBar), findsNothing);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    expect(find.byType(JsonTreeSearchBar), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame-1 synchronous and isolate states avoid empty flash', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(JsonTree(data: const {'firstFrame': 1})));
    expect(find.textContaining('firstFrame'), findsOneWidget);
    expect(find.text('No JSON data'), findsNothing);

    await tester.pumpWidget(
      _wrap(JsonTree(data: {'a': 1}, parseInIsolate: true)),
    );
    expect(find.text('Loading JSON…'), findsOneWidget);
    expect(find.text('No JSON data'), findsNothing);
    await tester.pump(const Duration(seconds: 1));

    StackTrace? capturedStack;
    await tester.pumpWidget(
      _wrap(
        JsonTree.source(
          source: '{bad json',
          errorBuilder: (_, error, stackTrace) {
            capturedStack = stackTrace;
            return Text('ERR: $error');
          },
        ),
      ),
    );
    expect(find.textContaining('ERR:'), findsOneWidget);
    expect(capturedStack, isNotNull);
  });

  testWidgets('clipboard failure does not fire copy callbacks', (tester) async {
    final writes = <String>[];
    final jsonCopies = <String>[];
    final pathCopies = <String>[];
    _mockClipboard(writes, shouldThrow: true);

    await tester.pumpWidget(
      _wrap(
        JsonTree(
          data: const {'alpha': 'beta'},
          onJsonCopied: jsonCopies.add,
          onPathCopied: pathCopies.add,
        ),
      ),
    );
    await tester.tap(find.textContaining('alpha'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Copy Value').last);
    await tester.pump();
    await tester.tap(find.byTooltip('Copy JSON Path').last);
    await tester.pump();

    expect(writes, isEmpty);
    expect(jsonCopies, isEmpty);
    expect(pathCopies, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('standalone JsonTreeStatusBar works with only controller', (
    tester,
  ) async {
    final writes = <String>[];
    _mockClipboard(writes);
    final document = JsonDocumentController()
      ..loadValue({
        'a': {'b': 1},
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    final leaf = controller.document.nodes.firstWhere((n) => n.key == 'b');

    await tester.pumpWidget(
      _wrap(JsonTreeStatusBar(session: controller, node: leaf)),
    );
    await tester.pumpAndSettle();

    expect(find.text('a'), findsOneWidget);
    expect(find.text('b'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy JSON Path'));
    await tester.pump(const Duration(seconds: 1));
    expect(writes, [r"$['a']['b']"]);
  });

  testWidgets('changing controller and data updates the tree', (tester) async {
    final firstDocument = JsonDocumentController()..loadValue({'a': 1});
    final first = JsonTreeSession(document: firstDocument);
    final secondDocument = JsonDocumentController()..loadValue({'b': 2});
    final second = JsonTreeSession(document: secondDocument);
    addTearDown(() {
      first.dispose();
      firstDocument.dispose();
      second.dispose();
      secondDocument.dispose();
    });
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(document: first.documentController, session: first),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('a :'), findsOneWidget);
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: second.documentController,
          session: second,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('b :'), findsOneWidget);
  });

  testWidgets('reveal from JSONPath scrolls and focuses', (tester) async {
    final document = JsonDocumentController()
      ..loadValue(List<int>.generate(100, (index) => index));
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          height: 300,
          child: JsonTree.controlled(
            document: controller.documentController,
            session: controller,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scrollController = tester
        .widget<ListView>(find.byType(ListView).first)
        .controller!;
    expect(scrollController.offset, 0);

    // The list is already fully expanded; revealing a distant row must still
    // move the scroll position and focus that row.
    expect(controller.areAllExpanded, isTrue);
    expect(controller.revealJsonPath(r'$[90]'), isTrue);
    await tester.pumpAndSettle();

    expect(scrollController.offset, greaterThan(0));
    final rowFinder = find.byWidgetPredicate(
      (widget) => widget is JsonTreeRow && widget.node.arrayIndex == 90,
    );
    expect(rowFinder, findsOneWidget);
    expect(tester.widget<JsonTreeRow>(rowFinder).focusNode!.hasFocus, isTrue);
    final rect = tester.getRect(rowFinder);
    final viewportHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(rect.top, lessThan(viewportHeight));
    expect(rect.bottom, greaterThan(0));
  });

  testWidgets('style resolution and showBrackets toggle', (tester) async {
    final document = JsonDocumentController()
      ..loadValue({
        'a': [1],
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    var notifications = 0;
    var expansions = 0;
    controller.addListener(() => notifications++);
    controller.expansionListenable.addListener(() => expansions++);
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('}'), findsWidgets);
    final withBrackets = controller.visibleNodes.length;
    final notificationsBefore = notifications;
    final expansionsBefore = expansions;

    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          style: const JsonEditorStyle(),
          options: JsonTreeOptions(format: JsonTreeFormat(showBrackets: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.visibleNodes.length, lessThan(withBrackets));
    expect(find.text('}'), findsNothing);
    expect(notifications, greaterThan(notificationsBefore));
    expect(expansions, greaterThan(expansionsBefore));

    // Restoring the style (not a direct controller mutation, which the style
    // would overwrite on the next resolve) brings the closing row back.
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('}'), findsWidgets);
  });

  test('dense match clusters paint a filled band', () {
    final painter = ScrollbarMatchPainter(
      matchIndices: List<int>.generate(500, (index) => index),
      totalNodes: 500,
      markerColor: const Color(0xFF0000FF),
    );
    final canvas = TestRecordingCanvas();
    painter.paint(canvas, const Size(12, 100));

    final rects = canvas.invocations
        .where((invocation) => invocation.invocation.memberName == #drawRect)
        .map((invocation) => invocation.invocation.positionalArguments.first)
        .cast<Rect>()
        .toList();
    expect(rects, isNotEmpty);
    expect(rects.single.width, 12);
    expect(rects.single.height, greaterThan(80));
  });

  testWidgets('context menu chrome resolves to palette foreground', (
    tester,
  ) async {
    const foreground = Color(0xFF123456);
    final style = JsonEditorStyle(
      palette: JsonEditorPalette.defaults.copyWith(
        foreground: () => foreground,
        bracket: const Color(0xFFFF0000),
      ),
    );
    await tester.pumpWidget(_wrap(JsonTree(data: {'a': 1}, style: style)));
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('a :'));
    await tester.pumpAndSettle();

    final entries = find.byWidgetPredicate(
      (widget) => widget is MenuItemButton || widget is SubmenuButton,
    );
    expect(entries, findsWidgets);
    for (final element in entries.evaluate()) {
      final widget = element.widget;
      final buttonStyle = switch (widget) {
        MenuItemButton(:final style) => style,
        SubmenuButton(:final style) => style,
        _ => null,
      };
      expect(
        buttonStyle?.foregroundColor?.resolve(<WidgetState>{}),
        foreground,
      );
      expect(buttonStyle?.iconColor?.resolve(<WidgetState>{}), foreground);
    }
  });

  group('additional behavioral branches', () {
    testWidgets('valid URL values invoke onLinkTap', (tester) async {
      final tapped = <String>[];
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'url': 'https://example.com'},
            options: JsonTreeOptions(onLinkTap: tapped.add),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('https://example.com').first);
      await tester.pumpAndSettle();
      expect(tapped, ['https://example.com']);
    });

    testWidgets('Enter and Space toggle a focused collection', (tester) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'b': 1},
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
          ),
        ),
      );
      await tester.pumpAndSettle();
      final a = controller.document.nodes.firstWhere((node) => node.key == 'a');
      final finder = find.textContaining('a :').first;

      await tester.tap(finder);
      await tester.pumpAndSettle();
      expect(controller.isExpanded(a), isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(controller.isExpanded(a), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(controller.isExpanded(a), isFalse);
    });

    testWidgets('custom expanded and collapsed icons are rendered', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'b': 1},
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
            style: const JsonEditorStyle(
              icons: JsonEditorIcons(
                expanded: Icons.add,
                collapsed: Icons.remove,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.add), findsWidgets);
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.remove), findsWidgets);
    });

    testWidgets('isolate parse errors surface the error state', (tester) async {
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {
              'a': {'b': 1},
            },
            maxParseDepth: 1,
            parseInIsolate: true,
          ),
        ),
      );
      final errorFinder = find.textContaining('Unable to display JSON');
      await tester.pump();
      // The parse runs on a real isolate, so yield to the event loop in small
      // steps and poll until the error state appears (bounded at ~2 s).
      var elapsedMs = 0;
      while (errorFinder.evaluate().isEmpty && elapsedMs < 2000) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        elapsedMs += 20;
      }
      await tester.pumpAndSettle();
      expect(errorFinder, findsOneWidget);
    });
  });
}
