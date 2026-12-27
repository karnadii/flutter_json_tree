import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:flutter_json_tree/src/widgets/row_actions.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {TextDirection direction = TextDirection.ltr}) {
  return MaterialApp(
    home: Scaffold(
      body: Directionality(textDirection: direction, child: child),
    ),
  );
}

Finder _stickyRows() => find.byWidgetPredicate(
  (widget) => widget is JsonTreeRow && widget.isSticky,
);

List<String?> _stickyKeys(WidgetTester tester) => tester
    .widgetList<JsonTreeRow>(_stickyRows())
    .map((row) => row.node.key)
    .toList();

double _rowHeight(WidgetTester tester) =>
    tester.widget<JsonTreeRow>(find.byType(JsonTreeRow).first).rowHeight;

/// Nested objects wrapping an array of item objects.
Object _nested({int levels = 4, int branches = 8}) {
  Object value = {
    'items': List.generate(branches, (i) => {'id': i, 'name': 'item $i'}),
  };
  for (var level = levels; level >= 1; level--) {
    value = {'level$level': value};
  }
  return value;
}

class _Harness {
  _Harness(this.controller, this.vertical);

  final JsonTreeSession controller;
  final ScrollController vertical;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  bool showStickyParents = false,
  int maxStickyParents = 5,
  bool enableSelection = false,
  TextDirection direction = TextDirection.ltr,
  Object? data,
  JsonTreeValueOverflow valueOverflow = JsonTreeValueOverflow.ellipsis,
  JsonEditorRowActionsVisibility rowActionsVisibility =
      JsonEditorRowActionsVisibility.hoverOrFocus,
  EdgeInsetsGeometry? padding,
  double height = 560,
}) async {
  tester.view.physicalSize = Size(500, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final document = JsonDocumentController()..loadValue(data ?? _nested());
  final controller = JsonTreeSession(document: document);
  final vertical = ScrollController();
  addTearDown(() {
    controller.dispose();
    document.dispose();
    vertical.dispose();
  });
  await tester.pumpWidget(
    _wrap(
      JsonTree.controlled(
        document: controller.documentController,
        session: controller,
        options: JsonTreeOptions(
          showStickyParents: showStickyParents,
          maxStickyParents: maxStickyParents,
          enableSelection: enableSelection,
          scrollController: vertical,
          valueOverflow: valueOverflow,
          rowActionsVisibility: rowActionsVisibility,
          padding: padding,
        ),
      ),
      direction: direction,
    ),
  );
  await tester.pumpAndSettle();
  return _Harness(controller, vertical);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('sticky parents are disabled by default', (tester) async {
    final harness = await _pump(tester);
    final index = harness.controller.visibleIndexOf(
      harness.controller.document.nodes.firstWhere((node) => node.key == 'id'),
    );
    harness.vertical.jumpTo(index * _rowHeight(tester));
    await tester.pumpAndSettle();

    expect(_stickyRows(), findsNothing);
    expect(find.byKey(const ValueKey('jsonTreeStickyParents')), findsNothing);
  });

  testWidgets('sticky rows show ancestors outermost-first', (tester) async {
    final harness = await _pump(tester, showStickyParents: true);
    final target = harness.controller.document.nodes.firstWhere(
      (node) => node.key == 'id' && node.value == 2,
    );
    final index = harness.controller.visibleIndexOf(target);
    harness.vertical.jumpTo(index * _rowHeight(tester));
    await tester.pumpAndSettle();

    expect(_stickyKeys(tester), ['level2', 'level3', 'level4', 'items', null]);
    final tops = _stickyRows()
        .evaluate()
        .map((element) => tester.getRect(find.byWidget(element.widget)).top)
        .toList();
    for (var i = 1; i < tops.length; i++) {
      // Pushed rows may collapse onto the row above, but never above it.
      expect(tops[i], greaterThanOrEqualTo(tops[i - 1]));
    }
  });

  testWidgets('maxStickyParents keeps the innermost ancestors', (tester) async {
    final harness = await _pump(
      tester,
      showStickyParents: true,
      maxStickyParents: 2,
    );
    final target = harness.controller.document.nodes.firstWhere(
      (node) => node.key == 'id' && node.value == 2,
    );
    final index = harness.controller.visibleIndexOf(target);
    harness.vertical.jumpTo(index * _rowHeight(tester));
    await tester.pumpAndSettle();

    expect(_stickyKeys(tester), ['items', null]);
  });

  testWidgets('sticky row slides up as its closing bracket approaches', (
    tester,
  ) async {
    // Low enough that the list can scroll that far.
    final harness = await _pump(tester, showStickyParents: true, height: 480);
    final rowHeight = _rowHeight(tester);
    final items = harness.controller.document.nodes.firstWhere(
      (node) => node.key == 'items',
    );
    final closing = harness.controller.document.nodeById(
      JsonNodeId(items.subtreeEndIndex),
    )!;
    final closeIndex = harness.controller.visibleIndexOf(closing);
    expect(closeIndex, greaterThan(0));

    // Before the push-up window the sticky row sits in its slot.
    harness.vertical.jumpTo((closeIndex - 6) * rowHeight);
    await tester.pumpAndSettle();
    final slot = _stickyKeys(tester).indexOf('items');
    expect(slot, greaterThan(0));
    var sticky = tester.getRect(
      find.byWidgetPredicate(
        (widget) => widget is JsonTreeRow && widget.node.id == items.id,
      ),
    );
    final toolbarHeight = tester.getSize(find.byType(JsonEditorToolbar)).height;
    expect(sticky.top, closeTo(toolbarHeight + slot * rowHeight, 0.5));

    // A couple of rows before the closing bracket reaches the top, the pinned
    // row has started sliding up by half a row.
    harness.vertical.jumpTo((closeIndex - 2.5) * rowHeight);
    await tester.pumpAndSettle();
    sticky = tester.getRect(
      find.byWidgetPredicate(
        (widget) => widget is JsonTreeRow && widget.node.id == items.id,
      ),
    );
    expect(sticky.top, lessThan(toolbarHeight + slot * rowHeight));
    expect(
      sticky.top,
      greaterThanOrEqualTo(toolbarHeight + (slot - 1) * rowHeight - 0.5),
    );

    // Once its push reaches a full row the inner sticky exits instead of
    // sitting dead on top of the row above it.
    harness.vertical.jumpTo((closeIndex - 0.5) * rowHeight);
    await tester.pumpAndSettle();
    expect(_stickyKeys(tester), isNot(contains('items')));
  });

  testWidgets('tapping a sticky row scrolls below the remaining stickies and '
      'focuses the real row', (tester) async {
    final harness = await _pump(tester, showStickyParents: true);
    final rowHeight = _rowHeight(tester);
    harness.vertical.jumpTo(30 * rowHeight);
    await tester.pumpAndSettle();

    final sticky = _stickyRows().evaluate().last.widget as JsonTreeRow;
    final target = sticky.node;
    final index = harness.controller.visibleIndexOf(target);
    await tester.tap(find.byWidget(sticky));
    await tester.pumpAndSettle();

    expect(harness.vertical.offset, lessThan(index * rowHeight));
    final realRow = find.byWidgetPredicate(
      (widget) =>
          widget is JsonTreeRow &&
          !widget.isSticky &&
          widget.node.id == target.id,
    );
    expect(realRow, findsOneWidget);
    expect(tester.widget<JsonTreeRow>(realRow).focusNode!.hasFocus, isTrue);
    final overlay = tester.getRect(
      find.byKey(const ValueKey('jsonTreeStickyParents')),
    );
    expect(
      tester.getRect(realRow).top,
      greaterThanOrEqualTo(overlay.bottom - 2),
    );
  });

  testWidgets('collapsing from a sticky chevron keeps the collection in view', (
    tester,
  ) async {
    final harness = await _pump(tester, showStickyParents: true);
    final rowHeight = _rowHeight(tester);
    harness.vertical.jumpTo(120 * rowHeight);
    await tester.pumpAndSettle();

    final sticky = _stickyRows().evaluate().first.widget as JsonTreeRow;
    final target = sticky.node;
    final chevron = find.descendant(
      of: find.byWidget(sticky),
      matching: find.byType(Icon),
    );
    await tester.tap(chevron.first);
    await tester.pumpAndSettle();

    expect(harness.controller.isExpanded(target), isFalse);
    final index = harness.controller.visibleIndexOf(target);
    expect(index, greaterThanOrEqualTo(0));
    expect(harness.vertical.offset, lessThanOrEqualTo(index * rowHeight));
  });

  testWidgets('a low viewport pins fewer rows', (tester) async {
    final harness = await _pump(tester, showStickyParents: true, height: 400);
    final target = harness.controller.document.nodes.firstWhere(
      (node) => node.key == 'id' && node.value == 2,
    );
    harness.controller.revealNode(target);
    await tester.pumpAndSettle();
    final rowHeight = _rowHeight(tester);
    final viewport = harness.vertical.position.viewportDimension;
    expect(viewport, lessThan(rowHeight * 6));
    expect(_stickyKeys(tester), hasLength(3));

    await tester.pumpWidget(const SizedBox());
    final low = await _pump(tester, showStickyParents: true, height: 200);
    low.vertical.jumpTo(rowHeight * 12);
    await tester.pumpAndSettle();
    expect(_stickyRows(), findsNothing);
  });

  testWidgets('revealing a match lands below the sticky region', (
    tester,
  ) async {
    final harness = await _pump(tester, showStickyParents: true);
    expect(
      harness.controller.revealJsonPath(
        r'$.level1.level2.level3.level4.items[6].name',
      ),
      isTrue,
    );
    await tester.pumpAndSettle();

    final target = harness.controller.queryFirstJsonPath(
      r'$.level1.level2.level3.level4.items[6].name',
    )!;
    final realRow = find.byWidgetPredicate(
      (widget) =>
          widget is JsonTreeRow &&
          !widget.isSticky &&
          widget.node.id == target.id,
    );
    expect(realRow, findsOneWidget);
    final overlay = tester.getRect(
      find.byKey(const ValueKey('jsonTreeStickyParents')),
    );
    expect(
      tester.getRect(realRow).top,
      greaterThanOrEqualTo(overlay.bottom - 2),
    );
  });

  testWidgets('sticky ancestry follows filtered visible rows', (tester) async {
    final harness = await _pump(tester, showStickyParents: true);
    harness.controller.search('item 3');
    harness.controller.filterToMatches = true;
    await tester.pumpAndSettle();

    final matchIndex = harness.controller.visibleMatchIndices.last;
    harness.vertical.jumpTo(matchIndex * _rowHeight(tester));
    await tester.pumpAndSettle();

    final stickyNodes = tester
        .widgetList<JsonTreeRow>(_stickyRows())
        .map((row) => row.node);
    expect(stickyNodes, isNotEmpty);
    for (final node in stickyNodes) {
      expect(harness.controller.visibleIndexOf(node), greaterThanOrEqualTo(0));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('sticky rows work in RTL', (tester) async {
    final harness = await _pump(
      tester,
      showStickyParents: true,
      direction: TextDirection.rtl,
    );
    final rowHeight = _rowHeight(tester);
    harness.vertical.jumpTo(120 * rowHeight);
    await tester.pumpAndSettle();

    expect(_stickyRows(), findsWidgets);
    for (final element in _stickyRows().evaluate()) {
      final rect = tester.getRect(find.byWidget(element.widget));
      expect(rect.right, lessThanOrEqualTo(500.5));
      expect(rect.left, greaterThanOrEqualTo(-0.5));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('sticky copies are excluded from semantics', (tester) async {
    final harness = await _pump(tester, showStickyParents: true);
    final rowHeight = _rowHeight(tester);
    harness.vertical.jumpTo(120 * rowHeight);
    await tester.pumpAndSettle();

    expect(_stickyRows(), findsWidgets);
    expect(
      find.ancestor(
        of: _stickyRows().first,
        matching: find.byType(ExcludeSemantics),
      ),
      findsWidgets,
    );
    // The pinned ancestor's label exists only in the excluded copy.
    expect(find.bySemanticsLabel(RegExp('level1')), findsNothing);
  });

  testWidgets('sticky rows keep selection and match chrome', (tester) async {
    final harness = await _pump(
      tester,
      showStickyParents: true,
      enableSelection: true,
    );
    final rowHeight = _rowHeight(tester);
    harness.vertical.jumpTo(120 * rowHeight);
    await tester.pumpAndSettle();

    final sticky = _stickyRows().evaluate().last.widget as JsonTreeRow;
    harness.controller.setSelected(sticky.node, true);
    await tester.pumpAndSettle();
    final updated = tester
        .widgetList<JsonTreeRow>(_stickyRows())
        .firstWhere((row) => row.node.id == sticky.node.id);
    expect(updated.isRowSelected, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pushed sticky row never paints over the row above it', (
    tester,
  ) async {
    final harness = await _pump(
      tester,
      showStickyParents: true,
      data: {
        'outer': {
          'inner': [1, 2, 3],
          'tail': true,
        },
        // Tall enough that the viewport can actually scroll to the exit
        // window of `inner`.
        'filler': List.generate(30, (i) => i),
      },
    );
    final rowHeight = _rowHeight(tester);
    // Half a row into the inner collection's exit window: it is sliding up
    // under `outer`.
    harness.vertical.jumpTo(4.5 * rowHeight);
    await tester.pumpAndSettle();

    final rows = tester.widgetList<JsonTreeRow>(_stickyRows()).toList();
    expect(rows.length, greaterThanOrEqualTo(3));
    final clips = <Rect>[];
    for (final row in rows) {
      final clip = find
          .ancestor(of: find.byWidget(row), matching: find.byType(ClipRect))
          .first;
      clips.add(tester.getRect(clip));
    }
    final inner = clips.last;
    expect(inner.height, lessThan(rowHeight));
    for (var i = 1; i < clips.length; i++) {
      expect(
        clips[i].top,
        greaterThanOrEqualTo(clips[i - 1].bottom - 0.01),
        reason: 'sticky slot $i must start at or below slot ${i - 1}',
      );
    }
    expect(tester.takeException(), isNull);
  });

  for (final direction in TextDirection.values) {
    testWidgets(
      'sticky row actions stay inside the viewport in ${direction.name} '
      'scroll mode',
      (tester) async {
        Object deep = 'a very long leaf value that overflows the viewport';
        for (var i = 0; i < 16; i++) {
          deep = {'level$i': deep};
        }
        final harness = await _pump(
          tester,
          showStickyParents: true,
          maxStickyParents: 3,
          direction: direction,
          data: deep,
          valueOverflow: JsonTreeValueOverflow.scroll,
          rowActionsVisibility: JsonEditorRowActionsVisibility.always,
        );
        final rowHeight = _rowHeight(tester);
        harness.vertical.jumpTo(5 * rowHeight);
        await tester.pumpAndSettle();

        expect(_stickyRows(), findsWidgets);
        final actions = find.descendant(
          of: _stickyRows(),
          matching: find.byType(JsonTreeRowActions),
        );
        expect(actions, findsWidgets);
        for (final element in actions.evaluate()) {
          final rect = tester.getRect(find.byWidget(element.widget));
          expect(rect.left, greaterThanOrEqualTo(-0.5));
          expect(rect.right, lessThanOrEqualTo(500.5));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
