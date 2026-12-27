import 'package:meta/meta.dart';

import 'json_node.dart';
import 'json_number.dart';

/// A declarative edit applied to a `JsonDocument`.
///
/// Edits are immutable value objects. Apply one with
/// `JsonDocument.applyEdit` (or one of its convenience methods such as
/// `JsonDocument.setValue`); the document itself is never mutated.
///
/// Payload values must be JSON-compatible: `null`, `bool`, `num`, `JsonNumber`,
/// `String`, `Map`, or `List`. Reading a payload back always gives plain [num]s. Nested payloads are validated iteratively by the editor.
@immutable
sealed class JsonEdit {
  /// Base constructor for edit subclasses.
  const JsonEdit();
}

/// Replaces the value at [targetId] with [value].
///
/// The target keeps its [JsonNodeId]; only its value (and, when the value is a
/// collection, its descendants) is replaced.
@immutable
final class JsonSetValueEdit extends JsonEdit {
  /// Creates an edit replacing [targetId]'s value with [value].
  ///
  /// The target keeps its id. When a collection replaces a collection, so do
  /// the entries found under the same key or at the same place in the array.
  ///
  /// Collection payloads are deep-copied so later mutations of [value] cannot
  /// change the edit after construction.
  JsonSetValueEdit({required this.targetId, required Object? value})
    : exactValue = freezeJsonValue(value);

  /// The node whose value is replaced.
  final JsonNodeId targetId;

  /// The new JSON-compatible value, snapshotted at construction.
  late final Object? value = plainJsonValue(exactValue);

  /// Like [value], keeping every [JsonNumber].
  @internal
  final Object? exactValue;

  @override
  bool operator ==(Object other) =>
      other is JsonSetValueEdit &&
      other.targetId == targetId &&
      _jsonValueEquals(other.exactValue, exactValue);

  @override
  int get hashCode => Object.hash(targetId, _jsonValueHash(exactValue));

  @override
  String toString() =>
      'JsonSetValueEdit(targetId: $targetId, value: $exactValue)';
}

/// Makes [value] the whole document.
///
/// The only edit that works on an empty document, where it creates the root.
/// Undoing that empties the document again. On any other document it equals
/// a [JsonSetValueEdit] of the root.
@immutable
final class JsonSetRootEdit extends JsonEdit {
  /// Creates an edit that makes [value] the whole document.
  ///
  /// Collection payloads are deep-copied so later mutations of [value] cannot
  /// change the edit after construction.
  JsonSetRootEdit(Object? value) : exactValue = freezeJsonValue(value);

  /// The new JSON-compatible value, snapshotted at construction.
  late final Object? value = plainJsonValue(exactValue);

  /// Like [value], keeping every [JsonNumber].
  @internal
  final Object? exactValue;

  @override
  bool operator ==(Object other) =>
      other is JsonSetRootEdit &&
      _jsonValueEquals(other.exactValue, exactValue);

  @override
  int get hashCode => Object.hash(JsonSetRootEdit, _jsonValueHash(exactValue));

  @override
  String toString() => 'JsonSetRootEdit(value: $exactValue)';
}

/// Renames the object property at [targetId] to [newKey].
@immutable
final class JsonRenameKeyEdit extends JsonEdit {
  /// Creates an edit renaming [targetId]'s key to [newKey].
  const JsonRenameKeyEdit({required this.targetId, required this.newKey});

  /// The object property whose key is renamed.
  final JsonNodeId targetId;

  /// The replacement property name.
  final String newKey;

  @override
  bool operator ==(Object other) =>
      other is JsonRenameKeyEdit &&
      other.targetId == targetId &&
      other.newKey == newKey;

  @override
  int get hashCode => Object.hash(targetId, newKey);

  @override
  String toString() =>
      'JsonRenameKeyEdit(targetId: $targetId, newKey: $newKey)';
}

/// Inserts [value] into the collection at [parentId].
///
/// Object parents require [key]. [index] selects the child position for both
/// object and array parents; when it is `null` the child is appended.
@immutable
final class JsonInsertEdit extends JsonEdit {
  /// Creates an edit inserting [value] under [parentId].
  ///
  /// Collection payloads are deep-copied so later mutations of [value] cannot
  /// change the edit after construction.
  JsonInsertEdit({
    required this.parentId,
    required Object? value,
    this.key,
    this.index,
  }) : exactValue = freezeJsonValue(value);

  /// The collection receiving the new child.
  final JsonNodeId parentId;

  /// The new JSON-compatible value, snapshotted at construction.
  late final Object? value = plainJsonValue(exactValue);

  /// Like [value], keeping every [JsonNumber].
  @internal
  final Object? exactValue;

  /// Property name for object parents.
  final String? key;

  /// Child position for object and array parents; appended when `null`.
  final int? index;

  @override
  bool operator ==(Object other) =>
      other is JsonInsertEdit &&
      other.parentId == parentId &&
      _jsonValueEquals(other.exactValue, exactValue) &&
      other.key == key &&
      other.index == index;

  @override
  int get hashCode =>
      Object.hash(parentId, _jsonValueHash(exactValue), key, index);

  @override
  String toString() =>
      'JsonInsertEdit(parentId: $parentId, value: $exactValue, key: $key, '
      'index: $index)';
}

/// Removes the node (and, for collections, its whole subtree) at [targetId].
@immutable
final class JsonRemoveEdit extends JsonEdit {
  /// Creates an edit removing [targetId].
  const JsonRemoveEdit({required this.targetId});

  /// The node to remove.
  final JsonNodeId targetId;

  @override
  bool operator ==(Object other) =>
      other is JsonRemoveEdit && other.targetId == targetId;

  @override
  int get hashCode => targetId.hashCode;

  @override
  String toString() => 'JsonRemoveEdit(targetId: $targetId)';
}

/// Moves the subtree at [targetId] under [newParentId].
///
/// [index] selects the position among the children of the new parent, counted
/// without the moved node itself. [newKey] renames an object property; when
/// omitted, the current key is kept.
@immutable
final class JsonMoveEdit extends JsonEdit {
  /// Creates an edit moving [targetId] under [newParentId].
  const JsonMoveEdit({
    required this.targetId,
    required this.newParentId,
    this.index,
    this.newKey,
  });

  /// The node (and subtree) being moved.
  final JsonNodeId targetId;

  /// The destination collection.
  final JsonNodeId newParentId;

  /// Destination position in the array or object; appended when `null`.
  final int? index;

  /// Optional replacement property name for object destinations.
  final String? newKey;

  @override
  bool operator ==(Object other) =>
      other is JsonMoveEdit &&
      other.targetId == targetId &&
      other.newParentId == newParentId &&
      other.index == index &&
      other.newKey == newKey;

  @override
  int get hashCode => Object.hash(targetId, newParentId, index, newKey);

  @override
  String toString() =>
      'JsonMoveEdit(targetId: $targetId, newParentId: $newParentId, '
      'index: $index, newKey: $newKey)';
}

/// Duplicates the subtree at [targetId] immediately after it.
///
/// Every cloned node receives a fresh [JsonNodeId]. For object properties,
/// [newKey] names the copy; when omitted a collision-free name derived from the
/// original key (`key_copy`, `key_copy2`, ...) is generated.
@immutable
final class JsonDuplicateEdit extends JsonEdit {
  /// Creates an edit duplicating [targetId].
  const JsonDuplicateEdit({required this.targetId, this.newKey});

  /// The node (and subtree) being duplicated.
  final JsonNodeId targetId;

  /// Optional property name for the duplicate.
  final String? newKey;

  @override
  bool operator ==(Object other) =>
      other is JsonDuplicateEdit &&
      other.targetId == targetId &&
      other.newKey == newKey;

  @override
  int get hashCode => Object.hash(targetId, newKey);

  @override
  String toString() =>
      'JsonDuplicateEdit(targetId: $targetId, newKey: $newKey)';
}

/// Applies several edits as one atomic unit.
///
/// Sub-edits run in order against the evolving intermediate document and
/// share one monotonic node-id counter. If any sub-edit fails validation the
/// whole batch is rolled back: the result carries the original document and
/// the failing validation.
@immutable
final class JsonBatchEdit extends JsonEdit {
  /// Creates a batch applying [edits] in order.
  ///
  /// The iterable is copied into an unmodifiable list so caller mutations after
  /// construction cannot alter the batch.
  JsonBatchEdit(Iterable<JsonEdit> edits)
    : edits = List<JsonEdit>.unmodifiable(edits);

  /// Creates an empty batch edit.
  const JsonBatchEdit.empty() : edits = const [];

  /// The edits to apply in order, as an unmodifiable list.
  final List<JsonEdit> edits;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! JsonBatchEdit || other.edits.length != edits.length) {
      return false;
    }
    for (var i = 0; i < edits.length; i++) {
      if (other.edits[i] != edits[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(edits);

  @override
  String toString() => 'JsonBatchEdit(edits: $edits)';
}

/// Changes the kind of the node at [targetId].
///
/// [targetId] is preserved. When [initialValue] is `null` a kind-appropriate
/// default is used: `''` for strings, `0` for numbers, `false` for booleans,
/// `null` for null values, `{}` for objects, and `[]` for arrays. Changing to
/// the kind a node already has is a no-op when [initialValue] is `null` (the
/// existing value and subtree are kept), while a non-null [initialValue]
/// replaces the value in place. A non-null [initialValue] must be compatible
/// with [newKind].
@immutable
final class JsonChangeTypeEdit extends JsonEdit {
  /// Creates an edit changing [targetId] to [newKind].
  ///
  /// Collection payloads are deep-copied so later mutations of [initialValue]
  /// cannot change the edit after construction.
  JsonChangeTypeEdit({
    required this.targetId,
    required this.newKind,
    Object? initialValue,
  }) : exactInitialValue = freezeJsonValue(initialValue);

  /// The node whose kind changes.
  final JsonNodeId targetId;

  /// The replacement kind.
  final JsonNodeKind newKind;

  /// Optional value for the new kind, snapshotted at construction.
  late final Object? initialValue = plainJsonValue(exactInitialValue);

  /// Like [initialValue], keeping every [JsonNumber].
  @internal
  final Object? exactInitialValue;

  @override
  bool operator ==(Object other) =>
      other is JsonChangeTypeEdit &&
      other.targetId == targetId &&
      other.newKind == newKind &&
      _jsonValueEquals(other.exactInitialValue, exactInitialValue);

  @override
  int get hashCode =>
      Object.hash(targetId, newKind, _jsonValueHash(exactInitialValue));

  @override
  String toString() =>
      'JsonChangeTypeEdit(targetId: $targetId, newKind: $newKind, '
      'initialValue: $exactInitialValue)';
}

/// How a [JsonSortEdit] orders the children of its target collection.
enum JsonSortMode {
  /// By object property key. Only valid when the target is an object.
  byKeys,

  /// By JSON value, using this ordering: `null` first, then booleans
  /// (`false` before `true`), then numbers numerically, then strings
  /// lexicographically, then arrays element-wise, then objects by their
  /// keys and values pairwise.
  byValues,
}

/// Reorders the children of the collection at [targetId].
///
/// Child subtrees keep their [JsonNodeId]s; only their positions change.
/// Sorting is stable: children that compare equal keep their relative
/// order, in both directions. [mode] defaults to [JsonSortMode.byKeys];
/// [descending] reverses the comparison.
@immutable
final class JsonSortEdit extends JsonEdit {
  /// Creates an edit sorting the children of the collection at [targetId].
  const JsonSortEdit({
    required this.targetId,
    this.mode = JsonSortMode.byKeys,
    this.descending = false,
  });

  /// The collection whose children are reordered.
  final JsonNodeId targetId;

  /// Whether children order by key or by value.
  final JsonSortMode mode;

  /// Whether the ascending order is reversed.
  final bool descending;

  @override
  bool operator ==(Object other) =>
      other is JsonSortEdit &&
      other.targetId == targetId &&
      other.mode == mode &&
      other.descending == descending;

  @override
  int get hashCode => Object.hash(targetId, mode, descending);

  @override
  String toString() =>
      'JsonSortEdit(targetId: $targetId, mode: $mode, '
      'descending: $descending)';
}

/// Replaces the document with the subtree at [targetId] as the new root.
///
/// The root keeps its [JsonNodeId], and the edit is recorded as a single undo
/// step. Extracting the root itself is rejected with
/// `JsonEditErrorCode.cannotExtractRoot`.
@immutable
final class JsonExtractSubtreeEdit extends JsonEdit {
  /// Creates an edit extracting [targetId]'s subtree as the new root.
  const JsonExtractSubtreeEdit({required this.targetId});

  /// The node whose subtree becomes the new document root.
  final JsonNodeId targetId;

  @override
  bool operator ==(Object other) =>
      other is JsonExtractSubtreeEdit && other.targetId == targetId;

  @override
  int get hashCode => targetId.hashCode;

  @override
  String toString() => 'JsonExtractSubtreeEdit(targetId: $targetId)';
}

/// Returns a deep copy of a JSON payload, preserving shared and cyclic
/// references by identity.
///
/// Edit constructors call this so a caller cannot mutate a stored collection
/// after the edit is created. Scalars are returned unchanged.
@internal
Object? freezeJsonValue(Object? value) {
  if (value is! Map && value is! List) return value;
  final copies = Map<Object, Object>.identity();
  final pending = <Object>[];

  Object copyOf(Object source) {
    final existing = copies[source];
    if (existing != null) return existing;
    final copy = source is Map ? <Object?, Object?>{} : <Object?>[];
    copies[source] = copy;
    pending.add(source);
    return copy;
  }

  copyOf(value as Object);
  while (pending.isNotEmpty) {
    final source = pending.removeLast();
    final copy = copies[source]!;
    if (source is Map) {
      final target = copy as Map<Object?, Object?>;
      for (final entry in source.entries) {
        final child = entry.value;
        target[entry.key] = child is Map || child is List
            ? copyOf(child)
            : child;
      }
    } else if (source is List) {
      final target = copy as List<Object?>;
      for (final child in source) {
        target.add(child is Map || child is List ? copyOf(child) : child);
      }
    }
  }
  return copies[value]!;
}

final class _IdentityPair {
  const _IdentityPair(this.a, this.b);

  final Object? a;
  final Object? b;

  @override
  bool operator ==(Object other) =>
      other is _IdentityPair && identical(other.a, a) && identical(other.b, b);

  @override
  int get hashCode => Object.hash(identityHashCode(a), identityHashCode(b));
}

final class _LeaveComparePair {
  const _LeaveComparePair(this.pair);

  final _IdentityPair pair;
}

bool _jsonValueEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is! Map && a is! List) return b is! Map && b is! List && a == b;
  if (b is! Map && b is! List) return false;
  final active = <_IdentityPair>{};
  final stack = <Object?>[_IdentityPair(a, b)];
  while (stack.isNotEmpty) {
    final item = stack.removeLast();
    if (item is _LeaveComparePair) {
      active.remove(item.pair);
      continue;
    }
    final pair = item! as _IdentityPair;
    final x = pair.a;
    final y = pair.b;
    if (identical(x, y)) continue;
    if (x is List && y is List) {
      if (x.length != y.length) return false;
      if (!active.add(pair)) continue;
      stack.add(_LeaveComparePair(pair));
      for (var i = x.length - 1; i >= 0; i--) {
        final xi = x[i];
        final yi = y[i];
        if (identical(xi, yi)) continue;
        if (xi is Map || xi is List || yi is Map || yi is List) {
          if (xi is! Map && xi is! List) return false;
          if (yi is! Map && yi is! List) return false;
          stack.add(_IdentityPair(xi, yi));
        } else if (xi != yi) {
          return false;
        }
      }
    } else if (x is Map && y is Map) {
      if (x.length != y.length) return false;
      if (!active.add(pair)) continue;
      stack.add(_LeaveComparePair(pair));
      for (final entry in x.entries) {
        if (!y.containsKey(entry.key)) return false;
        final xv = entry.value;
        final yv = y[entry.key];
        if (identical(xv, yv)) continue;
        if (xv is Map || xv is List || yv is Map || yv is List) {
          if (xv is! Map && xv is! List) return false;
          if (yv is! Map && yv is! List) return false;
          stack.add(_IdentityPair(xv, yv));
        } else if (xv != yv) {
          return false;
        }
      }
    } else {
      return false;
    }
  }
  return true;
}

final class _ReduceHash {
  const _ReduceHash(this.container, this.count, {required this.isMap});

  final Object container;
  final int count;
  final bool isMap;
}

final class _PairCombineHash {
  const _PairCombineHash();
}

const _pairCombineHash = _PairCombineHash();

int _jsonValueHash(Object? root) {
  if (root is! Map && root is! List) return root.hashCode;
  final ancestors = Set<Object>.identity();
  final hashes = <int>[];
  final stack = <Object?>[root];
  while (stack.isNotEmpty) {
    final current = stack.removeLast();
    if (current is _ReduceHash) {
      ancestors.remove(current.container);
      final start = hashes.length - current.count;
      final combined = current.isMap
          ? Object.hashAllUnordered(hashes.sublist(start))
          : Object.hashAll(hashes.sublist(start));
      hashes.length = start;
      hashes.add(combined);
      continue;
    }
    if (current is _PairCombineHash) {
      final valHash = hashes.removeLast();
      final keyHash = hashes.removeLast();
      hashes.add(Object.hash(keyHash, valHash));
      continue;
    }
    if (current is Map) {
      if (!ancestors.add(current)) {
        hashes.add(0x5A5A5A5A);
        continue;
      }
      stack.add(_ReduceHash(current, current.length, isMap: true));
      for (final entry in current.entries) {
        stack
          ..add(_pairCombineHash)
          ..add(entry.value)
          ..add(entry.key);
      }
    } else if (current is List) {
      if (!ancestors.add(current)) {
        hashes.add(0x5A5A5A5A);
        continue;
      }
      stack.add(_ReduceHash(current, current.length, isMap: false));
      for (var i = current.length - 1; i >= 0; i--) {
        stack.add(current[i]);
      }
    } else {
      hashes.add(current.hashCode);
    }
  }
  return hashes.single;
}
