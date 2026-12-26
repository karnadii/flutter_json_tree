import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_edit.dart';
import 'json_edit_validation.dart';
import 'json_node.dart';
import 'json_number.dart';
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
    int? minNextId,
  }) : _maxDepth = maxDepth, // ignore: prefer_initializing_formals
       _maxNodes = maxNodes, // ignore: prefer_initializing_formals
       _nextId = minNextId != null && minNextId > _document.nextId
           ? minNextId
           : _document.nextId,
       _depth = _document.depth;

  final JsonDocument _document;
  final int _maxDepth;
  final int _maxNodes;

  /// Mutable working copy of the node list, created on the first mutation.
  ///
  /// Validation reads [_document]'s immutable list directly, so a rejected
  /// edit never pays for copying the document's nodes.
  List<JsonNode>? _working;

  List<JsonNode> get _nodes => _working ?? _document.nodes;

  void _beginMutation() => _working ??= List<JsonNode>.of(_document.nodes);

  int _nextId;
  int _depth;

  /// Lazily rebuilt id-to-position map. Only materialized when an edit shifts
  /// nodes; a parsed document keeps its `null` (identity) map.
  Map<JsonNodeId, int>? _index;

  /// Fragment produced while validating an edit, reused when applying it.
  List<JsonNode>? _prepared;

  /// Fast-path plain scalar replacement computed without parsing a wrapper list.
  ({JsonNodeKind kind, Object? value})? _preparedScalar;

  /// Property name chosen while validating a duplicate edit.
  String? _preparedKey;

  /// Whether positions changed and metadata had to be rebuilt.
  bool _structural = false;

  static const JsonEditValidationResult _valid =
      JsonEditValidationResult.valid();

  /// Sentinel distinguishing "field not requested" from an explicit `null`.
  static const Object _unset = Object();

  /// Validates and applies [edit], then returns the result.
  ///
  /// Built-in structural validation runs first; [validator] runs only for
  /// structurally valid edits.
  JsonEditResult run(JsonEdit edit, JsonEditValidator? validator) {
    if (edit is JsonBatchEdit) return _runBatch(edit, validator);
    final validation = _validate(edit);
    if (!validation.isValid) {
      return JsonEditResult(
        document: _document,
        edit: edit,
        validation: validation,
      );
    }
    if (validator != null) {
      final custom = _normalizedValidatorResult(validator(_document, edit));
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

  /// Validates [edit] without keeping an edited document.
  ///
  /// Built-in structural validation runs first; [validator] runs only for
  /// structurally valid edits. Batch edits are validated step by step against
  /// evolving intermediate documents, which are discarded afterwards.
  JsonEditValidationResult validate(
    JsonEdit edit,
    JsonEditValidator? validator,
  ) {
    if (edit is JsonBatchEdit) return _validateBatch(edit, validator);
    final validation = _validate(edit);
    if (!validation.isValid) return validation;
    if (validator != null) {
      final custom = _normalizedValidatorResult(validator(_document, edit));
      if (!custom.isValid) return custom;
    }
    return _valid;
  }

  /// Normalizes a custom validator rejection to
  /// [JsonEditValidationSource.validator].
  static JsonEditValidationResult _normalizedValidatorResult(
    JsonEditValidationResult result,
  ) {
    if (result.isValid || result.source == JsonEditValidationSource.validator) {
      return result;
    }
    return JsonEditValidationResult.invalid(
      result.message ?? 'The edit was rejected.',
      code: result.code ?? JsonEditErrorCode.rejectedByValidator,
      source: JsonEditValidationSource.validator,
    );
  }

  /// Applies every sub-edit in order, rolling the whole batch back on the
  /// first rejection.
  JsonEditResult _runBatch(JsonBatchEdit batch, JsonEditValidator? validator) {
    if (batch.edits.isEmpty) {
      return JsonEditResult(
        document: _document,
        edit: batch,
        validation: _valid,
        affectedNodeId: null,
      );
    }
    final fast = _tryRunBatchFast(batch, validator);
    if (fast != null) return fast;
    var current = _document;
    var nextId = _nextId;
    JsonNodeId? affected;
    for (final sub in batch.edits) {
      final result = current.applyEditWithMinNextId(
        sub,
        minNextId: nextId,
        validator: validator,
        maxDepth: _maxDepth,
        maxNodes: _maxNodes,
      );
      if (!result.applied) {
        return JsonEditResult(
          document: _document,
          edit: batch,
          validation: result.validation,
        );
      }
      current = result.document;
      if (current.nextId > nextId) nextId = current.nextId;
      if (result.affectedNodeId != null) affected = result.affectedNodeId;
    }
    return JsonEditResult(
      document: current,
      edit: batch,
      validation: _valid,
      affectedNodeId: affected,
    );
  }

  JsonEditResult? _tryRunBatchFast(
    JsonBatchEdit batch,
    JsonEditValidator? validator,
  ) {
    if (validator != null || batch.edits.isEmpty) return null;
    if (batch.edits.every((edit) => edit is JsonRemoveEdit)) {
      return _runBatchRemoves(batch, [
        for (final edit in batch.edits) edit as JsonRemoveEdit,
      ]);
    }
    if (batch.edits.every(
      (edit) => edit is JsonSetValueEdit || edit is JsonRenameKeyEdit,
    )) {
      return _runBatchLeafUpdates(batch);
    }
    return null;
  }

  /// Checks whether [value] is a scalar that never changes tree structure.
  bool _isPlainScalarValue(Object? value) {
    if (value == null || value is bool || value is JsonNumber) return true;
    if (value is num) return value.isFinite;
    if (value is! String) return false;
    if (_document.parseNestedJsonStrings &&
        value.length <= _document.nestedJsonStringMaxLength) {
      final trimmed = value.trimLeft();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) return false;
    }
    return true;
  }

  /// Applies same-size primitive value swaps and/or in-place object key renames
  /// in one pass, avoiding `O(K * N)` full-document rebuilds while matching
  /// sequential validation and duplicate-key rules.
  JsonEditResult? _runBatchLeafUpdates(JsonBatchEdit batch) {
    var hasRenames = false;
    final currentKeys = <JsonNodeId, String>{};
    final siblingKeys = <JsonNodeId, Map<String, JsonNodeId>>{};

    for (final edit in batch.edits) {
      if (edit is JsonSetValueEdit) {
        final target = _node(edit.targetId);
        if (target == null || target.isClosingBracket || target.isCollection) {
          return null;
        }
        if (!_isPlainScalarValue(edit.exactValue)) return null;
      } else if (edit is JsonRenameKeyEdit) {
        hasRenames = true;
        final target = _node(edit.targetId);
        if (target == null || target.isClosingBracket) return null;
        final parent = _parentOf(target);
        if (parent == null || !_isObjectLike(parent)) return null;
        final siblings = siblingKeys.putIfAbsent(parent.id, () {
          final map = <String, JsonNodeId>{};
          for (final child in _document.childrenOf(parent)) {
            if (child.key != null) map[child.key!] = child.id;
          }
          return map;
        });
        final curKey = currentKeys[target.id] ?? target.key!;
        if (edit.newKey == curKey) continue;
        final existing = siblings[edit.newKey];
        if (existing != null && existing != target.id) {
          // Delegate to sequential execution to return the exact rollback error.
          return null;
        }
        siblings.remove(curKey);
        siblings[edit.newKey] = target.id;
        currentKeys[target.id] = edit.newKey;
      }
    }

    _beginMutation();
    final renamedIndices = hasRenames ? <int>[] : null;
    for (final edit in batch.edits) {
      if (edit is JsonSetValueEdit) {
        final index = _node(edit.targetId)!.flatIndex;
        _nodes[index] = _nodes[index].copyWith(
          kind: _kindOfValue(edit.exactValue),
          value: edit.exactValue,
          hasNestedJson: false,
          subtreeEndIndex: -1,
          childCount: 0,
          closesObject: false,
        );
      } else if (edit is JsonRenameKeyEdit) {
        final index = _node(edit.targetId)!.flatIndex;
        final current = _nodes[index];
        if (edit.newKey != current.key) {
          _nodes[index] = _reshape(current, key: edit.newKey);
          renamedIndices!.add(index);
        }
      }
    }

    if (renamedIndices != null && renamedIndices.isNotEmpty) {
      renamedIndices.sort();
      var coveredUntil = -1;
      for (final start in renamedIndices) {
        if (start <= coveredUntil) continue;
        _repairPathsFrom(start);
        final end = _subtreeEnd(_nodes[start]);
        if (end > coveredUntil) coveredUntil = end;
      }
    }

    return JsonEditResult(
      document: _buildDocument(),
      edit: batch,
      validation: _valid,
      affectedNodeId: switch (batch.edits.last) {
        JsonSetValueEdit(:final targetId) => targetId,
        JsonRenameKeyEdit(:final targetId) => targetId,
        _ => null,
      },
    );
  }

  JsonNodeKind _kindOfValue(Object? value) => switch (value) {
    String() => JsonNodeKind.string,
    num() || JsonNumber() => JsonNodeKind.number,
    bool() => JsonNodeKind.boolean,
    _ => JsonNodeKind.nullValue,
  };

  /// Applies disjoint subtree removals in one pass with a single rebuild.
  JsonEditResult? _runBatchRemoves(
    JsonBatchEdit batch,
    List<JsonRemoveEdit> edits,
  ) {
    final ranges = <({int start, int stop})>[];
    for (final edit in edits) {
      final target = _node(edit.targetId);
      if (target == null ||
          target.isClosingBracket ||
          target.parentId == null) {
        return null;
      }
      ranges.add((
        start: target.flatIndex,
        stop: _clampEnd(_subtreeEnd(target)),
      ));
    }
    ranges.sort((a, b) => a.start.compareTo(b.start));
    for (var i = 1; i < ranges.length; i++) {
      if (ranges[i].start < ranges[i - 1].stop) return null;
    }
    final sourceNodes = _document.nodes;
    final kept = <JsonNode>[];
    var nextRange = 0;
    for (var i = 0; i < sourceNodes.length; i++) {
      if (nextRange < ranges.length && i >= ranges[nextRange].stop) {
        nextRange++;
      }
      if (nextRange < ranges.length &&
          i >= ranges[nextRange].start &&
          i < ranges[nextRange].stop) {
        continue;
      }
      kept.add(sourceNodes[i]);
    }
    _working = kept;
    _rebuild();
    return JsonEditResult(
      document: _buildDocument(),
      edit: batch,
      validation: _valid,
      affectedNodeId: edits.last.targetId,
    );
  }

  /// Validates every sub-edit in order against evolving intermediate
  /// documents.
  JsonEditValidationResult _validateBatch(
    JsonBatchEdit batch,
    JsonEditValidator? validator,
  ) {
    var current = _document;
    var nextId = _nextId;
    for (final sub in batch.edits) {
      final result = current.applyEditWithMinNextId(
        sub,
        minNextId: nextId,
        validator: validator,
        maxDepth: _maxDepth,
        maxNodes: _maxNodes,
      );
      if (!result.applied) return result.validation;
      current = result.document;
      if (current.nextId > nextId) nextId = current.nextId;
    }
    return _valid;
  }

  // ---------------------------------------------------------------------
  // Lookup helpers
  // ---------------------------------------------------------------------

  JsonNode? _node(JsonNodeId id) => _document.nodeById(id);

  /// Whether [node] behaves as an object parent for edit purposes: a real
  /// object, or a nested-JSON string that originated from an object.
  bool _isObjectLike(JsonNode node) =>
      node.isObject ||
      (node.kind == JsonNodeKind.string &&
          node.hasNestedJson &&
          nestedStringOriginIsObject(node));

  /// Whether [node] behaves as an array parent (see [_isObjectLike]).
  bool _isArrayLike(JsonNode node) =>
      node.isArray ||
      (node.kind == JsonNodeKind.string &&
          node.hasNestedJson &&
          !nestedStringOriginIsObject(node));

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

  // ---------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------

  JsonEditValidationResult _validate(JsonEdit edit) {
    switch (edit) {
      case JsonSetValueEdit(:final targetId, exactValue: final value):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket) return _invalidTarget;
        return _prepareFragment(
          value,
          rootId: target.id,
          rootKey: target.key,
          baseDepth: target.depth,
          replacing: _subtreeSize(target),
        );

      case JsonSetRootEdit(exactValue: final value):
        return _prepareFragment(
          value,
          rootId: _document.root?.id ?? JsonNodeId(_nextId++),
          rootKey: null,
          baseDepth: 0,
          replacing: _nodes.length,
        );

      case JsonRenameKeyEdit(:final targetId, :final newKey):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket) return _invalidTarget;
        final parent = _parentOf(target);
        if (parent == null || !_isObjectLike(parent)) return _invalidTarget;
        if (newKey == target.key) return _valid;
        if (_hasChildKey(parent, newKey)) return _duplicateKey;
        return _valid;

      case JsonInsertEdit(
        :final parentId,
        exactValue: final value,
        :final key,
        :final index,
      ):
        final parent = _node(parentId);
        if (parent == null) return _nodeNotFound;
        if (!parent.isCollection) return _invalidParent;
        if (_isObjectLike(parent)) {
          if (key == null) return _missingKey;
          if (_hasChildKey(parent, key)) return _duplicateKey;
        }
        if (index != null && (index < 0 || index > parent.childCount)) {
          return _indexOutOfRange;
        }
        return _prepareFragment(
          value,
          rootId: JsonNodeId(_nextId++),
          rootKey: _isObjectLike(parent) ? key : null,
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
        if (_isObjectLike(parent)) {
          final key = newKey ?? target.key;
          if (key == null) return _missingKey;
          final existing = _childWithKey(parent, key);
          if (existing != null && existing.id != target.id) {
            return _duplicateKey;
          }
        } else if (index != null && (index < 0 || index > parent.childCount)) {
          return _indexOutOfRange;
        }
        return _valid;

      case JsonDuplicateEdit(:final targetId, :final newKey):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket) return _invalidTarget;
        if (target.parentId == null) return _cannotDuplicateRoot;
        final parent = _parentOf(target)!;
        if (_isObjectLike(parent)) {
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
        exactInitialValue: final initialValue,
      ):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket) return _invalidTarget;
        if (newKind == JsonNodeKind.closingBracket ||
            newKind == JsonNodeKind.circularReference) {
          return _invalidKind;
        }
        // Changing to the kind a node already has is a no-op unless a
        // replacement value is supplied: never wipe an existing subtree.
        if (newKind == target.kind && initialValue == null) return _valid;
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

      case JsonSortEdit(:final targetId, :final mode):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (!target.isCollection) return _invalidTarget;
        if (mode == JsonSortMode.byKeys && !_isObjectLike(target)) {
          return _invalidTarget;
        }
        return _valid;

      case JsonExtractSubtreeEdit(:final targetId):
        final target = _node(targetId);
        if (target == null) return _nodeNotFound;
        if (target.isClosingBracket) return _invalidTarget;
        if (target.parentId == null) return _cannotExtractRoot;
        final root = _document.root;
        if (root == null) return _nodeNotFound;
        return _prepareFragment(
          _document.subtreeJsonValue(target, exactNumbers: true),
          rootId: root.id,
          rootKey: root.key,
          baseDepth: root.depth,
          replacing: _subtreeSize(root),
        );

      case JsonBatchEdit():
        // Batches are expanded by [run] and [validate] before they reach a
        // single-edit validation.
        throw StateError(
          'JsonBatchEdit must be dispatched before single-edit validation.',
        );
    }
  }

  static const JsonEditValidationResult _nodeNotFound =
      JsonEditValidationResult.invalid(
        'The target node does not exist.',
        code: JsonEditErrorCode.nodeNotFound,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _invalidTarget =
      JsonEditValidationResult.invalid(
        'The target node cannot be edited.',
        code: JsonEditErrorCode.invalidTarget,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _invalidParent =
      JsonEditValidationResult.invalid(
        'The destination is not an object or array.',
        code: JsonEditErrorCode.invalidParent,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _missingKey =
      JsonEditValidationResult.invalid(
        'An object property needs a key.',
        code: JsonEditErrorCode.missingKey,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _duplicateKey =
      JsonEditValidationResult.invalid(
        'A sibling already uses that key.',
        code: JsonEditErrorCode.duplicateKey,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _indexOutOfRange =
      JsonEditValidationResult.invalid(
        'The child index is out of range.',
        code: JsonEditErrorCode.indexOutOfRange,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _invalidKind =
      JsonEditValidationResult.invalid(
        'The requested kind cannot be created by an edit.',
        code: JsonEditErrorCode.invalidKind,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _invalidValue =
      JsonEditValidationResult.invalid(
        'The value is not JSON-compatible with the requested kind.',
        code: JsonEditErrorCode.invalidValue,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _maxDepthExceeded =
      JsonEditValidationResult.invalid(
        'The edit would exceed the maximum depth.',
        code: JsonEditErrorCode.maxDepthExceeded,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _maxNodesExceeded =
      JsonEditValidationResult.invalid(
        'The edit would exceed the maximum node count.',
        code: JsonEditErrorCode.maxNodesExceeded,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _cannotRemoveRoot =
      JsonEditValidationResult.invalid(
        'The root node cannot be removed.',
        code: JsonEditErrorCode.cannotRemoveRoot,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _cannotExtractRoot =
      JsonEditValidationResult.invalid(
        'The root node cannot be extracted as a new document.',
        code: JsonEditErrorCode.cannotExtractRoot,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _cannotMoveRoot =
      JsonEditValidationResult.invalid(
        'The root node cannot be moved.',
        code: JsonEditErrorCode.cannotMoveRoot,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _cannotDuplicateRoot =
      JsonEditValidationResult.invalid(
        'The root node cannot be duplicated.',
        code: JsonEditErrorCode.cannotDuplicateRoot,
        source: JsonEditValidationSource.builtIn,
      );
  static const JsonEditValidationResult _cannotMoveIntoSelf =
      JsonEditValidationResult.invalid(
        'A node cannot be moved into itself or its own descendants.',
        code: JsonEditErrorCode.cannotMoveIntoSelf,
        source: JsonEditValidationSource.builtIn,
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
    JsonNodeKind.number => value is num || value is JsonNumber,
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
  /// The payload is validated first: non-String map keys, non-finite numbers,
  /// and cyclic collections are rejected so a fragment can never silently
  /// stringify a key, emit a non-finite number, or turn a cycle into a
  /// circular-reference row. The fragment root keeps [rootId]; every other node
  /// is assigned a fresh id from [_nextId]. Depth and node limits are enforced
  /// during parsing so an oversized payload is rejected instead of crashing.
  JsonEditValidationResult _prepareFragment(
    Object? value, {
    required JsonNodeId rootId,
    required String? rootKey,
    required int baseDepth,
    required int replacing,
  }) {
    _prepared = null;
    _preparedScalar = null;
    final payload = _validatePayload(value);
    if (payload != null) return payload;

    final availableDepth = _maxDepth - baseDepth;
    if (availableDepth < 0) return _maxDepthExceeded;

    final budget = _maxNodes - (_nodes.length - replacing);
    if (budget <= 0) return _maxNodesExceeded;

    if (value is! Map && value is! List && _isPlainScalarValue(value)) {
      _preparedScalar = (kind: _kindOfValue(value), value: value);
      return _valid;
    }

    final JsonDocument parsed;
    try {
      // Wrapping in a list treats [value] as data even when it is a String
      // (which the parser would otherwise decode as JSON text).
      parsed = JsonDocument.fromValue(
        <Object?>[value],
        maxDepth: availableDepth + 1,
        maxNodes: budget + 2,
        parseNestedJsonStrings: _document.parseNestedJsonStrings,
        nestedJsonStringMaxLength: _document.nestedJsonStringMaxLength,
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

  /// Rejects payloads that cannot be represented faithfully as JSON.
  ///
  /// Walks maps and lists iteratively with an identity set of the current
  /// ancestor path and a set of already-validated collections, so cyclic
  /// payloads are rejected while shared acyclic DAGs are validated in linear
  /// time (the parser enforces `maxNodes` during expansion). Also rejects
  /// non-String map keys and non-finite numbers anywhere in the payload.
  JsonEditValidationResult? _validatePayload(Object? value) {
    final ancestors = Set<Object?>.identity();
    final validated = Set<Object?>.identity();
    final stack = <Object?>[value];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (current is _LeavePayload) {
        ancestors.remove(current.value);
        validated.add(current.value);
        continue;
      }
      if (current is Map) {
        if (ancestors.contains(current)) return _invalidValue;
        if (validated.contains(current)) continue;
        ancestors.add(current);
        stack.add(_LeavePayload(current));
        for (final entry in current.entries) {
          if (entry.key is! String) return _invalidValue;
          stack.add(entry.value);
        }
      } else if (current is List) {
        if (ancestors.contains(current)) return _invalidValue;
        if (validated.contains(current)) continue;
        ancestors.add(current);
        stack.add(_LeavePayload(current));
        stack.addAll(current);
      } else if (current is num && !current.isFinite) {
        return _invalidValue;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------
  // Application
  // ---------------------------------------------------------------------

  JsonNodeId? _apply(JsonEdit edit) {
    // No-op edits never need the working copy.
    if (edit is JsonRenameKeyEdit) {
      final target = _node(edit.targetId)!;
      if (edit.newKey == target.key) return target.id;
    } else if (edit is JsonChangeTypeEdit) {
      final target = _node(edit.targetId)!;
      if (edit.newKind == target.kind && edit.exactInitialValue == null) {
        return target.id;
      }
    }
    _beginMutation();
    switch (edit) {
      case JsonSetValueEdit(:final targetId):
        return _applyValue(_node(targetId)!);

      case JsonSetRootEdit():
        final root = _document.root;
        if (root != null) return _applyValue(root);
        final scalar = _preparedScalar;
        _nodes.addAll(
          scalar == null
              ? _prepared!
              : [
                  JsonNode(
                    id: JsonNodeId(_nextId - 1),
                    kind: scalar.kind,
                    value: scalar.value,
                    depth: 0,
                    path: r'$',
                  ),
                ],
        );
        _rebuild();
        return _nodes.first.id;

      case JsonRenameKeyEdit(:final targetId, :final newKey):
        final target = _node(targetId)!;
        _nodes[target.flatIndex] = _reshape(target, key: newKey);
        _repairPathsFrom(target.flatIndex);
        return target.id;

      case JsonInsertEdit(:final parentId, :final key, :final index):
        final parent = _node(parentId)!;
        final position = _insertPosition(parent, index);
        if (_preparedScalar != null) {
          final scalar = _preparedScalar!;
          final newNode = JsonNode(
            id: JsonNodeId(_nextId - 1),
            key: _isObjectLike(parent) ? key : null,
            kind: scalar.kind,
            value: scalar.value,
            depth: parent.depth + 1,
            path: parent.path,
            parentId: parent.id,
          );
          _nodes.insert(position, newNode);
          _rebuild();
          return newNode.id;
        }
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

      case JsonSortEdit(:final targetId, :final mode, :final descending):
        return _applySort(targetId, mode, descending: descending);

      case JsonExtractSubtreeEdit(:final targetId):
        return _applyValue(_document.root!, replaced: _node(targetId));

      case JsonBatchEdit():
        // Batches are expanded by [run] before they reach a single-edit
        // application.
        throw StateError(
          'JsonBatchEdit must be dispatched before single-edit application.',
        );
    }
  }

  /// Replaces a node's subtree with the prepared fragment, preserving its id.
  ///
  /// Entries of the new value that were already part of [replaced] (by
  /// default [target] itself) keep their ids too, so expansion and selection
  /// survive replacing a whole collection.
  JsonNodeId _applyValue(JsonNode target, {JsonNode? replaced}) {
    final start = target.flatIndex;
    final stop = _clampEnd(_subtreeEnd(target));

    if (_preparedScalar != null) {
      final scalar = _preparedScalar!;
      if (stop == start + 1) {
        _nodes[start] = target.copyWith(
          kind: scalar.kind,
          value: scalar.value,
          hasNestedJson: false,
          subtreeEndIndex: -1,
          childCount: 0,
          closesObject: false,
        );
        return target.id;
      }
      final replacement = target.copyWith(
        kind: scalar.kind,
        value: scalar.value,
        hasNestedJson: false,
        subtreeEndIndex: -1,
        childCount: 0,
        closesObject: false,
      );
      _nodes.replaceRange(start, stop, [replacement]);
      _rebuild();
      return target.id;
    }

    final fragment = _prepared!;
    if (stop == start + 1 &&
        fragment.length == 1 &&
        !fragment.first.isCollection) {
      // Same-size primitive swap: no positions shift, so the id map and all
      // metadata stay valid.
      _nodes[start] = target.copyWith(
        kind: fragment.first.kind,
        value: fragment.first.exactValue,
        hasNestedJson: false,
        subtreeEndIndex: -1,
        childCount: 0,
        closesObject: false,
      );
      return target.id;
    }

    _keepIds((replaced ?? target).flatIndex, fragment);
    _nodes.replaceRange(start, stop, fragment);
    _rebuild();
    return target.id;
  }

  /// Gives the nodes of [fragment] the ids of the entries they replace in the
  /// subtree at [oldRoot]. The fragment root keeps its own id.
  ///
  /// Object entries match by key. Array items match by index after skipping
  /// the unchanged items at both ends, so inserting or removing an item does
  /// not shift the ids of its neighbours.
  void _keepIds(int oldRoot, List<JsonNode> fragment) {
    // Fragment nodes were parsed inside a wrapper list, so their subtree
    // ends are one higher than their fragment index.
    int newEnd(int index) => fragment[index].subtreeEndIndex >= 0
        ? fragment[index].subtreeEndIndex - 1
        : index;
    int oldEnd(int index) => _nodes[index].subtreeEndIndex >= 0
        ? _nodes[index].subtreeEndIndex
        : index;
    void keep(int from, int to) =>
        fragment[to] = fragment[to].copyWith(id: _nodes[from].id);

    bool sameSubtree(int a, int b) {
      final length = oldEnd(a) - a;
      if (newEnd(b) - b != length) return false;
      for (var i = 0; i <= length; i++) {
        final x = _nodes[a + i];
        final y = fragment[b + i];
        if (x.kind != y.kind ||
            (i > 0 && x.key != y.key) ||
            !sameExactScalar(x.exactValue, y.exactValue)) {
          return false;
        }
      }
      return true;
    }

    List<int> children(int index, int end, int Function(int) endOf) => [
      for (var i = index + 1; i < end; i = endOf(i) + 1) i,
    ];

    final pending = <(int, int)>[(oldRoot, 0)];
    void match(int from, int to) {
      keep(from, to);
      if (sameSubtree(from, to)) {
        for (var i = 1; i <= newEnd(to) - to; i++) {
          keep(from + i, to + i);
        }
      } else {
        pending.add((from, to));
      }
    }

    while (pending.isNotEmpty) {
      final (from, to) = pending.removeLast();
      final before = _nodes[from];
      final after = fragment[to];
      if (before.kind != after.kind || !after.isCollection) continue;
      final olds = children(from, oldEnd(from), oldEnd);
      final news = children(to, newEnd(to), newEnd);
      if (_isObjectLike(after)) {
        final byKey = {for (final old in olds) _nodes[old].key: old};
        for (final entry in news) {
          final old = byKey[fragment[entry].key];
          if (old != null) match(old, entry);
        }
      } else {
        final shared = math.min(olds.length, news.length);
        var head = 0;
        while (head < shared && sameSubtree(olds[head], news[head])) {
          match(olds[head], news[head]);
          head++;
        }
        var tail = 0;
        while (tail < shared - head &&
            sameSubtree(
              olds[olds.length - 1 - tail],
              news[news.length - 1 - tail],
            )) {
          match(olds[olds.length - 1 - tail], news[news.length - 1 - tail]);
          tail++;
        }
        for (var i = head; i < shared - tail; i++) {
          match(olds[i], news[i]);
        }
      }
      if (_nodes[oldEnd(from)].isClosingBracket &&
          fragment[newEnd(to)].isClosingBracket) {
        keep(oldEnd(from), newEnd(to));
      }
    }
  }

  JsonNodeId _applyMove(
    JsonNodeId targetId,
    JsonNodeId newParentId,
    int? index,
    String? newKey,
  ) {
    final target = _node(targetId)!;
    final parent = _node(newParentId)!;
    final start = target.flatIndex;
    final stop = _clampEnd(_subtreeEnd(target));
    final removedLen = stop - start;

    final arrayParent = _isArrayLike(parent);
    final effectiveCount = target.parentId == parent.id
        ? parent.childCount - 1
        : parent.childCount;
    var destination = arrayParent ? index : null;
    if (destination != null && destination > effectiveCount) {
      destination = effectiveCount;
    }
    final parentEnd = parent.subtreeEndIndex >= parent.flatIndex
        ? parent.subtreeEndIndex
        : parent.flatIndex + 1;
    final targetChildOffset = destination ?? effectiveCount;
    var pos = parent.flatIndex + 1;
    var seen = 0;
    while (seen < targetChildOffset && pos < parentEnd && pos < _nodes.length) {
      final child = _nodes[pos];
      final nextPos = child.isCollection && child.subtreeEndIndex >= pos
          ? child.subtreeEndIndex + 1
          : pos + 1;
      if (pos != start) seen++;
      pos = nextPos;
    }
    if (pos > _nodes.length) pos = _nodes.length;
    final adjustedPos = pos >= stop ? pos - removedLen : pos;

    final moved = _nodes.sublist(start, stop);
    moved[0] = _isObjectLike(parent)
        ? moved[0].copyWith(key: newKey ?? target.key)
        : moved[0].copyWith(key: null);

    _nodes.removeRange(start, stop);
    _nodes.insertAll(adjustedPos, moved);
    _rebuild();
    return targetId;
  }

  /// Reorders [targetId]'s child subtrees in place and rebuilds metadata.
  ///
  /// Children are collected as flat ranges, ordered with a stable sort
  /// (equal children keep their relative order in both directions), and
  /// spliced back as one segment so descendants travel with their root.
  JsonNodeId _applySort(
    JsonNodeId targetId,
    JsonSortMode mode, {
    required bool descending,
  }) {
    final target = _node(targetId)!;
    final children = _document.childrenOf(target).toList();
    if (children.length < 2) return targetId;

    final order = List<int>.generate(children.length, (i) => i);
    order.sort((a, b) {
      var result = mode == JsonSortMode.byKeys
          ? (children[a].key ?? '').compareTo(children[b].key ?? '')
          : _compareNodes(children[a], children[b]);
      if (descending) result = -result;
      return result != 0 ? result : a.compareTo(b);
    });

    final start = children.first.flatIndex;
    final stop = _subtreeEnd(children.last) + 1 > _nodes.length
        ? _nodes.length
        : _subtreeEnd(children.last) + 1;
    final segment = <JsonNode>[];
    for (final index in order) {
      final child = children[index];
      final childStart = child.flatIndex;
      final childStop = _subtreeEnd(child) + 1;
      for (var k = childStart; k < childStop && k < _nodes.length; k++) {
        segment.add(_nodes[k]);
      }
    }
    _nodes.replaceRange(start, stop, segment);
    _rebuild();
    return targetId;
  }

  /// Canonical JSON ordering rank for [node]'s value.
  ///
  /// `null` sorts first, then booleans, numbers, strings, arrays, objects.
  int _valueRank(JsonNode node) => switch (node.kind) {
    JsonNodeKind.nullValue => 0,
    JsonNodeKind.boolean => 1,
    JsonNodeKind.number => 2,
    JsonNodeKind.string || JsonNodeKind.circularReference => 3,
    JsonNodeKind.array => 4,
    JsonNodeKind.object => 5,
    JsonNodeKind.closingBracket => 6,
  };

  String _stringValueOf(JsonNode node) =>
      node.isCircularReference ? '[Circular Reference]' : node.value as String;

  /// Compares two subtrees by their JSON values (see [JsonSortMode.byValues]).
  ///
  /// Recursion follows subtree nesting, bounded by the document's accepted
  /// depth, so deeply nested values cannot overflow the stack beyond what
  /// parsing already allowed.
  int _compareNodes(JsonNode a, JsonNode b) {
    final rankA = _valueRank(a);
    final rankB = _valueRank(b);
    if (rankA != rankB) return rankA.compareTo(rankB);
    return switch (a.kind) {
      JsonNodeKind.nullValue => 0,
      JsonNodeKind.boolean =>
        a.value == b.value ? 0 : (a.value == false ? -1 : 1),
      JsonNodeKind.number => compareJsonNumbers(a.exactValue!, b.exactValue!),
      JsonNodeKind.string || JsonNodeKind.circularReference => _stringValueOf(
        a,
      ).compareTo(_stringValueOf(b)),
      JsonNodeKind.array => _compareChildLists(
        _document.childrenOf(a).toList(),
        _document.childrenOf(b).toList(),
      ),
      JsonNodeKind.object => _compareObjects(a, b),
      JsonNodeKind.closingBracket => 0,
    };
  }

  int _compareChildLists(List<JsonNode> a, List<JsonNode> b) {
    final shared = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < shared; i++) {
      final result = _compareNodes(a[i], b[i]);
      if (result != 0) return result;
    }
    return a.length.compareTo(b.length);
  }

  /// Objects compare canonically: entries sorted by key, then pairwise by
  /// key and (recursively) value; a strict prefix sorts first.
  int _compareObjects(JsonNode a, JsonNode b) {
    int byKey(JsonNode x, JsonNode y) => (x.key ?? '').compareTo(y.key ?? '');
    final aChildren = _document.childrenOf(a).toList()..sort(byKey);
    final bChildren = _document.childrenOf(b).toList()..sort(byKey);
    final shared = aChildren.length < bChildren.length
        ? aChildren.length
        : bChildren.length;
    for (var i = 0; i < shared; i++) {
      final byChildKey = byKey(aChildren[i], bChildren[i]);
      if (byChildKey != 0) return byChildKey;
      final result = _compareNodes(aChildren[i], bChildren[i]);
      if (result != 0) return result;
    }
    return aChildren.length.compareTo(bChildren.length);
  }

  int _clampEnd(int end) => end + 1 > _nodes.length ? _nodes.length : end + 1;

  /// Position at which a new child of [parent] should be inserted.
  ///
  /// [index] is the child position for object and array parents; `null`
  /// appends at the end.
  int _insertPosition(JsonNode parent, int? index) {
    final end = parent.subtreeEndIndex >= parent.flatIndex
        ? parent.subtreeEndIndex
        : parent.flatIndex + 1;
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
  /// Positions do not change, so parents are resolved through
  /// [_document]'s O(1) lookup instead of materializing a full id map, and
  /// nodes whose path is unchanged are reused.
  void _repairPathsFrom(int start) {
    final root = _nodes[start];
    final parentNode = root.parentId == null
        ? null
        : _document.nodeById(root.parentId!);
    final parentPath = parentNode?.path;
    _nodes[start] = _reshape(root, path: _pathFor(parentPath, root));

    final end = _subtreeEnd(root);
    for (var i = start + 1; i <= end && i < _nodes.length; i++) {
      final node = _nodes[i];
      if (node.isClosingBracket) {
        final openIndex = node.parentId == null
            ? null
            : _document.nodeById(node.parentId!)?.flatIndex;
        if (openIndex != null) {
          _nodes[i] = _reshape(node, path: _nodes[openIndex].path);
        }
        continue;
      }
      final index = node.parentId == null
          ? null
          : _document.nodeById(node.parentId!)?.flatIndex;
      if (index == null) continue;
      _nodes[i] = _reshape(node, path: _pathFor(_nodes[index].path, node));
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
  ///
  /// Every write goes through [_reshape], so nodes whose metadata did not
  /// change are reused identically instead of being reallocated. That keeps
  /// structural sharing intact: editing near the end of a large document
  /// leaves every unaffected node `identical` to its previous instance.
  void _rebuild() {
    _structural = true;
    final nodes = _nodes;
    final count = nodes.length;
    final index = <JsonNodeId, int>{};
    final openStack = <int>[];
    final childCountStack = <int>[];
    var maxDepth = 0;

    // Pass 1: assign flatIndex, parentId, depth, subtreeEndIndex, closesObject,
    // and finalize opener childCount on pop without a second array scan.
    for (var i = 0; i < count; i++) {
      final node = nodes[i];
      index[node.id] = i;
      if (node.isClosingBracket) {
        if (openStack.isEmpty) {
          nodes[i] = _reshape(node, flatIndex: i, childCount: 0);
          continue;
        }
        final open = openStack.removeLast();
        final openChildCount = childCountStack.removeLast();
        final openNode = nodes[open];
        nodes[open] = _reshape(
          openNode,
          flatIndex: open,
          subtreeEndIndex: i,
          childCount: openChildCount,
        );
        nodes[i] = _reshape(
          node,
          flatIndex: i,
          parentId: openNode.id,
          depth: openNode.depth,
          closesObject: openNode.isObject,
          childCount: 0,
        );
        continue;
      }
      final parent = openStack.isEmpty ? -1 : openStack.last;
      final depth = parent < 0 ? 0 : nodes[parent].depth + 1;
      if (depth > maxDepth) maxDepth = depth;
      if (childCountStack.isNotEmpty) {
        childCountStack[childCountStack.length - 1]++;
      }
      if (node.isCollection) {
        nodes[i] = _reshape(
          node,
          flatIndex: i,
          parentId: parent < 0 ? null : nodes[parent].id,
          depth: depth,
        );
        openStack.add(i);
        childCountStack.add(0);
      } else {
        nodes[i] = _reshape(
          node,
          flatIndex: i,
          parentId: parent < 0 ? null : nodes[parent].id,
          depth: depth,
          childCount: 0,
        );
      }
    }
    while (openStack.isNotEmpty) {
      final open = openStack.removeLast();
      final openChildCount = childCountStack.removeLast();
      nodes[open] = _reshape(nodes[open], childCount: openChildCount);
    }

    // Pass 2: assign path, arrayIndex, hasNextSibling, and ancestorGuideMask
    // using O(depth) container stacks instead of per-node HashMap lookups.
    final parentIndices = <int>[];
    final arrayCounters = <int>[]; // -1 for non-array-like containers.
    final pathChangedStack = <bool>[];
    for (var i = 0; i < count; i++) {
      final node = nodes[i];
      if (node.isClosingBracket) {
        if (parentIndices.isNotEmpty &&
            nodes[parentIndices.last].subtreeEndIndex == i) {
          final openNode = nodes[parentIndices.removeLast()];
          arrayCounters.removeLast();
          pathChangedStack.removeLast();
          nodes[i] = _reshape(
            node,
            depth: openNode.depth,
            path: openNode.path,
            hasNextSibling: openNode.hasNextSibling,
            ancestorGuideMask: openNode.ancestorGuideMask,
          );
          continue;
        }
        final open = node.parentId == null ? null : index[node.parentId];
        if (open == null) {
          nodes[i] = _reshape(
            node,
            depth: 0,
            path: r'$',
            hasNextSibling: false,
            ancestorGuideMask: 0,
          );
          continue;
        }
        final openNode = nodes[open];
        nodes[i] = _reshape(
          node,
          depth: openNode.depth,
          path: openNode.path,
          hasNextSibling: openNode.hasNextSibling,
          ancestorGuideMask: openNode.ancestorGuideMask,
        );
        continue;
      }

      final parent = parentIndices.isEmpty ? null : nodes[parentIndices.last];
      final depth = parent == null ? 0 : parent.depth + 1;

      int? arrayIndex;
      if (parent != null) {
        final counter = arrayCounters.last;
        if (counter >= 0) {
          arrayIndex = counter;
          arrayCounters[arrayCounters.length - 1] = counter + 1;
        }
      }

      final String path;
      final bool pathChanged;
      if (parent == null) {
        path = r'$';
        pathChanged = node.path != path;
      } else if (!(pathChangedStack.isNotEmpty && pathChangedStack.last) &&
          _matchesExpectedChildPath(
            node.path,
            parent.path,
            arrayIndex,
            node.key,
          )) {
        path = node.path;
        pathChanged = false;
      } else {
        path =
            parent.path +
            (arrayIndex != null
                ? '[$arrayIndex]'
                : (node.key == null ? '' : "['${_escapeKey(node.key!)}']"));
        pathChanged = path != node.path;
      }

      final end = node.isCollection && node.subtreeEndIndex >= i
          ? node.subtreeEndIndex
          : i;
      final hasNextSibling = parent != null && parent.subtreeEndIndex > end + 1;
      final guideBit = depth > 0 && depth - 1 < kMaxGuideMaskBits
          ? 1 << (depth - 1)
          : 0;
      final guideMask =
          (parent?.ancestorGuideMask ?? 0) | (hasNextSibling ? guideBit : 0);

      final updated = _reshape(
        node,
        depth: depth,
        path: path,
        arrayIndex: arrayIndex,
        hasNextSibling: hasNextSibling,
        ancestorGuideMask: guideMask,
      );
      nodes[i] = updated;
      if (updated.isCollection && updated.subtreeEndIndex > i) {
        parentIndices.add(i);
        arrayCounters.add(_isArrayLike(updated) ? 0 : -1);
        pathChangedStack.add(pathChanged);
      }
    }

    _index = index;
    _depth = maxDepth;
  }

  /// Returns [node] with the given fields replaced, or [node] itself when every
  /// requested field already matches.
  ///
  /// Nullable fields use a sentinel so they can be explicitly cleared to
  /// `null`, matching [JsonNode.copyWith].
  JsonNode _reshape(
    JsonNode node, {
    Object? key = _unset,
    int? flatIndex,
    int? depth,
    int? childCount,
    int? subtreeEndIndex,
    String? path,
    Object? arrayIndex = _unset,
    bool? hasNextSibling,
    int? ancestorGuideMask,
    Object? parentId = _unset,
    bool? closesObject,
  }) {
    final String? nextKey = identical(key, _unset) ? node.key : key as String?;
    final int nextFlatIndex = flatIndex ?? node.flatIndex;
    final int nextDepth = depth ?? node.depth;
    final int nextChildCount = childCount ?? node.childCount;
    final int nextSubtreeEnd = subtreeEndIndex ?? node.subtreeEndIndex;
    final String nextPath = path ?? node.path;
    final int? nextArrayIndex = identical(arrayIndex, _unset)
        ? node.arrayIndex
        : arrayIndex as int?;
    final bool nextHasSibling = hasNextSibling ?? node.hasNextSibling;
    final int nextGuideMask = ancestorGuideMask ?? node.ancestorGuideMask;
    final JsonNodeId? nextParentId = identical(parentId, _unset)
        ? node.parentId
        : parentId as JsonNodeId?;
    final bool nextClosesObject = closesObject ?? node.closesObject;
    if (node.key == nextKey &&
        node.flatIndex == nextFlatIndex &&
        node.depth == nextDepth &&
        node.childCount == nextChildCount &&
        node.subtreeEndIndex == nextSubtreeEnd &&
        node.path == nextPath &&
        node.arrayIndex == nextArrayIndex &&
        node.hasNextSibling == nextHasSibling &&
        node.ancestorGuideMask == nextGuideMask &&
        node.parentId == nextParentId &&
        node.closesObject == nextClosesObject) {
      return node;
    }
    return node.copyWith(
      key: nextKey,
      flatIndex: nextFlatIndex,
      depth: nextDepth,
      childCount: nextChildCount,
      subtreeEndIndex: nextSubtreeEnd,
      path: nextPath,
      arrayIndex: nextArrayIndex,
      hasNextSibling: nextHasSibling,
      ancestorGuideMask: nextGuideMask,
      parentId: nextParentId,
      closesObject: nextClosesObject,
    );
  }

  JsonDocument _buildDocument() {
    if (_structural) {
      return JsonDocument.edited(
        _nodes,
        copyList: false,
        idToIndex: _index,
        nextId: _nextId,
        depth: _depth,
        parseNestedJsonStrings: _document.parseNestedJsonStrings,
        nestedJsonStringMaxLength: _document.nestedJsonStringMaxLength,
      );
    }
    return JsonDocument.edited(
      _nodes,
      copyList: false,
      idToIndex: _document.idToIndex,
      nextId: _document.nextId,
      depth: _document.depth,
      parseNestedJsonStrings: _document.parseNestedJsonStrings,
      nestedJsonStringMaxLength: _document.nestedJsonStringMaxLength,
    );
  }
}

/// Marker popping a collection off the ancestor path during payload
/// validation.
class _LeavePayload {
  const _LeavePayload(this.value);

  final Object value;
}

String _escapeKey(String key) {
  if (!key.contains(r'\') && !key.contains("'")) return key;
  return key.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
}

bool _matchesExpectedChildPath(
  String nodePath,
  String parentPath,
  int? arrayIndex,
  String? key,
) {
  final pLen = parentPath.length;
  if (arrayIndex != null) {
    final digits = _nonNegativeIntLength(arrayIndex);
    if (nodePath.length != pLen + 2 + digits) return false;
    if (!nodePath.startsWith(parentPath)) return false;
    if (nodePath.codeUnitAt(pLen) != 0x5B ||
        nodePath.codeUnitAt(nodePath.length - 1) != 0x5D) {
      return false;
    }
    var n = 0;
    for (var i = pLen + 1; i < nodePath.length - 1; i++) {
      final d = nodePath.codeUnitAt(i) - 0x30;
      if (d < 0 || d > 9) return false;
      n = n * 10 + d;
    }
    return n == arrayIndex;
  }
  if (key == null) return nodePath == parentPath;
  if (key.contains("'") || key.contains(r'\')) return false;
  if (nodePath.length != pLen + 4 + key.length) return false;
  return nodePath.startsWith(parentPath) &&
      nodePath.startsWith("['", pLen) &&
      nodePath.startsWith(key, pLen + 2) &&
      nodePath.endsWith("']");
}

int _nonNegativeIntLength(int value) {
  if (value < 10) return 1;
  if (value < 100) return 2;
  if (value < 1000) return 3;
  if (value < 10000) return 4;
  if (value < 100000) return 5;
  var len = 5;
  var v = value ~/ 100000;
  while (v > 0) {
    len++;
    v ~/= 10;
  }
  return len;
}
