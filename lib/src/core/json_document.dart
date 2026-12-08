import 'package:meta/meta.dart';

import 'json_encoder.dart';
import 'json_node.dart';
import 'json_parser.dart';
import 'json_path.dart';
import 'json_tree_path_format.dart';

/// An immutable parsed JSON document.
///
/// Nodes are stored in pre-order. Because a node's [JsonNode.id] is its flat
/// index, [nodeById], [parentOf], and subtree queries are all O(1) or O(children).
@immutable
class JsonDocument {
  /// Wraps [nodes] in an immutable document.
  ///
  /// The list is copied, so later caller mutations cannot corrupt the tree.
  /// [depth] is computed once here from the copied nodes.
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
      depth = _computeDepth(nodes);

  static int _computeDepth(List<JsonNode> nodes) {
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
  final int depth;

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
  JsonNode? nodeById(JsonNodeId id) {
    final index = id.index;
    return index >= 0 && index < _nodes.length ? _nodes[index] : null;
  }

  /// Returns [node]'s parent, or `null` for the root.
  JsonNode? parentOf(JsonNode node) =>
      node.parentId == null ? null : nodeById(node.parentId!);

  /// Returns the immediate children of a collection node, in order.
  ///
  /// Closing-bracket rows and descendants of child collections are skipped.
  /// A malformed child whose `subtreeEndIndex` would move the cursor
  /// backwards is advanced by a single node instead, so hand-built documents
  /// can never make this traversal loop forever.
  Iterable<JsonNode> childrenOf(JsonNode node) sync* {
    if (!node.isCollection) return;
    var index = node.id.index + 1;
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
      node.id.index >= ancestor.id.index &&
      ancestor.subtreeEndIndex >= ancestor.id.index &&
      node.id.index <= ancestor.subtreeEndIndex;

  /// Returns every node in the subtree rooted at [root], including [root].
  ///
  /// An invalid `subtreeEndIndex` is treated as if the subtree contained only
  /// [root] itself.
  Iterable<JsonNode> subtreeOf(JsonNode root) sync* {
    final end = root.isCollection && root.subtreeEndIndex >= root.id.index
        ? root.subtreeEndIndex
        : root.id.index;
    for (var i = root.id.index; i <= end && i < _nodes.length; i++) {
      yield _nodes[i];
    }
  }

  /// Encodes [node] (and, for collections, its whole subtree) as JSON.
  ///
  /// Pass [indent] (for example `'  '`) for pretty-printed multiline output;
  /// when `null`, compact single-line JSON is produced.
  String encodeNode(JsonNode node, {String? indent}) =>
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

  /// Formats [node]'s location in the requested [format].
  ///
  /// Segments are collected by walking [parentOf] from [node] up to the root,
  /// so the cost is O(depth) and deeply nested documents cannot overflow the
  /// stack. Closing-bracket rows format like the collection they close,
  /// matching [JsonNode.path].
  ///
  /// - [JsonTreePathFormat.jsonPath] (the default) produces
  ///   `$.users[0].name`, bracketing keys that are not identifiers:
  ///   `$['first name']`. The root is `$`.
  /// - [JsonTreePathFormat.javaScript] produces `data.users[0].name` with
  ///   double-quoted brackets for non-identifiers: `data["first name"]`. The
  ///   root is [javaScriptRoot] (default `data`).
  /// - [JsonTreePathFormat.jq] produces `.users[0].name` and `."first name"`.
  ///   The root is `.`.
  String formatPath(
    JsonNode node, {
    JsonTreePathFormat format = JsonTreePathFormat.jsonPath,
    String javaScriptRoot = 'data',
  }) {
    final segments = <JsonNode>[];
    var current = node;
    // Bound the walk by the document length so a malformed parent chain in a
    // hand-built document can never loop forever.
    var remaining = _nodes.length;
    while (current.depth > 0 && remaining-- > 0) {
      final parent = parentOf(current);
      if (parent == null) break;
      if (current.key != null || current.arrayIndex != null) {
        segments.add(current);
      }
      current = parent;
    }

    final buffer = StringBuffer();
    switch (format) {
      case JsonTreePathFormat.jsonPath:
        buffer.write(r'$');
        for (var i = segments.length - 1; i >= 0; i--) {
          _writeJsonPathSegment(buffer, segments[i]);
        }
      case JsonTreePathFormat.javaScript:
        buffer.write(javaScriptRoot);
        for (var i = segments.length - 1; i >= 0; i--) {
          _writeJavaScriptSegment(buffer, segments[i]);
        }
      case JsonTreePathFormat.jq:
        for (var i = segments.length - 1; i >= 0; i--) {
          _writeJqSegment(buffer, segments[i]);
        }
        if (buffer.isEmpty) buffer.write('.');
    }
    return buffer.toString();
  }
}

final RegExp _identifierPattern = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');
final RegExp _jqIdentifierPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

void _writeJsonPathSegment(StringBuffer buffer, JsonNode node) {
  final index = node.arrayIndex;
  if (index != null) {
    buffer.write('[$index]');
    return;
  }
  final key = node.key;
  if (key == null) return;
  if (_identifierPattern.hasMatch(key)) {
    buffer.write('.$key');
  } else {
    final escaped = key.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
    buffer.write("['$escaped']");
  }
}

void _writeJavaScriptSegment(StringBuffer buffer, JsonNode node) {
  final index = node.arrayIndex;
  if (index != null) {
    buffer.write('[$index]');
    return;
  }
  final key = node.key;
  if (key == null) return;
  if (_identifierPattern.hasMatch(key)) {
    buffer.write('.$key');
  } else {
    buffer.write('["${_escapeQuoted(key, escapeLineSeparators: true)}"]');
  }
}

void _writeJqSegment(StringBuffer buffer, JsonNode node) {
  final index = node.arrayIndex;
  if (index != null) {
    // A leading index needs the identity filter: `.[0]`.
    if (buffer.isEmpty) buffer.write('.');
    buffer.write('[$index]');
    return;
  }
  final key = node.key;
  if (key == null) return;
  if (_jqIdentifierPattern.hasMatch(key)) {
    buffer.write('.$key');
  } else {
    buffer.write('."${_escapeQuoted(key, escapeLineSeparators: false)}"');
  }
}

/// Escapes [value] for a double-quoted string literal.
///
/// Backslashes, double quotes, and control characters are always escaped.
/// JavaScript additionally requires U+2028 and U+2029 to be escaped.
String _escapeQuoted(String value, {required bool escapeLineSeparators}) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    switch (rune) {
      case 0x08:
        buffer.write(r'\b');
      case 0x09:
        buffer.write(r'\t');
      case 0x0A:
        buffer.write(r'\n');
      case 0x0C:
        buffer.write(r'\f');
      case 0x0D:
        buffer.write(r'\r');
      case 0x22:
        buffer.write(r'\"');
      case 0x5C:
        buffer.write(r'\\');
      case 0x2028 when escapeLineSeparators:
        buffer.write(r'\u2028');
      case 0x2029 when escapeLineSeparators:
        buffer.write(r'\u2029');
      default:
        if (rune < 0x20) {
          buffer
            ..write(r'\u')
            ..write(rune.toRadixString(16).padLeft(4, '0'));
        } else {
          buffer.writeCharCode(rune);
        }
    }
  }
  return buffer.toString();
}
