import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/controller/expansion_state.dart';

void main() {
  test(
    'expandAll(maxDepth) collapses only collections deeper than the limit',
    () {
      final document = JsonDocument.fromValue({
        'a': {
          'b': {'c': 1},
        },
        'd': 2,
      });
      final state = ExpansionState(document);
      final a = document.nodes.firstWhere((node) => node.key == 'a');
      final b = document.nodes.firstWhere((node) => node.key == 'b');

      state.collapseAll();
      state.expandAll(maxDepth: 1);

      expect(state.isExpanded(a), isTrue);
      expect(state.isCollapsed(b), isTrue);
    },
  );

  test('toggle flips a collection between expanded and collapsed', () {
    final document = JsonDocument.fromValue({
      'a': {'b': 1},
    });
    final state = ExpansionState(document);
    final a = document.nodes.firstWhere((node) => node.key == 'a');

    state.toggle(a);
    expect(state.isCollapsed(a), isTrue);
    state.toggle(a);
    expect(state.isExpanded(a), isTrue);
  });

  test('snapshot and restore round-trip expansion state', () {
    final document = JsonDocument.fromValue({
      'a': {'b': 1},
      'c': {'d': 2},
    });
    final state = ExpansionState(document);
    final a = document.nodes.firstWhere((node) => node.key == 'a');
    final c = document.nodes.firstWhere((node) => node.key == 'c');
    state.setExpanded(a, false);

    final saved = state.snapshot();
    state.expandAll();
    expect(state.isExpanded(a), isTrue);
    expect(state.isExpanded(c), isTrue);

    state.restore(saved);
    expect(state.isCollapsed(a), isTrue);
    expect(state.isExpanded(c), isTrue);
  });
}
