import 'package:meta/meta.dart';

import 'json_diff.dart';
import 'json_document.dart';
import 'json_node.dart';

/// Nodes to point out in every view of a document, for example the
/// differences from another document.
///
/// Set it on `JsonDocumentController.marks`. `JsonCompareController` does so
/// for two documents:
///
/// ```dart
/// controller.marks = JsonNodeMarks({node.id: JsonDiffKind.changed});
/// ```
@immutable
final class JsonNodeMarks {
  /// Marks [nodes], with [current] standing out.
  const JsonNodeMarks(this.nodes, {this.current});

  /// The marks for one side of [diff], with the entry at [currentIndex]
  /// standing out.
  ///
  /// Added nodes are only on the right side ([isRight]), removed nodes only
  /// on the left.
  factory JsonNodeMarks.fromDiff(
    JsonDiff diff, {
    required bool isRight,
    int currentIndex = -1,
  }) {
    JsonNode? side(JsonDiffEntry entry) => isRight ? entry.right : entry.left;
    final nodes = {
      for (final entry in diff.entries)
        if (side(entry) case final node?) node.id: entry.kind,
    };
    if (nodes.isEmpty) return none;
    return JsonNodeMarks(
      nodes,
      current: currentIndex >= 0 && currentIndex < diff.entries.length
          ? side(diff.entries[currentIndex])?.id
          : null,
    );
  }

  /// No marks.
  static const JsonNodeMarks none = JsonNodeMarks({});

  /// What to show for each node. A marked object or array includes
  /// everything in it. Ids that are not in the document are ignored.
  final Map<JsonNodeId, JsonDiffKind> nodes;

  /// The marked node that stands out, or `null`.
  final JsonNodeId? current;

  /// Whether nothing is marked.
  bool get isEmpty => nodes.isEmpty;
}

/// How a view shows one node.
@internal
typedef JsonNodeMark = ({
  /// The mark of the node or of a collection around it.
  JsonDiffKind? kind,

  /// Whether it belongs to the current mark.
  bool isCurrent,

  /// Whether the node is not marked, but something inside it is.
  bool hasInside,
});

/// Answers how to show a node, for one document and its marks.
@internal
final class JsonMarkIndex {
  /// Creates the index for [marks] in [document].
  JsonMarkIndex(this.document, this.marks);

  /// The marked document.
  final JsonDocument document;

  /// Its marks.
  final JsonNodeMarks marks;

  /// Nothing to show.
  static const JsonNodeMark unmarked = (
    kind: null,
    isCurrent: false,
    hasInside: false,
  );

  /// Flat indices of the marked nodes, in order.
  late final List<int> _positions = [
    for (final id in marks.nodes.keys) ?document.nodeById(id)?.flatIndex,
  ]..sort();

  /// The marked nodes that are in the document, from top to bottom.
  Iterable<(JsonNode, JsonDiffKind, bool)> get nodes sync* {
    for (final position in _positions) {
      final node = document.nodes[position];
      yield (node, marks.nodes[node.id]!, node.id == marks.current);
    }
  }

  /// How to show [node].
  JsonNodeMark markOf(JsonNode node) {
    if (marks.isEmpty) return unmarked;
    JsonNode? current = node;
    while (current != null) {
      final kind = marks.nodes[current.id];
      if (kind != null) {
        return (
          kind: kind,
          isCurrent: current.id == marks.current,
          hasInside: false,
        );
      }
      current = document.parentOf(current);
    }
    final start = node.rangeFlatIndex ?? node.flatIndex;
    if (node.isCollection && _anyIn(start, node.subtreeEndIndex)) {
      return (kind: null, isCurrent: false, hasInside: true);
    }
    return unmarked;
  }

  /// Whether a marked node is at a flat index from [start] to [end].
  bool _anyIn(int start, int end) {
    var low = 0;
    var high = _positions.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (_positions[middle] < start) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low < _positions.length && _positions[low] <= end;
  }
}
