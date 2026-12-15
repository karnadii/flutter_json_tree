import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_edit.dart';
import 'json_node.dart';

/// One recorded edit together with the document snapshot to restore.
@immutable
final class JsonEditHistoryEntry {
  /// Creates a history entry.
  const JsonEditHistoryEntry({
    required this.document,
    required this.edit,
    this.affectedNodeId,
  });

  /// The document snapshot restored when replaying this entry: the document
  /// *before* [edit] for undo entries, or the document *after* [edit] for
  /// redo entries.
  final JsonDocument document;

  /// The edit that produced the following document.
  final JsonEdit edit;

  /// The primary node [edit] affected when it was applied, or `null`.
  ///
  /// This is `JsonEditResult.affectedNodeId`: the target of in-place edits,
  /// the new node for inserts and duplicates, the moved node for moves, and
  /// the removed id for removals. Redo reports it so callers can focus the
  /// node the redone edit produced.
  final JsonNodeId? affectedNodeId;

  @override
  bool operator ==(Object other) =>
      other is JsonEditHistoryEntry &&
      identical(other.document, document) &&
      other.edit == edit &&
      other.affectedNodeId == affectedNodeId;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(document), edit, affectedNodeId);

  @override
  String toString() =>
      'JsonEditHistoryEntry(edit: $edit, affectedNodeId: $affectedNodeId)';
}

/// Bounded undo/redo history for [JsonEdit]s.
///
/// The history stores the document preceding each edit. Callers apply edits
/// themselves and record the previous document:
///
/// ```dart
/// final result = document.setValue(id, 42);
/// if (result.applied) history.record(previous: document, edit: result.edit);
/// ```
///
/// [undo] and [redo] return the entry whose [JsonEditHistoryEntry.document] is
/// the document to restore; the caller does not need to re-apply the edit.
final class JsonEditHistory {
  /// Creates an empty history holding at most [maxEntries] undo steps.
  ///
  /// Throws [RangeError] if [maxEntries] is negative.
  JsonEditHistory({int maxEntries = 100})
    : _maxEntries = RangeError.checkNotNegative(maxEntries, 'maxEntries');

  final int _maxEntries;
  final List<JsonEditHistoryEntry> _undo = <JsonEditHistoryEntry>[];
  final List<JsonEditHistoryEntry> _redo = <JsonEditHistoryEntry>[];

  // The clean baseline is the undo-stack position (and top entry identity) at
  // the last markClean(). Storing the top entry distinguishes a rebuilt branch
  // from the original one at the same depth.
  int _cleanBelow = 0;
  JsonEditHistoryEntry? _cleanTop;

  /// Maximum number of undo steps retained.
  int get maxEntries => _maxEntries;

  /// Whether [undo] has an entry to restore.
  bool get canUndo => _undo.isNotEmpty;

  /// Whether [redo] has an entry to restore.
  bool get canRedo => _redo.isNotEmpty;

  /// Number of undo steps.
  int get undoCount => _undo.length;

  /// Number of redo steps.
  int get redoCount => _redo.length;

  /// Next entry that [undo] would restore, or `null` when empty.
  JsonEditHistoryEntry? get peekUndo => _undo.isEmpty ? null : _undo.last;

  /// Next entry that [redo] would restore, or `null` when empty.
  JsonEditHistoryEntry? get peekRedo => _redo.isEmpty ? null : _redo.last;

  /// Whether the current history position differs from the clean baseline.
  ///
  /// Undoing back to the exact state marked by [markClean] makes this `false`
  /// again. If the baseline has been evicted by [maxEntries], the history stays
  /// dirty until [markClean] or [clear].
  bool get isDirty {
    if (_cleanBelow < 0) return true;
    if (_undo.length != _cleanBelow) return true;
    if (_cleanBelow == 0) return false;
    return _undo.last != _cleanTop;
  }

  /// Marks the current position as clean.
  void markClean() {
    _cleanBelow = _undo.length;
    _cleanTop = _undo.isEmpty ? null : _undo.last;
  }

  /// Records an applied edit.
  ///
  /// [previous] is the document before [edit] and [affectedNodeId] is the id
  /// the edit reported as its primary effect. Recording clears the redo stack
  /// and drops the oldest undo entries beyond [maxEntries].
  void record({
    required JsonDocument previous,
    required JsonEdit edit,
    JsonNodeId? affectedNodeId,
  }) {
    _redo.clear();
    _undo.add(
      JsonEditHistoryEntry(
        document: previous,
        edit: edit,
        affectedNodeId: affectedNodeId,
      ),
    );
    var dropped = 0;
    while (_undo.length > _maxEntries) {
      _undo.removeAt(0);
      dropped++;
    }
    if (dropped > 0) _evictClean(dropped);
  }

  /// Undoes the last edit and returns the document to restore.
  ///
  /// [current] is the document the undo is performed on; it is pushed onto the
  /// redo stack together with the undone edit. Returns `null` when there is
  /// nothing to undo.
  JsonEditHistoryEntry? undo(JsonDocument current) {
    if (_undo.isEmpty) return null;
    final entry = _undo.removeLast();
    _redo.add(
      JsonEditHistoryEntry(
        document: current,
        edit: entry.edit,
        affectedNodeId: entry.affectedNodeId,
      ),
    );
    return entry;
  }

  /// Redoes the last undone edit and returns the document to restore.
  ///
  /// [current] is the document the redo is performed on; it is pushed back onto
  /// the undo stack together with the redone edit. Returns `null` when there is
  /// nothing to redo.
  JsonEditHistoryEntry? redo(JsonDocument current) {
    if (_redo.isEmpty) return null;
    final entry = _redo.removeLast();
    _undo.add(
      JsonEditHistoryEntry(
        document: current,
        edit: entry.edit,
        affectedNodeId: entry.affectedNodeId,
      ),
    );
    return entry;
  }

  /// Discards all undo and redo entries and resets the clean baseline.
  void clear() {
    _undo.clear();
    _redo.clear();
    _cleanBelow = 0;
    _cleanTop = null;
  }

  void _evictClean(int dropped) {
    if (_cleanBelow < 0) return;
    _cleanBelow -= dropped;
    if (_cleanBelow < 0) {
      _cleanBelow = -1;
      _cleanTop = null;
    } else if (_cleanBelow == 0) {
      _cleanTop = null;
    }
  }

  @override
  String toString() =>
      'JsonEditHistory(undoCount: $undoCount, redoCount: $redoCount, '
      'maxEntries: $_maxEntries, isDirty: $isDirty)';
}
