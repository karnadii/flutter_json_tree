import 'package:meta/meta.dart';

import 'json_number.dart';

/// Maximum number of depths that can be represented in an
/// `ancestorGuideMask`.
///
/// Internal guide representation capped at 30 bits for dart2js safety.
@internal
const int kMaxGuideMaskBits = 30;

/// A zero-cost, type-safe identifier for a node inside a `JsonDocument`.
///
/// IDs are stable across document edits: inserting, removing, moving, or
/// renaming nodes never changes the id of a surviving node, even though its
/// position in the flat list may shift. Resolve nodes with
/// `JsonDocument.nodeById(id)` rather than indexing `document.nodes[id.index]`;
/// only an unedited document parsed from JSON guarantees
/// `id.index == node.flatIndex`.
///
/// Use [JsonNode.path] for a human-readable, document-independent location.
extension type const JsonNodeId(int index) {}

/// The semantic kind of a node in a parsed JSON document.
///
/// Collection kinds (`object` and `array`) are distinct from primitive kinds,
/// so no string comparisons against brackets are needed anywhere in the
/// pipeline. Circular references and closing markers have their own kinds and
/// can therefore never be confused with real JSON strings or `null`.
enum JsonNodeKind {
  /// A JSON object (`{ ... }`).
  object,

  /// A JSON array (`[ ... ]`).
  array,

  /// A JSON string.
  string,

  /// A JSON number.
  number,

  /// A JSON boolean.
  boolean,

  /// The JSON `null` value.
  nullValue,

  /// A reference back to an ancestor collection.
  circularReference,

  /// The synthetic row representing a collection's closing bracket.
  closingBracket,
}

/// Immutable metadata for a single row in a flattened JSON document.
///
/// Instances are created by `JsonDocument.parse` and exposed from `JsonDocument`.
/// Equality is identity-based (`identical`) for O(1) structural-sharing checks
/// across large trees; compare [id] or [path] rather than node instances across
/// separate parses.
@immutable
final class JsonNode {
  /// Creates a node. Internal to the parser; callers obtain instances from a
  /// `JsonDocument`.
  ///
  /// [flatIndex] defaults to `id.index`, which is correct for freshly parsed
  /// documents. After edits, [id] stays stable while [flatIndex] tracks the
  /// node's current position in the flat list.
  @internal
  const JsonNode({
    required this.id,
    int? flatIndex,
    this.key,
    this.arrayIndex,
    required this.kind,
    Object? value,
    required this.depth,
    required this.path,
    this.parentId,
    bool hasNestedJson = false,
    this.childCount = 0,
    this.subtreeEndIndex = -1,
    bool hasNextSibling = false,
    this.ancestorGuideMask = 0,
    bool closesObject = false,
  }) : _flatIndex = flatIndex, // ignore: prefer_initializing_formals
       exactValue = value,
       _flags =
           (hasNestedJson ? _flagHasNestedJson : 0) |
           (hasNextSibling ? _flagHasNextSibling : 0) |
           (closesObject ? _flagClosesObject : 0);

  /// Creates a synthetic chunked-range row for view-level slice folding.
  @internal
  const factory JsonNode.rangeChunk({
    required JsonNodeId id,
    int? flatIndex,
    String? key,
    int? arrayIndex,
    required JsonNodeKind kind,
    Object? value,
    required int depth,
    required String path,
    JsonNodeId? parentId,
    bool hasNestedJson,
    required int rangeStart,
    required int rangeEnd,
    required String rangeLabel,
    int? rangeFlatIndex,
    int childCount,
    int subtreeEndIndex,
    bool hasNextSibling,
    int ancestorGuideMask,
    bool closesObject,
  }) = _JsonRangeChunkNode;

  static const int _flagHasNestedJson = 1 << 0;
  static const int _flagHasNextSibling = 1 << 1;
  static const int _flagClosesObject = 1 << 2;

  final int _flags;

  /// The object property name, or `null` for array elements and non-child rows.
  final String? key;

  /// The array position, or `null` for object properties and non-child rows.
  final int? arrayIndex;

  /// The semantic kind of this row.
  final JsonNodeKind kind;

  /// The primitive payload, or `null` for plain collections and special kinds.
  ///
  /// A number that Dart cannot hold exactly is returned as the nearest [num];
  /// [numberText] has its exact text.
  ///
  /// For a string node with [hasNestedJson], this holds the original string
  /// from when the node was parsed; if its decoded children are later edited,
  /// this property keeps the pre-edit string while encoding (`encodeNode` /
  /// `toJson`) reflects the edited children.
  Object? get value => plainScalar(exactValue);

  /// Like [value], with a [JsonNumber] where a [num] would lose digits.
  @internal
  final Object? exactValue;

  /// A number exactly as written in the document, for example `1.50` or
  /// `12345678901234567890`; `null` for every other kind.
  String? get numberText => kind == JsonNodeKind.number ? '$exactValue' : null;

  /// Nesting depth (0 for the root).
  final int depth;

  /// The JSONPath to this node in single-quoted bracket notation (for example
  /// `$['users'][0]['name']`), with object keys escaped for JSONPath.
  ///
  /// Use `JsonDocument.formatPath` for dot-notation, JavaScript, or jq paths.
  final String path;

  /// The id of the parent node, or `null` for the root.
  final JsonNodeId? parentId;

  /// Whether this string node carries parsed nested-JSON children.
  ///
  /// Only produced when parsing with `parseNestedJsonStrings`: the node's
  /// [value] keeps the original string while its children hold the decoded
  /// object or array, so the subtree is expandable and searchable. The
  /// closing-bracket row of such a node also carries this flag (its
  /// [closeBracket] is empty). Encoding re-serializes the children, so
  /// edits inside a nested string are reflected in copied JSON.
  bool get hasNestedJson => (_flags & _flagHasNestedJson) != 0;

  /// First child index this synthetic range row stands for, or `null` for
  /// real document nodes.
  ///
  /// Range rows are view-level inventions of the controller (see the
  /// `chunkSize` tree/controller setting): an expanded collection with more children than
  /// the chunk size shows one row per slice instead of every child. Range
  /// rows have negative ids, never appear in a document, and expand
  /// by slice rather than by document subtree.
  int? get rangeStart => null;

  /// Last child index (inclusive) this synthetic range row stands for, or
  /// `null` for real document nodes.
  int? get rangeEnd => null;

  /// Human-readable slice label such as `[0 … 99]`, or `null` for real
  /// document nodes.
  String? get rangeLabel => null;

  /// Flat index of the first child this synthetic range row stands for, or
  /// `null` for real document nodes.
  @internal
  int? get rangeFlatIndex => null;

  /// Whether this is a synthetic chunked-range row (see [rangeStart]).
  bool get isRangeChunk => rangeStart != null;

  /// Number of immediate children (collections only).
  final int childCount;

  /// Flat index of the matching [JsonNodeKind.closingBracket] row.
  ///
  /// `-1` for primitives and closing brackets.
  @internal
  final int subtreeEndIndex;

  /// Whether this node has a following sibling inside its parent.
  @internal
  bool get hasNextSibling => (_flags & _flagHasNextSibling) != 0;

  /// Internal bitmask of ancestor guide continuation flags (depths 0..29).
  @internal
  final int ancestorGuideMask;

  /// Unique identifier of this node inside its document.
  final JsonNodeId id;

  final int? _flatIndex;

  /// Current position of this node in its document's flat node list.
  ///
  /// Equal to `id.index` for freshly parsed documents. Edits preserve [id] but
  /// renumber positions, so internal traversals use this field instead.
  @internal
  int get flatIndex => _flatIndex ?? id.index;

  /// Whether this node opens a collection.
  ///
  /// A string node with [hasNestedJson] also counts: it owns child rows and
  /// a closing-bracket row, exactly like an object or array.
  bool get isCollection =>
      kind == JsonNodeKind.object ||
      kind == JsonNodeKind.array ||
      (kind == JsonNodeKind.string && hasNestedJson);

  /// Whether this node opens an object.
  bool get isObject => kind == JsonNodeKind.object;

  /// Whether this node opens an array.
  bool get isArray => kind == JsonNodeKind.array;

  /// Whether this node is a synthetic closing-bracket row.
  bool get isClosingBracket => kind == JsonNodeKind.closingBracket;

  /// Whether this node represents a circular reference.
  bool get isCircularReference => kind == JsonNodeKind.circularReference;

  /// Whether a closing-bracket row closes an object rather than an array.
  @internal
  bool get closesObject => (_flags & _flagClosesObject) != 0;

  /// The opening bracket for a collection (`'{'` or `'['`), or an empty string
  /// otherwise (including nested-JSON string nodes).
  String get openBracket => isObject ? '{' : (isArray ? '[' : '');

  /// The closing bracket for a collection, or an empty string otherwise.
  ///
  /// The closing row of a nested-JSON string has no bracket to show.
  String get closeBracket => isClosingBracket
      ? (hasNestedJson ? '' : (closesObject ? '}' : ']'))
      : (isObject ? '}' : (isArray ? ']' : ''));

  /// Whether the ancestor at guide [column] continues below this row.
  @internal
  bool guideContinuesAt(int column) =>
      column >= 0 &&
      column < kMaxGuideMaskBits &&
      (ancestorGuideMask & _bit(column)) != 0;

  /// A copy of this node with the given fields replaced.
  ///
  /// Nullable fields ([key], [arrayIndex], [value], and [parentId]) use an
  /// internal sentinel so they can be explicitly cleared to `null`; omitting
  /// them keeps the current value.
  @internal
  JsonNode copyWith({
    JsonNodeId? id,
    int? flatIndex,
    Object? key = _unset,
    Object? arrayIndex = _unset,
    JsonNodeKind? kind,
    Object? value = _unset,
    int? depth,
    String? path,
    Object? parentId = _unset,
    bool? hasNestedJson,
    int? rangeStart,
    int? rangeEnd,
    String? rangeLabel,
    int? childCount,
    int? subtreeEndIndex,
    bool? hasNextSibling,
    int? ancestorGuideMask,
    bool? closesObject,
  }) {
    final nextId = id ?? this.id;
    final nextFlatIndex = flatIndex ?? this.flatIndex;
    final nextKey = identical(key, _unset) ? this.key : key as String?;
    final nextArrayIndex = identical(arrayIndex, _unset)
        ? this.arrayIndex
        : arrayIndex as int?;
    final nextKind = kind ?? this.kind;
    final nextValue = identical(value, _unset) ? exactValue : value;
    final nextDepth = depth ?? this.depth;
    final nextPath = path ?? this.path;
    final nextParentId = identical(parentId, _unset)
        ? this.parentId
        : parentId as JsonNodeId?;
    final nextHasNestedJson = hasNestedJson ?? this.hasNestedJson;
    final nextChildCount = childCount ?? this.childCount;
    final nextSubtreeEndIndex = subtreeEndIndex ?? this.subtreeEndIndex;
    final nextHasNextSibling = hasNextSibling ?? this.hasNextSibling;
    final nextAncestorGuideMask = ancestorGuideMask ?? this.ancestorGuideMask;
    final nextClosesObject = closesObject ?? this.closesObject;
    final nextRangeStart = rangeStart ?? this.rangeStart;
    final nextRangeEnd = rangeEnd ?? this.rangeEnd;
    final nextRangeLabel = rangeLabel ?? this.rangeLabel;
    if (nextRangeStart != null &&
        nextRangeEnd != null &&
        nextRangeLabel != null) {
      return JsonNode.rangeChunk(
        id: nextId,
        flatIndex: nextFlatIndex,
        key: nextKey,
        arrayIndex: nextArrayIndex,
        kind: nextKind,
        value: nextValue,
        depth: nextDepth,
        path: nextPath,
        parentId: nextParentId,
        hasNestedJson: nextHasNestedJson,
        rangeStart: nextRangeStart,
        rangeEnd: nextRangeEnd,
        rangeLabel: nextRangeLabel,
        childCount: nextChildCount,
        subtreeEndIndex: nextSubtreeEndIndex,
        hasNextSibling: nextHasNextSibling,
        ancestorGuideMask: nextAncestorGuideMask,
        closesObject: nextClosesObject,
      );
    }
    return JsonNode(
      id: nextId,
      flatIndex: nextFlatIndex,
      key: nextKey,
      arrayIndex: nextArrayIndex,
      kind: nextKind,
      value: nextValue,
      depth: nextDepth,
      path: nextPath,
      parentId: nextParentId,
      hasNestedJson: nextHasNestedJson,
      childCount: nextChildCount,
      subtreeEndIndex: nextSubtreeEndIndex,
      hasNextSibling: nextHasNextSibling,
      ancestorGuideMask: nextAncestorGuideMask,
      closesObject: nextClosesObject,
    );
  }

  /// Sentinel distinguishing "not provided" from an explicit `null`.
  static const Object _unset = Object();

  static int _bit(int depth) =>
      depth >= 0 && depth < kMaxGuideMaskBits ? 1 << depth : 0;

  @override
  String toString() =>
      'JsonNode(id: $id, kind: $kind, '
      '${key != null ? 'key: $key, ' : ''}'
      '${arrayIndex != null ? 'arrayIndex: $arrayIndex, ' : ''}'
      'path: $path)';
}

@immutable
final class _JsonRangeChunkNode extends JsonNode {
  const _JsonRangeChunkNode({
    required super.id,
    super.flatIndex,
    super.key,
    super.arrayIndex,
    required super.kind,
    super.value,
    required super.depth,
    required super.path,
    super.parentId,
    super.hasNestedJson,
    required this.rangeStart,
    required this.rangeEnd,
    required this.rangeLabel,
    this.rangeFlatIndex,
    super.childCount,
    super.subtreeEndIndex,
    super.hasNextSibling,
    super.ancestorGuideMask,
    super.closesObject,
  });

  @override
  final int rangeStart;

  @override
  final int rangeEnd;

  @override
  final String rangeLabel;

  @override
  final int? rangeFlatIndex;
}

/// Whether a nested-JSON string node ([JsonNode.hasNestedJson]) originated
/// from a JSON object rather than an array.
///
/// The origin is read from the node's retained [JsonNode.value] so it stays
/// correct after children are edited, inserted, or removed.
@internal
bool nestedStringOriginIsObject(JsonNode node) {
  final value = node.value;
  if (value is String) {
    for (var i = 0; i < value.length; i++) {
      final code = value.codeUnitAt(i);
      if (code == 0x20 || code == 0x09 || code == 0x0A || code == 0x0D) {
        continue;
      }
      if (code == 0x7B) return true;
      if (code == 0x5B) return false;
      if (code >= 0x80) {
        final trimmed = value.trimLeft();
        if (trimmed.startsWith('{')) return true;
        if (trimmed.startsWith('[')) return false;
      }
      return false;
    }
  }
  return false;
}
