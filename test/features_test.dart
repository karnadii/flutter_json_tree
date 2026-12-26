import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/painters/indent_guide_painter.dart';
import 'package:flutter_json_tree/src/painters/scrollbar_match_painter.dart';
import 'package:flutter_json_tree/src/painters/selection_highlight_painter.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:flutter_json_tree/src/widgets/row_actions.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme,
  home: Scaffold(body: child),
);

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

  testWidgets('default empty state renders localized emptyTitle', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const JsonTree(data: null)));
    await tester.pumpAndSettle();
    expect(find.text('No JSON data'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const JsonTree(
          data: null,
          strings: JsonEditorStrings(emptyTitle: 'Sin datos'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin datos'), findsOneWidget);
  });

  testWidgets('copyIndent formats copied JSON for values and selections', (
    tester,
  ) async {
    final writes = <String>[];
    _mockClipboard(writes);
    final document = JsonDocumentController()
      ..loadValue({
        'user': {'name': 'Ada'},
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
          options: const JsonTreeOptions(
            enableSelection: true,
            copyIndent: '  ',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('user :'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy JSON'));
    await tester.pumpAndSettle();
    expect(writes.single, '{\n  "name": "Ada"\n}');
  });

  testWidgets('formatting metrics render quoted keys and hide array indices', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const JsonTree(
          data: {
            'list': ['item0'],
          },
          style: JsonEditorStyle(),
          options: JsonTreeOptions(
            format: JsonTreeFormat(
              quoteKeys: true,
              showArrayIndices: false,
              keyValueSeparator: ': ',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('"list": ['), findsOneWidget);
    expect(find.textContaining('"item0"'), findsOneWidget);
    expect(find.textContaining('[0]'), findsNothing);
  });

  testWidgets(
    'expandOnRowTap false restricts toggling to chevron and calls onNodeTap',
    (tester) async {
      final tapped = <JsonNode>[];
      final document = JsonDocumentController()
        ..loadValue({
          'group': {'nested': 1},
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
            options: JsonTreeOptions(
              expandOnRowTap: false,
              onNodeTap: tapped.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final group = controller.document.nodes.firstWhere(
        (node) => node.key == 'group',
      );
      expect(controller.isExpanded(group), isTrue);

      await tester.tap(find.textContaining('group :'));
      await tester.pumpAndSettle();
      expect(controller.isExpanded(group), isTrue);
      expect(tapped.map((n) => n.key), ['group']);

      // Tapping the chevron icon itself still collapses the collection.
      final chevron = find.byIcon(Icons.chevron_right).at(1);
      await tester.tap(chevron);
      await tester.pumpAndSettle();
      expect(controller.isExpanded(group), isFalse);
    },
  );

  testWidgets(
    'Ctrl+C copies when enableTextSelection is false and Escape clears selection',
    (tester) async {
      final writes = <String>[];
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
            options: const JsonTreeOptions(
              enableSelection: true,
              enableTextSelection: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(writes, ['1']);

      controller.selectAll();
      expect(controller.hasSelection, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.hasSelection, isFalse);
    },
  );

  testWidgets(
    'external scroll controllers, padding, and showScrollbar false work',
    (tester) async {
      final vertical = ScrollController();
      final horizontal = ScrollController();
      addTearDown(() {
        vertical.dispose();
        horizontal.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: List<int>.generate(40, (i) => i),
            showScrollbar: false,
            options: JsonTreeOptions(
              scrollController: vertical,
              horizontalScrollController: horizontal,
              scrollPhysics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.all(12),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Scrollbar), findsNothing);
      expect(vertical.hasClients, isTrue);
      expect(horizontal.hasClients, isTrue);
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(list.physics, isA<BouncingScrollPhysics>());
      expect(list.padding, const EdgeInsets.all(12));
    },
  );

  testWidgets(
    'viewport-pinned row actions stay inside narrow viewport on deep scroll',
    (tester) async {
      Object deep = 'leaf';
      for (var i = 0; i < 16; i++) {
        deep = {'level$i': deep};
      }
      final horizontal = ScrollController();
      addTearDown(horizontal.dispose);

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 300,
            height: 400,
            child: JsonTree(
              data: deep,
              options: JsonTreeOptions(horizontalScrollController: horizontal),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('level12'));
      await tester.pumpAndSettle();

      final actions = find.byType(JsonTreeRowActions);
      expect(actions, findsOneWidget);
      final initialRect = tester.getRect(actions);
      expect(initialRect.right, lessThanOrEqualTo(300.5));
      expect(initialRect.left, greaterThanOrEqualTo(0));

      horizontal.jumpTo(40);
      await tester.pumpAndSettle();
      final scrolledRect = tester.getRect(actions);
      expect(scrolledRect.right, lessThanOrEqualTo(300.5));
    },
  );

  testWidgets(
    'narrow search bar avoids overflow and shows focus border and error pill',
    (tester) async {
      final document = JsonDocumentController()..loadValue({'hello': 'world'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 280,
            child: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              showSearchBar: true,
              initiallySearchVisible: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'missing');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();

      expect(find.text('No matches'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('custom guide color, custom icons, and hover fill are applied', (
    tester,
  ) async {
    const customGuideColor = Color(0xFFAA5500);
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
          showSearchBar: true,
          initiallySearchVisible: true,
          style: const JsonEditorStyle(
            guides: JsonEditorGuideStyle(color: customGuideColor),
            icons: JsonEditorIcons(
              copyValue: Icons.content_copy,
              search: Icons.find_in_page,
            ),
          ),
          options: const JsonTreeOptions(enableSelection: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.find_in_page), findsWidgets);

    final painter =
        tester
                .widget<CustomPaint>(
                  find
                      .byWidgetPredicate(
                        (w) =>
                            w is CustomPaint && w.painter is IndentGuidePainter,
                      )
                      .first,
                )
                .painter!
            as IndentGuidePainter;
    expect(painter.color, customGuideColor);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.textContaining('a :')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.content_copy), findsOneWidget);
  });

  testWidgets('footer shows selection badge and clears selection', (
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
          showSelectionBar: false,
          options: const JsonTreeOptions(enableSelection: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.toggleSelected(controller.document.nodes[1]);
    controller.toggleSelected(controller.document.nodes[2]);
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear selection'));
    await tester.pumpAndSettle();
    expect(controller.hasSelection, isFalse);
    expect(find.text('2 selected'), findsNothing);
  });

  test('ScrollbarMatchPainter emphasizes activeMatchIndex', () {
    final painter = ScrollbarMatchPainter(
      matchIndices: const [1, 5, 9],
      totalNodes: 10,
      markerColor: const Color(0xFF999999),
      activeMatchIndex: 5,
      activeMarkerColor: const Color(0xFFFF0000),
    );
    final canvas = TestRecordingCanvas();
    painter.paint(canvas, const Size(8, 100));

    final lines = canvas.invocations
        .where((i) => i.invocation.memberName == #drawLine)
        .toList();
    expect(lines, hasLength(4));
    expect(
      painter.shouldRepaint(
        ScrollbarMatchPainter(
          matchIndices: const [1, 5, 9],
          totalNodes: 10,
          markerColor: const Color(0xFF999999),
          activeMatchIndex: 9,
          activeMarkerColor: const Color(0xFFFF0000),
        ),
      ),
      isTrue,
    );
  });

  testWidgets('indent guides fill the full row height continuously', (
    tester,
  ) async {
    for (final metrics in const [JsonEditorMetrics(), JsonEditorMetrics.lg]) {
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: {
              'parent': {
                'child': {'leaf': 1},
              },
            },
            style: JsonEditorStyle(metrics: metrics),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final itemExtent = tester
          .widget<ListView>(find.byType(ListView))
          .itemExtent!;
      expect(itemExtent, itemExtent.roundToDouble());
      final painters = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is IndentGuidePainter,
      );
      expect(painters, findsWidgets);
      for (final element in painters.evaluate()) {
        expect(element.size!.height, itemExtent);
      }
    }
  });

  testWidgets(
    'highlight selection style omits checkboxes and renders bordered indicator',
    (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      const style = JsonEditorStyle(
        palette: JsonEditorPalette(
          key: Color(0xFF89B4FA),
          string: Color(0xFFA6E3A1),
          number: Color(0xFFFAB387),
          boolean: Color(0xFFCBA6F7),
          nullValue: Color(0xFFF38BA8),
          bracket: Color(0xFF9399B2),
          focusRing: Color(0xFF89B4FA),
          selectionFill: Color(0x3389B4FA),
          selectionBorder: Color(0xFF89B4FA),
        ),
      );

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            style: style,
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Select'), findsNothing);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.tap(find.textContaining('a :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      expect(controller.selectedNodes.map((n) => n.key), ['a']);
      final rowFinder = find.ancestor(
        of: find.textContaining('a :'),
        matching: find.byType(JsonTreeRow),
      );
      final highlightPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: rowFinder,
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is SelectionHighlightPainter,
          ),
        ),
      );
      final painter = highlightPaint.painter! as SelectionHighlightPainter;
      expect(painter.fillColor, const Color(0x3389B4FA));
      expect(painter.borderColor, const Color(0xFF89B4FA));
      expect(painter.accentColor, const Color(0xFF89B4FA));
      expect(painter.showAccentStripe, isTrue);
      expect(painter.mergeTop, isFalse);
      expect(painter.mergeBottom, isFalse);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            style: style.copyWith(
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Select'), findsWidgets);
    },
  );

  testWidgets(
    'contiguous selected rows and selected parent subtrees merge seamlessly',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': 1,
          'b': 2,
          'c': 3,
          'd': 4,
          'e': 5,
          'group': {'x': 10, 'y': 20},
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
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      SelectionHighlightPainter? highlightForRow(Finder rowText) {
        final row = find.ancestor(
          of: rowText,
          matching: find.byType(JsonTreeRow),
        );
        final paints = find.descendant(
          of: row,
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is SelectionHighlightPainter,
          ),
        );
        if (paints.evaluate().isEmpty) return null;
        return tester.widget<CustomPaint>(paints).painter!
            as SelectionHighlightPainter;
      }

      // Plain click sets anchor; Shift+click selects contiguous range a..c.
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.tap(find.textContaining('c :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.map((n) => n.key), ['a', 'b', 'c']);

      final pa = highlightForRow(find.textContaining('a :'))!;
      final pb = highlightForRow(find.textContaining('b :'))!;
      final pc = highlightForRow(find.textContaining('c :'))!;
      expect((pa.mergeTop, pa.mergeBottom), (false, true));
      expect((pb.mergeTop, pb.mergeBottom), (true, true));
      expect((pc.mergeTop, pc.mergeBottom), (true, false));

      // Shift+click closer to anchor shrinks range cleanly.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.tap(find.textContaining('b :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.map((n) => n.key), ['a', 'b']);
      expect(highlightForRow(find.textContaining('c :')), isNull);

      // Ctrl+click adds a disjoint selection without dropping a..b, and
      // Ctrl+Shift+click extends from the new anchor cleanly.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.tap(find.textContaining('d :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.map((n) => n.key), ['a', 'b', 'd']);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.tap(find.textContaining('e :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.map((n) => n.key), ['a', 'b', 'd', 'e']);

      // Ctrl+click on parent collection selects subtree cleanly as one merged
      // block through its closing bracket.
      controller.clearSelection();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.tap(find.textContaining('group :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      final pGroup = highlightForRow(find.textContaining('group :'))!;
      final pX = highlightForRow(find.textContaining('x :'))!;
      final pY = highlightForRow(find.textContaining('y :'))!;
      final pGroupClose = highlightForRow(find.text('}').first)!;
      expect((pGroup.mergeTop, pGroup.mergeBottom), (false, true));
      expect((pX.mergeTop, pX.mergeBottom), (true, true));
      expect((pY.mergeTop, pY.mergeBottom), (true, true));
      expect((pGroupClose.mergeTop, pGroupClose.mergeBottom), (true, false));

      // Deselecting one child unselects parent (and marks it partial).
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.tap(find.textContaining('x :'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();

      final groupNode = controller.document.nodes.firstWhere(
        (n) => n.key == 'group',
      );
      expect(controller.isSelected(groupNode), isFalse);
      expect(controller.isPartiallySelected(groupNode), isTrue);
      expect(highlightForRow(find.textContaining('group :')), isNull);
      expect(highlightForRow(find.textContaining('x :')), isNull);
      final pYAlone = highlightForRow(find.textContaining('y :'))!;
      expect((pYAlone.mergeTop, pYAlone.mergeBottom), (false, false));

      // Checkbox mode shows indeterminate icon on the partially selected parent.
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            style: const JsonEditorStyle(
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.indeterminate_check_box), findsWidgets);
    },
  );

  test(
    'IndentGuidePainter draws horizontal branch connectors only in tree layout',
    () {
      List<Rect> bounds(TestRecordingCanvas canvas) => canvas.invocations
          .where(
            (i) =>
                i.invocation.memberName == #drawLine ||
                i.invocation.memberName == #drawPath,
          )
          .map((i) {
            if (i.invocation.memberName == #drawPath) {
              return (i.invocation.positionalArguments.first as Path)
                  .getBounds();
            }
            final a = i.invocation.positionalArguments[0] as Offset;
            final b = i.invocation.positionalArguments[1] as Offset;
            return Rect.fromPoints(a, b);
          })
          .toList();

      final codeCanvas = TestRecordingCanvas();
      IndentGuidePainter(
        depth: 1,
        indentWidth: 16,
        leadingOffset: 4,
        iconSize: 18,
        guideContinues: const [true],
        isClosingBracket: false,
        pattern: JsonEditorGuidePattern.solid,
        layout: JsonEditorGuideLayout.code,
        color: const Color(0xFF888888),
        textDirection: TextDirection.ltr,
      ).paint(codeCanvas, const Size(200, 28));
      expect(bounds(codeCanvas), hasLength(1));
      expect(bounds(codeCanvas).single.width, 0);

      // Folder tree layout with continuing sibling (`├─`).
      final treeMidCanvas = TestRecordingCanvas();
      IndentGuidePainter(
        depth: 1,
        indentWidth: 16,
        leadingOffset: 4,
        iconSize: 18,
        guideContinues: const [true],
        isClosingBracket: false,
        pattern: JsonEditorGuidePattern.dashed,
        layout: JsonEditorGuideLayout.tree,
        hasChevron: false,
        color: const Color(0xFF888888),
        textDirection: TextDirection.ltr,
      ).paint(treeMidCanvas, const Size(200, 28));
      expect(
        bounds(treeMidCanvas).any((r) => r.height == 0 && r.width > 0),
        isTrue,
      );

      // Folder tree layout on last child (`└─`), plus RTL.
      final treeLastCanvas = TestRecordingCanvas();
      IndentGuidePainter(
        depth: 1,
        indentWidth: 16,
        leadingOffset: 4,
        iconSize: 18,
        guideContinues: const [false],
        isClosingBracket: false,
        pattern: JsonEditorGuidePattern.solid,
        layout: JsonEditorGuideLayout.tree,
        hasChevron: true,
        color: const Color(0xFF888888),
        textDirection: TextDirection.rtl,
      ).paint(treeLastCanvas, const Size(200, 28));
      final lastRect = bounds(treeLastCanvas).single;
      expect(lastRect.top, 0);
      expect(lastRect.bottom, closeTo(14, 0.01));
      expect(lastRect.width, greaterThan(4));
    },
  );

  testWidgets(
    'built-in JsonTreeSelectionBar handles actions and selectionBarBuilder overrides',
    (tester) async {
      final writes = <String>[];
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
            options: const JsonTreeOptions(
              enableSelection: true,
              copyIndent: '  ',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(JsonTreeSelectionBar), findsNothing);
      expect(find.text('Select all'), findsNothing);

      controller.toggleSelected(controller.document.nodes[1]);
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeSelectionBar), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('Copy selected'), findsOneWidget);

      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(controller.isSelected(controller.document.nodes[2]), isTrue);

      await tester.tap(find.text('Copy selected'));
      await tester.pumpAndSettle();
      expect(writes.single, '{\n  "a": 1,\n  "b": 2\n}');

      // Narrow width compacts actions cleanly without overflow.
      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 280,
            child: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              options: const JsonTreeOptions(enableSelection: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Select all'), findsNothing);
      expect(find.byTooltip('Select all'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Clear selection'));
      await tester.pumpAndSettle();
      expect(controller.hasSelection, isFalse);

      // Custom builder override.
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            selectionBarBuilder: (context, details, defaultSelectionBar) =>
                Text('CUSTOM ${details.selectionCount}'),
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      controller.toggleSelected(controller.document.nodes[1]);
      await tester.pumpAndSettle();
      expect(find.text('CUSTOM 1'), findsOneWidget);
      expect(find.byType(JsonTreeSelectionBar), findsNothing);
    },
  );

  testWidgets(
    'toolbar selection bar placement replaces top toolbar and falls back '
    'when showToolbar is false',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'alpha': 1, 'beta': 2});
      final session = JsonTreeSession(document: document);
      addTearDown(() {
        session.dispose();
        document.dispose();
      });
      JsonEditorSelectionBarPlacement? reportedPlacement;

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: document,
            session: session,
            selectionBarBuilder: (context, details, defaultSelectionBar) {
              reportedPlacement = details.placement;
              return defaultSelectionBar;
            },
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonEditorToolbar), findsOneWidget);

      session.toggleSelected(document.document.nodes[1]);
      await tester.pumpAndSettle();

      expect(reportedPlacement, JsonEditorSelectionBarPlacement.toolbar);
      expect(find.byType(JsonEditorToolbar), findsNothing);
      expect(find.byType(JsonTreeSelectionBar), findsOneWidget);
      expect(find.text('Copy selected (1)'), findsNothing);
      expect(
        tester.getTopLeft(find.byType(JsonTreeSelectionBar)).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('jsonTreeViewport'))).dy,
        ),
      );

      // When showToolbar is false, toolbar placement falls back to docked.
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: document,
            session: session,
            showToolbar: false,
            selectionBarBuilder: (context, details, defaultSelectionBar) {
              reportedPlacement = details.placement;
              return defaultSelectionBar;
            },
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(reportedPlacement, JsonEditorSelectionBarPlacement.docked);
      expect(
        tester.getTopLeft(find.byType(JsonTreeSelectionBar)).dy,
        greaterThan(
          tester.getTopLeft(find.byKey(const ValueKey('jsonTreeViewport'))).dy,
        ),
      );

      // Docked placement does not duplicate Copy selected in the top toolbar.
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: document,
            session: session,
            options: const JsonTreeOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonEditorToolbar), findsOneWidget);
      expect(find.byType(JsonTreeSelectionBar), findsOneWidget);
      expect(find.text('Copy selected (1)'), findsNothing);
    },
  );

  testWidgets(
    'search close button, Escape, and Ctrl+F update visibility and callbacks',
    (tester) async {
      final events = <bool>[];
      final document = JsonDocumentController()
        ..loadValue({'needle': 1, 'hay': 2});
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
            onSearchVisibilityChanged: events.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeSearchBar), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'needle');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(controller.hasSearchQuery, isTrue);

      // First Escape clears active query while keeping search bar open.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.hasSearchQuery, isFalse);
      expect(find.byType(JsonTreeSearchBar), findsOneWidget);

      // Second Escape closes the search bar.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeSearchBar), findsNothing);
      expect(events, [false]);

      // Ctrl+F re-opens; Close button closes and clears search.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeSearchBar), findsOneWidget);
      expect(events, [false, true]);

      await tester.enterText(find.byType(TextField), 'hay');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeSearchBar), findsNothing);
      expect(controller.hasSearchQuery, isFalse);
      expect(events, [false, true, false]);
    },
  );

  testWidgets(
    'custom searchBar respects showSearchBar and onSearchVisibilityChanged, '
    'and Close search stays enabled with onSearchVisibilityChanged',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'needle': 1, 'hay': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final events = <bool>[];
      var builderCalls = 0;

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            showSearchBar: true,
            initiallySearchVisible: true,
            searchBarBuilder: (_, _, _) {
              builderCalls++;
              return const Text('Custom Search');
            },
            onSearchVisibilityChanged: events.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Custom Search'), findsOneWidget);
      expect(builderCalls, 1);

      controller.search('needle');
      await tester.pumpAndSettle();
      expect(controller.hasSearchQuery, isTrue);
      await tester.tap(find.textContaining('needle'));
      await tester.pumpAndSettle();

      // Ctrl+F hides the custom search bar and clears active search.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(find.text('Custom Search'), findsNothing);
      expect(controller.hasSearchQuery, isFalse);
      expect(events, [false]);

      // Suppressing the slot hides the builder even when visibility is on,
      // while the search state remains intact for external chrome.
      controller.setSearchVisible(true);
      controller.search('hay');
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            showSearchBar: false,
            initiallySearchVisible: true,
            searchBarBuilder: (_, _, _) {
              builderCalls++;
              return const Text('Custom Search');
            },
            onSearchVisibilityChanged: events.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Custom Search'), findsNothing);
      expect(builderCalls, 1);
      expect(controller.hasSearchQuery, isTrue);
      expect(controller.searchVisible, isTrue);

      // Close button stays available when onSearchVisibilityChanged is set even
      // if enableSearchShortcut is false.
      final closeEvents = <bool>[];
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            showSearchBar: true,
            initiallySearchVisible: true,
            enableSearchShortcut: false,
            onSearchVisibilityChanged: closeEvents.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close search'), findsOneWidget);

      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeSearchBar), findsNothing);
      expect(controller.hasSearchQuery, isFalse);
      expect(closeEvents, [false]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'JsonTreeRowData.buildSpans and highlightText highlight key, value, and '
    'cross-segment matches',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'primary': '#4F46E5', 'accent': '#00BFA5'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      List<TextSpan>? directHighlighted;
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: JsonTreeOptions(
              rowBuilder: (context, node, data) {
                if (node.kind != JsonNodeKind.string) return null;
                if (node.key == 'primary') {
                  directHighlighted = data.highlightText(
                    '"${node.value}"',
                    style: data.style.stringTextStyle,
                  );
                }
                return Text.rich(
                  TextSpan(
                    children: data.buildSpans(
                      leadingValueSpan: WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: SizedBox.square(
                          key: ValueKey('swatch-${node.key}'),
                          dimension: 12,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      List<String> highlightedTexts(InlineSpan root) {
        final hits = <String>[];
        root.visitChildren((span) {
          if (span is TextSpan &&
              span.text != null &&
              span.style?.backgroundColor != null) {
            hits.add(span.text!);
          }
          return true;
        });
        return hits;
      }

      RichText primaryRichText() => tester.widget<RichText>(
        find.ancestor(
          of: find.byKey(const ValueKey('swatch-primary')),
          matching: find.byType(RichText),
        ),
      );

      // Value match highlights both buildSpans and direct highlightText.
      controller.search('#4F46E5');
      await tester.pumpAndSettle();
      expect(highlightedTexts(primaryRichText().text), ['#4F46E5']);
      expect(highlightedTexts(TextSpan(children: directHighlighted)), [
        '#4F46E5',
      ]);

      // Key match highlights key in custom buildSpans row.
      controller.search('primary');
      await tester.pumpAndSettle();
      expect(highlightedTexts(primaryRichText().text), ['primary']);

      // Cross-segment match spanning key and value.
      controller.search('primary : "#4F4');
      await tester.pumpAndSettle();
      expect(
        highlightedTexts(primaryRichText().text).join(),
        'primary : "#4F4',
      );
    },
  );

  testWidgets('bracketless tree guides in filter-to-matches mode compute continuation from visible '
      'rows', (tester) async {
    final document = JsonDocumentController()
      ..loadValue({
        'alpha': {'keep': 1, 'drop': 2},
        'bravo': 3,
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    controller.filterToMatches = true;
    controller.search('keep');

    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          style: const JsonEditorStyle(
            guides: JsonEditorGuideStyle(layout: JsonEditorGuideLayout.tree),
          ),
          options: const JsonTreeOptions(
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

    final alpha = painterFor(find.textContaining('alpha :').first);
    expect(alpha.guideContinues, [false]);
    final keep = painterFor(find.textContaining('keep :').first);
    expect(keep.guideContinues, [false, false]);
  });

  testWidgets('rootLabel customizes root display, footer breadcrumb, and a11y', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });

    // Default bracketless expanded root shows '$' fallback.
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          style: const JsonEditorStyle(),
          options: const JsonTreeOptions(
            format: JsonTreeFormat(showBrackets: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(JsonTreeRow).first,
        matching: find.text(r'$'),
      ),
      findsOneWidget,
    );

    // Explicit rootLabel shows "root : {" with brackets, footer, and semantics.
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          style: const JsonEditorStyle(),
          options: const JsonTreeOptions(
            format: JsonTreeFormat(rootLabel: 'root'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(JsonTreeRow).first,
        matching: find.textContaining('root : {'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(JsonTreeStatusBar),
        matching: find.text('root'),
      ),
      findsOneWidget,
    );
    final rootSemantics = tester
        .getSemantics(find.textContaining('root : {').first)
        .getSemanticsData();
    expect(rootSemantics.label, contains('root'));

    // Explicit rootLabel without brackets shows "root" without separator.
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          style: const JsonEditorStyle(),
          options: const JsonTreeOptions(
            format: JsonTreeFormat(showBrackets: false, rootLabel: 'root'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(JsonTreeRow).first,
        matching: find.text('root'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'JsonEditorStringsDelegate.byLocale switches UI and search strings on locale change',
    (tester) async {
      final circular = <String, Object?>{};
      circular['self'] = circular;
      final document = JsonDocumentController()..loadValue(circular);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      const spanish = JsonEditorStrings(
        circularReference: '[Referencia circular]',
        searchHint: 'Buscar clave o valor…',
        caseSensitive: 'Sensible a mayúsculas',
      );
      final delegate = JsonEditorStringsDelegate.byLocale(
        (locale) =>
            locale.languageCode == 'es' ? spanish : JsonEditorStrings.defaults,
        supportedLocales: const [Locale('en'), Locale('es')],
      );
      expect(delegate.isSupported(const Locale('fr')), isFalse);
      expect(delegate.isSupported(const Locale('es', 'MX')), isTrue);

      Widget buildApp(Locale locale) => MaterialApp(
        home: Builder(
          builder: (context) => Localizations.override(
            context: context,
            locale: locale,
            delegates: [delegate, const _AnyLocaleMaterialDelegate()],
            child: Scaffold(
              body: JsonTree.controlled(
                document: controller.documentController,
                session: controller,
                showSearchBar: true,
                initiallySearchVisible: true,
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildApp(const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.textContaining('[Circular Reference]'), findsOneWidget);
      expect(find.text('Search key or value…'), findsOneWidget);

      await tester.pumpWidget(buildApp(const Locale('es')));
      await tester.pumpAndSettle();
      expect(find.textContaining('[Referencia circular]'), findsOneWidget);
      expect(find.text('Buscar clave o valor…'), findsOneWidget);

      controller.search('Referencia');
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 1);
    },
  );

  testWidgets(
    'enableTextSelection excludes chrome and a11y semantics remain clean',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue({
          'user': {'name': 'Ada'},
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
            style: const JsonEditorStyle(
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: const JsonTreeOptions(
              enableSelection: true,
              enableTextSelection: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final disabledContainer = find.byWidgetPredicate(
        (w) => w is SelectionContainer && w.registrar == null,
      );
      expect(find.byType(SelectionArea), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byTooltip('Select').first,
          matching: disabledContainer,
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.byType(AnimatedRotation).first,
          matching: disabledContainer,
        ),
        findsOneWidget,
      );

      // Select & focus row to verify live-region bar, excluded actions, buttons.
      await tester.tap(find.textContaining('name :'));
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeRowActions), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byType(JsonTreeRowActions),
          matching: disabledContainer,
        ),
        findsOneWidget,
      );

      controller.toggleSelected(controller.document.nodes[2]);
      await tester.pumpAndSettle();
      final barCount = find.descendant(
        of: find.byType(JsonTreeSelectionBar),
        matching: find.text('1 selected'),
      );
      expect(
        tester
            .getSemantics(barCount)
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );

      final breadcrumb = find.descendant(
        of: find.byType(JsonTreeStatusBar),
        matching: find.text('user'),
      );
      expect(
        tester
            .getSemantics(breadcrumb)
            .getSemanticsData()
            .flagsCollection
            .isButton,
        isTrue,
      );

      final caseButton = find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.button == true &&
            w.properties.label == 'Case sensitive',
      );
      expect(caseButton, findsOneWidget);
      expect(
        tester.getSemantics(caseButton).getSemanticsData().label,
        'Case sensitive',
      );
    },
  );

  testWidgets(
    'checkbox indents with row depth, keeps guides, and mirrors in RTL',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue({
          'group': {'child': 1},
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      Widget buildTree({
        TextDirection direction = TextDirection.ltr,
        JsonEditorGuideLayout layout = JsonEditorGuideLayout.code,
      }) {
        return _wrap(
          Directionality(
            textDirection: direction,
            child: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              style: JsonEditorStyle(
                guides: JsonEditorGuideStyle(visible: true, layout: layout),
                selectionIndicator: JsonEditorSelectionIndicator.checkbox,
              ),
              options: const JsonTreeOptions(
                enableSelection: true,
                enableTextSelection: true,
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildTree());
      await tester.pumpAndSettle();

      final checkboxes = find.byTooltip('Select');
      // Root ($), group, child -> 3 data rows; closing brackets omit checkboxes.
      expect(checkboxes, findsNWidgets(3));

      final x0 = tester.getRect(checkboxes.at(0)).left;
      final x1 = tester.getRect(checkboxes.at(1)).left;
      final x2 = tester.getRect(checkboxes.at(2)).left;
      expect(x1 - x0, closeTo(JsonEditorMetrics.defaults.indentWidth, 0.1));
      expect(x2 - x1, closeTo(JsonEditorMetrics.defaults.indentWidth, 0.1));

      // Guides remain active and non-transparent alongside inline checkboxes.
      final painters = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is IndentGuidePainter,
      );
      expect(painters, findsWidgets);
      for (final element in painters.evaluate()) {
        final painter =
            (element.widget as CustomPaint).painter! as IndentGuidePainter;
        expect(painter.color, isNot(Colors.transparent));
      }

      // Checkbox remains excluded from SelectionArea text selection.
      final disabledContainer = find.byWidgetPredicate(
        (w) => w is SelectionContainer && w.registrar == null,
      );
      expect(
        find.ancestor(of: checkboxes.first, matching: disabledContainer),
        findsOneWidget,
      );

      // Tapping inline checkbox selects the nested node without collapsing its parent.
      await tester.tap(checkboxes.at(2));
      await tester.pumpAndSettle();
      expect(controller.selectedNodes.map((n) => n.key), ['child']);
      expect(find.byIcon(Icons.indeterminate_check_box), findsWidgets);

      // Works in tree guide layout too.
      await tester.pumpWidget(buildTree(layout: JsonEditorGuideLayout.tree));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // RTL reverses horizontal progression of inline checkboxes.
      await tester.pumpWidget(buildTree(direction: TextDirection.rtl));
      await tester.pumpAndSettle();
      final rtlCheckboxes = find.byTooltip('Select');
      final rx0 = tester.getRect(rtlCheckboxes.at(0)).right;
      final rx1 = tester.getRect(rtlCheckboxes.at(1)).right;
      expect(rx0 - rx1, closeTo(JsonEditorMetrics.defaults.indentWidth, 0.1));
    },
  );

  testWidgets(
    'xs and lg metrics scale rows, checkboxes, actions, search bar, selection bar, and footer',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'alpha': 1, 'beta': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      controller.toggleSelected(
        controller.document.nodes.firstWhere((n) => n.key == 'alpha'),
      );

      Future<
        ({
          double rowHeight,
          Size checkboxSize,
          double checkboxIconSize,
          double actionIconSize,
          double searchHeight,
          double selectionBarHeight,
          double footerHeight,
        })
      >
      measure(JsonEditorStyle style) async {
        await tester.pumpWidget(
          _wrap(
            SizedBox(
              width: 600,
              height: 400,
              child: JsonTree.controlled(
                document: controller.documentController,
                session: controller,
                showSearchBar: true,
                initiallySearchVisible: true,
                style: style,
                options: const JsonTreeOptions(enableSelection: true),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('beta :'));
        await tester.pumpAndSettle();

        final rowHeight = tester
            .widget<ListView>(find.byType(ListView))
            .itemExtent!;
        final checkboxFinder = find.byTooltip('Select').first;
        final checkboxSize = tester.getSize(checkboxFinder);
        final checkboxIconSize = tester
            .widget<Icon>(
              find.descendant(of: checkboxFinder, matching: find.byType(Icon)),
            )
            .size!;
        final actionIconSize = tester
            .widget<Icon>(
              find
                  .descendant(
                    of: find.byType(JsonTreeRowActions),
                    matching: find.byType(Icon),
                  )
                  .first,
            )
            .size!;
        final searchHeight = tester
            .getSize(find.byType(JsonTreeSearchBar))
            .height;
        final selectionBarHeight = tester
            .getSize(find.byType(JsonTreeSelectionBar))
            .height;
        final footerHeight = tester
            .getSize(find.byType(JsonTreeStatusBar))
            .height;

        return (
          rowHeight: rowHeight,
          checkboxSize: checkboxSize,
          checkboxIconSize: checkboxIconSize,
          actionIconSize: actionIconSize,
          searchHeight: searchHeight,
          selectionBarHeight: selectionBarHeight,
          footerHeight: footerHeight,
        );
      }

      final xs = await measure(
        const JsonEditorStyle(
          metrics: JsonEditorMetrics.xs,
          selectionIndicator: JsonEditorSelectionIndicator.checkbox,
        ),
      );
      final defaults = await measure(
        const JsonEditorStyle(
          metrics: JsonEditorMetrics.defaults,
          selectionIndicator: JsonEditorSelectionIndicator.checkbox,
        ),
      );
      final lg = await measure(
        const JsonEditorStyle(
          metrics: JsonEditorMetrics.lg,
          selectionIndicator: JsonEditorSelectionIndicator.checkbox,
        ),
      );

      expect(xs.rowHeight, lessThan(defaults.rowHeight));
      expect(defaults.rowHeight, lessThan(lg.rowHeight));
      expect(xs.rowHeight, lessThanOrEqualTo(20));

      expect(xs.checkboxSize.width, 18);
      expect(defaults.checkboxSize.width, 24);
      expect(lg.checkboxSize.width, 36);

      expect(xs.checkboxIconSize, lessThan(defaults.checkboxIconSize));
      expect(defaults.checkboxIconSize, lessThan(lg.checkboxIconSize));

      expect(xs.actionIconSize, lessThan(defaults.actionIconSize));
      expect(defaults.actionIconSize, lessThan(lg.actionIconSize));

      expect(xs.searchHeight, lessThan(defaults.searchHeight));
      expect(defaults.searchHeight, lessThan(lg.searchHeight));

      expect(xs.selectionBarHeight, lessThan(defaults.selectionBarHeight));
      expect(defaults.selectionBarHeight, lessThan(lg.selectionBarHeight));

      expect(xs.footerHeight, lessThan(defaults.footerHeight));
      expect(defaults.footerHeight, lessThan(lg.footerHeight));
    },
  );
}

class _AnyLocaleMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _AnyLocaleMaterialDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(
        const DefaultMaterialLocalizations(),
      );

  @override
  bool shouldReload(covariant _AnyLocaleMaterialDelegate old) => false;
}
