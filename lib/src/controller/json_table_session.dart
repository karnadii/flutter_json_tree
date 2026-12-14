import 'package:flutter/foundation.dart';

import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_search_options.dart';

/// One Table search match: a primitive cell identified by its row node id
/// and its column identity (the JSON-encoded typed path segments).
@immutable
class JsonTableSearchMatch {
  /// Creates a match.
  const JsonTableSearchMatch({
    required this.rowId,
    required this.columnIdentity,
  });

  /// Node id of the array row containing the cell.
  final JsonNodeId rowId;

  /// Identity of the matched column.
  final String columnIdentity;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTableSearchMatch &&
          rowId == other.rowId &&
          columnIdentity == other.columnIdentity;

  @override
  int get hashCode => Object.hash(rowId, columnIdentity);
}

/// Why a headless Table edit action (see [JsonTableSession.replaceCurrent]
/// and friends) did not run.
enum JsonTableEditFailure {
  /// No `JsonTable` pane is mounted for this session, so the action has
  /// no live target, rows, or permissions to act on.
  notMounted,

  /// The mounted pane is read-only (`JsonTable.readOnly` is `true`).
  readOnly,

  /// No array target is currently resolved.
  noTarget,

  /// No rows are selected (in displayed order).
  noSelection,

  /// No active row is currently displayed.
  noActiveRow,

  /// There is no current search match (or no matches at all).
  noSearchMatch,

  /// An open cell edit could not be left (its draft is invalid), so the
  /// action was refused.
  cellEditOpen,

  /// A cell, permission check, typing conversion, or the document
  /// controller rejected the edit; see [JsonTableEditResult.message] and
  /// [JsonTableEditResult.editResult]. Nothing was changed.
  rejected,
}

/// Outcome of a headless Table edit action
/// ([JsonTableSession.replaceCurrent], [JsonTableSession.replaceAll],
/// [JsonTableSession.duplicateSelectedRows],
/// [JsonTableSession.removeSelectedRows]).
///
/// On success, [failure] is `null` and [count] is the number of text
/// occurrences replaced (find-and-replace) or rows affected
/// (duplicate/remove). On failure, [failure] names the reason, [count]
/// is `0`, and [message] carries the localized detail the mounted pane
/// surfaced in its notice strip when there is one.
@immutable
class JsonTableEditResult {
  /// A successful action affecting [count] occurrences/rows.
  const JsonTableEditResult.success({
    this.count = 0,
    this.editResult,
    this.message,
  }) : succeeded = true,
       failure = null;

  /// A failed action with the given [failure] reason.
  const JsonTableEditResult.failure(
    this.failure, {
    this.count = 0,
    this.message,
    this.editResult,
  }) : succeeded = false;

  /// Whether the action succeeded.
  final bool succeeded;

  /// Why the action failed, or `null` on success.
  final JsonTableEditFailure? failure;

  /// Number of replaced occurrences or affected rows (`0` on failure).
  final int count;

  /// Localized detail for [failure], when available.
  final String? message;

  /// The document edit result for applied batches and rejections, or
  /// `null`.
  final JsonEditResult? editResult;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTableEditResult &&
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
      'JsonTableEditResult(succeeded: $succeeded, failure: $failure, '
      'count: $count, message: $message, editResult: $editResult)';
}

/// Holds the view state of one `JsonTable` pane across unmounts and mode
/// switches: the chosen array target, grid sort, search state, row
/// selection, and load identity.
///
/// The target is stored both as a node id (for incremental edits, where ids
/// survive) and as typed path segments (for root replacements such as Code
/// Apply, where a typed key/index path is the only stable anchor). The
/// mounted widget revalidates both against the current document and clears
/// the target when it no longer resolves to an array of objects.
///
/// Row selection is tracked by node id, never by visual index, so it
/// survives sorting and editing; it is intersected with the remaining rows
/// when filtering changes and cleared when the target array changes or on
/// a fresh load.
///
/// Create sessions once outside `build` and dispose them when the pane goes
/// away. Standalone `JsonTable` widgets create and dispose an internal
/// session when none is supplied; `JsonEditorController` keeps one lazy
/// session for its table mode.
///
/// The session also carries the headless actions ([encodeSelectedRows],
/// [copyTargetText], [encodeActiveRow], [activeRowId] / [setActiveRow],
/// [replaceCurrent], [replaceAll], [duplicateSelectedRows],
/// [removeSelectedRows], [selectAllDisplayedRows], and the status
/// getters [formattedTargetPath] / [rowCount] / [displayedRowCount]) so
/// an app can hide every built-in bar and drive the pane from its own UI
/// with a `ListenableBuilder`; the mounted pane registers the handlers
/// behind the row actions, and the built-in bars call the same methods.
/// Without a mounted pane the encode getters return `null` and the edit
/// actions return a [JsonTableEditFailure.notMounted] failure (see
/// [hasMountedTable]).
class JsonTableSession extends ChangeNotifier {
  JsonNodeId? _targetId;
  List<Object>? _targetPath;
  String? _sortIdentity;
  bool _sortAscending = true;
  int? _targetLoadGeneration;

  /// Identity token of the document controller the target (and, with it,
  /// the sort and row selection derived from it) was chosen against.
  Object? _targetDocumentOwner;

  /// Node id of the chosen array, when known in the current document.
  JsonNodeId? get targetId => _targetId;

  /// Typed path segments (`String` keys and `int` indices) of the chosen
  /// array from the root (an unmodifiable copy), used to re-resolve the
  /// target after a root replacement, or `null` when no target is chosen.
  List<Object>? get targetPath =>
      _targetPath == null ? null : List<Object>.unmodifiable(_targetPath!);

  /// Identity of the sort column, or `null` for document order.
  String? get sortIdentity => _sortIdentity;

  /// Sort direction for [sortIdentity].
  bool get sortAscending => _sortAscending;

  /// Load generation the target was chosen in.
  int? get targetLoadGeneration => _targetLoadGeneration;

  /// Identity of the document controller the target, sort, and row
  /// selection were computed against, or `null` when no target is bound.
  ///
  /// Load generations alone cannot identify a document: two independent
  /// controllers loaded once each share generation 1. The mounted pane
  /// therefore restores target/selection/sort state only when this owner
  /// is identical to its own document controller; otherwise it resets
  /// the session first.
  ///
  /// Internal plumbing shared with the mounted widget; not part of the
  /// public API.
  @internal
  Object? get targetDocumentOwner => _targetDocumentOwner;

  String _searchQuery = '';
  JsonSearchOptions _searchOptions = JsonSearchOptions.defaults;
  String? _searchColumnIdentity;
  bool _filterMatchingRows = false;
  bool _searchVisible = false;
  String _searchError = '';
  List<JsonTableSearchMatch> _searchMatches = const [];
  int _currentSearchMatchIndex = -1;

  final Set<JsonNodeId> _selectedRowIds = <JsonNodeId>{};
  JsonNodeId? _selectionAnchorId;

  /// Immutable snapshot of [_selectedRowIds], rebuilt at most once per
  /// selection mutation.
  ///
  /// Every read used to copy the whole set, so a pane checking membership
  /// for each displayed row cost O(rows × selected). A snapshot keeps
  /// membership O(1), and because it is a copy, snapshots handed out before
  /// a mutation stay immutable and unchanged (the derivation compares a
  /// before/after pair).
  Set<JsonNodeId>? _selectedRowIdsSnapshot;

  /// Immutable snapshot of [_searchMatches], rebuilt at most once per
  /// replacement.
  List<JsonTableSearchMatch>? _searchMatchesSnapshot;

  /// Invalidates the cached selection snapshot after a mutation.
  void _touchSelection() => _selectedRowIdsSnapshot = null;

  /// The active (most recently edited/focused) row, as last reported by
  /// the mounted pane or [setActiveRow]. The toolbar Copy targets it
  /// when no rows are selected and it is currently displayed.
  JsonNodeId? _activeRowId;

  // Last status snapshot synchronized silently by the mounted pane
  // during derivation (no notification during build); external
  // listeners hear about changes via the post-frame derived
  // notification. `0`/`null` until a pane has derived state.
  int _rowCount = 0;
  int _displayedRowCount = 0;
  String? _formattedTargetPath;

  /// Current Table search query (per pane; never shared with tree/code).
  String get searchQuery => _searchQuery;

  /// Current Table search options.
  JsonSearchOptions get searchOptions => _searchOptions;

  /// Chosen search scope column identity, or `null` for all displayed
  /// columns.
  String? get searchColumnIdentity => _searchColumnIdentity;

  /// Whether only rows with a match are displayed.
  bool get filterMatchingRows => _filterMatchingRows;

  /// Whether the Find panel is shown for this pane.
  bool get searchVisible => _searchVisible;

  /// Invalid-pattern message for the current search, or `null`.
  String? get searchError => _searchError.isEmpty ? null : _searchError;

  /// Current matches in displayed-row-then-column order.
  List<JsonTableSearchMatch> get searchMatches => _searchMatchesSnapshot ??=
      List<JsonTableSearchMatch>.unmodifiable(_searchMatches);

  /// Number of current matches.
  int get searchMatchCount => _searchMatches.length;

  /// Index of the active match, or `-1` when there is none.
  int get currentSearchMatchIndex => _currentSearchMatchIndex;

  /// The active match, or `null` when there is none.
  JsonTableSearchMatch? get currentSearchMatch =>
      _currentSearchMatchIndex >= 0 &&
          _currentSearchMatchIndex < _searchMatches.length
      ? _searchMatches[_currentSearchMatchIndex]
      : null;

  /// Sets the search query and notifies listeners.
  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  /// Sets the search options and notifies listeners.
  void setSearchOptions(JsonSearchOptions options) {
    if (_searchOptions == options) return;
    _searchOptions = options;
    notifyListeners();
  }

  /// Sets the search scope column (`null` for all displayed columns).
  void setSearchColumn(String? identity) {
    if (_searchColumnIdentity == identity) return;
    _searchColumnIdentity = identity;
    notifyListeners();
  }

  /// Sets whether only matching rows are displayed.
  void setFilterMatchingRows(bool value) {
    if (_filterMatchingRows == value) return;
    _filterMatchingRows = value;
    notifyListeners();
  }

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

  /// Replaces the match list computed by the mounted widget (after a
  /// document, sort, scope, or filter change) without notifying.
  ///
  /// The active match is preserved by (row id, column identity) identity
  /// when it still exists; otherwise the index is clamped.
  @internal
  void updateSearchMatchesSilently(
    List<JsonTableSearchMatch> matches,
    String? error,
  ) {
    if (identical(matches, _searchMatches) && _searchError == (error ?? '')) {
      return;
    }
    final previous = currentSearchMatch;
    final previousIndex = _currentSearchMatchIndex;
    if (!identical(matches, _searchMatches)) {
      _searchMatches = matches;
      _searchMatchesSnapshot = null;
    }
    _searchError = error ?? '';
    if (matches.isEmpty) {
      _currentSearchMatchIndex = -1;
      return;
    }
    if (previous == null) {
      _currentSearchMatchIndex = 0;
      return;
    }
    final found = matches.indexOf(previous);
    _currentSearchMatchIndex = found >= 0
        ? found
        : previousIndex.clamp(0, matches.length - 1);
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

  /// Node ids of the selected rows as an immutable snapshot.
  ///
  /// The snapshot is cached until the next selection mutation, so repeated
  /// reads (once per displayed row, per header check, per copy target) are
  /// O(1) and share one copy.
  Set<JsonNodeId> get selectedRowIds =>
      _selectedRowIdsSnapshot ??= Set<JsonNodeId>.unmodifiable(_selectedRowIds);

  /// Number of selected rows.
  int get selectedRowCount => _selectedRowIds.length;

  /// Whether any row is selected.
  bool get hasRowSelection => _selectedRowIds.isNotEmpty;

  /// Anchor row id for Shift-click ranges, or `null`.
  JsonNodeId? get selectionAnchorId => _selectionAnchorId;

  /// Toggles [id] in the selection, makes it the range anchor, and
  /// notifies listeners.
  void toggleRowSelection(JsonNodeId id) {
    if (!_selectedRowIds.remove(id)) {
      _selectedRowIds.add(id);
    }
    _selectionAnchorId = id;
    _touchSelection();
    notifyListeners();
  }

  /// Adds every id in [ids] to the selection (keeping the anchor) and
  /// notifies listeners.
  void selectRows(Iterable<JsonNodeId> ids) {
    _selectedRowIds.addAll(ids);
    _touchSelection();
    notifyListeners();
  }

  /// Replaces the selection with [ids], anchored at [anchorId], and
  /// notifies listeners.
  void setSelectedRows(Iterable<JsonNodeId> ids, {JsonNodeId? anchorId}) {
    _selectedRowIds
      ..clear()
      ..addAll(ids);
    _selectionAnchorId = anchorId;
    _touchSelection();
    notifyListeners();
  }

  /// Removes [id] from the selection and notifies listeners.
  ///
  /// The range anchor is kept even when [id] is the anchor: deselecting a
  /// row does not move the anchor, so a following Shift-click still
  /// selects from it.
  void deselectRow(JsonNodeId id) {
    if (!_selectedRowIds.remove(id)) return;
    _touchSelection();
    notifyListeners();
  }

  /// Clears the row selection and anchor and notifies listeners.
  void clearRowSelection() {
    if (_selectedRowIds.isEmpty && _selectionAnchorId == null) return;
    _selectedRowIds.clear();
    _selectionAnchorId = null;
    _touchSelection();
    notifyListeners();
  }

  /// Node id of the active row, or `null` when no row is active.
  ///
  /// The active row is the copy fallback when nothing is selected: the
  /// built-in toolbar Copy targets it only while it is currently
  /// displayed. See [setActiveRow] and [encodeActiveRow].
  JsonNodeId? get activeRowId => _activeRowId;

  /// Makes [id] the active row (or clears it with `null`) and notifies
  /// listeners on change.
  ///
  /// Internal build-time revalidation uses [setActiveRowSilently]
  /// instead, so no notification fires during build.
  void setActiveRow(JsonNodeId? id) {
    if (_activeRowId == id) return;
    _activeRowId = id;
    notifyListeners();
  }

  /// Sets the active row without notifying (widget plumbing used during
  /// build-time revalidation by the mounted widget).
  @internal
  void setActiveRowSilently(JsonNodeId? id) => _activeRowId = id;

  /// Total rows in the current array target (before search filtering),
  /// as last derived by the mounted pane; `0` until a pane derives.
  int get rowCount => _rowCount;

  /// Rows currently displayed (sorted and search-filtered), as last
  /// derived by the mounted pane; `0` until a pane derives.
  int get displayedRowCount => _displayedRowCount;

  /// Formatted path of the current array target (for example
  /// `$.items`), as last derived by the mounted pane, or `null` when no
  /// target is resolved.
  ///
  /// This is the status-bar rendering of [targetPath], whose typed
  /// segments address the same array for re-resolution after a root
  /// replacement.
  String? get formattedTargetPath => _formattedTargetPath;

  /// Synchronizes the status snapshot without notifying (widget
  /// plumbing used during build-time derivation by the mounted widget).
  @internal
  void setStatusSilently({
    required String? formattedTargetPath,
    required int rowCount,
    required int displayedRowCount,
  }) {
    _formattedTargetPath = formattedTargetPath;
    _rowCount = rowCount;
    _displayedRowCount = displayedRowCount;
  }

  // ---------------------------------------------------------------------
  // Headless actions
  //
  // The mounted `JsonTable` pane registers handlers for the operations
  // below (they need the live derivation: target, displayed rows,
  // columns, `canEdit` gates, and cell-edit state). The built-in
  // toolbar, selection bar, and find bar all call these same public
  // methods. When no pane is mounted for this session the encode
  // getters return `null`, the edit actions return a
  // [JsonTableEditFailure.notMounted] failure, and
  // [selectAllDisplayedRows] is a no-op.
  // ---------------------------------------------------------------------

  String? Function({String? indent})? _encodeSelectedRowsHandler;
  String? Function({String? indent})? _encodeActiveRowHandler;
  String? Function()? _copyTargetTextHandler;
  JsonTableEditResult Function(String)? _replaceCurrentHandler;
  JsonTableEditResult Function(String)? _replaceAllHandler;
  JsonTableEditResult Function()? _duplicateSelectedRowsHandler;
  JsonTableEditResult Function()? _removeSelectedRowsHandler;
  void Function()? _selectAllDisplayedRowsHandler;

  /// Registers the mounted pane's headless handlers.
  ///
  /// Internal plumbing: the mounted `JsonTable` widget registers its
  /// row/column operations on mount (and on session swap) and
  /// unregisters them on dispose.
  @internal
  void registerHeadlessHandlers({
    required String? Function({String? indent}) encodeSelectedRows,
    required String? Function({String? indent}) encodeActiveRow,
    required String? Function() copyTargetText,
    required JsonTableEditResult Function(String) replaceCurrent,
    required JsonTableEditResult Function(String) replaceAll,
    required JsonTableEditResult Function() duplicateSelectedRows,
    required JsonTableEditResult Function() removeSelectedRows,
    required void Function() selectAllDisplayedRows,
  }) {
    _encodeSelectedRowsHandler = encodeSelectedRows;
    _encodeActiveRowHandler = encodeActiveRow;
    _copyTargetTextHandler = copyTargetText;
    _replaceCurrentHandler = replaceCurrent;
    _replaceAllHandler = replaceAll;
    _duplicateSelectedRowsHandler = duplicateSelectedRows;
    _removeSelectedRowsHandler = removeSelectedRows;
    _selectAllDisplayedRowsHandler = selectAllDisplayedRows;
  }

  /// Clears the mounted pane's headless handlers (on unmount/swap).
  ///
  /// Internal plumbing shared with the mounted `JsonTable` widget.
  @internal
  void unregisterHeadlessHandlers() {
    _encodeSelectedRowsHandler = null;
    _encodeActiveRowHandler = null;
    _copyTargetTextHandler = null;
    _replaceCurrentHandler = null;
    _replaceAllHandler = null;
    _duplicateSelectedRowsHandler = null;
    _removeSelectedRowsHandler = null;
    _selectAllDisplayedRowsHandler = null;
  }

  /// Whether a `JsonTable` pane is currently mounted for this session.
  bool get hasMountedTable => _encodeSelectedRowsHandler != null;

  /// Encodes the selected rows (in displayed order) as a JSON array,
  /// or `null` when no displayed row is selected or no pane is mounted.
  ///
  /// [indent] pretty-prints when given (an empty string forces compact
  /// output); when omitted, the mounted pane's
  /// `JsonTableOptions.copyIndent` applies, exactly like the built-in
  /// Copy actions.
  String? encodeSelectedRows({String? indent}) =>
      _encodeSelectedRowsHandler?.call(indent: indent);

  /// Encodes the active row (see [activeRowId]) as a single JSON
  /// object, or `null` when no active row is currently displayed or no
  /// pane is mounted. [indent] follows [encodeSelectedRows].
  String? encodeActiveRow({String? indent}) =>
      _encodeActiveRowHandler?.call(indent: indent);

  /// The text the built-in toolbar Copy copies: [encodeSelectedRows]
  /// when any displayed rows are selected, else [encodeActiveRow],
  /// else `null` (Copy disabled — never a document-order fallback).
  String? copyTargetText() => _copyTargetTextHandler?.call();

  /// Replaces the active search match's cell as one atomic edit and
  /// returns the outcome (see [JsonTableEditResult]).
  ///
  /// This is the find bar's Replace action, with the same read-only,
  /// `canEdit`, and value-typing checks: a denied, stale, or invalid
  /// cell changes nothing and surfaces through the result (and the
  /// mounted pane's notice strip).
  JsonTableEditResult replaceCurrent(String replacement) =>
      _replaceCurrentHandler?.call(replacement) ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// Replaces every search match as one atomic `applyEdits` batch.
  ///
  /// This is the find bar's Replace all action: every cell is checked
  /// against a snapshot first, so any denied/invalid cell rolls the
  /// whole batch back.
  JsonTableEditResult replaceAll(String replacement) =>
      _replaceAllHandler?.call(replacement) ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// Duplicates every selected displayed row as one atomic edit (the
  /// selection bar's Duplicate action).
  JsonTableEditResult duplicateSelectedRows() =>
      _duplicateSelectedRowsHandler?.call() ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// Removes every selected displayed row as one atomic edit and
  /// clears the row selection (the selection bar's Remove action).
  JsonTableEditResult removeSelectedRows() =>
      _removeSelectedRowsHandler?.call() ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// Selects every currently displayed (sorted/filtered) row and
  /// notifies listeners.
  ///
  /// A no-op when row selection is disabled in the mounted pane or no
  /// pane is mounted. (The header checkbox's select-all toggle routes
  /// through this method when not every displayed row is selected.)
  void selectAllDisplayedRows() => _selectAllDisplayedRowsHandler?.call();

  /// Drops selected ids not in [remainingIds] without notifying (used
  /// during build-time revalidation after filter/document changes).
  ///
  /// The anchor survives while its row still exists in [remainingIds],
  /// even when the anchor row itself is not selected (for example after
  /// it was toggled off), so the next Shift-click still ranges from it.
  @internal
  void intersectSelectionSilently(Set<JsonNodeId> remainingIds) {
    final count = _selectedRowIds.length;
    _selectedRowIds.removeWhere((id) => !remainingIds.contains(id));
    if (_selectedRowIds.length != count) _touchSelection();
    final anchor = _selectionAnchorId;
    if (anchor != null && !remainingIds.contains(anchor)) {
      _selectionAnchorId = null;
    }
  }

  /// Clears the row selection without notifying (used during build-time
  /// revalidation when the target array changes).
  @internal
  void clearRowSelectionSilently() {
    _selectedRowIds.clear();
    _selectionAnchorId = null;
    _touchSelection();
  }

  /// Chooses a new array target and notifies listeners.
  ///
  /// Also clears the row selection: selected rows belong to the previous
  /// array and must never carry across a target switch.
  void selectTarget({
    required JsonNodeId? id,
    required List<Object>? path,
    required int loadGeneration,
    Object? documentOwner,
  }) {
    _targetId = id;
    _targetPath = path == null ? null : List<Object>.unmodifiable(path);
    _targetLoadGeneration = loadGeneration;
    _targetDocumentOwner = documentOwner;
    _selectedRowIds.clear();
    _selectionAnchorId = null;
    _activeRowId = null;
    _touchSelection();
    notifyListeners();
  }

  /// Updates the grid sort and notifies listeners.
  ///
  /// Selection is kept: rows are tracked by node id.
  void setSort({required String? identity, required bool ascending}) {
    _sortIdentity = identity;
    _sortAscending = ascending;
    notifyListeners();
  }

  /// Sets the target without notifying (widget plumbing used during
  /// build-time revalidation by the mounted widget).
  @internal
  void setTargetSilently({
    required JsonNodeId? id,
    required List<Object>? path,
    required int loadGeneration,
    Object? documentOwner,
  }) {
    _targetId = id;
    _targetPath = path == null ? null : List<Object>.unmodifiable(path);
    _targetLoadGeneration = loadGeneration;
    _targetDocumentOwner = documentOwner;
  }

  /// Clears the target and sort without notifying (used during build-time
  /// revalidation by the mounted widget).
  @internal
  void clearTargetSilently() {
    _targetId = null;
    _targetPath = null;
    _targetLoadGeneration = null;
    _targetDocumentOwner = null;
    _activeRowId = null;
  }

  /// Resets the session for a fresh document load.
  ///
  /// Clears the target, sort, row selection, and stale search matches.
  /// The search query/options/scope/filter preferences are kept and
  /// recomputed against the new document by the mounted widget.
  void resetForNewLoad() {
    resetForNewLoadSilently();
    notifyListeners();
  }

  /// Resets the session for a fresh load without notifying.
  ///
  /// Used by the mounted widget on build-time document swaps, where
  /// notifying would schedule a rebuild during build.
  @internal
  void resetForNewLoadSilently() {
    clearTargetSilently();
    _sortIdentity = null;
    _sortAscending = true;
    _selectedRowIds.clear();
    _selectionAnchorId = null;
    _activeRowId = null;
    _touchSelection();
    _rowCount = 0;
    _displayedRowCount = 0;
    _formattedTargetPath = null;
    _searchMatches = const [];
    _searchMatchesSnapshot = null;
    _currentSearchMatchIndex = -1;
    _searchError = '';
  }

  /// Notifies listeners after the mounted widget silently synchronized
  /// derived state (target, matches, selection intersection).
  ///
  /// The widget schedules this after the frame so external session
  /// listeners observe recomputed state without any notification firing
  /// during build.
  @internal
  void notifyDerivedChanged() => notifyListeners();
}
