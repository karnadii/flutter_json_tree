import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import '../core/json_decoder.dart';
import '../core/json_document.dart';
import '../core/json_edit_validation.dart';
import '../core/json_search_options.dart';
import '../core/json_syntax_error.dart';
import '../core/text_boundaries.dart';
import '../core/text_search.dart';
import 'json_bound_session.dart';
import 'json_document_controller.dart';
import 'json_pane_binding.dart';
import 'json_pane_session.dart';
import 'json_replace_preview.dart';

/// Why a headless Code draft action (see [JsonCodeSession.apply] and
/// friends) did not run.
enum JsonCodeDraftFailure {
  /// No `JsonCode` pane is mounted for this session, so the action has no
  /// live draft or document to act on.
  notMounted,

  /// The mounted pane is read-only (`JsonCode.readOnly` is `true`).
  readOnly,

  /// The mounted pane is not editing (no live draft exists).
  notEditing,

  /// The draft is stale: the document changed since the draft began, so
  /// ordinary Apply is refused (see [JsonCodeSession.replaceWithDraft]).
  staleDraft,

  /// The draft belongs to a previous document load and was discarded.
  freshLoad,

  /// The draft is not valid JSON.
  invalidJson,

  /// The decoded draft contains a value JSON cannot re-encode.
  ///
  /// No longer reported: numbers beyond the range of a double keep their exact
  /// text now, so every valid draft can be formatted.
  @Deprecated('No longer reported. Will be removed in 1.0.0.')
  unsupportedValue,

  /// The draft is not stale, so there is no confirmed overwrite to perform.
  notStale,

  /// The document root is missing.
  ///
  /// No longer reported: Apply gives an empty document its first value.
  @Deprecated('No longer reported. Will be removed in 1.0.0.')
  noDocumentRoot,

  /// The document controller rejected the edit; see
  /// [JsonCodeDraftResult.editResult].
  rejected,

  /// The mounted pane has a `canEdit` permission gate; whole-document Code
  /// writes are restricted.
  permissionRestricted,

  /// There is no draft-typing or eligible document history to undo.
  nothingToUndo,

  /// There is no draft-typing or eligible document history to redo.
  nothingToRedo,
}

/// Outcome of a headless Code draft action ([JsonCodeSession.apply],
/// [JsonCodeSession.revert], [JsonCodeSession.format],
/// [JsonCodeSession.minify], [JsonCodeSession.replaceWithDraft]).
///
/// On success, [failure] is `null`. On failure, [failure] names the reason
/// and [message] carries the localized, user-presentable detail when the
/// mounted pane produced one (for example the `line:column` parse error or
/// the validator's rejection message); [editResult] carries the rejected
/// [JsonEditResult] when the document controller refused the edit.
@immutable
final class JsonCodeDraftResult implements JsonPaneResult {
  /// A successful action. [editResult] is set for Apply/Replace-with-draft
  /// commits and `null` for local draft actions (Revert, Format, Minify).
  const JsonCodeDraftResult.success({
    this.count = 0,
    this.editResult,
    this.message,
  }) : succeeded = true,
       failure = null;

  /// A failed action with the given [failure] reason.
  const JsonCodeDraftResult.failure(
    JsonCodeDraftFailure this.failure, {
    this.count = 0,
    this.message,
    this.editResult,
  }) : succeeded = false;

  /// Whether the action succeeded.
  @override
  final bool succeeded;

  /// Why the action failed, or `null` on success.
  final JsonCodeDraftFailure? failure;

  /// Replacements applied or single edit steps performed (`0` otherwise).
  @override
  final int count;

  /// Localized detail for [failure], when available.
  final String? message;

  /// The document edit result for Apply commits and rejections, or `null`.
  @override
  final JsonEditResult? editResult;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonCodeDraftResult &&
          succeeded == other.succeeded &&
          failure == other.failure &&
          count == other.count &&
          message == other.message &&
          editResult == other.editResult;

  @override
  int get hashCode =>
      Object.hash(succeeded, failure, count, message, editResult);

  @override
  String toString() =>
      'JsonCodeDraftResult(succeeded: $succeeded, failure: $failure, '
      'count: $count, message: $message, editResult: $editResult)';
}

/// One reversible text edit in the typing history.
///
/// Stores only the changed range plus the selections and composing ranges on
/// both sides, instead of two full [TextEditingValue] snapshots. For a 1 MB
/// draft and 200 small edits the retained text is the changed characters,
/// not 200 MB.
@immutable
class _TypingEdit {
  const _TypingEdit({
    required this.start,
    required this.removed,
    required this.inserted,
    required this.beforeSelection,
    required this.afterSelection,
    required this.beforeComposing,
    required this.afterComposing,
    required this.beforeLength,
    required this.afterLength,
  });

  /// Computes the minimal single-range edit turning [before] into [after].
  ///
  /// The range is widened to whole grapheme clusters on both sides (the same
  /// logical boundary in both texts, so the shared prefix and suffix stay
  /// identical): an undo entry never splits a surrogate pair, a combining
  /// sequence or an emoji ZWJ sequence even when the intermediate text is
  /// never shown.
  factory _TypingEdit.between(
    TextEditingValue before,
    TextEditingValue after, {
    int? changedStart,
    int? changedEnd,
  }) {
    final a = before.text;
    final b = after.text;
    final int prefix;
    final int suffix;
    if (changedStart != null &&
        changedEnd != null &&
        changedStart >= 0 &&
        changedStart <= changedEnd &&
        changedEnd <= a.length) {
      // The caller knows the replaced range (a mounted-window edit), so the
      // common prefix/suffix need not be rescanned over the whole draft.
      prefix = changedStart;
      suffix = (a.length - changedEnd).clamp(0, b.length - prefix);
    } else {
      final limit = math.min(a.length, b.length);
      var head = 0;
      while (head < limit && a.codeUnitAt(head) == b.codeUnitAt(head)) {
        head++;
      }
      var tail = 0;
      while (tail < limit - head &&
          a.codeUnitAt(a.length - 1 - tail) ==
              b.codeUnitAt(b.length - 1 - tail)) {
        tail++;
      }
      prefix = head;
      suffix = tail;
    }
    // Snap the changed range out to whole characters without splitting the
    // common prefix/suffix shared by both texts.
    var start = prefix;
    while (start > 0 &&
        (graphemeBoundaryBefore(a, start) != start ||
            graphemeBoundaryBefore(b, start) != start)) {
      start--;
    }
    var endA = a.length - suffix;
    var endB = b.length - suffix;
    while (endA < a.length &&
        (graphemeBoundaryBefore(a, endA) != endA ||
            graphemeBoundaryBefore(b, endB) != endB)) {
      endA++;
      endB++;
    }
    return _TypingEdit(
      start: start,
      removed: a.substring(start, endA),
      inserted: b.substring(start, endB),
      beforeSelection: before.selection,
      afterSelection: after.selection,
      beforeComposing: before.composing,
      afterComposing: after.composing,
      beforeLength: a.length,
      afterLength: b.length,
    );
  }

  final int start;
  final String removed;
  final String inserted;
  final TextSelection beforeSelection;
  final TextSelection afterSelection;
  final TextRange beforeComposing;
  final TextRange afterComposing;

  /// Lengths of the texts this edit was recorded between, to reject replay
  /// on a diverged buffer instead of corrupting it.
  final int beforeLength;
  final int afterLength;

  /// Number of UTF-16 units this entry retains.
  int get retainedLength => removed.length + inserted.length;

  /// Whether [current] is exactly the text this edit produced.
  bool matchesAfter(TextEditingValue current) =>
      current.text.length == afterLength &&
      current.text.startsWith(inserted, start);

  /// Whether [current] is exactly the text this edit consumed.
  bool matchesBefore(TextEditingValue current) =>
      current.text.length == beforeLength &&
      current.text.startsWith(removed, start);

  /// The value before this edit, given the value after it.
  TextEditingValue undo(TextEditingValue current) => TextEditingValue(
    text: current.text.replaceRange(start, start + inserted.length, removed),
    selection: _clampSelection(beforeSelection, beforeLength),
    composing: _validComposing(beforeComposing, beforeLength),
  );

  /// The value after this edit, given the value before it.
  TextEditingValue redo(TextEditingValue current) => TextEditingValue(
    text: current.text.replaceRange(start, start + removed.length, inserted),
    selection: _clampSelection(afterSelection, afterLength),
    composing: _validComposing(afterComposing, afterLength),
  );

  static TextSelection _clampSelection(TextSelection selection, int length) {
    if (!selection.isValid) return selection;
    return TextSelection(
      baseOffset: selection.baseOffset.clamp(0, length),
      extentOffset: selection.extentOffset.clamp(0, length),
      affinity: selection.affinity,
    );
  }

  static TextRange _validComposing(TextRange composing, int length) {
    if (!composing.isValid || composing.end > length) return TextRange.empty;
    return composing;
  }
}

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
///
/// The session also carries the headless draft actions ([apply], [revert],
/// [format], [minify], [replaceWithDraft], [replaceCurrent], [replaceAll],
/// [copyTargetText], [canApply], [isStale]) so an app can hide every built-in bar
/// and drive the pane from its own UI with a `ListenableBuilder`; the
/// mounted pane registers the live-draft handlers behind them, and the
/// built-in bars call the same methods. Without a mounted pane the
/// actions are no-ops returning a [JsonCodeDraftFailure.notMounted]
/// failure (see [isMounted]).
final class JsonCodeSession extends ChangeNotifier
    implements JsonPaneSession, JsonBoundSession {
  /// Creates a session bound to [document] for life.
  ///
  /// The session adopts [document]'s load generation changes (a fresh load
  /// clears the draft and local typing history) and detaches when either the
  /// session or the document controller is disposed. Dispose the session
  /// before its document controller.
  JsonCodeSession({required JsonDocumentController document})
    : _documentController = document,
      _lastLoadGeneration = document.loadGeneration {
    document.attachSession(this);
    document.documentListenable.addListener(_onDocumentChanged);
  }

  final JsonDocumentController _documentController;
  int _lastLoadGeneration;
  bool _disposed = false;
  bool _detachedFromDocument = false;
  JsonPaneBinding? _activeBinding;

  /// The document controller this session is bound to.
  @override
  JsonDocumentController get documentController => _documentController;

  /// Whether this session has been disposed.
  @internal
  bool get isDisposed => _disposed;

  void _onDocumentChanged() {
    if (_disposed) return;
    final generation = _documentController.loadGeneration;
    if (generation == _lastLoadGeneration) return;
    _lastLoadGeneration = generation;
    resetForNewLoad();
  }

  /// Detaches from the owning document controller without disposing this
  /// session.
  @internal
  @override
  void detachFromDocument() {
    if (_detachedFromDocument) return;
    _detachedFromDocument = true;
    _documentController.documentListenable.removeListener(_onDocumentChanged);
    _documentController.detachSession(this);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _activeBinding?.release();
    _activeBinding = null;
    detachFromDocument();
    super.dispose();
  }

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
  @internal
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

  /// Whether the pane is about to apply the draft by itself, so nothing
  /// waits for the user.
  @internal
  bool draftAppliesItself = false;

  /// Bounded reversible typing edits, oldest first.
  ///
  /// Each entry keeps only its changed range (see [_TypingEdit]); the redo
  /// stack holds edits that were undone, newest last.
  static const int _kMaxUndoRetainedChars = 8 * 1024 * 1024;
  final List<_TypingEdit> _undoStack = <_TypingEdit>[];
  final List<_TypingEdit> _redoStack = <_TypingEdit>[];
  int _undoRetainedChars = 0;

  String _searchQuery = '';
  JsonSearchOptions _searchOptions = JsonSearchOptions.defaults;
  String _searchError = '';
  List<JsonTextMatch> _searchMatches = const [];

  /// Immutable snapshot of [_searchMatches], rebuilt at most once per
  /// replacement.
  ///
  /// The viewer reads the match list per rendered line; copying the whole
  /// list on every read was O(lines × matches). Because the snapshot is a
  /// copy, an earlier reference never changes when matches are replaced.
  List<JsonTextMatch>? _searchMatchesSnapshot;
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
  @override
  String get searchQuery => _searchQuery;

  /// Current Code search options.
  @override
  JsonSearchOptions get searchOptions => _searchOptions;

  /// Invalid-pattern message for the current search, or `null`.
  @override
  String? get searchError => _searchError.isEmpty ? null : _searchError;

  /// Matches of [searchQuery] in the current source, as UTF-16 offsets.
  ///
  /// Returns one cached immutable snapshot per match-list version.
  List<JsonTextMatch> get searchMatches => _searchMatchesSnapshot ??=
      List<JsonTextMatch>.unmodifiable(_searchMatches);

  /// Number of current matches.
  @override
  int get searchMatchCount => _searchMatches.length;

  /// Index of the active match, or `-1` when there is none.
  @override
  int get currentSearchMatchIndex => _currentSearchMatchIndex;

  /// The active match, or `null` when there is none.
  JsonTextMatch? get currentSearchMatch =>
      _currentSearchMatchIndex >= 0 &&
          _currentSearchMatchIndex < _searchMatches.length
      ? _searchMatches[_currentSearchMatchIndex]
      : null;

  /// Whether the Find panel is shown for this pane.
  @override
  bool get searchVisible => _searchVisible;

  /// Sets Find-panel visibility and notifies listeners on change.
  @override
  void setSearchVisible(bool visible) {
    if (_searchVisible == visible) return;
    _searchVisible = visible;
    notifyListeners();
  }

  /// Sets Find-panel visibility without notifying (used during build-time
  /// revalidation and initialization by the mounted widget).
  @internal
  void setSearchVisibleSilently(bool visible) => _searchVisible = visible;

  String _currentSearchSource() =>
      _searchSourceHandler?.call() ?? _draft?.text ?? _lastSearchSource ?? '';

  /// Counts the steps through the matches and the changed searches, so the
  /// mounted pane scrolls to the match whoever asked for it.
  @internal
  int get searchSteps => _searchSteps;
  int _searchSteps = 0;

  /// Applies search [query] (and optionally [options]) immediately against
  /// the live draft source, notifying listeners on change.
  @override
  void search(String query, {JsonSearchOptions? options}) {
    final nextOptions = options ?? _searchOptions;
    if (query == _searchQuery && nextOptions == _searchOptions) return;
    _searchSteps++;
    updateSearch(
      query: query,
      options: nextOptions,
      source: _currentSearchSource(),
      resetCurrent: true,
    );
  }

  /// Replaces the search options, preserving the query and recomputing
  /// matches immediately against the live draft source.
  @override
  void setSearchOptions(JsonSearchOptions options) {
    if (options == _searchOptions) return;
    _searchSteps++;
    updateSearch(
      query: _searchQuery,
      options: options,
      source: _currentSearchSource(),
      resetCurrent: true,
    );
  }

  /// Clears the search query, matches and active match index, preserving
  /// [searchOptions].
  @override
  void clearSearch() {
    if (_searchQuery.isEmpty &&
        _searchMatches.isEmpty &&
        _currentSearchMatchIndex == -1 &&
        _searchError.isEmpty) {
      return;
    }
    updateSearch(
      query: '',
      options: _searchOptions,
      source: _currentSearchSource(),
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
  /// [search] / [setSearchOptions] / [clearSearch].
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
    _searchMatchesSnapshot = null;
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

  /// Moves to the next match, wrapping once. Returns `false` when there is
  /// no match.
  @override
  bool nextMatch() {
    if (_searchMatches.isEmpty) return false;
    _currentSearchMatchIndex =
        (_currentSearchMatchIndex + 1) % _searchMatches.length;
    _searchSteps++;
    notifyListeners();
    return true;
  }

  /// Moves to the previous match, wrapping once. Returns `false` when there
  /// is no match.
  @override
  bool previousMatch() {
    if (_searchMatches.isEmpty) return false;
    _currentSearchMatchIndex = _currentSearchMatchIndex <= 0
        ? _searchMatches.length - 1
        : _currentSearchMatchIndex - 1;
    _searchSteps++;
    notifyListeners();
    return true;
  }

  /// Makes the match at [index] active (clamped) and scrolls to it.
  void selectSearchMatch(int index) {
    if (_searchMatches.isEmpty) {
      if (_currentSearchMatchIndex != -1) {
        _currentSearchMatchIndex = -1;
        notifyListeners();
      }
      return;
    }
    final clamped = index.clamp(0, _searchMatches.length - 1);
    _currentSearchMatchIndex = clamped;
    _searchSteps++;
    notifyListeners();
  }

  static bool _sameMatches(List<JsonTextMatch> a, List<JsonTextMatch> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ---------------------------------------------------------------------
  // Headless draft actions
  //
  // The mounted `JsonCode` pane registers handlers for the live draft
  // operations below (apply/revert/format/minify/replace-with-draft, find
  // replace in the draft, and the live copy text / commit enablement).
  // The built-in toolbar, commit strip, keyboard Apply shortcut, and find
  // bar all call these same public methods, so an app that hides every
  // built-in bar drives the identical code paths from its own UI. When no
  // pane is mounted for this session the actions are no-ops returning a
  // [JsonCodeDraftFailure.notMounted] failure (replace returns `0`).
  // ---------------------------------------------------------------------

  JsonCodeDraftResult Function()? _applyHandler;
  JsonCodeDraftResult Function()? _revertHandler;
  JsonCodeDraftResult Function()? _formatHandler;
  JsonCodeDraftResult Function()? _minifyHandler;
  JsonCodeDraftResult Function()? _replaceWithDraftHandler;
  JsonCodeDraftResult Function(String)? _replaceCurrentHandler;
  JsonCodeDraftResult Function(String)? _replaceAllHandler;
  JsonReplacePreview Function(String)? _previewReplaceHandler;
  JsonCodeDraftResult Function({required bool typingOnly})? _undoHandler;
  JsonCodeDraftResult Function({required bool typingOnly})? _redoHandler;
  bool Function()? _canUndoHandler;
  bool Function()? _canRedoHandler;
  String? Function()? _copyTextHandler;
  String Function()? _searchSourceHandler;
  bool Function()? _canApplyHandler;
  bool Function()? _isStaleHandler;
  void Function(bool folded)? _setAllFoldedHandler;
  bool Function()? _commitEditsHandler;
  JsonCodeDraftResult Function()? _repairHandler;
  JsonCodeDraftResult Function(String text)? _setDraftHandler;

  /// Registers the mounted pane's headless handlers and returns the
  /// idempotent release handle for that binding.
  ///
  /// Internal plumbing: the mounted `JsonCode` widget registers its draft
  /// operations on bind and releases them on teardown/session swap, so
  /// session actions always act on the live editor buffer. A second active
  /// pane registration throws and leaves the first binding intact.
  @internal
  JsonPaneBinding registerHeadlessHandlers({
    required JsonCodeDraftResult Function() apply,
    required JsonCodeDraftResult Function() revert,
    required JsonCodeDraftResult Function() format,
    required JsonCodeDraftResult Function() minify,
    required JsonCodeDraftResult Function() replaceWithDraft,
    required JsonCodeDraftResult Function(String) replaceCurrent,
    required JsonCodeDraftResult Function(String) replaceAll,
    required JsonReplacePreview Function(String) previewReplace,
    required JsonCodeDraftResult Function({required bool typingOnly}) undo,
    required JsonCodeDraftResult Function({required bool typingOnly}) redo,
    required bool Function() canUndo,
    required bool Function() canRedo,
    required String? Function() copyText,
    required String Function() searchSource,
    required bool Function() canApply,
    required bool Function() isStale,
    required void Function(bool folded) setAllFolded,
    required bool Function() commitEdits,
    required JsonCodeDraftResult Function() repair,
    required JsonCodeDraftResult Function(String text) setDraft,
  }) {
    if (_disposed) {
      throw StateError('This JsonCodeSession has been disposed.');
    }
    if (_activeBinding != null) {
      throw StateError(
        'This JsonCodeSession is already mounted by another JsonCode pane. '
        'Create a separate JsonCodeSession for each mounted pane.',
      );
    }
    _applyHandler = apply;
    _revertHandler = revert;
    _formatHandler = format;
    _minifyHandler = minify;
    _replaceWithDraftHandler = replaceWithDraft;
    _replaceCurrentHandler = replaceCurrent;
    _replaceAllHandler = replaceAll;
    _previewReplaceHandler = previewReplace;
    _undoHandler = undo;
    _redoHandler = redo;
    _canUndoHandler = canUndo;
    _canRedoHandler = canRedo;
    _copyTextHandler = copyText;
    _searchSourceHandler = searchSource;
    _canApplyHandler = canApply;
    _isStaleHandler = isStale;
    _setAllFoldedHandler = setAllFolded;
    _commitEditsHandler = commitEdits;
    _repairHandler = repair;
    _setDraftHandler = setDraft;
    late final JsonPaneBinding binding;
    binding = JsonPaneBinding(() {
      if (!identical(_activeBinding, binding)) return;
      _activeBinding = null;
      _applyHandler = null;
      _revertHandler = null;
      _formatHandler = null;
      _minifyHandler = null;
      _replaceWithDraftHandler = null;
      _replaceCurrentHandler = null;
      _replaceAllHandler = null;
      _previewReplaceHandler = null;
      _undoHandler = null;
      _redoHandler = null;
      _canUndoHandler = null;
      _canRedoHandler = null;
      _copyTextHandler = null;
      _searchSourceHandler = null;
      _canApplyHandler = null;
      _isStaleHandler = null;
      _setAllFoldedHandler = null;
      _commitEditsHandler = null;
      _repairHandler = null;
      _setDraftHandler = null;
    });
    _activeBinding = binding;
    return binding;
  }

  /// Whether a `JsonCode` pane is currently mounted for this session.
  ///
  /// [apply] and friends are no-ops returning
  /// [JsonCodeDraftFailure.notMounted] while this is `false`.
  @override
  bool get isMounted => _activeBinding != null;

  /// Applies the current draft as one undoable document edit.
  ///
  /// This is the exact code path of the built-in toolbar Apply button and
  /// the `Ctrl`/`Cmd`+`Enter` shortcut: read-only panes, stale drafts
  /// (the document changed since the draft began), fresh loads, invalid
  /// JSON, and validator rejections all fail without touching the
  /// document, and the mounted pane keeps editing the applied document.
  /// When no pane is mounted, returns a
  /// [JsonCodeDraftFailure.notMounted] failure.
  JsonCodeDraftResult apply() =>
      _applyHandler?.call() ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Discards draft changes and restores the draft from the current
  /// document, staying in the editor (the built-in Revert action).
  ///
  /// Returns a [JsonCodeDraftFailure.notMounted] failure when no pane is
  /// mounted and a [JsonCodeDraftFailure.readOnly] /
  /// [JsonCodeDraftFailure.notEditing] failure when the mounted pane
  /// cannot edit.
  JsonCodeDraftResult revert() =>
      _revertHandler?.call() ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Turns an almost-valid draft into JSON (the built-in Repair action).
  ///
  /// Uses `repairJson`, changes the draft only, and records one local
  /// typing-undo step. [JsonCodeDraftResult.count] is the number of repaired
  /// places, `0` when the draft was valid already. Text that is too far from
  /// JSON fails with [JsonCodeDraftFailure.invalidJson].
  JsonCodeDraftResult repair() =>
      _repairHandler?.call() ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Puts [text] into the editor without applying it, as if the user had
  /// typed it. It does not need to be valid JSON.
  ///
  /// Works before a pane is mounted too; the pane then opens with [text].
  /// `JsonEditorController.openText` uses it to show a file that is not valid
  /// JSON.
  JsonCodeDraftResult setDraft(String text) {
    final handler = _setDraftHandler;
    if (handler != null) return handler(text);
    storeDraft(text);
    notifyListeners();
    return const JsonCodeDraftResult.success();
  }

  /// [setDraft] without a mounted pane, and without notifying.
  @internal
  void storeDraft(String text) {
    clearTypingHistory();
    saveDraftSilently(
      TextEditingValue(
        text: text,
        selection: const TextSelection.collapsed(offset: 0),
      ),
      baseline: documentController.document,
      baselineRevision: documentController.contentRevision,
      baselineLoadGeneration: documentController.loadGeneration,
      baselineDocumentOwner: documentController,
      diverged: true,
      error: null,
      collapsedFolds: const [],
      scrollOffset: 0,
    );
    _draftSetFromOutside = true;
  }

  bool _draftSetFromOutside = false;

  /// Whether [setDraft] stored the draft while no pane was mounted. The next
  /// pane then checks it, and the answer is `false` from there on.
  @internal
  bool takeDraftSetFromOutside() {
    final result = _draftSetFromOutside;
    _draftSetFromOutside = false;
    return result;
  }

  /// Pretty-prints the draft locally (the built-in Format action).
  ///
  /// Operates on draft text only — including stale drafts — records one
  /// local typing-undo step, and never touches the document. Invalid
  /// JSON fails with [JsonCodeDraftFailure.invalidJson].
  JsonCodeDraftResult format() =>
      _formatHandler?.call() ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Compacts the draft to single-line JSON locally (the built-in Minify
  /// action). See [format] for the rules.
  JsonCodeDraftResult minify() =>
      _minifyHandler?.call() ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Replaces the current document with a stale but valid draft: the
  /// confirmed overwrite behind the built-in notice's
  /// Replace-with-draft action.
  ///
  /// Confirmation is the caller's job — this method performs the
  /// overwrite immediately when the same validity rules as the built-in
  /// action hold (stale draft in the same load, valid JSON, undo history
  /// enabled, editable pane); otherwise it fails without touching the
  /// document. Revision revalidation at commit is the mounted pane's:
  /// a document that moved again since the draft was checked simply
  /// makes the draft stale again, so re-check [isStale] before calling.
  JsonCodeDraftResult replaceWithDraft() =>
      _replaceWithDraftHandler?.call() ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Replaces the active find match in the draft (one local typing-undo
  /// step).
  ///
  /// This is the find bar's Replace action and matches the built-in
  /// control's result semantics: success with [JsonCodeDraftResult.count]
  /// `1` when replaced or `0` when nothing matched; failures carry a
  /// [JsonCodeDraftFailure] reason.
  @override
  JsonCodeDraftResult replaceCurrent(String replacement) =>
      _replaceCurrentHandler?.call(replacement) ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Replaces every find match in the draft from one snapshot (one local
  /// typing-undo step, zero-width safe).
  ///
  /// Success with [JsonCodeDraftResult.count] equal to the number of
  /// replacements (`0` when nothing matched); failures carry a
  /// [JsonCodeDraftFailure] reason.
  @override
  JsonCodeDraftResult replaceAll(String replacement) =>
      _replaceAllHandler?.call(replacement) ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// What [replaceAll] would change in the draft, one change per match.
  @override
  JsonReplacePreview previewReplaceAll(String replacement) =>
      _previewReplaceHandler?.call(replacement) ??
      emptyReplacePreview(
        const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted),
      );

  /// Whether [undo] or [undoTyping] can act right now.
  ///
  /// Draft typing history is available while the draft diverges; document
  /// history is offered only while a pristine draft is current. `false`
  /// when no pane is mounted or editing is restricted.
  @override
  bool get canUndo => _canUndoHandler?.call() ?? false;

  /// Whether [redo] or [redoTyping] can act right now.
  @override
  bool get canRedo => _canRedoHandler?.call() ?? false;

  /// Undoes the draft typing stack first, falling back to document history
  /// only while the draft is pristine and current. Never mixes the two in
  /// one call.
  @override
  JsonCodeDraftResult undo() =>
      _undoHandler?.call(typingOnly: false) ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Undoes only draft typing history; never falls back to document undo.
  JsonCodeDraftResult undoTyping() =>
      _undoHandler?.call(typingOnly: true) ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Redoes the draft typing stack first, falling back to document history
  /// only while the draft is pristine and current.
  @override
  JsonCodeDraftResult redo() =>
      _redoHandler?.call(typingOnly: false) ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Redoes only draft typing history; never falls back to document redo.
  JsonCodeDraftResult redoTyping() =>
      _redoHandler?.call(typingOnly: true) ??
      const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);

  /// Applies the draft when it differs from the document; `false` when that
  /// fails, or when it differs and no pane is mounted.
  ///
  /// Unlike [apply], a draft without changes counts as success.
  @override
  bool commitEdits() => _commitEditsHandler?.call() ?? !isDiverged;

  /// Folds every object and array inside the document (the toolbar's
  /// Collapse all). Does nothing when no pane is mounted or
  /// `JsonCodeOptions.enableFolding` is off.
  void collapseAll() => _setAllFoldedHandler?.call(true);

  /// Opens every fold (the toolbar's Expand all).
  void expandAll() => _setAllFoldedHandler?.call(false);

  /// The text the built-in Copy action copies: the exact live draft while
  /// editing, otherwise the current document text, or `null` when no pane
  /// is mounted and no draft exists.
  ///
  /// Code copy text is never reformatted.
  @override
  String? copyTargetText() => _copyTextHandler?.call() ?? _draft?.text;

  /// Whether the built-in Apply action is currently enabled: a mounted,
  /// editable, non-stale draft in the current load.
  ///
  /// `false` when no pane is mounted (staleness cannot be determined
  /// without the live document).
  bool get canApply => _canApplyHandler?.call() ?? false;

  /// Whether the draft is stale: the document changed since the draft
  /// began, so ordinary Apply is refused until [revert] or the confirmed
  /// [replaceWithDraft] resolves it.
  ///
  /// `false` when no pane is mounted or no draft exists.
  bool get isStale => _isStaleHandler?.call() ?? false;

  /// Alias of [isStale]: a stale draft conflicts with the current
  /// document.
  bool get hasConflict => isStale;

  /// Whether a draft snapshot exists.
  bool get hasDraft => _draft != null;

  /// Source text the cached caret line index and validity result belong to.
  ///
  /// Keyed by string identity: selection-only draft updates keep the same
  /// text instance, so caret moves never rescan the draft.
  String? _indexedCaretText;
  List<int>? _caretLineStarts;
  String? _validText;
  bool? _validResult;
  JsonSyntaxError? _syntaxError;
  int _validityDecodes = 0;

  /// How many times [isValid] actually decoded the draft text.
  ///
  /// Internal test/benchmark hook proving repeated status reads after a
  /// selection move reuse the memoized result.
  @internal
  int get validityDecodeCount => _validityDecodes;

  List<int> _lineStartsFor(String text) {
    if (identical(text, _indexedCaretText) && _caretLineStarts != null) {
      return _caretLineStarts!;
    }
    final starts = <int>[0];
    var index = text.indexOf('\n');
    while (index >= 0) {
      starts.add(index + 1);
      index = text.indexOf('\n', index + 1);
    }
    _indexedCaretText = text;
    _caretLineStarts = starts;
    return starts;
  }

  int _lineAt(String text, int offset) {
    final starts = _lineStartsFor(text);
    var lo = 0;
    var hi = starts.length;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (starts[mid] <= offset) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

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
    return _lineAt(draft.text, offset) + 1;
  }

  /// 1-based caret column of the saved draft snapshot, or `null` when no
  /// draft exists.
  int? get caretColumn {
    final draft = _draft;
    if (draft == null) return null;
    final offset = draft.selection.extentOffset.clamp(0, draft.text.length);
    final starts = _lineStartsFor(draft.text);
    return offset - starts[_lineAt(draft.text, offset)] + 1;
  }

  /// What is wrong in the saved draft snapshot, or `null` when it is JSON.
  ///
  /// `JsonEditorStrings.syntaxError` puts it into words.
  JsonSyntaxError? get syntaxError {
    if (isValid) return null;
    return _syntaxError ??= findJsonError(_draft!.text);
  }

  /// Whether the saved draft snapshot parses as JSON.
  ///
  /// `true` when no draft exists (a loaded document is valid by
  /// construction). The result is memoized per text instance so repeated
  /// status reads after a selection move never decode again.
  bool get isValid {
    final draft = _draft;
    if (draft == null) return true;
    final cached = _validResult;
    if (cached != null && identical(draft.text, _validText)) return cached;
    _validityDecodes++;
    final error = findJsonError(draft.text);
    _validText = draft.text;
    _syntaxError = error;
    return _validResult = error == null;
  }

  /// Whether local typing undo is available.
  bool get canUndoTyping => _undoStack.isNotEmpty;

  /// Whether local typing redo is available.
  bool get canRedoTyping => _redoStack.isNotEmpty;

  /// Retained UTF-16 units in the typing history, as a diagnostic.
  ///
  /// Grows with the changed text of each edit, not with draft size times
  /// step count.
  @internal
  int get typingHistoryRetainedChars {
    var total = 0;
    for (final edit in _undoStack) {
      total += edit.retainedLength;
    }
    for (final edit in _redoStack) {
      total += edit.retainedLength;
    }
    return total;
  }

  /// Records one reversible edit from [before] to [after] and clears redo.
  ///
  /// Callers pass the value *before* replacing the editor text (for example
  /// before Format) together with the value they are about to install, so
  /// undo returns to the pre-command text and redo to the post-command one.
  /// [changedStart]/[changedEnd] optionally give the replaced source range
  /// when it is already known (a mounted-window edit), avoiding a whole-draft
  /// diff; the range is still widened to whole grapheme clusters.
  ///
  /// Widget-to-session plumbing driven by the mounted editor's text
  /// changes.
  @internal
  void recordTypingUndo(
    TextEditingValue before,
    TextEditingValue after, {
    int? changedStart,
    int? changedEnd,
  }) {
    final edit = _TypingEdit.between(
      before,
      after,
      changedStart: changedStart,
      changedEnd: changedEnd,
    );
    _undoStack.add(edit);
    _undoRetainedChars += edit.retainedLength;
    while (_undoStack.length > 200 ||
        (_undoStack.length > 1 &&
            _undoRetainedChars > _kMaxUndoRetainedChars)) {
      _undoRetainedChars -= _undoStack.removeAt(0).retainedLength;
    }
    _redoStack.clear();
  }

  /// Restores the value before the most recent typing edit together with its
  /// replaced range hint in [current], or `null` when unavailable.
  @internal
  ({TextEditingValue value, int changedStart, int changedEnd})?
  undoTypingWithHint(TextEditingValue current) {
    if (_undoStack.isEmpty) return null;
    final edit = _undoStack.last;
    if (!edit.matchesAfter(current)) {
      clearTypingHistory();
      return null;
    }
    _undoStack.removeLast();
    _undoRetainedChars -= edit.retainedLength;
    _redoStack.add(edit);
    final value = edit.undo(current);
    _draft = value;
    notifyListeners();
    return (
      value: value,
      changedStart: edit.start,
      changedEnd: edit.start + edit.inserted.length,
    );
  }

  /// Restores the value before the most recent typing edit. Returns `null`
  /// when nothing can be undone or the buffer no longer matches the recorded
  /// edit (the history is then discarded instead of corrupting the text).
  @internal
  TextEditingValue? undoTypingTo(TextEditingValue current) =>
      undoTypingWithHint(current)?.value;

  /// Restores the value after the most recently undone typing edit together
  /// with its replaced range hint in [current], or `null` when unavailable.
  @internal
  ({TextEditingValue value, int changedStart, int changedEnd})?
  redoTypingWithHint(TextEditingValue current) {
    if (_redoStack.isEmpty) return null;
    final edit = _redoStack.last;
    if (!edit.matchesBefore(current)) {
      clearTypingHistory();
      return null;
    }
    _redoStack.removeLast();
    _undoStack.add(edit);
    _undoRetainedChars += edit.retainedLength;
    while (_undoStack.length > 1 &&
        _undoRetainedChars > _kMaxUndoRetainedChars) {
      _undoRetainedChars -= _undoStack.removeAt(0).retainedLength;
    }
    final value = edit.redo(current);
    _draft = value;
    notifyListeners();
    return (
      value: value,
      changedStart: edit.start,
      changedEnd: edit.start + edit.removed.length,
    );
  }

  /// Restores the value after the most recently undone typing edit. Returns
  /// `null` when nothing can be redone or the buffer no longer matches.
  @internal
  TextEditingValue? redoTypingTo(TextEditingValue current) =>
      redoTypingWithHint(current)?.value;

  /// Drops local typing history (after Apply, Revert, or a new baseline).
  @internal
  void clearTypingHistory() {
    _undoStack.clear();
    _undoRetainedChars = 0;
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
    bool? knownValid,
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
      knownValid: knownValid,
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
    bool? knownValid,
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
    knownValid: knownValid,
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
    bool? knownValid,
  }) {
    _draft = value;
    _viewedDocument = null;
    _baselineDocument = baseline;
    _baselineRevision = baselineRevision;
    _baselineLoadGeneration = baselineLoadGeneration;
    _baselineDocumentOwner = baselineDocumentOwner;
    _isDiverged = diverged;
    _errorMessage = error;
    if (knownValid != null) {
      _validText = value.text;
      _validResult = knownValid;
      _syntaxError = null;
    }
    _collapsedFolds
      ..clear()
      ..addAll(collapsedFolds);
    _scrollOffset = scrollOffset;
  }

  JsonDocument? _viewedDocument;

  /// The document whose read-only view [saveView] last recorded.
  @internal
  JsonDocument? get viewedDocument => _viewedDocument;

  /// Records the folds and scroll offset of a read-only view of [document]
  /// without notifying, so a remounted pane shows the same place.
  @internal
  void saveView(
    JsonDocument document, {
    required Iterable<int> collapsedFolds,
    required double scrollOffset,
  }) {
    if (_draft != null) return;
    final folds = collapsedFolds.toList();
    _viewedDocument = document;
    _collapsedFolds
      ..clear()
      ..addAll(folds);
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
  @internal
  void clearDraft() {
    if (_clearDraftState()) notifyListeners();
  }

  /// Clears the draft without notifying.
  ///
  /// Used by the mounted widget on build-time revalidation, where
  /// notifying would schedule a rebuild during build.
  @internal
  void clearDraftSilently() {
    _clearDraftState();
  }

  bool _clearDraftState() {
    final changed =
        _draft != null ||
        _baselineDocument != null ||
        _baselineRevision != null ||
        _baselineLoadGeneration != null ||
        _baselineDocumentOwner != null ||
        _errorMessage != null ||
        _isDiverged ||
        _collapsedFolds.isNotEmpty ||
        _scrollOffset != 0 ||
        _undoStack.isNotEmpty ||
        _redoStack.isNotEmpty ||
        _searchMatches.isNotEmpty ||
        _currentSearchMatchIndex != -1 ||
        _searchError.isNotEmpty ||
        _lastSearchSource != null;
    _draft = null;
    _baselineDocument = null;
    _baselineRevision = null;
    _baselineLoadGeneration = null;
    _baselineDocumentOwner = null;
    _errorMessage = null;
    _isDiverged = false;
    _collapsedFolds.clear();
    _viewedDocument = null;
    _scrollOffset = 0;
    clearTypingHistory();
    _indexedCaretText = null;
    _caretLineStarts = null;
    _validText = null;
    _validResult = null;
    _syntaxError = null;
    _searchMatches = const [];
    _searchMatchesSnapshot = null;
    _currentSearchMatchIndex = -1;
    _searchError = '';
    _lastSearchSource = null;
    return changed;
  }

  /// Resets the session for a fresh document load.
  ///
  /// A new load is a new document identity even when node ids or paths
  /// repeat, so no draft, baseline, or local history may carry over.
  @internal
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
  void notifyDerivedChanged() {
    if (!_disposed) notifyListeners();
  }

  /// Notifies listeners after mounted-pane lifecycle state (mount state or
  /// external capability changes) changed.
  @internal
  void notifyPaneStateChanged() {
    if (!_disposed) notifyListeners();
  }
}
