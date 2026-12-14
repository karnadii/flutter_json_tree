import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import '../core/json_document.dart';
import '../core/json_search_options.dart';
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
/// be detected as stale/conflicting instead of silently rewritten. Each
/// snapshot also records the owning document controller's identity, so a
/// draft saved against one controller is never restored into a pane bound
/// to a different controller that happens to share its load generation.
///
/// Create sessions once outside `build` and dispose them when the pane goes
/// away. Standalone `JsonCode` widgets create and dispose an internal
/// session when none is supplied; `JsonEditorController` keeps one lazy
/// session for its code mode.
class JsonCodeSession extends ChangeNotifier {
  TextEditingValue? _draft;
  JsonDocument? _baselineDocument;
  int? _baselineRevision;
  int? _baselineLoadGeneration;

  /// Identity token of the document controller the draft was saved
  /// against (compared by identity on restore).
  Object? _baselineDocumentOwner;
  String? _errorMessage;
  final Set<int> _collapsedFolds = <int>{};
  double _scrollOffset = 0;

  /// Whether the saved draft's text diverges (semantically) from its
  /// baseline document, as last reported by the mounted editor.
  ///
  /// This is a cached flag maintained when the widget saves the draft (the
  /// widget's pristine check is itself cached), so reading it never
  /// re-encodes the document. It drives the pending-draft indicator on the
  /// Code mode segment.
  bool _isDiverged = false;

  /// The draft text and selection saved from the mounted editor, or `null`
  /// when no draft exists.
  TextEditingValue? get draft => _draft;

  /// The document the draft started from, or `null` when no draft exists.
  JsonDocument? get baselineDocument => _baselineDocument;

  /// The document controller's content revision when the draft started.
  int? get baselineRevision => _baselineRevision;

  /// Load generation the draft belongs to.
  ///
  /// Drafts never survive a fresh load: when the bound document's load
  /// generation differs, the draft is discarded instead of offered as an
  /// overwrite candidate.
  int? get baselineLoadGeneration => _baselineLoadGeneration;

  /// Identity of the document controller the draft was saved against, or
  /// `null` when no draft exists.
  ///
  /// Load generations alone cannot identify a document: two independent
  /// controllers loaded once each share generation 1. A draft is therefore
  /// restored only when both this owner and [baselineLoadGeneration]
  /// match the mounted pane's document controller; otherwise the session
  /// is reset and a fresh draft starts.
  ///
  /// Internal plumbing shared with the mounted widget; not part of the
  /// public API.
  @internal
  Object? get baselineDocumentOwner => _baselineDocumentOwner;

  /// Localized validation/parse error for the current draft, or `null`.
  String? get errorMessage => _errorMessage;

  /// Folded line indices in the draft, as an unmodifiable view.
  Set<int> get collapsedFolds => Set<int>.unmodifiable(_collapsedFolds);

  /// Vertical scroll offset of the editor, restored on remount.
  double get scrollOffset => _scrollOffset;

  /// Whether the saved draft diverges from its baseline document.
  ///
  /// `false` for a pristine draft (including formatting-only differences)
  /// and when no draft exists.
  bool get isDiverged => _isDiverged;

  final List<TextEditingValue> _undoStack = <TextEditingValue>[];
  final List<TextEditingValue> _redoStack = <TextEditingValue>[];

  String _searchQuery = '';
  JsonSearchOptions _searchOptions = JsonSearchOptions.defaults;
  String _searchError = '';
  List<JsonTextMatch> _searchMatches = const [];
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
  JsonSearchOptions get searchOptions => _searchOptions;

  /// Invalid-pattern message for the current search, or `null`.
  String? get searchError => _searchError.isEmpty ? null : _searchError;

  /// Matches of [searchQuery] in the current source, as UTF-16 offsets.
  List<JsonTextMatch> get searchMatches =>
      List<JsonTextMatch>.unmodifiable(_searchMatches);

  /// Number of current matches.
  int get searchMatchCount => _searchMatches.length;

  /// Index of the active match, or `-1` when there is none.
  int get currentSearchMatchIndex => _currentSearchMatchIndex;

  /// The active match, or `null` when there is none.
  JsonTextMatch? get currentSearchMatch =>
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
  @internal
  void setSearchVisibleSilently(bool visible) => _searchVisible = visible;

  /// Sets the search query, recomputing matches against the last searched
  /// source (if any), and notifies listeners on change.
  void setSearchQuery(String query) {
    updateSearch(
      query: query,
      options: _searchOptions,
      source: _lastSearchSource ?? '',
      resetCurrent: true,
    );
  }

  /// Sets the search options, recomputing matches against the last
  /// searched source (if any), and notifies listeners on change.
  void setSearchOptions(JsonSearchOptions options) {
    updateSearch(
      query: _searchQuery,
      options: options,
      source: _lastSearchSource ?? '',
      resetCurrent: true,
    );
  }

  /// Clears the search query and matches, and notifies listeners.
  void clearSearch() {
    updateSearch(
      query: '',
      options: _searchOptions,
      source: _lastSearchSource ?? '',
      resetCurrent: true,
    );
  }

  /// Recomputes matches for [source] with the given query/options.
  ///
  /// With [resetCurrent] the active match resets to the first match (used
  /// for query or option changes); otherwise the match at the previous
  /// active start offset is kept when it still exists (used after text
  /// edits). Listeners are notified only when the match state changed,
  /// unless [notify] is false (used during build-time revalidation).
  ///
  /// Widget-to-session plumbing: the mounted `JsonCode` widget recomputes
  /// matches against the live draft source. Hosts should prefer
  /// [setSearchQuery] / [setSearchOptions] / [clearSearch].
  @internal
  void updateSearch({
    required String query,
    required JsonSearchOptions options,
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

  static bool _sameMatches(List<JsonTextMatch> a, List<JsonTextMatch> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Whether a draft snapshot exists.
  bool get hasDraft => _draft != null;

  /// 1-based caret line of the saved draft snapshot, or `null` when no
  /// draft exists.
  ///
  /// This reads the snapshot the mounted editor last saved (on text
  /// changes); the mounted pane's status bar reads the live caret
  /// directly. Provided so headless status bars can render from the
  /// session alone.
  int? get caretLine {
    final draft = _draft;
    if (draft == null) return null;
    final offset = draft.selection.extentOffset.clamp(0, draft.text.length);
    return draft.text.substring(0, offset).split('\n').length;
  }

  /// 1-based caret column of the saved draft snapshot, or `null` when no
  /// draft exists.
  int? get caretColumn {
    final draft = _draft;
    if (draft == null) return null;
    final offset = draft.selection.extentOffset.clamp(0, draft.text.length);
    final before = draft.text.substring(0, offset);
    final lastBreak = before.lastIndexOf('\n');
    return offset - lastBreak;
  }

  /// Whether the saved draft snapshot parses as JSON.
  ///
  /// `true` when no draft exists (a loaded document is valid by
  /// construction).
  bool get isValid {
    final draft = _draft;
    if (draft == null) return true;
    try {
      jsonDecode(draft.text);
      return true;
    } on FormatException {
      return false;
    }
  }

  /// Whether local typing undo is available.
  bool get canUndoTyping => _undoStack.isNotEmpty;

  /// Whether local typing redo is available.
  bool get canRedoTyping => _redoStack.isNotEmpty;

  /// Pushes [value] onto the typing undo stack and clears typing redo.
  ///
  /// Callers push the value *before* replacing the editor text (for example
  /// before Format), so undo returns to the pre-command text.
  ///
  /// Widget-to-session plumbing driven by the mounted editor's text
  /// changes.
  @internal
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
    _draft = value;
    notifyListeners();
    return value;
  }

  /// Restores the most recent typing-redo snapshot, pushing [current] onto
  /// the undo stack. Returns `null` when nothing can be redone.
  TextEditingValue? redoTypingTo(TextEditingValue current) {
    if (_redoStack.isEmpty) return null;
    _undoStack.add(current);
    final value = _redoStack.removeLast();
    _draft = value;
    notifyListeners();
    return value;
  }

  /// Drops local typing history (after Apply, Revert, or a new baseline).
  void clearTypingHistory() {
    _undoStack.clear();
    _redoStack.clear();
  }

  /// Saves the current draft snapshot and notifies listeners.
  ///
  /// Widget-to-session plumbing: the mounted `JsonCode` widget mirrors its
  /// live editor (text, baseline, divergence, error, folds, and scroll)
  /// into the session on every change. [diverged] is the widget's cached
  /// pristine check (`true` when the draft text semantically differs from
  /// [baseline]).
  @internal
  void saveDraft(
    TextEditingValue value, {
    required JsonDocument baseline,
    required int baselineRevision,
    required int baselineLoadGeneration,
    required Object baselineDocumentOwner,
    required bool diverged,
    required String? error,
    required Iterable<int> collapsedFolds,
    required double scrollOffset,
  }) {
    _applyDraftSnapshot(
      value,
      baseline: baseline,
      baselineRevision: baselineRevision,
      baselineLoadGeneration: baselineLoadGeneration,
      baselineDocumentOwner: baselineDocumentOwner,
      diverged: diverged,
      error: error,
      collapsedFolds: collapsedFolds,
      scrollOffset: scrollOffset,
    );
    notifyListeners();
  }

  /// Saves the draft snapshot without notifying (used by the mounted
  /// widget from `dispose`, where notifying listeners that are unmounting
  /// in the same frame would mark widgets as needing build while the
  /// framework tree is locked).
  @internal
  void saveDraftSilently(
    TextEditingValue value, {
    required JsonDocument baseline,
    required int baselineRevision,
    required int baselineLoadGeneration,
    required Object baselineDocumentOwner,
    required bool diverged,
    required String? error,
    required Iterable<int> collapsedFolds,
    required double scrollOffset,
  }) => _applyDraftSnapshot(
    value,
    baseline: baseline,
    baselineRevision: baselineRevision,
    baselineLoadGeneration: baselineLoadGeneration,
    baselineDocumentOwner: baselineDocumentOwner,
    diverged: diverged,
    error: error,
    collapsedFolds: collapsedFolds,
    scrollOffset: scrollOffset,
  );

  void _applyDraftSnapshot(
    TextEditingValue value, {
    required JsonDocument baseline,
    required int baselineRevision,
    required int baselineLoadGeneration,
    required Object baselineDocumentOwner,
    required bool diverged,
    required String? error,
    required Iterable<int> collapsedFolds,
    required double scrollOffset,
  }) {
    _draft = value;
    _baselineDocument = baseline;
    _baselineRevision = baselineRevision;
    _baselineLoadGeneration = baselineLoadGeneration;
    _baselineDocumentOwner = baselineDocumentOwner;
    _isDiverged = diverged;
    _errorMessage = error;
    _collapsedFolds
      ..clear()
      ..addAll(collapsedFolds);
    _scrollOffset = scrollOffset;
  }

  /// Stores the draft error without notifying (widget plumbing used when
  /// no draft snapshot is being saved).
  @internal
  void setErrorMessage(String? error) => _errorMessage = error;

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
    _draft = null;
    _baselineDocument = null;
    _baselineRevision = null;
    _baselineLoadGeneration = null;
    _baselineDocumentOwner = null;
    _errorMessage = null;
    _isDiverged = false;
    _collapsedFolds.clear();
    _scrollOffset = 0;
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
