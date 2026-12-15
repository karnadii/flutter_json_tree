import 'json_node.dart';

/// The kind of selector found inside a bracket expression.
enum _SelectorKind { wildcard, key, arrayIndex }

/// A parsed bracket selector: a wildcard, a quoted key, or an array index.
typedef _BracketSelector = ({_SelectorKind kind, String? key, int? arrayIndex});

/// Evaluates a JSONPath expression against a flat tree produced by `parseJson`.
///
/// Supported syntax:
/// - `$` — the document root.
/// - `.key`, `['key']`, `["key"]` — named child. Backslash escapes inside a
///   quoted bracket key are honored (`\'`, `\"` and `\\`).
/// - `[0]`, `[-1]` — array index. A negative index counts from the end of the
///   array and is resolved against the child count of each matching array; an
///   index that is still negative after that adjustment selects nothing.
/// - `.*`, `[*]` — all direct children.
/// - `..key`, `..*`, `..['key']`, `..[0]` — recursive descent. Descent is
///   strict: the starting node is never returned, only its descendants.
///   Bracket selectors are accepted after `..` just as they are after `.`.
///
/// Results are deduplicated and never contain synthetic closing-bracket rows.
/// The whole expression is validated even when [nodes] is empty; a valid
/// expression against an empty document simply produces no matches.
///
/// Filters (`[?...]`), array slices (`[0:1]`), and unions (`['a','b']`) are
/// not supported. Unsupported or malformed syntax throws a [FormatException].
List<JsonNode> evaluateJsonPath(List<JsonNode> nodes, String expression) {
  final query = expression.trim();
  if (!query.startsWith(r'$')) {
    throw const FormatException(r'JSONPath must start with "$".');
  }

  // Syntax validation must not depend on whether the document has nodes.
  List<JsonNode> current = nodes.isEmpty ? <JsonNode>[] : [nodes.first];
  var index = 1;

  while (index < query.length) {
    final character = query[index];

    if (character == '.') {
      if (index + 1 < query.length && query[index + 1] == '.') {
        index += 2;
        if (index >= query.length) {
          throw const FormatException('Expected a selector after "..".');
        }
        final next = query[index];
        if (next == '[') {
          final close = _findClosingBracket(query, index);
          current = _applySelector(
            nodes,
            current,
            _parseBracketSelector(
              query.substring(index + 1, close).trim(),
              index,
            ),
            recursive: true,
          );
          index = close + 1;
        } else if (next == '*') {
          index++;
          current = _recursiveWildcard(nodes, current);
        } else {
          final start = index;
          index = _readIdentifier(query, index);
          if (index == start) {
            throw FormatException('Expected a name at offset $start.');
          }
          current = _recursiveKey(
            nodes,
            current,
            query.substring(start, index),
          );
        }
      } else {
        index++;
        if (index >= query.length) {
          throw const FormatException('Expected a selector after ".".');
        }
        if (query[index] == '*') {
          index++;
          current = _wildcard(nodes, current);
        } else {
          final start = index;
          index = _readIdentifier(query, index);
          if (index == start) {
            throw FormatException('Expected a name at offset $start.');
          }
          current = _keySelect(nodes, current, query.substring(start, index));
        }
      }
    } else if (character == '[') {
      final close = _findClosingBracket(query, index);
      current = _applySelector(
        nodes,
        current,
        _parseBracketSelector(query.substring(index + 1, close).trim(), index),
        recursive: false,
      );
      index = close + 1;
    } else {
      throw FormatException(
        'Unexpected character "$character" at offset $index.',
      );
    }
  }

  return current;
}

/// Parses the contents of a bracket selector, rejecting unsupported syntax.
_BracketSelector _parseBracketSelector(String content, int offset) {
  if (content.isEmpty) {
    throw FormatException('Empty bracket selector at offset $offset.');
  }
  if (content == '*') {
    return (kind: _SelectorKind.wildcard, key: null, arrayIndex: null);
  }
  if (content.startsWith("'") || content.startsWith('"')) {
    return (kind: _SelectorKind.key, key: _unquote(content), arrayIndex: null);
  }
  final arrayIndex = int.tryParse(content);
  if (arrayIndex == null) {
    throw FormatException('Unsupported bracket selector "$content".');
  }
  return (kind: _SelectorKind.arrayIndex, key: null, arrayIndex: arrayIndex);
}

/// Applies a bracket selector either directly or over all descendants.
List<JsonNode> _applySelector(
  List<JsonNode> nodes,
  List<JsonNode> current,
  _BracketSelector selector, {
  required bool recursive,
}) {
  return switch (selector.kind) {
    _SelectorKind.wildcard =>
      recursive
          ? _recursiveWildcard(nodes, current)
          : _wildcard(nodes, current),
    _SelectorKind.key =>
      recursive
          ? _recursiveKey(nodes, current, selector.key!)
          : _keySelect(nodes, current, selector.key!),
    _SelectorKind.arrayIndex =>
      recursive
          ? _recursiveIndex(nodes, current, selector.arrayIndex!)
          : _indexSelect(nodes, current, selector.arrayIndex!),
  };
}

/// Whether [character] may appear unquoted in a dot identifier.
///
/// Quotes, brackets, whitespace and punctuation are deliberately excluded so
/// `$.'a'` and similar typos cannot silently become literal keys.
bool _isIdentifierChar(String character) {
  final code = character.codeUnitAt(0);
  return (code >= 0x41 && code <= 0x5A) || // A-Z
      (code >= 0x61 && code <= 0x7A) || // a-z
      (code >= 0x30 && code <= 0x39) || // 0-9
      (code >= 0x80) || // non-ASCII name characters
      character == '_' ||
      character == r'$';
}

/// Reads a dot identifier, stopping at `.` or `[` and rejecting quotes,
/// whitespace and other invalid characters so malformed expressions cannot
/// become silent fake keys.
int _readIdentifier(String query, int start) {
  var index = start;
  while (index < query.length) {
    final character = query[index];
    if (character == '.' || character == '[') break;
    if (!_isIdentifierChar(character)) {
      throw FormatException(
        'Unexpected character "$character" in identifier at offset $index.',
      );
    }
    index++;
  }
  return index;
}

/// Finds the `]` that closes the bracket at [open].
///
/// Backslashes are escapes only while inside a quoted segment; a `]` outside
/// quotes closes the bracket, and reaching the end inside a quote is an error.
int _findClosingBracket(String query, int open) {
  String? quote;
  var escaped = false;
  for (var index = open + 1; index < query.length; index++) {
    final character = query[index];
    if (quote != null && escaped) {
      escaped = false;
      continue;
    }
    if (quote != null && character == r'\') {
      escaped = true;
      continue;
    }
    if (quote != null) {
      if (character == quote) quote = null;
    } else if (character == "'" || character == '"') {
      quote = character;
    } else if (character == ']') {
      return index;
    }
  }
  if (quote != null) {
    throw FormatException(
      'Unclosed quote in bracket selector at offset $open.',
    );
  }
  throw FormatException('Missing closing bracket at offset $open.');
}

/// Unquotes a single- or double-quoted bracket key.
///
/// The first and last characters must be the same quote and the last one must
/// be the *only* unescaped closing quote, so unions and trailing garbage are
/// rejected instead of being folded into a fake key. Escapes (`\\`, `\'`,
/// `\"`) are decoded; unknown escapes are left untouched.
String _unquote(String content) {
  if (content.length < 2) {
    throw const FormatException('Empty or unterminated quoted key.');
  }
  final quote = content[0];
  final end = content.length - 1;
  if ((quote != "'" && quote != '"') || content[end] != quote) {
    throw FormatException('Malformed quoted key "$content".');
  }

  final buffer = StringBuffer();
  var index = 1;
  while (index < end) {
    final character = content[index];
    if (character == r'\' && index + 1 < end) {
      final next = content[index + 1];
      if (next == r'\' || next == quote || next == "'" || next == '"') {
        buffer.write(next);
        index += 2;
        continue;
      }
    }
    if (character == quote) {
      throw FormatException('Unexpected quote in key "$content".');
    }
    buffer.write(character);
    index++;
  }
  return buffer.toString();
}

/// Lazily yields the immediate, non-closing children of [node] without
/// allocating a list for every key or index lookup.
Iterable<JsonNode> _children(List<JsonNode> nodes, JsonNode node) sync* {
  if (!node.isCollection) return;
  final end = node.subtreeEndIndex;
  if (end <= node.flatIndex || end >= nodes.length) return;
  var index = node.flatIndex + 1;
  while (index < end && index < nodes.length) {
    final child = nodes[index];
    if (child.isClosingBracket) break;
    yield child;
    // Guard against hand-built nodes with a rewound subtree end:
    // never move the cursor backwards or the scan would loop forever.
    index = child.isCollection
        ? (child.subtreeEndIndex >= index
              ? child.subtreeEndIndex + 1
              : index + 1)
        : index + 1;
  }
}

bool _isObjectLike(JsonNode node) =>
    node.isObject ||
    (node.kind == JsonNodeKind.string &&
        node.hasNestedJson &&
        nestedStringOriginIsObject(node));

bool _isArrayLike(JsonNode node) =>
    node.isArray ||
    (node.kind == JsonNodeKind.string &&
        node.hasNestedJson &&
        !nestedStringOriginIsObject(node));

List<JsonNode> _keySelect(
  List<JsonNode> nodes,
  List<JsonNode> current,
  String key,
) {
  final result = <JsonNode>[];
  for (final node in current) {
    if (!_isObjectLike(node)) continue;
    for (final child in _children(nodes, node)) {
      if (child.key == key) {
        result.add(child);
        break;
      }
    }
  }
  return result;
}

List<JsonNode> _indexSelect(
  List<JsonNode> nodes,
  List<JsonNode> current,
  int arrayIndex,
) {
  final result = <JsonNode>[];
  for (final node in current) {
    if (!_isArrayLike(node)) continue;
    final effective = arrayIndex < 0
        ? node.childCount + arrayIndex
        : arrayIndex;
    if (effective < 0) continue;
    for (final child in _children(nodes, node)) {
      if (child.arrayIndex == effective) {
        result.add(child);
        break;
      }
    }
  }
  return result;
}

List<JsonNode> _wildcard(List<JsonNode> nodes, List<JsonNode> current) {
  final result = <JsonNode>[];
  for (final node in current) {
    result.addAll(_children(nodes, node));
  }
  return result;
}

/// Ensures nodes fed into recursive descent are ordered by `flatIndex` so
/// subtree deduplication via `coveredUntil` never skips an earlier subtree.
List<JsonNode> _orderedForDescent(List<JsonNode> current) {
  if (current.length <= 1) return current;
  var prev = -1;
  for (var i = 0; i < current.length; i++) {
    final flat = current[i].flatIndex;
    if (flat <= prev) {
      return List<JsonNode>.of(current)
        ..sort((a, b) => a.flatIndex.compareTo(b.flatIndex));
    }
    prev = flat;
  }
  return current;
}

/// Recursively selects descendants with [key], but only inside the subtrees
/// of the nodes in [current] instead of the whole document.
List<JsonNode> _recursiveKey(
  List<JsonNode> nodes,
  List<JsonNode> current,
  String key,
) {
  final ordered = _orderedForDescent(current);
  final result = <JsonNode>[];
  var coveredUntil = -1;
  for (final node in ordered) {
    if (!node.isCollection) continue;
    final start = node.flatIndex;
    if (start <= coveredUntil) continue;
    final end = node.subtreeEndIndex;
    if (end <= start) continue;
    if (end > coveredUntil) coveredUntil = end;
    for (var i = start + 1; i < end && i < nodes.length; i++) {
      final descendant = nodes[i];
      if (!descendant.isClosingBracket && descendant.key == key) {
        result.add(descendant);
      }
    }
  }
  return result;
}

/// Recursively selects every descendant at [arrayIndex].
///
/// Negative indices are resolved against the child count of each matching
/// descendant's parent, so `..[-1]` finds the last element of every array in
/// the selected subtrees.
List<JsonNode> _recursiveIndex(
  List<JsonNode> nodes,
  List<JsonNode> current,
  int arrayIndex,
) {
  final ordered = _orderedForDescent(current);
  final positions = arrayIndex < 0 ? _positionMap(nodes) : null;
  final result = <JsonNode>[];
  var coveredUntil = -1;
  for (final node in ordered) {
    if (!node.isCollection) continue;
    final start = node.flatIndex;
    if (start <= coveredUntil) continue;
    final end = node.subtreeEndIndex;
    if (end <= start) continue;
    if (end > coveredUntil) coveredUntil = end;
    for (var i = start + 1; i < end && i < nodes.length; i++) {
      final descendant = nodes[i];
      if (descendant.isClosingBracket) continue;
      if (arrayIndex >= 0) {
        if (descendant.arrayIndex == arrayIndex) result.add(descendant);
        continue;
      }
      if (descendant.arrayIndex == null) continue;
      final parentId = descendant.parentId;
      if (parentId == null) continue;
      final parentIndex = positions == null
          ? parentId.index
          : positions[parentId];
      if (parentIndex == null ||
          parentIndex < 0 ||
          parentIndex >= nodes.length) {
        continue;
      }
      final count = nodes[parentIndex].childCount;
      final effective = count + arrayIndex;
      if (effective >= 0 && descendant.arrayIndex == effective) {
        result.add(descendant);
      }
    }
  }
  return result;
}

/// Recursively selects every non-closing descendant of the nodes in [current].
List<JsonNode> _recursiveWildcard(
  List<JsonNode> nodes,
  List<JsonNode> current,
) {
  final ordered = _orderedForDescent(current);
  final result = <JsonNode>[];
  var coveredUntil = -1;
  for (final node in ordered) {
    if (!node.isCollection) continue;
    final start = node.flatIndex;
    if (start <= coveredUntil) continue;
    final end = node.subtreeEndIndex;
    if (end <= start) continue;
    if (end > coveredUntil) coveredUntil = end;
    for (var i = start + 1; i < end && i < nodes.length; i++) {
      final descendant = nodes[i];
      if (!descendant.isClosingBracket) result.add(descendant);
    }
  }
  return result;
}

/// Maps stable ids to positions, or `null` when ids already equal positions.
Map<JsonNodeId, int>? _positionMap(List<JsonNode> nodes) {
  for (var i = 0; i < nodes.length; i++) {
    if (nodes[i].id.index != i) {
      return {for (var j = 0; j < nodes.length; j++) nodes[j].id: j};
    }
  }
  return null;
}
