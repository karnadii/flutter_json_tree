import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit.dart';
import '../core/json_edit_history.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_schema.dart';
import '../core/json_tree_format.dart';
import '../core/json_tree_replace.dart';
import '../core/json_tree_search_options.dart';
import '../core/search_matcher.dart';
import '../l10n/json_tree_strings.dart';
import 'expansion_state.dart';
import 'search_state.dart';
import 'selection_state.dart';

/// Coordinates document loading, expansion, selection, and search for a
/// `JsonTree`.
///
/// The controller owns all mutable view state. It exposes a top-level
/// [ChangeNotifier] for whole-tree rebuilds plus granular listenables
/// ([documentListenable], [expansionListenable], [selectionListenable],
/// [searchListenable]) so individual widgets can rebuild only when their slice
/// changes.
///
/// A controller must not be shared by multiple trees at once; its owner
/// disposes it.
class JsonTreeEngine extends ChangeNotifier {
  /// Creates a controller with an empty document.
  ///
  /// [validator] runs after built-in structural validation for every edit
  /// applied through this controller; [onChanged] is notified after each
  /// applied edit, undo, or redo; and [maxHistoryEntries] bounds the undo
  /// history (zero disables undo while keeping change notifications).
  JsonTreeEngine({
    JsonEditorStrings? strings,
    JsonTreeFormat format = JsonTreeFormat.defaults,
    JsonEditValidator? validator,
    ValueChanged<JsonDocumentChange>? onChanged,
    int maxHistoryEntries = 100,
    int? chunkSize,
    Object? schema,
  }) : assert(maxHistoryEntries >= 0, 'maxHistoryEntries must not be negative'),
       // ignore: prefer_initializing_formals
       _schema = schema,
       assert(
         chunkSize == null || chunkSize >= 1,
         'chunkSize must be positive when set',
       ),
       _chunkSize = chunkSize,
       _strings = strings ?? JsonEditorStrings.defaults,
       _format = format,
       // ignore: prefer_initializing_formals
       _validator = validator,
       // ignore: prefer_initializing_formals
       _onChanged = onChanged,
       _history = JsonEditHistory(maxEntries: maxHistoryEntries),
       _expansion = ExpansionState(JsonDocument(const [])),
       _selection = SelectionState(),
       _search = SearchState(
         SearchMatcher(
           strings: strings ?? JsonEditorStrings.defaults,
           showBrackets: format.showBrackets,
           showArrayIndices: format.showArrayIndices,
           quoteKeys: format.quoteKeys,
           keyValueSeparator: format.keyValueSeparator,
         ),
       );

  JsonEditorStrings _strings;
  JsonTreeFormat _format;
  final ExpansionState _expansion;
  final SelectionState _selection;
  final SearchState _search;

  JsonDocument _document = JsonDocument(const []);
  List<JsonNode> _visibleNodes = const [];
  UnmodifiableListView<JsonNode>? _allNodesView;
  UnmodifiableListView<JsonNode>? _visibleNodesView;
  UnmodifiableListView<int>? _matchIndicesView;
  UnmodifiableListView<JsonNode>? _selectedNodesView;
  List<JsonNode>? _treeGuideSource;
  List<List<bool>>? _treeGuideFlags;
  int _loadGeneration = 0;
  int _loadRequestGeneration = 0;
  int _nextNodeId = 0;
  Timer? _searchDebounce;

  JsonEditValidator? _validator;
  ValueChanged<JsonDocumentChange>? _onChanged;
  JsonEditHistory _history;
  int _maxDepth = kMaxJsonDepth;
  int _maxNodes = kMaxJsonNodes;

  Object? _schema;
  List<JsonSchemaDiagnostic> _diagnostics = const [];
  Map<JsonNodeId, List<JsonSchemaDiagnostic>> _diagnosticsByNode = const {};
  int _errorCount = 0;
  int _warningCount = 0;
  JsonNodeId? _currentDiagnosticId;

  /// The JSON Schema the current document is validated against, or `null`
  /// for no validation.
  ///
  /// Decoded JSON (`Map`/`List`/scalar) or a boolean schema. Setting it
  /// revalidates the current document and notifies listeners; diagnostics
  /// are also recomputed after every applied edit, undo, and redo while a
  /// schema is set. See [validateJsonSchema] for the supported subset.
  Object? get schema => _schema;

  set schema(Object? value) {
    if (identical(value, _schema)) return;
    _schema = value;
    _currentDiagnosticId = null;
    _revalidateSchema();
    notifyListeners();
  }

  /// Problems found by validating the current document against [schema],
  /// in document order. Empty when no schema is set.
  List<JsonSchemaDiagnostic> get diagnostics => _diagnostics;

  /// Whether [diagnostics] contains at least one entry.
  bool get hasDiagnostics => _diagnostics.isNotEmpty;

  /// Number of error-severity diagnostics.
  int get errorCount => _errorCount;

  /// Number of warning-severity diagnostics.
  int get warningCount => _warningCount;

  /// Diagnostics attached to [node] (empty for chunk rows and clean nodes).
  List<JsonSchemaDiagnostic> diagnosticsForNode(JsonNode node) =>
      _diagnosticsByNode[node.id] ?? const [];

  /// The effective schema applying to [node], or `null` when no schema is
  /// set or the path crosses a combinator. Used for editor suggestions.
  Object? schemaForNode(JsonNode node) =>
      _schema == null ? null : resolveSchemaForNode(_document, node, _schema);

  void _revalidateSchema() {
    final schema = _schema;
    if (schema == null) {
      _diagnostics = const [];
      _diagnosticsByNode = const {};
      _errorCount = 0;
      _warningCount = 0;
      _currentDiagnosticId = null;
      return;
    }
    _diagnostics = validateJsonSchema(_document, schema);
    final byNode = <JsonNodeId, List<JsonSchemaDiagnostic>>{};
    var errors = 0;
    var warnings = 0;
    for (final diagnostic in _diagnostics) {
      if (diagnostic.severity == JsonSchemaDiagnosticSeverity.error) {
        errors++;
      } else {
        warnings++;
      }
      final nodeId = diagnostic.nodeId;
      if (nodeId != null) {
        (byNode[nodeId] ??= []).add(diagnostic);
      }
    }
    _diagnosticsByNode = byNode;
    _errorCount = errors;
    _warningCount = warnings;
    final current = _currentDiagnosticId;
    if (current != null && _document.nodeById(current) == null) {
      _currentDiagnosticId = null;
    }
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
      for (final d in _diagnostics)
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

  /// Chunk size for large collections, or `null` to disable chunked rows.
  ///
  /// When set (and at least 1), an expanded object or array with more
  /// children than this renders one synthetic range row per slice instead
  /// of every child; expanding a range row reveals just its slice.
  /// Collections with at least twice the chunk size start collapsed when a
  /// document is installed. Changing the size clears slice expansions.
  int? get chunkSize => _chunkSize;

  set chunkSize(int? value) {
    assert(value == null || value >= 1, 'chunkSize must be positive when set');
    final normalized = (value == null || value < 1) ? null : value;
    if (normalized == _chunkSize) return;
    _chunkSize = normalized;
    _expandedChunks.clear();
    _updateVisibleNodes();
    notifyListeners();
  }

  final ValueNotifier<JsonTreeEditingTarget?> _editingTarget =
      ValueNotifier<JsonTreeEditingTarget?>(null);
  JsonDocument? _provisionalBaseDocument;
  JsonEdit? _provisionalEdit;
  JsonNodeId? _provisionalNodeId;

  /// Invoked before a document-changing operation on this engine.
  ///
  /// Bound session engines use this hook so the owning document controller
  /// can discard other sessions' provisional inserts (and heal a stale
  /// provisional base) before the edit applies. Internal plumbing; not part
  /// of the public API.
  @internal
  void Function(JsonTreeEngine engine)? onBeforeDocumentEdit;

  void _invokeBeforeDocumentEdit() => onBeforeDocumentEdit?.call(this);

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

  /// The current parsed document.
  JsonDocument get document => _document;

  /// Counter incremented whenever a whole new document is installed.
  ///
  /// In-place edits, undo, and redo keep the value stable, so widgets can tell
  /// a fresh load (reset per-document state) from an edit (preserve it).
  @internal
  int get loadGeneration => _loadGeneration;

  /// Fires document listeners without changing the document.
  ///
  /// Used to propagate metadata-only changes (markClean, clearHistory)
  /// from a bound document engine into session engines.
  @internal
  void notifyDocumentChanged() {
    _documentVersion.value++;
    notifyListeners();
  }

  /// Shares this engine's undo history with [other].
  ///
  /// Document and session engines bound to the same document record into one
  /// history object, so undo/redo availability is identical from every pane.
  @internal
  void shareHistoryWith(JsonTreeEngine other) => _history = other._history;

  /// Whether a provisional insert is currently installed (uncommitted).
  @internal
  bool get hasProvisionalInsert => _provisionalBaseDocument != null;

  /// Limits remembered from the last load, for session synchronization.
  @internal
  int get rememberedMaxDepth => _maxDepth;

  /// Limits remembered from the last load, for session synchronization.
  @internal
  int get rememberedMaxNodes => _maxNodes;

  /// Installs [next] synchronized from a bound document/session engine.
  ///
  /// With [resetView], the document is installed as a fresh load (view state
  /// resets, matching [setDocument]); otherwise expansion, selection, and
  /// search are preserved by stable node id like an ordinary edit. History
  /// is never recorded by synchronization itself.
  @internal
  void syncDocument(
    JsonDocument next, {
    required bool resetView,
    required int maxDepth,
    required int maxNodes,
  }) {
    if (identical(next, _document)) return;
    _maxDepth = maxDepth;
    _maxNodes = maxNodes;
    if (resetView) {
      // Fresh-load install without clearing the shared history: the owning
      // document engine already cleared it for a genuine load, and a
      // session attaching after edits must not erase recorded undo steps.
      _installFreshLoad(next, clearHistory: false);
    } else {
      if (next.nextId > _nextNodeId) _nextNodeId = next.nextId;
      _installDocument(next);
    }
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

    if (_search.isFiltered) {
      _updateMatchesAndPaths();
      _updateVisibleNodes();
      _searchVersion.value++;
      notifyListeners();
    }
  }

  /// Installs a pre-parsed document.
  ///
  /// [initialExpandDepth] collapses collections at or below the given depth;
  /// level 0 shows only the root row. Installing a document resets the edit
  /// history and notifies [documentListenable].
  void setDocument(JsonDocument document, {int? initialExpandDepth}) {
    _installFreshLoad(
      document,
      initialExpandDepth: initialExpandDepth,
      clearHistory: true,
    );
  }

  /// Shared fresh-load install path for [setDocument] (which clears
  /// history) and session synchronization (which must not).
  void _installFreshLoad(
    JsonDocument document, {
    int? initialExpandDepth,
    required bool clearHistory,
  }) {
    discardProvisionalInsert();
    _editingTarget.value = null;
    _loadGeneration++;
    // Installing a document supersedes any still-running async load.
    _loadRequestGeneration++;
    _searchDebounce?.cancel();
    _searchDebounce = null;
    if (clearHistory) _history.clear();
    _document = document;
    _nextNodeId = document.nextId;
    _allNodesView = null;
    _visibleNodesView = null;
    _selectedNodesView = null;
    _matchIndicesView = null;
    _treeGuideSource = null;
    _treeGuideFlags = null;
    _expandedChunks.clear();
    _expansion.setDocument(document);
    _selection.setDocument(document);
    // A pending reveal from the previous document must never scroll to a node
    // with the same id in the new one. The counter stays monotonic so existing
    // listeners still receive subsequent reveals.
    _reveal.value = null;
    _search.setDocument(document);
    _search.setMatcher(_buildMatcher());
    if (initialExpandDepth != null) {
      _expansion.collapseToDepth(initialExpandDepth);
    }
    // Chunking guardrail: very large collections start collapsed so a
    // pathological document cannot flood the viewport on load.
    final size = _chunkSize;
    if (size != null) {
      for (final node in _document.nodes) {
        if ((node.isObject || node.isArray) && node.childCount >= 2 * size) {
          _expansion.setExpanded(node, false);
        }
      }
    }
    _recompute();
    _currentDiagnosticId = null;
    _revalidateSchema();
    _documentVersion.value++;
    notifyListeners();
  }

  /// Parses [data] synchronously and installs the resulting document.
  ///
  /// [maxDepth] bounds nesting and [maxNodes] bounds the emitted node count;
  /// both are forwarded to [JsonDocument.parse] (defaulting to
  /// [kMaxJsonDepth] and [kMaxJsonNodes]) and remembered as the defaults for
  /// later edits.
  void load(
    Object? data, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    int? initialExpandDepth,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) {
    final document = JsonDocument.parse(
      data,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
      parseNestedJsonStrings: parseNestedJsonStrings,
      nestedJsonStringMaxLength: nestedJsonStringMaxLength,
    );
    _maxDepth = maxDepth;
    _maxNodes = maxNodes;
    setDocument(document, initialExpandDepth: initialExpandDepth);
  }

  /// Parses [data] on a background isolate (main thread on the web).
  ///
  /// A generation counter discards stale results when a newer load starts
  /// before the isolate finishes. [maxDepth] and [maxNodes] are forwarded to
  /// [JsonDocument.parse] in the same way as [load] and remembered as the
  /// defaults for later edits.
  Future<void> loadAsync(
    Object? data, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    int? initialExpandDepth,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) async {
    final generation = ++_loadRequestGeneration;
    final JsonDocument document;
    if (kIsWeb) {
      document = JsonDocument.parse(
        data,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
        parseNestedJsonStrings: parseNestedJsonStrings,
        nestedJsonStringMaxLength: nestedJsonStringMaxLength,
      );
    } else {
      document = await compute(
        _parseForIsolate,
        _LoadRequest(
          data,
          maxDepth,
          maxNodes,
          parseNestedJsonStrings,
          nestedJsonStringMaxLength,
        ),
      );
    }
    if (generation != _loadRequestGeneration) return;
    _maxDepth = maxDepth;
    _maxNodes = maxNodes;
    setDocument(document, initialExpandDepth: initialExpandDepth);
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

  void _updateVisibleNodes() {
    if (_chunkSize != null &&
        !(_search.filterToMatches && _search.isFiltered)) {
      _updateVisibleNodesChunked();
      return;
    }
    final visible = <JsonNode>[];
    final collapsedDepths = <int>[];
    for (final node in _document.nodes) {
      final visibleByExpansion = collapsedDepths.isEmpty;
      final filterVisible =
          !_search.filterToMatches ||
          !_search.isFiltered ||
          _search.matchPathIds.contains(node.id);
      if (visibleByExpansion && filterVisible) {
        // Nested-JSON strings have no visible closing bracket.
        final hiddenBracket =
            node.isClosingBracket &&
            (!_format.showBrackets || node.hasNestedJson);
        if (!hiddenBracket) visible.add(node);
      }
      if (node.isCollection && _expansion.isCollapsed(node)) {
        collapsedDepths.add(node.depth);
      } else if (node.isClosingBracket &&
          collapsedDepths.isNotEmpty &&
          collapsedDepths.last == node.depth) {
        collapsedDepths.removeLast();
      }
    }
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

  /// Builds a synthetic range row for [slice] of [parent].
  JsonNode _makeChunkNode(JsonNode parent, List<JsonNode> slice, int start) {
    final end = start + slice.length - 1;
    return JsonNode(
      // Negative, document-independent ids: chunk rows never collide with
      // real node ids and fail `nodeById` lookups by construction.
      id: JsonNodeId(-1 - (parent.id.index * 1000003 + start)),
      arrayIndex: parent.isArray ? start : null,
      kind: parent.kind,
      value: null,
      depth: parent.depth + 1,
      path: parent.path,
      parentId: parent.id,
      childCount: slice.length,
      subtreeEndIndex: slice.last.isCollection
          ? slice.last.subtreeEndIndex
          : slice.last.flatIndex,
      hasNextSibling: slice.last.hasNextSibling,
      ancestorGuideMask: slice.first.ancestorGuideMask,
      rangeStart: start,
      rangeEnd: end,
      rangeLabel: _strings.chunkRangeLabel(
        isObject: parent.isObject,
        start: start,
        end: end,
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
    final size = _chunkSize!;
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
        if (_format.showBrackets && !node.hasNestedJson) {
          final end = node.subtreeEndIndex;
          if (end >= node.flatIndex && end < _document.length) {
            final closing = _document.nodes[end];
            if (closing.isClosingBracket) visible.add(closing);
          }
        }
        continue;
      }
      visible.add(node);
      if (node.isRangeChunk) {
        if (_isChunkExpanded(node)) {
          final parent = node.parentId == null
              ? null
              : _document.nodeById(node.parentId!);
          if (parent != null) {
            final slice = _document
                .childrenOf(parent)
                .skip(node.rangeStart!)
                .take(node.childCount)
                .toList();
            for (var i = slice.length - 1; i >= 0; i--) {
              stack.add((node: slice[i], exit: false));
            }
          }
        }
        continue;
      }
      if (!node.isCollection || _expansion.isCollapsed(node)) continue;
      stack.add((node: node, exit: true));
      final children = _document.childrenOf(node).toList();
      if (!_isChunkable(node)) {
        for (var i = children.length - 1; i >= 0; i--) {
          stack.add((node: children[i], exit: false));
        }
      } else {
        for (
          var start = ((children.length - 1) ~/ size) * size;
          start >= 0;
          start -= size
        ) {
          final sliceEnd = start + size > children.length
              ? children.length
              : start + size;
          stack.add((
            node: _makeChunkNode(
              node,
              children.sublist(start, sliceEnd),
              start,
            ),
            exit: false,
          ));
        }
      }
    }
    _visibleNodes = visible;
    _visibleNodesView = null;
    _search.recomputeVisibleMatches(_visibleNodes);
    _matchIndicesView = null;
  }

  /// Expands every chunk slice on the path to [node] so it becomes visible.
  void _expandChunksOnPath(JsonNode node) {
    final size = _chunkSize;
    if (size == null) return;
    var child = node;
    var parent = _document.parentOf(child);
    while (parent != null) {
      if (_isChunkable(parent)) {
        var ordinal = 0;
        var found = false;
        for (final candidate in _document.childrenOf(parent)) {
          if (identical(candidate, child)) {
            found = true;
            break;
          }
          ordinal++;
        }
        if (found) {
          _expandedChunks.add(_chunkKey(parent.id, (ordinal ~/ size) * size));
        }
      }
      child = parent;
      parent = _document.parentOf(parent);
    }
  }

  void _updateMatchesAndPaths() {
    final changed = _search.updateMatchesAndPaths(
      _document,
      isExpanded: isExpanded,
      setExpanded: (node) => _expansion.setExpanded(node, true),
    );
    if (changed) _expansionVersion.value++;
  }

  /// Index of [node] in [visibleNodes], or `-1` when hidden.
  int visibleIndexOf(JsonNode node) {
    if (_chunkSize != null) {
      // Chunk rows share their first child's flatIndex, so the binary
      // search invariant does not hold; scan by identity instead.
      for (var i = 0; i < _visibleNodes.length; i++) {
        if (identical(_visibleNodes[i], node)) return i;
      }
      return -1;
    }
    var low = 0;
    var high = _visibleNodes.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_visibleNodes[mid].flatIndex < node.flatIndex) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low < _visibleNodes.length && identical(_visibleNodes[low], node)
        ? low
        : -1;
  }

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
      var from = visibleIndex + 1;
      while (from < _visibleNodes.length &&
          _visibleNodes[from].flatIndex <= end) {
        from++;
      }
      if (from > visibleIndex + 1) {
        _visibleNodes.removeRange(visibleIndex + 1, from);
      }
    } else {
      final descendants = <JsonNode>[];
      final collapsedDepths = <int>[];
      for (var i = start + 1; i <= end; i++) {
        final candidate = _document.nodes[i];
        final isVisible = collapsedDepths.isEmpty;
        if (isVisible &&
            (_format.showBrackets || !candidate.isClosingBracket)) {
          descendants.add(candidate);
        }
        if (candidate.isCollection && _expansion.isCollapsed(candidate)) {
          collapsedDepths.add(candidate.depth);
        } else if (candidate.isClosingBracket &&
            collapsedDepths.isNotEmpty &&
            collapsedDepths.last == candidate.depth) {
          collapsedDepths.removeLast();
        }
      }
      _visibleNodes.insertAll(visibleIndex + 1, descendants);
    }
    _visibleNodesView = null;
    _search.recomputeVisibleMatches(_visibleNodes);
    _matchIndicesView = null;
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
    _expansion.setSubtree(root, expanded);
    _expansionVersion.value++;
    if (_search.isFiltered) _search.invalidateCollectionCache();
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

  /// Expands every ancestor of [node].
  void expandAncestors(JsonNode node) {
    if (!_isCurrentNode(node)) return;
    if (!_expansion.expandAncestors(node)) return;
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
  void revealNode(JsonNode node) {
    if (!_isCurrentNode(node)) return;
    if (_search.isFiltered && visibleIndexOf(node) < 0) {
      clearSearch();
    }
    expandAncestors(node);
    _expandChunksOnPath(node);
    _updateVisibleNodes();
    _reveal.value = node.id;
    _revealVersion.value++;
    notifyListeners();
  }

  /// Consumes the pending reveal request.
  @internal
  JsonNodeId? takeRevealId() {
    final id = _reveal.value;
    _reveal.value = null;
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
    if (node != null && !_isCurrentNode(node)) return;
    _selection.setAnchor(node);
  }

  /// Selects from the current anchor to [target] through visible rows.
  ///
  /// When [replace] is `false` (the default), prior disjoint selections outside
  /// the range are kept (`Ctrl/Cmd+Shift+click`). Pass `replace: true` to
  /// replace existing selections with the new range (`Shift+click` /
  /// `Shift+arrow`). Closing-bracket rows are always skipped.
  void selectRangeTo(JsonNode target, {bool replace = false}) {
    if (!_isCurrentNode(target)) return;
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
    String encode(Object? value) => indent == null
        ? jsonEncode(value)
        : JsonEncoder.withIndent(indent).convert(value);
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
      return encode(<String, Object?>{
        for (final child in slice)
          child.key ?? '': _document.subtreeJsonValue(child),
      });
    }
    return encode(<Object?>[
      for (final child in slice) _document.subtreeJsonValue(child),
    ]);
  }

  // ---------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------

  /// Current search query.
  String get searchQuery => _search.query;

  /// Active regular expression, or `null`.
  RegExp? get searchRegExp => _search.regExp;

  /// Current search options.
  JsonTreeSearchOptions get searchOptions => _search.options;

  /// Updates search options.
  set searchOptions(JsonTreeSearchOptions value) {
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
    JsonTreeSearchOptions? options,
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
  void search(String query, {JsonTreeSearchOptions? options}) {
    _searchDebounce?.cancel();
    _searchDebounce = null;
    _search.captureExpansion(_document, isExpanded);
    _search.filter(query, options: options);
    if (query.isEmpty) {
      _restoreSavedExpansion();
    }
    _updateMatchesAndPaths();
    _updateVisibleNodes();
    _searchVersion.value++;
    notifyListeners();
  }

  void _restoreSavedExpansion() {
    _search.restoreExpansion((id, expanded) {
      final node = _document.nodeById(id);
      if (node != null) _expansion.setExpanded(node, expanded);
    });
  }

  /// Moves to the next visible match.
  void nextMatch() {
    _search.nextMatch();
    _searchVersion.value++;
    notifyListeners();
  }

  /// Moves to the previous visible match.
  void previousMatch() {
    _search.previousMatch();
    _searchVersion.value++;
    notifyListeners();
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
    if (plan.isEmpty) {
      return JsonTreeReplaceResult(skippedCount: plan.skippedCount);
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
      );
    }
    _advanceAfterReplace(node.id);
    return JsonTreeReplaceResult(
      replacedCount: plan.replacedCount,
      affectedNodeCount: plan.affectedNodeCount,
      skippedCount: plan.skippedCount,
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
    if (plan.isEmpty) {
      return JsonTreeReplaceResult(skippedCount: plan.skippedCount);
    }
    final result = applyEdits(plan.edits, validator: validator);
    if (!result.applied) {
      return JsonTreeReplaceResult(
        skippedCount: plan.skippedCount + plan.edits.length,
      );
    }
    _searchVersion.value++;
    return JsonTreeReplaceResult(
      replacedCount: plan.replacedCount,
      affectedNodeCount: plan.affectedNodeCount,
      skippedCount: plan.skippedCount,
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
  /// A per-call validator passed to [applyEdit] runs after this one, so both
  /// must accept the edit for it to apply.
  // ignore: unnecessary_getters_setters
  JsonEditValidator? get validator => _validator;

  set validator(JsonEditValidator? value) => _validator = value;

  /// Called after an edit is applied, undone, or redone.
  ///
  /// The callback runs once the controller's document, expansion, selection,
  /// and search state are fully updated, so it can read them directly.
  // ignore: unnecessary_getters_setters
  ValueChanged<JsonDocumentChange>? get onChanged => _onChanged;

  set onChanged(ValueChanged<JsonDocumentChange>? value) => _onChanged = value;

  /// Maximum undo entries retained (0 disables undo history).
  @internal
  int get historyMaxEntries => _history.maxEntries;

  /// Whether there is an edit to undo. Always `false` for read-only trees.
  bool get canUndo => _history.canUndo;

  /// Whether there is an undone edit to redo.
  bool get canRedo => _history.canRedo;

  /// Number of undoable edits.
  int get undoCount => _history.undoCount;

  /// Number of redoable edits.
  int get redoCount => _history.redoCount;

  /// Whether edits were made since the last [markClean] (or document load).
  bool get isDirty => _history.isDirty;

  /// Marks the current document as the clean baseline for [isDirty].
  ///
  /// Notifies listeners (and [documentListenable]) when this actually clears
  /// a dirty state, so dirty indicators such as the shared editor toolbar update
  /// immediately.
  void markClean() {
    if (!_history.isDirty) return;
    _history.markClean();
    _documentVersion.value++;
    notifyListeners();
  }

  /// Discards the undo/redo history and notifies when anything was discarded.
  ///
  /// A history that is already empty and clean is left untouched, and a
  /// controller that never applied an edit has nothing to clear.
  void clearHistory() {
    if (!_history.canUndo && !_history.canRedo && !_history.isDirty) return;
    _history.clear();
    _documentVersion.value++;
    notifyListeners();
  }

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
  /// The inserted row becomes visible immediately, but nothing is recorded in
  /// the undo history, [isDirty] is untouched, and [onChanged] is not called.
  /// Commit with [commitProvisionalInsert] or revert with
  /// [discardProvisionalInsert]. A previously active provisional insert is
  /// discarded first.
  @internal
  JsonEditResult beginProvisionalInsert(JsonInsertEdit insert) {
    discardProvisionalInsert();
    final result = _document.applyEditWithMinNextId(
      insert,
      minNextId: _nextNodeId,
      validator: _combinedValidator(null),
      maxDepth: _maxDepth,
      maxNodes: _maxNodes,
    );
    if (!result.applied) return result;

    _provisionalBaseDocument = _document;
    _provisionalEdit = insert;
    _provisionalNodeId = result.affectedNodeId;
    if (result.document.nextId > _nextNodeId) {
      _nextNodeId = result.document.nextId;
    }
    _installDocument(result.document);
    return result;
  }

  /// Commits the active provisional insert together with [followUpEdits].
  ///
  /// On success the whole operation is recorded as one undo step (from the
  /// pre-provisional document) and [onChanged] fires exactly once. On failure
  /// the provisional row stays visible and the rejected result is returned.
  ///
  /// Throws a [StateError] when no provisional insert is active.
  @internal
  JsonEditResult commitProvisionalInsert(List<JsonEdit> followUpEdits) {
    _invokeBeforeDocumentEdit();
    final base = _provisionalBaseDocument;
    final insert = _provisionalEdit;
    if (base == null || insert == null) {
      throw StateError('No provisional insert is active.');
    }

    final JsonEditResult followUp;
    if (followUpEdits.isEmpty) {
      followUp = JsonEditResult(
        document: _document,
        edit: insert,
        validation: const JsonEditValidationResult.valid(),
        affectedNodeId: _provisionalNodeId,
      );
    } else {
      followUp = _document.applyEditWithMinNextId(
        JsonBatchEdit(followUpEdits),
        minNextId: _nextNodeId,
        validator: _combinedValidator(null),
        maxDepth: _maxDepth,
        maxNodes: _maxNodes,
      );
    }
    if (!followUp.applied) return followUp;

    final next = followUp.document;
    if (next.nextId > _nextNodeId) _nextNodeId = next.nextId;
    final committedEdit = followUpEdits.isEmpty
        ? insert
        : JsonBatchEdit(<JsonEdit>[insert, ...followUpEdits]);
    final affected = followUp.affectedNodeId ?? _provisionalNodeId;
    _clearProvisional();
    _history.record(
      previous: base,
      edit: committedEdit,
      affectedNodeId: affected,
    );
    _applyEditedDocument(
      previous: base,
      next: next,
      edit: committedEdit,
      source: JsonChangeSource.edit,
      affectedNodeId: affected,
    );
    return JsonEditResult(
      document: next,
      edit: committedEdit,
      validation: followUp.validation,
      affectedNodeId: affected,
    );
  }

  /// Reverts the active provisional insert without recording history or
  /// notifying [onChanged].
  ///
  /// Visibility and the document listeners are updated so the provisional row
  /// disappears immediately.
  @internal
  void discardProvisionalInsert() {
    final base = _provisionalBaseDocument;
    if (base == null) return;
    _clearProvisional();
    _installDocument(base);
  }

  void _clearProvisional() {
    _provisionalBaseDocument = null;
    _provisionalEdit = null;
    _provisionalNodeId = null;
  }

  /// Applies [edit] and returns the outcome.
  ///
  /// Built-in structural validation runs first, then [validator] (this
  /// controller's) and finally the per-call [validator], if any. [maxDepth] and
  /// [maxNodes] override the limits remembered from [load] / [loadAsync].
  ///
  /// Rejected edits change nothing: no history entry, no notification, and no
  /// [onChanged] call. Applied edits preserve expansion, selection, and search
  /// state by stable node id, record undo history, and notify listeners.
  ///
  /// An active provisional insert is discarded first.
  JsonEditResult applyEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) {
    _invokeBeforeDocumentEdit();
    discardProvisionalInsert();
    final previous = _document;
    final result = previous.applyEditWithMinNextId(
      edit,
      minNextId: _nextNodeId,
      validator: _combinedValidator(validator),
      maxDepth: maxDepth ?? _maxDepth,
      maxNodes: maxNodes ?? _maxNodes,
    );
    if (!result.applied) return result;
    _nextNodeId = math.max(_nextNodeId, result.document.nextId);
    _history.record(
      previous: previous,
      edit: edit,
      affectedNodeId: result.affectedNodeId,
    );
    _applyEditedDocument(
      previous: previous,
      next: result.document,
      edit: edit,
      source: JsonChangeSource.edit,
      affectedNodeId: result.affectedNodeId,
    );
    return result;
  }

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
  /// Runs this controller's [validator] and then the per-call [validator], if
  /// any, using the limits remembered from [load] / [loadAsync] unless
  /// [maxDepth] or [maxNodes] override them.
  JsonEditValidationResult validateEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) => _document.validateEdit(
    edit,
    validator: _combinedValidator(validator),
    maxDepth: maxDepth ?? _maxDepth,
    maxNodes: maxNodes ?? _maxNodes,
  );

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
  /// [index] selects the destination position in array parents and [newKey]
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
  JsonEditResult extractSubtree(JsonNodeId id, {JsonEditValidator? validator}) {
    final node = _document.nodeById(id);
    final rootNode = _document.root;
    if (node == null || rootNode == null) {
      return JsonEditResult(
        document: _document,
        edit: JsonSetValueEdit(targetId: id, value: null),
        validation: const JsonEditValidationResult.invalid(
          'The target node does not exist.',
          code: JsonEditErrorCode.nodeNotFound,
          source: JsonEditValidationSource.builtIn,
        ),
      );
    }
    if (node.id == rootNode.id) {
      return JsonEditResult(
        document: _document,
        edit: JsonSetValueEdit(
          targetId: id,
          value: _document.subtreeJsonValue(node),
        ),
        validation: const JsonEditValidationResult.invalid(
          'The root node cannot be extracted.',
          code: JsonEditErrorCode.cannotExtractRoot,
          source: JsonEditValidationSource.builtIn,
        ),
      );
    }
    return applyEdit(
      JsonSetValueEdit(
        targetId: rootNode.id,
        value: _document.subtreeJsonValue(node),
      ),
      validator: validator,
    );
  }

  /// Applies [transform] to the JSON value of every canonical match of
  /// [expression] as a single undo step.
  ///
  /// See [JsonDocument.transformJsonPath]. When nothing matches, returns an
  /// applied no-op result without recording history.
  JsonEditResult transformJsonPath(
    String expression,
    Object? Function(Object? value) transform, {
    JsonEditValidator? validator,
  }) {
    final matches = _document.canonicalJsonPathMatches(expression);
    if (matches.isEmpty) {
      return JsonEditResult(
        document: _document,
        edit: const JsonBatchEdit([]),
        validation: const JsonEditValidationResult.valid(),
      );
    }
    return applyEdits([
      for (final match in matches)
        JsonSetValueEdit(
          targetId: match.id,
          value: transform(_document.subtreeJsonValue(match)),
        ),
    ], validator: validator);
  }

  /// Prunes the document to canonical matches of [expression] as a single
  /// undo step.
  ///
  /// See [JsonDocument.filterJsonPath]. When nothing matches, returns an
  /// applied no-op result without recording history.
  JsonEditResult filterJsonPath(
    String expression, {
    JsonEditValidator? validator,
  }) {
    final matches = _document.canonicalJsonPathMatches(expression);
    if (matches.isEmpty) {
      return JsonEditResult(
        document: _document,
        edit: const JsonBatchEdit([]),
        validation: const JsonEditValidationResult.valid(),
      );
    }
    return applyEdits([
      for (final root in _document.filterRootsForMatches(matches))
        JsonRemoveEdit(targetId: root.id),
    ], validator: validator);
  }

  /// Undoes the last edit. Returns `false` when there is nothing to undo.
  ///
  /// An active provisional insert is discarded first.
  bool undo() {
    _invokeBeforeDocumentEdit();
    discardProvisionalInsert();
    final previous = _document;
    final entry = _history.undo(previous);
    if (entry == null) return false;
    _applyEditedDocument(
      previous: previous,
      next: entry.document,
      edit: entry.edit,
      source: JsonChangeSource.undo,
      affectedNodeId: _undoTargetFor(entry.edit, entry.document),
    );
    return true;
  }

  /// Redoes the last undone edit. Returns `false` when there is nothing to redo.
  ///
  /// An active provisional insert is discarded first.
  bool redo() {
    _invokeBeforeDocumentEdit();
    discardProvisionalInsert();
    final previous = _document;
    final entry = _history.redo(previous);
    if (entry == null) return false;
    _applyEditedDocument(
      previous: previous,
      next: entry.document,
      edit: entry.edit,
      source: JsonChangeSource.redo,
      affectedNodeId: entry.affectedNodeId,
    );
    return true;
  }

  /// Best node to focus after undoing [edit] in the restored document.
  ///
  /// An inserted node disappears on undo, so its parent is the natural target;
  /// every other edit restores or keeps its target (a duplicated node's
  /// original still exists). For a batch, the first sub-edit target that
  /// exists in [restored] wins, because later targets may be nodes the batch
  /// itself created.
  static JsonNodeId? _undoTargetFor(JsonEdit edit, JsonDocument restored) =>
      switch (edit) {
        JsonSetValueEdit(:final targetId) => targetId,
        JsonRenameKeyEdit(:final targetId) => targetId,
        JsonRemoveEdit(:final targetId) => targetId,
        JsonMoveEdit(:final targetId) => targetId,
        JsonChangeTypeEdit(:final targetId) => targetId,
        JsonDuplicateEdit(:final targetId) => targetId,
        JsonInsertEdit(:final parentId) => parentId,
        JsonSortEdit(:final targetId) => targetId,
        JsonBatchEdit(:final edits) => _batchUndoTarget(edits, restored),
      };

  static JsonNodeId? _batchUndoTarget(
    List<JsonEdit> edits,
    JsonDocument restored,
  ) {
    for (final edit in edits) {
      final id = _undoTargetFor(edit, restored);
      if (id != null && restored.nodeById(id) != null) return id;
    }
    return null;
  }

  /// Converts the current document back to Dart JSON values.
  Object? toJson() => _document.toJson();

  /// Encodes the current document as JSON, optionally pretty-printed.
  String encode({String? indent}) => _document.encode(indent: indent);

  /// Runs this controller's validator before the per-call [override].
  JsonEditValidator? _combinedValidator(JsonEditValidator? override) {
    final primary = _validator;
    if (primary == null) return override;
    if (override == null || identical(override, primary)) return primary;
    return (document, edit) {
      final first = primary(document, edit);
      if (!first.isValid) return first;
      return override(document, edit);
    };
  }

  /// Installs [next] and synchronizes every derived state.
  ///
  /// The document and cached views are replaced first, then the state
  /// containers preserve what still exists by id and recompute visibility.
  /// Granular listenables fire once the state is consistent. The editing
  /// target is cleared when its node no longer exists.
  void _installDocument(JsonDocument next) {
    final selectionCountBefore = _selection.count;
    final anchorBefore = _selection.anchor;

    _document = next;
    _allNodesView = null;
    _visibleNodesView = null;
    _selectedNodesView = null;
    _matchIndicesView = null;
    _treeGuideSource = null;
    _treeGuideFlags = null;

    _expansion.updateDocument(next);
    _selection.updateDocument(next);
    _search.updateDocument(next);
    _recompute();
    _revalidateSchema();

    final target = _editingTarget.value;
    if (target != null && next.nodeById(target.nodeId) == null) {
      _editingTarget.value = null;
    }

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

  /// Installs an edited document and then reports the change.
  ///
  /// [onChanged] runs last so callbacks observe the fully updated controller.
  void _applyEditedDocument({
    required JsonDocument previous,
    required JsonDocument next,
    required JsonEdit edit,
    required JsonChangeSource source,
    required JsonNodeId? affectedNodeId,
  }) {
    _installDocument(next);
    _onChanged?.call(
      JsonDocumentChange(
        previousDocument: previous,
        document: next,
        edit: edit,
        source: source,
        affectedNodeId: affectedNodeId,
      ),
    );
  }

  @override
  void dispose() {
    _loadGeneration++;
    _loadRequestGeneration++;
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

class _LoadRequest {
  const _LoadRequest(
    this.data,
    this.maxDepth,
    this.maxNodes,
    this.parseNestedJsonStrings,
    this.nestedJsonStringMaxLength,
  );

  final Object? data;
  final int maxDepth;
  final int maxNodes;
  final bool parseNestedJsonStrings;
  final int nestedJsonStringMaxLength;
}

JsonDocument _parseForIsolate(_LoadRequest request) => JsonDocument.parse(
  request.data,
  maxDepth: request.maxDepth,
  maxNodes: request.maxNodes,
  parseNestedJsonStrings: request.parseNestedJsonStrings,
  nestedJsonStringMaxLength: request.nestedJsonStringMaxLength,
);
