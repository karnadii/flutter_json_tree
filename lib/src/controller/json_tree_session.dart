import 'package:flutter/foundation.dart';

import '../core/json_document.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_node_marks.dart' show JsonNodeMark;
import '../core/json_schema.dart' show JsonSchemaDiagnostic;
import '../core/json_search_options.dart';
import '../core/json_tree_format.dart';
import '../core/json_tree_replace.dart';
import '../l10n/json_tree_strings.dart';
import 'json_bound_session.dart';
import 'json_document_controller.dart';
import 'json_pane_binding.dart';
import 'json_pane_session.dart';
import 'json_replace_preview.dart';
import 'json_tree_editing_target.dart';
import 'json_tree_engine.dart';

/// Why a headless Tree pane edit command (see [JsonTreeSession.beginEdit],
/// [JsonTreeSession.duplicateSelected], [JsonTreeSession.removeSelected],
/// [JsonTreeSession.replaceCurrent], and [JsonTreeSession.replaceAll]) did
/// not run.
enum JsonTreeEditFailure {
  /// No `JsonTree` pane is mounted for this session, so the command has no
  /// live view, permissions, or edit host to act on.
  notMounted,

  /// The mounted pane is read-only (`JsonTree.readOnly` is `true`).
  readOnly,

  /// A selection-only command ran with no selected nodes.
  noSelection,

  /// The mounted pane's `canEdit` gate denied one or more targets; nothing
  /// was changed.
  permissionRestricted,

  /// The target node does not exist or is not editable (for example a
  /// closing-bracket row).
  invalidTarget,

  /// The document controller or its validator rejected the edit; see
  /// [JsonTreeEditResult.editResult] and [JsonTreeEditResult.replaceResult].
  rejected,

  /// No document undo history is available.
  nothingToUndo,

  /// No document redo history is available.
  nothingToRedo,

  /// An in-progress edit could not be completed or cancelled first.
  editInProgress,
}

/// Outcome of a headless Tree edit command.
///
/// On success, [failure] is `null`; [count] is the number of affected nodes
/// for duplicate/remove or the number of substituted occurrences for
/// find-and-replace replace and replace-all (zero when nothing matched).
/// On failure, [failure] names the reason and [count] is `0`. [editResult]
/// preserves the applied or rejected document edit, and [replaceResult]
/// carries the detailed replacement counts and skips for replace commands.
@immutable
final class JsonTreeEditResult implements JsonPaneResult {
  /// A successful command affecting [count] nodes or occurrences.
  const JsonTreeEditResult.success({
    this.count = 0,
    this.editResult,
    this.replaceResult,
  }) : succeeded = true,
       failure = null;

  /// A failed command with the given [failure] reason.
  const JsonTreeEditResult.failure(
    JsonTreeEditFailure this.failure, {
    this.editResult,
    this.replaceResult,
  }) : succeeded = false,
       count = 0;

  /// Whether the command succeeded.
  @override
  final bool succeeded;

  /// Why the command failed, or `null` on success.
  final JsonTreeEditFailure? failure;

  /// Number of affected nodes or substituted occurrences (`0` on failure).
  @override
  final int count;

  /// The document edit result, applied or rejected, or `null`.
  @override
  final JsonEditResult? editResult;

  /// Detailed replacement counts and skips for replace commands, or `null`.
  final JsonTreeReplaceResult? replaceResult;

  /// Alias of [replaceResult] for callers reading the replace details.
  JsonTreeReplaceResult? get replace => replaceResult;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeEditResult &&
          succeeded == other.succeeded &&
          failure == other.failure &&
          count == other.count &&
          editResult == other.editResult &&
          replaceResult == other.replaceResult;

  @override
  int get hashCode =>
      Object.hash(succeeded, failure, count, editResult, replaceResult);

  @override
  String toString() =>
      'JsonTreeEditResult(succeeded: $succeeded, failure: $failure, '
      'count: $count, editResult: $editResult, replaceResult: $replaceResult)';
}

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
/// mounted pane registers (see [isMounted]).
final class JsonTreeSession extends ChangeNotifier
    implements JsonPaneSession, JsonBoundSession {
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
    _engine.editingListenable.addListener(_forwardNotification);
    document.attachSession(this);
  }

  final JsonDocumentController _documentController;
  final JsonTreeEngine _engine;
  bool _disposed = false;
  bool _detachedFromDocument = false;
  JsonPaneBinding? _activeBinding;

  /// Whether this session has been disposed.
  @internal
  bool get isDisposed => _disposed;

  /// The document controller this session is bound to.
  @override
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
  JsonTreeEditResult Function()? _duplicateSelectedHandler;
  JsonTreeEditResult Function()? _removeSelectedHandler;
  JsonTreeEditResult Function(JsonNodeId nodeId, JsonTreeEditField field)?
  _beginEditHandler;
  JsonTreeEditResult Function(
    String replacement,
    JsonTreeReplaceScope scope,
    JsonEditValidator? validator,
    bool Function(JsonNode node, bool isKey)? canReplace,
  )?
  _replaceCurrentHandler;
  JsonTreeEditResult Function(
    String replacement,
    JsonTreeReplaceScope scope,
    JsonEditValidator? validator,
    bool Function(JsonNode node, bool isKey)? canReplace,
  )?
  _replaceAllHandler;
  JsonReplacePreview Function(
    String replacement,
    JsonTreeReplaceScope scope,
    JsonEditValidator? validator,
    bool Function(JsonNode node, bool isKey)? canReplace,
  )?
  _previewReplaceHandler;
  JsonTreeEditResult Function({required bool redo})? _undoHandler;
  bool Function()? _canUndoHandler;
  bool Function()? _canRedoHandler;
  String? Function()? _copyTargetTextHandler;
  bool Function()? _commitEditsHandler;
  bool _searchVisibleFallback = false;

  /// Registers the mounted pane's headless handlers and returns the
  /// idempotent release handle for that binding.
  ///
  /// Internal plumbing: the mounted `JsonTree` widget registers on bind and
  /// releases on teardown/session swap. A second active pane registration
  /// throws and leaves the first binding intact.
  @internal
  JsonPaneBinding registerHeadlessHandlers({
    required JsonNode? Function() focusedNode,
    required bool Function() searchVisible,
    required void Function(bool) setSearchVisible,
    required JsonTreeEditResult Function() duplicateSelected,
    required JsonTreeEditResult Function() removeSelected,
    required JsonTreeEditResult Function(
      JsonNodeId nodeId,
      JsonTreeEditField field,
    )
    beginEdit,
    required JsonTreeEditResult Function(
      String replacement,
      JsonTreeReplaceScope scope,
      JsonEditValidator? validator,
      bool Function(JsonNode node, bool isKey)? canReplace,
    )
    replaceCurrent,
    required JsonTreeEditResult Function(
      String replacement,
      JsonTreeReplaceScope scope,
      JsonEditValidator? validator,
      bool Function(JsonNode node, bool isKey)? canReplace,
    )
    replaceAll,
    required JsonReplacePreview Function(
      String replacement,
      JsonTreeReplaceScope scope,
      JsonEditValidator? validator,
      bool Function(JsonNode node, bool isKey)? canReplace,
    )
    previewReplace,
    required JsonTreeEditResult Function({required bool redo}) undo,
    required bool Function() canUndo,
    required bool Function() canRedo,
    required String? Function() copyTargetText,
    required bool Function() commitEdits,
  }) {
    if (_disposed) {
      throw StateError('This JsonTreeSession has been disposed.');
    }
    if (_activeBinding != null) {
      throw StateError(
        'This JsonTreeSession is already mounted by another JsonTree pane. '
        'Create a separate JsonTreeSession for each mounted pane.',
      );
    }
    _focusedNodeHandler = focusedNode;
    _searchVisibleHandler = searchVisible;
    _setSearchVisibleHandler = setSearchVisible;
    _duplicateSelectedHandler = duplicateSelected;
    _removeSelectedHandler = removeSelected;
    _undoHandler = undo;
    _canUndoHandler = canUndo;
    _canRedoHandler = canRedo;
    _beginEditHandler = beginEdit;
    _replaceCurrentHandler = replaceCurrent;
    _replaceAllHandler = replaceAll;
    _previewReplaceHandler = previewReplace;
    _copyTargetTextHandler = copyTargetText;
    _commitEditsHandler = commitEdits;
    late final JsonPaneBinding binding;
    binding = JsonPaneBinding(() {
      if (!identical(_activeBinding, binding)) return;
      _activeBinding = null;
      _focusedNodeHandler = null;
      _searchVisibleHandler = null;
      _setSearchVisibleHandler = null;
      _duplicateSelectedHandler = null;
      _removeSelectedHandler = null;
      _undoHandler = null;
      _canUndoHandler = null;
      _canRedoHandler = null;
      _beginEditHandler = null;
      _replaceCurrentHandler = null;
      _replaceAllHandler = null;
      _previewReplaceHandler = null;
      _copyTargetTextHandler = null;
      _commitEditsHandler = null;
    });
    _activeBinding = binding;
    return binding;
  }

  /// Whether a `JsonTree` pane is currently mounted for this session.
  @override
  bool get isMounted => _focusedNodeHandler != null;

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
  @override
  bool get searchVisible =>
      _searchVisibleHandler?.call() ?? _searchVisibleFallback;

  /// Shows or hides the find bar for this pane.
  ///
  /// Delegates to the mounted pane (which also clears the search when
  /// hiding); while unmounted, only the [searchVisible] fallback state
  /// is recorded.
  @override
  void setSearchVisible(bool visible) {
    final handler = _setSearchVisibleHandler;
    if (handler != null) {
      handler(visible);
      return;
    }
    if (_searchVisibleFallback == visible) return;
    _searchVisibleFallback = visible;
    if (!_disposed) notifyListeners();
  }

  /// Bulk-duplicates the selected nodes as one atomic edit — the
  /// selection bar's Duplicate action, including its read-only and
  /// `canEdit` gates in the mounted pane.
  ///
  /// Fails with `notMounted`, `readOnly`, `noSelection`,
  /// `permissionRestricted`, or `rejected` without changing the document.
  JsonTreeEditResult duplicateSelected() =>
      _duplicateSelectedHandler?.call() ??
      const JsonTreeEditResult.failure(JsonTreeEditFailure.notMounted);

  /// Bulk-removes the selected nodes as one atomic edit — the
  /// selection bar's Remove action, including its gates. See
  /// [duplicateSelected] for the failure cases.
  JsonTreeEditResult removeSelected() =>
      _removeSelectedHandler?.call() ??
      const JsonTreeEditResult.failure(JsonTreeEditFailure.notMounted);

  /// Commits an open inline edit; `false` when its value is not accepted.
  @override
  bool commitEdits() => _commitEditsHandler?.call() ?? true;

  /// Whether document history can be undone through this pane.
  ///
  /// `false` when no pane is mounted, the pane is read-only, a `canEdit`
  /// node gate is active (history cannot authorize every affected node),
  /// or the shared history has no undo step.
  @override
  bool get canUndo => _canUndoHandler?.call() ?? false;

  /// Whether document history can be redone through this pane.
  @override
  bool get canRedo => _canRedoHandler?.call() ?? false;

  /// Undoes the last shared document edit through this pane.
  ///
  /// Fails with `notMounted`, `readOnly`, `permissionRestricted`, or
  /// `nothingToUndo` without changing the document.
  @override
  JsonTreeEditResult undo() =>
      _undoHandler?.call(redo: false) ??
      const JsonTreeEditResult.failure(JsonTreeEditFailure.notMounted);

  /// Redoes the last undone shared document edit through this pane.
  ///
  /// Fails with `notMounted`, `readOnly`, `permissionRestricted`, or
  /// `nothingToRedo` without changing the document.
  @override
  JsonTreeEditResult redo() =>
      _undoHandler?.call(redo: true) ??
      const JsonTreeEditResult.failure(JsonTreeEditFailure.notMounted);

  /// Encodes [focusedNode] as JSON, or `null` when no row is focused.
  ///
  /// [indent] pretty-prints when given (`null` is compact JSON; an empty
  /// string is multiline zero-indent JSON). For the common Copy target
  /// (selection else focused, with the pane's configured copy indent and
  /// raw primitive rendering) see [copyTargetText].
  String? encodeFocusedNode({String? indent}) {
    final node = focusedNode;
    return node == null ? null : encodeNode(node, indent: indent);
  }

  /// The text the built-in Copy action copies: the selection when
  /// [hasSelection], else the focused node, else `null`.
  ///
  /// With a mounted pane this follows the toolbar exactly (pane copy
  /// indent, chunk slices encoded as their slice, primitive values
  /// rendered raw). Without one it falls back to [encodeSelection] /
  /// [encodeFocusedNode] using the pane's default indent.
  @override
  String? copyTargetText() {
    final handler = _copyTargetTextHandler;
    if (handler != null) return handler();
    if (hasSelection) return encodeSelection();
    return encodeFocusedNode();
  }

  /// Detaches from the document controller without disposing the session.
  ///
  /// Called when the document controller is disposed first.
  @internal
  @override
  void detachFromDocument() {
    if (_detachedFromDocument) return;
    _detachedFromDocument = true;
    _engine.removeListener(_forwardNotification);
    _engine.editingListenable.removeListener(_forwardNotification);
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

  /// How to show [node] when nodes are marked.
  @internal
  JsonNodeMark markOf(JsonNode node) => _engine.markOf(node);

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

  /// Configures [chunkSize] without notifying listeners.
  ///
  /// Internal plumbing used by the mounted pane during build/update; the
  /// pane publishes the change after the frame.
  @internal
  void setChunkSizeSilently(int? value) => _engine.setChunkSizeSilently(value);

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
  ///
  /// With [focus], the row also takes the keyboard focus.
  void revealNode(JsonNode node, {bool focus = true}) =>
      _engine.revealNode(node, focus: focus);

  /// Whether the pending [revealNode] asked for the keyboard focus.
  @internal
  bool get revealTakesFocus => _engine.revealTakesFocus;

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
  @override
  String get searchQuery => _engine.searchQuery;

  /// Active regular expression, or `null`.
  RegExp? get searchRegExp => _engine.searchRegExp;

  /// Current search options.
  @override
  JsonSearchOptions get searchOptions => _engine.searchOptions;

  /// Updates search options, re-applying the active query.
  @override
  void setSearchOptions(JsonSearchOptions options) =>
      _engine.searchOptions = options;

  /// Invalid regular-expression error, or `null`.
  @override
  String? get searchError => _engine.searchError;

  /// Whether a search query is active.
  bool get hasSearchQuery => _engine.hasSearchQuery;

  /// Whether rows outside match paths are hidden while searching.
  bool get filterToMatches => _engine.filterToMatches;

  /// Use [setFilterToMatches], which Table has too.
  @Deprecated('Use setFilterToMatches. Will be removed in 1.0.0.')
  set filterToMatches(bool value) => _engine.filterToMatches = value;

  /// Enables or disables pruning non-matching branches while searching
  /// (the find bar's filter toggle, as a method).
  void setFilterToMatches(bool value) => _engine.filterToMatches = value;

  /// Number of rows that match the search.
  @override
  int get searchMatchCount => _engine.visibleMatchCount;

  /// Index of the active match among [visibleMatchIndices], or `-1` when
  /// there is no active match.
  @override
  int get currentSearchMatchIndex => _engine.currentMatchIndex;

  /// The old name of [searchMatchCount].
  @Deprecated('Use searchMatchCount. Will be removed in 1.0.0.')
  int get visibleMatchCount => searchMatchCount;

  /// The old name of [currentSearchMatchIndex].
  @Deprecated('Use currentSearchMatchIndex. Will be removed in 1.0.0.')
  int get currentMatchIndex => currentSearchMatchIndex;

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
  @override
  void search(String query, {JsonSearchOptions? options}) =>
      _engine.search(query, options: options);

  /// Moves to the next visible match, wrapping once. Returns `false` when
  /// there is no match.
  @override
  bool nextMatch() => _engine.nextMatch();

  /// Moves to the previous visible match, wrapping once. Returns `false`
  /// when there is no match.
  @override
  bool previousMatch() => _engine.previousMatch();

  /// Clears the active search.
  @override
  void clearSearch() => _engine.clearSearch();

  /// Replaces the active search match and advances to the next one.
  ///
  /// Records one undo step through the bound document controller. See the
  /// document controller's editing methods for validation semantics.
  @override
  JsonTreeEditResult replaceCurrent(
    String replacement, {
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
    JsonEditValidator? validator,
  }) =>
      _replaceCurrentHandler?.call(replacement, scope, validator, canReplace) ??
      const JsonTreeEditResult.failure(JsonTreeEditFailure.notMounted);

  /// Replaces every eligible match in the presented document as one undo
  /// step.
  @override
  JsonTreeEditResult replaceAll(
    String replacement, {
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
    JsonEditValidator? validator,
  }) =>
      _replaceAllHandler?.call(replacement, scope, validator, canReplace) ??
      const JsonTreeEditResult.failure(JsonTreeEditFailure.notMounted);

  /// What [replaceAll] would change, with the same [scope], [canReplace], and
  /// [validator].
  @override
  JsonReplacePreview previewReplaceAll(
    String replacement, {
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
    JsonEditValidator? validator,
  }) =>
      _previewReplaceHandler?.call(replacement, scope, validator, canReplace) ??
      emptyReplacePreview(
        const JsonTreeEditResult.failure(JsonTreeEditFailure.notMounted),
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

  /// Starts editing [nodeId]'s [field] through the mounted pane.
  ///
  /// Returns a failure (`notMounted`, `readOnly`, `permissionRestricted`,
  /// or `invalidTarget`) without changing view state when the command cannot
  /// start.
  JsonTreeEditResult beginEdit(
    JsonNodeId nodeId, {
    JsonTreeEditField field = JsonTreeEditField.value,
  }) =>
      _beginEditHandler?.call(nodeId, field) ??
      const JsonTreeEditResult.failure(JsonTreeEditFailure.notMounted);

  /// Ends the active editor and discards any provisional insert.
  void cancelEdit() => _engine.cancelEdit();

  /// Id of the node created by the active provisional insert, or `null`.
  @internal
  JsonNodeId? get provisionalNodeId => _engine.provisionalNodeId;

  Object? _provisionalPermission;

  /// Opaque permission metadata saved by the mounted Tree for the active
  /// provisional insert.
  ///
  /// Internal plumbing: the tree stores the original authorization target and
  /// action here so a replacement pane can revalidate the commit after a keyed
  /// rekey or GlobalKey move. The session treats it as opaque.
  @internal
  Object? get provisionalPermission => _provisionalPermission;

  /// Saves opaque permission metadata for the active provisional insert.
  @internal
  void setProvisionalPermission(Object? permission) {
    _provisionalPermission = permission;
  }

  /// Clears the saved provisional-insert permission metadata.
  @internal
  void clearProvisionalPermission() {
    _provisionalPermission = null;
  }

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

  /// Notifies listeners after mounted-pane state (focus/path, find-bar
  /// visibility, mount state) changed outside the tree engine.
  ///
  /// Internal plumbing: the mounted `JsonTree` schedules this after the
  /// frame so listeners never observe partial build-time state.
  @internal
  void notifyPaneStateChanged() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _activeBinding?.release();
    _activeBinding = null;
    detachFromDocument();
    _engine.dispose();
    super.dispose();
  }
}
