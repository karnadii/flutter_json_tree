import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_edit.dart';
import 'json_node.dart';

/// What operation produced a [JsonDocumentChange].
enum JsonChangeSource {
  /// A [JsonEdit] was applied.
  edit,

  /// The last applied edit was undone.
  undo,

  /// The last undone edit was redone.
  redo,
}

/// Immutable notification payload describing a document transition.
///
/// Emitted by `JsonDocumentController.onChanged` after an edit has been
/// applied, undone, or redone, once the document controller is fully updated:
/// callbacks can safely read the controller's `document`, `toJson()`, or any
/// bound session's view state.
@immutable
final class JsonDocumentChange {
  /// Creates a change notification.
  const JsonDocumentChange({
    required this.previousDocument,
    required this.document,
    required this.edit,
    required this.source,
    this.affectedNodeId,
  });

  /// The document before the change.
  final JsonDocument previousDocument;

  /// The document after the change.
  final JsonDocument document;

  /// The edit that was applied, undone, or redone.
  final JsonEdit edit;

  /// Which operation produced this change.
  final JsonChangeSource source;

  /// Id of the primary node affected by the change, or `null`.
  ///
  /// For [JsonChangeSource.edit] this is `JsonEditResult.affectedNodeId`: the
  /// target of in-place edits, the new node for inserts and duplicates, the
  /// moved node for moves, and the removed id for removals.
  ///
  /// For [JsonChangeSource.undo] it is the best node to focus in the restored
  /// document: the edit's target for in-place edits, moves, removals,
  /// duplicates, and type changes (those nodes exist again), or the parent for
  /// inserts (the inserted node is gone after undo).
  ///
  /// For [JsonChangeSource.redo] it is the same id the original edit reported,
  /// so the inserted or duplicated node can be focused again.
  final JsonNodeId? affectedNodeId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonDocumentChange &&
          identical(previousDocument, other.previousDocument) &&
          identical(document, other.document) &&
          edit == other.edit &&
          source == other.source &&
          affectedNodeId == other.affectedNodeId;

  @override
  int get hashCode => Object.hash(
    identityHashCode(previousDocument),
    identityHashCode(document),
    edit,
    source,
    affectedNodeId,
  );

  @override
  String toString() =>
      'JsonDocumentChange(source: $source, edit: $edit, '
      'affectedNodeId: $affectedNodeId)';
}
