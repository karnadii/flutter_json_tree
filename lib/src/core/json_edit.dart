import 'package:meta/meta.dart';

import 'json_node.dart';

/// A declarative edit applied to a `JsonDocument`.
///
/// Edits are immutable value objects. Apply one with
/// `JsonDocument.applyEdit` (or one of its convenience methods such as
/// `JsonDocument.setValue`); the document itself is never mutated.
///
/// Payload values must be JSON-compatible: `null`, `bool`, `num`, `String`,
/// `Map`, or `List`. Nested payloads are validated iteratively by the editor.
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
  const JsonSetValueEdit({required this.targetId, required this.value});

  /// The node whose value is replaced.
  final JsonNodeId targetId;

  /// The new JSON-compatible value.
  final Object? value;

  @override
  bool operator ==(Object other) =>
      other is JsonSetValueEdit &&
      other.targetId == targetId &&
      other.value == value;

  @override
  int get hashCode => Object.hash(targetId, value);

  @override
  String toString() => 'JsonSetValueEdit(targetId: $targetId, value: $value)';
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
  const JsonInsertEdit({
    required this.parentId,
    required this.value,
    this.key,
    this.index,
  });

  /// The collection receiving the new child.
  final JsonNodeId parentId;

  /// The new JSON-compatible value.
  final Object? value;

  /// Property name for object parents.
  final String? key;

  /// Child position for object and array parents; appended when `null`.
  final int? index;

  @override
  bool operator ==(Object other) =>
      other is JsonInsertEdit &&
      other.parentId == parentId &&
      other.value == value &&
      other.key == key &&
      other.index == index;

  @override
  int get hashCode => Object.hash(parentId, value, key, index);

  @override
  String toString() =>
      'JsonInsertEdit(parentId: $parentId, value: $value, key: $key, '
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
/// [index] selects the destination position for array parents. [newKey]
/// renames an object property; when omitted, the current key is kept.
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

  /// Destination array position; appended when `null`.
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

/// The editable field of a [JsonTreeEditingTarget].
enum JsonTreeEditField {
  /// The object property key.
  key,

  /// The node value.
  value,
}

/// The node and field an inline or modal editor is editing.
@immutable
class JsonTreeEditingTarget {
  /// Creates an editing target for [nodeId] and [field].
  const JsonTreeEditingTarget({required this.nodeId, required this.field});

  /// The node being edited.
  final JsonNodeId nodeId;

  /// The field being edited.
  final JsonTreeEditField field;

  @override
  bool operator ==(Object other) =>
      other is JsonTreeEditingTarget &&
      other.nodeId == nodeId &&
      other.field == field;

  @override
  int get hashCode => Object.hash(nodeId, field);

  @override
  String toString() => 'JsonTreeEditingTarget(nodeId: $nodeId, field: $field)';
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
  const JsonBatchEdit(this.edits);

  /// The edits to apply in order.
  ///
  /// The list is treated as immutable: callers must not mutate it after the
  /// batch is constructed.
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
  const JsonChangeTypeEdit({
    required this.targetId,
    required this.newKind,
    this.initialValue,
  });

  /// The node whose kind changes.
  final JsonNodeId targetId;

  /// The replacement kind.
  final JsonNodeKind newKind;

  /// Optional value for the new kind.
  final Object? initialValue;

  @override
  bool operator ==(Object other) =>
      other is JsonChangeTypeEdit &&
      other.targetId == targetId &&
      other.newKind == newKind &&
      other.initialValue == initialValue;

  @override
  int get hashCode => Object.hash(targetId, newKind, initialValue);

  @override
  String toString() =>
      'JsonChangeTypeEdit(targetId: $targetId, newKind: $newKind, '
      'initialValue: $initialValue)';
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
