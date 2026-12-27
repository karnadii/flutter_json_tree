import 'package:meta/meta.dart';

import 'json_decoder.dart';
import 'json_document.dart';
import 'json_duplicate_key.dart';
import 'json_node.dart';
import 'json_number.dart';

/// Default maximum nesting depth accepted by `JsonDocument.parse`.
///
/// Deeply nested input is rejected instead of risking a stack overflow.
const int kMaxJsonDepth = 512;

/// Default maximum number of nodes `JsonDocument.parse` will emit.
///
/// This bounds the expansion of shared (non-circular) references in in-memory
/// object graphs, which can otherwise grow exponentially into a DAG.
const int kMaxJsonNodes = 1000000;

/// Default maximum string length inspected for nested JSON when parsing with
/// `parseNestedJsonStrings`.
///
/// Strings longer than this stay plain; nested expansions also share the
/// document's `maxNodes` and `maxDepth` budgets.
const int kDefaultNestedJsonStringMaxLength = 32 * 1024;

/// Parses [input] into an immutable [JsonDocument].
///
/// [input] may be a [Map], [List], a JSON-encoded [String], or a JSON scalar
/// (`num`, `bool`, or `null`). [maxDepth] limits the accepted nesting depth and
/// [maxNodes] limits the total number of emitted nodes. Parsing is iterative,
/// so deeply nested documents never overflow the stack.
///
/// Non-finite numbers ([double.nan], [double.infinity], and
/// [double.negativeInfinity]) are accepted here so they remain inspectable;
/// `JsonDocument.encode` writes them as JSON `null`.
///
/// Circular references in in-memory collections become
/// [JsonNodeKind.circularReference] rows rather than string primitives. Shared
/// references that are not circular are expanded, and an expansion that would
/// exceed [maxNodes] throws a [FormatException].
///
/// When [parseNestedJsonStrings] is true, string values of at most
/// [nestedJsonStringMaxLength] characters that decode as a JSON object or
/// array become expandable string nodes (`JsonNode.hasNestedJson`) whose
/// children are the decoded value, parsed within the same depth and node
/// budgets. Invalid JSON and scalar results stay plain strings.
@internal
JsonDocument parseJson(
  Object? input, {
  int maxDepth = kMaxJsonDepth,
  int maxNodes = kMaxJsonNodes,
  bool parseNestedJsonStrings = false,
  int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  bool decodeStringInput = true,
}) {
  RangeError.checkNotNegative(maxDepth, 'maxDepth');
  if (maxNodes < 1) {
    throw RangeError.range(maxNodes, 1, null, 'maxNodes');
  }
  RangeError.checkNotNegative(
    nestedJsonStringMaxLength,
    'nestedJsonStringMaxLength',
  );
  final nodeLimit = maxNodes;
  final fromString = decodeStringInput && input is String;
  Object? data = input;
  final duplicateKeys = <JsonDuplicateKey>[];
  if (fromString) {
    data = decodeJson(data as String, duplicateKeys: duplicateKeys);
  } else if (data != null &&
      data is! Map &&
      data is! List &&
      data is! num &&
      data is! JsonNumber &&
      data is! bool &&
      data is! String) {
    throw ArgumentError(
      'Unsupported JSON type: ${data.runtimeType}. '
      'Provide a Map, List, JSON scalar, or JSON String.',
    );
  }

  final nodes = <JsonNode>[];
  final visited = fromString ? null : Set<Object?>.identity();
  final frames = <_Frame>[];
  var maxDepthSeen = 0;

  void add(JsonNode node) {
    if (nodes.length >= nodeLimit) {
      throw FormatException(
        'JSON contains too many nodes (limit $nodeLimit); '
        'the input may contain a deeply shared object graph.',
      );
    }
    nodes.add(node);
  }

  void pushValue({
    required Object? value,
    required String? key,
    required int? arrayIndex,
    required int depth,
    required String path,
    required JsonNodeId? parentId,
    required bool hasNextSibling,
    required int parentGuideMask,
  }) {
    if (depth > maxDepth) {
      throw FormatException(
        'JSON nesting exceeds the maximum depth of $maxDepth.',
      );
    }
    if (depth > maxDepthSeen) maxDepthSeen = depth;
    final guideMask = parentGuideMask | (hasNextSibling ? _bit(depth - 1) : 0);

    if (value is Map || value is List) {
      if (visited != null && visited.contains(value)) {
        add(
          JsonNode(
            id: JsonNodeId(nodes.length),
            key: key,
            arrayIndex: arrayIndex,
            kind: JsonNodeKind.circularReference,
            depth: depth,
            path: path,
            parentId: parentId,
            hasNextSibling: hasNextSibling,
            ancestorGuideMask: guideMask,
          ),
        );
        return;
      }
      final isObject = value is Map;
      final count = isObject ? value.length : (value as List).length;
      final startIndex = nodes.length;
      final kind = isObject ? JsonNodeKind.object : JsonNodeKind.array;
      final id = JsonNodeId(startIndex);
      if (count == 0) {
        add(
          JsonNode(
            id: id,
            key: key,
            arrayIndex: arrayIndex,
            kind: kind,
            depth: depth,
            path: path,
            parentId: parentId,
            childCount: 0,
            subtreeEndIndex: startIndex + 1,
            hasNextSibling: hasNextSibling,
            ancestorGuideMask: guideMask,
          ),
        );
        add(
          JsonNode(
            id: JsonNodeId(nodes.length),
            kind: JsonNodeKind.closingBracket,
            depth: depth,
            path: path,
            parentId: id,
            hasNextSibling: hasNextSibling,
            ancestorGuideMask: guideMask,
            closesObject: isObject,
          ),
        );
        return;
      }
      visited?.add(value);
      add(
        JsonNode(
          id: id,
          key: key,
          arrayIndex: arrayIndex,
          kind: kind,
          depth: depth,
          path: path,
          parentId: parentId,
          childCount: count,
          hasNextSibling: hasNextSibling,
          ancestorGuideMask: guideMask,
        ),
      );
      frames.add(
        _Frame(
          source: value!,
          isObject: isObject,
          depth: depth,
          path: path,
          id: id,
          guideMask: guideMask,
          hasNextSibling: hasNextSibling,
        ),
      );
      return;
    }

    if (value is String && parseNestedJsonStrings) {
      final decoded = _tryDecodeNestedJsonString(
        value,
        nestedJsonStringMaxLength,
      );
      if (decoded != null) {
        final decodedIsObject = decoded is Map;
        final decodedCount = decodedIsObject
            ? decoded.length
            : (decoded as List).length;
        final startIndex = nodes.length;
        final id = JsonNodeId(startIndex);
        if (decodedCount == 0) {
          add(
            JsonNode(
              id: id,
              key: key,
              arrayIndex: arrayIndex,
              kind: JsonNodeKind.string,
              value: value,
              depth: depth,
              path: path,
              parentId: parentId,
              hasNestedJson: true,
              childCount: 0,
              subtreeEndIndex: startIndex + 1,
              hasNextSibling: hasNextSibling,
              ancestorGuideMask: guideMask,
            ),
          );
          add(
            JsonNode(
              id: JsonNodeId(nodes.length),
              kind: JsonNodeKind.closingBracket,
              depth: depth,
              path: path,
              parentId: id,
              hasNextSibling: hasNextSibling,
              ancestorGuideMask: guideMask,
              hasNestedJson: true,
            ),
          );
          return;
        }
        add(
          JsonNode(
            id: id,
            key: key,
            arrayIndex: arrayIndex,
            kind: JsonNodeKind.string,
            value: value,
            depth: depth,
            path: path,
            parentId: parentId,
            hasNestedJson: true,
            childCount: decodedCount,
            hasNextSibling: hasNextSibling,
            ancestorGuideMask: guideMask,
          ),
        );
        frames.add(
          _Frame(
            source: decoded,
            isObject: decodedIsObject,
            isNestedString: true,
            depth: depth,
            path: path,
            id: id,
            guideMask: guideMask,
            hasNextSibling: hasNextSibling,
          ),
        );
        return;
      }
    }

    final kind = switch (value) {
      String() => JsonNodeKind.string,
      num() || JsonNumber() => JsonNodeKind.number,
      bool() => JsonNodeKind.boolean,
      null => JsonNodeKind.nullValue,
      _ => throw ArgumentError('Unsupported JSON value: ${value.runtimeType}.'),
    };
    add(
      JsonNode(
        id: JsonNodeId(nodes.length),
        key: key,
        arrayIndex: arrayIndex,
        kind: kind,
        value: value,
        depth: depth,
        path: path,
        parentId: parentId,
        hasNextSibling: hasNextSibling,
        ancestorGuideMask: guideMask,
      ),
    );
  }

  pushValue(
    value: data,
    key: null,
    arrayIndex: null,
    depth: 0,
    path: r'$',
    parentId: null,
    hasNextSibling: false,
    parentGuideMask: 0,
  );

  while (frames.isNotEmpty) {
    final frame = frames.last;
    if (frame.advance()) {
      final childPath = frame.isObject
          ? "${frame.path}['${_escapeKey(frame.currentKey!)}']"
          : '${frame.path}[${frame.currentArrayIndex}]';
      pushValue(
        value: frame.currentValue,
        key: frame.isObject ? frame.currentKey : null,
        arrayIndex: frame.isObject ? null : frame.currentArrayIndex,
        depth: frame.depth + 1,
        path: childPath,
        parentId: frame.id,
        hasNextSibling: frame.currentHasNextSibling,
        parentGuideMask: frame.guideMask,
      );
    } else {
      frames.removeLast();
      if (visited != null && !frame.isNestedString) {
        visited.remove(frame.source);
      }
      final endIndex = nodes.length;
      add(
        JsonNode(
          id: JsonNodeId(nodes.length),
          kind: JsonNodeKind.closingBracket,
          depth: frame.depth,
          path: frame.path,
          parentId: frame.id,
          hasNextSibling: frame.hasNextSibling,
          ancestorGuideMask: frame.guideMask,
          hasNestedJson: frame.isNestedString,
          closesObject: frame.isObject && !frame.isNestedString,
        ),
      );
      // Only openers need a second write. Leaves and closing rows are
      // already final and never coexist with a parallel metadata list.
      final index = frame.id.index;
      nodes[index] = nodes[index].copyWith(subtreeEndIndex: endIndex);
    }
  }

  // The private list is complete. Its sequential ids need no lookup map.
  return JsonDocument.edited(
    nodes,
    idToIndex: null,
    nextId: nodes.length,
    depth: maxDepthSeen,
    copyList: false,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
    duplicateKeys: List.unmodifiable(duplicateKeys),
  );
}

int _bit(int depth) => depth >= 0 && depth < kMaxGuideMaskBits ? 1 << depth : 0;

bool _isJsonWhitespace(int code) =>
    code == 0x20 || (code >= 0x09 && code <= 0x0D);

/// Decodes [value] as nested JSON when it (trimmed) looks like an object or
/// array within [maxLength] characters; `null` for anything else, including
/// invalid JSON and scalar results.
Object? _tryDecodeNestedJsonString(String value, int maxLength) {
  if (value.length > maxLength || value.isEmpty) return null;
  var start = 0;
  final length = value.length;
  while (start < length && _isJsonWhitespace(value.codeUnitAt(start))) {
    start++;
  }
  if (start >= length) return null;
  final first = value.codeUnitAt(start);
  final String candidate;
  if (first < 0x80) {
    if (first != 0x7B && first != 0x5B) return null;
    var end = length - 1;
    while (end > start && _isJsonWhitespace(value.codeUnitAt(end))) {
      end--;
    }
    final last = value.codeUnitAt(end);
    if (last < 0x80) {
      if ((first == 0x7B && last != 0x7D) || (first == 0x5B && last != 0x5D)) {
        return null;
      }
      candidate = (start == 0 && end == length - 1)
          ? value
          : value.substring(start, end + 1);
    } else {
      final trimmed = value.trim();
      if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) return null;
      candidate = trimmed;
    }
  } else {
    final trimmed = value.trim();
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) return null;
    candidate = trimmed;
  }
  try {
    final decoded = decodeJson(candidate);
    return (decoded is Map || decoded is List) ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Escapes an object key for use inside a single-quoted JSONPath segment.
String _escapeKey(String key) {
  if (!key.contains(r'\') && !key.contains("'")) return key;
  return key.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
}

class _Frame {
  _Frame({
    required this.source,
    required this.isObject,
    this.isNestedString = false,
    required this.depth,
    required this.path,
    required this.id,
    required this.guideMask,
    required this.hasNextSibling,
  }) {
    if (isObject) {
      _objectIterator = (source as Map).entries.iterator;
      _objectValid = _objectIterator!.moveNext();
    } else {
      _list = source as List;
    }
  }

  final Object source;
  final bool isObject;

  /// Whether this frame expands a nested JSON string rather than a real
  /// collection; its closing row carries no bracket.
  final bool isNestedString;
  final int depth;
  final String path;
  final JsonNodeId id;
  final int guideMask;
  final bool hasNextSibling;

  Iterator<MapEntry<dynamic, dynamic>>? _objectIterator;
  bool _objectValid = false;
  List? _list;
  int _index = 0;

  String? currentKey;
  int? currentArrayIndex;
  Object? currentValue;
  bool currentHasNextSibling = false;

  bool advance() {
    if (isObject) {
      if (!_objectValid) return false;
      final entry = _objectIterator!.current;
      _objectValid = _objectIterator!.moveNext();
      currentKey = entry.key.toString();
      currentArrayIndex = null;
      currentValue = entry.value;
      currentHasNextSibling = _objectValid;
      return true;
    }
    final list = _list!;
    if (_index >= list.length) return false;
    currentKey = null;
    currentArrayIndex = _index;
    currentValue = list[_index++];
    currentHasNextSibling = _index < list.length;
    return true;
  }
}
