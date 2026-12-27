import 'package:flutter/foundation.dart';

import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_search_options.dart';
import 'json_bound_session.dart';
import 'json_document_controller.dart';
import 'json_pane_binding.dart';
import 'json_pane_session.dart';
import 'json_replace_preview.dart';
import 'json_table_columns.dart';

/// Typed identity of a column within the active Table target.
///
/// A column ID is created by [JsonTableSession.columns] for the current target
/// (and its current target identity). Its [segments] preserve the exact
/// `String` key / `int` index types of the column path, so a literal dotted
/// key (`'a.b'`), a nested path (`['a', 'b']`), a numeric string (`'0'`) and
/// an array index (`0`) are distinct. IDs are only valid for the target and
/// load they came from: passing a foreign or stale ID to
/// [JsonTableSession.setSort] or [JsonTableSession.setSearchColumn] returns
/// [JsonTableColumnFailure.invalidColumn] without changing state.
@immutable
final class JsonTableColumnId {
  JsonTableColumnId._(List<Object> segments, this._targetToken)
    : segments = List<Object>.unmodifiable(segments);

  /// Immutable typed path segments from the row object to the leaf column
  /// (`String` keys and `int` array indices).
  final List<Object> segments;

  final Object _targetToken;

  static bool _sameSegments(List<Object> a, List<Object> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is JsonTableColumnId &&
          identical(_targetToken, other._targetToken) &&
          _sameSegments(segments, other.segments));

  @override
  int get hashCode =>
      Object.hash(identityHashCode(_targetToken), Object.hashAll(segments));

  @override
  String toString() => 'JsonTableColumnId($segments)';
}

/// One displayed column of a Table target.
///
/// Obtained synchronously from [JsonTableSession.columns] after the pane is
/// mounted (or immediately on a successful [JsonTableSession.selectTarget]).
@immutable
final class JsonTableColumn {
  /// Creates a column descriptor.
  @internal
  const JsonTableColumn.internal({
    required this.id,
    required this.segments,
    required this.label,
  });

  /// Stable typed identity for sort, search scope, and match reporting.
  final JsonTableColumnId id;

  /// Immutable typed path segments (`String` keys and `int` indices) from
  /// the row object to the leaf.
  final List<Object> segments;

  /// Localized/display label such as `address.city`, `tags[0]`, or a quoted
  /// dotted key.
  final String label;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is JsonTableColumn &&
          id == other.id &&
          label == other.label &&
          JsonTableColumnId._sameSegments(segments, other.segments));

  @override
  int get hashCode => Object.hash(id, label, Object.hashAll(segments));

  @override
  String toString() => 'JsonTableColumn($label, $segments)';
}

/// Why a headless Table target switch did not complete.
enum JsonTableTargetFailure {
  /// No `JsonTable` pane is mounted for this session.
  notMounted,

  /// No node exists at the given typed path.
  notFound,

  /// The path resolves to a value that is not an array of objects.
  notTabular,

  /// `JsonTableOptions.targetPath` fixes the target, so it cannot be changed.
  fixedByOptions,

  /// An open cell edit could not be committed or cancelled (its draft is
  /// invalid), so the target was not changed.
  blockedByEdit,
}

/// Outcome of [JsonTableSession.selectTarget].
@immutable
final class JsonTableTargetResult {
  /// A successful target selection resolving to [targetPath].
  const JsonTableTargetResult.success({required this.targetPath})
    : succeeded = true,
      failure = null,
      message = null;

  /// A failed target selection with its typed [failure] reason.
  const JsonTableTargetResult.failure(this.failure, {this.message})
    : succeeded = false,
      targetPath = null;

  /// Whether the target switch succeeded (or was a no-op on the current
  /// path).
  final bool succeeded;

  /// Why the switch failed, or `null` on success.
  final JsonTableTargetFailure? failure;

  /// Resolved typed path segments (empty for a root target) on success.
  final List<Object>? targetPath;

  /// Optional localized detail, when available.
  final String? message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is JsonTableTargetResult &&
          succeeded == other.succeeded &&
          failure == other.failure &&
          targetPath == other.targetPath &&
          message == other.message);

  @override
  int get hashCode => Object.hash(succeeded, failure, targetPath, message);

  @override
  String toString() =>
      'JsonTableTargetResult(succeeded: $succeeded, failure: $failure, '
      'targetPath: $targetPath)';
}

/// Why a Table column operation did not complete.
enum JsonTableColumnFailure {
  /// The supplied [JsonTableColumnId] does not belong to the active target
  /// (it is foreign, stale after a target change/reload, or hidden).
  invalidColumn,
}

/// Outcome of [JsonTableSession.setSort] and
/// [JsonTableSession.setSearchColumn].
@immutable
final class JsonTableColumnResult {
  /// A successful column update.
  const JsonTableColumnResult.success() : succeeded = true, failure = null;

  /// A failed column update with [failure].
  const JsonTableColumnResult.failure(this.failure) : succeeded = false;

  /// Whether the update succeeded.
  final bool succeeded;

  /// Why the update failed, or `null` on success.
  final JsonTableColumnFailure? failure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is JsonTableColumnResult &&
          succeeded == other.succeeded &&
          failure == other.failure);

  @override
  int get hashCode => Object.hash(succeeded, failure);

  @override
  String toString() =>
      'JsonTableColumnResult(succeeded: $succeeded, failure: $failure)';
}

/// One Table search match: a primitive cell identified by its row node id
/// and its typed column ID.
@immutable
final class JsonTableSearchMatch {
  /// Creates a match.
  const JsonTableSearchMatch({required this.rowId, required this.columnId});

  /// Node id of the array row containing the cell.
  final JsonNodeId rowId;

  /// ID of the matched displayed column.
  final JsonTableColumnId columnId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTableSearchMatch &&
          rowId == other.rowId &&
          columnId == other.columnId;

  @override
  int get hashCode => Object.hash(rowId, columnId);

  @override
  String toString() =>
      'JsonTableSearchMatch(rowId: $rowId, columnId: $columnId)';
}

/// Why a headless Table edit action (see [JsonTableSession.replaceCurrent]
/// and friends) did not run.
enum JsonTableEditFailure {
  /// No `JsonTable` pane is mounted for this session, so the action has
  /// no live target, rows, or permissions to act on.
  notMounted,

  /// The mounted pane is read-only (`JsonTable.readOnly` is `true`).
  readOnly,

  /// The mounted pane's `canEdit` gate denied a target; nothing changed.
  permissionRestricted,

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

  /// No document undo history is available.
  nothingToUndo,

  /// No document redo history is available.
  nothingToRedo,

  /// A cell, permission check, typing conversion, or the document
  /// controller rejected the edit; see [JsonTableEditResult.message] and
  /// [JsonTableEditResult.editResult]. Nothing was changed.
  rejected,
}

/// Outcome of a headless Table edit action
/// ([JsonTableSession.replaceCurrent], [JsonTableSession.replaceAll],
/// [JsonTableSession.duplicateSelected],
/// [JsonTableSession.removeSelected]).
///
/// On success, [failure] is `null` and [count] is the number of text
/// occurrences replaced (find-and-replace) or rows affected
/// (duplicate/remove). On failure, [failure] names the reason, [count]
/// is `0`, and [message] carries the localized detail the mounted pane
/// surfaced in its notice strip when there is one.
@immutable
final class JsonTableEditResult implements JsonPaneResult {
  /// A successful action affecting [count] occurrences/rows.
  const JsonTableEditResult.success({
    this.count = 0,
    this.editResult,
    this.message,
  }) : succeeded = true,
       failure = null;

  /// A failed action with the given [failure] reason.
  const JsonTableEditResult.failure(
    JsonTableEditFailure this.failure, {
    this.count = 0,
    this.message,
    this.editResult,
  }) : succeeded = false;

  /// Whether the action succeeded.
  @override
  final bool succeeded;

  /// Why the action failed, or `null` on success.
  final JsonTableEditFailure? failure;

  /// Number of replaced occurrences or affected rows (`0` on failure).
  @override
  final int count;

  /// Localized detail for [failure], when available.
  final String? message;

  /// The document edit result for applied batches and rejections, or
  /// `null`.
  @override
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
/// The session also carries the headless actions ([encodeSelection],
/// [copyTargetText], [encodeActiveRow], [activeRowId] / [setActiveRow],
/// [replaceCurrent], [replaceAll], [duplicateSelected],
/// [removeSelected], [selectAll], and the status
/// getters [formattedTargetPath] / [rowCount] / [displayedRowCount]) so
/// an app can hide every built-in bar and drive the pane from its own UI
/// with a `ListenableBuilder`; the mounted pane registers the handlers
/// behind the row actions, and the built-in bars call the same methods.
/// Without a mounted pane the encode getters return `null` and the edit
/// actions return a [JsonTableEditFailure.notMounted] failure (see
/// [isMounted]).
final class JsonTableSession extends ChangeNotifier
    implements JsonPaneSession, JsonBoundSession {
  /// Creates a session bound to [document] for life.
  ///
  /// The session adopts [document]'s load generation changes (a fresh load
  /// clears the target, sort, row selection, and derived status) and
  /// detaches when either the session or the document controller is
  /// disposed. Dispose the session before its document controller.
  JsonTableSession({required JsonDocumentController document})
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

  JsonNodeId? _targetId;
  List<Object>? _targetPath;
  JsonTableColumnId? _sortColumnId;
  bool _sortAscending = true;
  int? _targetLoadGeneration;

  /// Identity token of the document controller the target (and, with it,
  /// the sort and row selection derived from it) was chosen against.
  Object? _targetDocumentOwner;

  /// Opaque identity of the current target resolution, embedded in every
  /// published [JsonTableColumnId] so IDs from an earlier target or load are
  /// rejected as stale.
  Object _targetToken = Object();

  List<JsonTableColumn> _columns = const <JsonTableColumn>[];

  String? _mountedDraftText;
  JsonNodeId? _mountedDraftNodeId;
  JsonNodeId? _mountedDraftRowId;
  List<Object>? _mountedDraftSegments;
  bool _mountedDraftExpanded = false;
  bool _mountedDraftDirty = false;
  bool _mountedDraftInitialCaptured = false;
  Object? _mountedDraftInitialValue;
  double _mountedVerticalScrollOffset = 0;
  double _mountedHorizontalScrollOffset = 0;

  /// The active cell draft saved by a mounted pane, or `null`.
  ///
  /// Internal plumbing used to keep a dirty draft across keyed rekeys and
  /// GlobalKey moves; it is not part of the public API.
  @internal
  ({
    String text,
    JsonNodeId? nodeId,
    JsonNodeId? rowId,
    List<Object> segments,
    bool expanded,
    bool dirty,
    bool initialCaptured,
    Object? initialValue,
  })?
  get mountedDraft {
    final text = _mountedDraftText;
    final segments = _mountedDraftSegments;
    if (text == null || segments == null) return null;
    return (
      text: text,
      nodeId: _mountedDraftNodeId,
      rowId: _mountedDraftRowId,
      segments: segments,
      expanded: _mountedDraftExpanded,
      dirty: _mountedDraftDirty,
      initialCaptured: _mountedDraftInitialCaptured,
      initialValue: _mountedDraftInitialValue,
    );
  }

  /// Saves the mounted pane's active cell draft.
  ///
  /// Internal plumbing called on cell open and every draft change so a keyed
  /// replacement can restore it with the original conflict baseline.
  @internal
  void saveMountedDraft({
    required String text,
    required JsonNodeId? nodeId,
    required JsonNodeId? rowId,
    required List<Object> segments,
    required bool expanded,
    required bool dirty,
    required bool initialCaptured,
    required Object? initialValue,
  }) {
    _mountedDraftText = text;
    _mountedDraftNodeId = nodeId;
    _mountedDraftRowId = rowId;
    _mountedDraftSegments = List<Object>.unmodifiable(segments);
    _mountedDraftExpanded = expanded;
    _mountedDraftDirty = dirty;
    _mountedDraftInitialCaptured = initialCaptured;
    _mountedDraftInitialValue = initialValue;
  }

  /// Clears the mounted pane's saved cell draft.
  @internal
  void clearMountedDraft() {
    _mountedDraftText = null;
    _mountedDraftNodeId = null;
    _mountedDraftRowId = null;
    _mountedDraftSegments = null;
    _mountedDraftExpanded = false;
    _mountedDraftDirty = false;
    _mountedDraftInitialCaptured = false;
    _mountedDraftInitialValue = null;
  }

  /// Saved vertical and horizontal table scroll offsets.
  ///
  /// Internal plumbing used to retain the viewport across keyed rekeys and
  /// GlobalKey moves; it is not part of the public API.
  @internal
  ({double vertical, double horizontal}) get mountedScrollOffsets => (
    vertical: _mountedVerticalScrollOffset,
    horizontal: _mountedHorizontalScrollOffset,
  );

  /// Saves the mounted table's scroll offsets.
  ///
  /// Internal plumbing called by the table's scroll listeners.
  @internal
  void saveMountedScrollOffsets({
    required double vertical,
    required double horizontal,
  }) {
    _mountedVerticalScrollOffset = vertical;
    _mountedHorizontalScrollOffset = horizontal;
  }

  /// Node id of the chosen array, when known in the current document.
  JsonNodeId? get targetId => _targetId;

  /// Typed path segments (`String` keys and `int` indices) of the chosen
  /// array from the root (an unmodifiable copy), used to re-resolve the
  /// target after a root replacement, or `null` when no target is chosen.
  List<Object>? get targetPath => _targetPath;

  /// Displayed columns of the active target as an unmodifiable list.
  ///
  /// Published synchronously on a successful [selectTarget] and whenever the
  /// mounted pane derives new columns (edits, target changes, option
  /// changes). Empty when no target is resolved or no pane has mounted.
  List<JsonTableColumn> get columns => _columns;

  /// Column currently sorted by, or `null` for document order.
  JsonTableColumnId? get sortColumnId => _sortColumnId;

  /// Sort direction for [sortColumnId].
  bool get sortAscending => _sortAscending;

  /// Load generation the target was chosen in.
  @internal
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

  /// Current target generation token (mounted widget staging).
  @internal
  Object get targetToken => _targetToken;

  /// Creates a column ID carrying the current target token.
  @internal
  JsonTableColumnId columnIdForSegments(List<Object> segments) =>
      JsonTableColumnId._(segments, _targetToken);

  /// Publishes derived columns without notifying (mounted widget plumbing).
  @internal
  void setColumnsSilently(List<JsonTableColumn> columns) {
    _columns = columns.isEmpty
        ? const <JsonTableColumn>[]
        : List<JsonTableColumn>.unmodifiable(columns);
  }

  String _searchQuery = '';
  JsonSearchOptions _searchOptions = JsonSearchOptions.defaults;
  JsonTableColumnId? _searchColumnId;
  bool _filterToMatches = false;
  bool _searchVisible = false;
  String _searchError = '';
  List<JsonTableSearchMatch> _searchMatches = const [];
  int _currentSearchMatchIndex = -1;

  /// Whether a `JsonTable` pane is currently mounted for this session.
  @override
  bool get isMounted => _activeBinding != null;

  /// Current Table search query (per pane; never shared with tree/code).
  @override
  String get searchQuery => _searchQuery;

  /// Current Table search options.
  @override
  JsonSearchOptions get searchOptions => _searchOptions;

  /// Search scope column ID, or `null` for all displayed columns.
  JsonTableColumnId? get searchColumnId => _searchColumnId;

  /// Whether only rows with a match are displayed.
  bool get filterToMatches => _filterToMatches;

  /// Whether the Find panel is shown for this pane.
  @override
  bool get searchVisible => _searchVisible;

  /// Invalid-pattern message for the current search, or `null`.
  @override
  String? get searchError => _searchError.isEmpty ? null : _searchError;

  /// Current matches in displayed-row-then-column order.
  List<JsonTableSearchMatch> get searchMatches => _searchMatchesSnapshot ??=
      List<JsonTableSearchMatch>.unmodifiable(_searchMatches);

  /// Number of current matches.
  @override
  int get searchMatchCount => _searchMatches.length;

  /// Index of the active match, or `-1` when there is none.
  @override
  int get currentSearchMatchIndex => _currentSearchMatchIndex;

  /// The active match, or `null` when there is none.
  JsonTableSearchMatch? get currentSearchMatch =>
      _currentSearchMatchIndex >= 0 &&
          _currentSearchMatchIndex < _searchMatches.length
      ? _searchMatches[_currentSearchMatchIndex]
      : null;

  /// Counts the steps through the matches and the changed searches, so the
  /// mounted pane scrolls to the match whoever asked for it.
  @internal
  int get searchSteps => _searchSteps;
  int _searchSteps = 0;

  /// Sets the search query (and optionally options) immediately and notifies
  /// listeners on change.
  ///
  /// The mounted pane rederives matches synchronously; the active match
  /// resets to the first match on a query or option change.
  @override
  void search(String query, {JsonSearchOptions? options}) {
    final optionsChanged = options != null && options != _searchOptions;
    if (query == _searchQuery && !optionsChanged) return;
    _searchQuery = query;
    if (optionsChanged) _searchOptions = options;
    _currentSearchMatchIndex = -1;
    _searchSteps++;
    notifyListeners();
  }

  /// Sets the search options, preserving the current query, and notifies
  /// listeners on change.
  @override
  void setSearchOptions(JsonSearchOptions options) {
    if (_searchOptions == options) return;
    _searchOptions = options;
    _currentSearchMatchIndex = -1;
    _searchSteps++;
    notifyListeners();
  }

  /// Sets the search scope column (`null` searches all displayed columns).
  ///
  /// Returns [JsonTableColumnFailure.invalidColumn] without changing state
  /// when [columnId] is not a published column of the active target (for
  /// example an ID from another target, a hidden column, or a previous load).
  JsonTableColumnResult setSearchColumn(JsonTableColumnId? columnId) {
    if (columnId != null && !_columns.any((column) => column.id == columnId)) {
      return const JsonTableColumnResult.failure(
        JsonTableColumnFailure.invalidColumn,
      );
    }
    if (_searchColumnId == columnId) {
      return const JsonTableColumnResult.success();
    }
    _searchColumnId = columnId;
    _currentSearchMatchIndex = -1;
    _searchSteps++;
    notifyListeners();
    return const JsonTableColumnResult.success();
  }

  /// Clears the search query, matches, and active match index while keeping
  /// the current search options and scope.
  @override
  void clearSearch() {
    final changed =
        _searchQuery.isNotEmpty ||
        _searchMatches.isNotEmpty ||
        _currentSearchMatchIndex != -1 ||
        _searchError.isNotEmpty;
    _searchQuery = '';
    _searchMatches = const [];
    _searchMatchesSnapshot = null;
    _currentSearchMatchIndex = -1;
    _searchError = '';
    if (changed) notifyListeners();
  }

  /// Sets whether only matching rows are displayed.
  void setFilterToMatches(bool value) {
    if (_filterToMatches == value) return;
    _filterToMatches = value;
    notifyListeners();
  }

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

  /// Replaces the match list computed by the mounted widget (after a
  /// document, sort, scope, or filter change) without notifying.
  ///
  /// The active match is preserved by (row id, column ID) identity when it
  /// still exists; otherwise the index is clamped.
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

  /// Moves to the next match (wrapping once) and notifies listeners.
  ///
  /// Returns `false` when there is no match; otherwise `true`.
  @override
  bool nextMatch() {
    if (_searchMatches.isEmpty) return false;
    _currentSearchMatchIndex =
        (_currentSearchMatchIndex + 1) % _searchMatches.length;
    _searchSteps++;
    notifyListeners();
    return true;
  }

  /// Moves to the previous match (wrapping once) and notifies listeners.
  ///
  /// Returns `false` when there is no match; otherwise `true`.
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

  /// Node ids of the selected rows as an immutable snapshot.
  ///
  /// The snapshot is cached until the next selection mutation, so repeated
  /// reads (once per displayed row, per header check, per copy target) are
  /// O(1) and share one copy.
  Set<JsonNodeId> get selectedRowIds =>
      _selectedRowIdsSnapshot ??= Set<JsonNodeId>.unmodifiable(_selectedRowIds);

  /// Number of selected rows.
  int get selectionCount => _selectedRowIds.length;

  /// Whether any row is selected.
  bool get hasSelection => _selectedRowIds.isNotEmpty;

  /// Anchor row id for Shift-click ranges, or `null`.
  JsonNodeId? get selectionAnchorId => _selectionAnchorId;

  /// Updates [selectionAnchorId] without notifying listeners (used on plain
  /// row taps so a subsequent Shift-click ranges from the tapped row).
  @internal
  void setSelectionAnchor(JsonNodeId? id) => _selectionAnchorId = id;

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
    final before = _selectedRowIds.length;
    _selectedRowIds.addAll(ids);
    if (_selectedRowIds.length == before) return;
    _touchSelection();
    notifyListeners();
  }

  /// Replaces the selection with [ids], anchored at [anchorId], and
  /// notifies listeners.
  void setSelectedRows(Iterable<JsonNodeId> ids, {JsonNodeId? anchorId}) {
    final next = ids.toSet();
    if (_selectionAnchorId == anchorId &&
        next.length == _selectedRowIds.length &&
        next.containsAll(_selectedRowIds)) {
      return;
    }
    _selectedRowIds
      ..clear()
      ..addAll(next);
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
  void clearSelection() {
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
  // [selectAll] is a no-op.
  // ---------------------------------------------------------------------

  String? Function({String? indent})? _encodeSelectedRowsHandler;
  String? Function({String? indent})? _encodeActiveRowHandler;
  String? Function()? _copyTargetTextHandler;
  bool Function()? _commitEditsHandler;
  JsonTableTargetResult Function(List<Object> path)? _selectTargetHandler;
  JsonTableEditResult Function(String)? _replaceCurrentHandler;
  JsonTableEditResult Function(String)? _replaceAllHandler;
  JsonReplacePreview Function(String)? _previewReplaceHandler;
  JsonTableEditResult Function()? _duplicateSelectedRowsHandler;
  JsonTableEditResult Function()? _removeSelectedRowsHandler;
  void Function()? _selectAllDisplayedRowsHandler;
  JsonTableEditResult Function({required bool redo})? _undoHandler;
  bool Function()? _canUndoHandler;
  bool Function()? _canRedoHandler;

  /// Registers the mounted pane's headless handlers and returns the
  /// idempotent release handle for that binding.
  ///
  /// Internal plumbing: the mounted `JsonTable` widget registers its
  /// row/column operations on bind and releases them on teardown/session
  /// swap. A second active pane registration throws and leaves the first
  /// binding intact.
  @internal
  JsonPaneBinding registerHeadlessHandlers({
    required String? Function({String? indent}) encodeSelection,
    required String? Function({String? indent}) encodeActiveRow,
    required String? Function() copyTargetText,
    required bool Function() commitEdits,
    required JsonTableTargetResult Function(List<Object> path) selectTarget,
    required JsonTableEditResult Function(String) replaceCurrent,
    required JsonTableEditResult Function(String) replaceAll,
    required JsonReplacePreview Function(String) previewReplace,
    required JsonTableEditResult Function() duplicateSelected,
    required JsonTableEditResult Function() removeSelected,
    required void Function() selectAll,
    required JsonTableEditResult Function({required bool redo}) undo,
    required bool Function() canUndo,
    required bool Function() canRedo,
  }) {
    if (_disposed) {
      throw StateError('This JsonTableSession has been disposed.');
    }
    if (_activeBinding != null) {
      throw StateError(
        'This JsonTableSession is already mounted by another JsonTable pane. '
        'Create a separate JsonTableSession for each mounted pane.',
      );
    }
    _encodeSelectedRowsHandler = encodeSelection;
    _encodeActiveRowHandler = encodeActiveRow;
    _copyTargetTextHandler = copyTargetText;
    _commitEditsHandler = commitEdits;
    _selectTargetHandler = selectTarget;
    _replaceCurrentHandler = replaceCurrent;
    _replaceAllHandler = replaceAll;
    _previewReplaceHandler = previewReplace;
    _duplicateSelectedRowsHandler = duplicateSelected;
    _removeSelectedRowsHandler = removeSelected;
    _selectAllDisplayedRowsHandler = selectAll;
    _undoHandler = undo;
    _canUndoHandler = canUndo;
    _canRedoHandler = canRedo;
    late final JsonPaneBinding binding;
    binding = JsonPaneBinding(() {
      if (!identical(_activeBinding, binding)) return;
      _activeBinding = null;
      _encodeSelectedRowsHandler = null;
      _encodeActiveRowHandler = null;
      _copyTargetTextHandler = null;
      _commitEditsHandler = null;
      _selectTargetHandler = null;
      _replaceCurrentHandler = null;
      _replaceAllHandler = null;
      _previewReplaceHandler = null;
      _duplicateSelectedRowsHandler = null;
      _removeSelectedRowsHandler = null;
      _selectAllDisplayedRowsHandler = null;
      _undoHandler = null;
      _canUndoHandler = null;
      _canRedoHandler = null;
    });
    _activeBinding = binding;
    return binding;
  }

  /// Encodes the selected rows (in displayed order) as a JSON array,
  /// or `null` when no displayed row is selected or no pane is mounted.
  ///
  /// Omitted or `null` [indent] produces compact JSON; an empty string
  /// produces multiline zero-indent JSON; spaces indent. The built-in
  /// Copy action uses [copyTargetText] with the pane's configured
  /// `JsonTableOptions.copyIndent`.
  String? encodeSelection({String? indent}) =>
      _encodeSelectedRowsHandler?.call(indent: indent);

  /// Encodes the active row (see [activeRowId]) as JSON, or `null` when no
  /// active row is currently displayed or no pane is mounted. [indent]
  /// follows [encodeSelection]: omitted/null compact, empty string
  /// multiline zero-indent, spaces indent.
  String? encodeActiveRow({String? indent}) =>
      _encodeActiveRowHandler?.call(indent: indent);

  /// The text the built-in toolbar Copy copies: [encodeSelection]
  /// when any displayed rows are selected, else [encodeActiveRow],
  /// else `null` (Copy disabled — never a document-order fallback).
  @override
  String? copyTargetText() => _copyTargetTextHandler?.call();

  /// Replaces the active search match's cell as one atomic edit and
  /// returns the outcome (see [JsonTableEditResult]).
  ///
  /// This is the find bar's Replace action, with the same read-only,
  /// `canEdit`, and value-typing checks: a denied, stale, or invalid
  /// cell changes nothing and surfaces through the result (and the
  /// mounted pane's notice strip).
  @override
  JsonTableEditResult replaceCurrent(String replacement) =>
      _replaceCurrentHandler?.call(replacement) ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// Replaces every search match as one atomic `applyEdits` batch.
  ///
  /// This is the find bar's Replace all action: every cell is checked
  /// against a snapshot first, so any denied/invalid cell rolls the
  /// whole batch back.
  @override
  JsonTableEditResult replaceAll(String replacement) =>
      _replaceAllHandler?.call(replacement) ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// What a find-and-replace of every match would change.
  ///
  /// Unlike [replaceAll], which changes nothing when one cell cannot be
  /// replaced, applying the preview leaves such cells out.
  @override
  JsonReplacePreview previewReplaceAll(String replacement) =>
      _previewReplaceHandler?.call(replacement) ??
      emptyReplacePreview(
        const JsonTableEditResult.failure(JsonTableEditFailure.notMounted),
      );

  /// Duplicates every selected displayed row as one atomic edit (the
  /// selection bar's Duplicate action).
  JsonTableEditResult duplicateSelected() =>
      _duplicateSelectedRowsHandler?.call() ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// Removes every selected displayed row as one atomic edit and
  /// clears the row selection (the selection bar's Remove action).
  JsonTableEditResult removeSelected() =>
      _removeSelectedRowsHandler?.call() ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// Selects every currently displayed (sorted/filtered) row and
  /// notifies listeners.
  ///
  /// A no-op when row selection is disabled in the mounted pane or no
  /// pane is mounted. (The header checkbox's select-all toggle routes
  /// through this method when not every displayed row is selected.)
  void selectAll() => _selectAllDisplayedRowsHandler?.call();

  /// The old name of [selectionCount].
  @Deprecated('Use selectionCount. Will be removed in 1.0.0.')
  int get selectedRowCount => selectionCount;

  /// The old name of [hasSelection].
  @Deprecated('Use hasSelection. Will be removed in 1.0.0.')
  bool get hasRowSelection => hasSelection;

  /// The old name of [clearSelection].
  @Deprecated('Use clearSelection. Will be removed in 1.0.0.')
  void clearRowSelection() => clearSelection();

  /// The old name of [selectAll].
  @Deprecated('Use selectAll. Will be removed in 1.0.0.')
  void selectAllDisplayedRows() => selectAll();

  /// The old name of [encodeSelection].
  @Deprecated('Use encodeSelection. Will be removed in 1.0.0.')
  String? encodeSelectedRows({String? indent}) =>
      encodeSelection(indent: indent);

  /// The old name of [duplicateSelected].
  @Deprecated('Use duplicateSelected. Will be removed in 1.0.0.')
  JsonTableEditResult duplicateSelectedRows() => duplicateSelected();

  /// The old name of [removeSelected].
  @Deprecated('Use removeSelected. Will be removed in 1.0.0.')
  JsonTableEditResult removeSelectedRows() => removeSelected();

  /// Whether document history can be undone through this pane.
  @override
  bool get canUndo => _canUndoHandler?.call() ?? false;

  /// Whether document history can be redone through this pane.
  @override
  bool get canRedo => _canRedoHandler?.call() ?? false;

  /// Commits an open cell; `false` when its value is not accepted.
  @override
  bool commitEdits() => _commitEditsHandler?.call() ?? true;

  /// Undoes the last shared document edit through this pane.
  ///
  /// Fails with `notMounted`, `readOnly`, `permissionRestricted`,
  /// `nothingToUndo`, or `cellEditOpen` without changing the document.
  @override
  JsonTableEditResult undo() =>
      _undoHandler?.call(redo: false) ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

  /// Redoes the last undone shared document edit through this pane.
  @override
  JsonTableEditResult redo() =>
      _undoHandler?.call(redo: true) ??
      const JsonTableEditResult.failure(JsonTableEditFailure.notMounted);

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

  /// Selects the tabular array at the root-relative typed [path] (an empty
  /// path selects the root).
  ///
  /// The mounted pane validates the path and leaves any open cell edit first
  /// (committing a valid draft, refusing an invalid one with
  /// `blockedByEdit`), then resolves the path again against the resulting
  /// document. Selecting the current path is a no-op success. On a successful
  /// switch, old selection, sort, active row, and column search scope clear;
  /// the query is retained and matches rederive. A failed switch preserves the
  /// previous target.
  ///
  /// Returns [JsonTableTargetFailure.notMounted] when no pane is mounted,
  /// `notFound` for a missing path, `notTabular` when the node is not an array
  /// of objects, `fixedByOptions` when `JsonTableOptions.targetPath` fixes the
  /// target, and `blockedByEdit` when an open cell draft cannot be committed
  /// or cancelled.
  JsonTableTargetResult selectTarget(List<Object> path) {
    final handler = _selectTargetHandler;
    if (handler == null) {
      return const JsonTableTargetResult.failure(
        JsonTableTargetFailure.notMounted,
      );
    }
    return handler(path);
  }

  /// Updates the grid sort and notifies listeners on change.
  ///
  /// [columnId] must be one of the published [columns] of the active target,
  /// or `null` to clear the sort and return to document order. Selection is
  /// kept: rows are tracked by node id. A foreign, hidden, or stale ID
  /// returns [JsonTableColumnFailure.invalidColumn] without changing state.
  JsonTableColumnResult setSort(
    JsonTableColumnId? columnId, {
    bool ascending = true,
  }) {
    if (columnId != null && !_columns.any((column) => column.id == columnId)) {
      return const JsonTableColumnResult.failure(
        JsonTableColumnFailure.invalidColumn,
      );
    }
    final nextAscending = columnId == null ? true : ascending;
    if (_sortColumnId == columnId && _sortAscending == nextAscending) {
      return const JsonTableColumnResult.success();
    }
    _sortColumnId = columnId;
    _sortAscending = nextAscending;
    notifyListeners();
    return const JsonTableColumnResult.success();
  }

  final Map<String, double> _columnWidths = {};

  /// Widths of the columns that were resized, by [JsonTableColumn.label].
  ///
  /// The other columns have the width of `JsonTableOptions.columnWidth`.
  /// Widths stay when the target or the document changes, so columns with the
  /// same name keep them. Save them to restore the layout later with
  /// [setColumnWidths].
  Map<String, double> get columnWidths => Map.unmodifiable(_columnWidths);

  /// The width the column called [label] was given, or `null`.
  @internal
  double? columnWidthOf(String label) => _columnWidths[label];

  /// Makes the column called [label] this wide, or gives it the width of the
  /// options again with `null`.
  ///
  /// The width is limited to what a user can drag it to.
  void setColumnWidth(String label, double? width) {
    final next = width == null ? null : _validColumnWidth(width);
    if (_columnWidths[label] == next) return;
    if (next == null) {
      _columnWidths.remove(label);
    } else {
      _columnWidths[label] = next;
    }
    notifyListeners();
  }

  /// Replaces every width in [columnWidths]; an empty map resets them.
  void setColumnWidths(Map<String, double> widths) {
    final next = {
      for (final MapEntry(:key, :value) in widths.entries)
        key: _validColumnWidth(value),
    };
    if (mapEquals(next, _columnWidths)) return;
    _columnWidths
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  static double _validColumnWidth(double width) {
    if (!width.isFinite || width <= 0) {
      throw ArgumentError.value(width, 'width', 'must be finite and positive');
    }
    return width.clamp(kMinJsonTableColumnWidth, kMaxJsonTableColumnWidth);
  }

  /// Applies a resolved target selection from the mounted pane and notifies
  /// listeners. Used by the pane's target picker and [selectTarget].
  @internal
  void applyTargetSelection({
    required JsonNodeId id,
    required List<Object> path,
    required int loadGeneration,
    required Object documentOwner,
  }) {
    setTargetSilently(
      id: id,
      path: path,
      loadGeneration: loadGeneration,
      documentOwner: documentOwner,
    );
    notifyListeners();
  }

  static bool _sameSegments(List<Object>? a, List<Object>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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
    final nextPath = path == null ? null : List<Object>.unmodifiable(path);
    final changed =
        _targetId != id ||
        !_sameSegments(_targetPath, nextPath) ||
        _targetLoadGeneration != loadGeneration ||
        !identical(_targetDocumentOwner, documentOwner);
    _targetId = id;
    _targetPath = nextPath;
    _targetLoadGeneration = loadGeneration;
    _targetDocumentOwner = documentOwner;
    if (changed) {
      _targetToken = Object();
      _columns = const <JsonTableColumn>[];
      _sortColumnId = null;
      _sortAscending = true;
      _searchColumnId = null;
      _selectedRowIds.clear();
      _selectionAnchorId = null;
      _activeRowId = null;
      _touchSelection();
    }
  }

  /// Clears the target and sort without notifying (used during build-time
  /// revalidation by the mounted widget).
  @internal
  void clearTargetSilently() {
    final changed =
        _targetId != null ||
        _targetPath != null ||
        _targetLoadGeneration != null ||
        _targetDocumentOwner != null ||
        _columns.isNotEmpty ||
        _sortColumnId != null ||
        _searchColumnId != null;
    _targetId = null;
    _targetPath = null;
    _targetLoadGeneration = null;
    _targetDocumentOwner = null;
    _activeRowId = null;
    if (changed) {
      _targetToken = Object();
      _columns = const <JsonTableColumn>[];
      _sortColumnId = null;
      _sortAscending = true;
      _searchColumnId = null;
      _selectedRowIds.clear();
      _selectionAnchorId = null;
      _touchSelection();
    }
  }

  /// Resets the session for a fresh document load.
  ///
  /// Clears the target, sort, row selection, and stale search matches.
  /// The search query/options/scope/filter preferences are kept and
  /// recomputed against the new document by the mounted widget.
  @internal
  void resetForNewLoad() {
    if (_resetForNewLoadState()) notifyListeners();
  }

  /// Resets the session for a fresh load without notifying.
  ///
  /// Used by the mounted widget on build-time document swaps, where
  /// notifying would schedule a rebuild during build.
  @internal
  void resetForNewLoadSilently() {
    _resetForNewLoadState();
  }

  bool _resetForNewLoadState() {
    final changed =
        _targetId != null ||
        _targetPath != null ||
        _targetLoadGeneration != null ||
        _targetDocumentOwner != null ||
        _columns.isNotEmpty ||
        _sortColumnId != null ||
        _sortAscending != true ||
        _searchColumnId != null ||
        _selectedRowIds.isNotEmpty ||
        _selectionAnchorId != null ||
        _activeRowId != null ||
        _rowCount != 0 ||
        _displayedRowCount != 0 ||
        _formattedTargetPath != null ||
        _searchMatches.isNotEmpty ||
        _currentSearchMatchIndex != -1 ||
        _searchError.isNotEmpty ||
        _mountedDraftText != null ||
        _mountedVerticalScrollOffset != 0 ||
        _mountedHorizontalScrollOffset != 0;
    clearTargetSilently();
    clearMountedDraft();
    _targetToken = Object();
    _sortColumnId = null;
    _sortAscending = true;
    _searchColumnId = null;
    _selectedRowIds.clear();
    _selectionAnchorId = null;
    _activeRowId = null;
    _touchSelection();
    _rowCount = 0;
    _displayedRowCount = 0;
    _formattedTargetPath = null;
    _mountedVerticalScrollOffset = 0;
    _mountedHorizontalScrollOffset = 0;
    _searchMatches = const [];
    _searchMatchesSnapshot = null;
    _currentSearchMatchIndex = -1;
    _searchError = '';
    return changed;
  }

  /// Notifies listeners after the mounted widget silently synchronized
  /// derived state (target, matches, selection intersection).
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
