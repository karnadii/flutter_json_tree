import 'package:meta/meta.dart';

import 'json_encoder.dart';
import 'json_node.dart';
import 'json_parser.dart';
import 'json_path.dart';

/// An immutable parsed JSON document.
///
/// Nodes are stored in pre-order. Because a node's [JsonNode.id] is its flat
/// index, [nodeAt], [parentOf], and subtree queries are all O(1) or O(children).
@immutable
class JsonDocument {
  /// Wraps [nodes] in an immutable document.
  ///
  /// The list is copied, so later caller mutations cannot corrupt the tree.
  /// [maxDepth] is computed once here from the copied nodes.
  JsonDocument(Iterable<JsonNode> nodes)
    : this._(List<JsonNode>.unmodifiable(nodes));

  /// Parses [input] into an immutable [JsonDocument].
  ///
  /// [input] may be a [Map], [List], a JSON-encoded [String], or a JSON scalar
  /// (`num`, `bool`, or `null`). [maxDepth] limits accepted nesting depth and
  /// [maxNodes] limits total emitted nodes.
  ///
  /// Circular references in in-memory collections become
  /// [JsonNodeKind.circularReference] rows rather than string primitives. Shared
  /// references that are not circular are expanded, and an expansion that would
  /// exceed [maxNodes] throws a [FormatException].
  factory JsonDocument.parse(
    Object? input, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => parseJson(input, maxDepth: maxDepth, maxNodes: maxNodes);

  JsonDocument._(List<JsonNode> nodes)
    : _nodes = nodes,
      maxDepth = _computeMaxDepth(nodes);

  static int _computeMaxDepth(List<JsonNode> nodes) {
    var depth = 0;
    for (final node in nodes) {
      if (node.depth > depth) depth = node.depth;
    }
    return depth;
  }

  final List<JsonNode> _nodes;

  /// The maximum [JsonNode.depth] among all nodes, or `0` for an empty
  /// document.
  ///
  /// Computed once in the constructor, so reading it is O(1) even for very
  /// large documents.
  final int maxDepth;

  /// All nodes in pre-order, as an unmodifiable list.
  List<JsonNode> get nodes => _nodes;

  /// Number of nodes in the document.
  int get length => _nodes.length;

  /// Whether the document has no rows.
  bool get isEmpty => _nodes.isEmpty;

  /// Whether the document has at least one row.
  bool get isNotEmpty => _nodes.isNotEmpty;

  /// The root node, or `null` for an empty document.
  JsonNode? get root => _nodes.isEmpty ? null : _nodes.first;

  /// Returns the node with [id], or `null` when the id is out of range.
  JsonNode? nodeAt(JsonNodeId id) {
    final index = id.index;
    return index >= 0 && index < _nodes.length ? _nodes[index] : null;
  }

  /// Returns [node]'s parent, or `null` for the root.
  JsonNode? parentOf(JsonNode node) =>
      node.parentId == null ? null : nodeAt(node.parentId!);

  /// Returns the immediate children of a collection node, in order.
  ///
  /// Closing-bracket rows and descendants of child collections are skipped.
  /// A malformed child whose `subtreeEndIndex` would move the cursor
  /// backwards is advanced by a single node instead, so hand-built documents
  /// can never make this traversal loop forever.
  Iterable<JsonNode> childrenOf(JsonNode node) sync* {
    if (!node.isCollection) return;
    var index = node.flatIndex + 1;
    final end = node.subtreeEndIndex;
    while (index < end && index < _nodes.length) {
      final child = _nodes[index];
      yield child;
      index = child.isCollection && child.subtreeEndIndex >= index
          ? child.subtreeEndIndex + 1
          : index + 1;
    }
  }

  /// Whether [node] lies inside the subtree rooted at [ancestor].
  ///
  /// A malformed `subtreeEndIndex` of `-1` lies before the ancestor,
  /// so no node is reported as being inside that subtree.
  bool isWithinSubtree(JsonNode node, JsonNode ancestor) =>
      node.flatIndex >= ancestor.flatIndex &&
      ancestor.subtreeEndIndex >= ancestor.flatIndex &&
      node.flatIndex <= ancestor.subtreeEndIndex;

  /// Returns every node in the subtree rooted at [root], including [root].
  ///
  /// An invalid `subtreeEndIndex` is treated as if the subtree contained only
  /// [root] itself.
  Iterable<JsonNode> subtreeOf(JsonNode root) sync* {
    final end = root.isCollection && root.subtreeEndIndex >= root.flatIndex
        ? root.subtreeEndIndex
        : root.flatIndex;
    for (var i = root.flatIndex; i <= end && i < _nodes.length; i++) {
      yield _nodes[i];
    }
  }

  /// Encodes [node] (and, for collections, its whole subtree) as JSON.
  ///
  /// Pass [indent] (for example `'  '`) for pretty-printed multiline output;
  /// when `null`, compact single-line JSON is produced.
  String encode(JsonNode node, {String? indent}) =>
      encodeJsonNode(_nodes, node, indent: indent);

  /// Encodes [selected] nodes as a JSON string (a JSON array when multiple
  /// nodes are provided).
  String encodeSelection(List<JsonNode> selected, {String? indent}) =>
      encodeJsonSelection(_nodes, selected, indent: indent);

  /// Evaluates a JSONPath [expression] against this document.
  ///
  /// Throws a [FormatException] for malformed or unsupported expressions.
  List<JsonNode> queryJsonPath(String expression) =>
      evaluateJsonPath(_nodes, expression);
}
