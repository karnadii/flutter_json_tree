import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../controller/json_tree_engine.dart';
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

/// Returns whether two sticky-parent lists have identical pinned nodes and tops.
@internal
bool sameStickyParents(
  List<JsonTreeStickyParent> a,
  List<JsonTreeStickyParent> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final ea = a[i];
    final eb = b[i];
    if (ea.node.id != eb.node.id ||
        ea.visibleIndex != eb.visibleIndex ||
        ea.top != eb.top) {
      return false;
    }
  }
  return true;
}

/// Returns the number of visible collection ancestors of [node], capped at
/// [maxParents].
///
/// Mirrors the chain [computeStickyParents] pins, so scroll targets can be
/// offset by exactly the sticky region that will cover them.
@internal
int stickyAncestorCount({
  required JsonTreeEngine controller,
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
/// [topPadding] is the tree's top content inset; the offset is measured from
/// the first row, not from the viewport edge.
///
/// Entries are outermost-first. Cost is O(depth log visible) per call:
/// ancestry walks `parentOf`, and each pinned row resolves its visible index
/// and last visible descendant with binary searches. No full traversal runs
/// per scroll frame.
@internal
List<JsonTreeStickyParent> computeStickyParents({
  required JsonTreeEngine controller,
  required double scrollOffset,
  required double rowHeight,
  required int maxParents,
  double topPadding = 0.0,
}) {
  final nodes = controller.visibleNodes;
  if (nodes.isEmpty || maxParents <= 0 || rowHeight <= 0) return const [];
  final effectiveOffset = scrollOffset - topPadding;
  if (effectiveOffset <= 0) return const [];
  final firstVisible = (effectiveOffset / rowHeight).floor().clamp(
    0,
    nodes.length - 1,
  );

  // The pinned rows cover the first rows of the viewport, so the row that
  // decides the chain is the first one *below* the sticky region. Its
  // ancestry depends on how many rows are pinned, so iterate to a fixed
  // point (bounded by maxParents + 1 rounds; on oscillation keep the longer
  // chain so no header is left hidden under the overlay).
  var kept = const <({JsonNode node, int visibleIndex})>[];
  for (var round = 0; round <= maxParents; round++) {
    final target = math.min(firstVisible + kept.length, nodes.length - 1);
    final ancestors = _visibleAncestors(controller, nodes[target], target);
    final next = ancestors.length > maxParents
        ? ancestors.sublist(0, maxParents)
        : ancestors;
    if (next.length == kept.length) {
      kept = next;
      break;
    }
    if (next.length < kept.length && round > 0) break;
    kept = next;
  }
  if (kept.isEmpty) return const [];

  final entries = <JsonTreeStickyParent>[];
  // ancestors is innermost-first; pin the kept entries outermost-first so
  // rows stack downward.
  for (var slot = 0; slot < kept.length; slot++) {
    final item = kept[kept.length - 1 - slot];
    final node = item.node;
    final visibleIndex = item.visibleIndex;
    final lastVisible = controller.lastVisibleIndexOfSubtree(node);
    // The pinned row starts sliding up once the collection's last visible row
    // approaches the pinned slot, and is fully gone one row later.
    final rawPush = effectiveOffset - (lastVisible - slot) * rowHeight;
    // An inner collection whose subtree has fully scrolled behind the outer
    // pinned rows must not leave a dead row stuck at its slot. Deeper slots
    // push at least as far (a parent's last visible row is never above its
    // child's), so everything after this one is gone too.
    if (rawPush >= rowHeight) break;
    final push = rawPush.clamp(0.0, rowHeight);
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

/// Visible collection ancestors of [node], innermost first, pairing each
/// ancestor with its index in the visible list.
List<({JsonNode node, int visibleIndex})> _visibleAncestors(
  JsonTreeEngine controller,
  JsonNode node,
  int targetVisibleIndex,
) {
  final ancestors = <({JsonNode node, int visibleIndex})>[];
  var bound = targetVisibleIndex;
  var parent = controller.document.parentOf(node);
  while (parent != null) {
    if (parent.isCollection) {
      final vis = controller.visibleIndexOfBefore(parent, bound);
      if (vis >= 0) {
        ancestors.add((node: parent, visibleIndex: vis));
        bound = vis;
      }
    }
    parent = controller.document.parentOf(parent);
  }
  return ancestors;
}
