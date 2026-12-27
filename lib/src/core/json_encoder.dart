import 'package:meta/meta.dart';

import 'json_node.dart';
import 'json_number.dart';

/// Encodes [node] (and, for collections, its whole subtree) as JSON.
///
/// This walks the flat list iteratively with an explicit frame stack and a
/// shared [StringBuffer], so nesting depth does not consume the call stack and
/// minimal intermediate strings are allocated per level.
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
  return encodeJsonArray(nodes, selected, indent: indent);
}

/// Encodes every node in [items] as elements of a single JSON array.
///
/// Even when [items] has a single entry, the result is still wrapped in `[...]`.
/// Uses the same iterative writer and [indent] rules as [encodeJsonNode].
@internal
String encodeJsonArray(
  List<JsonNode> nodes,
  List<JsonNode> items, {
  String? indent,
}) {
  if (items.isEmpty) return '[]';

  final buffer = StringBuffer('[');
  for (var i = 0; i < items.length; i++) {
    if (i > 0) buffer.write(',');
    if (indent != null) {
      buffer.write('\n');
      buffer.write(indent);
    }
    final node = items[i];
    _rejectClosingBracket(node);
    _write(nodes, node, buffer, indent: indent, initialDepth: 1);
  }
  if (indent != null) buffer.write('\n');
  buffer.write(']');
  return buffer.toString();
}

/// Encodes a Dart JSON [value] like `jsonEncode`, writing each [JsonNumber]
/// exactly.
///
/// [indent] formats the output the same way as [encodeJsonNode]. [value] must
/// be acyclic, as decoded JSON always is. Encoding is iterative, so nesting
/// depth never consumes the call stack.
@internal
String encodeJsonValue(Object? value, {String? indent}) {
  final buffer = StringBuffer();
  final stack = <_ValueFrame>[];
  final prefixes = <String>['\n'];

  void newline(int depth) {
    if (indent == null) return;
    while (prefixes.length <= depth) {
      prefixes.add('${prefixes.last}$indent');
    }
    buffer.write(prefixes[depth]);
  }

  void write(Object? current) {
    if (current is Map) {
      buffer.write('{');
      stack.add(_ValueFrame(entries: current.entries.iterator, isObject: true));
    } else if (current is List) {
      buffer.write('[');
      stack.add(_ValueFrame(entries: current.iterator, isObject: false));
    } else {
      _writePrimitive(buffer, current);
    }
  }

  write(value);
  while (stack.isNotEmpty) {
    final frame = stack.last;
    if (!frame.entries.moveNext()) {
      stack.removeLast();
      if (!frame.first) newline(stack.length);
      buffer.write(frame.isObject ? '}' : ']');
      continue;
    }
    if (!frame.first) buffer.write(',');
    frame.first = false;
    newline(stack.length);
    final current = frame.entries.current;
    if (frame.isObject) {
      final entry = current! as MapEntry<Object?, Object?>;
      _writeJsonString(buffer, '${entry.key}');
      buffer.write(indent == null ? ':' : ': ');
      write(entry.value);
    } else {
      write(current);
    }
  }
  return buffer.toString();
}

class _ValueFrame {
  _ValueFrame({required this.entries, required this.isObject});

  final Iterator<Object?> entries;
  final bool isObject;
  bool first = true;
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
/// child. Nested-JSON strings push a frame targeting their own scratch buffer
/// (always compact) and flush as a JSON-escaped string on pop, so arbitrarily
/// deep nesting — including nested-JSON strings — uses O(1) call stack.
void _write(
  List<JsonNode> nodes,
  JsonNode node,
  StringBuffer buffer, {
  String? indent,
  int initialDepth = 0,
}) {
  final stack = <_WriteFrame>[];
  final indentPrefixes = indent == null ? null : <String>['\n', '\n$indent'];

  void writeNewlineIndent(StringBuffer target, int depth) {
    final prefixes = indentPrefixes!;
    while (prefixes.length <= depth) {
      prefixes.add('${prefixes.last}$indent');
    }
    target.write(prefixes[depth]);
  }

  void startNode(
    StringBuffer target,
    JsonNode current,
    int depth,
    String? frameIndent,
  ) {
    _rejectClosingBracket(current);
    switch (current.kind) {
      case JsonNodeKind.circularReference:
        target.write('"[Circular Reference]"');
        return;
      case JsonNodeKind.object:
        target.write('{');
        stack.add(
          _WriteFrame(
            buffer: target,
            indent: frameIndent,
            isObject: true,
            end: current.subtreeEndIndex,
            index: current.flatIndex + 1,
            depth: depth,
          ),
        );
        return;
      case JsonNodeKind.array:
        target.write('[');
        stack.add(
          _WriteFrame(
            buffer: target,
            indent: frameIndent,
            isObject: false,
            end: current.subtreeEndIndex,
            index: current.flatIndex + 1,
            depth: depth,
          ),
        );
        return;
      default:
        if (current.hasNestedJson) {
          final isObject = _nestedIsObject(nodes, current);
          final nestedBuffer = StringBuffer(isObject ? '{' : '[');
          stack.add(
            _WriteFrame(
              buffer: nestedBuffer,
              parentBuffer: target,
              indent: null,
              isObject: isObject,
              end: current.subtreeEndIndex,
              index: current.flatIndex + 1,
              depth: 0,
            ),
          );
          return;
        }
        _writePrimitive(target, current.exactValue);
        return;
    }
  }

  startNode(buffer, node, initialDepth, indent);
  while (stack.isNotEmpty) {
    final frame = stack.last;
    final target = frame.buffer;
    if (frame.index >= frame.end || frame.index >= nodes.length) {
      if (!frame.first && frame.indent != null) {
        writeNewlineIndent(target, frame.depth);
      }
      target.write(frame.isObject ? '}' : ']');
      stack.removeLast();
      if (frame.parentBuffer != null) {
        _writeJsonString(frame.parentBuffer!, target.toString());
      }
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

    if (!frame.first) target.write(',');
    frame.first = false;
    if (frame.indent != null) {
      writeNewlineIndent(target, frame.depth + 1);
    }
    if (frame.isObject) {
      _writeJsonString(target, child.key ?? '');
      target.write(frame.indent != null ? ': ' : ':');
    }
    startNode(target, child, frame.depth + 1, frame.indent);
  }
}

class _WriteFrame {
  _WriteFrame({
    required this.buffer,
    this.parentBuffer,
    required this.indent,
    required this.isObject,
    required this.end,
    required this.index,
    required this.depth,
  });

  final StringBuffer buffer;
  final StringBuffer? parentBuffer;
  final String? indent;
  final bool isObject;
  final int end;
  final int depth;
  int index;
  bool first = true;
}

bool _nestedIsObject(List<JsonNode> nodes, JsonNode node) {
  if (node.value is String) return nestedStringOriginIsObject(node);
  final end = node.subtreeEndIndex >= node.flatIndex
      ? node.subtreeEndIndex
      : node.flatIndex + 1;
  var index = node.flatIndex + 1;
  while (index < end && index < nodes.length) {
    final child = nodes[index];
    if (child.key != null) return true;
    index = child.isCollection && child.subtreeEndIndex >= index
        ? child.subtreeEndIndex + 1
        : index + 1;
  }
  return false;
}

void _writePrimitive(StringBuffer buffer, Object? value) {
  if (value == null) {
    buffer.write('null');
  } else if (value is bool) {
    buffer.write(value ? 'true' : 'false');
  } else if (value is num) {
    // JSON has no representation for NaN/Infinity; follow JS convention.
    buffer.write(value.isFinite ? value : 'null');
  } else if (value is JsonNumber) {
    buffer.write(value.source);
  } else if (value is String) {
    _writeJsonString(buffer, value);
  } else {
    _writeJsonString(buffer, value.toString());
  }
}

void _writeJsonString(StringBuffer buffer, String value) {
  buffer.write('"');
  var chunkStart = 0;
  final length = value.length;
  for (var i = 0; i < length; i++) {
    final code = value.codeUnitAt(i);
    if (code >= 0x20 &&
        code != 0x22 &&
        code != 0x5C &&
        (code & 0xF800) != 0xD800) {
      continue;
    }
    if ((code & 0xF800) == 0xD800) {
      // Valid UTF-16 surrogate pair: keep both code units in the current slice.
      if ((code & 0xFC00) == 0xD800 &&
          i + 1 < length &&
          (value.codeUnitAt(i + 1) & 0xFC00) == 0xDC00) {
        i++;
        continue;
      }
      // Unpaired surrogate: escape as \udXXX to match dart:convert jsonEncode.
      if (i > chunkStart) {
        buffer.write(value.substring(chunkStart, i));
      }
      buffer.write(r'\ud');
      buffer.write(_hexDigit((code >> 8) & 0xF));
      buffer.write(_hexDigit((code >> 4) & 0xF));
      buffer.write(_hexDigit(code & 0xF));
      chunkStart = i + 1;
      continue;
    }
    if (i > chunkStart) {
      buffer.write(value.substring(chunkStart, i));
    }
    switch (code) {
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
      default:
        buffer.write(r'\u00');
        buffer.write(_hexDigit((code >> 4) & 0xF));
        buffer.write(_hexDigit(code & 0xF));
    }
    chunkStart = i + 1;
  }
  if (chunkStart == 0) {
    buffer.write(value);
  } else if (chunkStart < length) {
    buffer.write(value.substring(chunkStart, length));
  }
  buffer.write('"');
}

String _hexDigit(int nibble) =>
    String.fromCharCode(nibble < 10 ? 0x30 + nibble : 0x61 + (nibble - 10));
