import 'dart:convert';

import 'json_node.dart';

/// Encodes [node] (and, for collections, its whole subtree) as JSON.
///
/// This walks the flat list iteratively with an explicit frame stack and a
/// single shared [StringBuffer], so nesting depth does not consume the call
/// stack and no intermediate strings are allocated per level.
///
/// When [indent] is non-null (for example `'  '`), non-empty collections are
/// formatted across multiple lines using [indent] per nesting level; empty
/// collections stay `{}` and `[]`. When [indent] is `null`, compact single-line
/// JSON is produced.
///
/// Non-finite numbers ([double.nan], [double.infinity] and
/// [double.negativeInfinity]) are emitted as JSON `null`, matching JavaScript's
/// `JSON.stringify`. Copying such a value through JSON loses the original
/// non-finite number; the parser accepts these values so they remain
/// inspectable in the viewer.
///
/// Throws an [ArgumentError] for [JsonNodeKind.closingBracket] rows and encodes
/// [JsonNodeKind.circularReference] rows as `"[Circular Reference]"`.
String encodeJsonNode(List<JsonNode> nodes, JsonNode node, {String? indent}) {
  _rejectClosingBracket(node);
  final buffer = StringBuffer();
  _write(nodes, node, buffer, indent: indent);
  return buffer.toString();
}

/// Encodes [selected] nodes as JSON.
///
/// A single selected node is encoded directly; multiple nodes become a JSON
/// array in the order provided. When [indent] is non-null, output is formatted
/// across multiple lines using [indent] per nesting level. As with
/// [encodeJsonNode], non-finite numbers are written as `null`.
String encodeJsonSelection(
  List<JsonNode> nodes,
  List<JsonNode> selected, {
  String? indent,
}) {
  if (selected.isEmpty) return '[]';
  if (selected.length == 1) {
    return encodeJsonNode(nodes, selected.single, indent: indent);
  }

  final buffer = StringBuffer('[');
  for (var i = 0; i < selected.length; i++) {
    if (i > 0) buffer.write(',');
    if (indent != null) {
      buffer.write('\n');
      buffer.write(indent);
    }
    final node = selected[i];
    _rejectClosingBracket(node);
    _write(nodes, node, buffer, indent: indent, initialDepth: 1);
  }
  if (indent != null) buffer.write('\n');
  buffer.write(']');
  return buffer.toString();
}

void _rejectClosingBracket(JsonNode node) {
  if (node.isClosingBracket) {
    throw ArgumentError.value(
      node,
      'node',
      'A closing-bracket node cannot be encoded as JSON.',
    );
  }
}

/// Writes [node] and its subtree into [buffer] without recursion.
///
/// Each open collection gets a [_WriteFrame] holding the index of its next
/// child. Only one frame is active per nesting level and the stack lives on
/// the heap, so arbitrarily deep documents use O(1) call stack.
void _write(
  List<JsonNode> nodes,
  JsonNode node,
  StringBuffer buffer, {
  String? indent,
  int initialDepth = 0,
}) {
  final stack = <_WriteFrame>[];

  void startNode(JsonNode current, int depth) {
    _rejectClosingBracket(current);
    switch (current.kind) {
      case JsonNodeKind.circularReference:
        buffer.write('"[Circular Reference]"');
        return;
      case JsonNodeKind.object:
        buffer.write('{');
      case JsonNodeKind.array:
        buffer.write('[');
      default:
        // Nested-JSON strings encode from their children (which edits may
        // have changed), not from the retained original text: the children
        // serialize to the string content, which is then quoted.
        buffer.write(
          current.hasNestedJson
              ? jsonEncode(_nestedContent(nodes, current))
              : _encodePrimitive(current.value),
        );
        return;
    }
    stack.add(
      _WriteFrame(
        isObject: current.kind == JsonNodeKind.object,
        end: current.subtreeEndIndex,
        index: current.flatIndex + 1,
        depth: depth,
      ),
    );
  }

  startNode(node, initialDepth);
  while (stack.isNotEmpty) {
    final frame = stack.last;
    if (frame.index >= frame.end || frame.index >= nodes.length) {
      if (!frame.first && indent != null) {
        buffer.write('\n');
        buffer.write(indent * frame.depth);
      }
      buffer.write(frame.isObject ? '}' : ']');
      stack.removeLast();
      continue;
    }

    final index = frame.index;
    final child = nodes[index];
    // Always move forward by at least one: a malformed child collection with
    // subtreeEndIndex == -1 (or any backwards-pointing value) must not rewind
    // the cursor and make this loop run forever.
    frame.index = child.isCollection && child.subtreeEndIndex >= index
        ? child.subtreeEndIndex + 1
        : index + 1;

    if (!frame.first) buffer.write(',');
    frame.first = false;
    if (indent != null) {
      buffer.write('\n');
      buffer.write(indent * (frame.depth + 1));
    }
    if (frame.isObject) {
      buffer.write(jsonEncode(child.key));
      buffer.write(indent != null ? ': ' : ':');
    }
    startNode(child, frame.depth + 1);
  }
}

class _WriteFrame {
  _WriteFrame({
    required this.isObject,
    required this.end,
    required this.index,
    required this.depth,
  });

  final bool isObject;
  final int end;
  final int depth;
  int index;
  bool first = true;
}

/// Serializes the string a nested-JSON string node stands for, from its
/// (possibly edited) children.
String _nestedContent(List<JsonNode> nodes, JsonNode node) {
  final children = _immediateChildren(nodes, node);
  var isObject = nestedStringOriginIsObject(node);
  if (node.value is! String) {
    isObject = children.any((child) => child.key != null);
  }
  if (isObject) {
    return jsonEncode(<String, Object?>{
      for (final child in children) child.key ?? '': _valueOf(nodes, child),
    });
  }
  return jsonEncode(<Object?>[
    for (final child in children) _valueOf(nodes, child),
  ]);
}

/// Builds the JSON value of [node]'s subtree for nested re-serialization.
Object? _valueOf(List<JsonNode> nodes, JsonNode node) {
  if (node.isCircularReference) return '[Circular Reference]';
  if (node.hasNestedJson && node.kind == JsonNodeKind.string) {
    return _nestedContent(nodes, node);
  }
  if (!node.isCollection) {
    final value = node.value;
    return (value is num && !value.isFinite) ? null : value;
  }
  final children = _immediateChildren(nodes, node);
  if (node.isObject) {
    return <String, Object?>{
      for (final child in children) child.key ?? '': _valueOf(nodes, child),
    };
  }
  return <Object?>[for (final child in children) _valueOf(nodes, child)];
}

/// Immediate children of a collection (or nested string) in flat order.
List<JsonNode> _immediateChildren(List<JsonNode> nodes, JsonNode node) {
  final children = <JsonNode>[];
  final end = node.isCollection && node.subtreeEndIndex >= node.flatIndex
      ? node.subtreeEndIndex
      : node.flatIndex + 1;
  var index = node.flatIndex + 1;
  while (index < end && index < nodes.length) {
    final child = nodes[index];
    children.add(child);
    index = child.isCollection && child.subtreeEndIndex >= index
        ? child.subtreeEndIndex + 1
        : index + 1;
  }
  return children;
}

String _encodePrimitive(Object? value) {
  // JSON has no representation for NaN/Infinity. dart:convert would throw
  // JsonUnsupportedObjectError, so follow the JS convention and emit null.
  if (value is num && !value.isFinite) return 'null';
  if (value == null || value is String || value is num || value is bool) {
    return jsonEncode(value);
  }
  return jsonEncode(value.toString());
}
