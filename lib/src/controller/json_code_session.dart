import 'package:flutter/widgets.dart';

import '../core/json_document.dart';

/// Holds the draft state of one `JsonCode` pane across unmounts and mode
/// switches: the edited text and selection, the document revision the draft
/// started from, its validation error, folded lines, scroll offsets, and
/// local typing undo/redo snapshots.
///
/// The session stores plain snapshots only; the mounted widget owns the
/// live text controller and writes snapshots back as the user types. A
/// fresh document load on the bound document controller clears the draft
/// (see [resetForNewLoad]); ordinary edits do not, so a diverged draft can
/// be detected as stale/conflicting instead of silently rewritten.
///
/// Create sessions once outside `build` and dispose them when the pane goes
/// away. Standalone `JsonCode` widgets create and dispose an internal
/// session when none is supplied; `JsonEditorController` keeps one lazy
/// session for its code mode.
class JsonCodeSession extends ChangeNotifier {
  /// The draft text and selection saved from the mounted editor, or `null`
  /// when no draft exists.
  TextEditingValue? draft;

  /// The document the draft started from, or `null` when no draft exists.
  JsonDocument? baselineDocument;

  /// The document controller's content revision when the draft started.
  int? baselineRevision;

  /// Load generation the draft belongs to.
  ///
  /// Drafts never survive a fresh load: when the bound document's load
  /// generation differs, the draft is discarded instead of offered as an
  /// overwrite candidate.
  int? baselineLoadGeneration;

  /// Localized validation/parse error for the current draft, or `null`.
  String? errorMessage;

  /// Folded line indices in the draft.
  final Set<int> collapsedFolds = <int>{};

  /// Vertical scroll offset of the editor, restored on remount.
  double scrollOffset = 0;

  final List<TextEditingValue> _undoStack = <TextEditingValue>[];
  final List<TextEditingValue> _redoStack = <TextEditingValue>[];

  /// Whether a draft snapshot exists.
  bool get hasDraft => draft != null;

  /// Whether local typing undo is available.
  bool get canUndoTyping => _undoStack.isNotEmpty;

  /// Whether local typing redo is available.
  bool get canRedoTyping => _redoStack.isNotEmpty;

  /// Pushes [value] onto the typing undo stack and clears typing redo.
  ///
  /// Callers push the value *before* replacing the editor text (for example
  /// before Format), so undo returns to the pre-command text.
  void recordTypingUndo(TextEditingValue value) {
    _undoStack.add(value);
    if (_undoStack.length > 200) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  /// Restores the most recent typing-undo snapshot, pushing [current] onto
  /// the redo stack. Returns `null` when nothing can be undone.
  TextEditingValue? undoTypingTo(TextEditingValue current) {
    if (_undoStack.isEmpty) return null;
    _redoStack.add(current);
    final value = _undoStack.removeLast();
    draft = value;
    notifyListeners();
    return value;
  }

  /// Restores the most recent typing-redo snapshot, pushing [current] onto
  /// the undo stack. Returns `null` when nothing can be redone.
  TextEditingValue? redoTypingTo(TextEditingValue current) {
    if (_redoStack.isEmpty) return null;
    _undoStack.add(current);
    final value = _redoStack.removeLast();
    draft = value;
    notifyListeners();
    return value;
  }

  /// Drops local typing history (after Apply, Revert, or a new baseline).
  void clearTypingHistory() {
    _undoStack.clear();
    _redoStack.clear();
  }

  /// Saves the current draft snapshot and notifies listeners.
  void saveDraft(
    TextEditingValue value, {
    required JsonDocument baseline,
    required int baselineRevision,
    required int baselineLoadGeneration,
  }) {
    draft = value;
    baselineDocument = baseline;
    this.baselineRevision = baselineRevision;
    this.baselineLoadGeneration = baselineLoadGeneration;
    notifyListeners();
  }

  /// Clears the draft, folds, scroll offset, error, and typing history.
  void clearDraft() {
    draft = null;
    baselineDocument = null;
    baselineRevision = null;
    baselineLoadGeneration = null;
    errorMessage = null;
    collapsedFolds.clear();
    scrollOffset = 0;
    clearTypingHistory();
    notifyListeners();
  }

  /// Resets the session for a fresh document load.
  ///
  /// A new load is a new document identity even when node ids or paths
  /// repeat, so no draft, baseline, or local history may carry over.
  void resetForNewLoad() => clearDraft();
}
