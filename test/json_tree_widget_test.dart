// ignore_for_file: prefer_const_constructors, unnecessary_underscores
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/painters/indent_guide_painter.dart';
import 'package:flutter_json_tree/src/painters/scrollbar_match_painter.dart';
import 'package:flutter_json_tree/src/widgets/row_actions.dart';
import 'package:flutter_json_tree/src/widgets/row_text_builder.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void _mockClipboard(List<String> writes) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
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

  testWidgets('renders rows and toggles collections on tap', (tester) async {
    await tester.pumpWidget(
      _wrap(
        JsonTree(
          data: {
            'a': 1,
            'b': [true],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('a :'), findsOneWidget);
    expect(find.textContaining('b :'), findsOneWidget);

    await tester.tap(find.textContaining('b :'));
    await tester.pumpAndSettle();
    expect(find.textContaining('true'), findsNothing);
    await tester.tap(find.textContaining('b :'));
    await tester.pumpAndSettle();
    expect(find.textContaining('true'), findsOneWidget);
  });

  testWidgets('controlled constructor uses external data immediately', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'ready': 42});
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
    await tester.pump();
    expect(find.textContaining('ready'), findsOneWidget);
    expect(find.textContaining('42'), findsOneWidget);
  });

  testWidgets('external listener is not notified during build', (tester) async {
    final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) =>
                  Text('nodes:${controller.visibleNodes.length}'),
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
    expect(tester.takeException(), isNull);
    expect(find.text('nodes:4'), findsOneWidget);
  });

  testWidgets('custom loading, error, empty and search/footer slots', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        JsonTree(
          key: const ValueKey('custom-loading'),
          data: {'a': 1},
          parseInIsolate: true,
          loadingBuilder: (_) => const Text('CUSTOM-LOADING'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('CUSTOM-LOADING'), findsOneWidget);
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      _wrap(
        JsonTree(
          key: const ValueKey('custom-empty'),
          data: null,
          emptyBuilder: (_) => const Text('CUSTOM-EMPTY'),
          showSearchBar: true,
          initiallySearchVisible: true,
          searchBarBuilder: (_, _, _) => const Text('CUSTOM-SEARCH'),
          statusBarBuilder: (_, _, _) => const Text('CUSTOM-FOOTER'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('CUSTOM-SEARCH'), findsOneWidget);
    expect(find.text('CUSTOM-FOOTER'), findsOneWidget);
    expect(find.text('CUSTOM-EMPTY'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        JsonTree.source(
          key: const ValueKey('custom-error'),
          source: 'not json',
          errorBuilder: (_, _, _) => const Text('CUSTOM-ERROR'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('CUSTOM-ERROR'), findsOneWidget);
  });

  testWidgets('built-in search bar filters with a live result count', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue({'needle': 1, 'haystack': 2});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            JsonTreeSearchBar(session: controller),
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
    expect(controller.hasSearchQuery, isTrue);
    expect(controller.searchMatchCount, 1);
    expect(find.text('1 of 1'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.hasSearchQuery, isFalse);
  });

  testWidgets('custom search bar builder replaces the default bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        JsonTree(
          data: {'a': 1},
          showSearchBar: true,
          initiallySearchVisible: true,
          searchBarBuilder: (_, _, _) => const Text('SEARCH'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('SEARCH'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('selection checkbox toggles selection', (tester) async {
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
          style: const JsonEditorStyle(
            selectionIndicator: JsonEditorSelectionIndicator.checkbox,
          ),
          options: JsonTreeOptions(enableSelection: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select').first);
    await tester.pumpAndSettle();
    expect(controller.hasSelection, isTrue);
    expect(find.byTooltip('Deselect'), findsWidgets);
  });

  testWidgets('arrow keys expand and navigate, PageUp/Down do not throw', (
    tester,
  ) async {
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
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(controller.isExpanded(controller.document.nodes[1]), isTrue);
    for (final key in [
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.pageDown,
      LogicalKeyboardKey.pageUp,
      LogicalKeyboardKey.home,
      LogicalKeyboardKey.end,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ctrl+A selects all, Ctrl+Shift+C copies', (tester) async {
    final writes = <String>[];
    final values = <String>[];
    final paths = <String>[];
    _mockClipboard(writes);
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
          onJsonCopied: values.add,
          onPathCopied: paths.add,
          options: JsonTreeOptions(enableSelection: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();

    for (final node in controller.allNodes) {
      expect(controller.isSelected(node), !node.isClosingBracket);
    }
    expect(controller.selectionCount, 1);
    expect(controller.selectedNodes, [controller.document.root]);
    expect(
      controller.selectedNodes.any((node) => node.isClosingBracket),
      isFalse,
    );
    final expected = controller.encodeSelection();
    expect(expected, '{"a":1,"b":2}');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();

    expect(writes, hasLength(1));
    expect(writes.single, expected);
    expect(values, [expected]);
    expect(paths, isEmpty);
  });

  testWidgets('F3 navigates matches, Escape clears search', (tester) async {
    final document = JsonDocumentController()
      ..loadValue({'needle': 1, 'other': 'needle'});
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
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.search('needle');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('needle :').first);
    await tester.pumpAndSettle();
    final before = controller.currentSearchMatchIndex;
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    await tester.pumpAndSettle();
    expect(controller.currentSearchMatchIndex, isNot(before));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.hasSearchQuery, isFalse);
  });

  testWidgets('context menu opens on long press', (tester) async {
    await tester.pumpWidget(_wrap(JsonTree(data: {'a': 1})));
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('a :'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Copy JSON'), findsWidgets);
  });

  testWidgets('semantics expose expanded state and custom actions', (
    tester,
  ) async {
    const strings = JsonEditorStrings(
      depth: 'profundidad',
      object: 'objeto',
      expanded: 'expandido',
      collapsed: 'colapsado',
      property: 'propiedad',
      properties: 'propiedades',
      copyJson: 'copiar JSON',
      copyValue: 'copiar valor',
      copyPath: 'copiar ruta',
      select: 'seleccionar',
      deselect: 'deseleccionar',
      openMenu: 'abrir menú',
    );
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
          strings: strings,
          options: JsonTreeOptions(enableSelection: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    List<String> actionLabels(SemanticsData data) =>
        (data.customSemanticsActionIds ?? const <int>[])
            .map((id) => CustomSemanticsAction.getAction(id)?.label ?? '')
            .toList();

    final aFinder = find.textContaining('a :').first;
    final expandedData = tester.getSemantics(aFinder).getSemanticsData();
    expect(expandedData.label, contains('a'));
    expect(expandedData.label, contains('1'));
    expect(expandedData.flagsCollection.isExpanded.toBoolOrNull(), isTrue);
    expect(
      actionLabels(expandedData),
      containsAll(['copiar JSON', 'copiar ruta', 'seleccionar', 'abrir menú']),
    );

    final primitiveData = tester
        .getSemantics(find.textContaining('b :').first)
        .getSemanticsData();
    expect(primitiveData.label, contains('b'));
    expect(primitiveData.label, contains('1'));
    expect(actionLabels(primitiveData), contains('copiar valor'));

    await tester.tap(aFinder);
    await tester.pumpAndSettle();
    expect(
      tester
          .getSemantics(aFinder)
          .getSemanticsData()
          .flagsCollection
          .isExpanded
          .toBoolOrNull(),
      isFalse,
    );
    await tester.tap(aFinder);
    await tester.pumpAndSettle();

    controller.setSelected(controller.document.nodes[1], true);
    await tester.pumpAndSettle();
    final selectedData = tester.getSemantics(aFinder).getSemanticsData();
    expect(selectedData.flagsCollection.isSelected.toBoolOrNull(), isTrue);
    expect(actionLabels(selectedData), contains('deseleccionar'));
  });

  testWidgets('footer renders breadcrumbs for focused row', (tester) async {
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
    await tester.tap(find.textContaining('b :'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.link_rounded), findsWidgets);
  });

  testWidgets('RTL and 200% text scaling render without exceptions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: JsonTree(
                data: {
                  'a': [1, 2, 3],
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('strict controller ownership', () {
    testWidgets('owned tree loads data and reloads when data changes', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(JsonTree(data: {'a': 1})));
      await tester.pumpAndSettle();
      expect(find.textContaining('a :'), findsOneWidget);

      await tester.pumpWidget(_wrap(JsonTree(data: {'b': 2})));
      await tester.pumpAndSettle();
      expect(find.textContaining('a :'), findsNothing);
      expect(find.textContaining('b :'), findsOneWidget);
    });

    testWidgets('swapping controlled controllers disposes neither', (
      tester,
    ) async {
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
          JsonTree.controlled(
            document: first.documentController,
            session: first,
          ),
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
      expect(find.textContaining('a :'), findsNothing);
      expect(find.textContaining('b :'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      firstDocument.loadValue({'c': 3});
      secondDocument.loadValue({'d': 4});
      expect(first.allNodes, isNotEmpty);
      expect(second.allNodes, isNotEmpty);
    });

    testWidgets('owned <-> controlled swaps use the right controller', (
      tester,
    ) async {
      final externalDocument = JsonDocumentController()
        ..loadValue({'external': 1});
      final external = JsonTreeSession(document: externalDocument);
      addTearDown(() {
        external.dispose();
        externalDocument.dispose();
      });
      await tester.pumpWidget(_wrap(JsonTree(data: {'owned': 1})));
      await tester.pumpAndSettle();
      expect(find.textContaining('owned :'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: external.documentController,
            session: external,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('external :'), findsOneWidget);

      await tester.pumpWidget(_wrap(JsonTree(data: {'owned again': 2})));
      await tester.pumpAndSettle();
      expect(find.textContaining('owned again :'), findsOneWidget);
      expect(find.textContaining('external :'), findsNothing);
    });
  });

  group('focus management', () {
    testWidgets('mounting does not take focus from a sibling text field', (
      tester,
    ) async {
      final fieldFocus = FocusNode();
      addTearDown(fieldFocus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TextField(autofocus: true, focusNode: fieldFocus),
                const Expanded(child: JsonTree(data: {'a': 1})),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(fieldFocus.hasFocus, isTrue);
      expect(FocusManager.instance.primaryFocus, same(fieldFocus));
    });

    testWidgets('Ctrl+F toggles search bar visibility and focuses input', (
      tester,
    ) async {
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
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeSearchBar), findsNothing);

      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'JsonTreeRow 1');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      expect(find.byType(JsonTreeSearchBar), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode?.hasFocus, isTrue);
      await tester.enterText(find.byType(TextField), 'a');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(field.focusNode?.hasFocus, isTrue);
      expect(controller.hasSearchQuery, isTrue);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      expect(find.byType(JsonTreeSearchBar), findsNothing);
      expect(controller.hasSearchQuery, isFalse);
    });

    testWidgets('exactly one row stays tab-reachable', (tester) async {
      await tester.pumpWidget(_wrap(JsonTree(data: {'a': 1, 'b': 2})));
      await tester.pumpAndSettle();
      final focusable = find.byWidgetPredicate(
        (widget) =>
            widget is Focus &&
            widget.canRequestFocus &&
            (widget.focusNode?.debugLabel ?? '').startsWith('JsonTreeRow'),
      );
      expect(focusable, findsOneWidget);
    });
  });

  group('reveal and focus-node lifecycle', () {
    testWidgets('repeated reveal on an already expanded tree moves focus', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'items': [
            for (var i = 0; i < 150; i++) {'name': 'item$i'},
          ],
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 300,
              child: JsonTree.controlled(
                document: controller.documentController,
                session: controller,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      ListView list() => tester.widget<ListView>(find.byType(ListView));
      final last = controller.queryFirstJsonPath(r"$['items'][140]['name']")!;
      final first = controller.queryFirstJsonPath(r"$['items'][5]['name']")!;

      controller.revealNode(last);
      await tester.pumpAndSettle();
      expect(list().controller!.offset, greaterThan(0));
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        contains('JsonTreeRow'),
      );

      controller.revealNode(first);
      await tester.pumpAndSettle();
      final back = list().controller!.offset;
      expect(back, lessThan(1000));

      // Same node a second time must still fire the reveal channel.
      controller.revealNode(last);
      await tester.pumpAndSettle();
      expect(list().controller!.offset, greaterThan(back));
      expect(tester.takeException(), isNull);
    });

    testWidgets('collapsing the active row keeps a focusable row', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'b': 1},
          'c': 2,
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
      await tester.tap(find.textContaining('b :'));
      await tester.pumpAndSettle();
      controller.collapseAll();
      await tester.pumpAndSettle();

      final focusable = find.byWidgetPredicate(
        (widget) =>
            widget is Focus &&
            widget.canRequestFocus &&
            (widget.focusNode?.debugLabel ?? '').startsWith('JsonTreeRow'),
      );
      expect(focusable, findsOneWidget);
      final node = tester.widget<Focus>(focusable).focusNode!;
      node.requestFocus();
      await tester.pumpAndSettle();
      expect(node.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('viewport overlays', () {
    testWidgets('scrollbar is bound to the list and markers stay on screen', (
      tester,
    ) async {
      Object deep = 0;
      for (var i = 0; i < 30; i++) {
        deep = {'level$i': deep};
      }
      final document = JsonDocumentController()..loadValue(deep);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 300,
              child: JsonTree.controlled(
                document: controller.documentController,
                session: controller,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollbar = tester.widget<Scrollbar>(find.byType(Scrollbar));
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(scrollbar.controller, same(list.controller));

      controller.search('level');
      await tester.pumpAndSettle();
      final markers = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is ScrollbarMatchPainter,
      );
      expect(markers, findsOneWidget);
      final markerRect = tester.getRect(markers);
      expect(markerRect.right, lessThanOrEqualTo(300 - 12 + 0.5));
      expect(markerRect.width, lessThanOrEqualTo(12));

      await tester.timedDragFrom(
        const Offset(150, 150),
        const Offset(0, -40),
        const Duration(milliseconds: 100),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('row height grows with the text scaler', (tester) async {
      Widget build(double scale) => MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const JsonTree(data: {'a': 1}),
          ),
        ),
      );

      await tester.pumpWidget(build(1));
      await tester.pumpAndSettle();
      final before = tester.widget<ListView>(find.byType(ListView)).itemExtent!;

      await tester.pumpWidget(build(2));
      await tester.pumpAndSettle();
      final after = tester.widget<ListView>(find.byType(ListView)).itemExtent!;
      expect(after, greaterThan(before));
    });
  });

  testWidgets('copy announcement uses the ambient text direction', (
    tester,
  ) async {
    _mockClipboard(<String>[]);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final events = <Map<String, dynamic>>[];
    messenger.setMockMessageHandler(SystemChannels.accessibility.name, (
      message,
    ) async {
      final decoded = SystemChannels.accessibility.codec.decodeMessage(message);
      events.add((decoded as Map).cast<String, dynamic>());
      return null;
    });
    addTearDown(() {
      messenger.setMockMessageHandler(SystemChannels.accessibility.name, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(supportsAnnounce: true),
              child: const JsonTree(data: {'a': 1}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();

    expect(
      events.any(
        (event) =>
            event['type'] == 'announce' &&
            (event['data'] as Map)['textDirection'] == TextDirection.rtl.index,
      ),
      isTrue,
      reason: 'events: $events',
    );
  });

  group('scrollbar interaction', () {
    testWidgets(
      'dragging the scrollbar thumb scrolls by a track-scaled amount',
      (tester) async {
        final document = JsonDocumentController()
          ..loadValue({for (var i = 0; i < 200; i++) 'key$i': i});
        final controller = JsonTreeSession(document: document);
        addTearDown(() {
          controller.dispose();
          document.dispose();
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              platform: TargetPlatform.linux,
              scrollbarTheme: const ScrollbarThemeData(
                thumbVisibility: WidgetStatePropertyAll<bool?>(true),
              ),
            ),
            home: Scaffold(
              body: SizedBox(
                width: 300,
                height: 300,
                child: JsonTree.controlled(
                  document: controller.documentController,
                  session: controller,
                  // Keep the original full-height track geometry this
                  // scrollbar-scaling test measures.
                  showToolbar: false,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final listController = tester
            .widget<ListView>(find.byType(ListView))
            .controller!;
        listController.jumpTo(2000);
        await tester.pumpAndSettle();
        final before = listController.offset;
        expect(before, greaterThan(0));

        final bar = tester.getRect(find.byType(Scrollbar).first);
        final paint = find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.foregroundPainter is ScrollbarPainter,
        );
        final painter =
            tester.widget<CustomPaint>(paint.first).foregroundPainter!
                as ScrollbarPainter;

        Offset? thumb;
        for (var y = bar.top + 2; y < bar.bottom - 2; y += 2) {
          final point = Offset(bar.right - 4, y);
          if (painter.hitTestOnlyThumbInteractive(
            point,
            PointerDeviceKind.mouse,
          )) {
            thumb = point;
            break;
          }
        }
        expect(thumb, isNotNull);
        expect(
          painter.hitTestOnlyThumbInteractive(thumb!, PointerDeviceKind.mouse),
          isTrue,
        );

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: thumb);
        await gesture.moveTo(thumb);
        await tester.pumpAndSettle();
        await gesture.down(thumb);
        await gesture.moveBy(const Offset(0, -120));
        await tester.pumpAndSettle();
        await gesture.up();
        await tester.pumpAndSettle();

        // A track-scaled drag moves far more than the 120px pointer delta; a
        // content drag would only move ~120px.
        expect((listController.offset - before).abs(), greaterThan(500));
      },
    );
  });

  group('controller swap invalidates owned loads', () {
    testWidgets('owned parse error is cleared when swapping to controlled', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(JsonTree.source(source: '{bad json')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Unable to display JSON'), findsOneWidget);

      final externalDocument = JsonDocumentController()
        ..loadValue({'ready': 7});
      final external = JsonTreeSession(document: externalDocument);
      addTearDown(() {
        external.dispose();
        externalDocument.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: external.documentController,
            session: external,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Unable to display JSON'), findsNothing);
      expect(find.textContaining('ready :'), findsOneWidget);
      expect(external.visibleNodes, isNotEmpty);
    });

    testWidgets('abandoned isolate load cannot overwrite the new controller', (
      tester,
    ) async {
      // A type that parseJson rejects makes the isolate load fail after the
      // swap, exercising the stale-write guards on the error path.
      const data = Duration(seconds: 1);
      await tester.pumpWidget(
        _wrap(JsonTree(data: data, parseInIsolate: true)),
      );
      await tester.pump();

      final externalDocument = JsonDocumentController()..loadValue({'kept': 1});
      final external = JsonTreeSession(document: externalDocument);
      addTearDown(() {
        external.dispose();
        externalDocument.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: external.documentController,
            session: external,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.textContaining('kept :'), findsOneWidget);
      expect(external.allNodes, isNotEmpty);
      expect(tester.takeException(), isNull);

      // Let the abandoned isolate finish; its result must never land in the
      // controller that replaced the owned one.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      expect(external.allNodes, isNotEmpty);
      expect(find.textContaining('kept :'), findsOneWidget);
      expect(find.textContaining('Unable to display JSON'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('controller swap state', () {
    testWidgets('unrelated notifications after a swap do not drop focus', (
      tester,
    ) async {
      final firstDocument = JsonDocumentController()
        ..loadValue({'a': 1, 'b': 2});
      final first = JsonTreeSession(document: firstDocument);
      final secondDocument = JsonDocumentController()
        ..loadValue({'x': 1, 'y': 2});
      final second = JsonTreeSession(document: secondDocument);
      addTearDown(() {
        first.dispose();
        firstDocument.dispose();
        second.dispose();
        secondDocument.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: first.documentController,
            session: first,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('b :'));
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        contains('JsonTreeRow'),
      );

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: second.documentController,
            session: second,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('y :'));
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus;
      expect(focused?.debugLabel, contains('JsonTreeRow'));

      second.showBrackets = false;
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));
    });

    testWidgets('localized strings follow a controller swap', (tester) async {
      const spanish = JsonEditorStrings(
        property: 'propiedad',
        properties: 'propiedades',
      );
      final firstDocument = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1, 'y': 2},
        });
      final first = JsonTreeSession(document: firstDocument);
      final secondDocument = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1, 'y': 2},
        });
      final second = JsonTreeSession(document: secondDocument);
      addTearDown(() {
        first.dispose();
        firstDocument.dispose();
        second.dispose();
        secondDocument.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: first.documentController,
            session: first,
            strings: spanish,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: second.documentController,
            session: second,
            strings: spanish,
          ),
        ),
      );
      await tester.pumpAndSettle();

      second.collapseAll();
      second.search('propiedades');
      await tester.pumpAndSettle();
      expect(second.visibleMatchCount, greaterThan(0));
    });

    testWidgets('deferred strings sync avoids build-phase notifications', (
      tester,
    ) async {
      final firstDocument = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1, 'y': 2},
        });
      final first = JsonTreeSession(document: firstDocument);
      first.search('x');
      final secondDocument = JsonDocumentController()
        ..loadValue({
          'b': {'x': 1, 'y': 2},
        });
      final second = JsonTreeSession(document: secondDocument);
      second.search('x');
      addTearDown(() {
        first.dispose();
        firstDocument.dispose();
        second.dispose();
        secondDocument.dispose();
      });

      Widget build(JsonTreeSession controller, JsonEditorStrings strings) =>
          _wrap(
            AnimatedBuilder(
              animation: controller,
              builder: (context, _) => JsonTree.controlled(
                document: controller.documentController,
                session: controller,
                strings: strings,
              ),
            ),
          );

      await tester.pumpWidget(build(first, const JsonEditorStrings()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Swap to a different controller that is already filtered.
      await tester.pumpWidget(build(second, const JsonEditorStrings()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Strings-only change while the same controller is filtered.
      await tester.pumpWidget(
        build(second, const JsonEditorStrings(properties: 'propiedades')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('strings-only change while searching keeps localized matches', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1, 'y': 2},
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      Widget build(JsonEditorStrings strings) => _wrap(
        AnimatedBuilder(
          animation: controller,
          builder: (context, _) => JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            strings: strings,
          ),
        ),
      );

      await tester.pumpWidget(build(const JsonEditorStrings()));
      await tester.pumpAndSettle();
      controller.collapseAll();
      controller.search('properties');
      await tester.pumpAndSettle();
      expect(controller.searchMatchCount, greaterThan(0));

      await tester.pumpWidget(
        build(
          const JsonEditorStrings(
            property: 'propiedad',
            properties: 'propiedades',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      controller.search('propiedades');
      await tester.pumpAndSettle();
      expect(controller.searchMatchCount, greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  });

  group('clipboard and copy callbacks', () {
    testWidgets('row copy-path writes the path and calls only onPathCopied', (
      tester,
    ) async {
      final writes = <String>[];
      final values = <String>[];
      final paths = <String>[];
      _mockClipboard(writes);
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'a': 1},
            onJsonCopied: values.add,
            onPathCopied: paths.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copy JSON Path').first);
      await tester.pumpAndSettle();

      expect(writes, [r'$.a']);
      expect(paths, [r'$.a']);
      expect(values, isEmpty);
    });

    testWidgets('row copy-value calls only onJsonCopied', (tester) async {
      final writes = <String>[];
      final values = <String>[];
      final paths = <String>[];
      _mockClipboard(writes);
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {'a': 1},
            onJsonCopied: values.add,
            onPathCopied: paths.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copy Value'));
      await tester.pumpAndSettle();

      expect(writes, ['1']);
      expect(values, ['1']);
      expect(paths, isEmpty);
    });

    testWidgets('footer copy writes the path and calls onPathCopied', (
      tester,
    ) async {
      final writes = <String>[];
      final values = <String>[];
      final paths = <String>[];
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
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            onJsonCopied: values.add,
            onPathCopied: paths.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('b :'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.link_rounded).last);
      await tester.pumpAndSettle();
      // The footer flashes a checkmark immediately, before the reset.
      expect(
        find.descendant(
          of: find.byType(JsonTreeStatusBar),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsWidgets,
      );
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(JsonTreeStatusBar),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsNothing,
      );

      expect(writes, [r'$.a.b']);
      expect(paths, [r'$.a.b']);
      expect(values, isEmpty);
    });
  });

  group('closing brackets, circular refs and menus', () {
    testWidgets('closing-bracket footer breadcrumb has no trailing dollar', (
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
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('}').first);
      await tester.pumpAndSettle();

      expect(find.text(r'$'), findsOneWidget);
      expect(find.textContaining('a'), findsWidgets);
    });

    testWidgets('circular node copy writes the JSON sentinel', (tester) async {
      final writes = <String>[];
      _mockClipboard(writes);
      final map = <String, Object?>{};
      map['self'] = map;
      final document = JsonDocumentController()..loadValue(map);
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
      await tester.tap(find.textContaining('[Circular Reference]'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copy Value'));
      await tester.pumpAndSettle();

      expect(writes, isNotEmpty);
      expect(writes.single, contains('[Circular Reference]'));
    });

    testWidgets('closing-bracket menu has no Copy Value and nested menus '
        'offer Expand path', (tester) async {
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

      await tester.longPress(find.text('}').first);
      await tester.pumpAndSettle();
      Finder menuText(String text) => find.descendant(
        of: find.byType(MenuAnchor),
        matching: find.text(text),
      );
      expect(menuText('Copy Value'), findsNothing);
      expect(menuText('Copy JSON'), findsNothing);
      expect(menuText('Copy JSON Path'), findsWidgets);

      await tester.tap(menuText('Copy JSON Path').first);
      await tester.pumpAndSettle();

      await tester.longPress(find.textContaining('b :'));
      await tester.pumpAndSettle();
      expect(find.text('Expand path to node'), findsOneWidget);
    });
  });

  group('selection modifiers', () {
    testWidgets('Shift+ArrowDown extends the selection range', (tester) async {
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
            options: JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();

      final keys = controller.selectedNodes
          .where((node) => node.key != null)
          .map((node) => node.key)
          .toList();
      expect(keys, containsAll(['a', 'b']));
    });

    testWidgets('Ctrl+click selects without collapsing a collection', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1},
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
            options: JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final collection = controller.document.nodes[1];
      expect(controller.isExpanded(collection), isTrue);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.tap(find.textContaining('a :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      expect(controller.isSelected(collection), isTrue);
      expect(controller.isExpanded(collection), isTrue);
    });

    testWidgets('Shift+click selects a range', (tester) async {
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
            options: JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.tap(find.textContaining('a :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.tap(find.textContaining('c :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();

      final keys = controller.selectedNodes
          .where((node) => node.key != null)
          .map((node) => node.key)
          .toList();
      expect(keys, containsAll(['a', 'c']));
    });

    testWidgets('Shift+End selects the last data row, not the closing row', (
      tester,
    ) async {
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
            options: JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();

      expect(controller.selectedNodes.any((n) => n.isClosingBracket), isFalse);
      expect(
        controller.selectedNodes.map((n) => n.key).toList(),
        containsAll(['a', 'b']),
      );
    });

    testWidgets('Shift+PageDown/PageUp clamp overshooting page targets', (
      tester,
    ) async {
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
            options: JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.any((n) => n.isClosingBracket), isFalse);
      expect(
        controller.selectedNodes.map((n) => n.key).toList(),
        containsAll(['a', 'b']),
      );

      controller.clearSelection();
      await tester.tap(find.textContaining('b :'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.any((n) => n.isClosingBracket), isFalse);
      expect(controller.selectedNodes, [controller.document.root]);
      for (final node in controller.allNodes) {
        expect(controller.isSelected(node), !node.isClosingBracket);
      }
    });

    testWidgets('Shift+arrows skip closing brackets in nested collections', (
      tester,
    ) async {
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
            options: JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // From 'b', ArrowUp lands on 'a's closing bracket and must skip to 'x'.
      await tester.tap(find.textContaining('b :'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.any((n) => n.isClosingBracket), isFalse);
      expect(
        controller.selectedNodes.map((n) => n.key).toList(),
        containsAll(['x', 'b']),
      );

      controller.clearSelection();
      await tester.tap(find.textContaining('x :'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.any((n) => n.isClosingBracket), isFalse);
      expect(
        controller.selectedNodes.map((n) => n.key).toList(),
        containsAll(['x', 'b']),
      );
      final bRow = find
          .ancestor(
            of: find.textContaining('b :'),
            matching: find.byType(JsonTreeRow),
          )
          .first;
      expect(tester.widget<JsonTreeRow>(bRow).focusNode!.hasFocus, isTrue);
    });

    testWidgets('selection copy uses onJsonCopied only', (tester) async {
      final writes = <String>[];
      final values = <String>[];
      final paths = <String>[];
      _mockClipboard(writes);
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
            onJsonCopied: values.add,
            onPathCopied: paths.add,
            options: JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(controller.hasSelection, isTrue);
      final expected = controller.encodeSelection();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      expect(writes, hasLength(1));
      expect(writes.single, expected);
      expect(values, [expected]);
      expect(paths, isEmpty);
    });

    testWidgets('closing rows omit the Copy value semantics action', (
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
          ),
        ),
      );
      await tester.pumpAndSettle();

      List<String> labels(Finder finder) =>
          (tester
                      .getSemantics(finder)
                      .getSemanticsData()
                      .customSemanticsActionIds ??
                  const <int>[])
              .map((id) => CustomSemanticsAction.getAction(id)?.label ?? '')
              .toList();

      expect(labels(find.text('}').first), isNot(contains('Copy Value')));
      expect(labels(find.textContaining('a :').first), contains('Copy JSON'));
    });

    testWidgets('footer chrome resolves to foreground, not bracket', (
      tester,
    ) async {
      const foreground = Color(0xFF123456);
      final style = JsonEditorStyle(
        palette: JsonEditorPalette.defaults.copyWith(
          foreground: () => foreground,
          bracket: const Color(0xFFFF0000),
        ),
      );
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
            style: style,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      final expected = foreground.withValues(alpha: 0.8);
      final footer = find.byType(JsonTreeStatusBar);
      final crumb = tester.widget<Text>(
        find.descendant(of: footer, matching: find.text(r'$')),
      );
      expect(crumb.style?.color, expected);
      final icon = tester.widget<Icon>(
        find.descendant(of: footer, matching: find.byIcon(Icons.link_rounded)),
      );
      // The copy-path action is now the shared chrome button, which uses
      // the full foreground (the breadcrumb text keeps its 0.8 alpha).
      expect(
        IconTheme.of(tester.element(find.byWidget(icon))).color,
        foreground,
      );
    });
  });

  group('indent guides with selection', () {
    testWidgets('selection uses a fixed 4px guide leadingOffset', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1},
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
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final painters = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is IndentGuidePainter,
      );
      expect(painters, findsWidgets);
      for (final element in painters.evaluate()) {
        final painter =
            (element.widget as CustomPaint).painter! as IndentGuidePainter;
        expect(painter.leadingOffset, 4);
      }
      final checkbox = find.byTooltip('Select').first;
      expect(tester.getRect(checkbox).width, greaterThanOrEqualTo(24 - 1e-6));
      expect(tester.getRect(checkbox).height, greaterThanOrEqualTo(24 - 1e-6));
    });

    testWidgets('bracketless tree guides use the node sibling flag', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': [1, 2],
          'b': 3,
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
              guides: JsonEditorGuideStyle(layout: JsonEditorGuideLayout.tree),
            ),
            options: JsonTreeOptions(
              format: JsonTreeFormat(showBrackets: false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      IndentGuidePainter painterFor(Finder row) =>
          tester
                  .widget<CustomPaint>(
                    find.ancestor(
                      of: row,
                      matching: find.byWidgetPredicate(
                        (widget) =>
                            widget is CustomPaint &&
                            widget.painter is IndentGuidePainter,
                      ),
                    ),
                  )
                  .painter!
              as IndentGuidePainter;

      final a = painterFor(find.textContaining('a :').first);
      expect(a.guideContinues[0], isTrue);
      final lastChild = painterFor(find.textContaining('[1] :').first);
      expect(lastChild.layout, JsonEditorGuideLayout.tree);
      expect(lastChild.guideContinues.length, 2);
      expect(lastChild.guideContinues[1], isFalse);
    });

    testWidgets(
      'bracketless code guides keep ancestor scope guides continuous',
      (tester) async {
        final document = JsonDocumentController()
          ..loadValue({
            'a': [1, 2],
            'nested': {
              'deep': {'leaf': 1},
            },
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
                guides: JsonEditorGuideStyle(
                  layout: JsonEditorGuideLayout.code,
                ),
              ),
              options: JsonTreeOptions(
                format: JsonTreeFormat(showBrackets: false),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        IndentGuidePainter painterFor(Finder row) =>
            tester
                    .widget<CustomPaint>(
                      find.ancestor(
                        of: row,
                        matching: find.byWidgetPredicate(
                          (widget) =>
                              widget is CustomPaint &&
                              widget.painter is IndentGuidePainter,
                        ),
                      ),
                    )
                    .painter!
                as IndentGuidePainter;

        final lastArrayItem = painterFor(find.textContaining('[1] :').first);
        expect(lastArrayItem.layout, JsonEditorGuideLayout.code);
        expect(lastArrayItem.guideContinues, [true, true]);

        final deepLeaf = painterFor(find.textContaining('leaf :').first);
        expect(deepLeaf.guideContinues, [true, true, true]);
      },
    );

    test(
      'closing rows draw the ancestor stroke and a bend at column depth',
      () {
        final painter = IndentGuidePainter(
          depth: 1,
          indentWidth: 16,
          leadingOffset: 4,
          iconSize: 18,
          guideContinues: const [true],
          isClosingBracket: true,
          pattern: JsonEditorGuidePattern.solid,
          color: const Color(0xFF000000),
          textDirection: TextDirection.ltr,
        );
        final canvas = TestRecordingCanvas();
        painter.paint(canvas, const Size(200, 40));
        final lines = canvas.invocations
            .where((call) => call.invocation.memberName == #drawLine)
            .map((call) => call.invocation.positionalArguments.first as Offset)
            .toList();
        expect(lines, hasLength(1));
        expect(lines.single.dx, 13); // column 0: 4 + 18 / 2
        final bends = canvas.invocations
            .where((call) => call.invocation.memberName == #drawPath)
            .map((call) => call.invocation.positionalArguments.first as Path)
            .toList();
        expect(bends, hasLength(1));
        expect(bends.single.getBounds().left, closeTo(29, 0.01)); // column 1
      },
    );

    testWidgets('real closing rows bend at their collection chevron column', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': [1, 2],
          'b': 3,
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

      IndentGuidePainter painterFor(Finder row) =>
          tester
                  .widget<CustomPaint>(
                    find.ancestor(
                      of: row,
                      matching: find.byWidgetPredicate(
                        (widget) =>
                            widget is CustomPaint &&
                            widget.painter is IndentGuidePainter,
                      ),
                    ),
                  )
                  .painter!
              as IndentGuidePainter;

      IndentGuidePainter solid(IndentGuidePainter source) => IndentGuidePainter(
        depth: source.depth,
        indentWidth: source.indentWidth,
        leadingOffset: source.leadingOffset,
        iconSize: source.iconSize,
        guideContinues: source.guideContinues,
        isClosingBracket: source.isClosingBracket,
        pattern: JsonEditorGuidePattern.solid,
        color: const Color(0xFF000000),
        textDirection: TextDirection.ltr,
      );

      // The array's closing row inherits the root guide (b has a sibling).
      final arrayClose = painterFor(find.text(']').first);
      expect(arrayClose.guideContinues, [true]);
      final arrayCanvas = TestRecordingCanvas();
      solid(arrayClose).paint(arrayCanvas, const Size(200, 40));
      final arrayBend = arrayCanvas.invocations
          .where((call) => call.invocation.memberName == #drawPath)
          .map((call) => call.invocation.positionalArguments.first as Path)
          .single;
      expect(
        arrayBend.getBounds().left,
        closeTo(
          arrayClose.leadingOffset +
              arrayClose.indentWidth +
              arrayClose.iconSize / 2,
          0.01,
        ),
      );

      // The root's closing row has depth 0: no ancestor guide, bend at 4+9.
      final rootClose = painterFor(find.text('}').first);
      expect(rootClose.guideContinues, isEmpty);
      final rootCanvas = TestRecordingCanvas();
      solid(rootClose).paint(rootCanvas, const Size(200, 40));
      expect(
        rootCanvas.invocations.where(
          (call) => call.invocation.memberName == #drawLine,
        ),
        isEmpty,
      );
      final rootBend = rootCanvas.invocations
          .where((call) => call.invocation.memberName == #drawPath)
          .map((call) => call.invocation.positionalArguments.first as Path)
          .single;
      expect(
        rootBend.getBounds().left,
        closeTo(rootClose.leadingOffset + rootClose.iconSize / 2, 0.01),
      );
    });

    testWidgets(
      'opened last-child collections keep all ancestor indent guides continuous',
      (tester) async {
        final document = JsonDocumentController()
          ..loadValue({
            'nested': {
              'deep': {
                'evenDeeper': {
                  'level4': {'message': 'hi'},
                },
              },
            },
            'after': 1,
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

        IndentGuidePainter painterFor(Finder row) =>
            tester
                    .widget<CustomPaint>(
                      find.ancestor(
                        of: row,
                        matching: find.byWidgetPredicate(
                          (widget) =>
                              widget is CustomPaint &&
                              widget.painter is IndentGuidePainter,
                        ),
                      ),
                    )
                    .painter!
                as IndentGuidePainter;

        for (final key in ['deep :', 'evenDeeper :', 'level4 :', 'message :']) {
          final painter = painterFor(find.textContaining(key).first);
          expect(painter.guideContinues, everyElement(isTrue), reason: key);
        }

        // In bracketless mode, code guides keep scope lines continuous while
        // folder-tree guides terminate columns for last children.
        await tester.pumpWidget(
          _wrap(
            JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              style: const JsonEditorStyle(
                guides: JsonEditorGuideStyle(
                  layout: JsonEditorGuideLayout.code,
                ),
              ),
              options: JsonTreeOptions(
                format: JsonTreeFormat(showBrackets: false),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final messageCodeBracketless = painterFor(
          find.textContaining('message :').first,
        );
        expect(messageCodeBracketless.guideContinues, hasLength(5));
        expect(messageCodeBracketless.guideContinues, everyElement(isTrue));

        await tester.pumpWidget(
          _wrap(
            JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              style: const JsonEditorStyle(
                guides: JsonEditorGuideStyle(
                  layout: JsonEditorGuideLayout.tree,
                ),
              ),
              options: JsonTreeOptions(
                format: JsonTreeFormat(showBrackets: false),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final messageTreeBracketless = painterFor(
          find.textContaining('message :').first,
        );
        expect(messageTreeBracketless.guideContinues, [
          true,
          false,
          false,
          false,
          false,
        ]);
      },
    );
  });

  testWidgets(
    'row actions render with a borderless surface-matched fade gradient',
    (tester) async {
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
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      final bar = find.byType(JsonTreeRowActions);
      expect(bar, findsOneWidget);
      expect(
        tester.getSize(bar).height,
        tester.widget<ListView>(find.byType(ListView)).itemExtent,
      );
      expect(
        find.descendant(of: bar, matching: find.byType(IconButton)),
        findsNWidgets(2),
      );
      var foundFade = false;
      for (final box in tester.widgetList<DecoratedBox>(
        find.descendant(of: bar, matching: find.byType(DecoratedBox)),
      )) {
        final dec = box.decoration;
        if (dec is BoxDecoration) {
          if (dec.gradient is LinearGradient) foundFade = true;
          expect(dec.border, isNull);
        }
      }
      expect(foundFade, isTrue);

      // Explicit actionBackground still wraps the plain buttons when set.
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            style: JsonEditorStyle(
              palette: JsonEditorPalette.defaults.copyWith(
                actionBackground: () => const Color(0xFF123456),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: bar,
          matching: find.byWidgetPredicate(
            (w) => w is ColoredBox && w.color == const Color(0xFF123456),
          ),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('semantics actions use localized labels', (tester) async {
    const strings = JsonEditorStrings(
      copyValue: 'Copiar valor',
      copyJson: 'Copiar JSON',
      copyPath: 'Copiar ruta',
      select: 'Seleccionar',
      openMenu: 'Abrir menú',
    );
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
          strings: strings,
          options: JsonTreeOptions(enableSelection: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final ids = tester
        .getSemantics(find.textContaining('a :').first)
        .getSemanticsData()
        .customSemanticsActionIds!;
    final labels = ids
        .map((id) => CustomSemanticsAction.getAction(id)?.label ?? '')
        .toList();
    expect(
      labels,
      containsAll(['Copiar valor', 'Copiar ruta', 'Seleccionar', 'Abrir menú']),
    );
  });

  testWidgets('RTL chevron turns down and reduced motion disables duration', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue({
        'a': {'x': 1},
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rotation = tester.widget<AnimatedRotation>(
      find.byType(AnimatedRotation).first,
    );
    expect(rotation.turns, -0.25);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final still = tester.widget<AnimatedRotation>(
      find.byType(AnimatedRotation).first,
    );
    expect(still.duration, Duration.zero);
  });

  group('cross-segment highlighting', () {
    List<String> highlightedText(tester, String rowText) {
      final element = find
          .byType(RichText)
          .evaluate()
          .firstWhere(
            (candidate) => (candidate.widget as RichText).text
                .toPlainText()
                .contains(rowText),
          );
      final rich = element.widget as RichText;
      final text = <String>[];
      void walk(InlineSpan span) {
        if (span is TextSpan) {
          if (span.style?.backgroundColor != null) text.add(span.text ?? '');
          for (final child in span.children ?? const <InlineSpan>[]) {
            walk(child);
          }
        }
      }

      walk(rich.text);
      return text;
    }

    testWidgets('queries spanning key and value highlight visibly', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({'a': 'hello', 'b': 1});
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
      controller.search('a : "hello"');
      await tester.pumpAndSettle();
      expect(
        highlightedText(tester, 'a : "hello"').join(),
        contains('a : "hello"'),
      );

      controller.search(': 1');
      await tester.pumpAndSettle();
      expect(highlightedText(tester, 'b : 1').join(), contains(': 1'));
    });

    testWidgets(
      'matches past the highlight cap render but stay unhighlighted',
      (tester) async {
        final text = '${'x' * 100}EARLY${'x' * (kMaxHighlightChars + 100)}LATE';
        final document = JsonDocumentController()..loadValue({'long': text});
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
        controller.setSearchOptions(const JsonSearchOptions(regex: true));
        controller.search('EARLY|LATE');
        await tester.pumpAndSettle();

        final element = find
            .byType(RichText)
            .evaluate()
            .firstWhere(
              (candidate) => (candidate.widget as RichText).text
                  .toPlainText()
                  .contains('EARLY'),
            );
        final rich = element.widget as RichText;
        expect(rich.text.toPlainText(), contains('LATE'));

        final highlighted = <String>[];
        void walk(InlineSpan span) {
          if (span is TextSpan) {
            if (span.style?.backgroundColor != null) {
              highlighted.add(span.text ?? '');
            }
            for (final child in span.children ?? const <InlineSpan>[]) {
              walk(child);
            }
          }
        }

        walk(rich.text);
        expect(highlighted.join(), contains('EARLY'));
        expect(highlighted.join(), isNot(contains('LATE')));
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets('maxNodes bounds emitted rows and reloads when changed', (
    tester,
  ) async {
    Object? dag = 2;
    for (var i = 0; i < 8; i++) {
      dag = {'x': dag, 'y': dag};
    }

    await tester.pumpWidget(_wrap(JsonTree(data: dag, maxParseNodes: 5)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to display JSON'), findsOneWidget);
    expect(find.textContaining('x :'), findsNothing);

    await tester.pumpWidget(_wrap(JsonTree(data: dag, maxParseNodes: 100000)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to display JSON'), findsNothing);
    expect(find.textContaining('x :'), findsWidgets);

    // The default cap is generous enough for this DAG.
    await tester.pumpWidget(_wrap(JsonTree(data: dag)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to display JSON'), findsNothing);
    expect(find.textContaining('x :'), findsWidgets);

    // Changing only maxNodes on the same widget reloads with the new cap.
    await tester.pumpWidget(_wrap(JsonTree(data: dag, maxParseNodes: 5)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unable to display JSON'), findsOneWidget);
    expect(find.textContaining('x :'), findsNothing);
  });
}
