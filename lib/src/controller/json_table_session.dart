import 'package:flutter/foundation.dart';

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
  List<JsonTableSearchMatch> get searchMatches =>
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
    final previous = currentSearchMatch;
    final previousIndex = _currentSearchMatchIndex;
    _searchMatches = matches;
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

  /// Node ids of the selected rows (unmodifiable view).
  Set<JsonNodeId> get selectedRowIds =>
      Set<JsonNodeId>.unmodifiable(_selectedRowIds);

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
    notifyListeners();
  }

  /// Adds every id in [ids] to the selection (keeping the anchor) and
  /// notifies listeners.
  void selectRows(Iterable<JsonNodeId> ids) {
    _selectedRowIds.addAll(ids);
    notifyListeners();
  }

  /// Replaces the selection with [ids], anchored at [anchorId], and
  /// notifies listeners.
  void setSelectedRows(Iterable<JsonNodeId> ids, {JsonNodeId? anchorId}) {
    _selectedRowIds
      ..clear()
      ..addAll(ids);
    _selectionAnchorId = anchorId;
    notifyListeners();
  }

  /// Removes [id] from the selection and notifies listeners.
  ///
  /// The range anchor is kept even when [id] is the anchor: deselecting a
  /// row does not move the anchor, so a following Shift-click still
  /// selects from it.
  void deselectRow(JsonNodeId id) {
    if (!_selectedRowIds.remove(id)) return;
    notifyListeners();
  }

  /// Clears the row selection and anchor and notifies listeners.
  void clearRowSelection() {
    if (_selectedRowIds.isEmpty && _selectionAnchorId == null) return;
    _selectedRowIds.clear();
    _selectionAnchorId = null;
    notifyListeners();
  }

  /// Drops selected ids not in [remainingIds] without notifying (used
  /// during build-time revalidation after filter/document changes).
  ///
  /// The anchor survives while its row still exists in [remainingIds],
  /// even when the anchor row itself is not selected (for example after
  /// it was toggled off), so the next Shift-click still ranges from it.
  @internal
  void intersectSelectionSilently(Set<JsonNodeId> remainingIds) {
    _selectedRowIds.removeWhere((id) => !remainingIds.contains(id));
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
    _searchMatches = const [];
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
