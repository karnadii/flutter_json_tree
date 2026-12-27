import 'dart:collection';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'json_decoder.dart';
import 'json_document_editor.dart';
import 'json_duplicate_key.dart';
import 'json_edit.dart';
import 'json_edit_validation.dart';
import 'json_encoder.dart';
import 'json_node.dart';
import 'json_number.dart';
import 'json_parser.dart';
import 'json_path.dart';
import 'json_path_format.dart';
import 'json_pointer.dart';
import 'json_syntax_error.dart';

/// An immutable parsed JSON document.
///
/// Nodes are stored in pre-order. [JsonNodeId]s are stable across edits while
/// [JsonNode.flatIndex] tracks the current position, so [nodeById], [parentOf],
/// and subtree queries stay O(1) or O(children). A freshly parsed document has
/// ids equal to positions and allocates no id lookup map; documents produced by
/// edits carry one.
@immutable
final class JsonDocument {
  /// Wraps already validated [nodes] in an immutable document.
  ///
  /// Internal plumbing for the parser, editor, and tests that need to build
  /// deliberately malformed documents. Consumer code obtains documents from
  /// `JsonDocument.parse`, `JsonDocument.fromValue`, or
  /// `JsonDocumentController`.
  @internal
  JsonDocument.fromNodes(
    Iterable<JsonNode> nodes, {
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) : this._(
         List<JsonNode>.unmodifiable(nodes),
         parseNestedJsonStrings: parseNestedJsonStrings,
         nestedJsonStringMaxLength: nestedJsonStringMaxLength,
       );

  /// Creates an empty document with no root node.
  ///
  /// Distinct from a document holding JSON `null`, which has exactly one
  /// root node of kind [JsonNodeKind.nullValue].
  JsonDocument.empty()
    : this._(
        const <JsonNode>[],
        parseNestedJsonStrings: false,
        nestedJsonStringMaxLength: kDefaultNestedJsonStringMaxLength,
      );

  /// Parses encoded JSON [source] into an immutable document.
  ///
  /// [source] must be valid JSON text, so a quoted string yields a JSON
  /// string root and `null` yields a JSON null root. Use
  /// [JsonDocument.fromValue] to wrap
  /// an already decoded Dart value, including a literal [String].
  ///
  /// [maxDepth] limits accepted nesting depth and [maxNodes] limits total
  /// emitted nodes. Malformed source throws a [JsonSyntaxError]; a result
  /// over the limits also throws a [FormatException].
  ///
  /// Circular references in in-memory collections become
  /// [JsonNodeKind.circularReference] rows rather than string primitives. Shared
  /// references that are not circular are expanded, and an expansion that would
  /// exceed [maxNodes] throws a [FormatException].
  ///
  /// With [parseNestedJsonStrings], string values that decode as JSON objects
  /// or arrays become expandable nested-JSON nodes (see
  /// [JsonNode.hasNestedJson]); the options are remembered on the document so
  /// later edits parse inserted strings the same way.
  factory JsonDocument.parse(
    String source, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) => parseJson(
    source,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
  );

  /// Wraps an already decoded Dart JSON [value] in an immutable document.
  ///
  /// `value` may be a `Map`, `List`, `String`, `num`, `bool`, or `null`. A
  /// string value is treated as data, so `fromValue('false')` is a string
  /// root; use [JsonDocument.parse] for encoded JSON text. Limits and
  /// nested-string behavior match [JsonDocument.parse].
  factory JsonDocument.fromValue(
    Object? value, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) => parseJson(
    value,
    decodeStringInput: false,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
  );

  JsonDocument._(
    List<JsonNode> nodes, {
    this.parseNestedJsonStrings = false,
    this.nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) : _nodes = nodes,
       duplicateKeys = const [],
       depth = _computeDepth(nodes),
       _idToIndex = _computeIdToIndex(nodes),
       _nextId = _computeNextId(nodes);

  /// Creates a document from already-flattened, edited nodes.
  ///
  /// [idToIndex] maps every stable id to its position, or is `null` when ids
  /// still equal positions. [nextId] is the next unused id and [depth] may be
  /// forwarded when the caller already knows it.
  ///
  /// [copyList] defaults to `true` so the document never aliases a caller's
  /// mutable list. Internal callers that already own a fresh working list can
  /// pass `false` to wrap it without a second allocation.
  @internal
  JsonDocument.edited(
    List<JsonNode> nodes, {
    required JsonNodeIndex? idToIndex,
    required int nextId,
    int? depth,
    bool copyList = true,
    this.parseNestedJsonStrings = false,
    this.nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    this.duplicateKeys = const [],
  }) : _nodes = copyList
           ? List<JsonNode>.unmodifiable(nodes)
           : UnmodifiableListView(nodes),
       depth = depth ?? _computeDepth(nodes),
       _idToIndex = idToIndex, // ignore: prefer_initializing_formals
       _nextId = nextId; // ignore: prefer_initializing_formals

  static int _computeDepth(List<JsonNode> nodes) {
    var depth = 0;
    for (final node in nodes) {
      if (node.depth > depth) depth = node.depth;
    }
    return depth;
  }

  /// Builds the id lookup map only when ids differ from positions.
  static JsonNodeIndex? _computeIdToIndex(List<JsonNode> nodes) {
    for (var i = 0; i < nodes.length; i++) {
      if (nodes[i].id.index != i) {
        return JsonNodeIndex(nodes, _computeNextId(nodes));
      }
    }
    return null;
  }

  static int _computeNextId(List<JsonNode> nodes) {
    var next = nodes.length;
    for (final node in nodes) {
      if (node.id.index >= next) next = node.id.index + 1;
    }
    return next;
  }

  final List<JsonNode> _nodes;
  final JsonNodeIndex? _idToIndex;
  final int _nextId;

  /// Whether string values were expanded into nested-JSON children when
  /// this document was parsed. Preserved across edits so inserted strings
  /// parse the same way. See [JsonNode.hasNestedJson].
  final bool parseNestedJsonStrings;

  /// Maximum string length inspected for nested JSON (see
  /// [parseNestedJsonStrings]).
  final int nestedJsonStringMaxLength;

  /// Object keys the parsed source repeated, in source order.
  ///
  /// Only the last value of a repeated key is part of the document, so saving
  /// it drops the earlier ones. Lists the first 100 repeats. Always empty for
  /// a document that was wrapped from a value or produced by an edit.
  final List<JsonDuplicateKey> duplicateKeys;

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

  /// The next unused [JsonNodeId] value in this document.
  @internal
  int get nextId => _nextId;

  /// The id lookup map, or `null` when ids equal flat indices.
  @internal
  JsonNodeIndex? get idToIndex => _idToIndex;

  /// Returns the node with [id], or `null` when no node has that id.
  ///
  /// Lookup is O(1): documents whose ids equal positions index the list
  /// directly, while edited documents use an id-to-position map.
  JsonNode? nodeById(JsonNodeId id) {
    final map = _idToIndex;
    if (map == null) {
      final index = id.index;
      return index >= 0 && index < _nodes.length ? _nodes[index] : null;
    }
    final index = map[id];
    return index == null ? null : _nodes[index];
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

  /// Returns the node that a JSON Pointer (RFC 6901) names, or `null` when
  /// there is none or [pointer] is not valid.
  ///
  /// Reads `/users/0/name` and the form in a `$ref`, `#/users/0/name`. An
  /// empty pointer and `#` are the [root].
  JsonNode? nodeAtPointer(String pointer) {
    final segments = parseJsonPointer(pointer);
    var node = root;
    if (segments == null) return null;
    for (final segment in segments) {
      if (node == null) return null;
      final Object? child = _isArrayLike(node)
          ? jsonPointerIndex(segment)
          : segment;
      if (child == null) return null;
      node = _childAt(node, child);
    }
    return node;
  }

  /// Returns the node at [path], or `null` when any segment does not resolve.
  ///
  /// Each segment is either a [String] object key or an [int] array index,
  /// so `nodeAtPath(['items', 50, 'id'])` needs no JSONPath escaping for
  /// unusual keys. An empty [path] returns the [root]. Segment types are
  /// strict: a [String] never matches an array element and an [int] never
  /// matches an object key, even when the key looks numeric — use `'50'` for
  /// an object property named `50`. Any other segment type, a negative or
  /// out-of-range index, a missing key, or descending into a primitive
  /// returns `null`.
  JsonNode? nodeAtPath(Iterable<Object> path) {
    var current = root;
    for (final segment in path) {
      if (current == null) return null;
      current = _childAt(current, segment);
    }
    return current;
  }

  /// The child of [node] with the key or index [segment], or `null`.
  JsonNode? _childAt(JsonNode node, Object segment) {
    if (segment is String) {
      if (!_isObjectLike(node)) return null;
      for (final child in childrenOf(node)) {
        if (child.key == segment) return child;
      }
    } else if (segment is int) {
      if (!_isArrayLike(node) || segment < 0 || segment >= node.childCount) {
        return null;
      }
      return childrenOf(node).elementAtOrNull(segment);
    }
    return null;
  }

  /// Whether [node] is an object, also one parsed from a string.
  bool _isObjectLike(JsonNode node) =>
      node.isObject ||
      (node.kind == JsonNodeKind.string &&
          node.hasNestedJson &&
          nestedStringOriginIsObject(node));

  /// Whether [node] is an array, also one parsed from a string.
  bool _isArrayLike(JsonNode node) =>
      node.isArray ||
      (node.kind == JsonNodeKind.string &&
          node.hasNestedJson &&
          !nestedStringOriginIsObject(node));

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
  String encodeNode(JsonNode node, {String? indent}) =>
      encodeJsonNode(_nodes, node, indent: indent);

  /// Encodes [selected] nodes as a JSON string (a JSON array when multiple
  /// nodes are provided).
  String encodeSelection(List<JsonNode> selected, {String? indent}) =>
      encodeJsonSelection(_nodes, selected, indent: indent);

  /// Converts the document back to Dart JSON values.
  ///
  /// Returns `null` for an empty document. Object properties become
  /// `Map<String, Object?>`, arrays become `List<Object?>`, and primitives are
  /// returned unchanged. Circular-reference rows become the same
  /// `"[Circular Reference]"` sentinel used by [encodeNode], and non-finite
  /// numbers become `null`, matching JSON encoding.
  ///
  /// Numbers are plain [num]s, so one that Dart cannot hold exactly is
  /// rounded. Set [exactNumbers] to receive a [JsonNumber] for those instead;
  /// passing such a value back to [JsonDocument.fromValue] or an edit keeps
  /// every digit.
  ///
  /// The conversion is iterative: values are rebuilt from the flat list with
  /// an explicit value stack, so deeply nested documents cannot overflow the
  /// call stack.
  Object? toJson({bool exactNumbers = false}) {
    if (_nodes.isEmpty) return null;
    return _buildJsonValue(0, _nodes.length - 1, exactNumbers);
  }

  /// Returns [node]'s subtree as Dart JSON values, with the same semantics
  /// as [toJson] applied to that subtree alone.
  ///
  /// A closing-bracket row resolves to the collection it closes. Malformed
  /// subtree bounds fall back to the node itself.
  @internal
  Object? subtreeJsonValue(JsonNode node, {bool exactNumbers = false}) {
    var root = node;
    if (node.isClosingBracket && node.parentId != null) {
      root = nodeById(node.parentId!) ?? node;
    }
    if (!root.isCollection) return _jsonValueOf(root, exactNumbers);
    final end =
        root.subtreeEndIndex >= root.flatIndex &&
            root.subtreeEndIndex < _nodes.length
        ? root.subtreeEndIndex
        : root.flatIndex;
    return _buildJsonValue(root.flatIndex, end, exactNumbers);
  }

  /// Builds the JSON value for the inclusive node range `start`..`end`
  /// with the iterative value-stack algorithm used by [toJson].
  Object? _buildJsonValue(int start, int end, bool exactNumbers) {
    final values = <_JsonValue>[];
    for (var i = end; i >= start; i--) {
      final node = _nodes[i];
      if (node.isClosingBracket) continue;
      if (!node.isCollection) {
        values.add(_JsonValue(node.key, _jsonValueOf(node, exactNumbers)));
        continue;
      }
      final count = node.childCount;
      final available = count <= values.length ? count : values.length;
      final remaining = values.length - available;
      if (node.kind == JsonNodeKind.string) {
        // Nested-JSON string: re-serialize its (possibly edited) children
        // back into the string this node stands for.
        final encoded = decodeJson(encodeJsonNode(_nodes, node));
        values.length = remaining;
        values.add(_JsonValue(node.key, encoded));
        continue;
      }
      final Object container;
      if (node.isObject) {
        final map = <String, Object?>{};
        for (var k = values.length - 1; k >= remaining; k--) {
          final child = values[k];
          map[child.key ?? ''] = child.value;
        }
        container = map;
      } else {
        container = <Object?>[
          for (var k = values.length - 1; k >= remaining; k--) values[k].value,
        ];
      }
      values.length = remaining;
      values.add(_JsonValue(node.key, container));
    }
    return values.isEmpty ? null : values.last.value;
  }

  /// Encodes the document root as JSON.
  ///
  /// Returns an empty string for an empty document. Pass [indent] for
  /// pretty-printed output; see [encodeNode] for formatting details.
  String encode({String? indent}) {
    final rootNode = root;
    if (rootNode == null) return '';
    return encodeNode(rootNode, indent: indent);
  }

  /// Evaluates a JSONPath [expression] against this document.
  ///
  /// Follows RFC 9535, with names, indices, slices (`[1:3]`), filters
  /// (`[?@.price < 10 && @.stock]`), several selectors (`['a', 'b']`), and
  /// `..` for every level. No node is returned twice.
  ///
  /// Throws a [FormatException] that explains the mistake and its place.
  List<JsonNode> queryJsonPath(String expression) =>
      evaluateJsonPath(_nodes, expression);

  // ---------------------------------------------------------------------
  // Editing
  // ---------------------------------------------------------------------

  /// Applies [edit] and returns the edited document or a validation failure.
  ///
  /// Built-in structural validation always runs first. When it passes,
  /// [validator] may inspect this (pre-edit) document and reject the edit.
  /// [maxDepth] and [maxNodes] bound the resulting document; rejected edits
  /// leave this document unchanged.
  ///
  /// Surviving nodes keep their [JsonNodeId]s, and the result is structurally
  /// equivalent to parsing the edited JSON from scratch.
  JsonEditResult applyEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => _applyEdit(
    edit,
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Applies [edits] in order as one atomic [JsonBatchEdit].
  ///
  /// Every sub-edit is validated against the document produced by the
  /// previous one and shares one monotonic node-id counter. If any sub-edit is
  /// rejected, the whole batch is rolled back and the result carries this
  /// document unchanged plus the failing validation. An empty list is an
  /// applied no-op.
  JsonEditResult applyEdits(
    List<JsonEdit> edits, {
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => applyEdit(
    JsonBatchEdit(edits),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Validates [edit] without keeping an edited document.
  ///
  /// Runs the same built-in checks and [validator] as [applyEdit] and returns
  /// their outcome. This document is never mutated and no edited document is
  /// retained.
  JsonEditValidationResult validateEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) {
    final editor = JsonDocumentEditor(
      this,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
    );
    return editor.validate(edit, validator);
  }

  /// Like [applyEdit], but node ids created by the edit start at [minNextId].
  ///
  /// Used by `JsonTreeEngine` to keep ids monotonic across undo/redo:
  /// after undoing an insert, applying another insert must not reuse the id
  /// the undone edit handed out.
  @internal
  JsonEditResult applyEditWithMinNextId(
    JsonEdit edit, {
    required int minNextId,
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => _applyEdit(
    edit,
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    minNextId: minNextId,
  );

  JsonEditResult _applyEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    required int maxDepth,
    required int maxNodes,
    int? minNextId,
  }) {
    final editor = JsonDocumentEditor(
      this,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
      minNextId: minNextId,
    );
    return editor.run(edit, validator);
  }

  /// Makes [value] the whole document, also when this one is empty.
  JsonEditResult setRoot(
    Object? value, {
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => applyEdit(
    JsonSetRootEdit(value),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Replaces [id]'s value with [value].
  JsonEditResult setValue(
    JsonNodeId id,
    Object? value, {
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => applyEdit(
    JsonSetValueEdit(targetId: id, value: value),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Renames the object property [id] to [newKey].
  JsonEditResult renameKey(
    JsonNodeId id,
    String newKey, {
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonRenameKeyEdit(targetId: id, newKey: newKey),
    validator: validator,
  );

  /// Inserts [value] under [parentId].
  ///
  /// Object parents require [key]. [index] selects the child position for
  /// object and array parents, appending when it is `null`.
  JsonEditResult insert(
    JsonNodeId parentId,
    Object? value, {
    String? key,
    int? index,
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => applyEdit(
    JsonInsertEdit(parentId: parentId, value: value, key: key, index: index),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Removes [id] and, for collections, its whole subtree.
  JsonEditResult remove(JsonNodeId id, {JsonEditValidator? validator}) =>
      applyEdit(JsonRemoveEdit(targetId: id), validator: validator);

  /// Moves [id] under [newParentId].
  ///
  /// [index] selects the position in the new parent, without the node, and [newKey]
  /// renames an object property.
  JsonEditResult move(
    JsonNodeId id,
    JsonNodeId newParentId, {
    int? index,
    String? newKey,
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
  }) => applyEdit(
    JsonMoveEdit(
      targetId: id,
      newParentId: newParentId,
      index: index,
      newKey: newKey,
    ),
    validator: validator,
    maxDepth: maxDepth,
  );

  /// Duplicates [id]'s subtree immediately after it with fresh node ids.
  JsonEditResult duplicate(
    JsonNodeId id, {
    String? newKey,
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => applyEdit(
    JsonDuplicateEdit(targetId: id, newKey: newKey),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Changes [id]'s kind, preserving its id.
  ///
  /// When [initialValue] is `null` a kind-appropriate default is used.
  JsonEditResult changeType(
    JsonNodeId id,
    JsonNodeKind newKind, {
    Object? initialValue,
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => applyEdit(
    JsonChangeTypeEdit(
      targetId: id,
      newKind: newKind,
      initialValue: initialValue,
    ),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Reorders the children of the collection [id] by key or by value.
  ///
  /// See [JsonSortEdit] for ordering and stability semantics. [mode] must
  /// be [JsonSortMode.byValues] for arrays.
  JsonEditResult sortChildren(
    JsonNodeId id, {
    JsonSortMode mode = JsonSortMode.byKeys,
    bool descending = false,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonSortEdit(targetId: id, mode: mode, descending: descending),
    validator: validator,
  );

  /// Replaces this document with the subtree at [id] as the new root.
  ///
  /// Implemented as setting the current root's value to the subtree's JSON
  /// value, so the root keeps its [JsonNodeId] and the edit is undoable
  /// through the usual history. Extracting the root itself is rejected
  /// with [JsonEditErrorCode.cannotExtractRoot]; circular-reference rows
  /// become the `"[Circular Reference]"` sentinel and non-finite numbers
  /// become `null`, matching [toJson].
  JsonEditResult extractSubtree(
    JsonNodeId id, {
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) => applyEdit(
    JsonExtractSubtreeEdit(targetId: id),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Returns the canonical matches for a JSONPath [expression]: closing
  /// brackets dropped, duplicates removed, and any match nested inside
  /// another match dropped in favor of the outermost match, in document
  /// order. Bulk operations use this so nested matches never target nodes
  /// replaced by an ancestor's edit.
  ///
  /// Throws a [FormatException] for malformed expressions, like
  /// [queryJsonPath].
  @internal
  List<JsonNode> canonicalJsonPathMatches(String expression) {
    final sorted =
        queryJsonPath(expression)
            .where((node) => !node.isClosingBracket)
            .toList()
          ..sort((a, b) => a.flatIndex.compareTo(b.flatIndex));
    final result = <JsonNode>[];
    var coveredUntil = -1;
    for (final match in sorted) {
      if (match.flatIndex <= coveredUntil) continue;
      result.add(match);
      coveredUntil =
          match.isCollection && match.subtreeEndIndex >= match.flatIndex
          ? match.subtreeEndIndex
          : match.flatIndex;
    }
    return result;
  }

  /// Returns the topmost nodes outside the subtrees rooted at
  /// [canonicalMatches] (as from [canonicalJsonPathMatches]): removing
  /// exactly these prunes every collection to the paths leading to a match
  /// while keeping matched subtrees intact.
  @internal
  List<JsonNode> filterRootsForMatches(List<JsonNode> canonicalMatches) {
    final keep = <JsonNodeId>{};
    final matchedRoots = <JsonNodeId>{};
    for (final match in canonicalMatches) {
      if (!matchedRoots.add(match.id)) continue;
      var current = match;
      while (keep.add(current.id)) {
        final parentId = current.parentId;
        if (parentId == null) break;
        final parent = nodeById(parentId);
        if (parent == null) break;
        current = parent;
      }
    }
    final roots = <JsonNode>[];
    var skipUntil = -1;
    for (final node in _nodes) {
      if (node.flatIndex <= skipUntil || node.isClosingBracket) continue;
      if (matchedRoots.contains(node.id)) {
        if (node.isCollection && node.subtreeEndIndex >= node.flatIndex) {
          skipUntil = node.subtreeEndIndex;
        }
        continue;
      }
      if (keep.contains(node.id)) continue;
      roots.add(node);
      skipUntil = node.isCollection && node.subtreeEndIndex >= node.flatIndex
          ? node.subtreeEndIndex
          : node.flatIndex;
    }
    return roots;
  }

  /// Applies [transform] to the JSON value of every canonical match of
  /// [expression] (see [canonicalJsonPathMatches]) as one atomic edit.
  ///
  /// [transform] receives the match subtree's JSON value (the same values
  /// [toJson] produces) and must return a JSON-compatible replacement.
  /// When nothing matches, the result is an applied no-op. Malformed
  /// expressions throw a [FormatException]; errors thrown by [transform]
  /// propagate and leave the document unchanged.
  JsonEditResult transformJsonPath(
    String expression,
    Object? Function(Object? value) transform, {
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) {
    final matches = canonicalJsonPathMatches(expression);
    return applyEdits(
      [
        for (final match in matches)
          JsonSetValueEdit(
            targetId: match.id,
            value: transform(subtreeJsonValue(match)),
          ),
      ],
      validator: validator,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
    );
  }

  /// Prunes the document to canonical matches of [expression] as one
  /// atomic edit (see [filterRootsForMatches]): matched subtrees are kept
  /// whole, their ancestors are kept, and every other node is removed.
  ///
  /// When nothing matches, the result is an applied no-op. Malformed
  /// expressions throw a [FormatException].
  JsonEditResult filterJsonPath(
    String expression, {
    JsonEditValidator? validator,
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) {
    final matches = canonicalJsonPathMatches(expression);
    if (matches.isEmpty) {
      return applyEdits(
        const [],
        validator: validator,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
      );
    }
    return applyEdits(
      [
        for (final root in filterRootsForMatches(matches))
          JsonRemoveEdit(targetId: root.id),
      ],
      validator: validator,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
    );
  }

  /// Formats [node]'s location in the requested [format].
  ///
  /// Segments are collected by walking [parentOf] from [node] up to the root,
  /// so the cost is O(depth) and deeply nested documents cannot overflow the
  /// stack. Closing-bracket rows format like the collection they close,
  /// matching [JsonNode.path].
  ///
  /// - [JsonPathFormat.jsonPath] (the default) produces
  ///   `$.users[0].name`, bracketing keys that are not identifiers:
  ///   `$['first name']`. The root is `$`.
  /// - [JsonPathFormat.javaScript] produces `data.users[0].name` with
  ///   double-quoted brackets for non-identifiers: `data["first name"]`. The
  ///   root is [javaScriptRoot] (default `data`).
  /// - [JsonPathFormat.jq] produces `.users[0].name` and `."first name"`.
  ///   The root is `.`.
  /// - [JsonPathFormat.jsonPointer] produces `/users/0/name`, and
  ///   [JsonPathFormat.jsonPointerFragment] `#/users/0/name`. The root is an
  ///   empty string or `#`.
  String formatPath(
    JsonNode node, {
    JsonPathFormat format = JsonPathFormat.jsonPath,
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
      case JsonPathFormat.jsonPath:
        buffer.write(r'$');
        for (var i = segments.length - 1; i >= 0; i--) {
          _writeJsonPathSegment(buffer, segments[i]);
        }
      case JsonPathFormat.javaScript:
        buffer.write(javaScriptRoot);
        for (var i = segments.length - 1; i >= 0; i--) {
          _writeJavaScriptSegment(buffer, segments[i]);
        }
      case JsonPathFormat.jq:
        for (var i = segments.length - 1; i >= 0; i--) {
          _writeJqSegment(buffer, segments[i]);
        }
        if (buffer.isEmpty) buffer.write('.');
      case JsonPathFormat.jsonPointer || JsonPathFormat.jsonPointerFragment:
        return formatJsonPointer([
          for (final segment in segments.reversed)
            segment.key ?? segment.arrayIndex!,
        ], fragment: format == JsonPathFormat.jsonPointerFragment);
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

/// A converted JSON value paired with its object key (if any).
class _JsonValue {
  const _JsonValue(this.key, this.value);

  final String? key;
  final Object? value;
}

/// Converts one node's payload to its Dart JSON representation.
Object? _jsonValueOf(JsonNode node, bool exactNumbers) {
  if (node.isCircularReference) return '[Circular Reference]';
  final value = exactNumbers ? node.exactValue : node.value;
  if (value is num && !value.isFinite) return null;
  return value;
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

/// Where each node of an edited document is in its flat list, by id.
@internal
final class JsonNodeIndex {
  /// Indexes [nodes], whose ids are all below [nextId].
  factory JsonNodeIndex(List<JsonNode> nodes, int nextId) {
    // Ids are never used twice, so they get sparse after many edits.
    if (nextId > 4 * nodes.length + 1024) {
      return JsonNodeIndex._(null, {
        for (var i = 0; i < nodes.length; i++) nodes[i].id: i,
      });
    }
    final positions = Int32List(nextId);
    for (var i = 0; i < nodes.length; i++) {
      positions[nodes[i].id.index] = i + 1;
    }
    return JsonNodeIndex._(positions, null);
  }

  JsonNodeIndex._(this._positions, this._map);

  /// One more than the position of each id, and 0 for ids that are gone.
  final Int32List? _positions;
  final Map<JsonNodeId, int>? _map;

  /// The position of the node with [id], or `null`.
  int? operator [](JsonNodeId id) {
    final positions = _positions;
    if (positions == null) return _map![id];
    final index = id.index;
    if (index < 0 || index >= positions.length) return null;
    final position = positions[index];
    return position == 0 ? null : position - 1;
  }
}
