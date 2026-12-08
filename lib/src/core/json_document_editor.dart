import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_edit.dart';
import 'json_edit_validation.dart';
import 'json_node.dart';
import 'json_parser.dart';

/// Applies a [JsonEdit] to a [JsonDocument] with incremental re-flattening.
///
/// Internal plumbing for `JsonDocument.applyEdit`: the editor owns a mutable
/// copy of the flat node list, splices only the affected range, and repairs the
/// derived metadata (`flatIndex`, `subtreeEndIndex`, `childCount`, `depth`,
/// `path`, `arrayIndex`, `hasNextSibling`, and `ancestorGuideMask`) so the
/// result is indistinguishable from a fresh parse. Node ids of surviving nodes
/// are preserved.
@internal
class JsonDocumentEditor {
  /// Creates an editor for the given document.
  JsonDocumentEditor(
    this._document, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
  }) : _maxDepth = maxDepth, // ignore: prefer_initializing_formals
       _maxNodes = maxNodes, // ignore: prefer_initializing_formals
       _nodes = List<JsonNode>.of(_document.nodes),
       _nextId = _document.nextId,
       _depth = _document.depth;

  final JsonDocument _document;
  final int _maxDepth;
  final int _maxNodes;
  final List<JsonNode> _nodes;
  int _nextId;
  int _depth;

  /// Lazily rebuilt id-to-position map. Only materialized when an edit shifts
  /// nodes; a parsed document keeps its `null` (identity) map.
  Map<JsonNodeId, int>? _index;

  /// Fragment produced while validating an edit, reused when applying it.
  List<JsonNode>? _prepared;

  /// Property name chosen while validating a duplicate edit.
  String? _preparedKey;

  /// Whether positions changed and metadata had to be rebuilt.
  bool _structural = false;

  static const JsonEditValidationResult _valid =
      JsonEditValidationResult.valid();

  /// Validates and applies [edit], then returns the result.
  ///
  /// Built-in structural validation runs first; [validator] runs only for
  /// structurally valid edits.
  JsonEditResult run(JsonEdit edit, JsonEditValidator? validator) {
    final validation = _validate(edit);
    if (!validation.isValid) {
      return JsonEditResult(
        document: _document,
        edit: edit,
        validation: validation,
      );
    }
    if (validator != null) {
      final custom = validator(_document, edit);
      if (!custom.isValid) {
        return JsonEditResult(
          document: _document,
          edit: edit,
          validation: custom,
        );
      }
    }
    final affected = _apply(edit);
    return JsonEditResult(
      document: _buildDocument(),
      edit: edit,
      validation: _valid,
      affectedNodeId: affected,
    );
  }

  // ---------------------------------------------------------------------
  // Lookup helpers
  // ---------------------------------------------------------------------

  JsonNode? _node(JsonNodeId id) => _document.nodeById(id);

  JsonNode? _parentOf(JsonNode node) =>
      node.parentId == null ? null : _document.nodeById(node.parentId!);

  int _subtreeEnd(JsonNode node) =>
      node.isCollection && node.subtreeEndIndex >= node.flatIndex
      ? node.subtreeEndIndex
      : node.flatIndex;

  int _subtreeSize(JsonNode node) => _subtreeEnd(node) - node.flatIndex + 1;

  int _subtreeHeight(JsonNode node) {
    final start = node.flatIndex;
    final end = _subtreeEnd(node);
    var maxDepth = node.depth;
    for (var i = start; i <= end && i < _nodes.length; i++) {
      if (_nodes[i].depth > maxDepth) maxDepth = _nodes[i].depth;
    }
    return maxDepth - node.depth;
  }

  bool _hasChildKey(JsonNode parent, String key) {
    for (final child in _document.childrenOf(parent)) {
      if (child.key == key) return true;
    }
    return false;
  }

  JsonNode? _childWithKey(JsonNode parent, String key) {
    for (final child in _document.childrenOf(parent)) {
      if (child.key == key) return child;
    }
    return null;
  }

  int? _indexOf(JsonNodeId id) {
    final index = _index ??= {
      for (var i = 0; i < _nodes.length; i++) _nodes[i].id: i,
    };
    return index[id];
  }

  // ---------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------

  JsonEditValidationResult _validate(JsonEdit edit) {
    switch (edit) {
      case JsonSetValueEdit(:final targetId, :final value):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket || target.isCircularReference) {
          return _invalidTarget;
        }
        return _prepareFragment(
          value,
          rootId: target.id,
          rootKey: target.key,
          baseDepth: target.depth,
          replacing: _subtreeSize(target),
        );

      case JsonRenameKeyEdit(:final targetId, :final newKey):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket || target.isCircularReference) {
          return _invalidTarget;
        }
        final parent = _parentOf(target);
        if (parent == null || !parent.isObject) return _invalidTarget;
        if (newKey == target.key) return _valid;
        if (_hasChildKey(parent, newKey)) return _duplicateKey;
        return _valid;

      case JsonInsertEdit(
        :final parentId,
        :final value,
        :final key,
        :final index,
      ):
        final parent = _node(parentId);
        if (parent == null) return _nodeNotFound;
        if (!parent.isCollection) return _invalidParent;
        if (parent.isObject) {
          if (key == null) return _missingKey;
          if (_hasChildKey(parent, key)) return _duplicateKey;
        } else if (index != null && (index < 0 || index > parent.childCount)) {
          return _invalidArrayIndex;
        }
        return _prepareFragment(
          value,
          rootId: JsonNodeId(_nextId++),
          rootKey: parent.isObject ? key : null,
          baseDepth: parent.depth + 1,
          replacing: 0,
        );

      case JsonRemoveEdit(:final targetId):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket) return _invalidTarget;
        if (target.parentId == null) return _cannotRemoveRoot;
        return _valid;

      case JsonMoveEdit(
        :final targetId,
        :final newParentId,
        :final index,
        :final newKey,
      ):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket) return _invalidTarget;
        if (target.parentId == null) return _cannotMoveRoot;
        final parent = _node(newParentId);
        if (parent == null) return _nodeNotFound;
        if (!parent.isCollection) return _invalidParent;
        if (_document.isWithinSubtree(parent, target)) {
          return _cannotMoveIntoSelf;
        }
        if (parent.depth + 1 + _subtreeHeight(target) > _maxDepth) {
          return _maxDepthExceeded;
        }
        if (parent.isObject) {
          final key = newKey ?? target.key;
          if (key == null) return _missingKey;
          final existing = _childWithKey(parent, key);
          if (existing != null && existing.id != target.id) {
            return _duplicateKey;
          }
        } else if (index != null && (index < 0 || index > parent.childCount)) {
          return _invalidArrayIndex;
        }
        return _valid;

      case JsonDuplicateEdit(:final targetId, :final newKey):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket) return _invalidTarget;
        if (target.parentId == null) return _cannotDuplicateRoot;
        final parent = _parentOf(target)!;
        if (parent.isObject) {
          if (newKey != null) {
            if (_hasChildKey(parent, newKey)) return _duplicateKey;
            _preparedKey = newKey;
          } else {
            _preparedKey = _autoCopyKey(parent, target.key!);
          }
        } else {
          _preparedKey = null;
        }
        if (_nodes.length + _subtreeSize(target) > _maxNodes) {
          return _maxNodesExceeded;
        }
        return _valid;

      case JsonChangeTypeEdit(
        :final targetId,
        :final newKind,
        :final initialValue,
      ):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket || target.isCircularReference) {
          return _invalidTarget;
        }
        if (newKind == JsonNodeKind.closingBracket ||
            newKind == JsonNodeKind.circularReference) {
          return _invalidKind;
        }
        final Object? effective;
        if (initialValue != null) {
          if (!_matchesKind(initialValue, newKind)) return _invalidValue;
          effective = initialValue;
        } else {
          effective = _defaultFor(newKind);
        }
        return _prepareFragment(
          effective,
          rootId: target.id,
          rootKey: target.key,
          baseDepth: target.depth,
          replacing: _subtreeSize(target),
        );
    }
  }

  static const JsonEditValidationResult _nodeNotFound =
      JsonEditValidationResult.invalid(
        'The target node does not exist.',
        code: JsonEditErrorCode.nodeNotFound,
      );
  static const JsonEditValidationResult _invalidTarget =
      JsonEditValidationResult.invalid(
        'The target node cannot be edited.',
        code: JsonEditErrorCode.invalidTarget,
      );
  static const JsonEditValidationResult _invalidParent =
      JsonEditValidationResult.invalid(
        'The destination is not an object or array.',
        code: JsonEditErrorCode.invalidParent,
      );
  static const JsonEditValidationResult _missingKey =
      JsonEditValidationResult.invalid(
        'An object property needs a key.',
        code: JsonEditErrorCode.missingKey,
      );
  static const JsonEditValidationResult _duplicateKey =
      JsonEditValidationResult.invalid(
        'A sibling already uses that key.',
        code: JsonEditErrorCode.duplicateKey,
      );
  static const JsonEditValidationResult _invalidArrayIndex =
      JsonEditValidationResult.invalid(
        'The array index is out of range.',
        code: JsonEditErrorCode.invalidArrayIndex,
      );
  static const JsonEditValidationResult _invalidKind =
      JsonEditValidationResult.invalid(
        'The requested kind cannot be created by an edit.',
        code: JsonEditErrorCode.invalidKind,
      );
  static const JsonEditValidationResult _invalidValue =
      JsonEditValidationResult.invalid(
        'The value is not JSON-compatible with the requested kind.',
        code: JsonEditErrorCode.invalidValue,
      );
  static const JsonEditValidationResult _maxDepthExceeded =
      JsonEditValidationResult.invalid(
        'The edit would exceed the maximum depth.',
        code: JsonEditErrorCode.maxDepthExceeded,
      );
  static const JsonEditValidationResult _maxNodesExceeded =
      JsonEditValidationResult.invalid(
        'The edit would exceed the maximum node count.',
        code: JsonEditErrorCode.maxNodesExceeded,
      );
  static const JsonEditValidationResult _cannotRemoveRoot =
      JsonEditValidationResult.invalid(
        'The root node cannot be removed.',
        code: JsonEditErrorCode.cannotRemoveRoot,
      );
  static const JsonEditValidationResult _cannotMoveRoot =
      JsonEditValidationResult.invalid(
        'The root node cannot be moved.',
        code: JsonEditErrorCode.cannotMoveRoot,
      );
  static const JsonEditValidationResult _cannotDuplicateRoot =
      JsonEditValidationResult.invalid(
        'The root node cannot be duplicated.',
        code: JsonEditErrorCode.cannotDuplicateRoot,
      );
  static const JsonEditValidationResult _cannotMoveIntoSelf =
      JsonEditValidationResult.invalid(
        'A node cannot be moved into itself or its own descendants.',
        code: JsonEditErrorCode.cannotMoveIntoSelf,
      );

  /// Generates a collision-free `${key}_copy`, `${key}_copy2`, ... name.
  String _autoCopyKey(JsonNode parent, String key) {
    final siblings = <String?>{
      for (final child in _document.childrenOf(parent)) child.key,
    };
    var candidate = '${key}_copy';
    var suffix = 2;
    while (siblings.contains(candidate)) {
      candidate = '${key}_copy$suffix';
      suffix++;
    }
    return candidate;
  }

  bool _matchesKind(Object value, JsonNodeKind kind) => switch (kind) {
    JsonNodeKind.object => value is Map,
    JsonNodeKind.array => value is List,
    JsonNodeKind.string => value is String,
    JsonNodeKind.number => value is num,
    JsonNodeKind.boolean => value is bool,
    _ => false,
  };

  Object? _defaultFor(JsonNodeKind kind) => switch (kind) {
    JsonNodeKind.object => <String, Object?>{},
    JsonNodeKind.array => <Object?>[],
    JsonNodeKind.string => '',
    JsonNodeKind.number => 0,
    JsonNodeKind.boolean => false,
    _ => null,
  };

  /// Parses [value] as a standalone fragment and records it in [_prepared].
  ///
  /// The fragment root keeps [rootId]; every other node is assigned a fresh id
  /// from [_nextId]. Depth and node limits are enforced during parsing so an
  /// oversized payload is rejected instead of crashing.
  JsonEditValidationResult _prepareFragment(
    Object? value, {
    required JsonNodeId rootId,
    required String? rootKey,
    required int baseDepth,
    required int replacing,
  }) {
    final availableDepth = _maxDepth - baseDepth;
    if (availableDepth < 0) return _maxDepthExceeded;

    final budget = _maxNodes - (_nodes.length - replacing);
    if (budget <= 0) return _maxNodesExceeded;

    final JsonDocument parsed;
    try {
      // Wrapping in a list treats [value] as data even when it is a String
      // (which the parser would otherwise decode as JSON text).
      parsed = JsonDocument.parse(
        <Object?>[value],
        maxDepth: availableDepth + 1,
        maxNodes: budget + 2,
      );
    } on FormatException catch (error) {
      return error.message.contains('too many nodes')
          ? _maxNodesExceeded
          : _maxDepthExceeded;
    } on ArgumentError {
      return _invalidValue;
    }

    final raw = parsed.nodes.sublist(1, parsed.nodes.length - 1);
    if (raw.length > budget) return _maxNodesExceeded;

    final fragment = <JsonNode>[];
    for (var i = 0; i < raw.length; i++) {
      final node = raw[i];
      fragment.add(
        node.copyWith(
          id: i == 0 ? rootId : JsonNodeId(_nextId++),
          key: i == 0 ? rootKey : node.key,
        ),
      );
    }
    _prepared = fragment;
    return _valid;
  }

  // ---------------------------------------------------------------------
  // Application
  // ---------------------------------------------------------------------

  JsonNodeId? _apply(JsonEdit edit) {
    switch (edit) {
      case JsonSetValueEdit(:final targetId):
        return _applyValue(_node(targetId)!);

      case JsonRenameKeyEdit(:final targetId, :final newKey):
        final target = _node(targetId)!;
        _nodes[target.flatIndex] = target.copyWith(key: newKey);
        _repairPathsFrom(target.flatIndex);
        return target.id;

      case JsonInsertEdit(:final parentId, :final index):
        final parent = _node(parentId)!;
        final position = _insertPosition(parent, parent.isArray ? index : null);
        final fragment = _prepared!;
        _nodes.insertAll(position, fragment);
        _rebuild();
        return fragment.first.id;

      case JsonRemoveEdit(:final targetId):
        final target = _node(targetId)!;
        final start = target.flatIndex;
        final stop = _clampEnd(_subtreeEnd(target));
        _nodes.removeRange(start, stop);
        _rebuild();
        return targetId;

      case JsonMoveEdit(:final targetId, :final newParentId, :final index):
        return _applyMove(targetId, newParentId, index, edit.newKey);

      case JsonDuplicateEdit(:final targetId):
        final target = _node(targetId)!;
        final start = target.flatIndex;
        final end = _subtreeEnd(target);
        final clones = <JsonNode>[];
        for (var i = start; i <= end; i++) {
          final node = _nodes[i];
          clones.add(
            node.copyWith(
              id: JsonNodeId(_nextId++),
              key: i == start ? _preparedKey : node.key,
            ),
          );
        }
        _nodes.insertAll(end + 1, clones);
        _rebuild();
        return clones.first.id;

      case JsonChangeTypeEdit(:final targetId):
        return _applyValue(_node(targetId)!);
    }
  }

  /// Replaces a node's subtree with the prepared fragment, preserving its id.
  JsonNodeId _applyValue(JsonNode target) {
    final fragment = _prepared!;
    final start = target.flatIndex;
    final stop = _clampEnd(_subtreeEnd(target));

    if (stop == start + 1 &&
        fragment.length == 1 &&
        !fragment.first.isCollection) {
      // Same-size primitive swap: no positions shift, so the id map and all
      // metadata stay valid.
      _nodes[start] = target.copyWith(
        kind: fragment.first.kind,
        value: fragment.first.value,
        subtreeEndIndex: -1,
        childCount: 0,
        closesObject: false,
      );
      return target.id;
    }

    _nodes.replaceRange(start, stop, fragment);
    _rebuild();
    return target.id;
  }

  JsonNodeId _applyMove(
    JsonNodeId targetId,
    JsonNodeId newParentId,
    int? index,
    String? newKey,
  ) {
    final target = _node(targetId)!;
    final start = target.flatIndex;
    final stop = _clampEnd(_subtreeEnd(target));
    final moved = _nodes.sublist(start, stop);
    _nodes.removeRange(start, stop);
    // Refresh positions before locating the destination.
    _rebuild();

    final parentIndex = _index![newParentId]!;
    final parent = _nodes[parentIndex];
    var destination = index;
    if (parent.isArray) {
      if (destination != null && destination > parent.childCount) {
        destination = parent.childCount;
      }
    }
    final position = _insertPosition(
      parent,
      parent.isArray ? destination : null,
    );

    moved[0] = parent.isObject
        ? moved[0].copyWith(key: newKey ?? target.key)
        : moved[0].copyWith(key: null);

    _nodes.insertAll(position, moved);
    _rebuild();
    return targetId;
  }

  int _clampEnd(int end) => end + 1 > _nodes.length ? _nodes.length : end + 1;

  /// Position at which a new child of [parent] should be inserted.
  int _insertPosition(JsonNode parent, int? index) {
    final end = parent.subtreeEndIndex >= parent.flatIndex
        ? parent.subtreeEndIndex
        : parent.flatIndex + 1;
    if (!parent.isArray) {
      return end > _nodes.length ? _nodes.length : end;
    }
    final target = index ?? parent.childCount;
    var position = parent.flatIndex + 1;
    var seen = 0;
    while (seen < target && position < end && position < _nodes.length) {
      final child = _nodes[position];
      position = child.isCollection && child.subtreeEndIndex >= position
          ? child.subtreeEndIndex + 1
          : position + 1;
      seen++;
    }
    return position > _nodes.length ? _nodes.length : position;
  }

  /// Recomputes paths for [start] and its descendants after a key rename.
  ///
  /// Positions do not change, so only path strings need repair.
  void _repairPathsFrom(int start) {
    final root = _nodes[start];
    final parentIndex = root.parentId == null ? null : _indexOf(root.parentId!);
    final parentPath = parentIndex == null ? null : _nodes[parentIndex].path;
    _nodes[start] = root.copyWith(path: _pathFor(parentPath, root));

    final end = _subtreeEnd(root);
    for (var i = start + 1; i <= end && i < _nodes.length; i++) {
      final node = _nodes[i];
      if (node.isClosingBracket) {
        final openIndex = node.parentId == null
            ? null
            : _indexOf(node.parentId!);
        if (openIndex != null) {
          _nodes[i] = node.copyWith(path: _nodes[openIndex].path);
        }
        continue;
      }
      final index = node.parentId == null ? null : _indexOf(node.parentId!);
      if (index == null) continue;
      _nodes[i] = node.copyWith(path: _pathFor(_nodes[index].path, node));
    }
  }

  String _pathFor(String? parentPath, JsonNode node) {
    if (parentPath == null) return r'$';
    final arrayIndex = node.arrayIndex;
    if (arrayIndex != null) return '$parentPath[$arrayIndex]';
    final key = node.key;
    return key == null ? parentPath : "$parentPath['${_escapeKey(key)}']";
  }

  // ---------------------------------------------------------------------
  // Metadata rebuild
  // ---------------------------------------------------------------------

  /// Recomputes every derived field from the flat node order.
  ///
  /// The pass is iterative and linear: a stack of open collections assigns
  /// parents, depths, subtree bounds, and child counts, then a forward pass
  /// derives paths, array indices, sibling flags, and guide masks.
  void _rebuild() {
    _structural = true;
    final nodes = _nodes;
    final index = <JsonNodeId, int>{};
    final stack = <int>[];
    final childCounts = List<int>.filled(nodes.length, 0);

    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      index[node.id] = i;
      if (node.isClosingBracket) {
        if (stack.isEmpty) {
          nodes[i] = node.copyWith(flatIndex: i);
          continue;
        }
        final open = stack.removeLast();
        final openNode = nodes[open];
        nodes[open] = openNode.copyWith(flatIndex: open, subtreeEndIndex: i);
        nodes[i] = node.copyWith(
          flatIndex: i,
          parentId: openNode.id,
          depth: openNode.depth,
          closesObject: openNode.isObject,
        );
        continue;
      }
      final parent = stack.isEmpty ? -1 : stack.last;
      nodes[i] = node.copyWith(
        flatIndex: i,
        parentId: parent < 0 ? null : nodes[parent].id,
        depth: parent < 0 ? 0 : nodes[parent].depth + 1,
        childCount: 0,
        subtreeEndIndex: -1,
      );
      if (parent >= 0) childCounts[parent]++;
      if (node.isCollection) stack.add(i);
    }

    for (var i = 0; i < nodes.length; i++) {
      if (nodes[i].isCollection) {
        nodes[i] = nodes[i].copyWith(childCount: childCounts[i]);
      }
    }

    final arrayCounters = <int, int>{};
    var maxDepth = 0;
    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      if (node.isClosingBracket) {
        final open = node.parentId == null ? null : index[node.parentId];
        if (open == null) {
          nodes[i] = node.copyWith(
            depth: 0,
            path: r'$',
            hasNextSibling: false,
            ancestorGuideMask: 0,
          );
          continue;
        }
        final openNode = nodes[open];
        nodes[i] = node.copyWith(
          depth: openNode.depth,
          path: openNode.path,
          hasNextSibling: openNode.hasNextSibling,
          ancestorGuideMask: openNode.ancestorGuideMask,
        );
        continue;
      }

      final parentIndex = node.parentId == null ? null : index[node.parentId];
      final parent = parentIndex == null ? null : nodes[parentIndex];
      final depth = parent == null ? 0 : parent.depth + 1;
      if (depth > maxDepth) maxDepth = depth;

      int? arrayIndex;
      if (parent != null && parent.isArray) {
        final next = arrayCounters[parentIndex!] ?? 0;
        arrayIndex = next;
        arrayCounters[parentIndex] = next + 1;
      }

      final path = parent == null
          ? r'$'
          : parent.path +
                (arrayIndex != null
                    ? '[$arrayIndex]'
                    : (node.key == null ? '' : "['${_escapeKey(node.key!)}']"));

      final end = node.isCollection && node.subtreeEndIndex >= i
          ? node.subtreeEndIndex
          : i;
      final hasNextSibling = parent != null && parent.subtreeEndIndex > end + 1;
      final guideBit = depth > 0 && depth - 1 < kMaxGuideMaskBits
          ? 1 << (depth - 1)
          : 0;
      final guideMask =
          (parent?.ancestorGuideMask ?? 0) | (hasNextSibling ? guideBit : 0);

      nodes[i] = node.copyWith(
        depth: depth,
        path: path,
        arrayIndex: arrayIndex,
        hasNextSibling: hasNextSibling,
        ancestorGuideMask: guideMask,
      );
    }

    _index = index;
    _depth = maxDepth;
  }

  JsonDocument _buildDocument() {
    if (_structural) {
      return JsonDocument.edited(
        _nodes,
        idToIndex: _index,
        nextId: _nextId,
        depth: _depth,
      );
    }
    return JsonDocument.edited(
      _nodes,
      idToIndex: _document.idToIndex,
      nextId: _document.nextId,
      depth: _document.depth,
    );
  }
}

String _escapeKey(String key) =>
    key.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
