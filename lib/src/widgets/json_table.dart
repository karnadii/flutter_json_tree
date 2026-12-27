import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform, listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_document_controller.dart';
import '../controller/json_pane_binding.dart';
import '../controller/json_replace_preview.dart';
import '../controller/json_table_columns.dart';
import '../controller/json_table_session.dart';
import '../core/json_decoder.dart';
import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_encoder.dart' show encodeJsonArray;
import '../core/json_node.dart';
import '../core/json_node_marks.dart' show JsonNodeMark;
import '../core/json_number.dart';
import '../core/json_order.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_path_format.dart';
import '../core/json_replaced_part.dart';
import '../core/json_search_options.dart';
import '../core/search_pattern.dart';
import '../core/text_search.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_duplicate_keys_notice.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_menu.dart';
import 'chrome/json_editor_menu_button.dart';
import 'chrome/json_editor_notice.dart';
import 'chrome/json_editor_status_bar.dart';
import 'chrome/json_empty_document.dart';
import 'chrome/json_save_shortcut.dart';
import 'chrome/json_value_picker.dart';
import 'json_csv_dialog.dart';
import 'json_document_host.dart';
import 'json_editor_date_time_picker.dart';
import 'json_editor_host_binding.dart';
import 'json_editor_options.dart';
import 'json_editor_toolbar.dart';
import 'json_editor_value_display.dart';
import 'json_editor_viewport.dart';
import 'json_find_bar.dart';
import 'json_history_permission.dart';
import 'json_mark_style.dart';
import 'json_replace_preview_dialog.dart';
import 'json_row_drag.dart';
import 'json_transform_dialog.dart';
import 'json_tree_action_sheet.dart';
import 'json_tree_color_picker.dart';
import 'json_tree_full_value_dialog.dart';
import 'json_tree_selection_bar.dart';
import 'json_tree_slot_builders.dart';
import 'json_value_typing.dart';
import 'row_actions.dart';

/// Fixed height of every header and data row.
///
/// All cells, the index column, and the editing field are constrained to
/// this extent, so sorting, hovering, and editing never resize a row.
const double _kTableRowHeight = 36;

/// Fixed width of the leading row-number column.
const double _kTableIndexWidth = 48;

/// Width always reserved for the header sort arrow (icon or empty), so
/// toggling a sort never shifts the header text.
const double _kTableSortSlotWidth = 18;

/// Deepest property path flattened into columns.
const int _kTableMaxFlattenDepth = 32;

/// Viewport width below which row actions collapse to the more-actions
/// button, matching tree rows.
const double _kTableNarrowBreakpoint = 520;

/// Column count above which horizontal column virtualization engages.
const int _kTableVirtualizeColumnsThreshold = 12;

/// Validates [width] for the table grid in every build mode.
///
/// `JsonTableOptions` is `const`, so its constructor can only assert; this
/// check at the single consumption point catches `NaN`, infinities, zero and
/// negative widths in release builds too.
@internal
double resolveJsonTableColumnWidth(double width) {
  if (!width.isFinite || width <= 0) {
    throw ArgumentError.value(
      width,
      'JsonTableOptions.columnWidth',
      'columnWidth must be finite and positive',
    );
  }
  return math.max(64.0, width);
}

/// Table presentation of an array of objects.
///
/// Columns are the union of leaf property paths across rows in first-seen
/// order (capped at `JsonTableOptions.maxColumns`). With flattening (the
/// default), nested objects and arrays expand into dotted/indexed columns
/// (`address.city`, `tags[0]`); without it, only direct keys become columns
/// and collection cells show a summary. Tapping a header sorts the display
/// (view-only). Primitive cells edit inline through the document
/// controller (one undo step per commit); missing cells insert on edit,
/// creating any missing intermediate objects along their path.
///
/// Use [JsonTable] with `data` when the widget should own its controllers,
/// or [JsonTable.controlled] with a caller-owned `JsonDocumentController`
/// (and optionally a `JsonTableSession` preserving the chosen array and
/// sort across unmounts and mode switches). Editing defaults to off:
/// [readOnly] is `true` unless set to `false`.
///
/// Every row carries the same hover/focus action bar as a tree row when
/// `JsonTableOptions.showRowActions` is set: copy value/path when
/// read-only, or edit/insert/more when editable. All header/row extents
/// are fixed, so nothing in the grid shifts size when actions appear, a
/// sort toggles, or a cell is edited.
class JsonTable extends StatefulWidget {
  /// Creates a table pane that parses [data] with internally owned
  /// controllers.
  const JsonTable({
    super.key,
    this.data,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonTableOptions(),
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showSelectionBar = true,
    this.selectionBarBuilder,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.onJsonCopied,
    this.onPathCopied,
    this.onEditRejected,
    this.maxParseDepth = kMaxJsonDepth,
    this.maxParseNodes = kMaxJsonNodes,
    this.parseInIsolate = false,
    this.parseNestedJsonStrings = false,
    this.nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    this.onChanged,
    this.validator,
    this.schema,
  }) : _dataIsSource = false,
       document = null,
       session = null;

  /// Creates a table pane that parses encoded JSON [source] with internally
  /// owned controllers.
  ///
  /// [source] must be valid JSON text; use the default constructor to show an
  /// already decoded value, including a literal string.
  const JsonTable.source({
    super.key,
    required String source,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonTableOptions(),
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showSelectionBar = true,
    this.selectionBarBuilder,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.onJsonCopied,
    this.onPathCopied,
    this.onEditRejected,
    this.maxParseDepth = kMaxJsonDepth,
    this.maxParseNodes = kMaxJsonNodes,
    this.parseInIsolate = false,
    this.parseNestedJsonStrings = false,
    this.nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    this.onChanged,
    this.validator,
    this.schema,
  }) : data = source,
       _dataIsSource = true,
       document = null,
       session = null;

  /// Creates a table pane driven by externally owned controllers.
  ///
  /// [document] is expected to have data already loaded. When [session] is
  /// omitted, the widget creates (and disposes) an internal session. The
  /// widget never loads or disposes caller-owned controllers.
  const JsonTable.controlled({
    super.key,
    required JsonDocumentController document,
    this.session,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonTableOptions(),
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showSelectionBar = true,
    this.selectionBarBuilder,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.onJsonCopied,
    this.onPathCopied,
    this.onEditRejected,
  }) : document = document, // ignore: prefer_initializing_formals
       data = null,
       _dataIsSource = false,
       loadingBuilder = null,
       errorBuilder = null,
       maxParseDepth = kMaxJsonDepth,
       maxParseNodes = kMaxJsonNodes,
       parseInIsolate = false,
       parseNestedJsonStrings = false,
       nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
       onChanged = null,
       validator = null,
       schema = null;

  /// JSON data to display (owned constructor only).
  ///
  /// Rebuilding with an equal value, or with the document `onChanged` last
  /// reported, keeps the user's edits and undo history. To start over from the
  /// original data, change the widget's [key].
  final Object? data;

  /// Whether [data] holds encoded JSON source rather than a decoded value.
  final bool _dataIsSource;

  /// Externally owned document controller (controlled constructor only).
  final JsonDocumentController? document;

  /// Externally owned table session, or `null` for an internal session.
  final JsonTableSession? session;

  /// Whether cells and row actions are editable. Defaults to `true`
  /// (read-only).
  final bool readOnly;

  /// Optional per-node permission gate for editing cells and rows.
  ///
  /// When `null`, every structurally valid action is allowed.
  final JsonEditorCanEdit? canEdit;

  /// Visual style override; resolved from the theme when omitted.
  final JsonEditorStyle? style;

  /// Localized labels override.
  final JsonEditorStrings? strings;

  /// Table-specific behavior settings.
  final JsonTableOptions options;

  /// Whether both axes can display scrollbars.
  final bool showScrollbar;

  /// Optional visibility override for the scrollbar thumbs.
  final bool? scrollbarThumbVisibility;

  /// Whether the shared toolbar slot is shown.
  final bool showToolbar;

  /// Builds custom content for the toolbar slot.
  final JsonEditorToolbarBuilder? toolbarBuilder;

  /// Persists the document when the user presses the toolbar Save button.
  ///
  /// When set, the default toolbar shows a Save button while the document has
  /// unsaved edits (and is not read-only). The callback receives the document
  /// snapshot; once it completes normally with no edits made meanwhile, the
  /// document is marked clean. Leave `null` to omit the button and manage
  /// persistence yourself with `JsonDocumentController.isDirty` and
  /// `markClean`.
  final JsonEditorSaveCallback? onSave;

  /// Whether the built-in row-selection bar is shown while rows are
  /// selected. Requires `JsonTableOptions.enableSelection`.
  ///
  /// Hiding it never disables selection state or shortcuts.
  final bool showSelectionBar;

  /// Builds custom content for the row-selection bar slot.
  final JsonTableSelectionBarBuilder? selectionBarBuilder;

  /// Whether the shared status bar (target breadcrumb, item counts,
  /// copy-path action) is shown.
  final bool showStatusBar;

  /// Builds custom content for the status bar slot.
  final JsonTableStatusBarBuilder? statusBarBuilder;

  /// Builds custom content for the search bar slot.
  ///
  /// The slot is shown while search is visible ([showSearchBar] or the
  /// search shortcut); the builder receives the default shared find bar.
  final JsonTableSearchBarBuilder? searchBarBuilder;

  /// Whether the built-in search bar slot is available.
  ///
  /// Defaults to `true` (the slot still starts collapsed). When `false`, the
  /// slot is suppressed and its builder is never called; search shortcuts
  /// still update the session's search visibility state and invoke
  /// [onSearchVisibilityChanged] for external chrome.
  final bool showSearchBar;

  /// Whether the panel starts open when the search slot is available.
  ///
  /// Defaults to `false` so the published layout starts collapsed. Set to
  /// `true` for explicitly open search; visibility remains independent of
  /// [showSearchBar].
  final bool initiallySearchVisible;

  /// Whether `Ctrl`/`Cmd`+`F` (and the replace shortcut) toggle Find.
  final bool enableSearchShortcut;

  /// Called when the Find panel is shown or hidden by interaction.
  final ValueChanged<bool>? onSearchVisibilityChanged;

  /// Loading state builder (owned async parses).
  final WidgetBuilder? loadingBuilder;

  /// Error state builder.
  final JsonEditorErrorBuilder? errorBuilder;

  /// Empty state builder (empty document).
  final WidgetBuilder? emptyBuilder;

  /// Width below which toolbar actions collapse to icons.
  final double narrowLayoutBreakpoint;

  /// Called when a row value is copied to the clipboard.
  final ValueChanged<String>? onJsonCopied;

  /// Called when a row path is copied to the clipboard.
  final ValueChanged<String>? onPathCopied;

  /// Called when the document controller rejects a cell or row edit.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// Maximum nesting depth when parsing [data] (owned constructor only).
  final int maxParseDepth;

  /// Maximum node count when parsing [data] (owned constructor only).
  final int maxParseNodes;

  /// Whether to parse [data] in a background isolate.
  final bool parseInIsolate;

  /// Whether nested JSON strings expand into inspectable children.
  final bool parseNestedJsonStrings;

  /// Size cap for nested JSON-string inspection.
  final int nestedJsonStringMaxLength;

  /// Called after an edit is applied, undone, or redone (owned only).
  final ValueChanged<JsonDocumentChange>? onChanged;

  /// Validator for edits (owned constructor only).
  final JsonEditValidator? validator;

  /// JSON Schema for the owned document (owned constructor only).
  final Object? schema;

  @override
  State<JsonTable> createState() => _JsonTableState();
}

/// One flattened leaf column: a property path from a row object.
class _TableColumn {
  const _TableColumn(this.segments, this.label, this.identity, this.id);

  /// String keys and int array indices from the row object to the leaf.
  final List<Object> segments;

  /// Display label such as `address.city` or `tags[0]`.
  final String label;

  /// Collision-proof identity derived from [segments].
  final String identity;

  /// Typed public column ID scoped to the active target generation.
  final JsonTableColumnId id;
}

/// Trie node indexing column segment paths to displayed column indices.
class _ColumnTrieNode {
  int columnIndex = -1;
  Map<Object, _ColumnTrieNode>? children;
}

/// Memoized result of one table derivation pass (target, columns, sorted
/// and displayed rows). Recomputed only when a derivation input changes;
/// see `_ensureDerived`.
class _TableDerived {
  const _TableDerived({
    required this.targets,
    required this.target,
    required this.rows,
    required this.columns,
    required this.displayTrie,
    required this.hiddenCount,
    required this.displayedRows,
    required this.matchedCells,
  });

  /// All tabulable arrays in the document (empty = unavailable).
  final List<JsonNode> targets;

  /// Resolved active target, or `null` when [targets] is empty.
  final JsonNode? target;

  /// Child rows of [target] in document order.
  final List<JsonNode> rows;

  /// Displayed columns (capped at `maxColumns`).
  final List<_TableColumn> columns;

  /// Prefix trie indexing [columns] by path segments.
  final _ColumnTrieNode displayTrie;

  /// Number of columns hidden by the cap.
  final int hiddenCount;

  /// Rows to display: sorted order, optionally filtered to matches.
  final List<JsonNode> displayedRows;

  /// Matched column identities per row for the current search results.
  final Map<JsonNodeId, Set<String>>? matchedCells;
}

class _JsonTableState extends State<JsonTable> {
  final TextEditingController _cellText = TextEditingController();
  final FocusNode _cellFocus = FocusNode();
  final FocusNode _gridFocus = FocusNode(debugLabel: 'JsonTable.grid');
  final ScrollController _tableVScroll = ScrollController(
    keepScrollOffset: false,
  );
  final ScrollController _tableHScroll = ScrollController(
    keepScrollOffset: false,
  );
  final FocusNode _searchFocus = FocusNode(debugLabel: 'JsonTable.find');
  final FocusNode _replaceFocus = FocusNode(debugLabel: 'JsonTable.replace');
  late TextEditingController _searchText;
  late TextEditingController _replaceText;
  bool _replaceExpanded = false;
  String? _noticeMessage;
  bool _toolbarCopied = false;
  Timer? _toolbarCopyTimer;
  bool _selectionCopied = false;
  Timer? _selectionCopyTimer;
  bool _statusCopied = false;
  Timer? _statusCopyTimer;
  JsonNodeId? _lastSelectionTargetId;
  List<JsonNode> _lastDisplayedRows = const [];
  List<_TableColumn> _lastColumns = const [];
  double _lastRowHeight = _kTableRowHeight;
  JsonTableColumnLayout _lastLayout = JsonTableColumnLayout(const []);
  double _lastIndexWidth = _kTableIndexWidth;
  double _lastViewportWidth = 0;

  final ValueNotifier<int> _viewRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> _colRangeTick = ValueNotifier<int>(0);
  ({int start, int end}) _lastNotifiedColRange = (start: 0, end: 0);
  Listenable? _paneListenable;
  bool _notifyingDerived = false;
  final List<_TableWalkFrame> _walkStack = <_TableWalkFrame>[];

  JsonTableSession? _sessionState;
  JsonTableSession get _session => _sessionState!;
  JsonPaneBinding? _sessionBinding;
  bool _ownsSession = true;
  bool _bound = false;
  JsonTableSession? _pendingSessionStateNotify;
  bool _lifecycleSuspended = false;
  JsonPaneBinding Function(bool Function())? _transitionGuardSink;
  JsonPaneBinding? _transitionGuardBinding;
  bool Function()? _transitionGuard;
  JsonDocumentController? _document;
  JsonDocumentController? _listenedDocument;
  JsonDocument? _lastDocument;
  Object? _editingInitialValue;
  bool _editingInitialCaptured = false;
  bool _mountedStateRestored = false;
  bool _restoringMountedState = false;
  bool _editorAutofocus = true;
  // The active row lives in the session (`activeRowId`): the mounted
  // pane reports it so headless bars can target Copy at it.

  JsonDocumentController get _doc => _document!;

  JsonTableColumnId? get _sortColumnId => _session.sortColumnId;
  bool get _sortAscending => _session.sortAscending;

  /// Existing node id, absent for a new property.
  JsonNodeId? _editingNodeId;
  JsonNodeId? _editingRowId;
  _TableColumn? _editingColumn;
  bool _expandedEditor = false;
  bool _dirty = false;
  String? _cellError;

  void _setTransitionGuard(bool Function()? guard) {
    _transitionGuard = guard;
    _transitionGuardBinding?.release();
    _transitionGuardBinding = null;
    if (guard != null) {
      _transitionGuardBinding = _transitionGuardSink?.call(guard);
    }
  }

  /// Commits an open cell; `false` keeps it open with its error.
  bool _commitEdits() => _transitionGuard?.call() ?? true;

  void _saveFromShortcut() {
    if (_sessionBinding == null || !_commitEdits()) return;
    if (!_doc.isDirty) return;
    jsonEditorSaveHandler(
      _doc,
      widget.onSave,
      commitEdits: _commitEdits,
    )?.call();
  }

  void _scheduleDetachedNotify(JsonTableSession session) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!session.isDisposed) session.notifyPaneStateChanged();
    });
  }

  void _scheduleSessionStateNotify() {
    final session = _sessionState;
    if (session == null || _sessionBinding == null) return;
    final pending = _pendingSessionStateNotify;
    if (pending != null) {
      if (!identical(pending, session)) _pendingSessionStateNotify = session;
      return;
    }
    _pendingSessionStateNotify = session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _pendingSessionStateNotify;
      _pendingSessionStateNotify = null;
      if (!mounted ||
          target == null ||
          !identical(target, _sessionState) ||
          _sessionBinding == null ||
          target.isDisposed) {
        return;
      }
      target.notifyPaneStateChanged();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final binding = JsonEditorHostBinding.maybeOf(context);
    final sink = binding?.registerTransitionGuard;
    if (!identical(sink, _transitionGuardSink)) {
      _transitionGuardBinding?.release();
      _transitionGuardBinding = null;
      _transitionGuardSink = sink;
      final guard = _transitionGuard;
      if (sink != null && guard != null) {
        _transitionGuardBinding = sink(guard);
      }
    }
  }

  @override
  void deactivate() {
    super.deactivate();
    if (!_bound || _lifecycleSuspended) return;
    _lifecycleSuspended = true;
    _saveMountedDraft();
    _session.saveMountedScrollOffsets(
      vertical: _tableVScroll.hasClients ? _tableVScroll.offset : 0.0,
      horizontal: _tableHScroll.hasClients ? _tableHScroll.offset : 0.0,
    );
    final session = _sessionState;
    if (session != null) {
      session.removeListener(_onSessionChanged);
      _sessionBinding?.release();
      _sessionBinding = null;
    }
    if (_listenedDocument case final document?) _unlisten(document);
    _transitionGuardBinding?.release();
    _transitionGuardBinding = null;
  }

  @override
  void activate() {
    super.activate();
    if (!_bound || !_lifecycleSuspended) return;
    _lifecycleSuspended = false;
    if (_listenedDocument case final document?) _listen(document);
    final session = _sessionState;
    if (session == null) return;
    final JsonPaneBinding binding;
    try {
      binding = _registerSessionHandlers(session);
    } catch (_) {
      return;
    }
    session.addListener(_onSessionChanged);
    _seenSearchSteps = session.searchSteps;
    _sessionBinding = binding;
    final guard = _transitionGuard;
    if (guard != null) {
      _transitionGuardBinding = _transitionGuardSink?.call(guard);
    }
    _scheduleSessionStateNotify();
  }

  @override
  void dispose() {
    _setTransitionGuard(null);
    _transitionGuardSink = null;
    final disposedSession = _sessionState;
    _sessionBinding?.release();
    _sessionBinding = null;
    if (disposedSession != null) {
      disposedSession.removeListener(_onSessionChanged);
      if (_ownsSession) {
        disposedSession.dispose();
      } else {
        _scheduleDetachedNotify(disposedSession);
      }
    }
    _sessionState = null;
    _toolbarCopyTimer?.cancel();
    _selectionCopyTimer?.cancel();
    _statusCopyTimer?.cancel();
    _tableHScroll.removeListener(_onHorizontalScroll);
    _tableVScroll.removeListener(_onVerticalScroll);
    _viewRevision.dispose();
    _colRangeTick.dispose();
    if (_listenedDocument case final document?) _unlisten(document);
    _cellText.dispose();
    _cellFocus.dispose();
    _gridFocus.dispose();
    _tableVScroll.dispose();
    _tableHScroll.dispose();
    _searchText.dispose();
    _replaceText.dispose();
    _searchFocus.dispose();
    _replaceFocus.dispose();
    _rowDrag.dispose();
    super.dispose();
  }

  JsonEditorStrings _resolveStrings(BuildContext context) =>
      widget.strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;

  @override
  void initState() {
    super.initState();
    _ownsSession = widget.session == null;
    _searchText = TextEditingController();
    _replaceText = TextEditingController();
    _tableHScroll.addListener(_onHorizontalScroll);
    _tableVScroll.addListener(_onVerticalScroll);
  }

  ({int start, int end}) _computeVisibleCols(
    double viewportWidth,
    double indexWidth,
    JsonTableColumnLayout layout,
  ) {
    final colCount = layout.count;
    if (colCount <= _kTableVirtualizeColumnsThreshold) {
      return (start: 0, end: colCount);
    }
    final hOffset = _tableHScroll.hasClients ? _tableHScroll.offset : 0.0;
    const overscan = 2;
    int columnAt(double x) =>
        layout.indexAt(math.max(0, x - indexWidth)) ?? colCount - 1;
    return (
      start: math.max(0, columnAt(hOffset) - overscan),
      end: math.min(colCount, columnAt(hOffset + viewportWidth) + overscan + 1),
    );
  }

  // -- Moving rows -------------------------------------------------------

  /// Whether the rows are in the order of the document, all of them.
  bool _rowsMovable = false;

  /// Drags the row under the pointer, or the selected rows it is one of. A
  /// place to drop is the index of the row below it.
  late final _rowDrag = JsonRowDrag<int>(
    scrollController: () => _tableVScroll,
    rowHeight: () => _lastRowHeight,
    rowCount: () => _lastDisplayedRows.length,
    targetAt: (gap) => _canMoveRows(_draggedIds, gap) ? gap : null,
    onDrop: (gap) => _moveRows(_draggedIds, gap),
  );
  List<JsonNodeId> _draggedIds = const [];

  /// [row], or every selected row when it is one of them, in order.
  List<JsonNodeId> _rowsWith(JsonNode row) {
    final selected = _session.selectedRowIds;
    if (!selected.contains(row.id)) return [row.id];
    return [
      for (final row in _lastDisplayedRows)
        if (selected.contains(row.id)) row.id,
    ];
  }

  void _startRowDrag(PointerDownEvent event, JsonNode row, int index) {
    if (!_leaveCell()) return;
    _draggedIds = _rowsWith(row);
    _rowDrag.start(
      event,
      index: index,
      yInRow: event.localPosition.dy,
      // A touch on the row number scrolls or opens the menu.
      afterLongPress: event.kind != PointerDeviceKind.mouse,
    );
  }

  bool _canMoveRows(List<JsonNodeId> ids, int gap) {
    if (!_rowsMovable || gap < 0 || gap > _lastDisplayedRows.length) {
      return false;
    }
    for (final id in ids) {
      final row = _doc.document.nodeById(id);
      if (row == null || !_allowed(row, JsonEditAction.move)) return false;
    }
    return _planMoves(ids, gap).isNotEmpty;
  }

  List<({JsonNodeId id, int index})> _planMoves(
    List<JsonNodeId> ids,
    int gap,
  ) => planRowMoves(ids, [for (final row in _lastDisplayedRows) row.id], gap);

  void _moveRows(List<JsonNodeId> ids, int gap) {
    final parent = _doc.document.nodeById(ids.first)?.parentId;
    if (parent == null || !_canMoveRows(ids, gap)) return;
    _finishEdit(
      _doc.applyEdits([
        for (final (:id, :index) in _planMoves(ids, gap))
          JsonMoveEdit(targetId: id, newParentId: parent, index: index),
      ]),
    );
  }

  /// The place that moves [row], or the selection it is in, by one, or
  /// `null` when it cannot go there.
  int? _moveGap(JsonNode row, {required bool down}) {
    final ids = _rowsWith(row).toSet();
    final first = _lastDisplayedRows.indexWhere((row) => ids.contains(row.id));
    final last = _lastDisplayedRows.lastIndexWhere(
      (row) => ids.contains(row.id),
    );
    final gap = down ? last + 2 : first - 1;
    return first >= 0 && _canMoveRows([...ids], gap) ? gap : null;
  }

  bool _moveRowBy(JsonNode row, {required bool down}) {
    final gap = _moveGap(row, down: down);
    if (gap == null) return false;
    _moveRows(_rowsWith(row), gap);
    return true;
  }

  /// Whether [event] is Alt with an arrow up or down; `true` for down.
  static bool? _rowMoveOf(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        !keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return null;
    }
    return switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => true,
      LogicalKeyboardKey.arrowUp => false,
      _ => null,
    };
  }

  // -- Resizing columns --------------------------------------------------

  void _resizeColumn(_TableColumn column, double width) =>
      _session.setColumnWidth(
        column.label,
        width.clamp(kMinJsonTableColumnWidth, kMaxJsonTableColumnWidth),
      );

  /// Makes [column] as wide as the longest text on and near the screen.
  void _fitColumn(_TableColumn column, TextStyle textStyle) {
    final document = _doc.document;
    final first = _tableVScroll.hasClients
        ? (_tableVScroll.offset / _lastRowHeight).floor()
        : 0;
    final texts = [
      column.label.padRight(column.label.length + 3),
      for (final row in _lastDisplayedRows.skip(math.max(0, first)).take(200))
        if (_resolveSegments(document, row, column.segments) case final cell?)
          _cellDisplayText(cell),
    ]..sort((a, b) => b.length - a.length);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    var widest = 0.0;
    // Letters differ in width, so the longest text is not always the widest.
    for (final text in texts.take(8)) {
      painter
        ..text = TextSpan(
          text: text.length > 200 ? text.substring(0, 200) : text,
          style: textStyle,
        )
        ..layout();
      widest = math.max(widest, painter.width);
    }
    painter.dispose();
    _resizeColumn(column, math.min(480, widest + 30));
  }

  void _onVerticalScroll() {
    if (!mounted || !_tableVScroll.hasClients) return;
    _session.saveMountedScrollOffsets(
      vertical: _tableVScroll.offset,
      horizontal: _tableHScroll.hasClients ? _tableHScroll.offset : 0.0,
    );
  }

  void _onHorizontalScroll() {
    if (!mounted) return;
    if (_tableVScroll.hasClients || _tableHScroll.hasClients) {
      _session.saveMountedScrollOffsets(
        vertical: _tableVScroll.hasClients ? _tableVScroll.offset : 0.0,
        horizontal: _tableHScroll.hasClients ? _tableHScroll.offset : 0.0,
      );
    }
    if (!mounted ||
        _lastColumns.length <= _kTableVirtualizeColumnsThreshold ||
        _lastViewportWidth <= 0) {
      return;
    }
    final next = _computeVisibleCols(
      _lastViewportWidth,
      _lastIndexWidth,
      _lastLayout,
    );
    if (next != _lastNotifiedColRange) {
      _lastNotifiedColRange = next;
      _colRangeTick.value++;
    }
  }

  @override
  void didUpdateWidget(JsonTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) {
      _setTransitionGuard(null);
      final oldSession = _sessionState;
      if (oldSession != null) {
        _sessionBinding?.release();
        _sessionBinding = null;
        oldSession.removeListener(_onSessionChanged);
        if (_ownsSession) {
          oldSession.dispose();
        } else {
          _scheduleDetachedNotify(oldSession);
        }
      }
      _sessionState = null;
      _ownsSession = widget.session == null;
      _bound = false;
      _mountedStateRestored = false;
      _derivedValid = false;
      _searchText.dispose();
      _replaceText.dispose();
      _searchText = TextEditingController();
      _replaceText = TextEditingController();
      _replaceExpanded = false;
      _resetEdit();
    }
    if (oldWidget.readOnly != widget.readOnly ||
        oldWidget.canEdit != widget.canEdit) {
      _scheduleSessionStateNotify();
    }
    if (widget.readOnly ||
        oldWidget.options.flattenNested != widget.options.flattenNested ||
        !_samePath(oldWidget.options.targetPath, widget.options.targetPath)) {
      _resetEdit();
    }
    if (_sessionState != null &&
        oldWidget.options.enableSelection &&
        !widget.options.enableSelection) {
      _session.clearRowSelectionSilently();
    }
    if (_document != null &&
        _sessionState != null &&
        (widget.session != oldWidget.session ||
            oldWidget.options.flattenNested != widget.options.flattenNested ||
            !_samePath(
              oldWidget.options.targetPath,
              widget.options.targetPath,
            ) ||
            oldWidget.options.maxColumns != widget.options.maxColumns ||
            oldWidget.options.enableSelection !=
                widget.options.enableSelection)) {
      _ensureDerived(_doc.document);
    }
  }

  static bool _samePath(List<Object>? a, List<Object>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  int _lastLoadGeneration = -1;

  // Memoized derivation (target/columns/sort/matches/selection intersect),
  // recomputed in document/session/options listeners and memoized on the
  // inputs below so rebuilds that change none of them (hover, focus, ...)
  // perform zero match recomputation.
  _TableDerived? _derived;
  bool _derivedValid = false;
  JsonDocument? _keyDocument;
  JsonNodeId? _keySessionTargetId;
  List<Object>? _keySessionTargetPath;
  List<Object>? _keyExplicitTargetPath;
  JsonTableColumnId? _keySortColumnId;
  bool _keySortAscending = true;
  String _keySearchQuery = '';
  JsonSearchOptions _keySearchOptions = JsonSearchOptions.defaults;
  JsonTableColumnId? _keySearchScope;
  bool _keyFilterMatchingRows = false;
  bool _keyFlattenNested = true;
  int _keyMaxColumns = -1;
  bool _keyEnableRowSelection = false;

  // Derivation stages. Each stage keeps its upstream result instance plus
  // the inputs it depends on, so changing one input (for example the search
  // query) never redoes an independent earlier stage (columns or sorting).
  JsonDocument? _stageTargetsDocument;
  List<Object>? _stageTargetsExplicitPath;
  List<JsonNode>? _stageTargets;
  Set<JsonNodeId> _stageTargetIds = const {};

  JsonDocument? _stageDocument;
  JsonNodeId? _stageTargetId;
  List<Object>? _stageTargetPath;
  List<JsonNode>? _stageRows;

  List<JsonNode>? _stageColumnRows;
  bool _stageColumnFlatten = true;
  Object? _stageColumnToken;
  List<_TableColumn>? _stageDiscoveredColumns;

  List<_TableColumn>? _stageDisplayColumnSource;
  int _stageDisplayMaxColumns = -1;
  List<_TableColumn>? _stageDisplayColumns;
  _ColumnTrieNode? _stageDisplayColumnTrie;

  List<JsonNode>? _stageSortRows;
  List<_TableColumn>? _stageSortColumns;
  JsonTableColumnId? _stageSortColumnId;
  bool _stageSortAscending = true;
  List<JsonNode>? _stageSortedRows;

  List<JsonNode>? _stageMatchRows;
  List<_TableColumn>? _stageMatchColumns;
  String _stageMatchQuery = '';
  JsonSearchOptions? _stageMatchOptions;
  JsonTableColumnId? _stageMatchScope;
  ({
    List<JsonTableSearchMatch> matches,
    Map<JsonNodeId, Set<String>>? matchedCells,
    String? error,
  })?
  _stageMatches;

  int _matchComputationCount = 0;
  int _columnDiscoveryCount = 0;
  int _sortComputationCount = 0;
  int _rowExtractionCount = 0;
  int _targetScanCount = 0;
  int _headerScanRows = 0;

  /// Whether a previous target's rows are still cached.
  ///
  /// Internal test hook: a derivation with no target must release the old
  /// document's row/column/match stages instead of retaining them.
  @internal
  bool get tableRetainsRowStage => _stageRows != null;

  /// Displayed rows visited by the last header tri-state evaluation.
  ///
  /// Internal test hook: with row selection disabled or no selected rows the
  /// header must not scan the displayed rows at all.
  @internal
  int get tableHeaderScanRows => _headerScanRows;

  /// How many times table search matches were actually recomputed.
  ///
  /// Internal test/benchmark hook proving rebuilds with unchanged search
  /// inputs perform zero match recomputation.
  @internal
  int get tableSearchMatchComputations => _matchComputationCount;

  /// How many times columns were discovered from the source rows.
  @internal
  int get tableColumnDiscoveryComputations => _columnDiscoveryCount;

  /// How many times the source rows were sorted.
  @internal
  int get tableSortComputations => _sortComputationCount;

  /// How many times child rows were extracted from the target.
  @internal
  int get tableRowExtractionComputations => _rowExtractionCount;

  /// How many times the document was scanned for tabulable targets.
  ///
  /// Internal test hook: query/filter/sort/selection changes must reuse the
  /// staged target list instead of rescanning every node.
  @internal
  int get tableTargetScanComputations => _targetScanCount;

  /// Recomputes derived table state when session inputs change.
  ///
  /// Sessions notify on query/options/scope/filter/sort/target changes;
  /// selection-only notifications memoize to a no-op. Silent session
  /// writes inside the derivation never notify, so this cannot recurse.
  /// `JsonTableSession.searchSteps` that this pane scrolled for.
  int _seenSearchSteps = 0;

  void _onSessionChanged() {
    if (!mounted || _notifyingDerived || _sessionState == null) return;
    if (_document != null) _ensureDerived(_doc.document);
    _viewRevision.value++;
    if (_seenSearchSteps != _session.searchSteps) {
      _seenSearchSteps = _session.searchSteps;
      _revealTableMatch();
    }
  }

  /// Returns the derived snapshot for [document], recomputing only when a
  /// derivation input changed since the last pass.
  _TableDerived _ensureDerived(JsonDocument document) {
    if (_derivedValid &&
        identical(_keyDocument, document) &&
        _keySessionTargetId == _session.targetId &&
        _samePath(_keySessionTargetPath, _session.targetPath) &&
        _samePath(_keyExplicitTargetPath, widget.options.targetPath) &&
        _keySortColumnId == _session.sortColumnId &&
        _keySortAscending == _session.sortAscending &&
        _keySearchQuery == _session.searchQuery &&
        _keySearchOptions == _session.searchOptions &&
        _keySearchScope == _session.searchColumnId &&
        _keyFilterMatchingRows == _session.filterToMatches &&
        _keyFlattenNested == widget.options.flattenNested &&
        _keyMaxColumns == widget.options.maxColumns &&
        _keyEnableRowSelection == widget.options.enableSelection) {
      return _derived!;
    }
    return _refreshDerived(document);
  }

  void _storeDerivedKey(JsonDocument document) {
    _derivedValid = true;
    _keyDocument = document;
    _keySessionTargetId = _session.targetId;
    _keySessionTargetPath = _session.targetPath;
    _keyExplicitTargetPath = widget.options.targetPath;
    _keySortColumnId = _session.sortColumnId;
    _keySortAscending = _session.sortAscending;
    _keySearchQuery = _session.searchQuery;
    _keySearchOptions = _session.searchOptions;
    _keySearchScope = _session.searchColumnId;
    _keyFilterMatchingRows = _session.filterToMatches;
    _keyFlattenNested = widget.options.flattenNested;
    _keyMaxColumns = widget.options.maxColumns;
    _keyEnableRowSelection = widget.options.enableSelection;
  }

  /// Recomputes target, columns, sorted/displayed rows, search matches,
  /// and the row-selection intersection for [document], synchronizing the
  /// session silently (no notifications; a post-frame notification is
  /// scheduled when session-visible derived state changed).
  _TableDerived _refreshDerived(JsonDocument document) {
    // A session carries target/selection/sort state from the document it
    // was last mounted against. Load generations collide across
    // independent controllers, so restore only when the recorded owner
    // is this pane's controller; otherwise reset silently (this runs
    // during build) and derive fresh state below.
    final owner = _session.targetDocumentOwner;
    if (owner != null && !identical(owner, _doc)) {
      _session.resetForNewLoadSilently();
      _lastSelectionTargetId = null;
    }
    final beforeTargetId = _session.targetId;
    final beforeTargetPath = _session.targetPath == null
        ? null
        : List<Object>.of(_session.targetPath!);
    final beforeMatches = _session.searchMatches;
    final beforeError = _session.searchError;
    final beforeCurrent = _session.currentSearchMatchIndex;
    final beforeSelected = _session.selectedRowIds;
    final beforeAnchor = _session.selectionAnchorId;
    final beforeActiveRow = _session.activeRowId;
    final beforeRowCount = _session.rowCount;
    final beforeDisplayedRowCount = _session.displayedRowCount;
    final beforeFormattedTargetPath = _session.formattedTargetPath;
    final beforeColumns = _session.columns;

    final targets = _stagedTargets(document);
    if (targets.isEmpty) {
      // No target: release the previous target's row/column/match stages so
      // an old document is not retained by a cache nothing can use.
      _resetRowStages();
      // Preserve the target path and query for undo, but no row or match
      // remains actionable when an edit removes the last array.
      final hadActiveRow = _session.activeRowId != null;
      _session.setActiveRowSilently(null);
      _session.clearRowSelectionSilently();
      _session.updateSearchMatchesSilently(const [], null);
      _session.setStatusSilently(
        formattedTargetPath: null,
        rowCount: 0,
        displayedRowCount: 0,
      );
      _session.setColumnsSilently(const []);
      _lastDisplayedRows = const [];
      _lastColumns = const [];
      if (hadActiveRow ||
          beforeSelected.isNotEmpty ||
          beforeAnchor != null ||
          beforeMatches.isNotEmpty ||
          beforeError != null ||
          beforeRowCount != 0 ||
          beforeDisplayedRowCount != 0 ||
          beforeFormattedTargetPath != null ||
          beforeColumns.isNotEmpty) {
        _scheduleDerivedNotify(_session);
      }
      final derived = _TableDerived(
        targets: targets,
        target: null,
        rows: const [],
        columns: const [],
        displayTrie: _ColumnTrieNode(),
        hiddenCount: 0,
        displayedRows: const [],
        matchedCells: null,
      );
      _derived = derived;
      _storeDerivedKey(document);
      return derived;
    }
    final target = _resolveTarget(document, targets);
    final resolvedPath = _pathOf(document, target);
    if (_session.targetId != target.id ||
        !_samePath(_session.targetPath, resolvedPath) ||
        !identical(_session.targetDocumentOwner, _doc)) {
      _session.setTargetSilently(
        id: target.id,
        path: resolvedPath,
        loadGeneration: _doc.loadGeneration,
        documentOwner: _doc,
      );
    }
    final rows = _stagedRows(document, target);
    final allColumns = _stagedDiscoveredColumns(document, rows);
    final (columns, displayTrie) = _stagedDisplayColumns(allColumns);
    _session.setColumnsSilently([
      for (final column in columns)
        JsonTableColumn.internal(
          id: column.id,
          segments: column.segments,
          label: column.label,
        ),
    ]);
    final hiddenCount = allColumns.length - columns.length;
    final sortedRows = _stagedSortedRows(document, rows, allColumns);
    // Table search: matches are computed over every row in displayed
    // (sorted) order, then stored silently in the session so they
    // recompute after edits, undo, sorting, and scope changes.
    final searchResult = _stagedTableMatches(
      document,
      sortedRows,
      columns,
      displayTrie,
    );
    _session.updateSearchMatchesSilently(
      searchResult.matches,
      searchResult.error,
    );
    var displayedRows = sortedRows;
    if (_session.filterToMatches &&
        _session.searchQuery.isNotEmpty &&
        searchResult.error == null) {
      final matchedRowIds = {
        for (final match in searchResult.matches) match.rowId,
      };
      displayedRows = [
        for (final row in sortedRows)
          if (matchedRowIds.contains(row.id)) row,
      ];
    }
    _lastDisplayedRows = displayedRows;
    _lastColumns = columns;
    _session.setStatusSilently(
      formattedTargetPath: document.formatPath(target),
      rowCount: rows.length,
      displayedRowCount: displayedRows.length,
    );
    if (widget.options.enableSelection) {
      if (_lastSelectionTargetId != null &&
          _lastSelectionTargetId != target.id) {
        _session.clearRowSelectionSilently();
      }
      _lastSelectionTargetId = target.id;
      if (_session.hasSelection || _session.selectionAnchorId != null) {
        _session.intersectSelectionSilently({
          for (final row in displayedRows) row.id,
        });
      }
    } else {
      _lastSelectionTargetId = target.id;
    }
    final derivedChanged =
        beforeTargetId != _session.targetId ||
        !_samePath(beforeTargetPath, _session.targetPath) ||
        !_sameMatches(beforeMatches, _session.searchMatches) ||
        beforeError != _session.searchError ||
        beforeCurrent != _session.currentSearchMatchIndex ||
        !_sameIds(beforeSelected, _session.selectedRowIds) ||
        beforeAnchor != _session.selectionAnchorId ||
        beforeActiveRow != _session.activeRowId ||
        beforeRowCount != _session.rowCount ||
        beforeDisplayedRowCount != _session.displayedRowCount ||
        beforeFormattedTargetPath != _session.formattedTargetPath ||
        !_sameColumns(beforeColumns, _session.columns);
    if (derivedChanged) _scheduleDerivedNotify(_session);

    final derived = _TableDerived(
      targets: targets,
      target: target,
      rows: rows,
      columns: columns,
      displayTrie: displayTrie,
      hiddenCount: hiddenCount,
      displayedRows: displayedRows,
      matchedCells: searchResult.matchedCells,
    );
    _derived = derived;
    _storeDerivedKey(document);
    return derived;
  }

  bool _derivedNotifyScheduled = false;
  JsonTableSession? _pendingDerivedSession;

  /// Schedules a post-frame session notification for derived state the
  /// build synchronized silently (target, matches, selection), so
  /// external session listeners hear about recomputed matches without
  /// any notification firing during build.
  void _scheduleDerivedNotify(JsonTableSession session) {
    _pendingDerivedSession = session;
    if (_derivedNotifyScheduled) return;
    _derivedNotifyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _derivedNotifyScheduled = false;
      final pending = _pendingDerivedSession;
      _pendingDerivedSession = null;
      if (!mounted || pending == null || !identical(pending, _sessionState)) {
        return;
      }
      _notifyingDerived = true;
      try {
        pending.notifyDerivedChanged();
      } finally {
        _notifyingDerived = false;
      }
    });
  }

  static bool _sameMatches(
    List<JsonTableSearchMatch> a,
    List<JsonTableSearchMatch> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameIds(Set<JsonNodeId> a, Set<JsonNodeId> b) =>
      identical(a, b) || (a.length == b.length && a.containsAll(b));

  static bool _sameColumns(List<JsonTableColumn> a, List<JsonTableColumn> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Binds [document] from the host builder.
  void _bindDocument(JsonDocumentController document) {
    if (identical(_listenedDocument, document) && _bound) {
      _document = document;
      return;
    }
    final previousDocument = _listenedDocument;
    final swapped = previousDocument != null;
    final previousSession = _sessionState;
    final previousOwned = _ownsSession;
    if (previousSession != null) {
      _sessionBinding?.release();
      _sessionBinding = null;
      previousSession.removeListener(_onSessionChanged);
      if (previousOwned) {
        previousSession.dispose();
      } else {
        _scheduleDetachedNotify(previousSession);
      }
      _sessionState = null;
      _bound = false;
    }
    if (previousDocument != null) _unlisten(previousDocument);
    _listenedDocument = document;
    _document = document;
    _listen(document);
    _paneListenable = Listenable.merge([
      document.documentListenable,
      document.metadataListenable,
      _viewRevision,
    ]);
    _lastDocument = document.document;
    _lastLoadGeneration = document.loadGeneration;
    final supplied = widget.session;
    final JsonTableSession session;
    if (supplied != null) {
      if (!identical(supplied.documentController, document)) {
        throw StateError(
          'JsonTable.controlled session must be bound to the supplied document',
        );
      }
      _ownsSession = false;
      session = supplied;
    } else {
      _ownsSession = true;
      session = JsonTableSession(document: document);
    }
    final JsonPaneBinding binding;
    try {
      binding = _registerSessionHandlers(session);
    } catch (_) {
      if (_ownsSession) session.dispose();
      rethrow;
    }
    session.addListener(_onSessionChanged);
    _seenSearchSteps = session.searchSteps;
    if (widget.initiallySearchVisible) session.setSearchVisibleSilently(true);
    _searchText.text = session.searchQuery;
    _sessionState = session;
    _sessionBinding = binding;
    _bound = true;
    if (swapped) {
      // Runs inside the host builder (build): reset silently so no
      // notification can schedule a rebuild during build.
      _derivedValid = false;
      _resetStages();
      _resetEdit();
    }
    _scheduleSessionStateNotify();
    _scheduleMountedStateRestore();
  }

  /// Restores a draft and scroll offsets saved by a previous mount of the
  /// same session after a keyed replacement.
  void _scheduleMountedStateRestore() {
    if (_mountedStateRestored) return;
    _mountedStateRestored = true;
    final savedOffsets = _session.mountedScrollOffsets;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _sessionBinding == null) return;
      final draft = _session.mountedDraft;
      if (draft == null) {
        _restoreScrollOffsets(savedOffsets);
        return;
      }
      final document = _doc.document;
      final row = draft.rowId == null ? null : document.nodeById(draft.rowId!);
      _TableColumn? column;
      for (final candidate in _lastColumns) {
        if (listEquals(candidate.segments, draft.segments)) {
          column = candidate;
          break;
        }
      }
      if (row == null || column == null) {
        _session.clearMountedDraft();
        _restoreScrollOffsets(savedOffsets);
        return;
      }
      final cell = _resolveSegments(document, row, column.segments);
      _restoringMountedState = true;
      _beginEdit(row, column, cell, focus: false);
      _restoringMountedState = false;
      if (_editingColumn == null) return;
      if (_editingNodeId != draft.nodeId) {
        _cancelEdit();
        _restoreScrollOffsets(savedOffsets);
        return;
      }
      setState(() {
        _cellText.value = TextEditingValue(
          text: draft.text,
          selection: TextSelection.collapsed(offset: draft.text.length),
        );
        _expandedEditor = draft.expanded;
        _dirty = draft.dirty;
        _editingInitialCaptured = draft.initialCaptured;
        _editingInitialValue = draft.initialValue;
        _cellError = null;
      });
      _saveMountedDraft();
      _restoreScrollOffsets(savedOffsets);
    });
  }

  void _restoreScrollOffsets(
    ({double horizontal, double vertical}) offsets, {
    int attempt = 0,
  }) {
    if (offsets.vertical == 0 && offsets.horizontal == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      var pending = false;
      if (offsets.vertical != 0) {
        final position = _tableVScroll.hasClients
            ? _tableVScroll.position
            : null;
        if (position != null &&
            position.hasContentDimensions &&
            position.maxScrollExtent > 0) {
          _tableVScroll.jumpTo(
            offsets.vertical.clamp(0.0, position.maxScrollExtent),
          );
        } else {
          pending = true;
        }
      }
      if (offsets.horizontal != 0) {
        final position = _tableHScroll.hasClients
            ? _tableHScroll.position
            : null;
        if (position != null &&
            position.hasContentDimensions &&
            position.maxScrollExtent > 0) {
          _tableHScroll.jumpTo(
            offsets.horizontal.clamp(0.0, position.maxScrollExtent),
          );
        } else {
          pending = true;
        }
      }
      if (pending && attempt < 3) {
        _restoreScrollOffsets(offsets, attempt: attempt + 1);
      }
    });
  }

  /// Reacts to document changes under a possible cell edit.
  ///
  /// Metadata-only notifications (markClean, clearHistory) keep the same
  /// document identity and never discard the draft. A fresh load resets
  /// the session. A content change that removes the editing target resets
  /// the editor; other changes keep the draft and [_commitEdit]
  /// revalidates it against the value captured when editing began.
  void _onDocumentChanged() {
    if (!mounted) return;
    final document = _doc.document;
    final generation = _doc.loadGeneration;
    final freshLoad = generation != _lastLoadGeneration;
    _lastLoadGeneration = generation;
    final identityChanged = !identical(document, _lastDocument);
    _lastDocument = document;
    if (!identityChanged && !freshLoad) return;
    _ensureDerived(document);
    if (_editingColumn == null) return;
    final nodeMissing =
        _editingNodeId != null && document.nodeById(_editingNodeId!) == null;
    final rowMissing =
        _editingRowId != null && document.nodeById(_editingRowId!) == null;
    if (nodeMissing || rowMissing || freshLoad) {
      setState(_resetEdit);
    }
  }

  void _listen(JsonDocumentController document) {
    document.documentListenable.addListener(_onDocumentChanged);
    document.core.revealListenable.addListener(_onReveal);
  }

  void _unlisten(JsonDocumentController document) {
    document.documentListenable.removeListener(_onDocumentChanged);
    document.core.revealListenable.removeListener(_onReveal);
  }

  /// Scrolls to the node of `JsonDocumentController.revealNode`, in the array
  /// on screen or the closest one around the node.
  void _onReveal() {
    final node = _doc.core.revealTarget;
    // An open cell stays where it is.
    if (!mounted || node == null || _editingColumn != null) return;
    final document = _doc.document;
    final around = <JsonNode>[];
    for (JsonNode? n = node; n != null; n = document.parentOf(n)) {
      around.add(n);
    }
    var target = around.indexWhere((n) => n.id == _session.targetId);
    if (target < 0) {
      target = around.indexWhere(
        (n) => n.isArray && _allChildrenObjects(document.nodes, n),
      );
      if (target < 0 ||
          !_selectTargetFromSession(_pathOf(document, around[target]))
              .succeeded) {
        return;
      }
    }
    if (target == 0) return;
    final row = around[target - 1];
    final cell = [
      for (final n in around.take(target - 1).toList().reversed)
        n.key ?? n.arrayIndex,
    ];
    if (_session.filterToMatches &&
        !_lastDisplayedRows.any((shown) => shown.id == row.id)) {
      _session.setFilterToMatches(false);
    }
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        _scrollToCell(
          row.id,
          _lastColumns.indexWhere((column) {
            final segments = column.segments;
            if (segments.isEmpty || segments.length > cell.length) return false;
            for (var i = 0; i < segments.length; i++) {
              if (segments[i] != cell[i]) return false;
            }
            return true;
          }),
        );
      })
      ..ensureVisualUpdate();
  }

  static bool _allChildrenObjects(List<JsonNode> nodes, JsonNode parent) {
    if (!parent.isCollection) return false;
    var index = parent.flatIndex + 1;
    final end = math.min(parent.subtreeEndIndex, nodes.length);
    while (index < end) {
      final child = nodes[index];
      if (!child.isObject) return false;
      index = child.isCollection && child.subtreeEndIndex >= index
          ? child.subtreeEndIndex + 1
          : index + 1;
    }
    return true;
  }

  List<JsonNode> _targets(JsonDocument document) {
    final nodes = document.nodes;
    bool canTabulate(JsonNode n) => n.isArray && _allChildrenObjects(nodes, n);
    final explicitPath = widget.options.targetPath;
    if (explicitPath != null) {
      final node = document.nodeAtPath(explicitPath);
      return node != null && canTabulate(node) ? [node] : [];
    }
    final root = document.root;
    if (root == null) return [];
    if (canTabulate(root)) return [root];
    if (!root.isObject) return [];
    return [
      for (final node in nodes)
        if (canTabulate(node)) node,
    ];
  }

  /// Resolves the active array target with stable anchors.
  ///
  /// Precedence: explicit typed `targetPath`, then the session's node id
  /// (incremental edits), then the session's typed path (root replacements
  /// such as Code Apply), then the first non-empty target.
  JsonNode _resolveTarget(JsonDocument document, List<JsonNode> targets) {
    bool isTarget(JsonNode node) => _stageTargetIds.contains(node.id);
    final explicitPath = widget.options.targetPath;
    if (explicitPath != null) {
      final node = document.nodeAtPath(explicitPath);
      if (node != null && isTarget(node)) return node;
    }
    final sessionId = _session.targetId;
    if (sessionId != null) {
      final node = document.nodeById(sessionId);
      if (node != null && isTarget(node)) return node;
    }
    final sessionPath = _session.targetPath;
    if (sessionPath != null) {
      final node = document.nodeAtPath(sessionPath);
      if (node != null && isTarget(node)) return node;
      _session.clearTargetSilently();
    }
    return targets.firstWhere(
      (node) => node.childCount > 0,
      orElse: () => targets.first,
    );
  }

  /// Typed path segments from the root to [node].
  List<Object> _pathOf(JsonDocument document, JsonNode node) {
    final segments = <Object>[];
    JsonNode? current = node;
    while (current != null) {
      final segment = current.key ?? current.arrayIndex;
      if (segment == null) break;
      segments.add(segment);
      final parentId = current.parentId;
      current = parentId == null ? null : document.nodeById(parentId);
    }
    return segments.reversed.toList();
  }

  bool _allowed(JsonNode node, JsonEditAction action) =>
      !widget.readOnly && (widget.canEdit?.call(node, action) ?? true);

  // Resolve the actual insertion parent and its permission separately so a
  // denied commit can report permissionRestricted instead of looking
  // structurally invalid. A missing leaf under a scalar or an incompatible
  // collection cannot be inserted at all.
  ({JsonNode parent, bool permitted})? _resolveInsertParent(
    JsonNode row,
    List<Object> segments,
  ) {
    var node = row;
    for (final segment in segments) {
      if (segment is String ? !node.isObject : !node.isArray) return null;
      final child = _childAtSegment(_doc.document, node, segment);
      if (child == null) {
        if (segment is int && segment > node.childCount) return null;
        return (
          parent: node,
          permitted: _allowed(node, JsonEditAction.insertInside),
        );
      }
      node = child;
    }
    return null;
  }

  JsonNode? _insertParent(JsonNode row, List<Object> segments) {
    final resolved = _resolveInsertParent(row, segments);
    return resolved != null && resolved.permitted ? resolved.parent : null;
  }

  bool _canEditCell(JsonNode row, _TableColumn column, JsonNode? cell) {
    if (widget.readOnly) return false;
    if (cell == null) return _insertParent(row, column.segments) != null;
    return !cell.isCollection &&
        !cell.isCircularReference &&
        _allowed(cell, JsonEditAction.editValue);
  }

  void _toggleBoolean(JsonNode row, _TableColumn column, JsonNode cell) {
    if (!_canEditCell(row, column, cell) || !_leaveCell()) return;
    final current = _doc.document.nodeById(cell.id);
    if (current == null ||
        current.value is! bool ||
        !_allowed(current, JsonEditAction.editValue)) {
      return;
    }
    _finishEdit(_doc.setValue(current.id, !(current.value as bool)));
  }

  void _cycleSort(JsonTableColumnId columnId) {
    if (!_leaveCell()) return;
    if (_sortColumnId != columnId) {
      _session.setSort(columnId, ascending: true);
    } else if (_sortAscending) {
      _session.setSort(columnId, ascending: false);
    } else {
      _session.setSort(null, ascending: true);
    }
  }

  /// Validates the cell draft once for a guarded mode transition.
  bool _tryLeaveCell() => _leaveCell();

  bool _gateAllowsHistory({required bool redo}) {
    final gate = widget.canEdit;
    if (gate == null) return true;
    final entry = redo ? _doc.peekRedo : _doc.peekUndo;
    if (entry == null) return true;
    return historyEditAllowed(
      edit: entry.edit,
      current: _doc.document,
      restored: entry.document,
      gate: gate,
      undo: !redo,
      affectedNodeId: entry.affectedNodeId,
    );
  }

  bool _canUndoFromSession() =>
      !widget.readOnly && _gateAllowsHistory(redo: false) && _doc.canUndo;

  bool _canRedoFromSession() =>
      !widget.readOnly && _gateAllowsHistory(redo: true) && _doc.canRedo;

  JsonTableEditResult _undoFromSession({required bool redo}) {
    if (widget.readOnly) {
      return const JsonTableEditResult.failure(JsonTableEditFailure.readOnly);
    }
    if (!_gateAllowsHistory(redo: redo)) {
      return JsonTableEditResult.failure(
        JsonTableEditFailure.permissionRestricted,
        message: _resolveStrings(context).edit.permissionRestricted,
      );
    }
    if (_editingColumn != null) {
      _cancelEdit();
      return const JsonTableEditResult.success(count: 1);
    }
    final applied = redo ? _doc.redo() : _doc.undo();
    if (!applied) {
      return JsonTableEditResult.failure(
        redo
            ? JsonTableEditFailure.nothingToRedo
            : JsonTableEditFailure.nothingToUndo,
      );
    }
    return const JsonTableEditResult.success(count: 1);
  }

  /// Toolbar undo routed to the active editor: while a cell draft is open
  /// it cancels that draft instead of touching document history.
  void _tableUndo() {
    _undoFromSession(redo: false);
  }

  /// Toolbar redo, mirroring [_tableUndo]: an open cell draft is cancelled
  /// first and document history is left untouched in the same command.
  void _tableRedo() {
    _undoFromSession(redo: true);
  }

  bool _leaveCell() {
    if (_editingColumn == null) return true;
    if (!_dirty) {
      _cancelEdit();
      return true;
    }
    _commitEdit();
    return _editingColumn == null;
  }

  void _saveMountedDraft() {
    final session = _sessionState;
    final column = _editingColumn;
    if (session == null || column == null) return;
    session.saveMountedDraft(
      text: _cellText.text,
      nodeId: _editingNodeId,
      rowId: _editingRowId,
      segments: column.segments,
      expanded: _expandedEditor,
      dirty: _dirty,
      initialCaptured: _editingInitialCaptured,
      initialValue: _editingInitialValue,
    );
  }

  void _beginEdit(
    JsonNode row,
    _TableColumn column,
    JsonNode? cell, {
    bool focus = true,
  }) {
    if (!_canEditCell(row, column, cell) || !_leaveCell()) return;
    // Editing a cell hides the Find panel (query and matches are kept).
    _session.setSearchVisibleSilently(false);
    final text = cell == null ? '' : _cellDisplayText(cell);
    _session.setActiveRow(row.id);
    _editingInitialValue = cell?.exactValue;
    _editingInitialCaptured = cell != null;
    setState(() {
      _editingNodeId = cell?.id;
      _editingRowId = row.id;
      _editingColumn = column;
      _expandedEditor = text.contains('\n') || text.length > 80;
      _editorAutofocus = focus;
      _cellError = null;
      _dirty = false;
      _cellText.value = TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      );
    });
    _saveMountedDraft();
    if (focus) _focusEditor();
    _setTransitionGuard(_tryLeaveCell);
  }

  void _focusEditor() {
    if (_restoringMountedState) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _cellFocus.context;
      if (!mounted || _editingColumn == null || ctx == null || !ctx.mounted) {
        return;
      }
      _cellFocus.requestFocus();
      final activeCtx = _cellFocus.context;
      if (activeCtx == null || !activeCtx.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          activeCtx,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
      unawaited(
        Scrollable.ensureVisible(
          activeCtx,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ),
      );
    });
  }

  void _moveCell(
    List<JsonNode> rows,
    List<_TableColumn> columns,
    bool backwards,
  ) {
    final rowIndex = rows.indexWhere((row) => row.id == _editingRowId);
    final columnIndex = columns.indexWhere(
      (column) => column.identity == _editingColumn?.identity,
    );
    if (rowIndex < 0 || columnIndex < 0) return;
    final step = backwards ? -1 : 1;
    var index = rowIndex * columns.length + columnIndex + step;
    if (!_leaveCell()) return;
    final document = _doc.document;
    while (index >= 0 && index < rows.length * columns.length) {
      final row = document.nodeById(rows[index ~/ columns.length].id);
      final column = columns[index % columns.length];
      if (row != null) {
        final cell = _resolveSegments(document, row, column.segments);
        if (_canEditCell(row, column, cell)) {
          _beginEdit(row, column, cell);
          return;
        }
      }
      index += step;
    }
  }

  void _changed(String _) {
    _dirty = true;
    _saveMountedDraft();
    if (_cellError != null) setState(() => _cellError = null);
  }

  void _beginEditFirstCell(JsonNode row, List<_TableColumn> columns) {
    final document = _doc.document;
    for (final column in columns) {
      final cell = _resolveSegments(document, row, column.segments);
      if (cell != null && _canEditCell(row, column, cell)) {
        _beginEdit(row, column, cell);
        return;
      }
    }
  }

  void _resetEdit() {
    final rowId = _editingRowId;
    final column = _editingColumn;
    if (rowId != null &&
        column != null &&
        (_cellFocus.hasFocus || _editingInitialValue is bool)) {
      // The keyboard goes back to where it came from.
      _focusCell(rowId, column);
    }
    _noticeMessage = null;
    _setTransitionGuard(null);
    _editingInitialValue = null;
    _editingInitialCaptured = false;
    _editingNodeId = null;
    _editingRowId = null;
    _editingColumn = null;
    _expandedEditor = false;
    _editorAutofocus = true;
    _dirty = false;
    _cellError = null;
    _sessionState?.clearMountedDraft();
  }

  void _cancelEdit() => setState(_resetEdit);

  /// Opens the values the schema allows. Picking one ends the edit, as
  /// picking true or false does.
  Widget _buildChoicesButton(
    List<Object> choices,
    Object? current,
    JsonEditorStyle style,
    JsonEditorStrings strings,
  ) => Builder(
    builder: (context) => Semantics(
      button: true,
      label: strings.edit.allowedValues,
      excludeSemantics: true,
      child: Tooltip(
        message: strings.edit.allowedValues,
        excludeFromSemantics: true,
        child: GestureDetector(
          key: const ValueKey('jsonTableChoices'),
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final box = context.findRenderObject()! as RenderBox;
            final rowId = _editingRowId;
            final column = _editingColumn;
            final picked = await showJsonValuePicker(
              context,
              anchor: box.localToGlobal(Offset.zero) & box.size,
              values: choices,
              current: current,
              style: style,
              strings: strings,
            );
            // The cell may have been left or reloaded behind the list.
            if (!mounted ||
                _editingRowId != rowId ||
                !identical(_editingColumn, column)) {
              return;
            }
            _cellFocus.requestFocus();
            if (picked == null) return;
            _cellText.text = jsonPickerValueText(picked);
            _changed(_cellText.text);
            _commitEdit();
          },
          child: Icon(style.icons.expanded, size: 16),
        ),
      ),
    ),
  );

  void _reject(String message) {
    setState(() => _cellError = message);
    _focusEditor();
  }

  void _finishEdit(JsonEditResult result) {
    if (result.applied) {
      _cancelEdit();
      return;
    }
    final labels = _resolveStrings(context).edit;
    final validation = result.validation;
    final message = validation.source == JsonEditValidationSource.validator
        ? validation.message ?? labels.errorRejectedByValidator
        : labels.errorMessage(
            validation.code ?? JsonEditErrorCode.rejectedByValidator,
          );
    if (_editingNodeId != null || _editingRowId != null) {
      _reject(message);
    } else {
      setState(() => _noticeMessage = message);
    }
    widget.onEditRejected?.call(result);
  }

  void _commitEdit() {
    final controller = _doc;
    final document = controller.document;
    final node = _editingNodeId == null
        ? null
        : document.nodeById(_editingNodeId!);
    if (node != null &&
        _editingInitialCaptured &&
        !sameExactScalar(node.exactValue, _editingInitialValue)) {
      _reject(_resolveStrings(context).draftOutdated);
      return;
    }
    final parsed = parseJsonInlineValue(
      text: _cellText.text,
      node: node,
      typing: widget.options.valueTyping,
      strings: _resolveStrings(context),
    );
    if (!parsed.isValid) {
      _reject(parsed.error!);
      return;
    }
    if (_editingNodeId != null && node == null) {
      _reject(_resolveStrings(context).draftOutdated);
      return;
    }
    if (node != null) {
      if (!_allowed(node, JsonEditAction.editValue)) {
        _reject(_resolveStrings(context).edit.permissionRestricted);
        return;
      }
      if (sameExactScalar(node.exactValue, parsed.value)) {
        _cancelEdit();
        return;
      }
      _finishEdit(controller.setValue(node.id, parsed.value));
      return;
    }
    final segments = _editingNodeId == null ? _editingColumn?.segments : null;
    final row = _editingRowId == null
        ? null
        : document.nodeById(_editingRowId!);
    if (row != null && segments != null) {
      final resolved = _resolveInsertParent(row, segments);
      if (resolved != null) {
        if (!resolved.permitted) {
          _reject(_resolveStrings(context).edit.permissionRestricted);
          return;
        }
        final parent = resolved.parent;
        final remaining = segments.sublist(parent.depth - row.depth);
        final value = _nestedValue(remaining.sublist(1), parsed.value);
        final first = remaining.first;
        _finishEdit(
          first is String
              ? controller.insert(parent.id, value, key: first)
              : controller.insert(parent.id, value, index: first as int),
        );
        return;
      }
    }
    _cancelEdit();
  }

  /// Builds the nested Dart value for [rest] ending in [leaf].
  static Object? _nestedValue(List<Object> rest, Object? leaf) {
    var value = leaf;
    for (var i = rest.length - 1; i >= 0; i--) {
      final segment = rest[i];
      if (segment is String) {
        value = <String, Object?>{segment: value};
      } else {
        final index = segment as int;
        final list = List<Object?>.filled(index + 1, null);
        list[index] = value;
        value = list;
      }
    }
    return value;
  }

  String _cellDisplayText(JsonNode cell) {
    final value = cell.value;
    return value is String ? value : '$value';
  }

  void _insertRowBefore(JsonNode row) {
    if (!_allowed(row, JsonEditAction.insertBefore)) return;
    final target = _doc.document.parentOf(row);
    if (target == null) return;
    final index = row.arrayIndex ?? 0;
    _finishEdit(_doc.insert(target.id, <String, Object?>{}, index: index));
  }

  void _insertRowAfter(JsonNode row) {
    if (!_allowed(row, JsonEditAction.insertAfter)) return;
    final target = _doc.document.parentOf(row);
    if (target == null) return;
    final index = (row.arrayIndex ?? target.childCount - 1) + 1;
    _finishEdit(_doc.insert(target.id, <String, Object?>{}, index: index));
  }

  bool _canTransform(JsonNode target) =>
      target.childCount > 0 &&
      _allowed(target, JsonEditAction.transform) &&
      _allowed(target, JsonEditAction.editValue);

  /// Filters, sorts, or reshapes the array on screen.
  Future<void> _transformTarget(JsonNodeId id) async {
    if (!mounted || !_commitEdits()) return;
    final document = _doc;
    final generation = document.loadGeneration;
    final target = document.document.nodeById(id);
    if (target == null || !_canTransform(target)) return;
    final transform = await showJsonTransformDialog(
      context,
      document: document.document,
      node: target,
      style: JsonEditorTheme.resolve(context, style: widget.style),
      strings: _resolveStrings(context),
    );
    if (transform == null ||
        !mounted ||
        !identical(document, _doc) ||
        document.loadGeneration != generation) {
      return;
    }
    final current = document.document.nodeById(id);
    if (current == null || !_canTransform(current)) return;
    _finishEdit(document.transform(id, transform));
  }

  Future<void> _exportCsv(JsonNode target) async {
    if (!_commitEdits()) return;
    final document = _doc.document;
    final copied = await exportJsonCsvToClipboard(
      context,
      document: document,
      node: document.nodeById(target.id) ?? target,
      style: JsonEditorTheme.resolve(context, style: widget.style),
      strings: _resolveStrings(context),
      onFailed: () {
        if (!mounted) return;
        setState(() => _noticeMessage = _resolveStrings(context).copyFailed);
      },
    );
    if (copied != null) _showToolbarCopied();
  }

  Future<void> _pickColorForCellNode(JsonNode cell, JsonTreeHexColor hex) =>
      _pickValueForNode(cell, () => _pickHex(hex));

  Future<void> _pickColorForCellEditor(JsonTreeHexColor hex) =>
      _pickDraftValue(() => _pickHex(hex));

  Future<String?> _pickHex(JsonTreeHexColor hex) async {
    final picked = await showJsonTreeColorPicker(
      context,
      initialColor: hex.color,
      hasAlpha: hex.hasAlpha,
      style: JsonEditorTheme.resolve(context, style: widget.style),
      strings: _resolveStrings(context),
    );
    return picked == null
        ? null
        : formatJsonTreeHexColor(picked, digits: hex.digits);
  }

  Future<String?> _pickDateTime(JsonEditorDateTime initial) =>
      showJsonEditorDateTimePicker(
        context,
        initial: initial,
        style: JsonEditorTheme.resolve(context, style: widget.style),
        strings: _resolveStrings(context),
      );

  Future<void> _pickValueForNode(
    JsonNode cell,
    Future<String?> Function() pick,
  ) async {
    if (!mounted || widget.readOnly) return;
    final document = _doc;
    final generation = document.loadGeneration;
    final original = document.nodeById(cell.id);
    if (original == null || original.value != cell.value) return;
    if (!_allowed(original, JsonEditAction.editValue)) return;
    final picked = await pick();
    if (picked == null ||
        !mounted ||
        widget.readOnly ||
        !identical(document, _doc) ||
        document.loadGeneration != generation) {
      return;
    }
    final updated = document.nodeById(cell.id);
    if (updated == null ||
        updated.value != original.value ||
        picked == updated.value ||
        !_allowed(updated, JsonEditAction.editValue)) {
      return;
    }
    _finishEdit(document.setValue(cell.id, picked));
  }

  Future<void> _pickDraftValue(Future<String?> Function() pick) async {
    final row = _editingRowId;
    final column = _editingColumn;
    final value = _cellText.text;
    if (!mounted || widget.readOnly || column == null) return;
    final picked = await pick();
    if (!mounted ||
        widget.readOnly ||
        _editingRowId != row ||
        _editingColumn != column ||
        _cellText.text != value) {
      return;
    }
    if (picked != null) {
      _cellText.text = picked;
      _changed(picked);
    }
    _focusEditor();
  }

  void _changeCellType(JsonNode cell, JsonNodeKind kind) {
    if (!_allowed(cell, JsonEditAction.changeType)) return;
    if (cell.kind == kind) return;
    _finishEdit(
      _doc.changeType(
        cell.id,
        kind,
        initialValue: convertedNodeValue(
          cell,
          kind,
          encode: _doc.document.encodeNode,
        ),
      ),
    );
  }

  void _removeCell(JsonNode cell) {
    if (!_allowed(cell, JsonEditAction.remove)) return;
    _finishEdit(_doc.remove(cell.id));
  }

  Future<void> _cutCell(JsonNode cell) async {
    if (!_allowed(cell, JsonEditAction.remove)) return;
    if (!await _copyValue(cell)) return;
    if (!mounted) return;
    _finishEdit(_doc.remove(cell.id));
  }

  Future<void> _pasteCell(
    JsonNode row,
    _TableColumn column,
    JsonNode? cell,
  ) async {
    if (widget.readOnly) return;
    String? raw;
    try {
      raw = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      return;
    }
    if (!mounted || raw == null) return;
    Object? parsedValue;
    try {
      parsedValue = decodeJson(raw);
    } on FormatException {
      parsedValue = raw;
    }
    if (cell != null) {
      if (!_allowed(cell, JsonEditAction.editValue)) {
        _reject(_resolveStrings(context).edit.permissionRestricted);
        return;
      }
      _finishEdit(_doc.setValue(cell.id, parsedValue));
      return;
    }
    final resolved = _resolveInsertParent(row, column.segments);
    if (resolved == null) return;
    if (!resolved.permitted) {
      _reject(_resolveStrings(context).edit.permissionRestricted);
      return;
    }
    final parent = resolved.parent;
    final remaining = column.segments.sublist(parent.depth - row.depth);
    final value = _nestedValue(remaining.sublist(1), parsedValue);
    final first = remaining.first;
    _finishEdit(
      first is String
          ? _doc.insert(parent.id, value, key: first)
          : _doc.insert(parent.id, value, index: first as int),
    );
  }

  Future<void> _showFullCellValue(JsonNode cell) async {
    if (cell.isCollection || cell.isCircularReference) return;
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final strings = _resolveStrings(context);
    await showJsonTreeFullValueDialog(
      context: context,
      node: cell,
      valueText: _cellDisplayText(cell),
      style: style,
      strings: strings,
      onCopy: () => unawaited(_copyValue(cell)),
    );
  }

  Future<bool> _copyValue(JsonNode node) async {
    final external = widget.options.onCopyValue;
    if (external != null) {
      external(node);
      return true;
    }
    final document = _doc.document;
    final text = node.isCollection || node.isCircularReference
        ? document.encodeNode(node, indent: widget.options.copyIndent)
        : '${node.exactValue}';
    if (!await _writeClipboard(text)) return false;
    widget.onJsonCopied?.call(text);
    return true;
  }

  Future<bool> _copyPath(JsonNode node) async {
    final external = widget.options.onCopyPath;
    if (external != null) {
      external(node);
      return true;
    }
    final formats = widget.options.copyPathFormats;
    final pathText = _doc.document.formatPath(
      node,
      format: formats.isEmpty ? JsonPathFormat.jsonPath : formats.first,
    );
    if (!await _writeClipboard(pathText)) return false;
    widget.onPathCopied?.call(pathText);
    return true;
  }

  Future<bool> _writeClipboard(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      if (mounted) {
        setState(() => _noticeMessage = _resolveStrings(context).copyFailed);
      }
      return false;
    }
    if (!mounted) return true;
    final strings = _resolveStrings(context);
    if (MediaQuery.supportsAnnounceOf(context)) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          strings.copied,
          Directionality.of(context),
        ),
      );
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    return Theme(
      data: jsonEditorMaterialTheme(context, style),
      child: JsonSaveShortcut(
        onSave: widget.onSave == null || widget.readOnly
            ? null
            : _saveFromShortcut,
        child: JsonDocumentHost(
          document: widget.document,
          data: widget.data,
          dataIsSource: widget._dataIsSource,
          maxParseDepth: widget.maxParseDepth,
          maxParseNodes: widget.maxParseNodes,
          parseInIsolate: widget.parseInIsolate,
          parseNestedJsonStrings: widget.parseNestedJsonStrings,
          nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
          onChanged: widget.onChanged,
          validator: widget.validator,
          schema: widget.schema,
          strings: widget.strings,
          loadingBuilder: widget.loadingBuilder,
          errorBuilder: widget.errorBuilder,
          canRepair: !widget.readOnly && widget.canEdit == null,
          builder: (context, document) {
            _bindDocument(document);
            return _buildThemed(context);
          },
        ),
      ),
    );
  }

  Widget _buildThemed(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final strings = _resolveStrings(context);
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final muted = foreground.withValues(alpha: 0.6);

    // Paint the style's background like Tree does, so a light style on a
    // dark app (or the reverse) colors the whole pane, not just its bars.
    return ColoredBox(
      color: style.palette.background ?? Colors.transparent,
      child: ListenableBuilder(
        listenable: _paneListenable!,
        builder: (context, _) {
          final document = _doc.document;
          // Without a table there is nothing to find or copy, but history
          // still works: it may bring the table back.
          Widget withHistory(Widget child) =>
              widget.readOnly || !widget.showToolbar
              ? child
              : Column(
                  children: [
                    _buildToolbar(
                      context,
                      style: style,
                      strings: strings,
                      document: document,
                      targets: const [],
                      target: null,
                      displayedRows: const [],
                    ),
                    Expanded(child: child),
                  ],
                );
          if (document.root == null) {
            return withHistory(
              widget.emptyBuilder?.call(context) ??
                  JsonEmptyDocument(
                    document: _doc,
                    icon: Icons.table_chart_outlined,
                    // A permission gate decides per node, and there is none.
                    canStart: !widget.readOnly && widget.canEdit == null,
                    // A table needs rows with keys, so only pasting helps.
                    offerNew: false,
                    style: style,
                    strings: strings,
                    onEditRejected: widget.onEditRejected,
                  ),
            );
          }
          // Derivation (target, columns, sort, matches, selection
          // intersection) lives in _ensureDerived/_refreshDerived, driven by
          // document/session/options listeners above; this read is memoized
          // and performs zero recomputation when no input changed.
          final derived = _ensureDerived(document);
          final targets = derived.targets;
          if (targets.isEmpty) {
            return withHistory(
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.table_chart_outlined,
                      size: 28,
                      color: foreground.withValues(alpha: 0.35),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      strings.tableUnavailable,
                      key: const ValueKey('jsonTableUnavailable'),
                      style: TextStyle(color: muted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }
          final target = derived.target!;
          final rows = derived.rows;
          final columns = derived.columns;
          final hiddenCount = derived.hiddenCount;
          final displayedRows = derived.displayedRows;
          // One immutable selection snapshot and one early-exit header pass
          // per build: each row check is O(1), and the header is not walked
          // again for its semantics, value, and label. No pass runs at all
          // when row selection is disabled, nothing is selected, or there
          // are no displayed rows.
          final selectionEnabled = widget.options.enableSelection;
          final selectedRowIds = selectionEnabled
              ? _session.selectedRowIds
              : const <JsonNodeId>{};
          var headerAllSelected = false;
          bool? headerCheckboxValue = false;
          _headerScanRows = 0;
          if (selectionEnabled &&
              selectedRowIds.isNotEmpty &&
              displayedRows.isNotEmpty) {
            var anySelected = false;
            var allSelected = true;
            for (final row in displayedRows) {
              _headerScanRows++;
              if (selectedRowIds.contains(row.id)) {
                anySelected = true;
              } else {
                allSelected = false;
              }
              // Indeterminate is final: no later row can make it selected.
              if (anySelected && !allSelected) break;
            }
            headerAllSelected = allSelected;
            headerCheckboxValue = allSelected
                ? true
                : anySelected
                ? null
                : false;
          }

          final cellTextStyle = TextStyle(
            fontFamily: style.metrics.fontFamily,
            fontFamilyFallback: style.metrics.fontFamilyFallback,
            fontSize: style.metrics.fontSize,
            color: foreground,
          );
          final headerStyle = cellTextStyle.copyWith(
            fontWeight: FontWeight.w600,
          );
          final borderColor = foreground.withValues(alpha: 0.14);

          final scaledFont = MediaQuery.textScalerOf(context)
              .scale(style.metrics.fontSize);
          final rowHeight = math.max(
            _kTableRowHeight,
            (scaledFont * 1.6 + 16).ceilToDouble(),
          );
          final showCheckboxes =
              widget.options.enableSelection &&
              style.selectionIndicator == JsonEditorSelectionIndicator.checkbox;
          final indexWidth = math.max(
            (widget.options.showRowActions ? 64.0 : _kTableIndexWidth) +
                (widget.readOnly ? 0 : 12),
            rows.length.toString().length * scaledFont +
                (widget.options.showRowActions ? 36 : 12) +
                (widget.readOnly ? 0 : 12) +
                (showCheckboxes ? 36 : 0),
          );
          final columnWidth = resolveJsonTableColumnWidth(
            widget.options.columnWidth,
          );
          _lastRowHeight = rowHeight;
          final layout = _lastLayout = JsonTableColumnLayout([
            for (final column in columns)
              _session.columnWidthOf(column.label) ?? columnWidth,
          ]);
          _rowsMovable =
              !widget.readOnly &&
              _sortColumnId == null &&
              displayedRows.length == rows.length;
          _lastIndexWidth = indexWidth;

          final accent = style.palette.focusRing;
          Widget tooltipFor(String? message, Widget child) => message == null
              ? child
              : Tooltip(
                  message: message,
                  waitDuration: const Duration(milliseconds: 500),
                  child: child,
                );

          Widget headerCell(
            String label, {
            double? width,
            VoidCallback? onTap,
            bool sorted = false,
            Widget? leading,
            ValueChanged<double>? resize,
            VoidCallback? fit,
          }) {
            final sortLabel = sorted
                ? (_sortAscending
                      ? strings.edit.sortValuesAscending
                      : strings.edit.sortValuesDescending)
                : strings.edit.sort;
            final sortable = onTap != null;
            return Semantics(
              container: true,
              header: true,
              button: sortable,
              label: sortable ? label : null,
              value: sortable ? sortLabel : null,
              excludeSemantics: sortable,
              onTap: onTap,
              customSemanticsActions: resize == null
                  ? null
                  : {
                      CustomSemanticsAction(label: strings.columnWider): () =>
                          resize(40),
                      CustomSemanticsAction(
                        label: strings.columnNarrower,
                      ): () =>
                          resize(-40),
                      CustomSemanticsAction(label: strings.columnFit): fit!,
                    },
              child: tooltipFor(
                sortable ? label : null,
                InkWell(
                  onTap: onTap,
                  child: Container(
                    width: width ?? columnWidth,
                    height: rowHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: foreground.withValues(
                        alpha: sorted ? 0.12 : 0.055,
                      ),
                      border: BorderDirectional(
                        end: BorderSide(color: borderColor),
                        bottom: BorderSide(color: borderColor),
                      ),
                    ),
                    child: Row(
                      children: [
                        ?leading,
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            textAlign: onTap == null
                                ? TextAlign.center
                                : TextAlign.start,
                            overflow: TextOverflow.ellipsis,
                            style: headerStyle,
                          ),
                        ),
                        if (onTap != null)
                          SizedBox(
                            width: _kTableSortSlotWidth,
                            child: Icon(
                              !sorted
                                  ? Icons.unfold_more_rounded
                                  : _sortAscending
                                  ? Icons.arrow_upward_rounded
                                  : Icons.arrow_downward_rounded,
                              size: 16,
                              color: sorted
                                  ? style.palette.focusRing
                                  : muted.withValues(alpha: 0.45),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          Widget columnHeader(int index) {
            final column = columns[index];
            final width = layout.widths[index];
            final header = headerCell(
              column.label,
              width: width,
              sorted: _sortColumnId == column.id,
              onTap: () => _cycleSort(column.id),
              resize: widget.options.resizableColumns
                  ? (delta) => _resizeColumn(column, width + delta)
                  : null,
              fit: () => _fitColumn(column, headerStyle),
            );
            if (!widget.options.resizableColumns) return header;
            return _ResizableHeader(
              key: ValueKey('jsonTableHeader-${column.label}'),
              width: width,
              color: accent,
              onResize: (width) => _resizeColumn(column, width),
              onFit: () => _fitColumn(column, headerStyle),
              child: header,
            );
          }

          final editing = _editingColumn;
          final activeNode = _editingNodeId == null
              ? null
              : document.nodeById(_editingNodeId!);
          final isBoolean =
              activeNode?.kind == JsonNodeKind.boolean &&
              widget.options.valueTyping == JsonValueTyping.preserve;
          final activeRow = _editingRowId == null
              ? null
              : document.nodeById(_editingRowId!);
          final path = editing == null || activeRow == null
              ? ''
              : activeNode == null
              ? '${document.formatPath(activeRow)}${editing.label.startsWith('[') ? '' : '.'}${editing.label}'
              : document.formatPath(activeNode);

          final choices = activeNode == null
              ? const <Object>[]
              : jsonSchemaChoices(
                  _doc.schemaForNode(activeNode),
                  activeNode.kind,
                );

          Widget editor() {
            final errorColor =
                style.palette.error ?? Theme.of(context).colorScheme.error;
            return Focus(
              onKeyEvent: (node, event) {
                if (event is! KeyDownEvent) return KeyEventResult.ignored;
                if (event.logicalKey == LogicalKeyboardKey.escape) {
                  _cancelEdit();
                } else if (event.logicalKey == LogicalKeyboardKey.tab) {
                  _moveCell(
                    displayedRows,
                    columns,
                    HardwareKeyboard.instance.isShiftPressed,
                  );
                } else if (event.logicalKey == LogicalKeyboardKey.enter &&
                    (HardwareKeyboard.instance.isControlPressed ||
                        HardwareKeyboard.instance.isMetaPressed)) {
                  _commitEdit();
                } else {
                  return KeyEventResult.ignored;
                }
                return KeyEventResult.handled;
              },
              child: isBoolean
                  ? Row(
                      children: [
                        for (final value in ['true', 'false'])
                          Expanded(
                            child: InkWell(
                              autofocus: _cellText.text == value,
                              onTap: () {
                                _cellText.text = value;
                                _commitEdit();
                              },
                              child: Container(
                                alignment: Alignment.center,
                                color: _cellText.text == value
                                    ? accent.withValues(alpha: 0.18)
                                    : null,
                                child: Text(
                                  value,
                                  style: style.booleanTextStyle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                      ],
                    )
                  : Semantics(
                      label: strings.edit.editValueOf(path),
                      child: TextField(
                        key: const ValueKey('jsonTableCellField'),
                        controller: _cellText,
                        focusNode: _cellFocus,
                        autofocus: _editorAutofocus,
                        autocorrect: false,
                        enableSuggestions: false,
                        smartQuotesType: SmartQuotesType.disabled,
                        smartDashesType: SmartDashesType.disabled,
                        minLines: _expandedEditor ? 2 : 1,
                        maxLines: _expandedEditor ? 5 : 1,
                        keyboardType: _expandedEditor
                            ? TextInputType.multiline
                            : activeNode?.kind == JsonNodeKind.number &&
                                  widget.options.valueTyping ==
                                      JsonValueTyping.preserve
                            ? const TextInputType.numberWithOptions(
                                decimal: true,
                                signed: true,
                              )
                            : TextInputType.text,
                        style: cellTextStyle,
                        cursorColor: accent,
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: accent.withValues(alpha: 0.06),
                          border: InputBorder.none,
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(
                              color: _cellError == null ? accent : errorColor,
                              width: 1.5,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          suffixIcon: choices.isEmpty
                              ? null
                              : _buildChoicesButton(
                                  choices,
                                  activeNode!.value,
                                  style,
                                  strings,
                                ),
                          suffixIconConstraints: const BoxConstraints(
                            minWidth: 26,
                            minHeight: 24,
                          ),
                        ),
                        onChanged: _changed,
                        onSubmitted: (_) => _commitEdit(),
                      ),
                    ),
            );
          }

          final gridContent = LayoutBuilder(
            builder: (context, constraints) {
              final viewportWidth = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : MediaQuery.sizeOf(context).width;
              final totalWidth =
                  indexWidth +
                  layout.total +
                  (hiddenCount > 0 ? columnWidth : 0);
              _lastViewportWidth = viewportWidth;
              _lastNotifiedColRange = _computeVisibleCols(
                viewportWidth,
                indexWidth,
                layout,
              );
              ({int start, int end}) currentColRange() {
                final raw = _lastNotifiedColRange;
                final start = raw.start.clamp(0, columns.length);
                final end = raw.end.clamp(start, columns.length);
                return (start: start, end: end);
              }

              final editingIdentity = editing?.identity;
              int? editingColumnIndex;
              if (editingIdentity != null) {
                for (var i = 0; i < columns.length; i++) {
                  if (columns[i].identity == editingIdentity) {
                    editingColumnIndex = i;
                    break;
                  }
                }
              }
              final matchedCells = derived.matchedCells;
              final currentSearchMatch = _session.currentSearchMatch;
              final activeRowId = _session.activeRowId;
              final rowTheme = _TableRowThemeData.from(
                scheme: Theme.of(context).colorScheme,
                textScaler: MediaQuery.textScalerOf(context),
                scaledBaseFont: scaledFont,
                style: style,
                foreground: foreground,
                muted: muted,
                borderColor: borderColor,
                cellTextStyle: cellTextStyle,
                activeColor: accent,
              );
              final viewport = JsonEditorViewport(
                key: ValueKey(target.id),
                width: totalWidth,
                horizontalController: _tableHScroll,
                verticalController: _tableVScroll,
                rowHeight: rowHeight,
                count: displayedRows.length,
                showScrollbar: widget.showScrollbar,
                thumbVisibility: widget.scrollbarThumbVisibility,
                header: Row(
                  children: [
                    headerCell(
                      strings.tableRowIndexHeader,
                      width: indexWidth,
                      leading: showCheckboxes
                          ? Semantics(
                              label: headerAllSelected
                                  ? strings.clearSelection
                                  : strings.selectAllRows,
                              child: Focus(
                                canRequestFocus: false,
                                onKeyEvent: (node, event) {
                                  if (event is! KeyDownEvent) {
                                    return KeyEventResult.ignored;
                                  }
                                  final key = event.logicalKey;
                                  if (key == LogicalKeyboardKey.space ||
                                      key == LogicalKeyboardKey.enter) {
                                    _toggleSelectAllFiltered();
                                    return KeyEventResult.handled;
                                  }
                                  return KeyEventResult.ignored;
                                },
                                child: Checkbox(
                                  key: const ValueKey('jsonTableSelectAll'),
                                  value: headerCheckboxValue,
                                  tristate: true,
                                  semanticLabel: headerAllSelected
                                      ? strings.clearSelection
                                      : strings.selectAllRows,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (_) => _toggleSelectAllFiltered(),
                                ),
                              ),
                            )
                          : null,
                    ),
                    if (columns.length <= _kTableVirtualizeColumnsThreshold)
                      for (var i = 0; i < columns.length; i++) columnHeader(i)
                    else
                      SizedBox(
                        width: layout.total,
                        child: ValueListenableBuilder<int>(
                          valueListenable: _colRangeTick,
                          builder: (context, _, _) {
                            final range = currentColRange();
                            final start = range.start;
                            final end = range.end;
                            return Row(
                              children: [
                                if (start > 0)
                                  SizedBox(width: layout.starts[start]),
                                for (var i = start; i < end; i++)
                                  columnHeader(i),
                                if (end < columns.length)
                                  SizedBox(
                                    width: layout.span(end, layout.count),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    if (hiddenCount > 0) headerCell('+$hiddenCount'),
                  ],
                ),
                buildRow: (context, index) {
                  final row = displayedRows[index];
                  final cells = List<JsonNode?>.filled(columns.length, null);
                  _fillRowCells(
                    document,
                    row,
                    derived.displayTrie,
                    cells,
                    widget.options.flattenNested,
                  );
                  return _JsonTreeTableRow(
                    key: ValueKey('jsonTableRow-${row.id.index}'),
                    rowNode: row,
                    columns: columns,
                    cells: cells,
                    hiddenCount: hiddenCount,
                    style: style,
                    strings: strings,
                    readOnly: widget.readOnly,
                    layout: layout,
                    hiddenWidth: columnWidth,
                    rowHeight: rowHeight,
                    indexWidth: indexWidth,
                    alternate: index.isOdd,
                    markOf: _doc.core.markIndex.markOf,
                    canEditCell: (column, cell) =>
                        _canEditCell(row, column, cell),
                    canAct: (action) => _allowed(row, action),
                    canActNode: _allowed,
                    cellTextStyle: cellTextStyle,
                    rowTheme: rowTheme,
                    editingColumnIndex: row.id == _editingRowId
                        ? editingColumnIndex
                        : null,
                    colRangeTick: _colRangeTick,
                    visibleColRange: currentColRange,
                    editor: _expandedEditor ? null : editor,
                    activeColor: accent,
                    showRowActions: widget.options.showRowActions,
                    actionsEnabled: editing == null,
                    rowActionsVisibility: widget.options.rowActionsVisibility,
                    viewportWidth: viewportWidth,
                    onBeginEdit: _beginEdit,
                    onCellKey: _onCellKey,
                    onToggleBoolean: _toggleBoolean,
                    valueBuilder:
                        widget.options.valueBuilder == null &&
                            !widget.options.showColorSwatches &&
                            !widget.options.showDateTimeIcons
                        ? null
                        : (context, details) {
                            final custom = widget.options.valueBuilder?.call(
                              context,
                              details,
                            );
                            if (custom != null) return custom;
                            final canPick =
                                !widget.readOnly &&
                                _allowed(
                                  details.node,
                                  JsonEditAction.editValue,
                                );
                            if (widget.options.showColorSwatches) {
                              final swatch = buildJsonTreeHexColorSwatch(
                                node: details.node,
                                style: details.style,
                                strings: details.strings,
                                fontSize: details.fontSize,
                                rowHeight: details.rowHeight,
                                onPickColor: canPick
                                    ? (n, hex) => unawaited(
                                        _pickColorForCellNode(n, hex),
                                      )
                                    : null,
                              );
                              if (swatch != null) return swatch;
                            }
                            if (!widget.options.showDateTimeIcons) return null;
                            return buildJsonEditorDateTimeIcon(
                              node: details.node,
                              style: details.style,
                              strings: details.strings,
                              fontSize: details.fontSize,
                              rowHeight: details.rowHeight,
                              onPick: canPick
                                  ? (n, dateTime) => unawaited(
                                      _pickValueForNode(
                                        n,
                                        () => _pickDateTime(dateTime),
                                      ),
                                    )
                                  : null,
                            );
                          },
                    onPickCellColor: _pickColorForCellNode,
                    onPickCellDateTime: (cell, initial) =>
                        _pickValueForNode(cell, () => _pickDateTime(initial)),

                    onEditFirstCell: (row) => _beginEditFirstCell(row, columns),
                    onInsertRowBefore: _insertRowBefore,
                    onInsertRowAfter: _insertRowAfter,
                    onDuplicateRow: (row) =>
                        _finishEdit(_doc.duplicate(row.id)),
                    onRemoveRow: (row) => _finishEdit(_doc.remove(row.id)),
                    onChangeCellType: _changeCellType,
                    onRemoveCell: _removeCell,
                    onCutCell: _cutCell,
                    onPasteCell: _pasteCell,
                    onShowFullCellValue: _showFullCellValue,
                    onCopyValue: _copyValue,
                    onCopyPath: _copyPath,
                    selectionEnabled: widget.options.enableSelection,
                    showCheckboxes: showCheckboxes,
                    selectOnRowTap: widget.options.selectOnRowTap,
                    rowSelected: selectedRowIds.contains(row.id),
                    selectionCount: selectedRowIds.length,
                    onDuplicateSelected: _duplicateSelectedRowsFromSession,
                    onRemoveSelected: _removeSelectedRowsFromSession,
                    onCopySelected: _copySelectionWithFeedback,
                    toggleRowSelection: () => _onRowCheckboxChanged(row, false),
                    isActiveRow: activeRowId == row.id,
                    matchedColumns: matchedCells?[row.id],
                    activeMatchColumn: currentSearchMatch?.rowId == row.id
                        ? _identityForColumnId(currentSearchMatch!.columnId)
                        : null,
                    onRowTap: () {
                      if (widget.options.enableSelection) {
                        _session.setSelectionAnchor(row.id);
                      }
                      if (_session.activeRowId != row.id) {
                        _session.setActiveRow(row.id);
                      }
                      if (!_gridFocus.hasFocus) _gridFocus.requestFocus();
                    },
                    onRowCheckboxChanged: (row, shift) =>
                        _onRowCheckboxChanged(row, shift),
                    onRowSelectTap:
                        ({required bool shift, required bool replace}) {
                          _onRowCheckboxChanged(row, shift, replace: replace);
                          // Shortcuts act on the selection just made.
                          if (!_gridFocus.hasFocus) _gridFocus.requestFocus();
                        },
                    onDragStart:
                        _rowsMovable && _allowed(row, JsonEditAction.move)
                        ? (event) => _startRowDrag(event, row, index)
                        : null,
                    canMoveRow: (row, down) =>
                        _moveGap(row, down: down) != null,
                    onMoveRow: (row, down) => _moveRowBy(row, down: down),
                  );
                },
              );
              if (widget.readOnly) return viewport;
              return Stack(
                fit: StackFit.passthrough,
                children: [
                  viewport,
                  Positioned.fill(
                    child: JsonRowDropOverlay(
                      drag: _rowDrag,
                      draggedRows: () {
                        final dragged = _draggedIds.toSet();
                        return [
                          for (final (i, row) in _lastDisplayedRows.indexed)
                            if (dragged.contains(row.id)) (i, i + 1),
                        ];
                      },
                      indent: () => 4,
                      top: rowHeight,
                      color: accent,
                      background:
                          style.palette.background ??
                          Theme.of(context).colorScheme.surface,
                    ),
                  ),
                ],
              );
            },
          );

          final grid = Focus(
            focusNode: _gridFocus,
            skipTraversal: true,
            includeSemantics: false,
            onKeyEvent: _onTableGridKey,
            // A tap beside the cells takes the keyboard focus, so shortcuts
            // reach this pane and not the one used before.
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onTap: () {
                if (_editingColumn == null && !_gridFocus.hasFocus) {
                  _gridFocus.requestFocus();
                }
              },
              child: gridContent,
            ),
          );

          return LayoutBuilder(
            builder: (context, constraints) {
              final chrome = JsonEditorChromeMetrics.from(style.metrics);
              final barSize = JsonEditorButtonSize.forBar(
                context,
                style: style,
              );
              final resolvedBarPadding = chrome.barPadding.resolve(
                Directionality.of(context),
              );
              final barHeight = math.max(
                32.0,
                barSize.metrics.height + resolvedBarPadding.vertical,
              );
              final available = constraints.maxHeight - barHeight;
              final shortEditor = _expandedEditor && available < rowHeight * 4;
              return Focus(
                canRequestFocus: false,
                onKeyEvent: _onTablePaneKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (editing != null)
                      Container(
                        height: barHeight,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.08),
                          border: Border(
                            bottom: BorderSide(
                              color: foreground.withValues(alpha: 0.14),
                            ),
                          ),
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: resolvedBarPadding.left,
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final wide =
                                constraints.maxWidth >
                                widget.narrowLayoutBreakpoint *
                                    MediaQuery.textScalerOf(context).scale(14) /
                                    14;
                            return Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Flexible(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 340,
                                          ),
                                          child: Tooltip(
                                            message: path,
                                            child: Text(
                                              path,
                                              textDirection: TextDirection.ltr,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: cellTextStyle.copyWith(
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (wide && activeNode != null)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: foreground.withValues(
                                                alpha: 0.07,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              child: Text(
                                                strings.edit.typeName(
                                                  activeNode.kind,
                                                ),
                                                style: cellTextStyle.copyWith(
                                                  fontSize:
                                                      JsonEditorChromeMetrics.from(
                                                        style.metrics,
                                                      ).secondaryFontSize,
                                                  color: muted,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (!isBoolean) ...[
                                  if (parseJsonTreeHexColor(_cellText.text)
                                      case final hex?) ...[
                                    JsonEditorIconButton(
                                      key: const ValueKey(
                                        'jsonTableEditColorPicker',
                                      ),
                                      icon: style.icons.colorPicker,
                                      tooltip: strings.edit.pickColor,
                                      size: barSize,
                                      onPressed: () => unawaited(
                                        _pickColorForCellEditor(hex),
                                      ),
                                      style: style,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  if (JsonEditorDateTime.tryParse(
                                        _cellText.text,
                                      )
                                      case final dateTime?) ...[
                                    JsonEditorIconButton(
                                      key: const ValueKey(
                                        'jsonTableEditDateTimePicker',
                                      ),
                                      icon: style.icons.dateTimePicker,
                                      tooltip: strings.edit.pickDateTime,
                                      size: barSize,
                                      onPressed: () => unawaited(
                                        _pickDraftValue(
                                          () => _pickDateTime(dateTime),
                                        ),
                                      ),
                                      style: style,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  JsonEditorIconButton(
                                    icon: _expandedEditor
                                        ? Icons.close_fullscreen_rounded
                                        : Icons.open_in_full_rounded,
                                    tooltip: _expandedEditor
                                        ? strings.collapseEditor
                                        : strings.expandEditor,
                                    size: barSize,
                                    onPressed: () {
                                      setState(
                                        () =>
                                            _expandedEditor = !_expandedEditor,
                                      );
                                      _saveMountedDraft();
                                      _focusEditor();
                                    },
                                    style: style,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                JsonEditorButton(
                                  icon: Icons.close_rounded,
                                  label: strings.edit.cancel,
                                  tooltip: strings.edit.cancel,
                                  size: barSize,
                                  labelMode: wide
                                      ? JsonEditorButtonLabelMode.always
                                      : JsonEditorButtonLabelMode.never,
                                  onPressed: _cancelEdit,
                                  style: style,
                                ),
                                const SizedBox(width: 4),
                                JsonEditorButton(
                                  icon: Icons.check_rounded,
                                  label: strings.edit.apply,
                                  tooltip: strings.edit.apply,
                                  size: barSize,
                                  labelMode: wide
                                      ? JsonEditorButtonLabelMode.always
                                      : JsonEditorButtonLabelMode.never,
                                  variant: JsonEditorButtonVariant.primary,
                                  onPressed: _commitEdit,
                                  style: style,
                                ),
                              ],
                            );
                          },
                        ),
                      )
                    else if (widget.showToolbar)
                      if (widget.options.enableSelection &&
                          widget.showSelectionBar &&
                          widget.options.selectionBarPlacement ==
                              JsonEditorSelectionBarPlacement.toolbar &&
                          _session.hasSelection &&
                          displayedRows.any(
                            (r) => _session.selectedRowIds.contains(r.id),
                          ))
                        _buildTableSelectionBar(
                          context,
                          style: style,
                          strings: strings,
                          displayedRows: displayedRows,
                          foreground: foreground,
                          placement: JsonEditorSelectionBarPlacement.toolbar,
                        )
                      else
                        _buildToolbar(
                          context,
                          style: style,
                          strings: strings,
                          document: document,
                          targets: targets,
                          target: target,
                          displayedRows: displayedRows,
                        )
                    else if (target != document.root &&
                        widget.options.targetPath == null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: _buildTargetPicker(
                            document,
                            targets,
                            target,
                            style,
                            strings,
                          ),
                        ),
                      ),
                    if (widget.showSearchBar &&
                        _session.searchVisible &&
                        editing == null)
                      Builder(
                        builder: (context) {
                          final defaultSearchBar = JsonFindBar(
                            query: _session.searchQuery,
                            options: _session.searchOptions,
                            error: _session.searchError,
                            totalMatches: _session.searchMatchCount,
                            currentMatchIndex: _session.currentSearchMatchIndex,
                            onQueryChanged: _onTableFindQuery,
                            onOptionsChanged: _onTableFindOptions,
                            onPreviousMatch: _previousTableMatch,
                            onNextMatch: _nextTableMatch,
                            onClose: _closeTableFind,
                            enableReplace: !widget.readOnly,
                            replaceExpanded: _replaceExpanded,
                            onReplaceExpandedChanged: (value) =>
                                setState(() => _replaceExpanded = value),
                            onReplace: (replacement) =>
                                _session.replaceCurrent(replacement).count,
                            onReplaceAll: (replacement) =>
                                _session.replaceAll(replacement).count,
                            onPreviewReplace: _previewReplace,
                            canReplace:
                                !widget.readOnly &&
                                _session.searchMatchCount > 0,
                            canReplaceAll:
                                !widget.readOnly &&
                                _session.searchMatchCount > 0,
                            hintText: strings.tableSearchHint,
                            scope: JsonEditorMenuButton(
                              label: _searchScopeLabel(columns, strings),
                              tooltip: _searchScopeLabel(columns, strings),
                              variant: JsonEditorButtonVariant.outline,
                              size: JsonEditorButtonSize.forBar(
                                context,
                                style: style,
                              ),
                              labelMode: JsonEditorButtonLabelMode.always,
                              ellipsize: true,
                              style: style,
                              itemsBuilder: (context) => [
                                JsonEditorMenuItem(
                                  label: strings.tableSearchAllColumns,
                                  selected:
                                      _session.searchColumnId == null ||
                                      !columns.any(
                                        (c) => c.id == _session.searchColumnId,
                                      ),
                                  onInvoke: () {
                                    _clearNoticeAndMutate(
                                      () => _session.setSearchColumn(null),
                                    );
                                  },
                                ),
                                for (final column in columns)
                                  JsonEditorMenuItem(
                                    label: column.label,
                                    selected:
                                        column.id == _session.searchColumnId,
                                    onInvoke: () {
                                      _clearNoticeAndMutate(
                                        () =>
                                            _session.setSearchColumn(column.id),
                                      );
                                    },
                                  ),
                              ],
                            ),
                            filterToMatches: _session.filterToMatches,
                            onFilterToMatchesChanged: (value) =>
                                _session.setFilterToMatches(value),
                            trailing: [
                              if (hiddenCount > 0)
                                Text(
                                  strings.tableHiddenColumns(hiddenCount),
                                  style: cellTextStyle.copyWith(color: muted),
                                ),
                            ],
                            style: style,
                            strings: strings,
                            textController: _searchText,
                            focusNode: _searchFocus,
                            replaceController: _replaceText,
                            replaceFocusNode: _replaceFocus,
                          );
                          final builder = widget.searchBarBuilder;
                          return builder?.call(
                                context,
                                JsonTableSearchBarDetails(
                                  session: _session,
                                  focusNode: _searchFocus,
                                  replaceFocusNode: _replaceFocus,
                                  close: _closeTableFind,
                                  style: style,
                                  strings: strings,
                                  enableReplace: !widget.readOnly,
                                  isReplaceExpanded: _replaceExpanded,
                                  setReplaceExpanded: (value) =>
                                      setState(() => _replaceExpanded = value),
                                ),
                                defaultSearchBar,
                              ) ??
                              defaultSearchBar;
                        },
                      ),
                    JsonDuplicateKeysNotice(
                      document: _doc,
                      style: style,
                      strings: strings,
                    ),
                    if (_noticeMessage != null)
                      JsonEditorNotice(
                        key: const ValueKey('jsonTableNotice'),
                        message: _noticeMessage!,
                        severity: JsonEditorNoticeSeverity.error,
                        onDismiss: () => setState(() => _noticeMessage = null),
                        style: style,
                        strings: strings,
                      ),
                    if (_expandedEditor && editing != null)
                      if (shortEditor)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: editor(),
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: available * 0.5,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: editor(),
                          ),
                        ),
                    if (_cellError != null)
                      JsonEditorNotice(
                        message: _cellError!,
                        severity: JsonEditorNoticeSeverity.error,
                        style: style,
                        strings: strings,
                      ),
                    if (shortEditor)
                      const SizedBox.shrink()
                    else if (rows.isEmpty)
                      Expanded(
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.table_chart_outlined,
                                size: 28,
                                color: foreground.withValues(alpha: 0.35),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                strings.tableEmpty,
                                style: TextStyle(color: muted),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (displayedRows.isEmpty &&
                        _session.filterToMatches &&
                        _session.searchQuery.isNotEmpty)
                      Expanded(
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                style.icons.search,
                                size: 26,
                                color: foreground.withValues(alpha: 0.35),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                strings.noMatches,
                                style: TextStyle(color: muted),
                              ),
                              const SizedBox(height: 8),
                              JsonEditorButton(
                                icon: style.icons.clearSearch,
                                label: strings.clearSearch,
                                variant: JsonEditorButtonVariant.outline,
                                size: JsonEditorButtonSize.forBar(
                                  context,
                                  style: style,
                                ),
                                labelMode: JsonEditorButtonLabelMode.always,
                                onPressed: () {
                                  _session.setFilterToMatches(false);
                                  _session.clearSearch();
                                },
                                style: style,
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child:
                            widget.options.enableSelection &&
                                widget.showSelectionBar &&
                                widget.options.selectionBarPlacement ==
                                    JsonEditorSelectionBarPlacement.floating &&
                                editing == null &&
                                _session.hasSelection
                            ? Stack(
                                children: [
                                  grid,
                                  Positioned(
                                    left: 12,
                                    right: 12,
                                    bottom: 12,
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: _buildTableSelectionBar(
                                        context,
                                        style: style,
                                        strings: strings,
                                        displayedRows: displayedRows,
                                        foreground: foreground,
                                        placement:
                                            JsonEditorSelectionBarPlacement
                                                .floating,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : grid,
                      ),
                    if (widget.options.enableSelection &&
                        widget.showSelectionBar &&
                        (widget.options.selectionBarPlacement ==
                                JsonEditorSelectionBarPlacement.docked ||
                            (widget.options.selectionBarPlacement ==
                                    JsonEditorSelectionBarPlacement.toolbar &&
                                !widget.showToolbar)) &&
                        editing == null &&
                        _session.hasSelection)
                      _buildTableSelectionBar(
                        context,
                        style: style,
                        strings: strings,
                        displayedRows: displayedRows,
                        foreground: foreground,
                        placement: JsonEditorSelectionBarPlacement.docked,
                      ),
                    if (widget.showStatusBar)
                      _buildTableStatusBar(
                        context,
                        document: document,
                        style: style,
                        strings: strings,
                        target: target,
                        rows: rows,
                        displayedRows: displayedRows,
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Chooses [id] as the active array target from the toolbar picker.
  void _selectTarget(JsonDocument document, JsonNodeId? id) {
    if (id == null) return;
    final node = document.nodeById(id);
    if (node == null) return;
    _selectTargetFromSession(_pathOf(document, node));
  }

  /// Shared target switch implementation for the toolbar picker and
  /// [JsonTableSession.selectTarget].
  JsonTableTargetResult _selectTargetFromSession(List<Object> path) {
    if (widget.options.targetPath != null) {
      return const JsonTableTargetResult.failure(
        JsonTableTargetFailure.fixedByOptions,
      );
    }
    // Validate an open cell edit before leaving it; an invalid draft fails
    // without changing the target.
    if (_editingColumn != null && !_leaveCell()) {
      return const JsonTableTargetResult.failure(
        JsonTableTargetFailure.blockedByEdit,
      );
    }
    final document = _doc.document;
    final normalizedPath = List<Object>.unmodifiable(path);
    final node = normalizedPath.isEmpty
        ? document.root
        : document.nodeAtPath(normalizedPath);
    if (node == null) {
      return const JsonTableTargetResult.failure(
        JsonTableTargetFailure.notFound,
      );
    }
    if (!node.isArray || !_allChildrenObjects(document.nodes, node)) {
      return const JsonTableTargetResult.failure(
        JsonTableTargetFailure.notTabular,
      );
    }
    final resolvedPath = List<Object>.unmodifiable(_pathOf(document, node));
    if (_session.targetId == node.id &&
        _samePath(_session.targetPath, resolvedPath) &&
        identical(_session.targetDocumentOwner, _doc)) {
      return JsonTableTargetResult.success(targetPath: resolvedPath);
    }
    final hadNotice = _noticeMessage != null;
    _noticeMessage = null;
    _resetEdit();
    _session.applyTargetSelection(
      id: node.id,
      path: resolvedPath,
      loadGeneration: _doc.loadGeneration,
      documentOwner: _doc,
    );
    if (mounted) {
      setState(() {
        if (hadNotice) _viewRevision.value++;
      });
    }
    return JsonTableTargetResult.success(targetPath: resolvedPath);
  }

  String? _identityForColumnId(JsonTableColumnId columnId) {
    for (final column in _lastColumns) {
      if (column.id == columnId) return column.identity;
    }
    return null;
  }

  /// Underlying primitive text of [cell] used for table search.
  static String _cellValueText(JsonNode cell) {
    return switch (cell.kind) {
      JsonNodeKind.string => cell.value as String,
      JsonNodeKind.number || JsonNodeKind.boolean => '${cell.exactValue}',
      JsonNodeKind.nullValue => 'null',
      _ => '',
    };
  }

  /// Computes matches over all displayed rows in sorted order, then
  /// column order. Headers, missing cells, collection summaries, and
  /// columns hidden by `maxColumns` are excluded.
  ({
    List<JsonTableSearchMatch> matches,
    Map<JsonNodeId, Set<String>>? matchedCells,
    String? error,
  })
  _computeTableMatches(
    JsonDocument document,
    List<JsonNode> sortedRows,
    List<_TableColumn> columns,
    _ColumnTrieNode displayTrie,
  ) {
    final query = _session.searchQuery;
    if (query.isEmpty) {
      return (matches: const [], matchedCells: null, error: null);
    }
    final options = _session.searchOptions;
    final literal = !options.regex && !options.wholeWord;
    final caseSensitiveLiteral = literal && options.caseSensitive;
    final asciiPattern = literal && !options.caseSensitive
        ? AsciiCaseInsensitivePattern.tryCompile(query)
        : null;
    RegExp? lazyPattern;
    String? patternError;
    if (!literal || (!options.caseSensitive && asciiPattern == null)) {
      final compiled = compileSearchPattern(query, options, dotAll: true);
      lazyPattern = compiled.regExp;
      if (lazyPattern == null) {
        return (matches: const [], matchedCells: null, error: compiled.error);
      }
    }

    bool matchesText(String text) {
      if (caseSensitiveLiteral) return text.contains(query);
      if (asciiPattern != null) {
        final asciiHit = asciiPattern.hasMatch(text);
        if (asciiHit != null) return asciiHit;
      }
      var pattern = lazyPattern;
      if (pattern == null) {
        final compiled = compileSearchPattern(query, options, dotAll: true);
        pattern = compiled.regExp;
        patternError ??= compiled.error;
        if (pattern == null) return false;
        lazyPattern = pattern;
      }
      return pattern.hasMatch(text);
    }

    final scopeId = _session.searchColumnId;
    _TableColumn? scopeColumn;
    if (scopeId != null) {
      for (final column in columns) {
        if (column.id == scopeId) {
          scopeColumn = column;
          break;
        }
      }
    }
    final matches = <JsonTableSearchMatch>[];
    Map<JsonNodeId, Set<String>>? matchedCells;
    void recordMatch(JsonNodeId rowId, _TableColumn column) {
      matches.add(JsonTableSearchMatch(rowId: rowId, columnId: column.id));
      ((matchedCells ??= <JsonNodeId, Set<String>>{})[rowId] ??= <String>{})
          .add(column.identity);
    }

    if (scopeColumn != null) {
      // Scoped search inspects only the scoped cell. Resolve its segment path
      // per row instead of flattening every leaf into a map, so the work is
      // one column per row regardless of row width.
      final segments = scopeColumn.segments;
      for (final row in sortedRows) {
        final cell = _resolveSegments(document, row, segments);
        if (cell == null || cell.isCollection || cell.isCircularReference) {
          continue;
        }
        if (matchesText(_cellValueText(cell))) {
          recordMatch(row.id, scopeColumn);
        }
      }
      return (
        matches: matches,
        matchedCells: matchedCells,
        error: patternError,
      );
    }
    // Unscoped (or a scope column no longer displayed): every displayed
    // column, with one trie-pruned leaf walk per row filling a reused list.
    final cells = List<JsonNode?>.filled(columns.length, null);
    final flatten = widget.options.flattenNested;
    for (final row in sortedRows) {
      _fillRowCells(document, row, displayTrie, cells, flatten);
      for (var i = 0; i < columns.length; i++) {
        final cell = cells[i];
        if (cell == null || cell.isCollection || cell.isCircularReference) {
          continue;
        }
        if (matchesText(_cellValueText(cell))) {
          recordMatch(row.id, columns[i]);
        }
      }
    }
    return (matches: matches, matchedCells: matchedCells, error: patternError);
  }

  void _clearNoticeAndMutate(void Function() mutateSession) {
    final hadNotice = _noticeMessage != null;
    _noticeMessage = null;
    final rev = _viewRevision.value;
    mutateSession();
    if (hadNotice && _viewRevision.value == rev) {
      _viewRevision.value++;
    }
  }

  /// Opens the Table Find panel (committing/discarding a cell edit first
  /// through the normal leave path) and focuses it.
  void _openTableFind({bool replace = false}) {
    if (!_leaveCell()) return;
    final wasVisible = _session.searchVisible;
    final rev = _viewRevision.value;
    _session.setSearchVisible(true);
    if (replace && !widget.readOnly) _replaceExpanded = true;
    if (!wasVisible) widget.onSearchVisibilityChanged?.call(true);
    if (_viewRevision.value == rev) _viewRevision.value++;
    _focusTableFindField();
  }

  void _focusTableFindField() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_session.searchVisible || !widget.showSearchBar) return;
      if (_replaceExpanded) {
        _replaceFocus.requestFocus();
      } else {
        _searchFocus.requestFocus();
        _searchText.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _searchText.text.length,
        );
      }
    });
  }

  /// Closes the Find panel, clearing the query (and thus any row filter).
  void _closeTableFind() {
    if (!_session.searchVisible) return;
    final rev = _viewRevision.value;
    _session.setSearchVisible(false);
    _session.clearSearch();
    _searchText.clear();
    _replaceExpanded = false;
    _noticeMessage = null;
    widget.onSearchVisibilityChanged?.call(false);
    if (_viewRevision.value == rev) _viewRevision.value++;
    _searchFocus.unfocus();
    if (_editingColumn == null) _cellFocus.unfocus();
  }

  void _onTableFindQuery(String query) {
    _clearNoticeAndMutate(() => _session.search(query));
  }

  void _onTableFindOptions(JsonSearchOptions options) {
    _clearNoticeAndMutate(() => _session.setSearchOptions(options));
  }

  void _nextTableMatch() {
    _session.nextMatch();
  }

  void _previousTableMatch() {
    _session.previousMatch();
  }

  /// Scrolls both axes to the active match's cell (runs after the build
  /// that recomputed matches).
  void _revealTableMatch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final match = _session.currentSearchMatch;
      if (match == null) return;
      _scrollToCell(
        match.rowId,
        _lastColumns.indexWhere((column) => column.id == match.columnId),
      );
    });
  }

  /// Scrolls to a displayed row, and to a column unless it is negative.
  void _scrollToCell(JsonNodeId rowId, int columnIndex) {
    final rowIndex = _lastDisplayedRows.indexWhere((row) => row.id == rowId);
    if (rowIndex < 0) return;
    if (_tableVScroll.hasClients) {
      final position = _tableVScroll.position;
      final target =
          rowIndex * _lastRowHeight - position.viewportDimension * 0.35;
      _tableVScroll.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }
    if (_tableHScroll.hasClients && columnIndex >= 0) {
      final position = _tableHScroll.position;
      final start = _lastIndexWidth + _lastLayout.starts[columnIndex];
      final end = start + _lastLayout.widths[columnIndex];
      if (start < position.pixels ||
          end > position.pixels + position.viewportDimension) {
        final target = columnIndex == 0 ? 0.0 : start - 40;
        _tableHScroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
      }
    }
  }

  /// Resolves a search [match] against the current document.
  ({JsonNode row, _TableColumn column, JsonNode? cell})? _resolveTableMatch(
    JsonTableSearchMatch match, {
    Map<JsonTableColumnId, _TableColumn>? columnById,
  }) {
    final document = _doc.document;
    final row = document.nodeById(match.rowId);
    _TableColumn? column;
    if (columnById != null) {
      column = columnById[match.columnId];
    } else {
      for (final candidate in _lastColumns) {
        if (candidate.id == match.columnId) {
          column = candidate;
          break;
        }
      }
    }
    if (row == null || column == null) return null;
    final cell = _resolveSegments(document, row, column.segments);
    return (row: row, column: column, cell: cell);
  }

  void _rejectTableReplace(int rowNumber, String columnLabel) {
    setState(
      () =>
          _noticeMessage = _resolveStrings(context)
              .tableReplaceRejected(row: rowNumber, column: columnLabel),
    );
  }

  /// One cell's replacement plan: substituted text, typed value, count.
  ({Object? value, int count})? _planTableReplacement(
    JsonNode cell,
    String replacement, {
    RegExp? compiledPattern,
    JsonEditorStrings? strings,
  }) {
    final original = _cellValueText(cell);
    final options = _session.searchOptions;
    final ({String text, int count}) substituted;
    if (compiledPattern != null) {
      final result = replaceAllWithPattern(
        original,
        compiledPattern,
        replacement,
        regex: options.regex,
      );
      substituted = (text: result.text, count: result.count);
    } else {
      final result = replaceAllTextMatches(
        original,
        _session.searchQuery,
        replacement,
        options,
      );
      substituted = (text: result.text, count: result.count);
    }
    if (substituted.count == 0 || substituted.text == original) return null;
    final parsed = parseJsonInlineValue(
      text: substituted.text,
      node: cell,
      typing: widget.options.valueTyping,
      strings: strings ?? _resolveStrings(context),
    );
    if (!parsed.isValid) return null;
    return (value: parsed.value, count: substituted.count);
  }

  /// Replaces the active match's cell as one atomic edit.
  ///
  /// The find bar's Replace action and [JsonTableSession.replaceCurrent]
  /// share this handler; the session result's `count` is what the find
  /// bar's `int` callback returns.
  JsonTableEditResult _replaceCurrentFromSession(String replacement) {
    if (widget.readOnly) {
      return const JsonTableEditResult.failure(JsonTableEditFailure.readOnly);
    }
    if (!_leaveCell()) {
      return const JsonTableEditResult.failure(
        JsonTableEditFailure.cellEditOpen,
      );
    }
    final match = _session.currentSearchMatch;
    if (match == null) {
      return const JsonTableEditResult.failure(
        JsonTableEditFailure.noSearchMatch,
      );
    }
    final resolved = _resolveTableMatch(match);
    if (resolved == null) {
      return const JsonTableEditResult.failure(
        JsonTableEditFailure.noSearchMatch,
      );
    }
    final rowNumber = (resolved.row.arrayIndex ?? 0) + 1;
    final cell = resolved.cell;
    if (cell == null || cell.isCollection || cell.isCircularReference) {
      _rejectTableReplace(rowNumber, resolved.column.label);
      return JsonTableEditResult.failure(
        JsonTableEditFailure.rejected,
        message: _noticeMessage,
      );
    }
    if (!_allowed(cell, JsonEditAction.editValue)) {
      _rejectTableReplace(rowNumber, resolved.column.label);
      return JsonTableEditResult.failure(
        JsonTableEditFailure.permissionRestricted,
        message: _noticeMessage,
      );
    }
    final plan = _planTableReplacement(cell, replacement);
    if (plan == null) {
      _rejectTableReplace(rowNumber, resolved.column.label);
      return JsonTableEditResult.failure(
        JsonTableEditFailure.rejected,
        message: _noticeMessage,
      );
    }
    final result = _doc.applyEdits([
      JsonSetValueEdit(targetId: cell.id, value: plan.value),
    ]);
    if (!result.applied) {
      widget.onEditRejected?.call(result);
      _rejectTableReplace(rowNumber, resolved.column.label);
      return JsonTableEditResult.failure(
        JsonTableEditFailure.rejected,
        message: _noticeMessage,
        editResult: result,
      );
    }
    _noticeMessage = null;
    setState(() {});
    _revealTableMatch();
    return JsonTableEditResult.success(count: plan.count, editResult: result);
  }

  /// Replaces every match as one atomic batch.
  ///
  /// Every cell is permission- and typing-checked against a snapshot
  /// first; on any stale, invalid, or denied cell nothing changes, the
  /// offending cell is reported, and the query is kept. The find bar's
  /// Replace all action and [JsonTableSession.replaceAll] share this
  /// handler.
  JsonTableEditResult _replaceAllFromSession(String replacement) {
    if (widget.readOnly) {
      return const JsonTableEditResult.failure(JsonTableEditFailure.readOnly);
    }
    if (!_leaveCell()) {
      return const JsonTableEditResult.failure(
        JsonTableEditFailure.cellEditOpen,
      );
    }
    final snapshot = _session.searchMatches;
    if (snapshot.isEmpty || _session.searchQuery.isEmpty) {
      return const JsonTableEditResult.success(count: 0);
    }
    final query = _session.searchQuery;
    final compiled = compileSearchPattern(
      query,
      _session.searchOptions,
      dotAll: true,
    );
    final compiledPattern = compiled.regExp;
    if (compiledPattern == null) {
      return JsonTableEditResult.failure(
        JsonTableEditFailure.rejected,
        message: compiled.error,
      );
    }
    final strings = _resolveStrings(context);
    final columnById = <JsonTableColumnId, _TableColumn>{
      for (final column in _lastColumns) column.id: column,
    };
    final edits = <JsonEdit>[];
    var total = 0;
    for (final match in snapshot) {
      final resolved = _resolveTableMatch(match, columnById: columnById);
      if (resolved == null) {
        return const JsonTableEditResult.failure(
          JsonTableEditFailure.noSearchMatch,
        );
      }
      final rowNumber = (resolved.row.arrayIndex ?? 0) + 1;
      final cell = resolved.cell;
      if (cell == null || cell.isCollection || cell.isCircularReference) {
        _rejectTableReplace(rowNumber, resolved.column.label);
        return JsonTableEditResult.failure(
          JsonTableEditFailure.rejected,
          message: _noticeMessage,
        );
      }
      if (!_allowed(cell, JsonEditAction.editValue)) {
        _rejectTableReplace(rowNumber, resolved.column.label);
        return JsonTableEditResult.failure(
          JsonTableEditFailure.permissionRestricted,
          message: _noticeMessage,
        );
      }
      final plan = _planTableReplacement(
        cell,
        replacement,
        compiledPattern: compiledPattern,
        strings: strings,
      );
      if (plan == null) {
        _rejectTableReplace(rowNumber, resolved.column.label);
        return JsonTableEditResult.failure(
          JsonTableEditFailure.rejected,
          message: _noticeMessage,
        );
      }
      edits.add(JsonSetValueEdit(targetId: cell.id, value: plan.value));
      total += plan.count;
    }
    if (edits.isEmpty) {
      return const JsonTableEditResult.success(count: 0);
    }
    final result = _doc.applyEdits(edits);
    if (!result.applied) {
      widget.onEditRejected?.call(result);
      final first = _resolveTableMatch(snapshot.first, columnById: columnById);
      if (first != null) {
        _rejectTableReplace(
          (first.row.arrayIndex ?? 0) + 1,
          first.column.label,
        );
      }
      return JsonTableEditResult.failure(
        JsonTableEditFailure.rejected,
        message: _noticeMessage,
        editResult: result,
      );
    }
    _noticeMessage = null;
    setState(() {});
    _revealTableMatch();
    return JsonTableEditResult.success(count: total, editResult: result);
  }

  void _previewReplace(String replacement) {
    showJsonReplacePreviewDialog(
      context,
      session: _session,
      preview: () => _session.previewReplaceAll(replacement),
      style: widget.style,
      strings: widget.strings,
    );
  }

  /// What replacing every match would change, cell by cell.
  JsonReplacePreview _previewReplaceFromSession(String replacement) {
    if (widget.readOnly) {
      return emptyReplacePreview(
        const JsonTableEditResult.failure(JsonTableEditFailure.readOnly),
      );
    }
    if (!_leaveCell()) {
      return emptyReplacePreview(
        const JsonTableEditResult.failure(JsonTableEditFailure.cellEditOpen),
      );
    }
    final document = _doc.document;
    final options = _session.searchOptions;
    final pattern = compileSearchPattern(
      _session.searchQuery,
      options,
      dotAll: true,
    ).regExp;
    final strings = _resolveStrings(context);
    final columnById = <JsonTableColumnId, _TableColumn>{
      for (final column in _lastColumns) column.id: column,
    };
    final changes = <JsonReplaceChange>[];
    final edits = <JsonEdit?>[];
    for (final match
        in pattern == null || _session.searchQuery.isEmpty
            ? const <JsonTableSearchMatch>[]
            : _session.searchMatches) {
      final cell = _resolveTableMatch(match, columnById: columnById)?.cell;
      if (cell == null) continue;
      final before = _cellValueText(cell);
      final result = replaceAllWithPattern(
        before,
        pattern!,
        replacement,
        regex: options.regex,
      );
      if (result.count == 0 || result.text == before) continue;
      JsonReplaceProblem? problem;
      JsonEdit? edit;
      if (cell.isCollection || cell.isCircularReference) {
        problem = JsonReplaceProblem.collection;
      } else {
        final parsed = parseJsonInlineValue(
          text: result.text,
          node: cell,
          typing: widget.options.valueTyping,
          strings: strings,
        );
        if (!parsed.isValid) {
          problem = JsonReplaceProblem.invalidValue;
        } else if (!_allowed(cell, JsonEditAction.editValue)) {
          problem = JsonReplaceProblem.notAllowed;
        } else {
          edit = JsonSetValueEdit(targetId: cell.id, value: parsed.value);
        }
      }
      changes.add(
        JsonReplaceChange(
          before: before,
          parts: replacedParts(result.text, result.replacements),
          nodeId: cell.id,
          path: document.formatPath(cell),
          problem: problem,
        ),
      );
      edits.add(edit);
    }
    return JsonReplacePreview(
      changes: changes,
      isCurrent: () => mounted && identical(_doc.document, document),
      apply: (chosen) {
        if (!mounted || !identical(_doc.document, document)) {
          return const JsonTableEditResult.failure(
            JsonTableEditFailure.rejected,
          );
        }
        if (chosen.isEmpty) return const JsonTableEditResult.success(count: 0);
        final result = _doc.applyEdits([
          for (final index in chosen) edits[index]!,
        ]);
        if (!result.applied) {
          _finishEdit(result);
          return JsonTableEditResult.failure(
            JsonTableEditFailure.rejected,
            message: _noticeMessage,
            editResult: result,
          );
        }
        setState(() => _noticeMessage = null);
        return JsonTableEditResult.success(
          count: [for (final index in chosen) changes[index].parts.length]
              .fold(0, (sum, count) => sum + count),
          editResult: result,
        );
      },
    );
  }

  bool _headerCheckboxAllSelected(List<JsonNode> displayed) =>
      displayed.isNotEmpty &&
      displayed.every((row) => _session.selectedRowIds.contains(row.id));

  /// Toggles selection of a row checkbox; Shift extends from the anchor
  /// in displayed order.
  void _onRowCheckboxChanged(JsonNode row, bool shift, {bool replace = false}) {
    if (!widget.options.enableSelection) return;
    _clearNoticeAndMutate(() {
      if (shift && _session.selectionAnchorId != null) {
        final anchorIndex = _lastDisplayedRows.indexWhere(
          (r) => r.id == _session.selectionAnchorId,
        );
        final rowIndex = _lastDisplayedRows.indexWhere((r) => r.id == row.id);
        if (anchorIndex >= 0 && rowIndex >= 0) {
          final lo = math.min(anchorIndex, rowIndex);
          final hi = math.max(anchorIndex, rowIndex);
          final rangeIds = [
            for (var i = lo; i <= hi; i++) _lastDisplayedRows[i].id,
          ];
          if (replace) {
            _session.setSelectedRows(
              rangeIds,
              anchorId: _session.selectionAnchorId,
            );
          } else {
            _session.selectRows(rangeIds);
          }
          return;
        }
      }
      _session.toggleRowSelection(row.id);
    });
  }

  /// Header checkbox: selects every filtered (displayed) row, or clears
  /// the selection when every displayed row is already selected.
  void _toggleSelectAllFiltered() {
    if (!widget.options.enableSelection) return;
    _clearNoticeAndMutate(() {
      final displayed = _lastDisplayedRows;
      if (_headerCheckboxAllSelected(displayed)) {
        _session.clearSelection();
      } else {
        _session.selectAll();
      }
    });
  }

  /// Selects every currently displayed row (the headless
  /// [JsonTableSession.selectAll] handler and the
  /// selection bar's Select all action).
  void _selectAllDisplayedRowsFromSession() {
    if (!widget.options.enableSelection) return;
    _session.selectRows([for (final row in _lastDisplayedRows) row.id]);
  }

  /// Selected rows in current displayed order (hidden rows excluded).
  List<JsonNode> _selectedRowsInDisplayOrder(List<JsonNode> displayed) {
    final selected = _session.selectedRowIds;
    return [
      for (final row in displayed)
        if (selected.contains(row.id)) row,
    ];
  }

  void _showToolbarCopied() {
    _toolbarCopyTimer?.cancel();
    if (!mounted) return;
    setState(() => _toolbarCopied = true);
    _toolbarCopyTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _toolbarCopied = false);
    });
  }

  Future<void> _copyToolbarSelection() async {
    if (await _copySelectedRows()) _showToolbarCopied();
  }

  Future<void> _copyToolbarValue(JsonNode row) async {
    if (await _copyValue(row)) _showToolbarCopied();
  }

  /// Toolbar Copy with no selection and no custom `onCopyValue` hook:
  /// copies [JsonTableSession.copyTargetText] (the active row).
  Future<void> _copyToolbarTarget() async {
    final text = _session.copyTargetText();
    if (text == null) return;
    if (await _writeClipboard(text)) {
      widget.onJsonCopied?.call(text);
      _showToolbarCopied();
    }
  }

  Future<void> _copySelectionWithFeedback() async {
    if (await _copySelectedRows()) _showSelectionCopied();
  }

  void _showSelectionCopied() {
    _selectionCopyTimer?.cancel();
    if (!mounted) return;
    setState(() => _selectionCopied = true);
    _selectionCopyTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _selectionCopied = false);
    });
  }

  /// Copies the selected full row objects as a JSON array, in display
  /// order (also for a single row), via
  /// [JsonTableSession.encodeSelection] — the same text headless
  /// Copy actions produce.
  Future<bool> _copySelectedRows() async {
    final text = _session.encodeSelection(indent: widget.options.copyIndent);
    if (text == null) return false;
    if (!await _writeClipboard(text)) return false;
    widget.onJsonCopied?.call(text);
    return true;
  }

  String _encodeRowsAsArray(List<JsonNode> rows, String? indent) =>
      encodeJsonArray(_doc.document.nodes, rows, indent: indent);

  /// The active displayed row, or `null` (the toolbar Copy fallback).
  JsonNode? _activeDisplayedRow() {
    final activeId = _session.activeRowId;
    if (activeId == null) return null;
    for (final row in _lastDisplayedRows) {
      if (row.id == activeId) return row;
    }
    return null;
  }

  String? _encodeSelectedRowsFromSession({String? indent}) {
    final rows = _selectedRowsInDisplayOrder(_lastDisplayedRows);
    if (rows.isEmpty) return null;
    return _encodeRowsAsArray(rows, indent);
  }

  String? _encodeActiveRowFromSession({String? indent}) {
    final row = _activeDisplayedRow();
    if (row == null) return null;
    return _doc.document.encodeNode(row, indent: indent);
  }

  String? _copyTargetTextFromSession() {
    final indent = widget.options.copyIndent;
    final selected = _encodeSelectedRowsFromSession(indent: indent);
    if (selected != null) return selected;
    return _encodeActiveRowFromSession(indent: indent);
  }

  void _rejectTableBulk() {
    setState(() => _noticeMessage = _resolveStrings(context).tableBulkRejected);
  }

  /// Duplicates every selected displayed row as one atomic edit.
  ///
  /// The selection bar's Duplicate action and
  /// [JsonTableSession.duplicateSelected] share this handler.
  JsonTableEditResult _duplicateSelectedRowsFromSession() {
    if (widget.readOnly) {
      return const JsonTableEditResult.failure(JsonTableEditFailure.readOnly);
    }
    if (!_leaveCell()) {
      return const JsonTableEditResult.failure(
        JsonTableEditFailure.cellEditOpen,
      );
    }
    final rows = _selectedRowsInDisplayOrder(_lastDisplayedRows);
    if (rows.isEmpty) {
      return const JsonTableEditResult.failure(
        JsonTableEditFailure.noSelection,
      );
    }
    for (final row in rows) {
      if (!_allowed(row, JsonEditAction.duplicate)) {
        _rejectTableBulk();
        return JsonTableEditResult.failure(
          JsonTableEditFailure.permissionRestricted,
          message: _noticeMessage,
        );
      }
    }
    final result = _doc.applyEdits([
      for (final row in rows) JsonDuplicateEdit(targetId: row.id),
    ]);
    if (!result.applied) {
      widget.onEditRejected?.call(result);
      _rejectTableBulk();
      return JsonTableEditResult.failure(
        JsonTableEditFailure.rejected,
        message: _noticeMessage,
        editResult: result,
      );
    }
    _noticeMessage = null;
    setState(() {});
    return JsonTableEditResult.success(count: rows.length, editResult: result);
  }

  /// Removes every selected displayed row as one atomic edit.
  ///
  /// The selection bar's Remove action and
  /// [JsonTableSession.removeSelected] share this handler.
  JsonTableEditResult _removeSelectedRowsFromSession() {
    if (widget.readOnly) {
      return const JsonTableEditResult.failure(JsonTableEditFailure.readOnly);
    }
    if (!_leaveCell()) {
      return const JsonTableEditResult.failure(
        JsonTableEditFailure.cellEditOpen,
      );
    }
    final rows = _selectedRowsInDisplayOrder(_lastDisplayedRows);
    if (rows.isEmpty) {
      return const JsonTableEditResult.failure(
        JsonTableEditFailure.noSelection,
      );
    }
    for (final row in rows) {
      if (!_allowed(row, JsonEditAction.remove)) {
        _rejectTableBulk();
        return JsonTableEditResult.failure(
          JsonTableEditFailure.permissionRestricted,
          message: _noticeMessage,
        );
      }
    }
    final result = _doc.applyEdits([
      for (final row in rows) JsonRemoveEdit(targetId: row.id),
    ]);
    if (!result.applied) {
      widget.onEditRejected?.call(result);
      _rejectTableBulk();
      return JsonTableEditResult.failure(
        JsonTableEditFailure.rejected,
        message: _noticeMessage,
        editResult: result,
      );
    }
    _noticeMessage = null;
    _session.clearSelection();
    setState(() {});
    return JsonTableEditResult.success(count: rows.length, editResult: result);
  }

  /// Registers this pane's row operations as the session's headless
  /// handlers, so the public [JsonTableSession] actions and the
  /// built-in bars run the identical code paths.
  JsonPaneBinding _registerSessionHandlers(JsonTableSession session) {
    return session.registerHeadlessHandlers(
      encodeSelection: _encodeSelectedRowsFromSession,
      encodeActiveRow: _encodeActiveRowFromSession,
      copyTargetText: _copyTargetTextFromSession,
      commitEdits: _commitEdits,
      selectTarget: _selectTargetFromSession,
      replaceCurrent: _replaceCurrentFromSession,
      replaceAll: _replaceAllFromSession,
      previewReplace: _previewReplaceFromSession,
      duplicateSelected: _duplicateSelectedRowsFromSession,
      removeSelected: _removeSelectedRowsFromSession,
      selectAll: _selectAllDisplayedRowsFromSession,
      undo: ({required bool redo}) => _undoFromSession(redo: redo),
      canUndo: _canUndoFromSession,
      canRedo: _canRedoFromSession,
    );
  }

  /// The selection bar shown while rows are selected (tree-bar look).
  Widget _buildTableSelectionBar(
    BuildContext context, {
    required JsonEditorStyle style,
    required JsonEditorStrings strings,
    required List<JsonNode> displayedRows,
    required Color foreground,
    required JsonEditorSelectionBarPlacement placement,
  }) {
    final selected = _session.selectedRowIds;
    var selectedCount = 0;
    if (selected.isNotEmpty) {
      for (final row in displayedRows) {
        if (selected.contains(row.id)) selectedCount++;
      }
    }
    if (selectedCount == 0) return const SizedBox.shrink();
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final paletteBg = style.palette.background;
    final surface = paletteBg != null && paletteBg.a > 0
        ? paletteBg
        : Theme.of(context).colorScheme.surface;
    final barColor = Color.alphaBlend(style.palette.selectionFill, surface);
    final accent = style.palette.selectionBorder ?? style.palette.focusRing;
    final editable = !widget.readOnly;
    final isToolbar = placement == JsonEditorSelectionBarPlacement.toolbar;
    final isFloating = placement == JsonEditorSelectionBarPlacement.floating;
    final resolvedPadding = chrome.barPadding.resolve(
      Directionality.of(context),
    );
    final barSize = JsonEditorButtonSize.forBar(context, style: style);
    final barHeight = math.max(
      32.0,
      barSize.metrics.height + resolvedPadding.vertical,
    );
    final barInner = Padding(
      padding: resolvedPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = isFloating || constraints.maxWidth < 860;
          Widget action({
            required IconData icon,
            required String label,
            required VoidCallback onPressed,
            bool destructive = false,
            bool copied = false,
            bool isCopy = false,
          }) {
            return JsonEditorButton(
              icon: copied ? style.icons.copied : icon,
              label: copied && isCopy ? strings.copied : label,
              tooltip: label,
              size: barSize,
              labelMode: compact
                  ? JsonEditorButtonLabelMode.never
                  : JsonEditorButtonLabelMode.always,
              reserveLabels: isCopy ? [label, strings.copied] : const [],
              variant: destructive
                  ? JsonEditorButtonVariant.destructiveGhost
                  : JsonEditorButtonVariant.ghost,
              onPressed: onPressed,
              style: style,
            );
          }

          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                      child: SizedBox(
                        width: 3,
                        height: (chrome.fontSize + 1.5).clamp(12.0, 16.0),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          strings.selectedCount(selectedCount),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: chrome.fontSize,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: foreground,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                flex: 3,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      action(
                        icon: style.icons.selectAll,
                        label: strings.selectAll,
                        onPressed: () => _session.selectAll(),
                      ),
                      const SizedBox(width: 4),
                      action(
                        icon: style.icons.copySelected,
                        label: strings.copySelected,
                        copied: _selectionCopied,
                        isCopy: true,
                        onPressed: () =>
                            unawaited(_copySelectionWithFeedback()),
                      ),
                      if (editable) ...[
                        const SizedBox(width: 4),
                        action(
                          icon: style.icons.duplicate,
                          label: strings.edit.duplicate,
                          onPressed: _session.duplicateSelected,
                        ),
                        const SizedBox(width: 4),
                        action(
                          icon: style.icons.remove,
                          label: strings.edit.remove,
                          destructive: true,
                          onPressed: _session.removeSelected,
                        ),
                      ],
                      const SizedBox(width: 2),
                      JsonEditorIconButton(
                        icon: style.icons.clearSelection,
                        tooltip: strings.clearSelection,
                        size: barSize,
                        style: style,
                        onPressed: () => _clearNoticeAndMutate(
                          () => _session.clearSelection(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    final Widget defaultBar = Material(
      color: barColor,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: isFloating
              ? null
              : Border(
                  top: isToolbar
                      ? BorderSide.none
                      : BorderSide(color: accent.withValues(alpha: 0.45)),
                  bottom: isToolbar
                      ? BorderSide(color: accent.withValues(alpha: 0.45))
                      : BorderSide.none,
                ),
        ),
        child: isToolbar
            ? SizedBox(height: barHeight, child: barInner)
            : barInner,
      ),
    );
    final Widget builtBar = isFloating
        ? Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            color: Colors.transparent,
            child: defaultBar,
          )
        : defaultBar;
    final builder = widget.selectionBarBuilder;
    if (builder == null) return builtBar;
    final rows = _selectedRowsInDisplayOrder(displayedRows);
    return builder(
      context,
      JsonTableSelectionBarDetails(
        session: _session,
        selectionCount: selectedCount,
        displayedRows: List<JsonNode>.unmodifiable(displayedRows),
        selectedRows: List<JsonNode>.unmodifiable(rows),
        copySelection: () => unawaited(_copySelectedRows()),
        selectAll: () => _session.selectAll(),
        clearSelection: () =>
            _clearNoticeAndMutate(() => _session.clearSelection()),
        duplicateSelection: editable ? _session.duplicateSelected : null,
        removeSelection: editable ? _session.removeSelected : null,
        placement: placement,
        style: style,
        strings: strings,
      ),
      builtBar,
    );
  }

  /// Shortcuts while the grid or one of its cells has the focus.
  ///
  /// Search, replace, and the open cell editor are siblings of the grid, not
  /// descendants, so their text shortcuts never end up here.
  KeyEventResult _onTableGridKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // A value builder of the app may contain its own text input.
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.widget is EditableText ||
        focused?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    if (_rowMoveOf(event) case final down?) {
      final row = _activeDisplayedRow();
      return row != null && _moveRowBy(row, down: down)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final command = keyboard.isControlPressed || keyboard.isMetaPressed;
    final shift = keyboard.isShiftPressed;
    if (keyboard.isAltPressed) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final apple = switch (Theme.of(context).platform) {
      TargetPlatform.macOS || TargetPlatform.iOS => true,
      _ => false,
    };
    if (command && key == LogicalKeyboardKey.keyZ) {
      return _runShortcut(() => _undoFromSession(redo: shift));
    }
    if (shift) return KeyEventResult.ignored;
    if (command && !apple && key == LogicalKeyboardKey.keyY) {
      return _runShortcut(() => _undoFromSession(redo: true));
    }
    if (command && key == LogicalKeyboardKey.keyA) {
      if (!widget.options.enableSelection) return KeyEventResult.ignored;
      _session.selectAll();
      return KeyEventResult.handled;
    }
    final selected = _session.hasSelection;
    if (command && key == LogicalKeyboardKey.keyC) {
      if (selected) {
        unawaited(_copySelectionWithFeedback());
      } else if (_activeDisplayedRow() != null) {
        unawaited(_copyToolbarTarget());
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (!selected) return KeyEventResult.ignored;
    if (command && key == LogicalKeyboardKey.keyD) {
      return _runShortcut(_session.duplicateSelected);
    }
    if (command) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.delete ||
        (apple && key == LogicalKeyboardKey.backspace)) {
      return _runShortcut(_session.removeSelected);
    }
    if (key == LogicalKeyboardKey.escape) {
      _clearNoticeAndMutate(_session.clearSelection);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Runs an editing shortcut, leaving the key to the app in a read-only
  /// table.
  KeyEventResult _runShortcut(JsonTableEditResult Function() action) {
    if (widget.readOnly) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  /// Keys of a focused cell: arrows move, `F2` or typing edits, and
  /// `Ctrl`/`Cmd`+`C` copies the cell when no row is selected.
  KeyEventResult _onCellKey(
    JsonNode row,
    _TableColumn column,
    JsonNode? cell,
    KeyEvent event,
  ) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (_rowMoveOf(event) case final down?) {
      if (!_moveRowBy(row, down: down)) return KeyEventResult.ignored;
      _focusCell(row.id, column);
      return KeyEventResult.handled;
    }
    final keyboard = HardwareKeyboard.instance;
    final command = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (keyboard.isAltPressed) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (command) {
      if (key != LogicalKeyboardKey.keyC ||
          keyboard.isShiftPressed ||
          event is! KeyDownEvent ||
          cell == null ||
          _session.hasSelection) {
        return KeyEventResult.ignored;
      }
      unawaited(_copyValue(cell));
      return KeyEventResult.handled;
    }
    if (!keyboard.isShiftPressed) {
      final forward = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
      final step = switch (key) {
        LogicalKeyboardKey.arrowUp => (rows: -1, columns: 0),
        LogicalKeyboardKey.arrowDown => (rows: 1, columns: 0),
        LogicalKeyboardKey.arrowLeft => (rows: 0, columns: -forward),
        LogicalKeyboardKey.arrowRight => (rows: 0, columns: forward),
        _ => null,
      };
      if (step != null) {
        _moveCellFocus(row, column, rows: step.rows, columns: step.columns);
        return KeyEventResult.handled;
      }
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.f2) {
      _beginEdit(row, column, cell);
      return KeyEventResult.handled;
    }
    // Typing replaces the value, as in a spreadsheet. Booleans have a picker.
    final character = event.character;
    if (character == null ||
        character.trim().isEmpty ||
        character.codeUnitAt(0) < 0x20 ||
        character.codeUnitAt(0) == 0x7F ||
        cell?.kind == JsonNodeKind.boolean) {
      return KeyEventResult.ignored;
    }
    _beginEdit(row, column, cell);
    if (_editingRowId != row.id ||
        _editingColumn?.identity != column.identity) {
      return KeyEventResult.handled;
    }
    _cellText.value = TextEditingValue(
      text: character,
      selection: TextSelection.collapsed(offset: character.length),
    );
    _changed(character);
    return KeyEventResult.handled;
  }

  /// Moves the focus to the next editable cell in one direction, scrolling to
  /// it when it is not on screen.
  void _moveCellFocus(
    JsonNode row,
    _TableColumn column, {
    required int rows,
    required int columns,
  }) {
    final document = _doc.document;
    var rowIndex = _lastDisplayedRows.indexWhere((node) => node.id == row.id);
    var columnIndex = _lastColumns.indexWhere(
      (candidate) => candidate.identity == column.identity,
    );
    if (rowIndex < 0 || columnIndex < 0) return;
    while (true) {
      rowIndex += rows;
      columnIndex += columns;
      if (rowIndex < 0 ||
          rowIndex >= _lastDisplayedRows.length ||
          columnIndex < 0 ||
          columnIndex >= _lastColumns.length) {
        return;
      }
      final nextRow = _lastDisplayedRows[rowIndex];
      final nextColumn = _lastColumns[columnIndex];
      final cell = _resolveSegments(document, nextRow, nextColumn.segments);
      if (_canEditCell(nextRow, nextColumn, cell)) {
        _focusCell(nextRow.id, nextColumn);
        return;
      }
    }
  }

  /// Scrolls the cell of [rowId] and [column] into view and focuses it once
  /// it is built. Safe to call while building.
  void _focusCell(JsonNodeId rowId, _TableColumn column) {
    void focus(Duration _) {
      final grid = _gridFocus.context;
      if (!mounted || grid == null || _editingColumn != null) return;
      void visit(Element element) {
        if (element is StatefulElement && element.state is _EditableCellState) {
          final state = element.state as _EditableCellState;
          if (state.widget.rowId == rowId &&
              state.widget.columnIdentity == column.identity) {
            state.focus();
          }
          return;
        }
        element.visitChildren(visit);
      }

      (grid as Element).visitChildren(visit);
    }

    void reveal(ScrollController controller, double start, double extent) {
      if (!controller.hasClients) return;
      final position = controller.position;
      final offset = math.min(
        start,
        math.max(position.pixels, start + extent - position.viewportDimension),
      );
      controller.jumpTo(
        offset.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }

    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!mounted || _editingColumn != null) return;
      final row = _lastDisplayedRows.indexWhere((row) => row.id == rowId);
      final index = _lastColumns.indexWhere(
        (candidate) => candidate.identity == column.identity,
      );
      if (row < 0 || index < 0) return;
      reveal(_tableVScroll, row * _lastRowHeight, _lastRowHeight);
      reveal(
        _tableHScroll,
        _lastLayout.starts[index],
        _lastLayout.widths[index],
      );
      binding
        ..addPostFrameCallback(focus)
        ..ensureVisualUpdate();
    });
    binding.ensureVisualUpdate();
  }

  /// Pane-level `Ctrl`/`Cmd`+`F` and replace-shortcut handling.
  KeyEventResult _onTablePaneKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !widget.enableSearchShortcut) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (!widget.readOnly && _isTableReplaceShortcut(event)) {
      _openTableFind(replace: true);
      return KeyEventResult.handled;
    }
    if ((keyboard.isControlPressed || keyboard.isMetaPressed) &&
        event.logicalKey == LogicalKeyboardKey.keyF) {
      if (_session.searchVisible) {
        _closeTableFind();
      } else {
        _openTableFind();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _isTableReplaceShortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final platform = Theme.of(context).platform;
    final apple =
        platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
    if (apple) {
      return key == LogicalKeyboardKey.keyF &&
          keyboard.isMetaPressed &&
          keyboard.isAltPressed;
    }
    return key == LogicalKeyboardKey.keyH && keyboard.isControlPressed;
  }

  /// Shared status bar: target breadcrumb, item count (plus the shown
  /// count while filtered), and a copy-path action with copied feedback.
  Widget _buildTableStatusBar(
    BuildContext context, {
    required JsonDocument document,
    required JsonEditorStyle style,
    required JsonEditorStrings strings,
    required JsonNode target,
    required List<JsonNode> rows,
    required List<JsonNode> displayedRows,
  }) {
    final targetPath =
        _session.formattedTargetPath ?? document.formatPath(target);
    final filtered = displayedRows.length != rows.length;
    void copyPath() {
      unawaited(_copyPath(target));
      _statusCopyTimer?.cancel();
      setState(() => _statusCopied = true);
      _statusCopyTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _statusCopied = false);
      });
    }

    final defaultStatusBar = JsonEditorStatusBar(
      key: const ValueKey('jsonTableStatusBar'),
      style: style,
      content: [
        Expanded(
          child: JsonEditorStatusBarItems(
            children: [
              JsonEditorStatusBarText(
                targetPath,
                style: style,
                emphasized: true,
              ),
              JsonEditorStatusBarSeparator(style: style),
              JsonEditorStatusBarText(
                '${target.childCount} ${strings.childrenLabel(isObject: false, count: target.childCount)}',
                style: style,
              ),
              if (filtered) ...[
                JsonEditorStatusBarSeparator(style: style),
                JsonEditorStatusBarText(
                  strings.tableShownCount(displayedRows.length),
                  style: style,
                ),
              ],
            ],
          ),
        ),
      ],
      trailing: [
        JsonEditorStatusBarButton(
          icon: _statusCopied ? style.icons.copied : style.icons.copyPath,
          tooltip: _statusCopied ? strings.copied : strings.copyPath,
          onPressed: copyPath,
          style: style,
        ),
      ],
    );
    final builder = widget.statusBarBuilder;
    if (builder == null) return defaultStatusBar;
    return builder(
      context,
      JsonTableStatusBarDetails(
        session: _session,
        target: target,
        targetPath: targetPath,
        rowCount: rows.length,
        displayedRowCount: displayedRows.length,
        copyPath: copyPath,
        style: style,
        strings: strings,
      ),
      defaultStatusBar,
    );
  }

  /// Label of the column the Table search is scoped to.
  String _searchScopeLabel(
    List<_TableColumn> columns,
    JsonEditorStrings strings,
  ) {
    for (final column in columns) {
      if (column.id == _session.searchColumnId) return column.label;
    }
    return strings.tableSearchAllColumns;
  }

  /// Table target picker on the shared menu: a chrome-button trigger
  /// (current target label, ellipsized to the picker width) opening a
  /// [JsonEditorMenuAnchor] with one selected item per candidate array.
  Widget _buildTargetPicker(
    JsonDocument document,
    List<JsonNode> targets,
    JsonNode target,
    JsonEditorStyle style,
    JsonEditorStrings strings,
  ) {
    String labelFor(JsonNode node) =>
        '${document.formatPath(node)}  \u00b7  ${node.childCount} ${strings.childrenLabel(isObject: false, count: node.childCount)}';
    final label = labelFor(target);
    return ConstrainedBox(
      key: const ValueKey('jsonTableTargetPicker'),
      constraints: const BoxConstraints(maxWidth: 280),
      child: JsonEditorMenuButton(
        label: label,
        tooltip: label,
        variant: JsonEditorButtonVariant.outline,
        size: JsonEditorButtonSize.forBar(context, style: style),
        labelMode: JsonEditorButtonLabelMode.always,
        ellipsize: true,
        enabled: targets.length >= 2,
        style: style,
        itemsBuilder: (context) => [
          for (final node in targets)
            JsonEditorMenuItem(
              label: labelFor(node),
              selected: node.id == target.id,
              enabled: targets.length >= 2,
              onInvoke: () => _selectTarget(document, node.id),
            ),
        ],
      ),
    );
  }

  /// Builds the shared toolbar (history, copy, target picker).
  ///
  /// Copy targets the selected rows (copied as a JSON array in displayed
  /// order, exactly like the selection bar) or, with no selection, the
  /// active row when it is currently displayed. The label names the
  /// actual target; with neither, Copy is disabled.
  Widget _buildToolbar(
    BuildContext context, {
    required JsonEditorStyle style,
    required JsonEditorStrings strings,
    required JsonDocument document,
    required List<JsonNode> targets,
    required JsonNode? target,
    required List<JsonNode> displayedRows,
  }) {
    final doc = _doc;
    var selectedCount = 0;
    if (_session.hasSelection) {
      final selected = _session.selectedRowIds;
      for (final row in displayedRows) {
        if (selected.contains(row.id)) selectedCount++;
      }
    }
    JsonNode? activeRow;
    final activeId = _session.activeRowId;
    if (selectedCount == 0 && activeId != null) {
      for (final row in displayedRows) {
        if (row.id == activeId) {
          activeRow = row;
          break;
        }
      }
    }
    final hasSelection = selectedCount > 0;
    final showCopyCommand = !hasSelection || !widget.showSelectionBar;
    final copyLabel = hasSelection
        ? strings.copySelectedCount(selectedCount)
        : strings.copyRow;
    final copyEnabled = hasSelection || activeRow != null;
    final commands = <JsonEditorCommand>[
      if (target != null)
        JsonEditorCommand(
          id: 'find',
          label: strings.find,
          icon: style.icons.search,
          toggle: true,
          selected: _session.searchVisible,
          onInvoke: _session.searchVisible ? _closeTableFind : _openTableFind,
        ),
      if (target != null && showCopyCommand)
        JsonEditorCommand(
          id: 'copy',
          label: copyLabel,
          tooltip: copyLabel,
          icon: Icons.copy_rounded,
          enabled: copyEnabled,
          copied: _toolbarCopied,
          // Copy routes through the session's headless text getters
          // (selected rows, else the active row) — except that a custom
          // `onCopyValue` hook keeps intercepting the single-row copy,
          // exactly as row-action copies do.
          onInvoke: !copyEnabled
              ? null
              : hasSelection
              ? () => unawaited(_copyToolbarSelection())
              : widget.options.onCopyValue != null
              ? () => unawaited(_copyToolbarValue(activeRow!))
              : _copyToolbarTarget,
        ),
      if (target != null && !widget.readOnly)
        JsonEditorCommand(
          id: 'transform',
          label: strings.edit.transform,
          icon: style.icons.transform,
          enabled: _canTransform(target),
          onInvoke: () => unawaited(_transformTarget(target.id)),
        ),
      if (target != null)
        JsonEditorCommand(
          id: 'exportCsv',
          label: strings.exportCsv,
          icon: style.icons.csv,
          iconOnly: true,
          enabled: target.childCount > 0,
          onInvoke: () => unawaited(_exportCsv(target)),
        ),
    ];
    final showPicker =
        target != null &&
        targets.length > 1 &&
        widget.options.targetPath == null;
    // The target summary lives in the status bar now; the toolbar carries
    // no status text.
    const status = null;
    final modeActions = showPicker
        ? <Widget>[
            _buildTargetPicker(document, targets, target, style, strings),
          ]
        : const <Widget>[];
    final details = JsonEditorToolbarDetails(
      document: doc,
      readOnly: widget.readOnly,
      undo: _tableUndo,
      redo: _tableRedo,
      canUndo: _canUndoFromSession(),
      canRedo: _canRedoFromSession(),
      isDirty: doc.isDirty,
      markClean: doc.markClean,
      onSave: jsonEditorSaveHandler(
        doc,
        widget.onSave,
        commitEdits: _commitEdits,
      ),
      statusMessage: status,
      commands: commands,
      style: style,
      strings: strings,
      modeActions: modeActions,
      narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
    );
    final defaultToolbar = JsonEditorToolbar.fromDetails(details);
    final builder = widget.toolbarBuilder;
    if (builder == null) return defaultToolbar;
    return builder(context, details, defaultToolbar);
  }

  /// Tabulable targets, reused while the document and explicit target path
  /// are unchanged.
  List<JsonNode> _stagedTargets(JsonDocument document) {
    final cached = _stageTargets;
    if (cached != null &&
        identical(_stageTargetsDocument, document) &&
        _samePath(_stageTargetsExplicitPath, widget.options.targetPath)) {
      return cached;
    }
    _stageTargetsDocument = document;
    _stageTargetsExplicitPath = widget.options.targetPath;
    _targetScanCount++;
    final targets = _targets(document);
    _stageTargetIds = {for (final target in targets) target.id};
    return _stageTargets = targets;
  }

  /// Drops every stage that depends on a target, releasing its document.
  ///
  /// The target list itself is kept: it is keyed by the current document and
  /// an empty result still spares the next pass a full scan.
  void _resetRowStages() {
    _stageDocument = null;
    _stageTargetId = null;
    _stageTargetPath = null;
    _stageRows = null;
    _stageColumnRows = null;
    _stageColumnToken = null;
    _stageDiscoveredColumns = null;
    _stageDisplayColumnSource = null;
    _stageDisplayColumns = null;
    _stageDisplayColumnTrie = null;
    _stageSortRows = null;
    _stageSortColumns = null;
    _stageSortColumnId = null;
    _stageSortedRows = null;
    _stageMatchRows = null;
    _stageMatchColumns = null;
    _stageMatchQuery = '';
    _stageMatchOptions = null;
    _stageMatchScope = null;
    _stageMatches = null;
  }

  /// Drops every derivation stage, including the target list.
  void _resetStages() {
    _stageTargetsDocument = null;
    _stageTargetsExplicitPath = null;
    _stageTargets = null;
    _stageTargetIds = const {};
    _resetRowStages();
  }

  /// Child rows of [target], reused while the document, target and path are
  /// unchanged.
  List<JsonNode> _stagedRows(JsonDocument document, JsonNode target) {
    final cached = _stageRows;
    if (cached != null &&
        identical(_stageDocument, document) &&
        _stageTargetId == target.id &&
        _samePath(_stageTargetPath, _session.targetPath)) {
      return cached;
    }
    _stageDocument = document;
    _stageTargetId = target.id;
    _stageTargetPath = _session.targetPath;
    _rowExtractionCount++;
    final nodes = document.nodes;
    final rows = <JsonNode>[];
    var index = target.flatIndex + 1;
    final end = math.min(target.subtreeEndIndex, nodes.length);
    while (index < end) {
      final child = nodes[index];
      rows.add(child);
      index = child.isCollection && child.subtreeEndIndex >= index
          ? child.subtreeEndIndex + 1
          : index + 1;
    }
    return _stageRows = rows;
  }

  /// Discovered columns, reused while the source rows and flattening are
  /// unchanged.
  List<_TableColumn> _stagedDiscoveredColumns(
    JsonDocument document,
    List<JsonNode> rows,
  ) {
    final cached = _stageDiscoveredColumns;
    if (cached != null &&
        identical(_stageColumnRows, rows) &&
        _stageColumnFlatten == widget.options.flattenNested &&
        identical(_stageColumnToken, _session.targetToken)) {
      return cached;
    }
    _stageColumnRows = rows;
    _stageColumnFlatten = widget.options.flattenNested;
    _stageColumnToken = _session.targetToken;
    _columnDiscoveryCount++;
    return _stageDiscoveredColumns = _collectColumns(document, rows);
  }

  /// Columns after the [JsonTableOptions.maxColumns] cap, paired with
  /// their segment prefix trie.
  (List<_TableColumn>, _ColumnTrieNode) _stagedDisplayColumns(
    List<_TableColumn> all,
  ) {
    final maxColumns = widget.options.maxColumns;
    final cached = _stageDisplayColumns;
    final cachedTrie = _stageDisplayColumnTrie;
    if (cached != null &&
        cachedTrie != null &&
        identical(_stageDisplayColumnSource, all) &&
        _stageDisplayMaxColumns == maxColumns) {
      return (cached, cachedTrie);
    }
    _stageDisplayColumnSource = all;
    _stageDisplayMaxColumns = maxColumns;
    final display = all.length > maxColumns ? all.sublist(0, maxColumns) : all;
    final trie = _buildColumnTrie(display);
    _stageDisplayColumns = display;
    _stageDisplayColumnTrie = trie;
    return (display, trie);
  }

  /// Sorted rows, reused while rows, columns, and sort inputs are unchanged.
  List<JsonNode> _stagedSortedRows(
    JsonDocument document,
    List<JsonNode> rows,
    List<_TableColumn> allColumns,
  ) {
    final cached = _stageSortedRows;
    if (cached != null &&
        identical(_stageSortRows, rows) &&
        identical(_stageSortColumns, allColumns) &&
        _stageSortColumnId == _sortColumnId &&
        _stageSortAscending == _sortAscending) {
      return cached;
    }
    _stageSortRows = rows;
    _stageSortColumns = allColumns;
    _stageSortColumnId = _sortColumnId;
    _stageSortAscending = _sortAscending;
    _sortComputationCount++;
    final columnById = <JsonTableColumnId, _TableColumn>{
      for (final column in allColumns) column.id: column,
    };
    return _stageSortedRows = _sortedRows(document, rows, columnById);
  }

  /// Search result, reused while rows, columns, query, options, and scope
  /// are unchanged (a filter-only toggle reuses it without rescanning).
  ({
    List<JsonTableSearchMatch> matches,
    Map<JsonNodeId, Set<String>>? matchedCells,
    String? error,
  })
  _stagedTableMatches(
    JsonDocument document,
    List<JsonNode> sortedRows,
    List<_TableColumn> columns,
    _ColumnTrieNode displayTrie,
  ) {
    final cached = _stageMatches;
    if (cached != null &&
        identical(_stageMatchRows, sortedRows) &&
        identical(_stageMatchColumns, columns) &&
        _stageMatchQuery == _session.searchQuery &&
        _stageMatchOptions == _session.searchOptions &&
        _stageMatchScope == _session.searchColumnId) {
      return cached;
    }
    _stageMatchRows = sortedRows;
    _stageMatchColumns = columns;
    _stageMatchQuery = _session.searchQuery;
    _stageMatchOptions = _session.searchOptions;
    _stageMatchScope = _session.searchColumnId;
    if (_session.searchQuery.isNotEmpty) _matchComputationCount++;
    return _stageMatches = _computeTableMatches(
      document,
      sortedRows,
      columns,
      displayTrie,
    );
  }

  static final RegExp _labelNeedsQuoting = RegExp(r'[.\[\]]');

  static _ColumnTrieNode _buildColumnTrie(List<_TableColumn> columns) {
    final root = _ColumnTrieNode();
    for (var i = 0; i < columns.length; i++) {
      var node = root;
      for (final segment in columns[i].segments) {
        final children = node.children ??= <Object, _ColumnTrieNode>{};
        node = children.putIfAbsent(segment, _ColumnTrieNode.new);
      }
      node.columnIndex = i;
    }
    return root;
  }

  List<_TableColumn> _collectColumns(
    JsonDocument document,
    List<JsonNode> rows,
  ) {
    final ordered = <_TableColumn>[];
    final rootTrie = _ColumnTrieNode();
    final flatten = widget.options.flattenNested;
    final nodes = document.nodes;
    final segments = <Object>[];
    final stack = <_TableWalkFrame>[];
    for (final row in rows) {
      if (!row.isCollection || row.isCircularReference || row.childCount == 0) {
        continue;
      }
      stack.add(
        _TableWalkFrame(
          index: row.flatIndex + 1,
          end: math.min(row.subtreeEndIndex, nodes.length),
          depth: 1,
          trie: rootTrie,
          hasSegment: false,
        ),
      );
      while (stack.isNotEmpty) {
        final frame = stack.last;
        if (frame.index >= frame.end) {
          stack.removeLast();
          if (frame.hasSegment) segments.removeLast();
          continue;
        }
        final idx = frame.index;
        final child = nodes[idx];
        frame.index = child.isCollection && child.subtreeEndIndex >= idx
            ? child.subtreeEndIndex + 1
            : idx + 1;
        final segment = child.key ?? child.arrayIndex;
        if (segment == null) continue;
        final children = frame.trie.children ??= <Object, _ColumnTrieNode>{};
        final childTrie = children.putIfAbsent(segment, _ColumnTrieNode.new);
        final isLeaf =
            !child.isCollection ||
            child.isCircularReference ||
            child.childCount == 0 ||
            frame.depth >= _kTableMaxFlattenDepth ||
            !flatten;
        if (isLeaf) {
          if (childTrie.columnIndex < 0) {
            childTrie.columnIndex = ordered.length;
            segments.add(segment);
            ordered.add(
              _TableColumn(
                List<Object>.of(segments),
                _labelFor(segments),
                _identityForSegments(segments),
                _session.columnIdForSegments(segments),
              ),
            );
            segments.removeLast();
          }
        } else {
          segments.add(segment);
          stack.add(
            _TableWalkFrame(
              index: child.flatIndex + 1,
              end: math.min(child.subtreeEndIndex, nodes.length),
              depth: frame.depth + 1,
              trie: childTrie,
              hasSegment: true,
            ),
          );
        }
      }
    }
    return ordered;
  }

  void _fillRowCells(
    JsonDocument document,
    JsonNode row,
    _ColumnTrieNode rootTrie,
    List<JsonNode?> out,
    bool flatten,
  ) {
    out.fillRange(0, out.length, null);
    if (!row.isCollection ||
        row.isCircularReference ||
        row.childCount == 0 ||
        rootTrie.children == null) {
      return;
    }
    final nodes = document.nodes;
    final stack = _walkStack..clear();
    try {
      stack.add(
        _TableWalkFrame(
          index: row.flatIndex + 1,
          end: math.min(row.subtreeEndIndex, nodes.length),
          depth: 1,
          trie: rootTrie,
          hasSegment: false,
        ),
      );
      while (stack.isNotEmpty) {
        final frame = stack.last;
        if (frame.index >= frame.end) {
          stack.removeLast();
          continue;
        }
        final idx = frame.index;
        final child = nodes[idx];
        frame.index = child.isCollection && child.subtreeEndIndex >= idx
            ? child.subtreeEndIndex + 1
            : idx + 1;
        final segment = child.key ?? child.arrayIndex;
        if (segment == null) continue;
        final nextTrie = frame.trie.children?[segment];
        if (nextTrie == null) continue;
        final isLeaf =
            !child.isCollection ||
            child.isCircularReference ||
            child.childCount == 0 ||
            frame.depth >= _kTableMaxFlattenDepth ||
            !flatten;
        if (isLeaf) {
          if (nextTrie.columnIndex >= 0) {
            out[nextTrie.columnIndex] = child;
          }
        } else if (nextTrie.children != null) {
          stack.add(
            _TableWalkFrame(
              index: child.flatIndex + 1,
              end: math.min(child.subtreeEndIndex, nodes.length),
              depth: frame.depth + 1,
              trie: nextTrie,
              hasSegment: false,
            ),
          );
        }
      }
    } finally {
      stack.clear();
    }
  }

  List<JsonNode> _sortedRows(
    JsonDocument document,
    List<JsonNode> rows,
    Map<JsonTableColumnId, _TableColumn> columnById,
  ) {
    final sortId = _sortColumnId;
    final column = sortId == null ? null : columnById[sortId];
    if (column == null) return rows;
    final entries = <({JsonNode row, Object? key})>[
      for (final row in rows)
        () {
          final cell = _resolveSegments(document, row, column.segments);
          final Object? key;
          if (cell == null) {
            key = null;
          } else if (!cell.isCollection && !cell.isCircularReference) {
            key = cell.exactValue;
          } else {
            key = document.subtreeJsonValue(cell);
          }
          return (row: row, key: key);
        }(),
    ];
    entries.sort((a, b) {
      final result = compareJsonValues(a.key, b.key);
      if (result == 0) return a.row.flatIndex.compareTo(b.row.flatIndex);
      return _sortAscending ? result : -result;
    });
    return [for (final entry in entries) entry.row];
  }

  static String _identityForSegments(List<Object> segments) =>
      jsonEncode(segments);

  static String _labelFor(List<Object> segments) {
    final buffer = StringBuffer();
    for (final segment in segments) {
      if (segment is int) {
        buffer.write('[$segment]');
      } else if ((segment as String).isEmpty ||
          segment.contains(_labelNeedsQuoting)) {
        buffer.write('[${jsonEncode(segment)}]');
      } else {
        if (buffer.isNotEmpty) buffer.write('.');
        buffer.write(segment);
      }
    }
    return buffer.toString();
  }

  static JsonNode? _childAtSegment(
    JsonDocument document,
    JsonNode parent,
    Object segment,
  ) {
    if (!parent.isCollection) return null;
    final nodes = document.nodes;
    var index = parent.flatIndex + 1;
    final end = math.min(parent.subtreeEndIndex, nodes.length);
    while (index < end) {
      final child = nodes[index];
      if (segment is String
          ? child.key == segment
          : child.arrayIndex == segment) {
        return child;
      }
      index = child.isCollection && child.subtreeEndIndex >= index
          ? child.subtreeEndIndex + 1
          : index + 1;
    }
    return null;
  }

  static JsonNode? _resolveSegments(
    JsonDocument document,
    JsonNode from,
    List<Object> segments,
  ) {
    var current = from;
    for (final segment in segments) {
      final next = _childAtSegment(document, current, segment);
      if (next == null) return null;
      current = next;
    }
    return current;
  }
}

/// Iterative stack frame for [_JsonTableState._collectColumns] and
/// [_JsonTableState._fillRowCells].
class _TableWalkFrame {
  _TableWalkFrame({
    required this.index,
    required this.end,
    required this.depth,
    required this.trie,
    required this.hasSegment,
  });

  int index;
  final int end;
  final int depth;
  final _ColumnTrieNode trie;
  final bool hasSegment;
}

/// Row and cell styles, scalers, and decorations shared by every visible
/// [_JsonTreeTableRow] during a single grid build pass.
class _TableRowThemeData {
  const _TableRowThemeData({
    required this.scheme,
    required this.textScaler,
    required this.scaledBaseFont,
    required this.foreground,
    required this.muted,
    required this.baseBg,
    required this.hoverColor,
    required this.numberStyle,
    required this.indexTextStyle,
    required this.missingEditableStyle,
    required this.missingReadOnlyStyle,
    required this.hiddenCountStyle,
    required this.defaultCellDecoration,
    required this.matchCellDecoration,
    required this.activeMatchCellDecoration,
    required this.editingCellDecoration,
    required this.collectionDecoration,
    required this.indexCellDecoration,
    required this.rowPlainDecoration,
    required this.rowAlternateDecoration,
    required this.rowSelectedDecoration,
    required this.rowActiveDecoration,
    required this.rowHoverDecoration,
  });

  factory _TableRowThemeData.from({
    required ColorScheme scheme,
    required TextScaler textScaler,
    required double scaledBaseFont,
    required JsonEditorStyle style,
    required Color foreground,
    required Color muted,
    required Color borderColor,
    required TextStyle cellTextStyle,
    required Color activeColor,
  }) {
    final paletteBg = style.palette.background;
    final baseBg = (paletteBg != null && paletteBg.a > 0)
        ? paletteBg
        : scheme.surface;
    final hoverColor =
        style.palette.hoverFill ?? foreground.withValues(alpha: 0.05);
    final defaultBorder = BorderDirectional(
      end: BorderSide(color: borderColor),
    );
    final matchFillColor = style.palette.matchFill ?? scheme.primaryContainer;
    final currentMatchFillColor =
        style.palette.currentMatchFill ?? activeColor.withValues(alpha: 0.25);
    final rowBottomBorder = Border(bottom: BorderSide(color: borderColor));
    return _TableRowThemeData(
      scheme: scheme,
      textScaler: textScaler,
      scaledBaseFont: scaledBaseFont,
      foreground: foreground,
      muted: muted,
      baseBg: baseBg,
      hoverColor: hoverColor,
      numberStyle: style.numberTextStyle.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      indexTextStyle: cellTextStyle.copyWith(
        color: muted,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      missingEditableStyle: cellTextStyle.copyWith(
        color: cellTextStyle.color?.withValues(alpha: 0.45),
      ),
      missingReadOnlyStyle: cellTextStyle.copyWith(
        color: cellTextStyle.color?.withValues(alpha: 0.35),
      ),
      hiddenCountStyle: TextStyle(color: muted),
      defaultCellDecoration: BoxDecoration(border: defaultBorder),
      matchCellDecoration: BoxDecoration(
        color: matchFillColor.withValues(alpha: 0.22),
        border: defaultBorder,
      ),
      activeMatchCellDecoration: BoxDecoration(
        color: currentMatchFillColor.withValues(alpha: 0.35),
        border: Border.all(color: activeColor, width: 1.5),
      ),
      editingCellDecoration: BoxDecoration(
        color: activeColor.withValues(alpha: 0.12),
        border: Border.all(color: activeColor, width: 1.5),
      ),
      collectionDecoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      indexCellDecoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.035),
        border: defaultBorder,
      ),
      rowPlainDecoration: BoxDecoration(
        color: Colors.transparent,
        border: rowBottomBorder,
      ),
      rowAlternateDecoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.028),
        border: rowBottomBorder,
      ),
      rowSelectedDecoration: BoxDecoration(
        color: Color.alphaBlend(style.palette.selectionFill, baseBg),
        border: rowBottomBorder,
      ),
      rowActiveDecoration: BoxDecoration(
        color: Color.alphaBlend(activeColor.withValues(alpha: 0.07), baseBg),
        border: rowBottomBorder,
      ),
      rowHoverDecoration: BoxDecoration(
        color: Color.alphaBlend(hoverColor, baseBg),
        border: rowBottomBorder,
      ),
    );
  }

  final ColorScheme scheme;
  final TextScaler textScaler;
  final double scaledBaseFont;
  final Color foreground;
  final Color muted;
  final Color baseBg;
  final Color hoverColor;
  final TextStyle numberStyle;
  final TextStyle indexTextStyle;
  final TextStyle missingEditableStyle;
  final TextStyle missingReadOnlyStyle;
  final TextStyle hiddenCountStyle;
  final BoxDecoration defaultCellDecoration;
  final BoxDecoration matchCellDecoration;
  final BoxDecoration activeMatchCellDecoration;
  final BoxDecoration editingCellDecoration;
  final BoxDecoration collectionDecoration;
  final BoxDecoration indexCellDecoration;
  final BoxDecoration rowPlainDecoration;
  final BoxDecoration rowAlternateDecoration;
  final BoxDecoration rowSelectedDecoration;
  final BoxDecoration rowActiveDecoration;
  final BoxDecoration rowHoverDecoration;
}

/// One table row with a reserved trailing action area.
class _JsonTreeTableRow extends StatefulWidget {
  const _JsonTreeTableRow({
    super.key,
    required this.rowNode,
    required this.columns,
    required this.cells,
    required this.hiddenCount,
    required this.style,
    required this.strings,
    required this.readOnly,
    required this.layout,
    required this.hiddenWidth,
    required this.cellTextStyle,
    required this.rowTheme,
    required this.editingColumnIndex,
    required this.colRangeTick,
    required this.visibleColRange,
    required this.editor,
    required this.activeColor,
    required this.showRowActions,
    required this.actionsEnabled,
    required this.rowActionsVisibility,
    required this.rowHeight,
    required this.indexWidth,
    required this.alternate,
    required this.markOf,
    required this.canEditCell,
    required this.canAct,
    required this.canActNode,
    required this.viewportWidth,
    required this.onBeginEdit,
    required this.onCellKey,
    required this.onToggleBoolean,
    required this.valueBuilder,
    required this.onPickCellColor,
    required this.onPickCellDateTime,
    required this.onEditFirstCell,
    required this.onInsertRowBefore,
    required this.onInsertRowAfter,
    required this.onDuplicateRow,
    required this.onRemoveRow,
    required this.onChangeCellType,
    required this.onRemoveCell,
    required this.onCutCell,
    required this.onPasteCell,
    required this.onShowFullCellValue,
    required this.onCopyValue,
    required this.onCopyPath,
    required this.selectionEnabled,
    required this.showCheckboxes,
    required this.selectOnRowTap,
    required this.rowSelected,
    required this.selectionCount,
    required this.onDuplicateSelected,
    required this.onRemoveSelected,
    required this.onCopySelected,
    required this.toggleRowSelection,
    required this.isActiveRow,
    required this.matchedColumns,
    required this.activeMatchColumn,
    required this.onRowTap,
    required this.onRowCheckboxChanged,
    required this.onRowSelectTap,
    required this.onDragStart,
    required this.canMoveRow,
    required this.onMoveRow,
  });

  /// Follows the pointer that drags this row by its number.
  final PointerDownEventListener? onDragStart;
  final bool Function(JsonNode row, bool down) canMoveRow;
  final void Function(JsonNode row, bool down) onMoveRow;

  final JsonNode rowNode;
  final List<_TableColumn> columns;
  final List<JsonNode?> cells;
  final int hiddenCount;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;
  final bool readOnly;
  final JsonTableColumnLayout layout;

  /// Width of the note on hidden columns.
  final double hiddenWidth;
  final TextStyle cellTextStyle;
  final _TableRowThemeData rowTheme;
  final int? editingColumnIndex;
  final ValueListenable<int> colRangeTick;
  final ({int start, int end}) Function() visibleColRange;
  final Widget Function()? editor;
  final Color activeColor;
  final bool showRowActions;
  final bool actionsEnabled;
  final JsonEditorRowActionsVisibility rowActionsVisibility;
  final double rowHeight;
  final double indexWidth;
  final bool alternate;
  final JsonNodeMark Function(JsonNode node) markOf;
  final bool Function(_TableColumn column, JsonNode? cell) canEditCell;
  final bool Function(JsonEditAction action) canAct;
  final bool Function(JsonNode node, JsonEditAction action) canActNode;
  final double viewportWidth;
  final void Function(JsonNode row, _TableColumn column, JsonNode? cell)
  onBeginEdit;
  final KeyEventResult Function(
    JsonNode row,
    _TableColumn column,
    JsonNode? cell,
    KeyEvent event,
  )
  onCellKey;
  final void Function(JsonNode row, _TableColumn column, JsonNode cell)
  onToggleBoolean;
  final JsonEditorValueBuilder? valueBuilder;
  final Future<void> Function(JsonNode cell, JsonTreeHexColor hex)
  onPickCellColor;
  final Future<void> Function(JsonNode cell, JsonEditorDateTime initial)
  onPickCellDateTime;
  final ValueChanged<JsonNode> onEditFirstCell;
  final ValueChanged<JsonNode> onInsertRowBefore;
  final ValueChanged<JsonNode> onInsertRowAfter;
  final ValueChanged<JsonNode> onDuplicateRow;
  final ValueChanged<JsonNode> onRemoveRow;
  final void Function(JsonNode cell, JsonNodeKind kind) onChangeCellType;
  final ValueChanged<JsonNode> onRemoveCell;
  final Future<void> Function(JsonNode cell) onCutCell;
  final Future<void> Function(JsonNode row, _TableColumn column, JsonNode? cell)
  onPasteCell;
  final Future<void> Function(JsonNode cell) onShowFullCellValue;
  final Future<void> Function(JsonNode node) onCopyValue;
  final Future<void> Function(JsonNode node) onCopyPath;

  /// Whether row-selection checkboxes are shown.
  final bool selectionEnabled;

  /// Whether selection checkboxes are rendered in the index cell.
  final bool showCheckboxes;

  /// Whether a plain tap toggles row selection instead of editing a cell.
  final bool selectOnRowTap;

  /// Whether this row is selected.
  final bool rowSelected;

  /// Total number of currently selected rows.
  final int selectionCount;

  /// Duplicates all selected rows.
  final VoidCallback onDuplicateSelected;

  /// Removes all selected rows.
  final VoidCallback onRemoveSelected;

  /// Copies all selected rows.
  final Future<void> Function() onCopySelected;

  /// Toggles this row's selection state.
  final VoidCallback toggleRowSelection;

  /// Whether this row is the active row (e.g. tapped in read-only mode).
  final bool isActiveRow;

  /// Column identities in this row matching the current search query.
  final Set<String>? matchedColumns;

  /// Column identity of the current active search match in this row.
  final String? activeMatchColumn;

  /// Called when a row is tapped to mark it active.
  final VoidCallback onRowTap;

  /// Called with the row and whether Shift was held (range selection).
  final void Function(JsonNode row, bool shift) onRowCheckboxChanged;

  /// Called when a row or cell tap triggers modifier/tap-to-select selection.
  final void Function({required bool shift, required bool replace})
  onRowSelectTap;

  @override
  State<_JsonTreeTableRow> createState() => _JsonTreeTableRowState();
}

class _JsonTreeTableRowState extends State<_JsonTreeTableRow> {
  bool _hovered = false;
  bool _focused = false;
  int? _hoveredColumnIndex;
  bool _menuOpenForRow = false;
  int? _menuColumnIndex;

  bool get _editingThisRow => widget.editingColumnIndex != null;

  bool get _hasEditableCell {
    final columns = widget.columns;
    final cells = widget.cells;
    for (var i = 0; i < columns.length; i++) {
      final cell = cells[i];
      if (cell != null && widget.canEditCell(columns[i], cell)) return true;
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant _JsonTreeTableRow old) {
    super.didUpdateWidget(old);
    if (old.rowNode.id != widget.rowNode.id) {
      _hovered = false;
      _hoveredColumnIndex = null;
      _menuOpenForRow = false;
      _menuColumnIndex = null;
    }
  }

  int? _columnIndexAt(Offset localPosition) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final dx = rtl ? box.size.width - localPosition.dx : localPosition.dx;
    if (dx < widget.indexWidth) return null;
    return widget.layout.indexAt(dx - widget.indexWidth);
  }

  List<JsonEditorMenuItem> _cleanMenuItems(List<JsonEditorMenuItem> items) {
    final cleaned = <JsonEditorMenuItem>[];
    for (final item in items) {
      if (item.isDivider && (cleaned.isEmpty || cleaned.last.isDivider)) {
        continue;
      }
      cleaned.add(item);
    }
    if (cleaned.isNotEmpty && cleaned.last.isDivider) {
      cleaned.removeLast();
    }
    return cleaned;
  }

  List<JsonEditorMenuItem> _changeTypeItems(JsonNode cell) {
    final edit = widget.strings.edit;
    final icons = widget.style.icons;
    JsonEditorMenuItem item(JsonNodeKind kind, IconData icon) =>
        JsonEditorMenuItem(
          label: edit.typeName(kind),
          icon: cell.kind == kind ? icons.copied : icon,
          onInvoke: () => widget.onChangeCellType(cell, kind),
        );

    return [
      item(JsonNodeKind.string, icons.typeString),
      item(JsonNodeKind.number, icons.typeNumber),
      item(JsonNodeKind.boolean, icons.typeBoolean),
      item(JsonNodeKind.nullValue, icons.typeNull),
      const JsonEditorMenuItem.divider(),
      item(JsonNodeKind.object, icons.typeObject),
      item(JsonNodeKind.array, icons.typeArray),
    ];
  }

  Future<void> _showCellMenu({
    required int columnIndex,
    required Offset globalPosition,
  }) async {
    final row = widget.rowNode;
    final column = widget.columns[columnIndex];
    final cell = widget.cells[columnIndex];
    final style = widget.style;
    final strings = widget.strings;
    final edit = strings.edit;
    final icons = style.icons;
    final canEdit = !widget.readOnly && widget.canEditCell(column, cell);
    final items = _cleanMenuItems([
      if (!widget.readOnly) ...[
        if (canEdit)
          JsonEditorMenuItem(
            label: cell == null ? edit.insert : edit.editValue,
            icon: icons.edit,
            onInvoke: () => widget.onBeginEdit(row, column, cell),
          ),
        if (canEdit && cell != null && cell.kind == JsonNodeKind.string)
          if (parseJsonTreeHexColor(cell.value as String) case final hex?)
            JsonEditorMenuItem(
              label: edit.pickColor,
              icon: icons.colorPicker,
              onInvoke: () => unawaited(widget.onPickCellColor(cell, hex)),
            ),
        if (canEdit && cell != null && cell.kind == JsonNodeKind.string)
          if (JsonEditorDateTime.tryParse(cell.value as String)
              case final dateTime?)
            JsonEditorMenuItem(
              label: edit.pickDateTime,
              icon: icons.dateTimePicker,
              onInvoke: () =>
                  unawaited(widget.onPickCellDateTime(cell, dateTime)),
            ),
        if (cell != null && widget.canActNode(cell, JsonEditAction.changeType))
          JsonEditorMenuItem(
            label: edit.changeType,
            icon: icons.changeType,
            children: _changeTypeItems(cell),
          ),
        if (cell != null && !cell.isCollection && !cell.isCircularReference)
          JsonEditorMenuItem(
            label: strings.showFullValue,
            icon: icons.showFullValue,
            onInvoke: () => unawaited(widget.onShowFullCellValue(cell)),
          ),
        const JsonEditorMenuItem.divider(),
        if (cell != null && widget.canActNode(cell, JsonEditAction.remove))
          JsonEditorMenuItem(
            label: edit.cut,
            icon: icons.cut,
            onInvoke: () => unawaited(widget.onCutCell(cell)),
          ),
        if (cell != null)
          JsonEditorMenuItem(
            label: cell.isCollection || cell.isCircularReference
                ? strings.copyJson
                : strings.copyValue,
            icon: icons.copyValue,
            onInvoke: () => unawaited(widget.onCopyValue(cell)),
          ),
        if (canEdit)
          JsonEditorMenuItem(
            label: edit.paste,
            icon: icons.paste,
            onInvoke: () => unawaited(widget.onPasteCell(row, column, cell)),
          ),
        if (cell != null && widget.canActNode(cell, JsonEditAction.remove))
          JsonEditorMenuItem(
            label: edit.remove,
            icon: icons.remove,
            destructive: true,
            onInvoke: () => widget.onRemoveCell(cell),
          ),
        const JsonEditorMenuItem.divider(),
        if (cell != null)
          JsonEditorMenuItem(
            label: strings.copyPath,
            icon: icons.copyPath,
            onInvoke: () => unawaited(widget.onCopyPath(cell)),
          ),
        const JsonEditorMenuItem.divider(),
        if (widget.canAct(JsonEditAction.insertBefore))
          JsonEditorMenuItem(
            label: edit.insertBefore,
            icon: icons.insertBefore,
            onInvoke: () => widget.onInsertRowBefore(row),
          ),
        if (widget.canAct(JsonEditAction.insertAfter))
          JsonEditorMenuItem(
            label: edit.insertAfter,
            icon: icons.insertAfter,
            onInvoke: () => widget.onInsertRowAfter(row),
          ),
        if (widget.canAct(JsonEditAction.duplicate))
          JsonEditorMenuItem(
            label: edit.duplicate,
            icon: icons.duplicate,
            onInvoke: () => widget.onDuplicateRow(row),
          ),
        if (widget.canAct(JsonEditAction.remove))
          JsonEditorMenuItem(
            label: edit.remove,
            icon: icons.remove,
            destructive: true,
            onInvoke: () => widget.onRemoveRow(row),
          ),
      ] else ...[
        if (cell != null)
          JsonEditorMenuItem(
            label: cell.isCollection || cell.isCircularReference
                ? strings.copyJson
                : strings.copyValue,
            icon: icons.copyValue,
            onInvoke: () => unawaited(widget.onCopyValue(cell)),
          ),
        if (cell != null && !cell.isCollection && !cell.isCircularReference)
          JsonEditorMenuItem(
            label: strings.showFullValue,
            icon: icons.showFullValue,
            onInvoke: () => unawaited(widget.onShowFullCellValue(cell)),
          ),
        if (cell != null)
          JsonEditorMenuItem(
            label: strings.copyPath,
            icon: icons.copyPath,
            onInvoke: () => unawaited(widget.onCopyPath(cell)),
          ),
        const JsonEditorMenuItem.divider(),
        JsonEditorMenuItem(
          label: strings.copyRow,
          icon: icons.copyValue,
          onInvoke: () => unawaited(widget.onCopyValue(row)),
        ),
      ],
    ]);
    if (items.isEmpty || !mounted) return;
    setState(() {
      _menuColumnIndex = columnIndex;
      _menuOpenForRow = false;
    });
    try {
      await showJsonEditorPositionedMenu(
        context,
        position: globalPosition,
        style: style,
        items: items,
      );
    } finally {
      if (mounted && _menuColumnIndex == columnIndex) {
        setState(() => _menuColumnIndex = null);
      }
    }
  }

  List<JsonEditorMenuItem> _moveItems(JsonNode row) => [
    if (!widget.readOnly)
      for (final down in [false, true])
        if (widget.canMoveRow(row, down))
          JsonEditorMenuItem(
            label: down
                ? widget.strings.edit.moveDown
                : widget.strings.edit.moveUp,
            icon: down
                ? Icons.arrow_downward_rounded
                : Icons.arrow_upward_rounded,
            onInvoke: () => widget.onMoveRow(row, down),
          ),
  ];

  Future<void> _showRowMenu({
    BuildContext? anchorContext,
    Offset? globalPosition,
    bool touchKind = false,
  }) async {
    final row = widget.rowNode;
    final style = widget.style;
    final strings = widget.strings;
    final edit = strings.edit;
    final icons = style.icons;
    // Mirroring Tree: editable rows open the shared action sheet on
    // narrow viewports and for touch taps; wide desktop taps get the
    // shared popover menu.
    final isNarrow = widget.viewportWidth < _kTableNarrowBreakpoint;
    if (!widget.readOnly && (touchKind || isNarrow)) {
      setState(() {
        _menuOpenForRow = true;
        _menuColumnIndex = null;
      });
      try {
        await _showActionSheet(row);
      } finally {
        if (mounted && _menuOpenForRow) {
          setState(() => _menuOpenForRow = false);
        }
      }
      return;
    }
    Offset? position = globalPosition;
    if (position == null && anchorContext != null && anchorContext.mounted) {
      final anchor = anchorContext.findRenderObject();
      if (anchor is RenderBox && anchor.hasSize) {
        final overlay =
            Navigator.of(context).overlay!.context.findRenderObject()!
                as RenderBox;
        final origin = anchor.localToGlobal(Offset.zero, ancestor: overlay);
        position = Offset(origin.dx, origin.dy + anchor.size.height);
      }
    }
    if (position == null) return;

    final multi = widget.rowSelected && widget.selectionCount > 1;
    final items = _cleanMenuItems(
      multi
          ? [
              if (!widget.readOnly && widget.canAct(JsonEditAction.duplicate))
                JsonEditorMenuItem(
                  label: edit.duplicateMultiple(widget.selectionCount),
                  icon: icons.duplicate,
                  onInvoke: widget.onDuplicateSelected,
                ),
              ..._moveItems(row),
              if (!widget.readOnly && widget.canAct(JsonEditAction.remove))
                JsonEditorMenuItem(
                  label: edit.removeMultiple(widget.selectionCount),
                  icon: icons.remove,
                  destructive: true,
                  onInvoke: widget.onRemoveSelected,
                ),
              const JsonEditorMenuItem.divider(),
              JsonEditorMenuItem(
                label: strings.copySelectedCount(widget.selectionCount),
                icon: icons.copySelected,
                onInvoke: () => unawaited(widget.onCopySelected()),
              ),
            ]
          : [
              if (!widget.readOnly) ...[
                if (_hasEditableCell)
                  JsonEditorMenuItem(
                    label: edit.edit,
                    icon: icons.edit,
                    onInvoke: () => widget.onEditFirstCell(row),
                  ),
                if (widget.canAct(JsonEditAction.insertBefore))
                  JsonEditorMenuItem(
                    label: edit.insertBefore,
                    icon: icons.insertBefore,
                    onInvoke: () => widget.onInsertRowBefore(row),
                  ),
                if (widget.canAct(JsonEditAction.insertAfter))
                  JsonEditorMenuItem(
                    label: edit.insertAfter,
                    icon: icons.insertAfter,
                    onInvoke: () => widget.onInsertRowAfter(row),
                  ),
                if (widget.canAct(JsonEditAction.duplicate))
                  JsonEditorMenuItem(
                    label: edit.duplicate,
                    icon: icons.duplicate,
                    onInvoke: () => widget.onDuplicateRow(row),
                  ),
                ..._moveItems(row),
                if (widget.canAct(JsonEditAction.remove))
                  JsonEditorMenuItem(
                    label: edit.remove,
                    icon: icons.remove,
                    destructive: true,
                    onInvoke: () => widget.onRemoveRow(row),
                  ),
                const JsonEditorMenuItem.divider(),
              ],
              JsonEditorMenuItem(
                label: strings.copyJson,
                icon: icons.copyValue,
                onInvoke: () => unawaited(widget.onCopyValue(row)),
              ),
              JsonEditorMenuItem(
                label: strings.copyPath,
                icon: icons.copyPath,
                onInvoke: () => unawaited(widget.onCopyPath(row)),
              ),
              if (widget.selectionEnabled) ...[
                const JsonEditorMenuItem.divider(),
                JsonEditorMenuItem(
                  label: widget.rowSelected ? strings.deselect : strings.select,
                  icon: widget.rowSelected
                      ? icons.checkboxChecked
                      : icons.checkboxUnchecked,
                  onInvoke: widget.toggleRowSelection,
                ),
              ],
            ],
    );
    if (items.isEmpty || !mounted) return;
    setState(() {
      _menuOpenForRow = true;
      _menuColumnIndex = null;
    });
    try {
      await showJsonEditorPositionedMenu(
        context,
        position: position,
        style: style,
        items: items,
      );
    } finally {
      if (mounted && _menuOpenForRow) {
        setState(() => _menuOpenForRow = false);
      }
    }
  }

  /// Touch action sheet for this row, shared with Tree
  /// ([JsonTreeActionSheet]).
  Future<void> _showActionSheet(JsonNode row) async {
    final style = widget.style;
    final strings = widget.strings;
    final canInsert = widget.canAct(JsonEditAction.insertAfter);
    final canDuplicate = widget.canAct(JsonEditAction.duplicate);
    final canRemove = widget.canAct(JsonEditAction.remove);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor:
          style.palette.background ?? Theme.of(context).colorScheme.surface,
      builder: (sheetContext) => JsonTreeActionSheet(
        title: row.path,
        subtitle: null,
        style: style,
        strings: strings,
        actions: [
          if (canInsert)
            JsonTreeActionSheetAction(
              label: strings.edit.insertAfter,
              icon: style.icons.insert,
              onSelected: () {
                if (widget.canAct(JsonEditAction.insertAfter)) {
                  widget.onInsertRowAfter(row);
                }
              },
            ),
          if (canDuplicate)
            JsonTreeActionSheetAction(
              label: strings.edit.duplicate,
              icon: style.icons.duplicate,
              onSelected: () {
                if (widget.canAct(JsonEditAction.duplicate)) {
                  widget.onDuplicateRow(row);
                }
              },
            ),
          for (final item in _moveItems(row))
            JsonTreeActionSheetAction(
              label: item.label,
              icon: item.icon!,
              onSelected: item.onInvoke!,
            ),
        ],
        clipboardActions: [
          JsonTreeActionSheetAction(
            label: strings.copyJson,
            icon: style.icons.copyValue,
            onSelected: () => unawaited(widget.onCopyValue(row)),
          ),
          JsonTreeActionSheetAction(
            label: strings.copyPath,
            icon: style.icons.copyPath,
            onSelected: () => unawaited(widget.onCopyPath(row)),
          ),
        ],
        viewerActions: const [],
        removeAction: canRemove
            ? JsonTreeActionSheetAction(
                label: strings.edit.remove,
                icon: style.icons.remove,
                onSelected: () {
                  if (widget.canAct(JsonEditAction.remove)) {
                    widget.onRemoveRow(row);
                  }
                },
              )
            : null,
      ),
    );
  }

  bool _handleSelectionTapIfApplicable() {
    if (!widget.selectionEnabled) return false;
    final keyboard = HardwareKeyboard.instance;
    final ctrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    final shift = keyboard.isShiftPressed;
    if (ctrl || shift) {
      widget.onRowSelectTap(shift: shift, replace: shift && !ctrl);
      return true;
    }
    if (widget.selectOnRowTap) {
      widget.onRowSelectTap(shift: false, replace: false);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final rowTheme = widget.rowTheme;
    final row = widget.rowNode;
    final focusRing = widget.style.palette.focusRing;
    final rowDecoration = _menuOpenForRow
        ? BoxDecoration(
            color: Color.alphaBlend(
              focusRing.withValues(alpha: 0.10),
              rowTheme.baseBg,
            ),
            border: Border.all(
              color: focusRing.withValues(alpha: 0.75),
              width: 1.5,
            ),
          )
        : widget.rowSelected
        ? (!widget.showCheckboxes
              ? BoxDecoration(
                  color: rowTheme.rowSelectedDecoration.color,
                  border: BorderDirectional(
                    start: BorderSide(color: focusRing, width: 3),
                    bottom:
                        rowTheme.rowSelectedDecoration.border?.bottom ??
                        BorderSide.none,
                  ),
                )
              : rowTheme.rowSelectedDecoration)
        : widget.isActiveRow && !_editingThisRow
        ? rowTheme.rowActiveDecoration
        : (_hovered || _focused) && !_editingThisRow
        ? rowTheme.rowHoverDecoration
        : widget.alternate
        ? rowTheme.rowAlternateDecoration
        : rowTheme.rowPlainDecoration;

    final rowMark = widget.markOf(row);
    final markStyle = JsonMarkStyle.of(context, widget.style);
    final rowMarkBar = markStyle.bar(rowMark);

    final layout = widget.layout;
    final colCount = widget.columns.length;
    Widget buildCellAt(int columnIndex) => _buildCell(
      columnIndex: columnIndex,
      column: widget.columns[columnIndex],
      cell: widget.cells[columnIndex],
      rowTheme: rowTheme,
      rowMark: rowMark,
      markStyle: markStyle,
    );

    final Widget indexContent = DecoratedBox(
      key: const ValueKey('jsonTableRowIndex'),
      decoration: rowMarkBar == null
          ? rowTheme.indexCellDecoration
          : BoxDecoration(
              color:
                  markStyle.fill(rowMark) ?? rowTheme.indexCellDecoration.color,
              border: BorderDirectional(
                start: BorderSide(
                  color: rowMarkBar,
                  width: JsonMarkStyle.barWidth,
                ),
                end: (rowTheme.indexCellDecoration.border! as BorderDirectional)
                    .end,
              ),
            ),
      child: SizedBox(
        width: widget.indexWidth,
        height: widget.rowHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.showCheckboxes)
                SizedBox(
                  width: 36,
                  height: widget.rowHeight,
                  child: Center(
                    child: Focus(
                      canRequestFocus: false,
                      onKeyEvent: (node, event) {
                        if (event is! KeyDownEvent) {
                          return KeyEventResult.ignored;
                        }
                        final key = event.logicalKey;
                        if (key == LogicalKeyboardKey.space ||
                            key == LogicalKeyboardKey.enter) {
                          widget.onRowCheckboxChanged(
                            row,
                            HardwareKeyboard.instance.isShiftPressed,
                          );
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: Checkbox(
                        key: ValueKey('jsonTableRowCheckbox-${row.id.index}'),
                        value: widget.rowSelected,
                        semanticLabel: widget.strings.selectRowLabel(
                          (row.arrayIndex ?? 0) + 1,
                        ),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (_) => widget.onRowCheckboxChanged(
                          row,
                          HardwareKeyboard.instance.isShiftPressed,
                        ),
                      ),
                    ),
                  ),
                ),
              Flexible(
                child: Text(
                  '${(row.arrayIndex ?? 0) + 1}',
                  maxLines: 1,
                  style: rowTheme.indexTextStyle,
                ),
              ),
              if (widget.showRowActions &&
                  widget.actionsEnabled &&
                  (_hovered ||
                      _focused ||
                      _menuOpenForRow ||
                      widget.rowActionsVisibility ==
                          JsonEditorRowActionsVisibility.always))
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: (rowTheme.indexTextStyle.color ?? rowTheme.muted)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(1),
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: rowTheme.indexTextStyle.color ?? rowTheme.muted,
                        semanticLabel: widget.strings.edit.moreActions,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final onDragStart = widget.actionsEnabled ? widget.onDragStart : null;
    Widget indexCell = widget.showRowActions && widget.actionsEnabled
        ? Builder(
            builder: (indexContext) => MouseRegion(
              cursor: onDragStart == null
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.grab,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => _showRowMenu(
                  anchorContext: indexContext,
                  touchKind: details.kind == PointerDeviceKind.touch,
                ),
                child: indexContent,
              ),
            ),
          )
        : indexContent;
    if (onDragStart != null) {
      indexCell = JsonRowDragHandle(
        onPointerDown: onDragStart,
        child: Stack(
          children: [
            indexCell,
            if (_hovered)
              PositionedDirectional(
                start: 1,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Icon(
                    widget.style.icons.dragHandle,
                    size: 15,
                    color: rowTheme.muted,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onHover: (event) {
          final next = _columnIndexAt(event.localPosition);
          if (next != _hoveredColumnIndex) {
            setState(() => _hoveredColumnIndex = next);
          }
        },
        onExit: (_) => setState(() {
          _hovered = false;
          _hoveredColumnIndex = null;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            if (!_handleSelectionTapIfApplicable()) {
              widget.onRowTap();
            }
          },
          onSecondaryTapDown: (details) {
            final col = _columnIndexAt(details.localPosition);
            if (col != null) {
              unawaited(
                _showCellMenu(
                  columnIndex: col,
                  globalPosition: details.globalPosition,
                ),
              );
            } else {
              unawaited(_showRowMenu(globalPosition: details.globalPosition));
            }
          },
          child: DecoratedBox(
            decoration: rowDecoration,
            child: Row(
              children: [
                indexCell,
                if (colCount <= _kTableVirtualizeColumnsThreshold)
                  for (var i = 0; i < colCount; i++) buildCellAt(i)
                else
                  SizedBox(
                    width: layout.total,
                    height: widget.rowHeight,
                    child: ValueListenableBuilder<int>(
                      valueListenable: widget.colRangeTick,
                      builder: (context, _, _) {
                        final range = widget.visibleColRange();
                        final start = range.start.clamp(0, colCount);
                        final end = range.end.clamp(start, colCount);
                        final editIdx = widget.editingColumnIndex;
                        final pinBefore =
                            editIdx != null && editIdx >= 0 && editIdx < start;
                        final pinAfter =
                            editIdx != null &&
                            editIdx >= end &&
                            editIdx < colCount;
                        return Row(
                          children: [
                            if (pinBefore) ...[
                              if (editIdx > 0)
                                SizedBox(width: layout.starts[editIdx]),
                              buildCellAt(editIdx),
                              if (start > editIdx + 1)
                                SizedBox(
                                  width: layout.span(editIdx + 1, start),
                                ),
                              for (var i = start; i < end; i++) buildCellAt(i),
                              if (end < colCount)
                                SizedBox(width: layout.span(end, colCount)),
                            ] else if (pinAfter) ...[
                              if (start > 0)
                                SizedBox(width: layout.starts[start]),
                              for (var i = start; i < end; i++) buildCellAt(i),
                              if (editIdx > end)
                                SizedBox(width: layout.span(end, editIdx)),
                              buildCellAt(editIdx),
                              if (colCount > editIdx + 1)
                                SizedBox(
                                  width: layout.span(editIdx + 1, colCount),
                                ),
                            ] else ...[
                              if (start > 0)
                                SizedBox(width: layout.starts[start]),
                              for (var i = start; i < end; i++) buildCellAt(i),
                              if (end < colCount)
                                SizedBox(width: layout.span(end, colCount)),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                if (widget.hiddenCount > 0)
                  SizedBox(
                    width: widget.hiddenWidth,
                    child: Center(
                      child: Text(
                        '+${widget.hiddenCount}',
                        style: rowTheme.hiddenCountStyle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCell({
    required int columnIndex,
    required _TableColumn column,
    required JsonNode? cell,
    required _TableRowThemeData rowTheme,
    required JsonNodeMark rowMark,
    required JsonMarkStyle markStyle,
  }) {
    final style = widget.style;
    final strings = widget.strings;
    final row = widget.rowNode;
    final isEditing = widget.editingColumnIndex == columnIndex;
    if (isEditing && widget.editor != null) {
      return SizedBox(
        key: ValueKey('jsonTableEditCell-${column.identity}'),
        width: widget.layout.widths[columnIndex],
        height: widget.rowHeight,
        child: Center(child: widget.editor!()),
      );
    }
    final isActiveMatch = widget.activeMatchColumn == column.identity;
    final isMatch =
        isActiveMatch ||
        (widget.matchedColumns?.contains(column.identity) ?? false);
    final isCellMenuTarget = _menuColumnIndex == columnIndex;
    final isCellHovered =
        !isEditing && !isCellMenuTarget && _hoveredColumnIndex == columnIndex;
    final focusRing = widget.style.palette.focusRing;
    final mark = cell == null ? rowMark : widget.markOf(cell);
    final markLabel = switch (mark) {
      (kind: final kind?, isCurrent: _, hasInside: _) =>
        ', ${strings.differenceName(kind)}',
      (kind: _, isCurrent: _, hasInside: true) when cell != null =>
        ', ${strings.hasDifferencesInside}',
      _ => '',
    };
    BoxDecoration decoration;
    if (isEditing) {
      decoration = rowTheme.editingCellDecoration;
    } else if (isCellMenuTarget) {
      decoration = BoxDecoration(
        color: Color.alphaBlend(
          focusRing.withValues(alpha: 0.12),
          rowTheme.baseBg,
        ),
        border: Border.all(
          color: focusRing.withValues(alpha: 0.75),
          width: 1.5,
        ),
      );
    } else if (isActiveMatch) {
      decoration = rowTheme.activeMatchCellDecoration;
    } else if (isMatch) {
      decoration = rowTheme.matchCellDecoration;
    } else if (isCellHovered) {
      decoration = !widget.readOnly
          ? BoxDecoration(
              color: Color.alphaBlend(
                focusRing.withValues(alpha: 0.07),
                rowTheme.baseBg,
              ),
              border: Border.all(color: focusRing.withValues(alpha: 0.25)),
            )
          : BoxDecoration(
              color: Color.alphaBlend(
                rowTheme.foreground.withValues(alpha: 0.05),
                rowTheme.baseBg,
              ),
              border: rowTheme.defaultCellDecoration.border,
            );
    } else {
      decoration = rowTheme.defaultCellDecoration;
    }
    final markFill = markStyle.fill(mark);
    if (markFill != null && !isEditing && !isActiveMatch) {
      final under = decoration.color;
      decoration = decoration.copyWith(
        color: under == null ? markFill : Color.alphaBlend(markFill, under),
      );
    }
    final canEdit = !widget.readOnly && widget.canEditCell(column, cell);
    final isNumber = cell?.kind == JsonNodeKind.number;
    final Widget cellChild;
    if (cell == null) {
      final showAddHint = canEdit && (_hovered || _focused);
      final hint = canEdit ? strings.edit.insert : strings.tableMissing;
      cellChild = Semantics(
        label: '${column.label}, $hint$markLabel',
        excludeSemantics: true,
        child: Tooltip(
          message: hint,
          child: showAddHint
              ? Icon(
                  Icons.add_circle_outline_rounded,
                  size: 16,
                  color: widget.cellTextStyle.color?.withValues(alpha: 0.65),
                )
              : Text(
                  '—',
                  style: canEdit
                      ? rowTheme.missingEditableStyle
                      : rowTheme.missingReadOnlyStyle,
                ),
        ),
      );
    } else {
      final isCollection = cell.isCollection;
      final String display;
      final TextStyle displayStyle;
      if (cell.isCircularReference) {
        display = strings.circularReference;
        displayStyle = style.circularReferenceTextStyle;
      } else if (isCollection) {
        final label = strings.childrenLabel(
          isObject: cell.isObject,
          count: cell.childCount,
        );
        display =
            '${cell.openBracket}… ${cell.childCount} $label${cell.closeBracket}';
        displayStyle = style.bracketTextStyle;
      } else {
        final value = cell.value;
        display = value == '' ? '""' : '${cell.exactValue}';
        displayStyle = switch (cell.kind) {
          JsonNodeKind.string => style.stringTextStyle,
          JsonNodeKind.number => rowTheme.numberStyle,
          JsonNodeKind.boolean => style.booleanTextStyle,
          _ => style.nullTextStyle,
        };
      }
      final custom = !cell.isCircularReference
          ? widget.valueBuilder?.call(
              context,
              JsonEditorValueDetails(
                node: cell,
                isExpanded: false,
                defaultText: display,
                style: style,
                strings: strings,
                fontSize: rowTheme.scaledBaseFont,
                rowHeight: widget.rowHeight,
              ),
            )
          : null;
      // Name the column: a screen reader reaches cells one by one.
      final semanticsLabel =
          '${column.label}, ${custom?.text ?? display}$markLabel';
      Widget text = custom == null
          ? Text(
              display,
              semanticsLabel: semanticsLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: displayStyle,
            )
          : Text.rich(
              TextSpan(
                style: displayStyle.merge(custom.style),
                children: [
                  ?custom.leading,
                  TextSpan(text: custom.text ?? display),
                  ?custom.trailing,
                ],
              ),
              semanticsLabel: semanticsLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
      if (isCollection && custom == null) {
        text = DecoratedBox(
          decoration: rowTheme.collectionDecoration,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: text,
          ),
        );
      }
      final rawFont = displayStyle.fontSize;
      final fontSize = rawFont == null || rawFont == style.metrics.fontSize
          ? rowTheme.scaledBaseFont
          : rowTheme.textScaler.scale(rawFont);
      final mayClip =
          display.contains('\n') ||
          display.length * fontSize * 0.62 >
              widget.layout.widths[columnIndex] - 20;
      cellChild = mayClip
          ? Tooltip(
              message: display,
              waitDuration: const Duration(milliseconds: 450),
              excludeFromSemantics: true,
              child: text,
            )
          : text;
    }

    Widget body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Align(
        alignment: isNumber
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: cellChild,
      ),
    );
    // Only cells that can start an edit get an ink response (and with it
    // focus, actions, hover, and tap semantics). Read-only and denied
    // cells are plain text: a screen of InkWells per scroll frame was
    // the table's largest build, layout, and semantics cost.
    if (canEdit && !isEditing) {
      body = _EditableCell(
        rowId: row.id,
        columnIdentity: column.identity,
        focusColor: widget.activeColor,
        onKey: (event) => widget.onCellKey(row, column, cell, event),
        onDoubleTap: cell?.kind == JsonNodeKind.boolean
            ? () {
                if (!_handleSelectionTapIfApplicable()) {
                  widget.onToggleBoolean(row, column, cell!);
                }
              }
            : null,
        onTap: () {
          if (!_handleSelectionTapIfApplicable()) {
            widget.onBeginEdit(row, column, cell);
          }
        },
        child: body,
      );
    }
    if (cell != null && mark.hasInside) {
      body = Stack(
        fit: StackFit.expand,
        children: [
          body,
          PositionedDirectional(
            start: 0,
            top: 0,
            bottom: 0,
            width: JsonMarkStyle.barWidth,
            child: ColoredBox(color: markStyle.bar(mark)!),
          ),
        ],
      );
    }
    return SizedBox(
      width: widget.layout.widths[columnIndex],
      height: widget.rowHeight,
      child: DecoratedBox(decoration: decoration, child: body),
    );
  }
}

/// A focusable, tappable table cell that starts an edit.
///
/// A lighter stand-in for `InkWell` (no ink controller or actions scope),
/// since every editable cell on screen builds one per scroll frame. Keeps
/// keyboard access (focus, Enter or Space to edit, a visible focus outline),
/// the click cursor, and button semantics.
class _EditableCell extends StatefulWidget {
  const _EditableCell({
    required this.rowId,
    required this.columnIdentity,
    required this.onKey,
    required this.onTap,
    required this.onDoubleTap,
    required this.focusColor,
    required this.child,
  });

  final JsonNodeId rowId;
  final String columnIdentity;

  /// Handles the keys other than Enter and Space.
  final KeyEventResult Function(KeyEvent event) onKey;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;
  final Color focusColor;
  final Widget child;

  @override
  State<_EditableCell> createState() => _EditableCellState();
}

class _EditableCellState extends State<_EditableCell> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'jsonTableCell');
  bool _focused = false;
  bool _focusVisible = false;

  void focus() => _focusNode.requestFocus();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      includeSemantics: false,
      onFocusChange: (focused) {
        final visible =
            focused &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional;
        if (focused != _focused || visible != _focusVisible) {
          setState(() {
            _focused = focused;
            _focusVisible = visible;
          });
        }
      },
      onKeyEvent: (node, event) {
        final key = event.logicalKey;
        if (event is KeyDownEvent &&
            (key == LogicalKeyboardKey.enter ||
                key == LogicalKeyboardKey.numpadEnter ||
                key == LogicalKeyboardKey.space)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return widget.onKey(event);
      },
      // One semantics node per cell: Focus's own node is folded in here.
      child: Semantics(
        button: true,
        focusable: true,
        focused: _focused,
        onFocus: defaultTargetPlatform == TargetPlatform.iOS
            ? null
            : _focusNode.requestFocus,
        onTap: widget.onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: widget.onTap,
            onDoubleTap: widget.onDoubleTap,
            child: _focusVisible
                ? DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: Border.all(color: widget.focusColor, width: 2),
                    ),
                    child: widget.child,
                  )
                : widget.child,
          ),
        ),
      ),
    );
  }
}

/// A header cell whose end edge resizes the column.
class _ResizableHeader extends StatefulWidget {
  const _ResizableHeader({
    super.key,
    required this.width,
    required this.color,
    required this.onResize,
    required this.onFit,
    required this.child,
  });

  final double width;
  final Color color;
  final ValueChanged<double> onResize;
  final VoidCallback onFit;
  final Widget child;

  @override
  State<_ResizableHeader> createState() => _ResizableHeaderState();
}

class _ResizableHeaderState extends State<_ResizableHeader> {
  bool _hovered = false;

  /// Width the pointer asks for, which can be beyond the limits.
  double? _dragged;

  void _resizeBy(double delta) => widget.onResize(widget.width + delta);

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () =>
            _resizeBy(rtl ? -16 : 16),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () =>
            _resizeBy(rtl ? 16 : -16),
      },
      child: Stack(
        children: [
          widget.child,
          PositionedDirectional(
            end: 0,
            top: 0,
            bottom: 0,
            width: touch ? 24 : 9,
            child: ExcludeSemantics(
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onDoubleTap: widget.onFit,
                  onHorizontalDragStart: (_) =>
                      setState(() => _dragged = widget.width),
                  onHorizontalDragUpdate: (details) {
                    final delta = details.delta.dx;
                    _dragged = _dragged! + (rtl ? -delta : delta);
                    widget.onResize(_dragged!);
                  },
                  onHorizontalDragEnd: (_) => setState(() => _dragged = null),
                  onHorizontalDragCancel: () => setState(() => _dragged = null),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: SizedBox(
                      width: 2,
                      height: double.infinity,
                      child: _hovered || _dragged != null
                          ? ColoredBox(color: widget.color)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
