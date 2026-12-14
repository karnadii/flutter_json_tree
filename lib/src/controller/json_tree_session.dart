import 'package:flutter/foundation.dart';

import '../core/json_document.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_schema.dart' show JsonSchemaDiagnostic;
import '../core/json_tree_format.dart';
import '../core/json_tree_replace.dart';
import '../core/json_search_options.dart';
import '../l10n/json_tree_strings.dart';
import 'json_document_controller.dart';
import 'json_tree_engine.dart';

/// Holds the mutable view state of one `JsonTree` pane: expansion, chunked
/// range rows, hierarchical selection, tree search and find-and-replace,
/// reveal requests, diagnostics navigation, and the inline editing target.
///
/// A session is bound to a [JsonDocumentController], which owns the document
/// and the single undo history through its shared core. The session reads
/// the document directly from the core (no separate copy) and updates its
/// view state on every core change (preserving expansion, selection, and
/// search by stable node id), resetting only on a fresh load. Share one
/// document across several panes by binding a distinct session to each
/// pane: focus, search, expansion, and scroll state then stay independent
/// while edits and undo remain shared.
///
/// Create sessions once outside `build` and dispose them (before their
/// document controller) when the pane goes away. Standalone `JsonTree`
/// widgets create and dispose an internal session when none is supplied.
///
/// Document data and editing operations live on the bound
/// [JsonDocumentController]; this session only exposes [document] as a
/// convenience view of the bound document.
///
/// Every built-in bar action is also a public method or getter here
/// (expansion, selection, search/replace, filter toggle, focused-node
/// status, and the permission-gated bulk edits in the mounted pane), so
/// an app can hide all built-in chrome and drive the pane from its own
/// UI with a `ListenableBuilder`; the built-in bars call the same
/// methods. Focus- and gate-dependent actions delegate to handlers the
/// mounted pane registers (see [hasMountedTree]).
class JsonTreeSession extends ChangeNotifier {
  /// Creates a session bound to [document].
  ///
  /// The session layers its (initially empty) view state over the document
  /// controller's shared core document; there is no separate document copy
  /// to synchronize. [format] controls tree labels and search text for this
  /// pane only; [chunkSize] enables synthetic chunk rows for very large
  /// collections.
  JsonTreeSession({
    required JsonDocumentController document,
    JsonEditorStrings? strings,
    JsonTreeFormat format = JsonTreeFormat.defaults,
    int? chunkSize,
  }) : _documentController = document,
       _engine = JsonTreeEngine(
         core: document.core,
         strings: strings,
         format: format,
         chunkSize: chunkSize,
       ) {
    _engine.addListener(_forwardNotification);
    document.attachSession(this);
  }

  final JsonDocumentController _documentController;
  final JsonTreeEngine _engine;
  bool _disposed = false;

  /// The document controller this session is bound to.
  JsonDocumentController get documentController => _documentController;

  /// The internal tree engine backing this session.
  ///
  /// Internal plumbing for widgets in this package; not part of the public
  /// API.
  @internal
  JsonTreeEngine get engine => _engine;

  void _forwardNotification() {
    if (!_disposed) notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Headless pane state
  //
  // Focus, find-bar visibility, and the permission-gated selection bulk
  // edits (duplicate/remove) live in the mounted `JsonTree` widget (they
  // depend on its read-only mode and `canEdit` gates). The widget
  // registers handlers for them on bind and unregisters on teardown, so
  // the public getters/actions below — the same ones the built-in
  // toolbar, find bar, selection bar, and status bar use — work from an
  // app's own chrome with no `BuildContext`. Without a mounted pane,
  // [focusedNode] is `null`, [searchVisible] falls back to the last
  // value set through [setSearchVisible], and the bulk edits are no-ops.
  // ---------------------------------------------------------------------

  JsonNode? Function()? _focusedNodeHandler;
  bool Function()? _searchVisibleHandler;
  void Function(bool)? _setSearchVisibleHandler;
  void Function()? _duplicateSelectedHandler;
  void Function()? _removeSelectedHandler;
  String? Function({String? indent})? _copyTargetTextHandler;
  bool _searchVisibleFallback = false;

  /// Registers the mounted pane's headless handlers.
  ///
  /// Internal plumbing: the mounted `JsonTree` widget registers on bind
  /// and unregisters on teardown/session swap.
  @internal
  void registerHeadlessHandlers({
    required JsonNode? Function() focusedNode,
    required bool Function() searchVisible,
    required void Function(bool) setSearchVisible,
    required void Function() duplicateSelected,
    required void Function() removeSelected,
    required String? Function({String? indent}) copyTargetText,
  }) {
    _focusedNodeHandler = focusedNode;
    _searchVisibleHandler = searchVisible;
    _setSearchVisibleHandler = setSearchVisible;
    _duplicateSelectedHandler = duplicateSelected;
    _removeSelectedHandler = removeSelected;
    _copyTargetTextHandler = copyTargetText;
  }

  /// Clears the mounted pane's headless handlers (on teardown/swap).
  ///
  /// Internal plumbing shared with the mounted `JsonTree` widget.
  @internal
  void unregisterHeadlessHandlers() {
    _focusedNodeHandler = null;
    _searchVisibleHandler = null;
    _setSearchVisibleHandler = null;
    _duplicateSelectedHandler = null;
    _removeSelectedHandler = null;
    _copyTargetTextHandler = null;
  }

  /// Whether a `JsonTree` pane is currently mounted for this session.
  bool get hasMountedTree => _focusedNodeHandler != null;

  /// Node currently focused in the tree (the status-bar breadcrumb
  /// node), or `null` when no row is focused or no pane is mounted.
  JsonNode? get focusedNode => _focusedNodeHandler?.call();

  /// JSONPath of [focusedNode], or the document root's path when no row
  /// is focused (matching the built-in footer's root fallback), or
  /// `null` for an empty document.
  String? get focusedPath => focusedNode?.path ?? document.root?.path;

  /// Whether the built-in find bar is currently shown for this pane.
  ///
  /// Shortcut handling still works when the bar is hidden; this tracks
  /// the mounted pane's visibility, falling back to the last
  /// [setSearchVisible] value while unmounted.
  bool get searchVisible =>
      _searchVisibleHandler?.call() ?? _searchVisibleFallback;

  /// Shows or hides the find bar for this pane.
  ///
  /// Delegates to the mounted pane (which also clears the search when
  /// hiding); while unmounted, only the [searchVisible] fallback state
  /// is recorded.
  void setSearchVisible(bool visible) {
    final handler = _setSearchVisibleHandler;
    if (handler != null) {
      handler(visible);
    } else {
      _searchVisibleFallback = visible;
    }
  }

  /// Bulk-duplicates the selected nodes as one atomic edit — the
  /// selection bar's Duplicate action, including its read-only and
  /// `canEdit` gates in the mounted pane.
  ///
  /// A no-op when nothing is selected, when the mounted pane forbids
  /// the action, or when no pane is mounted.
  void duplicateSelected() => _duplicateSelectedHandler?.call();

  /// Bulk-removes the selected nodes as one atomic edit — the
  /// selection bar's Remove action, including its gates. See
  /// [duplicateSelected] for the no-op cases.
  void removeSelected() => _removeSelectedHandler?.call();

  /// Encodes [focusedNode] as JSON, or `null` when no row is focused.
  ///
  /// [indent] pretty-prints when given. For the toolbar Copy target
  /// (selection else focused, with the pane's copy indent and raw
  /// primitive rendering) see [encodeCopyTarget].
  String? encodeFocusedNode({String? indent}) {
    final node = focusedNode;
    return node == null ? null : encodeNode(node, indent: indent);
  }

  /// The text the built-in toolbar Copy copies: the selection when
  /// [hasSelection], else the focused node, else `null`.
  ///
  /// With a mounted pane this follows the toolbar exactly (pane copy
  /// indent by default, chunk slices encoded as their slice, primitive
  /// values rendered raw). Without one it falls back to
  /// [encodeSelection] / [encodeFocusedNode] with the given [indent].
  String? encodeCopyTarget({String? indent}) {
    final handler = _copyTargetTextHandler;
    if (handler != null) return handler(indent: indent);
    if (hasSelection) return encodeSelection(indent: indent);
    return encodeFocusedNode(indent: indent);
  }

  /// Detaches from the document controller without disposing the session.
  ///
  /// Called when the document controller is disposed first.
  @internal
  void detachFromDocument() {
    _engine.removeListener(_forwardNotification);
    _engine.detachFromCore();
    _documentController.detachSession(this);
  }

  /// The document this session currently presents.
  ///
  /// This is the bound controller's document, except while a provisional
  /// insert is being edited, when it also shows the provisional row.
  JsonDocument get document => _engine.document;

  /// Rebuilds when the presented document is replaced, edited, undone, or
  /// redone.
  Listenable get documentListenable => _engine.documentListenable;

  /// Rebuilds when expansion or visibility changes.
  Listenable get expansionListenable => _engine.expansionListenable;

  /// Rebuilds when selection changes.
  Listenable get selectionListenable => _engine.selectionListenable;

  /// Rebuilds when search state changes.
  Listenable get searchListenable => _engine.searchListenable;

  /// Notifies when [editingTarget] changes.
  Listenable get editingListenable => _engine.editingListenable;

  /// Monotonic reveal channel consumed by the tree widget.
  ///
  /// The value increments on every reveal request, including repeated
  /// reveals of the same node, so listeners always fire. The target id is
  /// read with [takeRevealId].
  @internal
  Listenable get revealListenable => _engine.revealListenable;

  /// Whether closing-bracket rows are structurally present.
  @internal
  bool get showBrackets => _engine.showBrackets;

  /// Sets whether closing-bracket rows are shown.
  @internal
  set showBrackets(bool value) => _engine.showBrackets = value;

  /// Updates presentation options that affect search text or closing rows.
  ///
  /// Widgets call this when resolved strings or tree format options change.
  @internal
  void updatePresentation({
    JsonEditorStrings? strings,
    JsonTreeFormat? format,
  }) => _engine.updatePresentation(strings: strings, format: format);

  // ---------------------------------------------------------------------
  // Document convenience views
  // ---------------------------------------------------------------------

  /// All nodes of the presented document as a cached unmodifiable view.
  List<JsonNode> get allNodes => _engine.allNodes;

  /// Currently visible nodes as a cached unmodifiable view.
  List<JsonNode> get visibleNodes => _engine.visibleNodes;

  /// Returns the node with [id], or `null`.
  JsonNode? nodeById(JsonNodeId id) => _engine.nodeById(id);

  /// Returns the node at [path] in the presented document, or `null`.
  ///
  /// See [JsonDocument.nodeAtPath] for segment semantics.
  JsonNode? nodeAtPath(Iterable<Object> path) => _engine.nodeAtPath(path);

  /// Problems found by validating the presented document, in document
  /// order. Empty when no schema is set on the document controller.
  List<JsonSchemaDiagnostic> get diagnostics => _engine.diagnostics;

  /// Diagnostics attached to [node] (empty for chunk rows and clean nodes).
  List<JsonSchemaDiagnostic> diagnosticsForNode(JsonNode node) =>
      _engine.diagnosticsForNode(node);

  /// The effective schema applying to [node], or `null` when no schema is
  /// set on the bound document controller or the path crosses a
  /// combinator. Used for editor suggestions.
  Object? schemaForNode(JsonNode node) => _engine.schemaForNode(node);

  /// Whether [diagnostics] contains at least one entry.
  bool get hasDiagnostics => _engine.hasDiagnostics;

  /// Number of error-severity diagnostics.
  int get errorCount => _engine.errorCount;

  /// Number of warning-severity diagnostics.
  int get warningCount => _engine.warningCount;

  /// Reveals the next diagnostic's node in document order, wrapping around.
  ///
  /// With [errorsOnly] (the default), warnings are skipped. Returns
  /// `false` when nothing matches.
  bool nextDiagnostic({bool errorsOnly = true}) =>
      _engine.nextDiagnostic(errorsOnly: errorsOnly);

  /// Reveals the previous diagnostic's node in document order, wrapping
  /// around. See [nextDiagnostic].
  bool previousDiagnostic({bool errorsOnly = true}) =>
      _engine.previousDiagnostic(errorsOnly: errorsOnly);

  /// Chunk size for large collections, or `null` to disable chunked rows.
  ///
  /// When set (and at least 1), an expanded object or array with more
  /// children than this renders one synthetic range row per slice instead
  /// of every child; expanding a range row reveals just its slice.
  int? get chunkSize => _engine.chunkSize;

  set chunkSize(int? value) => _engine.chunkSize = value;

  // ---------------------------------------------------------------------
  // Expansion and reveal
  // ---------------------------------------------------------------------

  /// Whether every collection is expanded.
  bool get areAllExpanded => _engine.areAllExpanded;

  /// Whether every collection is collapsed.
  bool get areAllCollapsed => _engine.areAllCollapsed;

  /// Whether [node] is an expanded collection.
  ///
  /// Synthetic chunk rows report their slice expansion instead.
  bool isExpanded(JsonNode node) => _engine.isExpanded(node);

  /// Index of [node] in [visibleNodes], or `-1` when hidden.
  int visibleIndexOf(JsonNode node) => _engine.visibleIndexOf(node);

  /// Whether [node] is selected (including via a selected ancestor) for
  /// row highlight purposes, including closing brackets.
  @internal
  bool isRowVisuallySelected(JsonNode node) =>
      _engine.isRowVisuallySelected(node);

  /// Per-column guide continuation flags for the row at [visibleIndex].
  @internal
  List<bool> treeGuideFlagsAt(int visibleIndex) =>
      _engine.treeGuideFlagsAt(visibleIndex);

  /// Index in [visibleNodes] of the last visible row inside [node]'s
  /// subtree.
  @internal
  int lastVisibleIndexOfSubtree(JsonNode node) =>
      _engine.lastVisibleIndexOfSubtree(node);

  /// Sets a collection's expansion state.
  void setExpanded(JsonNode node, bool expanded) =>
      _engine.setExpanded(node, expanded);

  /// Toggles a collection's expansion state.
  void toggleExpanded(JsonNode node) => _engine.toggleExpanded(node);

  /// Expands every collection.
  void expandAll() => _engine.expandAll();

  /// Collapses every collection.
  void collapseAll() => _engine.collapseAll();

  /// Toggles between all-expanded and all-collapsed.
  void toggleExpandAll() => _engine.toggleExpandAll();

  /// Expands [root] and all its descendants.
  void expandSubtree(JsonNode root) => _engine.expandSubtree(root);

  /// Collapses [root] and all its descendants.
  void collapseSubtree(JsonNode root) => _engine.collapseSubtree(root);

  /// Collapses all collections at or deeper than [depth].
  void collapseToDepth(int depth) => _engine.collapseToDepth(depth);

  /// Expands every ancestor of [node].
  void expandAncestors(JsonNode node) => _engine.expandAncestors(node);

  /// Expands ancestors of [node] and requests that the tree reveal it.
  ///
  /// Every call schedules a scroll-into-view request, even when the same
  /// node is revealed twice. If an active search hides the node (notably
  /// in filter-to-matches mode), the search is cleared and expansion
  /// restored first.
  void revealNode(JsonNode node) => _engine.revealNode(node);

  /// Consumes the pending reveal request.
  @internal
  JsonNodeId? takeRevealId() => _engine.takeRevealId();

  /// Evaluates a JSONPath expression against the presented document.
  List<JsonNode> queryJsonPath(String expression) =>
      _engine.queryJsonPath(expression);

  /// Returns the first JSONPath match, or `null`.
  JsonNode? queryFirstJsonPath(String expression) =>
      _engine.queryFirstJsonPath(expression);

  /// Reveals the first JSONPath match.
  bool revealJsonPath(String expression) => _engine.revealJsonPath(expression);

  /// Reveals the node at [path], expanding its ancestors first.
  ///
  /// Returns `false` without side effects when the path does not resolve.
  bool revealPath(Iterable<Object> path) => _engine.revealPath(path);

  // ---------------------------------------------------------------------
  // Selection
  // ---------------------------------------------------------------------

  /// Whether at least one node is selected.
  bool get hasSelection => _engine.hasSelection;

  /// Number of top-level selected nodes in canonical form.
  ///
  /// Because selecting a parent collection selects its entire subtree under
  /// one canonical root, descendants of a selected ancestor are not
  /// double-counted.
  int get selectionCount => _engine.selectionCount;

  /// Top-level selected nodes in flat order, as a cached unmodifiable view.
  List<JsonNode> get selectedNodes => _engine.selectedNodes;

  /// The shift-range anchor id, or `null` when no anchor is set.
  @internal
  JsonNodeId? get selectionAnchor => _engine.selectionAnchor;

  /// Whether [node] is selected (either directly or via a selected
  /// ancestor).
  bool isSelected(JsonNode node) => _engine.isSelected(node);

  /// Whether [node] is an unselected collection with at least one selected
  /// descendant.
  bool isPartiallySelected(JsonNode node) => _engine.isPartiallySelected(node);

  /// Toggles [node]'s selection.
  void toggleSelected(JsonNode node) => _engine.toggleSelected(node);

  /// Sets [node]'s selection explicitly.
  void setSelected(JsonNode node, bool selected) =>
      _engine.setSelected(node, selected);

  /// Clears the selection.
  void clearSelection() => _engine.clearSelection();

  /// Replaces the selection with every data node, or only the currently
  /// visible data nodes when [visibleOnly] is `true`.
  ///
  /// Because selection is hierarchical, selecting a collection absorbs its
  /// descendants into canonical roots. Closing-bracket rows are never
  /// selected.
  void selectAll({bool visibleOnly = true}) =>
      _engine.selectAll(visibleOnly: visibleOnly);

  /// Sets the shift-range anchor.
  @internal
  void setSelectionAnchor(JsonNode? node) => _engine.setSelectionAnchor(node);

  /// Selects from the current anchor to [target] through visible rows.
  ///
  /// When [replace] is `false` (the default), prior disjoint selections
  /// outside the range are kept (`Ctrl/Cmd+Shift+click`). Pass
  /// `replace: true` to replace existing selections with the new range
  /// (`Shift+click` / `Shift+arrow`). Closing-bracket rows are always
  /// skipped.
  void selectRangeTo(JsonNode target, {bool replace = false}) =>
      _engine.selectRangeTo(target, replace: replace);

  /// Encodes [node] as JSON, optionally pretty-printed with [indent].
  String encodeNode(JsonNode node, {String? indent}) =>
      _engine.encodeNode(node, indent: indent);

  /// Encodes the current selection as JSON, optionally pretty-printed with
  /// [indent].
  String encodeSelection({String? indent}) =>
      _engine.encodeSelection(indent: indent);

  /// Encodes a synthetic chunk row's slice as JSON.
  String encodeChunk(JsonNode chunk, {String? indent}) =>
      _engine.encodeChunk(chunk, indent: indent);

  // ---------------------------------------------------------------------
  // Search and find & replace
  // ---------------------------------------------------------------------

  /// Current search query.
  String get searchQuery => _engine.searchQuery;

  /// Active regular expression, or `null`.
  RegExp? get searchRegExp => _engine.searchRegExp;

  /// Current search options.
  JsonSearchOptions get searchOptions => _engine.searchOptions;

  /// Updates search options.
  set searchOptions(JsonSearchOptions value) => _engine.searchOptions = value;

  /// Invalid regular-expression error, or `null`.
  String? get searchError => _engine.searchError;

  /// Whether a search query is active.
  bool get hasSearchQuery => _engine.hasSearchQuery;

  /// Whether rows outside match paths are hidden while searching.
  bool get filterToMatches => _engine.filterToMatches;

  /// Enables or disables pruning non-matching branches while searching.
  set filterToMatches(bool value) => _engine.filterToMatches = value;

  /// Enables or disables pruning non-matching branches while searching
  /// (the find bar's filter toggle, as a method).
  void setFilterToMatches(bool value) => _engine.filterToMatches = value;

  /// Number of visible matches.
  int get visibleMatchCount => _engine.visibleMatchCount;

  /// Index of the active match among [visibleMatchIndices], or `-1` when
  /// there is no active match.
  int get currentMatchIndex => _engine.currentMatchIndex;

  /// Visible indices of matching rows, as a cached unmodifiable view.
  List<int> get visibleMatchIndices => _engine.visibleMatchIndices;

  /// Whether a debounced search is pending.
  @internal
  bool get hasPendingSearch => _engine.hasPendingSearch;

  /// Applies a search query after [delay].
  void searchDebounced(
    String query, {
    Duration delay = const Duration(milliseconds: 150),
    JsonSearchOptions? options,
  }) => _engine.searchDebounced(query, delay: delay, options: options);

  /// Applies a search query immediately.
  void search(String query, {JsonSearchOptions? options}) =>
      _engine.search(query, options: options);

  /// Moves to the next visible match.
  void nextMatch() => _engine.nextMatch();

  /// Moves to the previous visible match.
  void previousMatch() => _engine.previousMatch();

  /// Clears the active search.
  void clearSearch() => _engine.clearSearch();

  /// Replaces the active search match and advances to the next one.
  ///
  /// Records one undo step through the bound document controller. See the
  /// document controller's editing methods for validation semantics.
  JsonTreeReplaceResult replaceCurrent(
    String replacement, {
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
    JsonEditValidator? validator,
  }) => _engine.replaceCurrent(
    replacement,
    scope: scope,
    canReplace: canReplace,
    validator: validator,
  );

  /// Replaces every eligible match in the presented document as one undo
  /// step.
  JsonTreeReplaceResult replaceAll(
    String replacement, {
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
    JsonEditValidator? validator,
  }) => _engine.replaceAll(
    replacement,
    scope: scope,
    canReplace: canReplace,
    validator: validator,
  );

  /// Whether the active match has at least one replaceable key or value.
  bool canReplaceCurrent({
    String replacement = '',
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
  }) => _engine.canReplaceCurrent(
    replacement: replacement,
    scope: scope,
    canReplace: canReplace,
  );

  /// Whether any match in the presented document is replaceable.
  bool hasReplaceableMatches({
    String replacement = '',
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
  }) => _engine.hasReplaceableMatches(
    replacement: replacement,
    scope: scope,
    canReplace: canReplace,
  );

  // ---------------------------------------------------------------------
  // Editing view state
  // ---------------------------------------------------------------------

  /// The node and field currently being edited, or `null`.
  JsonTreeEditingTarget? get editingTarget => _engine.editingTarget;

  /// Whether an inline or modal editor is active.
  bool get isEditing => _engine.isEditing;

  /// Starts editing [nodeId]'s [field].
  ///
  /// Missing ids and closing-bracket rows are ignored, matching the edits
  /// the document itself accepts.
  void beginEdit(
    JsonNodeId nodeId, {
    JsonTreeEditField field = JsonTreeEditField.value,
  }) => _engine.beginEdit(nodeId, field: field);

  /// Ends the active editor and discards any provisional insert.
  void cancelEdit() => _engine.cancelEdit();

  /// Id of the node created by the active provisional insert, or `null`.
  @internal
  JsonNodeId? get provisionalNodeId => _engine.provisionalNodeId;

  /// Starts an uncommitted insert in this session's view.
  ///
  /// Internal: the tree widget drives provisional inserts; committing goes
  /// through the bound document controller's history exactly once.
  @internal
  JsonEditResult beginProvisionalInsert(JsonInsertEdit insert) =>
      _engine.beginProvisionalInsert(insert);

  /// Commits the active provisional insert together with [followUpEdits].
  ///
  /// On success the whole operation is recorded as one undo step in the
  /// bound document controller's history and synchronizes to it; on failure
  /// the provisional row stays visible.
  @internal
  JsonEditResult commitProvisionalInsert(List<JsonEdit> followUpEdits) =>
      _engine.commitProvisionalInsert(followUpEdits);

  /// Reverts the active provisional insert without recording history.
  @internal
  void discardProvisionalInsert() => _engine.discardProvisionalInsert();

  @override
  void dispose() {
    _disposed = true;
    detachFromDocument();
    _engine.dispose();
    super.dispose();
  }
}
