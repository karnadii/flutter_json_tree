import 'dart:convert';

import 'json_document.dart';
import 'json_node.dart';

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
JsonDocument parseJson(
  Object? input, {
  int maxDepth = kMaxJsonDepth,
  int maxNodes = kMaxJsonNodes,
  bool parseNestedJsonStrings = false,
  int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
}) {
  final nodeLimit = maxNodes;
  Object? data = input;
  if (data is String) {
    data = jsonDecode(data);
  } else if (data != null &&
      data is! Map &&
      data is! List &&
      data is! num &&
      data is! bool) {
    throw ArgumentError(
      'Unsupported JSON type: ${data.runtimeType}. '
      'Provide a Map, List, JSON scalar, or JSON String.',
    );
  }

  final specs = <_Spec>[];
  final visited = Set<Object?>.identity();
  final frames = <_Frame>[];

  void add(_Spec spec) {
    if (specs.length >= nodeLimit) {
      throw FormatException(
        'JSON contains too many nodes (limit $nodeLimit); '
        'the input may contain a deeply shared object graph.',
      );
    }
    specs.add(spec);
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
    final guideMask = parentGuideMask | (hasNextSibling ? _bit(depth - 1) : 0);

    if (value is Map || value is List) {
      if (visited.contains(value)) {
        add(
          _Spec(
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
      visited.add(value);
      final isObject = value is Map;
      final count = isObject ? value.length : (value as List).length;
      final startIndex = specs.length;
      add(
        _Spec(
          key: key,
          arrayIndex: arrayIndex,
          kind: isObject ? JsonNodeKind.object : JsonNodeKind.array,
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
          id: JsonNodeId(startIndex),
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
        final startIndex = specs.length;
        add(
          _Spec(
            key: key,
            arrayIndex: arrayIndex,
            kind: JsonNodeKind.string,
            value: value,
            depth: depth,
            path: path,
            parentId: parentId,
            hasNestedJson: true,
            childCount: decoded is Map
                ? decoded.length
                : (decoded as List).length,
            hasNextSibling: hasNextSibling,
            ancestorGuideMask: guideMask,
          ),
        );
        frames.add(
          _Frame(
            source: decoded,
            isObject: decoded is Map,
            isNestedString: true,
            depth: depth,
            path: path,
            id: JsonNodeId(startIndex),
            guideMask: guideMask,
            hasNextSibling: hasNextSibling,
          ),
        );
        return;
      }
    }

    final kind = switch (value) {
      String() => JsonNodeKind.string,
      num() => JsonNodeKind.number,
      bool() => JsonNodeKind.boolean,
      null => JsonNodeKind.nullValue,
      _ => throw ArgumentError('Unsupported JSON value: ${value.runtimeType}.'),
    };
    add(
      _Spec(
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
    if (frame.hasNext) {
      final child = frame.next();
      final childPath = frame.isObject
          ? "${frame.path}['${_escapeKey(child.key!)}']"
          : '${frame.path}[${child.arrayIndex}]';
      pushValue(
        value: child.value,
        key: frame.isObject ? child.key : null,
        arrayIndex: frame.isObject ? null : child.arrayIndex,
        depth: frame.depth + 1,
        path: childPath,
        parentId: frame.id,
        hasNextSibling: child.hasNextSibling,
        parentGuideMask: frame.guideMask,
      );
    } else {
      frames.removeLast();
      visited.remove(frame.source);
      final endIndex = specs.length;
      add(
        _Spec(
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
      specs[frame.id.index].subtreeEndIndex = endIndex;
    }
  }

  return JsonDocument(
    [
      for (var i = 0; i < specs.length; i++)
        JsonNode(
          id: JsonNodeId(i),
          key: specs[i].key,
          arrayIndex: specs[i].arrayIndex,
          kind: specs[i].kind,
          value: specs[i].value,
          depth: specs[i].depth,
          path: specs[i].path,
          parentId: specs[i].parentId,
          hasNestedJson: specs[i].hasNestedJson,
          childCount: specs[i].childCount,
          subtreeEndIndex: specs[i].subtreeEndIndex,
          hasNextSibling: specs[i].hasNextSibling,
          ancestorGuideMask: specs[i].ancestorGuideMask,
          closesObject: specs[i].closesObject,
        ),
    ],
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
  );
}

int _bit(int depth) => depth >= 0 && depth < kMaxGuideMaskBits ? 1 << depth : 0;

/// Decodes [value] as nested JSON when it (trimmed) looks like an object or
/// array within [maxLength] characters; `null` for anything else, including
/// invalid JSON and scalar results.
Object? _tryDecodeNestedJsonString(String value, int maxLength) {
  if (value.length > maxLength) return null;
  final trimmed = value.trim();
  if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) return null;
  try {
    final decoded = jsonDecode(trimmed);
    return (decoded is Map || decoded is List) ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Escapes an object key for use inside a single-quoted JSONPath segment.
String _escapeKey(String key) =>
    key.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

class _Spec {
  _Spec({
    this.key,
    this.arrayIndex,
    required this.kind,
    this.value,
    required this.depth,
    required this.path,
    this.parentId,
    this.hasNestedJson = false,
    this.childCount = 0,
    required this.hasNextSibling,
    required this.ancestorGuideMask,
    this.closesObject = false,
  });

  final String? key;
  final int? arrayIndex;
  final JsonNodeKind kind;
  final Object? value;
  final int depth;
  final String path;
  final JsonNodeId? parentId;
  final bool hasNestedJson;
  final int childCount;
  final bool hasNextSibling;
  final int ancestorGuideMask;
  final bool closesObject;
  int subtreeEndIndex = -1;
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

  bool get hasNext => isObject ? _objectValid : _index < _list!.length;

  ({String? key, int? arrayIndex, Object? value, bool hasNextSibling}) next() {
    if (isObject) {
      final entry = _objectIterator!.current;
      _objectValid = _objectIterator!.moveNext();
      return (
        key: entry.key.toString(),
        arrayIndex: null,
        value: entry.value,
        hasNextSibling: _objectValid,
      );
    }
    final value = _list![_index];
    final index = _index++;
    return (
      key: null,
      arrayIndex: index,
      value: value,
      hasNextSibling: _index < _list!.length,
    );
  }
}
