// ignore_for_file: unnecessary_underscores
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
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

Future<void> _sendCtrlF(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await tester.pumpAndSettle();
}

Future<void> _pumpBar(
  WidgetTester tester,
  Widget bar, {
  required double width,
  required TextDirection direction,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: direction,
        child: Scaffold(
          body: Center(
            child: SizedBox(width: width, child: bar),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('custom search field receives details.focusNode and close', (
    tester,
  ) async {
    final document = JsonDocumentController()..load({'a': 1});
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
            searchBarBuilder: (context, details, defaultSearchBar) => Focus(
              onKeyEvent: (node, event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.escape) {
                  details.close?.call();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(focusNode: details.focusNode),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);

    // Focus a row so the tree receives the shortcut.
    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();
    await _sendCtrlF(tester);

    expect(find.byType(TextField), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode, isNotNull);
    expect(field.focusNode!.hasFocus, isTrue);

    // Escape reaches the custom widget, which closes through details.close.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets(
    'searchBarBuilder is skipped while hidden and can wrap the default bar',
    (tester) async {
      final document = JsonDocumentController()..load({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var calls = 0;

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: JsonTreeOptions(
              searchBarBuilder: (context, details, defaultSearchBar) {
                calls++;
                return Row(
                  children: [
                    Expanded(child: defaultSearchBar),
                    const Icon(Icons.star),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            showSearchBar: true,
            options: JsonTreeOptions(
              searchBarBuilder: (context, details, defaultSearchBar) {
                calls++;
                return Row(
                  children: [
                    Expanded(child: defaultSearchBar),
                    const Icon(Icons.star),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.byType(JsonTreeSearchBar), findsOneWidget);
      expect(find.byIcon(Icons.star), findsOneWidget);
    },
  );

  testWidgets('selectionBarBuilder gets working actions and a live count, '
      'and is hidden with showSelectionBar: false', (tester) async {
    final writes = <String>[];
    _mockClipboard(writes);
    final document = JsonDocumentController()..load({'alpha': 1, 'beta': 2});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    var calls = 0;

    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          options: JsonTreeOptions(
            enableSelection: true,
            selectionBarBuilder: (context, details, defaultSelectionBar) {
              calls++;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('count ${details.selectionCount}'),
                  TextButton(
                    onPressed: details.selectAll,
                    child: const Text('ALL'),
                  ),
                  TextButton(
                    onPressed: details.copySelection,
                    child: const Text('COPY'),
                  ),
                  TextButton(
                    onPressed: details.clearSelection,
                    child: const Text('CLEAR'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.textContaining('count'), findsNothing);

    controller.toggleSelected(controller.document.nodes[1]);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('count 1'), findsOneWidget);

    await tester.tap(find.text('ALL'));
    await tester.pumpAndSettle();
    expect(controller.isSelected(controller.document.nodes[2]), isTrue);

    await tester.tap(find.text('COPY'));
    await tester.pumpAndSettle();
    expect(writes, isNotEmpty);

    await tester.tap(find.text('CLEAR'));
    await tester.pumpAndSettle();
    expect(controller.hasSelection, isFalse);
    expect(find.textContaining('count'), findsNothing);

    // With showSelectionBar: false the slot stays hidden even when a row is
    // selected, and the builder is never called.
    controller.toggleSelected(controller.document.nodes[1]);
    await tester.pumpAndSettle();
    final callsBefore = calls;
    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          options: JsonTreeOptions(
            enableSelection: true,
            showSelectionBar: false,
            selectionBarBuilder: (context, details, defaultSelectionBar) {
              calls++;
              return const Text('CUSTOM');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, callsBefore);
    expect(find.text('CUSTOM'), findsNothing);
  });

  testWidgets('footerBuilder rebuilds when focus moves and respects '
      'showFooter', (tester) async {
    final document = JsonDocumentController()..load({'a': 1, 'b': 2});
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
            showFooter: true,
            footerBuilder: (context, details, defaultFooter) =>
                Text('FOCUS ${details.focusedNode?.key ?? 'none'}'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('FOCUS none'), findsOneWidget);

    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();
    expect(find.text('FOCUS a'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('FOCUS b'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: controller.documentController,
          session: controller,
          options: JsonTreeOptions(
            showFooter: false,
            footerBuilder: (context, details, defaultFooter) =>
                const Text('FOCUS hidden'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('FOCUS hidden'), findsNothing);
  });

  testWidgets('noMatchesBuilder receives the active query', (tester) async {
    final document = JsonDocumentController()..load({'needle': 1});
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
            noMatchesBuilder: (context, query) => Text('NONE for $query'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    controller.filterToMatches = true;
    controller.search('zzz');
    await tester.pumpAndSettle();
    expect(find.text('NONE for zzz'), findsOneWidget);
  });

  testWidgets('trailing widgets render in every bar, wide and narrow, in '
      'both text directions', (tester) async {
    final document = JsonDocumentController()..load({'a': 1, 'b': 2});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    controller.toggleSelected(controller.document.nodes[1]);

    for (final direction in TextDirection.values) {
      for (final width in [320.0, 800.0]) {
        await _pumpBar(
          tester,
          JsonTreeSearchBar(
            session: controller,
            trailing: const [
              Icon(Icons.star, key: ValueKey('search-trailing')),
            ],
          ),
          width: width,
          direction: direction,
        );
        expect(find.byKey(const ValueKey('search-trailing')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await _pumpBar(
          tester,
          JsonTreeSelectionBar(
            session: controller,
            onCopySelection: () {},
            onSelectAll: () {},
            onClearSelection: () {},
            trailing: const [
              Icon(Icons.star, key: ValueKey('selection-trailing')),
            ],
          ),
          width: width,
          direction: direction,
        );
        expect(
          find.byKey(const ValueKey('selection-trailing')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await _pumpBar(
          tester,
          JsonTreeFooter(
            session: controller,
            node: controller.document.nodes[1],
            enableSelection: true,
            onCopySelection: () {},
            onClearSelection: () {},
            trailing: const [
              Icon(Icons.star, key: ValueKey('footer-trailing')),
            ],
          ),
          width: width,
          direction: direction,
        );
        expect(find.byKey(const ValueKey('footer-trailing')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('rowActionsVisibility.always shows actions without hover', (
    tester,
  ) async {
    final document = JsonDocumentController()..load({'a': 1});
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
    expect(find.byTooltip('Copy Value'), findsNothing);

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
    // Root open row is a collection, `a` is a value, and the closing row has
    // no actions.
    expect(find.byTooltip('Copy JSON'), findsOneWidget);
    expect(find.byTooltip('Copy Value'), findsOneWidget);
    expect(find.byTooltip('Copy JSON Path'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('selectOnRowTap selects on tap without expanding, chevron '
      'still expands', (tester) async {
    final tapped = <String>[];
    final document = JsonDocumentController()
      ..load({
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
          options: JsonTreeOptions(
            enableSelection: true,
            selectOnRowTap: true,
            onNodeTap: (node) => tapped.add(node.key ?? node.kind.name),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final nodeA = controller.document.nodes.firstWhere((n) => n.key == 'a');
    controller.setExpanded(nodeA, false);
    await tester.pumpAndSettle();
    expect(controller.isExpanded(nodeA), isFalse);

    await tester.tap(find.textContaining('a :'));
    await tester.pumpAndSettle();
    expect(controller.isSelected(nodeA), isTrue);
    expect(controller.isExpanded(nodeA), isFalse);
    expect(tapped, ['a']);

    final rowA = find.ancestor(
      of: find.textContaining('a :'),
      matching: find.byType(JsonTreeRow),
    );
    await tester.tap(
      find.descendant(of: rowA, matching: find.byIcon(Icons.chevron_right)),
    );
    await tester.pumpAndSettle();
    expect(controller.isExpanded(nodeA), isTrue);
    expect(find.textContaining('x :'), findsOneWidget);
  });

  testWidgets('JsonEditorIcons.clearSelection is used by bars and included in '
      'copyWith and equality', (tester) async {
    const icons = JsonEditorIcons();
    expect(icons.clearSelection, Icons.clear);

    final custom = icons.copyWith(clearSelection: Icons.delete_forever);
    expect(custom.clearSelection, Icons.delete_forever);
    expect(custom, isNot(icons));
    expect(custom.copyWith(clearSelection: Icons.clear), icons);
    expect(icons.hashCode, const JsonEditorIcons().hashCode);

    final document = JsonDocumentController()..load({'a': 1});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    controller.toggleSelected(controller.document.nodes[1]);

    await _pumpBar(
      tester,
      JsonTreeSelectionBar(
        session: controller,
        onCopySelection: () {},
        onClearSelection: () {},
        style: JsonEditorStyle(icons: custom),
      ),
      width: 800,
      direction: TextDirection.ltr,
    );
    expect(find.byIcon(Icons.delete_forever), findsOneWidget);

    await _pumpBar(
      tester,
      JsonTreeFooter(
        session: controller,
        node: controller.document.nodes[1],
        enableSelection: true,
        onClearSelection: () {},
        style: JsonEditorStyle(icons: custom),
      ),
      width: 800,
      direction: TextDirection.ltr,
    );
    expect(find.byIcon(Icons.delete_forever), findsOneWidget);
  });
}
