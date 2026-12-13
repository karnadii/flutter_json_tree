import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import '../core/json_document.dart';
import '../core/json_tree_search_options.dart';
import '../core/text_search.dart';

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

  String _searchQuery = '';
  JsonTreeSearchOptions _searchOptions = JsonTreeSearchOptions.defaults;
  String _searchError = '';
  List<TextSearchMatch> _searchMatches = const [];
  int _currentSearchMatchIndex = -1;
  bool _searchVisible = false;

  /// Source string the current matches were computed from (identity).
  ///
  /// Re-running a search over the identical source instance with the same
  /// query and options is a memo hit and never rescans the text.
  String? _lastSearchSource;
  int _searchComputationCount = 0;

  /// How many times Code search actually scanned the source text.
  ///
  /// Internal test/benchmark hook proving rebuilds with unchanged source
  /// and query perform zero match recomputation.
  @internal
  int get searchComputationCount => _searchComputationCount;

  /// Current Code search query (per pane; never shared with tree search).
  String get searchQuery => _searchQuery;

  /// Current Code search options.
  JsonTreeSearchOptions get searchOptions => _searchOptions;

  /// Invalid-pattern message for the current search, or `null`.
  String? get searchError => _searchError.isEmpty ? null : _searchError;

  /// Matches of [searchQuery] in the current source, as UTF-16 offsets.
  List<TextSearchMatch> get searchMatches =>
      List<TextSearchMatch>.unmodifiable(_searchMatches);

  /// Number of current matches.
  int get searchMatchCount => _searchMatches.length;

  /// Index of the active match, or `-1` when there is none.
  int get currentSearchMatchIndex => _currentSearchMatchIndex;

  /// The active match, or `null` when there is none.
  TextSearchMatch? get currentSearchMatch =>
      _currentSearchMatchIndex >= 0 &&
          _currentSearchMatchIndex < _searchMatches.length
      ? _searchMatches[_currentSearchMatchIndex]
      : null;

  /// Whether the Find panel is shown for this pane.
  bool get searchVisible => _searchVisible;

  /// Sets Find-panel visibility and notifies listeners on change.
  void setSearchVisible(bool visible) {
    if (_searchVisible == visible) return;
    _searchVisible = visible;
    notifyListeners();
  }

  /// Sets Find-panel visibility without notifying (used during build-time
  /// revalidation and initialization by the mounted widget).
  void setSearchVisibleSilently(bool visible) => _searchVisible = visible;

  /// Recomputes matches for [source] with the given query/options.
  ///
  /// With [resetCurrent] the active match resets to the first match (used
  /// for query or option changes); otherwise the match at the previous
  /// active start offset is kept when it still exists (used after text
  /// edits). Listeners are notified only when the match state changed,
  /// unless [notify] is false (used during build-time revalidation).
  void updateSearch({
    required String query,
    required JsonTreeSearchOptions options,
    required String source,
    bool resetCurrent = false,
    bool notify = true,
  }) {
    // Memo hit: identical source instance, same query and options — the
    // current matches are still valid, so never rescan the whole source.
    // (A genuinely new source string is a different instance and misses.)
    if (identical(source, _lastSearchSource) &&
        query == _searchQuery &&
        options == _searchOptions) {
      if (resetCurrent &&
          _searchMatches.isNotEmpty &&
          _currentSearchMatchIndex != 0) {
        _currentSearchMatchIndex = 0;
        if (notify) notifyListeners();
      }
      return;
    }
    final previousStart = currentSearchMatch?.start;
    final previousIndex = _currentSearchMatchIndex;
    _searchComputationCount++;
    final result = findTextMatches(source, query, options);
    _lastSearchSource = source;
    final changed =
        query != _searchQuery ||
        options != _searchOptions ||
        result.error != (_searchError.isEmpty ? null : _searchError) ||
        !_sameMatches(result.matches, _searchMatches);
    _searchQuery = query;
    _searchOptions = options;
    _searchError = result.error ?? '';
    _searchMatches = result.matches;
    if (_searchMatches.isEmpty) {
      _currentSearchMatchIndex = -1;
    } else if (resetCurrent || previousStart == null) {
      _currentSearchMatchIndex = 0;
    } else {
      var found = -1;
      for (var i = 0; i < _searchMatches.length; i++) {
        if (_searchMatches[i].start == previousStart) {
          found = i;
          break;
        }
      }
      _currentSearchMatchIndex = found >= 0
          ? found
          : previousIndex.clamp(0, _searchMatches.length - 1);
    }
    if (notify && changed) notifyListeners();
  }

  /// Moves to the next match, wrapping around, and notifies listeners.
  void nextSearchMatch() {
    if (_searchMatches.isEmpty) return;
    _currentSearchMatchIndex =
        (_currentSearchMatchIndex + 1) % _searchMatches.length;
    notifyListeners();
  }

  /// Moves to the previous match, wrapping around, and notifies listeners.
  void previousSearchMatch() {
    if (_searchMatches.isEmpty) return;
    _currentSearchMatchIndex = _currentSearchMatchIndex <= 0
        ? _searchMatches.length - 1
        : _currentSearchMatchIndex - 1;
    notifyListeners();
  }

  /// Makes the match at [index] active (clamped) and notifies listeners.
  void selectSearchMatch(int index) {
    if (_searchMatches.isEmpty) {
      if (_currentSearchMatchIndex != -1) {
        _currentSearchMatchIndex = -1;
        notifyListeners();
      }
      return;
    }
    final clamped = index.clamp(0, _searchMatches.length - 1);
    if (clamped == _currentSearchMatchIndex) return;
    _currentSearchMatchIndex = clamped;
    notifyListeners();
  }

  static bool _sameMatches(List<TextSearchMatch> a, List<TextSearchMatch> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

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
  ///
  /// The search query, options, and panel visibility are kept (matches are
  /// discarded and recomputed against the next source); a fresh load still
  /// discards the draft itself via [resetForNewLoad].
  void clearDraft() {
    clearDraftSilently();
    notifyListeners();
  }

  /// Clears the draft without notifying.
  ///
  /// Used by the mounted widget on build-time revalidation, where
  /// notifying would schedule a rebuild during build.
  @internal
  void clearDraftSilently() {
    draft = null;
    baselineDocument = null;
    baselineRevision = null;
    baselineLoadGeneration = null;
    errorMessage = null;
    collapsedFolds.clear();
    scrollOffset = 0;
    clearTypingHistory();
    _searchMatches = const [];
    _currentSearchMatchIndex = -1;
    _searchError = '';
    _lastSearchSource = null;
  }

  /// Resets the session for a fresh document load.
  ///
  /// A new load is a new document identity even when node ids or paths
  /// repeat, so no draft, baseline, or local history may carry over.
  void resetForNewLoad() => clearDraft();

  /// Resets the session for a fresh load without notifying.
  @internal
  void resetForNewLoadSilently() => clearDraftSilently();

  /// Notifies listeners after the mounted widget silently recomputed
  /// search matches during a rebuild.
  ///
  /// The widget schedules this after the frame so external session
  /// listeners observe recomputed state without any notification firing
  /// during build.
  @internal
  void notifyDerivedChanged() => notifyListeners();
}
