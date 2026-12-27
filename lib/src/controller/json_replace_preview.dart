import 'package:flutter/foundation.dart';

import '../core/json_node.dart';
import '../core/json_replaced_part.dart';
import 'json_pane_session.dart';

/// Why a match cannot be replaced.
enum JsonReplaceProblem {
  /// The new text is not a value of the same kind, for example `4x` for a
  /// number.
  invalidValue,

  /// The object already has a key with the new name.
  duplicateKey,

  /// The key would be empty.
  emptyKey,

  /// `canEdit` does not allow it.
  notAllowed,

  /// The match is in the text of an object or array that a table cell shows.
  collection,
}

/// One key, value, or place in the text that a replacement changes.
@immutable
final class JsonReplaceChange {
  /// Creates a change.
  const JsonReplaceChange({
    required this.before,
    required this.parts,
    this.nodeId,
    this.path,
    this.isKey = false,
    this.line,
    this.problem,
  });

  /// The key or value as text. In Code, the text around the match.
  final String before;

  /// What changes in [before], in order.
  final List<JsonReplacedPart> parts;

  /// The changed node, or `null` in Code.
  final JsonNodeId? nodeId;

  /// JSONPath of the changed node, or `null` in Code.
  final String? path;

  /// Whether the key of the node changes, and not its value.
  final bool isKey;

  /// Line of the match in Code, starting at 1, or `null` in Tree and Table.
  final int? line;

  /// Why this cannot be replaced, or `null` when it can.
  final JsonReplaceProblem? problem;

  /// Whether this can be replaced.
  bool get canApply => problem == null;

  /// [before] with [parts] replaced.
  String get after {
    final buffer = StringBuffer();
    var last = 0;
    for (final part in parts) {
      buffer
        ..write(before.substring(last, part.start))
        ..write(part.text);
      last = part.end;
    }
    buffer.write(before.substring(last));
    return buffer.toString();
  }

  @override
  String toString() =>
      'JsonReplaceChange(${line == null ? path : 'line $line'}'
      '${isKey ? ' key' : ''}: $before -> $after'
      '${problem == null ? '' : ', ${problem!.name}'})';
}

/// What replacing every match would change, before it happens.
///
/// `JsonPaneSession.previewReplaceAll` creates it. Show [changes], then
/// [apply] all of them or the ones the user kept:
///
/// ```dart
/// final preview = session.previewReplaceAll('EUR');
/// preview.apply(where: (change) => !change.isKey);
/// ```
///
/// The find bar shows it in a window with `showJsonReplacePreviewDialog`.
final class JsonReplacePreview {
  /// Creates a preview. Panes do this.
  @internal
  JsonReplacePreview({
    required List<JsonReplaceChange> changes,
    required this._apply,
    required this._isCurrent,
  }) : changes = List.unmodifiable(changes);

  /// Everything the search found and the replacement changes, with the
  /// matches that cannot be replaced marked by [JsonReplaceChange.problem].
  final List<JsonReplaceChange> changes;

  final JsonPaneResult Function(List<int> chosen) _apply;
  final bool Function() _isCurrent;

  /// Whether the pane still shows what this preview was made from.
  ///
  /// When it does not, [apply] fails and a new preview is needed.
  bool get isCurrent => _isCurrent();

  /// Replaces as one undo step, only the changes that [where] keeps when it
  /// is given. Changes with a problem are left out.
  JsonPaneResult apply({bool Function(JsonReplaceChange change)? where}) =>
      _apply([
        for (final (index, change) in changes.indexed)
          if (change.canApply && (where?.call(change) ?? true)) index,
      ]);
}

/// A preview without changes, whose `apply` returns [result].
@internal
JsonReplacePreview emptyReplacePreview(JsonPaneResult result) =>
    JsonReplacePreview(
      changes: const [],
      apply: (_) => result,
      isCurrent: () => true,
    );
