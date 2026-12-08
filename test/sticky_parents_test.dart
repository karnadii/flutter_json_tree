import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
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

  final JsonTreeController controller;
  final ScrollController vertical;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  bool showStickyParents = false,
  int maxStickyParents = 5,
  bool enableSelection = false,
  TextDirection direction = TextDirection.ltr,
  Object? data,
}) async {
  tester.view.physicalSize = const Size(500, 400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = JsonTreeController()..load(data ?? _nested());
  final vertical = ScrollController();
  addTearDown(() {
    controller.dispose();
    vertical.dispose();
  });
  await tester.pumpWidget(
    _wrap(
      JsonTree.controlled(
        controller: controller,
        showStickyParents: showStickyParents,
        maxStickyParents: maxStickyParents,
        enableSelection: enableSelection,
        scrollController: vertical,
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
    final harness = await _pump(tester, showStickyParents: true);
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
    expect(sticky.top, closeTo(slot * rowHeight, 0.5));

    // Half a row before the closing bracket reaches the top, the pinned row
    // has slid up by half a row.
    harness.vertical.jumpTo((closeIndex - 0.5) * rowHeight);
    await tester.pumpAndSettle();
    sticky = tester.getRect(
      find.byWidgetPredicate(
        (widget) => widget is JsonTreeRow && widget.node.id == items.id,
      ),
    );
    expect(sticky.top, lessThan(slot * rowHeight));
    expect(sticky.top, greaterThanOrEqualTo((slot - 1) * rowHeight - 0.5));
  });

  testWidgets('tapping a sticky row scrolls below the remaining stickies and '
      'focuses the real row', (tester) async {
    final harness = await _pump(tester, showStickyParents: true);
    final rowHeight = _rowHeight(tester);
    harness.vertical.jumpTo(120 * rowHeight);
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
      greaterThanOrEqualTo(overlay.bottom - 1),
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
      greaterThanOrEqualTo(overlay.bottom - 1),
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
}
