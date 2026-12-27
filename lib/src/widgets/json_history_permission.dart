import 'package:meta/meta.dart';

import '../core/json_document.dart';
import '../core/json_edit.dart';
import '../core/json_node.dart';
import 'json_tree_slot_builders.dart' show JsonEditAction, JsonEditorCanEdit;

/// Returns whether [gate] authorizes the history transition represented by
/// [edit] between [current] and [restored].
///
/// Undo and redo are not symmetric for node permissions: undoing an insertion
/// removes the inserted node, and undoing a removal reinserts the removed
/// subtree. [undo] selects the inverse transition so the gate authorizes the
/// nodes and actions that will actually change.
///
/// Used by mounted Tree and Table panes before delegating document history
/// commands (undo/redo) under a node permission gate.
@internal
bool historyEditAllowed({
  required JsonEdit edit,
  required JsonDocument current,
  required JsonDocument restored,
  required JsonEditorCanEdit gate,
  required bool undo,
  JsonNodeId? affectedNodeId,
}) {
  JsonNode? lookup(JsonNodeId id) =>
      restored.nodeById(id) ?? current.nodeById(id);
  bool allowed(JsonNodeId id, JsonEditAction action) {
    final node = lookup(id);
    if (node == null) return false;
    return gate(node, action);
  }

  /// Authorizes removing every child the transition added under [parentId].
  bool addedChildrenAllowed(JsonNodeId parentId) {
    final parent = current.nodeById(parentId);
    if (parent == null) return false;
    var found = false;
    for (final child in current.childrenOf(parent)) {
      if (restored.nodeById(child.id) != null) continue;
      found = true;
      if (!allowed(child.id, JsonEditAction.remove)) return false;
    }
    if (found) return true;
    // A single insert records its new node id even when the current view
    // cannot resolve the parent's children (for example a stale target).
    final inserted = affectedNodeId == null
        ? null
        : current.nodeById(affectedNodeId);
    return inserted != null && allowed(inserted.id, JsonEditAction.remove);
  }

  switch (edit) {
    case JsonBatchEdit(:final edits):
      return edits.every(
        (sub) => historyEditAllowed(
          edit: sub,
          current: current,
          restored: restored,
          gate: gate,
          undo: undo,
        ),
      );
    case JsonSetValueEdit(:final targetId):
      return allowed(targetId, JsonEditAction.editValue);
    case JsonSetRootEdit():
      final root = restored.root ?? current.root;
      return root != null && allowed(root.id, JsonEditAction.editValue);
    case JsonRenameKeyEdit(:final targetId):
      return allowed(targetId, JsonEditAction.editKey);
    case JsonInsertEdit(:final parentId):
      return undo
          ? addedChildrenAllowed(parentId)
          : allowed(parentId, JsonEditAction.insertInside);
    case JsonRemoveEdit(:final targetId):
      if (!undo) return allowed(targetId, JsonEditAction.remove);
      final removed = restored.nodeById(targetId);
      final parent = removed == null ? null : restored.parentOf(removed);
      return parent != null && allowed(parent.id, JsonEditAction.insertInside);
    case JsonMoveEdit(:final targetId, :final newParentId):
      if (!allowed(targetId, JsonEditAction.move)) return false;
      if (current.nodeById(targetId)?.parentId ==
          restored.nodeById(targetId)?.parentId) {
        return true;
      }
      // The node is cut from its current parent in both directions; the
      // restored document describes the destination parent after an undo.
      final cutNode = current.nodeById(targetId);
      if (cutNode == null || !gate(cutNode, JsonEditAction.cut)) return false;
      if (!undo) return allowed(newParentId, JsonEditAction.paste);
      final restoredTarget = restored.nodeById(targetId);
      final oldParent = restoredTarget == null
          ? null
          : restored.parentOf(restoredTarget);
      return oldParent != null && allowed(oldParent.id, JsonEditAction.paste);
    case JsonDuplicateEdit(:final targetId):
      if (!undo) return allowed(targetId, JsonEditAction.duplicate);
      final target = current.nodeById(targetId) ?? restored.nodeById(targetId);
      final parent = target == null ? null : current.parentOf(target);
      return parent != null && addedChildrenAllowed(parent.id);
    case JsonChangeTypeEdit(:final targetId):
      return allowed(targetId, JsonEditAction.changeType);
    case JsonSortEdit(:final targetId):
      return allowed(targetId, JsonEditAction.sort);
    case JsonExtractSubtreeEdit(:final targetId):
      if (!undo) return allowed(targetId, JsonEditAction.extractSubtree);
      // Undo restores the pre-extraction root as a value replacement.
      final root = restored.root ?? current.root;
      return root != null && allowed(root.id, JsonEditAction.editValue);
  }
}
