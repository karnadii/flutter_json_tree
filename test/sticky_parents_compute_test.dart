import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_sticky_parents.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a header hidden under the sticky region is pinned too', () {
    // Visible rows: 0 `{`, 1 `a: {`, 2 `x: 1`, 3 `b: {`, 4.. b's children.
    final document = JsonDocumentController()
      ..loadValue({
        'a': {
          'x': 1,
          'b': {for (var i = 0; i < 20; i++) 'k$i': i},
        },
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    const rowHeight = 20.0;

    // Row 2 is first visible. Pinning only its ancestors (root, a) would
    // cover rows 2-3 and hide b's header while b's children show below.
    final entries = computeStickyParents(
      controller: controller.engine,
      scrollOffset: 2 * rowHeight,
      rowHeight: rowHeight,
      maxParents: 5,
    );

    expect(entries.map((entry) => entry.node.key), [null, 'a', 'b']);
    expect(entries.map((entry) => entry.top), [0, rowHeight, 2 * rowHeight]);
  });

  test('scrolled to the top pins nothing', () {
    final document = JsonDocumentController()
      ..loadValue({
        'a': {'x': 1},
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    expect(
      computeStickyParents(
        controller: controller.engine,
        scrollOffset: 0,
        rowHeight: 20,
        maxParents: 5,
      ),
      isEmpty,
    );
  });

  test('topPadding shifts the effective scroll offset', () {
    final document = JsonDocumentController()
      ..loadValue({
        'a': {
          'b': {for (var i = 0; i < 10; i++) 'k$i': i},
        },
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    const rowHeight = 20.0;
    const topPadding = 40.0;

    List<String?> keysAt(double offset, {double padding = 0}) =>
        computeStickyParents(
          controller: controller.engine,
          scrollOffset: offset,
          rowHeight: rowHeight,
          maxParents: 5,
          topPadding: padding,
        ).map((entry) => entry.node.key).toList();

    expect(keysAt(topPadding, padding: topPadding), isEmpty);
    expect(keysAt(topPadding * 0.5, padding: topPadding), isEmpty);
    expect(
      keysAt(topPadding + 3 * rowHeight, padding: topPadding),
      keysAt(3 * rowHeight),
    );
    expect(
      keysAt(topPadding + 5.5 * rowHeight, padding: topPadding),
      keysAt(5.5 * rowHeight),
    );
  });

  test('an inner collection exits once fully pushed behind outer rows', () {
    // Rows: 0 `{`, 1 `outer: {`, 2 `inner: [`, 3 `[0]: 1`, 4 `[1]: 2`,
    // 5 `]`, 6 `tail: true`, 7 `}`, 8 `}`.
    final document = JsonDocumentController()
      ..loadValue({
        'outer': {
          'inner': [1, 2],
          'tail': true,
        },
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    const rowHeight = 20.0;

    List<JsonTreeStickyParent> entriesAt(double rows) => computeStickyParents(
      controller: controller.engine,
      scrollOffset: rows * rowHeight,
      rowHeight: rowHeight,
      maxParents: 5,
    );

    final before = entriesAt(3.5);
    final innerSlot = before.indexWhere((entry) => entry.node.key == 'inner');
    expect(innerSlot, greaterThanOrEqualTo(0));
    final inner = before[innerSlot];
    final lastVisible = controller.lastVisibleIndexOfSubtree(inner.node);
    // The row is still partially visible while push is below one row.
    expect(inner.top, lessThan(innerSlot * rowHeight));
    expect(inner.top, greaterThan((innerSlot - 1) * rowHeight));

    // Once push reaches a full row (even with primitive siblings after the
    // collection) the inner sticky is dropped instead of sticking dead.
    final after = entriesAt(lastVisible - innerSlot + 1);
    expect(after.map((entry) => entry.node.key), isNot(contains('inner')));
    expect(after, isNotEmpty);
  });
}
