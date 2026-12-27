import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_node.dart';

/// Where each node of a document is in its JSON text.
@internal
final class JsonSourceMap {
  JsonSourceMap._(this.starts, this.ends);

  /// Finds the nodes of [document] in [source], which holds the same JSON in
  /// any layout.
  ///
  /// Returns `null` when the text turns out to hold something else.
  static JsonSourceMap? locate(String source, JsonDocument document) {
    final nodes = document.nodes;
    final starts = Int32List(nodes.length)..fillRange(0, nodes.length, -1);
    final ends = Int32List(nodes.length)..fillRange(0, nodes.length, -1);
    final open = <int>[];
    var offset = 0;

    /// Skips whitespace, commas, and colons; returns what comes then.
    int next() {
      while (offset < source.length) {
        final code = source.codeUnitAt(offset);
        if (code > 0x20 && code != 0x2C && code != 0x3A) return code;
        offset++;
      }
      return -1;
    }

    void skipString() {
      offset++;
      while (offset < source.length) {
        final code = source.codeUnitAt(offset++);
        if (code == 0x22) return;
        if (code == 0x5C) offset++;
      }
    }

    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final first = next();
      if (first < 0) return null;
      if (node.isClosingBracket) {
        if (open.isEmpty || first != 0x7D && first != 0x5D) return null;
        ends[open.removeLast()] = ++offset;
        continue;
      }
      starts[i] = offset;
      if (node.key != null) {
        if (first != 0x22) return null;
        skipString();
        if (next() < 0) return null;
      }
      final value = source.codeUnitAt(offset);
      if (node.isObject || node.isArray) {
        if (value != (node.isObject ? 0x7B : 0x5B)) return null;
        offset++;
        open.add(i);
        continue;
      }
      if (value == 0x22) {
        skipString();
      } else {
        if (node.kind == JsonNodeKind.string) return null;
        // A number or a word.
        while (offset < source.length) {
          final code = source.codeUnitAt(offset);
          if (code <= 0x20 ||
              code == 0x2C ||
              code == 0x3A ||
              code == 0x5D ||
              code == 0x7D) {
            break;
          }
          offset++;
        }
        if (offset == starts[i] && node.key == null) return null;
      }
      ends[i] = offset;
      // The content of a nested-JSON string is part of that string.
      if (node.isCollection) i = node.subtreeEndIndex;
    }
    return open.isEmpty ? JsonSourceMap._(starts, ends) : null;
  }

  /// Offset of each node, by flat index: its key, or its value when it has
  /// none. `-1` for closing brackets and the content of nested strings.
  final Int32List starts;

  /// Offset after each node's value, by flat index.
  final Int32List ends;

  /// The range of [node], or of the closest node around it.
  ({int start, int end})? rangeOf(JsonNode node, JsonDocument document) {
    JsonNode? current = node;
    while (current != null) {
      final start = starts[current.flatIndex];
      if (start >= 0) return (start: start, end: ends[current.flatIndex]);
      current = document.parentOf(current);
    }
    return null;
  }
}
