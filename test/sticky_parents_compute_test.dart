import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_sticky_parents.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a header hidden under the sticky region is pinned too', () {
    // Visible rows: 0 `{`, 1 `a: {`, 2 `x: 1`, 3 `b: {`, 4.. b's children.
    final controller = JsonTreeController()
      ..load({
        'a': {
          'x': 1,
          'b': {for (var i = 0; i < 20; i++) 'k$i': i},
        },
      });
    addTearDown(controller.dispose);
    const rowHeight = 20.0;

    // Row 2 is first visible. Pinning only its ancestors (root, a) would
    // cover rows 2-3 and hide b's header while b's children show below.
    final entries = computeStickyParents(
      controller: controller,
      scrollOffset: 2 * rowHeight,
      rowHeight: rowHeight,
      maxParents: 5,
    );

    expect(entries.map((entry) => entry.node.key), [null, 'a', 'b']);
    expect(entries.map((entry) => entry.top), [0, rowHeight, 2 * rowHeight]);
  });

  test('scrolled to the top pins nothing', () {
    final controller = JsonTreeController()
      ..load({
        'a': {'x': 1},
      });
    addTearDown(controller.dispose);
    expect(
      computeStickyParents(
        controller: controller,
        scrollOffset: 0,
        rowHeight: 20,
        maxParents: 5,
      ),
      isEmpty,
    );
  });
}
