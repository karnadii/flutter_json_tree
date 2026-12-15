import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_edit.dart';
import 'json_node.dart';

/// Why an edit was rejected.
enum JsonEditErrorCode {
  /// The target, parent, or destination id does not exist.
  nodeNotFound,

  /// The root node cannot be removed.
  cannotRemoveRoot,

  /// The root node cannot be moved.
  cannotMoveRoot,

  /// The root node cannot be duplicated.
  cannotDuplicateRoot,

  /// The root node cannot be extracted as a new document.
  cannotExtractRoot,

  /// A node cannot be moved into itself or one of its own descendants.
  cannotMoveIntoSelf,

  /// The destination is not an object or array.
  invalidParent,

  /// The target cannot be edited (for example a closing bracket).
  invalidTarget,

  /// An object edit needs a property key.
  missingKey,

  /// A sibling in the destination object already uses the key.
  duplicateKey,

  /// A child index is negative or past the end of the collection.
  indexOutOfRange,

  /// The requested kind cannot be created by an edit.
  invalidKind,

  /// The payload is not a JSON-compatible value for the requested kind.
  invalidValue,

  /// The edit would exceed the configured maximum nesting depth.
  maxDepthExceeded,

  /// The edit would exceed the configured maximum node count.
  maxNodesExceeded,

  /// A custom [JsonEditValidator] rejected the edit.
  rejectedByValidator,
}

/// Where a rejected [JsonEditValidationResult] came from.
enum JsonEditValidationSource {
  /// The built-in structural checks in the document editor.
  builtIn,

  /// A user-supplied [JsonEditValidator].
  validator,
}

/// Outcome of validating a [JsonEdit].
@immutable
final class JsonEditValidationResult {
  /// A successful validation.
  const JsonEditValidationResult.valid()
    : isValid = true,
      message = null,
      code = null,
      source = null;

  /// A failed validation with a human-readable [message].
  ///
  /// [source] defaults to [JsonEditValidationSource.validator] so a rejection
  /// returned from a custom [JsonEditValidator] is attributed correctly
  /// without extra work.
  const JsonEditValidationResult.invalid(
    String this.message, {
    JsonEditErrorCode this.code = JsonEditErrorCode.rejectedByValidator,
    JsonEditValidationSource this.source = JsonEditValidationSource.validator,
  }) : isValid = false;

  /// Whether the edit may be applied.
  final bool isValid;

  /// Why the edit was rejected, or `null` when valid.
  final String? message;

  /// Machine-readable rejection reason, or `null` when valid.
  final JsonEditErrorCode? code;

  /// Which validation layer rejected the edit, or `null` when valid.
  final JsonEditValidationSource? source;

  @override
  bool operator ==(Object other) =>
      other is JsonEditValidationResult &&
      other.isValid == isValid &&
      other.message == message &&
      other.code == code &&
      other.source == source;

  @override
  int get hashCode => Object.hash(isValid, message, code, source);

  @override
  String toString() => isValid
      ? 'JsonEditValidationResult.valid()'
      : 'JsonEditValidationResult.invalid($message, code: $code, '
            'source: $source)';
}

/// User-supplied check run after the built-in structural validation.
///
/// [document] is the document the edit would be applied to (not the edited
/// result), so a validator can inspect the target before accepting or
/// rejecting the change. Return [JsonEditValidationResult.valid] to allow the
/// edit or [JsonEditValidationResult.invalid] to reject it.
typedef JsonEditValidator = JsonEditValidationResult Function(
  JsonDocument document,
  JsonEdit edit,
);

/// The outcome of applying a [JsonEdit] to a [JsonDocument].
@immutable
final class JsonEditResult {
  /// Creates an edit result.
  const JsonEditResult({
    required this.document,
    required this.edit,
    required this.validation,
    this.affectedNodeId,
  });

  /// The edited document, or the original document when the edit was
  /// rejected.
  final JsonDocument document;

  /// The edit that was requested.
  final JsonEdit edit;

  /// Whether the edit was applied and, when not, why.
  final JsonEditValidationResult validation;

  /// Id of the primary node affected by a successful edit, or `null`.
  ///
  /// This is the target for in-place edits, the new node for inserts and
  /// duplicates, the moved node for moves, and the removed id for removals.
  final JsonNodeId? affectedNodeId;

  /// Whether the edit was applied.
  bool get applied => validation.isValid;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditResult &&
          identical(document, other.document) &&
          edit == other.edit &&
          validation == other.validation &&
          affectedNodeId == other.affectedNodeId;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(document), edit, validation, affectedNodeId);

  @override
  String toString() =>
      'JsonEditResult(applied: $applied, edit: $edit, '
      'validation: $validation, affectedNodeId: $affectedNodeId)';
}
