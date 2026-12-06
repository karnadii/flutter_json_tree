import 'package:meta/meta.dart';

/// Maximum number of depths that can be represented in an
/// `ancestorGuideMask`.
///
/// Internal guide representation capped at 30 bits for dart2js safety.
@internal
const int kMaxGuideMaskBits = 30;

/// A zero-cost, type-safe identifier for a node inside a `JsonDocument`.
///
/// The value is the node's flat index, so lookup is O(1). IDs are only stable
/// within a single parsed document. Use [JsonNode.path] for a human-readable,
/// document-independent location.
extension type const JsonNodeId(int index) {
  /// Whether this id addresses a node in a document of [length] nodes.
  bool isValidFor(int length) => index >= 0 && index < length;
}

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
@immutable
class JsonNode {
  /// Creates a node. Internal to the parser; callers obtain instances from a
  /// `JsonDocument`.
  @internal
  const JsonNode({
    required this.id,
    this.key,
    this.arrayIndex,
    required this.kind,
    this.value,
    required this.depth,
    required this.path,
    this.parentId,
    this.childrenCount = 0,
    this.subtreeEndIndex = -1,
    this.hasNextSibling = false,
    this.ancestorGuideMask = 0,
    this.closesObject = false,
  });

  /// Position of this node in the document's pre-order node list.
  @internal
  int get flatIndex => id.index;

  /// The object property name, or `null` for array elements and non-child rows.
  final String? key;

  /// The array position, or `null` for object properties and non-child rows.
  final int? arrayIndex;

  /// The semantic kind of this row.
  final JsonNodeKind kind;

  /// The primitive payload, or `null` for collections and special kinds.
  final Object? value;

  /// Nesting depth (0 for the root).
  final int depth;

  /// The JSONPath to this node, with object keys escaped for JSONPath.
  final String path;

  /// The id of the parent node, or `null` for the root.
  final JsonNodeId? parentId;

  /// Number of immediate children (collections only).
  final int childrenCount;

  /// Flat index of the matching [JsonNodeKind.closingBracket] row.
  ///
  /// `-1` for primitives and closing brackets.
  @internal
  final int subtreeEndIndex;

  /// Whether this node has a following sibling inside its parent.
  @internal
  final bool hasNextSibling;

  /// Internal bitmask of ancestor guide continuation flags (depths 0..29).
  @internal
  final int ancestorGuideMask;

  /// Unique identifier of this node inside its document.
  final JsonNodeId id;

  /// Whether this node opens a collection.
  bool get isCollection =>
      kind == JsonNodeKind.object || kind == JsonNodeKind.array;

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
  final bool closesObject;

  /// The opening bracket for a collection, or an empty string otherwise.
  String get openBracket => isObject ? '{' : (isArray ? '[' : '');

  /// The closing bracket for a collection, or an empty string otherwise.
  String get closeBracket => isClosingBracket
      ? (closesObject ? '}' : ']')
      : (isObject ? '}' : (isArray ? ']' : ''));

  /// Whether the ancestor at guide [column] continues below this row.
  @internal
  bool guideContinuesAt(int column) =>
      column >= 0 &&
      column < kMaxGuideMaskBits &&
      (ancestorGuideMask & _bit(column)) != 0;

  static int _bit(int depth) =>
      depth >= 0 && depth < kMaxGuideMaskBits ? 1 << depth : 0;
}
