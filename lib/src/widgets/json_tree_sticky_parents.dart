import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_node.dart';

/// A pinned ancestor row rendered above the viewport.
@internal
class JsonTreeStickyParent {
  const JsonTreeStickyParent({
    required this.node,
    required this.visibleIndex,
    required this.top,
  });

  /// The pinned collection.
  final JsonNode node;

  /// Index of [node] among the controller's visible rows.
  final int visibleIndex;

  /// Vertical offset from the top of the sticky region.
  ///
  /// Negative while the collection's last row pushes the pinned row up.
  final double top;
}

/// Returns the number of visible collection ancestors of [node], capped at
/// [maxParents].
///
/// Mirrors the chain [computeStickyParents] pins, so scroll targets can be
/// offset by exactly the sticky region that will cover them.
@internal
int stickyAncestorCount({
  required JsonTreeController controller,
  required JsonNode node,
  required int maxParents,
}) {
  if (maxParents <= 0) return 0;
  var count = 0;
  var parent = controller.document.parentOf(node);
  while (parent != null) {
    if (parent.isCollection && controller.visibleIndexOf(parent) >= 0) {
      count++;
    }
    parent = controller.document.parentOf(parent);
  }
  return math.min(count, maxParents);
}

/// Computes the sticky ancestor chain for [scrollOffset].
///
/// Entries are outermost-first. Cost is O(depth log visible) per call:
/// ancestry walks `parentOf`, and each pinned row resolves its visible index
/// and last visible descendant with binary searches. No full traversal runs
/// per scroll frame.
@internal
List<JsonTreeStickyParent> computeStickyParents({
  required JsonTreeController controller,
  required double scrollOffset,
  required double rowHeight,
  required int maxParents,
}) {
  final nodes = controller.visibleNodes;
  if (nodes.isEmpty || maxParents <= 0 || rowHeight <= 0) return const [];
  final firstVisible = (scrollOffset / rowHeight).floor().clamp(
    0,
    nodes.length - 1,
  );

  // Innermost-first ancestry of the first visible row, restricted to rows the
  // current filter actually shows.
  final ancestors = <JsonNode>[];
  var parent = controller.document.parentOf(nodes[firstVisible]);
  while (parent != null) {
    if (parent.isCollection && controller.visibleIndexOf(parent) >= 0) {
      ancestors.add(parent);
    }
    parent = controller.document.parentOf(parent);
  }
  if (ancestors.isEmpty) return const [];

  final kept = ancestors.length > maxParents
      ? ancestors.sublist(0, maxParents)
      : ancestors;
  final entries = <JsonTreeStickyParent>[];
  // ancestors is innermost-first; pin the kept entries outermost-first so
  // rows stack downward.
  for (var slot = 0; slot < kept.length; slot++) {
    final node = kept[kept.length - 1 - slot];
    final visibleIndex = controller.visibleIndexOf(node);
    final lastVisible = controller.lastVisibleIndexOfSubtree(node);
    // The pinned row starts sliding up once the collection's last visible row
    // approaches the pinned slot, and is fully gone one row later.
    final push = (scrollOffset - (lastVisible - slot) * rowHeight).clamp(
      0.0,
      rowHeight,
    );
    entries.add(
      JsonTreeStickyParent(
        node: node,
        visibleIndex: visibleIndex,
        top: slot * rowHeight - push,
      ),
    );
  }
  return entries;
}
