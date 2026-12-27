import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_encoder.dart';
import '../core/json_node.dart';
import '../core/json_node_marks.dart';
import '../core/json_schema.dart';
import '../core/json_search_options.dart';
import '../core/json_tree_format.dart';
import '../core/json_tree_replace.dart';
import '../core/search_matcher.dart';
import '../l10n/json_tree_strings.dart';
import 'expansion_state.dart';
import 'json_document_core.dart';
import 'json_tree_editing_target.dart';
import 'search_state.dart';
import 'selection_state.dart';

/// Coordinates expansion, selection, and search for one `JsonTree` pane.
///
/// The engine owns only mutable view state for its pane: expansion,
/// chunking, visible rows, selection, search and replace matching, reveal,
/// the diagnostics cursor, the inline-edit target, and provisional inserts.
/// The document itself lives in the shared [JsonDocumentCore] it is bound
/// to: every edit, undo, and redo goes through the core, and the engine
/// updates its view incrementally by stable node id whenever the core
/// installs a change (a full reset happens only on a new load generation).
/// A provisional insert is a session-local preview document layered over
/// the core document; it never touches core history until it commits.
///
/// It exposes a top-level [ChangeNotifier] for whole-tree rebuilds plus
/// granular listenables ([documentListenable], [expansionListenable],
/// [selectionListenable], [searchListenable]) so individual widgets can
/// rebuild only when their slice changes. One engine backs exactly one
/// session; several sessions can share one core.
class JsonTreeEngine extends ChangeNotifier {
  /// Creates a view engine bound to [core]'s current document.
  ///
  /// The initial presented document is the core document, with the chunking
  /// guardrail applied (very large collections start collapsed when
  /// [chunkSize] is set).
  JsonTreeEngine({
    required JsonDocumentCore core,
    JsonEditorStrings? strings,
    JsonTreeFormat format = JsonTreeFormat.defaults,
    int? chunkSize,
  }) : _core = core,
       _chunkSize = _validatedChunkSize(chunkSize),
       _strings = strings ?? JsonEditorStrings.defaults,
       _format = format,
       _document = core.document,
       _lastCoreLoadGeneration = core.loadGeneration,
       _expansion = ExpansionState(core.document),
       _selection = SelectionState(),
       _search = SearchState(
         SearchMatcher(
           strings: strings ?? JsonEditorStrings.defaults,
           showBrackets: format.showBrackets,
           showArrayIndices: format.showArrayIndices,
           quoteKeys: format.quoteKeys,
           keyValueSeparator: format.keyValueSeparator,
         ),
       ) {
    _expansion.setDocument(_document);
    _selection.setDocument(_document);
    _search.setDocument(_document);
    _applyChunkGuardrail();
    _recompute();
    _core.documentListenable.addListener(_onCoreDocumentChanged);
    _core.metadataListenable.addListener(_onCoreMetadataChanged);
    _core.registerProvisionalDiscarder(this, discardProvisionalInsert);
  }

  /// The shared document core this pane's view state is layered over.
  @internal
  JsonDocumentCore get core => _core;

  final JsonDocumentCore _core;
  int _lastCoreLoadGeneration;
  bool _disposed = false;
  bool _detachedFromCore = false;

  JsonEditorStrings _strings;
  JsonTreeFormat _format;
  final ExpansionState _expansion;
  final SelectionState _selection;
  final SearchState _search;

  /// The document this pane presents: the core document, or the preview
  /// document while a provisional insert is active.
  JsonDocument _document;

  Object _presentationToken = Object();

  /// Identity of this pane's current document, including provisional installs.
  ///
  /// A token lets width caches recognize a single transition without keeping
  /// previous documents alive after the undo history is cleared.
  @internal
  Object get presentationToken => _presentationToken;

  ({JsonNodeId nodeId, Object previousToken})? _lastScalarEdit;

  /// The last scalar edit hint, or `null` after any non-scalar change.
  @internal
  ({JsonNodeId nodeId, Object previousToken})? get lastScalarEdit =>
      _lastScalarEdit;

  List<JsonNode> _visibleNodes = const [];
  UnmodifiableListView<JsonNode>? _allNodesView;
  UnmodifiableListView<JsonNode>? _visibleNodesView;
  UnmodifiableListView<int>? _matchIndicesView;
  UnmodifiableListView<JsonNode>? _selectedNodesView;
  List<JsonNode>? _treeGuideSource;
  List<List<bool>>? _treeGuideFlags;
  Timer? _searchDebounce;

  /// Diagnostics cursor (view state): the last diagnostic stepped to.
  JsonNodeId? _currentDiagnosticId;

  /// The JSON Schema the current document is validated against, or `null`
  /// for no validation.
  ///
  /// Owned by the core; setting it revalidates there once and notifies
  /// metadata listeners, which this engine forwards.
  Object? get schema => _core.schema;

  set schema(Object? value) => _core.schema = value;

  /// Problems found by validating the current document against [schema],
  /// in document order. Empty when no schema is set.
  ///
  /// Read from the core, which recomputes diagnostics once per document
  /// change — never per session.
  List<JsonSchemaDiagnostic> get diagnostics => _core.diagnostics;

  /// Whether [diagnostics] contains at least one entry.
  bool get hasDiagnostics => _core.hasDiagnostics;

  /// Number of error-severity diagnostics.
  int get errorCount => _core.errorCount;

  /// Number of warning-severity diagnostics.
  int get warningCount => _core.warningCount;

  /// How to show [node] when nodes are marked.
  JsonNodeMark markOf(JsonNode node) => _core.markIndex.markOf(node);

  /// Diagnostics attached to [node] (empty for chunk rows and clean nodes).
  List<JsonSchemaDiagnostic> diagnosticsForNode(JsonNode node) =>
      _core.diagnosticsForNode(node);

  /// The effective schema applying to [node], or `null` when no schema is
  /// set or the path crosses a combinator. Used for editor suggestions.
  ///
  /// Resolved against the presented document so provisional rows resolve
  /// through their preview path; the schema itself comes from the core.
  Object? schemaForNode(JsonNode node) {
    final schema = _core.schema;
    return schema == null
        ? null
        : resolveSchemaForNode(_document, node, schema);
  }

  /// Reveals the next diagnostic's node in document order, wrapping around.
  ///
  /// With [errorsOnly] (the default), warnings are skipped. Returns
  /// `false` when nothing matches.
  bool nextDiagnostic({bool errorsOnly = true}) =>
      _stepDiagnostic(1, errorsOnly: errorsOnly);

  /// Reveals the previous diagnostic's node in document order, wrapping
  /// around. See [nextDiagnostic].
  bool previousDiagnostic({bool errorsOnly = true}) =>
      _stepDiagnostic(-1, errorsOnly: errorsOnly);

  bool _stepDiagnostic(int direction, {required bool errorsOnly}) {
    final candidates = [
      for (final d in _core.diagnostics)
        if (d.nodeId != null &&
            (!errorsOnly || d.severity == JsonSchemaDiagnosticSeverity.error))
          d,
    ];
    if (candidates.isEmpty) return false;
    JsonSchemaDiagnostic target;
    final currentId = _currentDiagnosticId;
    final currentNode = currentId == null
        ? null
        : _document.nodeById(currentId);
    if (currentNode == null) {
      target = direction > 0 ? candidates.first : candidates.last;
    } else if (direction > 0) {
      target = candidates.firstWhere(
        (d) =>
            (_document.nodeById(d.nodeId!)?.flatIndex ?? -1) >
            currentNode.flatIndex,
        orElse: () => candidates.first,
      );
    } else {
      target = candidates.lastWhere(
        (d) =>
            (_document.nodeById(d.nodeId!)?.flatIndex ?? 1 << 62) <
            currentNode.flatIndex,
        orElse: () => candidates.last,
      );
    }
    final node = _document.nodeById(target.nodeId!);
    if (node == null) return false;
    _currentDiagnosticId = target.nodeId;
    revealNode(node);
    return true;
  }

  int? _chunkSize;

  /// Expanded chunk slices, keyed by `'parentIdIndex:start'` (see
  /// [_chunkKey]). Cleared when the document is replaced or the chunk size
  /// changes.
  final Set<String> _expandedChunks = {};

  /// [_expandedChunks] before the active search opened slices with matches.
  Set<String>? _chunksBeforeSearch;

  /// The chunkable collections shown so far in this document, so opening one
  /// slice does not walk every sibling again.
  final Map<JsonNodeId, _ChunkedCollection> _chunked = {};

  /// Chunk size for large collections, or `null` to disable chunked rows.
  ///
  /// When set (and at least 1), an expanded object or array with more
  /// children than this renders one synthetic range row per slice instead
  /// of every child; expanding a range row reveals just its slice.
  /// Collections with at least twice the chunk size start collapsed when a
  /// document is installed. Changing the size clears slice expansions.
  int? get chunkSize => _chunkSize;

  set chunkSize(int? value) {
    if (_applyChunkSize(_validatedChunkSize(value))) notifyListeners();
  }

  /// Applies [value] without notifying (configuration during build/update).
  ///
  /// The mounted pane schedules one post-frame session notification so
  /// listeners still observe the new chunking.
  @internal
  void setChunkSizeSilently(int? value) {
    _applyChunkSize(_validatedChunkSize(value));
  }

  bool _applyChunkSize(int? checked) {
    if (checked == _chunkSize) return false;
    _chunkSize = checked;
    _expandedChunks.clear();
    _chunked.clear();
    if (_search.isFiltered) {
      _chunksBeforeSearch = {};
      _updateMatchesAndPaths();
    }
    _updateVisibleNodes();
    return true;
  }

  /// Rejects non-positive chunk sizes in every build mode.
  static int? _validatedChunkSize(int? value) {
    if (value != null && value < 1) {
      throw RangeError.range(
        value,
        1,
        null,
        'chunkSize',
        'chunkSize must be positive when set',
      );
    }
    return value;
  }

  final ValueNotifier<JsonTreeEditingTarget?> _editingTarget =
      ValueNotifier<JsonTreeEditingTarget?>(null);
  JsonDocument? _provisionalBaseDocument;
  JsonEdit? _provisionalEdit;
  JsonNodeId? _provisionalNodeId;

  /// First fresh id the active provisional preview allocated from.
  ///
  /// Committing reapplies the insert with this as the minimum next id so
  /// the committed node (and any follow-up edits targeting preview nodes)
  /// keeps the preview's ids.
  int? _provisionalMinNextId;

  /// The document the active provisional insert started from, or `null`.
  @internal
  JsonDocument? get provisionalBaseDocument => _provisionalBaseDocument;

  final ValueNotifier<int> _documentVersion = ValueNotifier<int>(0);
  final ValueNotifier<int> _expansionVersion = ValueNotifier<int>(0);
  final ValueNotifier<int> _selectionVersion = ValueNotifier<int>(0);
  final ValueNotifier<int> _searchVersion = ValueNotifier<int>(0);
  final ValueNotifier<JsonNodeId?> _reveal = ValueNotifier<JsonNodeId?>(null);
  final ValueNotifier<int> _revealVersion = ValueNotifier<int>(0);

  /// Rebuilds when the document is replaced, edited, undone, or redone.
  Listenable get documentListenable => _documentVersion;

  /// Rebuilds when expansion or visibility changes.
  Listenable get expansionListenable => _expansionVersion;

  /// Rebuilds when selection changes.
  Listenable get selectionListenable => _selectionVersion;

  /// Rebuilds when search state changes.
  Listenable get searchListenable => _searchVersion;

  /// Monotonic reveal channel consumed by the tree widget.
  ///
  /// The value increments on every reveal request, including repeated reveals
  /// of the same node, so listeners always fire. The target id is read with
  /// [takeRevealId].
  @internal
  Listenable get revealListenable => _revealVersion;

  /// The document this pane presents.
  ///
  /// This is the core document, except while a provisional insert is being
  /// edited, when it is the preview document layered over the core.
  JsonDocument get document => _document;

  /// Counter incremented whenever a whole new document is installed.
  ///
  /// Delegates to the core; in-place edits, undo, and redo keep the value
  /// stable, so widgets can tell a fresh load (reset per-document state)
  /// from an edit (preserve it).
  @internal
  int get loadGeneration => _core.loadGeneration;

  /// Reacts to a core document change.
  ///
  /// A provisional insert should already have been discarded by the core
  /// before it installed the change; defensively clear it here so the pane
  /// never presents a stale preview. A fresh load generation resets the
  /// view; any other change is applied incrementally by stable node id.
  void _onCoreDocumentChanged() {
    if (_disposed) return;
    if (hasProvisionalInsert) _clearProvisional();
    final reset = _core.loadGeneration != _lastCoreLoadGeneration;
    _lastCoreLoadGeneration = _core.loadGeneration;
    final next = _core.document;
    if (identical(next, _document) && !reset) {
      _documentVersion.value++;
      notifyListeners();
      return;
    }
    final hint = _core.pendingChangeHint;
    if (!reset &&
        hint != null &&
        identical(hint.document, next) &&
        identical(hint.previousDocument, _document) &&
        _tryApplyScalarEdit(hint, next)) {
      _documentVersion.value++;
      if (_selection.hasSelection) _selectionVersion.value++;
      notifyListeners();
      return;
    }
    _installPresentedDocument(next, resetView: reset);
  }

  /// Applies a proven scalar value edit in place, skipping the full
  /// visibility, matching, and state revalidation of
  /// [_installPresentedDocument].
  ///
  /// Accepted only when the change is a single [JsonSetValueEdit] on a
  /// primitive row, the node count is unchanged, and the edited row keeps
  /// its id, parent, depth, path, key, index, and primitive kind. Structural
  /// edits, batches, loads, undo/redo (no hint), nested-JSON documents,
  /// active search/filter, and provisional inserts all fall back to the full
  /// path. Unaffected node instances are reused by the document
  /// editor, so only the visible reference to the edited row and the cached
  /// selection view need refreshing.
  bool _tryApplyScalarEdit(JsonDocumentChange change, JsonDocument next) {
    if (_search.isFiltered || _search.filterToMatches) return false;
    if (next.parseNestedJsonStrings || _document.parseNestedJsonStrings) {
      return false;
    }
    if (change.source != JsonChangeSource.edit) return false;
    final edit = change.edit;
    if (edit is! JsonSetValueEdit) return false;
    if (next.length != _document.length) return false;
    // Ids are stable across edits, so [JsonNodeId.index] is not the row's
    // flat index after an earlier structural edit. Resolve both documents by
    // id instead of assuming ids equal positions.
    final before = _document.nodeById(edit.targetId);
    final after = next.nodeById(edit.targetId);
    if (before == null || after == null) return false;
    final index = before.flatIndex;
    if (index < 0 || index >= next.length) return false;
    if (!identical(_document.nodes[index], before)) return false;
    if (after.flatIndex != index) return false;
    if (!identical(next.nodes[index], after)) return false;
    if (before.isCollection || after.isCollection) return false;
    if (before.isClosingBracket || after.isClosingBracket) return false;
    if (before.parentId != after.parentId ||
        before.depth != after.depth ||
        before.path != after.path ||
        before.key != after.key ||
        before.arrayIndex != after.arrayIndex) {
      return false;
    }

    final row = _visibleRowAt(index);
    _document = next;
    _allNodesView = null;
    _visibleNodesView = null;
    _selectedNodesView = null;
    _matchIndicesView = null;
    _treeGuideSource = null;
    _treeGuideFlags = null;
    _expansion.replaceDocument(next);
    _selection.replaceDocument(next);
    _search.replaceDocumentForEdit(next, index);
    if (row < _visibleNodes.length && _visibleNodes[row].id == edit.targetId) {
      _visibleNodes[row] = after;
    }
    if (_chunked[after.parentId]?.children case final siblings?) {
      siblings[_positionOf(after, siblings)] = after;
    }
    _lastScalarEdit = (
      nodeId: edit.targetId,
      previousToken: _presentationToken,
    );
    _presentationToken = Object();
    return true;
  }

  /// Forwards a core metadata-only change (dirty/history/schema).
  ///
  /// The presented document is unchanged, but session listeners must still
  /// fire so dirty badges and diagnostics views update.
  void _onCoreMetadataChanged() {
    if (_disposed) return;
    _documentVersion.value++;
    notifyListeners();
  }

  /// Detaches this engine from its core without disposing it.
  ///
  /// Called when the core's owner is disposed first, and by [dispose].
  @internal
  void detachFromCore() {
    if (_detachedFromCore) return;
    _detachedFromCore = true;
    _core.documentListenable.removeListener(_onCoreDocumentChanged);
    _core.metadataListenable.removeListener(_onCoreMetadataChanged);
    _core.unregisterProvisionalDiscarder(this);
  }

  /// Whether a provisional insert is currently installed (uncommitted).
  @internal
  bool get hasProvisionalInsert => _provisionalBaseDocument != null;

  /// Limits remembered from the last load (delegates to the core).
  @internal
  int get rememberedMaxDepth => _core.rememberedMaxDepth;

  /// Limits remembered from the last load (delegates to the core).
  @internal
  int get rememberedMaxNodes => _core.rememberedMaxNodes;

  /// Collapses very large collections so a pathological document cannot
  /// flood the viewport when a document is first presented.
  void _applyChunkGuardrail() {
    final size = _chunkSize;
    if (size == null) return;
    for (final node in _document.nodes) {
      if ((node.isObject || node.isArray) && node.childCount >= 2 * size) {
        _expansion.setExpanded(node, false);
      }
    }
  }

  /// Installs [next] as the presented document and synchronizes view state.
  ///
  /// With [resetView] (a fresh load generation) expansion, selection,
  /// search, chunk slices, the reveal request, diagnostics cursor, and the
  /// editing target all reset. Otherwise they are preserved by stable node
  /// id like an ordinary edit, and the editing target is cleared only when
  /// its node no longer exists.
  void _installPresentedDocument(JsonDocument next, {required bool resetView}) {
    _lastScalarEdit = null;
    _presentationToken = Object();
    final selectionCountBefore = _selection.count;
    final anchorBefore = _selection.anchor;

    _document = next;
    _allNodesView = null;
    _visibleNodesView = null;
    _selectedNodesView = null;
    _matchIndicesView = null;
    _treeGuideSource = null;
    _treeGuideFlags = null;
    _chunked.clear();

    if (resetView) {
      _searchDebounce?.cancel();
      _searchDebounce = null;
      _editingTarget.value = null;
      _expandedChunks.clear();
      _chunksBeforeSearch = null;
      _expansion.setDocument(next);
      _selection.setDocument(next);
      // A pending reveal from the previous document must never scroll to a
      // node with the same id in the new one. The counter stays monotonic
      // so existing listeners still receive subsequent reveals.
      _reveal.value = null;
      _search.setDocument(next);
      _search.setMatcher(_buildMatcher());
      _applyChunkGuardrail();
      _currentDiagnosticId = null;
    } else {
      _expansion.updateDocument(next);
      _selection.updateDocument(next);
      _search.updateDocument(next);
      final target = _editingTarget.value;
      if (target != null && next.nodeById(target.nodeId) == null) {
        _editingTarget.value = null;
      }
      final current = _currentDiagnosticId;
      if (current != null && next.nodeById(current) == null) {
        _currentDiagnosticId = null;
      }
    }
    _recompute();

    _documentVersion.value++;
    _expansionVersion.value++;
    // A selected node can change value, key, or path without changing the
    // selection count or anchor, so refresh whenever a selection exists.
    if (_selection.hasSelection ||
        _selection.count != selectionCountBefore ||
        _selection.anchor != anchorBefore) {
      _selectionVersion.value++;
    }
    if (_search.isFiltered) _searchVersion.value++;
    notifyListeners();
  }

  /// All nodes as a cached unmodifiable view.
  List<JsonNode> get allNodes =>
      _allNodesView ??= UnmodifiableListView(_document.nodes);

  /// Currently visible nodes as a cached unmodifiable view.
  List<JsonNode> get visibleNodes =>
      _visibleNodesView ??= UnmodifiableListView(_visibleNodes);

  /// Whether closing-bracket rows are structurally present.
  @internal
  bool get showBrackets => _format.showBrackets;

  /// Sets whether closing-bracket rows are shown.
  ///
  /// This recomputes visibility and notifies; callers should only change it
  /// when the value actually changes and never from a build method.
  @internal
  set showBrackets(bool value) {
    updatePresentation(format: _format.copyWith(showBrackets: value));
  }

  SearchMatcher _buildMatcher() => SearchMatcher(
    strings: _strings,
    showBrackets: _format.showBrackets,
    showArrayIndices: _format.showArrayIndices,
    quoteKeys: _format.quoteKeys,
    keyValueSeparator: _format.keyValueSeparator,
  );

  /// Updates presentation options that affect search text or closing rows.
  ///
  /// The widget calls this from a post-frame callback when resolved style or
  /// localized strings change. New settings are retained so later document
  /// loads do not revert to defaults.
  @internal
  void updatePresentation({
    JsonEditorStrings? strings,
    JsonTreeFormat? format,
  }) {
    final nextStrings = strings ?? _strings;
    final nextFormat = format ?? _format;

    final bracketsChanged = nextFormat.showBrackets != _format.showBrackets;
    // Chunk rows hold their label.
    final labelsChanged = _chunkSize != null && nextStrings != _strings;
    final matcherChanged = nextStrings != _strings || nextFormat != _format;

    if (!bracketsChanged && !matcherChanged) return;

    _strings = nextStrings;
    _format = nextFormat;

    _search.setMatcher(_buildMatcher());

    if (bracketsChanged) {
      if (_search.isFiltered) _updateMatchesAndPaths();
      _updateVisibleNodes();
      _expansionVersion.value++;
      notifyListeners();
      return;
    }

    if (_search.isFiltered || labelsChanged) {
      if (_search.isFiltered) {
        _updateMatchesAndPaths();
        _searchVersion.value++;
      }
      if (labelsChanged) _chunked.clear();
      _updateVisibleNodes();
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------
  // Visibility
  // ---------------------------------------------------------------------

  void _recompute() {
    // Visibility depends on the current expansion state, so publish it before
    // matching (which may expand ancestors) and build the visible rows last.
    _search.isExpandedForVisible = isExpanded;
    if (_search.isFiltered) _updateMatchesAndPaths();
    // _updateVisibleNodes recomputes visible matches itself.
    _updateVisibleNodes();
    _visibleNodesView = null;
    _matchIndicesView = null;
  }

  /// Whether [node] is a closing-bracket row that must not be rendered.
  ///
  /// Closing rows are hidden when brackets are disabled, and the synthetic
  /// closing row of a nested-JSON string is always hidden: the string node
  /// itself is the opener, and its contents are expanded inline. Every
  /// visibility path (full traversal, splice, and chunked traversal) must
  /// agree on this predicate or toggling can resurrect a blank row.
  bool _isHiddenBracket(JsonNode node) =>
      node.isClosingBracket && (!_format.showBrackets || node.hasNestedJson);

  int _visibilityRecomputations = 0;
  int _lastTraversalVisits = 0;

  /// Document rows visited by the last full visibility traversal.
  ///
  /// Internal test/benchmark hook: collapsed subtrees are skipped, so this
  /// stays far below the document length when a large branch is collapsed.
  @internal
  int get lastTraversalVisits => _lastTraversalVisits;

  /// How many times visible rows were fully recomputed.
  ///
  /// Internal test/benchmark hook: a proven scalar edit must not increment
  /// it, while structural edits and filter changes do.
  @internal
  int get visibilityRecomputations => _visibilityRecomputations;

  void _updateVisibleNodes() {
    _visibilityRecomputations++;
    if (_chunkSize != null &&
        !(_search.filterToMatches && _search.isFiltered)) {
      _updateVisibleNodesChunked();
      return;
    }
    final visible = <JsonNode>[];
    final collapsedDepths = <int>[];
    final nodes = _document.nodes;
    var i = 0;
    var visits = 0;
    while (i < nodes.length) {
      visits++;
      final node = nodes[i];
      final visibleByExpansion = collapsedDepths.isEmpty;
      final filterVisible =
          !_search.filterToMatches ||
          !_search.isFiltered ||
          _search.matchPathIds.contains(node.id);
      if (visibleByExpansion && filterVisible) {
        if (!_isHiddenBracket(node)) visible.add(node);
      }
      if (node.isCollection && _expansion.isCollapsed(node)) {
        // The collapsed opener is visible but every descendant is not:
        // skip straight past the closing row instead of visiting each
        // hidden node. Fall back to depth tracking if the index is
        // unusable.
        final end = node.subtreeEndIndex;
        if (end > i && end < nodes.length) {
          i = end + 1;
          continue;
        }
        collapsedDepths.add(node.depth);
      } else if (node.isClosingBracket &&
          collapsedDepths.isNotEmpty &&
          collapsedDepths.last == node.depth) {
        collapsedDepths.removeLast();
      }
      i++;
    }
    _lastTraversalVisits = visits;
    _visibleNodes = visible;
    _visibleNodesView = null;
    _search.recomputeVisibleMatches(_visibleNodes);
    _matchIndicesView = null;
  }

  /// Key identifying one chunk slice of [parentId] starting at [start].
  static String _chunkKey(JsonNodeId parentId, int start) =>
      '${parentId.index}:$start';

  /// Whether the synthetic range row [node] is expanded.
  bool _isChunkExpanded(JsonNode node) =>
      node.isRangeChunk &&
      node.parentId != null &&
      node.rangeStart != null &&
      _expandedChunks.contains(_chunkKey(node.parentId!, node.rangeStart!));

  /// Whether [node] renders as chunk rows when expanded.
  bool _isChunkable(JsonNode node) {
    final size = _chunkSize;
    return size != null &&
        (node.isObject || node.isArray) &&
        node.childCount > size;
  }

  /// The children of the chunkable collection [parent] and its chunk rows.
  _ChunkedCollection _chunkedOf(JsonNode parent) =>
      _chunked.putIfAbsent(parent.id, () {
        final children = _document.childrenOf(parent).toList(growable: false);
        return (
          children: children,
          chunks: [
            for (var start = 0; start < children.length; start += _chunkSize!)
              _makeChunkNode(
                parent,
                children[start],
                children[math.min(start + _chunkSize!, children.length) - 1],
                start,
                math.min(_chunkSize!, children.length - start),
              ),
          ],
        );
      });

  /// Position of [child] in [children], which are in document order.
  static int _positionOf(JsonNode child, List<JsonNode> children) {
    var low = 0;
    var high = children.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (children[mid].flatIndex < child.flatIndex) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  /// Distance between the ids for the chunk rows of two collections.
  static const _chunkIdStride = 1000003;

  /// Builds a synthetic range row for the slice `[start .. start + count - 1]`
  /// of [parent].
  JsonNode _makeChunkNode(
    JsonNode parent,
    JsonNode firstChild,
    JsonNode lastChild,
    int start,
    int count,
  ) {
    final end = start + count - 1;
    return JsonNode.rangeChunk(
      // Negative, document-independent ids: chunk rows never collide with
      // real node ids and fail `nodeById` lookups by construction.
      id: JsonNodeId(-1 - (parent.id.index * _chunkIdStride + start)),
      flatIndex: firstChild.flatIndex,
      arrayIndex: parent.isArray ? start : null,
      kind: parent.kind,
      value: null,
      depth: parent.depth + 1,
      path: parent.path,
      parentId: parent.id,
      childCount: count,
      subtreeEndIndex: lastChild.isCollection
          ? lastChild.subtreeEndIndex
          : lastChild.flatIndex,
      hasNextSibling: lastChild.hasNextSibling,
      ancestorGuideMask: firstChild.ancestorGuideMask,
      rangeStart: start,
      rangeEnd: end,
      rangeLabel: _strings.chunkRangeLabel(
        isObject: parent.isObject,
        start: start,
        end: end,
        firstKey: firstChild.key,
        lastKey: lastChild.key,
      ),
    );
  }

  /// Visible-row computation with chunked range rows (see [chunkSize]).
  ///
  /// Iterative walk with an explicit stack: real collections push an exit
  /// marker (for their closing row) and their children; chunkable
  /// collections instead push one visit per slice, and visiting a chunk
  /// row reveals its slice when expanded. Closing rows of nested-JSON
  /// strings are never emitted.
  void _updateVisibleNodesChunked() {
    final visible = <JsonNode>[];
    final root = _document.root;
    if (root == null) {
      _visibleNodes = visible;
      _visibleNodesView = null;
      _search.recomputeVisibleMatches(_visibleNodes);
      _matchIndicesView = null;
      return;
    }
    final stack = <({JsonNode node, bool exit})>[(node: root, exit: false)];
    while (stack.isNotEmpty) {
      final item = stack.removeLast();
      final node = item.node;
      if (item.exit) {
        final end = node.subtreeEndIndex;
        if (end >= node.flatIndex && end < _document.length) {
          final closing = _document.nodes[end];
          if (closing.isClosingBracket && !_isHiddenBracket(closing)) {
            visible.add(closing);
          }
        }
        continue;
      }
      visible.add(node);
      if (node.isRangeChunk) {
        continue;
      }
      if (!node.isCollection || _expansion.isCollapsed(node)) continue;
      stack.add((node: node, exit: true));
      if (!_isChunkable(node)) {
        final children = _document.childrenOf(node).toList();
        for (var i = children.length - 1; i >= 0; i--) {
          stack.add((node: children[i], exit: false));
        }
      } else {
        final (:children, :chunks) = _chunkedOf(node);
        for (final chunk in chunks.reversed) {
          if (_isChunkExpanded(chunk)) {
            for (var i = chunk.rangeEnd!; i >= chunk.rangeStart!; i--) {
              stack.add((node: children[i], exit: false));
            }
          }
          stack.add((node: chunk, exit: false));
        }
      }
    }
    _visibleNodes = visible;
    _visibleNodesView = null;
    _search.recomputeVisibleMatches(_visibleNodes);
    _matchIndicesView = null;
  }

  /// Expands every chunk slice on the path to [node] so it becomes visible.
  bool _expandChunksOnPath(JsonNode node) {
    final size = _chunkSize;
    if (size == null) return false;
    var changed = false;
    var child = node;
    var parent = _document.parentOf(child);
    while (parent != null) {
      if (_isChunkable(parent)) {
        final position =
            child.arrayIndex ?? _positionOf(child, _chunkedOf(parent).children);
        final key = _chunkKey(parent.id, (position ~/ size) * size);
        if (_expandedChunks.add(key)) changed = true;
      }
      child = parent;
      parent = _document.parentOf(parent);
    }
    return changed;
  }

  void _updateMatchesAndPaths() {
    final changed = _search.updateMatchesAndPaths(
      _document,
      isExpanded: isExpanded,
      setExpanded: (node) => _expansion.setExpanded(node, true),
      openMatches: _chunkSize == null ? null : _expandChunksWithMatches,
    );
    if (changed) _expansionVersion.value++;
  }

  /// Expands the chunk slices of [parent] that hold a match.
  bool _expandChunksWithMatches(
    JsonNode parent,
    bool Function(JsonNode child) hasMatch,
  ) {
    if (!_isChunkable(parent)) return false;
    final (:children, :chunks) = _chunkedOf(parent);
    var changed = false;
    for (final chunk in chunks) {
      final start = chunk.rangeStart!;
      if (children.getRange(start, chunk.rangeEnd! + 1).any(hasMatch) &&
          _expandedChunks.add(_chunkKey(parent.id, start))) {
        changed = true;
      }
    }
    return changed;
  }

  /// First visible row at or after [flatIndex] that is not a chunk row.
  int _visibleRowAt(int flatIndex) {
    var low = 0;
    var high = _visibleNodes.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_visibleNodes[mid].flatIndex < flatIndex) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    // A chunk row has the flat index of its first child and comes before it.
    if (low < _visibleNodes.length && _visibleNodes[low].isRangeChunk) low++;
    return low;
  }

  /// Index of [node] in [visibleNodes], or `-1` when hidden.
  int visibleIndexOf(JsonNode node) {
    final row = _visibleRowAt(node.flatIndex);
    if (node.isRangeChunk) {
      // Chunk rows are rebuilt with the visible rows, so go by the id.
      return row > 0 && _visibleNodes[row - 1].id == node.id ? row - 1 : -1;
    }
    return row < _visibleNodes.length && identical(_visibleNodes[row], node)
        ? row
        : -1;
  }

  /// The node with [id], or the chunk row that has it.
  @internal
  JsonNode? rowById(JsonNodeId id) {
    if (id.index >= 0) return _document.nodeById(id);
    final position = -1 - id.index;
    final chunks = _chunked[JsonNodeId(position ~/ _chunkIdStride)]?.chunks;
    if (chunks == null) return null;
    final slice = position % _chunkIdStride ~/ _chunkSize!;
    return slice < chunks.length && chunks[slice].id == id
        ? chunks[slice]
        : null;
  }

  /// The closest visible row around [row]: the chunk row that it is in, its
  /// parent, or one further out.
  @internal
  JsonNode? visibleRowAround(JsonNode row) {
    var child = row;
    var parent = _document.parentOf(child);
    while (parent != null) {
      if (!child.isRangeChunk && _isChunkable(parent)) {
        final (:children, :chunks) = _chunkedOf(parent);
        final chunk =
            chunks[(child.arrayIndex ?? _positionOf(child, children)) ~/
                _chunkSize!];
        if (visibleIndexOf(chunk) >= 0) return chunk;
      }
      if (visibleIndexOf(parent) >= 0) return parent;
      child = parent;
      parent = _document.parentOf(parent);
    }
    return null;
  }

  /// Whether [node] is a chunk row on screen or a node of this document.
  bool _isCurrentRow(JsonNode node) =>
      node.isRangeChunk ? visibleIndexOf(node) >= 0 : _isCurrentNode(node);

  /// Index in [visibleNodes] of the last visible row inside [node]'s subtree.
  ///
  /// Returns the closing bracket when it is visible, otherwise the deepest
  /// visible descendant. Binary search over the id-sorted visible rows keeps
  /// this O(log n), so sticky-parent computation stays cheap per scroll frame.
  @internal
  int lastVisibleIndexOfSubtree(JsonNode node) {
    final end = node.isCollection && node.subtreeEndIndex >= node.flatIndex
        ? node.subtreeEndIndex
        : node.flatIndex;
    var low = 0;
    var high = _visibleNodes.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_visibleNodes[mid].flatIndex <= end) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low - 1;
  }

  /// Returns per-column continuation flags for the visible row at
  /// [visibleIndex] when rendering folder-tree guides without closing
  /// brackets.
  ///
  /// Outside filter-to-matches mode this reads precomputed flags from [JsonNode] in
  /// O(depth). When filter-to-matches mode hides non-matching siblings, continuation flags
  /// are computed lazily once from [visibleNodes] so filtered-out branches never
  /// leave dangling vertical lines.
  @internal
  List<bool> treeGuideFlagsAt(int visibleIndex) {
    if (visibleIndex < 0 || visibleIndex >= _visibleNodes.length) {
      return const [];
    }
    final node = _visibleNodes[visibleIndex];
    if (node.depth == 0) return const [];
    if (!_search.isFiltered || !_search.filterToMatches) {
      final flags = List<bool>.filled(node.depth, false);
      for (var column = 0; column < node.depth; column++) {
        flags[column] = node.guideContinuesAt(column);
      }
      if (!node.isClosingBracket) {
        flags[node.depth - 1] = node.hasNextSibling;
      }
      return flags;
    }
    if (!identical(_treeGuideSource, _visibleNodes) ||
        _treeGuideFlags == null) {
      _treeGuideSource = _visibleNodes;
      _treeGuideFlags = _computeVisibleTreeGuides(_visibleNodes);
    }
    return _treeGuideFlags![visibleIndex];
  }

  static List<List<bool>> _computeVisibleTreeGuides(List<JsonNode> nodes) {
    final result = List<List<bool>>.filled(nodes.length, const []);
    final activeDepths = <int>{};
    for (var i = nodes.length - 1; i >= 0; i--) {
      final node = nodes[i];
      final depth = node.depth;
      if (depth > 0) {
        final flags = List<bool>.filled(depth, false);
        for (var col = 0; col < depth; col++) {
          flags[col] = activeDepths.contains(col + 1);
        }
        result[i] = flags;
      }
      activeDepths.removeWhere((d) => d > depth);
      if (depth > 0 && !node.isClosingBracket) {
        activeDepths.add(depth);
      }
    }
    return result;
  }

  // ---------------------------------------------------------------------
  // Expansion
  // ---------------------------------------------------------------------

  /// Whether every collection is expanded.
  bool get areAllExpanded => _expansion.areAllExpanded;

  /// Whether every collection is collapsed.
  bool get areAllCollapsed => _expansion.areAllCollapsed;

  /// Whether [node] is an expanded collection.
  ///
  /// Synthetic chunk rows report their slice expansion instead.
  bool isExpanded(JsonNode node) =>
      node.isRangeChunk ? _isChunkExpanded(node) : _expansion.isExpanded(node);

  /// Returns the node with [id], or `null`.
  JsonNode? nodeById(JsonNodeId id) => _document.nodeById(id);

  /// Whether [node] belongs to the currently installed document.
  ///
  /// Node ids are document-local, so an old `JsonNode` must never mutate the
  /// node with the same id in a newly loaded document.
  bool _isCurrentNode(JsonNode node) =>
      identical(_document.nodeById(node.id), node);

  /// Sets a collection's expansion state.
  void setExpanded(JsonNode node, bool expanded) {
    if (node.isRangeChunk) {
      if (node.parentId == null || node.rangeStart == null) return;
      final key = _chunkKey(node.parentId!, node.rangeStart!);
      final changed = expanded
          ? _expandedChunks.add(key)
          : _expandedChunks.remove(key);
      if (!changed) return;
      _expansionVersion.value++;
      _updateVisibleNodes();
      notifyListeners();
      return;
    }
    if (!_isCurrentNode(node)) return;
    if (!_expansion.setExpanded(node, expanded)) return;
    _expansionVersion.value++;
    if (_search.isFiltered) _search.invalidateCollectionCache(node);
    if (_canSplice && _trySplice(node, expanded)) {
      notifyListeners();
      return;
    }
    _updateVisibleNodes();
    notifyListeners();
  }

  bool get _canSplice =>
      !_search.isFiltered && !_search.filterToMatches && _chunkSize == null;

  bool _trySplice(JsonNode node, bool expanded) {
    final start = node.flatIndex;
    final end = node.subtreeEndIndex;
    if (start < 0 || end < start || end >= _document.length) return false;
    final visibleIndex = visibleIndexOf(node);
    if (visibleIndex < 0) return false;

    if (!expanded) {
      final from = lastVisibleIndexOfSubtree(node) + 1;
      if (from > visibleIndex + 1) {
        _visibleNodes.removeRange(visibleIndex + 1, from);
      }
    } else {
      final descendants = <JsonNode>[];
      final nodes = _document.nodes;
      var i = start + 1;
      while (i <= end) {
        final candidate = nodes[i];
        if (!_isHiddenBracket(candidate)) {
          descendants.add(candidate);
        }
        if (candidate.isCollection && _expansion.isCollapsed(candidate)) {
          final subEnd = candidate.subtreeEndIndex;
          if (subEnd >= i && subEnd <= end) {
            i = subEnd + 1;
            continue;
          }
          final collapsedDepth = candidate.depth;
          i++;
          while (i <= end && nodes[i].depth > collapsedDepth) {
            i++;
          }
          continue;
        }
        i++;
      }
      _visibleNodes.insertAll(visibleIndex + 1, descendants);
    }
    _visibleNodesView = null;
    if (_search.isFiltered) {
      _search.recomputeVisibleMatches(_visibleNodes);
      _matchIndicesView = null;
    }
    return true;
  }

  /// Toggles a collection's expansion state.
  void toggleExpanded(JsonNode node) {
    if (node.isRangeChunk) {
      setExpanded(node, !isExpanded(node));
      return;
    }
    if (!_isCurrentNode(node)) return;
    setExpanded(node, !isExpanded(node));
  }

  /// Expands every collection.
  void expandAll() {
    _expansion.expandAll();
    final size = _chunkSize;
    if (size != null) {
      for (final node in _document.nodes) {
        if (_isChunkable(node)) {
          for (var start = 0; start < node.childCount; start += size) {
            _expandedChunks.add(_chunkKey(node.id, start));
          }
        }
      }
    }
    _expansionVersion.value++;
    if (_search.isFiltered) _search.invalidateCollectionCache();
    _updateVisibleNodes();
    notifyListeners();
  }

  /// Collapses every collection.
  void collapseAll() {
    _expansion.collapseAll();
    _expandedChunks.clear();
    _expansionVersion.value++;
    if (_search.isFiltered) _search.invalidateCollectionCache();
    _updateVisibleNodes();
    notifyListeners();
  }

  /// Toggles between all-expanded and all-collapsed.
  void toggleExpandAll() => areAllExpanded ? collapseAll() : expandAll();

  /// Expands [root] and all its descendants.
  void expandSubtree(JsonNode root) => _setSubtree(root, true);

  /// Collapses [root] and all its descendants.
  void collapseSubtree(JsonNode root) => _setSubtree(root, false);

  void _setSubtree(JsonNode root, bool expanded) {
    if (!_isCurrentNode(root)) return;
    final wasCollapsed = _expansion.isCollapsed(root);
    _expansion.setSubtree(root, expanded);
    _expansionVersion.value++;
    if (_search.isFiltered) _search.invalidateCollectionCache();
    if (_canSplice &&
        (!expanded || wasCollapsed) &&
        _trySplice(root, expanded)) {
      notifyListeners();
      return;
    }
    _updateVisibleNodes();
    notifyListeners();
  }

  /// Collapses all collections at or deeper than [depth].
  void collapseToDepth(int depth) {
    _expansion.collapseToDepth(depth);
    _expandedChunks.clear();
    _expansionVersion.value++;
    if (_search.isFiltered) _search.invalidateCollectionCache();
    _updateVisibleNodes();
    notifyListeners();
  }

  /// Expands every ancestor of [node], and the chunk slices it is in.
  void expandAncestors(JsonNode node) {
    if (!_isCurrentNode(node)) return;
    final changedAncestors = _expansion.expandAncestors(node);
    if (!_expandChunksOnPath(node) && !changedAncestors) return;
    _expansionVersion.value++;
    if (_search.isFiltered) _search.invalidateCollectionCache();
    _updateVisibleNodes();
    notifyListeners();
  }

  /// Expands ancestors of [node] and requests that the tree reveal it.
  ///
  /// Every call schedules a scroll-into-view request, even when the same node
  /// is revealed twice. If an active search hides the node (notably in filter-to-matches
  /// mode), the search is cleared and expansion restored first.
  ///
  /// With [focus], the row also takes the keyboard focus.
  void revealNode(JsonNode node, {bool focus = true}) {
    if (!_isCurrentNode(node)) return;
    var clearedSearch = false;
    if (_search.isFiltered && visibleIndexOf(node) < 0) {
      _searchDebounce?.cancel();
      _searchDebounce = null;
      final shouldRestore = _search.clearFilter();
      if (shouldRestore) _restoreSavedExpansion();
      clearedSearch = true;
    }
    final changedAncestors = _expansion.expandAncestors(node);
    final changedChunks = _expandChunksOnPath(node);
    if (clearedSearch ||
        changedAncestors ||
        changedChunks ||
        visibleIndexOf(node) < 0) {
      if (changedAncestors || changedChunks || clearedSearch) {
        _expansionVersion.value++;
      }
      if (clearedSearch) _searchVersion.value++;
      if (_search.isFiltered) _search.invalidateCollectionCache();
      _updateVisibleNodes();
    }
    _revealTakesFocus = focus;
    _reveal.value = node.id;
    _revealVersion.value++;
    notifyListeners();
  }

  /// Whether the pending [revealNode] asked for the keyboard focus.
  bool get revealTakesFocus => _revealTakesFocus;
  bool _revealTakesFocus = true;

  /// Consumes the pending reveal request.
  @internal
  JsonNodeId? takeRevealId() {
    final id = _reveal.value;
    _reveal.value = null;
    _revealTakesFocus = true;
    return id;
  }

  /// Evaluates a JSONPath expression against the current document.
  List<JsonNode> queryJsonPath(String expression) =>
      _document.queryJsonPath(expression);

  /// Returns the first JSONPath match, or `null`.
  JsonNode? queryFirstJsonPath(String expression) {
    final matches = queryJsonPath(expression);
    return matches.isEmpty ? null : matches.first;
  }

  /// Reveals the first JSONPath match.
  bool revealJsonPath(String expression) {
    final node = queryFirstJsonPath(expression);
    if (node == null) return false;
    revealNode(node);
    return true;
  }

  /// Returns the node at [path] in the current document, or `null`.
  ///
  /// See [JsonDocument.nodeAtPath] for segment semantics.
  JsonNode? nodeAtPath(Iterable<Object> path) => _document.nodeAtPath(path);

  /// Reveals the node at [path], expanding its ancestors first.
  ///
  /// Returns `false` without side effects when the path does not resolve.
  /// This is the escape-free counterpart to [revealJsonPath]:
  /// `revealPath(['items', 50, 'id'])`.
  bool revealPath(Iterable<Object> path) {
    final node = _document.nodeAtPath(path);
    if (node == null) return false;
    revealNode(node);
    return true;
  }

  // ---------------------------------------------------------------------
  // Selection
  // ---------------------------------------------------------------------

  /// Whether at least one node is selected.
  bool get hasSelection => _selection.hasSelection;

  /// Number of top-level selected nodes in canonical form.
  ///
  /// Because selecting a parent collection selects its entire subtree under one
  /// canonical root, descendants of a selected ancestor are not double-counted.
  int get selectionCount => _selection.count;

  /// The shift-range anchor id, or `null` when no anchor is set.
  ///
  /// Widgets use this to decide whether a Shift+navigation must first record
  /// the origin row before extending the range.
  @internal
  JsonNodeId? get selectionAnchor => _selection.anchor;

  /// Top-level selected nodes in flat order, as a cached unmodifiable view.
  ///
  /// Maintaining canonical non-overlapping roots ensures [encodeSelection]
  /// never duplicates descendants inside an already-selected parent collection.
  /// Sorting the selected ids by their document index is O(K log K) instead
  /// of scanning every node in the document for each selection.
  List<JsonNode> get selectedNodes {
    final cached = _selectedNodesView;
    if (cached != null) return cached;
    final sorted = _selection.selectedIds.toList()
      ..sort((a, b) {
        final ai = _document.nodeById(a)?.flatIndex ?? -1;
        final bi = _document.nodeById(b)?.flatIndex ?? -1;
        return ai.compareTo(bi);
      });
    final nodes = sorted
        .map((id) => _document.nodeById(id))
        .whereType<JsonNode>()
        .toList();
    return _selectedNodesView = UnmodifiableListView(nodes);
  }

  /// Whether [node] is selected (either directly or via a selected ancestor).
  bool isSelected(JsonNode node) => _selection.isSelected(node);

  /// Whether [node] is an unselected collection with at least one selected
  /// descendant.
  bool isPartiallySelected(JsonNode node) =>
      _selection.isPartiallySelected(node);

  /// Whether [node]'s rendered row should appear highlighted as selected,
  /// including the closing bracket of a selected collection.
  @internal
  bool isRowVisuallySelected(JsonNode node) =>
      _selection.isVisuallySelected(node);

  /// Toggles [node]'s selection.
  void toggleSelected(JsonNode node) {
    if (!_isCurrentNode(node)) return;
    if (!_selection.toggle(node)) return;
    _selectedNodesView = null;
    _selectionVersion.value++;
    notifyListeners();
  }

  /// Sets [node]'s selection explicitly.
  void setSelected(JsonNode node, bool selected) {
    if (!_isCurrentNode(node)) return;
    if (!_selection.set(node, selected)) return;
    _selectedNodesView = null;
    _selectionVersion.value++;
    notifyListeners();
  }

  /// Clears the selection.
  void clearSelection() {
    if (!_selection.hasSelection) return;
    _selection.clear();
    _selectedNodesView = null;
    _selectionVersion.value++;
    notifyListeners();
  }

  /// Replaces the selection with every data node, or only the currently
  /// visible data nodes when [visibleOnly] is `true`.
  ///
  /// Because selection is hierarchical, selecting a collection absorbs its
  /// descendants into canonical roots. Closing-bracket rows are never selected.
  void selectAll({bool visibleOnly = true}) {
    _selection.clear();
    _selection.selectAll(visibleOnly ? _visibleNodes : _document.nodes);
    _selectedNodesView = null;
    _selectionVersion.value++;
    notifyListeners();
  }

  /// Sets the shift-range anchor.
  @internal
  void setSelectionAnchor(JsonNode? node) {
    if (node != null && !_isCurrentRow(node)) return;
    _selection.setAnchor(node);
  }

  /// Selects from the current anchor to [target] through visible rows.
  ///
  /// When [replace] is `false` (the default), prior disjoint selections outside
  /// the range are kept (`Ctrl/Cmd+Shift+click`). Pass `replace: true` to
  /// replace existing selections with the new range (`Shift+click` /
  /// `Shift+arrow`). Closing-bracket rows are always skipped, and a collapsed
  /// chunk row stands for every child in its slice.
  void selectRangeTo(JsonNode target, {bool replace = false}) {
    if (!_isCurrentRow(target)) return;
    if (_selection.selectRangeTo(target, _visibleNodes, replace: replace) ==
        0) {
      return;
    }
    _selectedNodesView = null;
    _selectionVersion.value++;
    notifyListeners();
  }

  /// Encodes [node] as JSON, optionally pretty-printed with [indent].
  String encodeNode(JsonNode node, {String? indent}) =>
      _document.encodeNode(node, indent: indent);

  /// Encodes the current selection as JSON, optionally pretty-printed with
  /// [indent].
  String encodeSelection({String? indent}) =>
      _document.encodeSelection(selectedNodes, indent: indent);

  /// Encodes a synthetic chunk row's slice as JSON.
  ///
  /// Array parents produce a JSON array of the slice values; object parents
  /// produce an object with the slice's properties. Returns an empty array
  /// or object for a chunk whose parent no longer exists.
  String encodeChunk(JsonNode chunk, {String? indent}) {
    final parentId = chunk.parentId;
    final parent = parentId == null ? null : _document.nodeById(parentId);
    if (parent == null || chunk.rangeStart == null) {
      return parent?.isObject == true ? '{}' : '[]';
    }
    final slice = _document
        .childrenOf(parent)
        .skip(chunk.rangeStart!)
        .take(chunk.childCount);
    if (parent.isObject) {
      return encodeJsonValue(<String, Object?>{
        for (final child in slice)
          child.key ?? '': _document.subtreeJsonValue(
            child,
            exactNumbers: true,
          ),
      }, indent: indent);
    }
    return encodeJsonArray(_document.nodes, slice.toList(), indent: indent);
  }

  // ---------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------

  /// Current search query.
  String get searchQuery => _search.query;

  /// Active regular expression, or `null`.
  RegExp? get searchRegExp => _search.regExp;

  /// Current search options.
  JsonSearchOptions get searchOptions => _search.options;

  /// Updates search options.
  set searchOptions(JsonSearchOptions value) {
    _search.options = value;
    if (_search.isFiltered) {
      _updateMatchesAndPaths();
      _updateVisibleNodes();
    }
    _searchVersion.value++;
    notifyListeners();
  }

  /// Invalid regular-expression error, or `null`.
  String? get searchError => _search.error;

  /// Whether a search query is active.
  bool get hasSearchQuery => _search.isFiltered;

  /// Whether rows outside match paths are hidden while searching.
  bool get filterToMatches => _search.filterToMatches;

  /// Enables or disables pruning non-matching branches while searching.
  set filterToMatches(bool value) {
    if (_search.filterToMatches == value) return;
    _search.filterToMatches = value;
    if (value && _search.isFiltered) {
      _search.ensureMatchPaths(_document, isExpanded: isExpanded);
    }
    _updateVisibleNodes();
    _searchVersion.value++;
    notifyListeners();
  }

  /// Number of visible matches.
  int get visibleMatchCount => _search.visibleMatchCount;

  /// Index of the active match among [visibleMatchIndices], or `-1` when there
  /// is no active match.
  int get currentMatchIndex => _search.currentMatchIndex;

  /// Visible indices of matching rows, as a cached unmodifiable view.
  List<int> get visibleMatchIndices =>
      _matchIndicesView ??= UnmodifiableListView(_search.visibleMatchIndices);

  /// Whether a debounced search is pending.
  @internal
  bool get hasPendingSearch => _searchDebounce?.isActive ?? false;

  /// Applies a search query after [delay].
  void searchDebounced(
    String query, {
    Duration delay = const Duration(milliseconds: 150),
    JsonSearchOptions? options,
  }) {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    if (query.isEmpty) {
      clearSearch();
      return;
    }
    if (delay <= Duration.zero) {
      search(query, options: options);
      return;
    }
    _searchDebounce = Timer(delay, () {
      _searchDebounce = null;
      search(query, options: options);
    });
  }

  /// Applies a search query immediately.
  void search(String query, {JsonSearchOptions? options}) {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    _search.captureCollapsedIds(_expansion.collapsedIds);
    if (!_search.isFiltered) _chunksBeforeSearch ??= {..._expandedChunks};
    _search.filter(query, options: options);
    if (query.isEmpty) {
      _restoreSavedExpansion();
    } else if (_chunksBeforeSearch case final chunks?) {
      // Otherwise the slices that the first letters matched stay open.
      _expandedChunks
        ..clear()
        ..addAll(chunks);
    }
    _updateMatchesAndPaths();
    _updateVisibleNodes();
    _searchVersion.value++;
    notifyListeners();
  }

  void _restoreSavedExpansion() {
    _search.restoreCollapsedIds(_expansion.restoreCollapsedIds);
    if (_chunksBeforeSearch case final chunks?) {
      _expandedChunks
        ..clear()
        ..addAll(chunks);
      _chunksBeforeSearch = null;
    }
  }

  /// Counts the steps through the matches, so the pane scrolls back to the
  /// only match when the user steps again.
  int get searchSteps => _searchSteps;
  int _searchSteps = 0;

  /// Moves to the next visible match, wrapping once. Returns `false` when
  /// there is no match.
  bool nextMatch() {
    if (_search.visibleMatchIndices.isEmpty) return false;
    _search.nextMatch();
    _searchSteps++;
    _searchVersion.value++;
    notifyListeners();
    return true;
  }

  /// Moves to the previous visible match, wrapping once. Returns `false`
  /// when there is no match.
  bool previousMatch() {
    if (_search.visibleMatchIndices.isEmpty) return false;
    _search.previousMatch();
    _searchSteps++;
    _searchVersion.value++;
    notifyListeners();
    return true;
  }

  /// Clears the active search.
  void clearSearch() {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    final shouldRestore = _search.clearFilter();
    if (shouldRestore) _restoreSavedExpansion();
    _updateVisibleNodes();
    _searchVersion.value++;
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Find & replace
  // ---------------------------------------------------------------------

  /// Replaces the active search match and advances to the next one.
  ///
  /// [replacement] is matched against raw keys and primitive values with the
  /// active search query and [searchOptions]; regex mode expands capture
  /// references. [scope] limits the work to keys, values, or both. Both a key
  /// and a value on the same node are applied as one [JsonBatchEdit], so a call
  /// is always a single undo step.
  ///
  /// [canReplace] receives each candidate node and whether the candidate is a
  /// key (`true`) or a value (`false`); returning `false` skips it. [validator]
  /// runs in addition to the controller's own validator through [applyEdit].
  ///
  /// Returns an empty result when there is no active match or nothing on it is
  /// replaceable.
  JsonTreeReplaceResult replaceCurrent(
    String replacement, {
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
    JsonEditValidator? validator,
  }) {
    final matches = _search.visibleMatchIndices;
    final matchIndex = _search.currentMatchIndex;
    if (matchIndex < 0 || matchIndex >= matches.length) {
      return const JsonTreeReplaceResult();
    }
    final visibleIndex = matches[matchIndex];
    if (visibleIndex < 0 || visibleIndex >= _visibleNodes.length) {
      return const JsonTreeReplaceResult();
    }
    final node = _visibleNodes[visibleIndex];
    final plan = buildReplacementEdits(
      document: _document,
      query: _search.query,
      replacement: replacement,
      options: _search.options,
      scope: scope,
      nodes: <JsonNode>[node],
      canReplace: canReplace,
    );
    if (plan.deniedCount > 0) {
      return JsonTreeReplaceResult(
        skippedCount: plan.skippedCount,
        deniedCount: plan.deniedCount,
      );
    }
    if (plan.isEmpty) {
      return JsonTreeReplaceResult(
        skippedCount: plan.skippedCount,
        deniedCount: plan.deniedCount,
      );
    }
    final JsonEditResult editResult;
    if (plan.edits.length == 1) {
      editResult = applyEdit(plan.edits.single, validator: validator);
    } else {
      editResult = applyEdits(plan.edits, validator: validator);
    }
    if (!editResult.applied) {
      return JsonTreeReplaceResult(
        skippedCount: plan.skippedCount + plan.edits.length,
        deniedCount: plan.deniedCount,
        editResult: editResult,
      );
    }
    _advanceAfterReplace(node.id);
    return JsonTreeReplaceResult(
      replacedCount: plan.replacedCount,
      affectedNodeCount: plan.affectedNodeCount,
      skippedCount: plan.skippedCount,
      deniedCount: plan.deniedCount,
      editResult: editResult,
    );
  }

  /// Replaces every eligible match in the document as one undo step.
  ///
  /// All collected edits are applied in a single [JsonBatchEdit], so undo
  /// restores the whole operation at once. The active search query, options,
  /// and filter mode are kept, and matches are recomputed against the edited
  /// document.
  ///
  /// See [replaceCurrent] for the meaning of [scope], [canReplace], and
  /// [validator].
  JsonTreeReplaceResult replaceAll(
    String replacement, {
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
    JsonEditValidator? validator,
  }) {
    final plan = buildReplacementEdits(
      document: _document,
      query: _search.query,
      replacement: replacement,
      options: _search.options,
      scope: scope,
      canReplace: canReplace,
    );
    if (plan.deniedCount > 0) {
      return JsonTreeReplaceResult(
        skippedCount: plan.skippedCount,
        deniedCount: plan.deniedCount,
      );
    }
    if (plan.isEmpty) {
      return JsonTreeReplaceResult(
        skippedCount: plan.skippedCount,
        deniedCount: plan.deniedCount,
      );
    }
    final result = applyEdits(plan.edits, validator: validator);
    if (!result.applied) {
      return JsonTreeReplaceResult(
        skippedCount: plan.skippedCount + plan.edits.length,
        deniedCount: plan.deniedCount,
        editResult: result,
      );
    }
    _searchVersion.value++;
    return JsonTreeReplaceResult(
      replacedCount: plan.replacedCount,
      affectedNodeCount: plan.affectedNodeCount,
      skippedCount: plan.skippedCount,
      deniedCount: plan.deniedCount,
      editResult: result,
    );
  }

  /// Whether the active match has at least one replaceable key or value.
  ///
  /// [replacement] is the text the replace action would insert, so an empty
  /// replacement that would invalidate a key is reported as not replaceable.
  bool canReplaceCurrent({
    String replacement = '',
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
  }) {
    final matches = _search.visibleMatchIndices;
    final matchIndex = _search.currentMatchIndex;
    if (matchIndex < 0 || matchIndex >= matches.length) return false;
    final visibleIndex = matches[matchIndex];
    if (visibleIndex < 0 || visibleIndex >= _visibleNodes.length) {
      return false;
    }
    return !buildReplacementEdits(
      document: _document,
      query: _search.query,
      replacement: replacement,
      options: _search.options,
      scope: scope,
      nodes: <JsonNode>[_visibleNodes[visibleIndex]],
      canReplace: canReplace,
      firstOnly: true,
    ).isEmpty;
  }

  /// Whether any match in the document is replaceable.
  ///
  /// [replacement] is the text the replace action would insert.
  bool hasReplaceableMatches({
    String replacement = '',
    JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
    bool Function(JsonNode node, bool isKey)? canReplace,
  }) => !buildReplacementEdits(
    document: _document,
    query: _search.query,
    replacement: replacement,
    options: _search.options,
    scope: scope,
    canReplace: canReplace,
    firstOnly: true,
  ).isEmpty;

  /// Moves the active match to the first match after [id], wrapping around.
  void _advanceAfterReplace(JsonNodeId id) {
    final matches = _search.visibleMatchIndices;
    if (matches.isEmpty) return;
    final position = _document.nodeById(id)?.flatIndex;
    var target = 0;
    if (position != null) {
      for (var i = 0; i < matches.length; i++) {
        final index = matches[i];
        if (index < 0 || index >= _visibleNodes.length) continue;
        if (_visibleNodes[index].flatIndex > position) {
          target = i;
          break;
        }
      }
    }
    _search.selectMatch(target);
    final index = matches[target];
    if (index < 0 || index >= _visibleNodes.length) return;
    _reveal.value = _visibleNodes[index].id;
    _revealVersion.value++;
    _searchVersion.value++;
  }

  // ---------------------------------------------------------------------
  // Editing
  // ---------------------------------------------------------------------

  /// Validator run after built-in structural validation for every edit.
  ///
  /// Owned by the core; a per-call validator passed to [applyEdit] runs
  /// after this one, so both must accept the edit for it to apply.
  // ignore: unnecessary_getters_setters
  JsonEditValidator? get validator => _core.validator;

  set validator(JsonEditValidator? value) => _core.validator = value;

  /// Called after an edit is applied, undone, or redone.
  ///
  /// Owned by the core; the callback runs once every bound session's view
  /// state is fully updated, so it can read them directly.
  // ignore: unnecessary_getters_setters
  ValueChanged<JsonDocumentChange>? get onChanged => _core.onChanged;

  set onChanged(ValueChanged<JsonDocumentChange>? value) =>
      _core.onChanged = value;

  /// Maximum undo entries retained (0 disables undo history).
  @internal
  int get historyMaxEntries => _core.maxHistoryEntries;

  /// Whether there is an edit to undo. Always `false` for read-only trees.
  bool get canUndo => _core.canUndo;

  /// Whether there is an undone edit to redo.
  bool get canRedo => _core.canRedo;

  /// Number of undoable edits.
  int get undoCount => _core.undoCount;

  /// Number of redoable edits.
  int get redoCount => _core.redoCount;

  /// Whether edits were made since the last [markClean] (or document load).
  bool get isDirty => _core.isDirty;

  /// Marks the current document as the clean baseline for [isDirty].
  ///
  /// Metadata only (handled by the core): session listeners are notified
  /// through the core metadata channel when this actually clears a dirty
  /// state, so dirty indicators update immediately.
  void markClean() => _core.markClean();

  /// Discards the undo/redo history and notifies when anything was discarded.
  ///
  /// A history that is already empty and clean is left untouched, and a
  /// controller that never applied an edit has nothing to clear.
  void clearHistory() => _core.clearHistory();

  // ---------------------------------------------------------------------
  // Editing view state
  // ---------------------------------------------------------------------

  /// The node and field currently being edited, or `null`.
  JsonTreeEditingTarget? get editingTarget => _editingTarget.value;

  /// Notifies when [editingTarget] changes.
  Listenable get editingListenable => _editingTarget;

  /// Whether an inline or modal editor is active.
  bool get isEditing => _editingTarget.value != null;

  /// Starts editing [nodeId]'s [field].
  ///
  /// Missing ids and closing-bracket rows are ignored, matching the edits the
  /// document itself accepts.
  void beginEdit(
    JsonNodeId nodeId, {
    JsonTreeEditField field = JsonTreeEditField.value,
  }) {
    final node = _document.nodeById(nodeId);
    if (node == null || node.isClosingBracket) return;
    _editingTarget.value = JsonTreeEditingTarget(nodeId: nodeId, field: field);
  }

  /// Ends the active editor and discards any provisional insert.
  void cancelEdit() {
    discardProvisionalInsert();
    _editingTarget.value = null;
  }

  /// Starts an uncommitted insert.
  ///
  /// Id of the node created by the active provisional insert, or `null`.
  @internal
  JsonNodeId? get provisionalNodeId => _provisionalNodeId;

  /// Starts an uncommitted insert.
  ///
  /// The inserted row becomes visible immediately in this pane's preview
  /// document, but nothing is recorded in the core undo history, [isDirty]
  /// is untouched, and [onChanged] is not called. Commit with
  /// [commitProvisionalInsert] or revert with [discardProvisionalInsert]. A
  /// previously active provisional insert is discarded first.
  @internal
  JsonEditResult beginProvisionalInsert(JsonInsertEdit insert) {
    discardProvisionalInsert();
    final base = _core.document;
    final minNextId = _core.nextNodeId;
    final result = base.applyEditWithMinNextId(
      insert,
      minNextId: minNextId,
      validator: _core.combinedValidatorFor(null),
      maxDepth: _core.rememberedMaxDepth,
      maxNodes: _core.rememberedMaxNodes,
    );
    if (!result.applied) return result;

    // Reserve the preview's ids in the core counter so they are never
    // reused by a later real edit, even if this preview is discarded.
    _core.reserveNextId(result.document.nextId);
    _provisionalBaseDocument = base;
    _provisionalEdit = insert;
    _provisionalNodeId = result.affectedNodeId;
    _provisionalMinNextId = minNextId;
    _installPresentedDocument(result.document, resetView: false);
    return result;
  }

  /// Commits the active provisional insert together with [followUpEdits].
  ///
  /// On success the insert (plus any follow-ups, which may target preview
  /// nodes) is applied through the core as one undo step from the
  /// pre-provisional document, and [onChanged] fires exactly once through
  /// the core. On failure the provisional row stays visible and the
  /// rejected result is returned.
  ///
  /// Throws a [StateError] when no provisional insert is active, or when
  /// the core document is no longer the provisional's base (another edit
  /// or load landed first, discarding this preview).
  @internal
  JsonEditResult commitProvisionalInsert(List<JsonEdit> followUpEdits) {
    final base = _provisionalBaseDocument;
    final insert = _provisionalEdit;
    if (base == null || insert == null) {
      throw StateError('No provisional insert is active.');
    }
    if (!identical(base, _core.document)) {
      discardProvisionalInsert();
      throw StateError('No provisional insert is active.');
    }

    final savedEdit = _provisionalEdit;
    final savedNodeId = _provisionalNodeId;
    final savedMinNextId = _provisionalMinNextId;
    // Clear the preview bookkeeping (without touching the presented
    // preview document) so the core's install notification presents the
    // committed document; restored verbatim if the core rejects.
    _clearProvisional();
    final JsonEditResult result;
    try {
      result = followUpEdits.isEmpty
          ? _core.applyEdit(
              insert,
              provisionalExcept: this,
              minNextId: savedMinNextId,
            )
          : _core.applyEdit(
              JsonBatchEdit(<JsonEdit>[insert, ...followUpEdits]),
              provisionalExcept: this,
              minNextId: savedMinNextId,
            );
    } catch (_) {
      _provisionalBaseDocument = base;
      _provisionalEdit = savedEdit;
      _provisionalNodeId = savedNodeId;
      _provisionalMinNextId = savedMinNextId;
      rethrow;
    }
    if (!result.applied) {
      _provisionalBaseDocument = base;
      _provisionalEdit = savedEdit;
      _provisionalNodeId = savedNodeId;
      _provisionalMinNextId = savedMinNextId;
      return result;
    }
    return result;
  }

  /// Reverts the active provisional insert without recording history or
  /// notifying [onChanged].
  ///
  /// Visibility and the document listeners are updated so the provisional
  /// row disappears immediately. The core document is untouched: with a
  /// single document owner there is nothing to push back or heal.
  @internal
  void discardProvisionalInsert() {
    final base = _provisionalBaseDocument;
    if (base == null) return;
    _clearProvisional();
    if (identical(_core.document, base)) {
      _installPresentedDocument(base, resetView: false);
    } else {
      // The core moved on underneath the preview (defensive; core
      // mutations discard provisionals first): present the core document.
      final reset = _core.loadGeneration != _lastCoreLoadGeneration;
      _lastCoreLoadGeneration = _core.loadGeneration;
      _installPresentedDocument(_core.document, resetView: reset);
    }
  }

  void _clearProvisional() {
    _provisionalBaseDocument = null;
    _provisionalEdit = null;
    _provisionalNodeId = null;
    _provisionalMinNextId = null;
  }

  /// Applies [edit] and returns the outcome through the shared core.
  ///
  /// Built-in structural validation runs first, then [validator] (the
  /// core's) and finally the per-call [validator], if any. [maxDepth] and
  /// [maxNodes] override the limits remembered from the last load.
  ///
  /// Rejected edits change nothing: no history entry, no notification, and
  /// no [onChanged] call. Applied edits preserve expansion, selection, and
  /// search state by stable node id, record core undo history, and notify
  /// listeners. An active provisional insert (in any session) is discarded
  /// by the core first.
  JsonEditResult applyEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) => _core.applyEdit(
    edit,
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Applies [edits] in order as one atomic batch.
  ///
  /// The batch is recorded as a single undo step and [onChanged] fires once.
  /// A rejection rolls every sub-edit back, exactly like [applyEdit].
  JsonEditResult applyEdits(
    List<JsonEdit> edits, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) => applyEdit(
    JsonBatchEdit(edits),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Validates [edit] without touching the document, history, or listeners.
  ///
  /// Runs the core's [validator] and then the per-call [validator], if
  /// any, using the limits remembered from the last load unless [maxDepth]
  /// or [maxNodes] override them. While a provisional insert is active the
  /// edit is validated against this pane's preview document, so inline
  /// drafts targeting the provisional row validate correctly.
  JsonEditValidationResult validateEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) {
    if (!hasProvisionalInsert) {
      return _core.validateEdit(
        edit,
        validator: validator,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
      );
    }
    return _document.validateEdit(
      edit,
      validator: _core.combinedValidatorFor(validator),
      maxDepth: maxDepth ?? _core.rememberedMaxDepth,
      maxNodes: maxNodes ?? _core.rememberedMaxNodes,
    );
  }

  /// Replaces [id]'s value with [value].
  JsonEditResult setValue(
    JsonNodeId id,
    Object? value, {
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonSetValueEdit(targetId: id, value: value),
    validator: validator,
  );

  /// Renames the object property [id] to [newKey].
  JsonEditResult renameKey(
    JsonNodeId id,
    String newKey, {
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonRenameKeyEdit(targetId: id, newKey: newKey),
    validator: validator,
  );

  /// Inserts [value] under [parentId].
  ///
  /// Object parents require [key]; array parents use [index] and append when
  /// it is `null`.
  JsonEditResult insert(
    JsonNodeId parentId,
    Object? value, {
    String? key,
    int? index,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonInsertEdit(parentId: parentId, value: value, key: key, index: index),
    validator: validator,
  );

  /// Removes [id] and, for collections, its whole subtree.
  JsonEditResult remove(JsonNodeId id, {JsonEditValidator? validator}) =>
      applyEdit(JsonRemoveEdit(targetId: id), validator: validator);

  /// Moves [id] under [newParentId].
  ///
  /// [index] selects the position in the new parent, without the node, and [newKey]
  /// renames an object property.
  JsonEditResult move(
    JsonNodeId id,
    JsonNodeId newParentId, {
    int? index,
    String? newKey,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonMoveEdit(
      targetId: id,
      newParentId: newParentId,
      index: index,
      newKey: newKey,
    ),
    validator: validator,
  );

  /// Duplicates [id]'s subtree immediately after it with fresh node ids.
  JsonEditResult duplicate(
    JsonNodeId id, {
    String? newKey,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonDuplicateEdit(targetId: id, newKey: newKey),
    validator: validator,
  );

  /// Changes [id]'s kind, preserving its id.
  JsonEditResult changeType(
    JsonNodeId id,
    JsonNodeKind newKind, {
    Object? initialValue,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonChangeTypeEdit(
      targetId: id,
      newKind: newKind,
      initialValue: initialValue,
    ),
    validator: validator,
  );

  /// Reorders the children of the collection [id] by key or by value.
  ///
  /// Recorded as a single undo step; child node ids are preserved.
  JsonEditResult sortChildren(
    JsonNodeId id, {
    JsonSortMode mode = JsonSortMode.byKeys,
    bool descending = false,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonSortEdit(targetId: id, mode: mode, descending: descending),
    validator: validator,
  );

  /// Replaces the whole document with the subtree at [id] as the new root.
  ///
  /// Recorded as a single undo step (undo restores the previous document).
  /// Extracting the root itself is rejected with
  /// [JsonEditErrorCode.cannotExtractRoot]. See [JsonDocument.extractSubtree].
  JsonEditResult extractSubtree(
    JsonNodeId id, {
    JsonEditValidator? validator,
  }) => _core.extractSubtree(id, validator: validator);

  /// Applies [transform] to the JSON value of every canonical match of
  /// [expression] as a single undo step.
  ///
  /// See [JsonDocument.transformJsonPath]. When nothing matches, returns an
  /// applied no-op result without recording history.
  JsonEditResult transformJsonPath(
    String expression,
    Object? Function(Object? value) transform, {
    JsonEditValidator? validator,
  }) => _core.transformJsonPath(expression, transform, validator: validator);

  /// Prunes the document to canonical matches of [expression] as a single
  /// undo step.
  ///
  /// See [JsonDocument.filterJsonPath]. When nothing matches, returns an
  /// applied no-op result without recording history.
  JsonEditResult filterJsonPath(
    String expression, {
    JsonEditValidator? validator,
  }) => _core.filterJsonPath(expression, validator: validator);

  /// Undoes the last edit. Returns `false` when there is nothing to undo.
  ///
  /// An active provisional insert is discarded first (by the core).
  bool undo() => _core.undo();

  /// Redoes the last undone edit. Returns `false` when there is nothing to redo.
  ///
  /// An active provisional insert is discarded first (by the core).
  bool redo() => _core.redo();

  /// Converts the current document back to Dart JSON values.
  Object? toJson() => _document.toJson();

  /// Encodes the current document as JSON, optionally pretty-printed.
  String encode({String? indent}) => _document.encode(indent: indent);

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    detachFromCore();
    _searchDebounce?.cancel();
    _searchDebounce = null;
    _editingTarget.dispose();
    _reveal.dispose();
    _revealVersion.dispose();
    _documentVersion.dispose();
    _expansionVersion.dispose();
    _selectionVersion.dispose();
    _searchVersion.dispose();
    _search.dispose();
    super.dispose();
  }
}

/// The children of a collection shown as chunk rows, and those rows.
typedef _ChunkedCollection = ({List<JsonNode> children, List<JsonNode> chunks});
