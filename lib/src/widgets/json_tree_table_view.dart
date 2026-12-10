import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_document.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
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

/// Table mode presentation of an array-of-objects document (or subtree).
///
/// Columns are the union of leaf property paths across rows in first-seen
/// order (capped at [maxColumns]). With [flattenNested] (the default),
/// nested objects and arrays expand into dotted/indexed columns
/// (`address.city`, `tags[0]`) built from each object's property keys;
/// without it, only direct keys become columns and collection cells show
/// a summary. Tapping a header sorts the display (view-only — the
/// document order is untouched). Primitive cells edit inline through the
/// controller (one undo step per commit); missing cells insert on edit,
/// creating any missing intermediate objects along their path.
///
/// Every row carries the same hover/focus action bar as a tree row
/// ([JsonTreeRowActions]): copy value/path when read-only, or
/// edit/insert/more when editable. The bar is an overlay pinned to the
/// visible edge, and all header/row extents are fixed, so nothing in the
/// grid shifts size when actions appear, a sort toggles, or a cell is
/// edited.
class JsonTreeTableView extends StatefulWidget {
  /// Creates a table view bound to [controller].
  const JsonTreeTableView({
    super.key,
    required this.controller,
    this.style,
    this.strings,
    this.readOnly = false,
    this.nodeId,
    this.columnWidth = 160,
    this.maxColumns = 24,
    this.flattenNested = true,
    this.showRowActions = true,
    this.rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus,
    this.onCopyValue,
    this.onCopyPath,
  });

  /// The controller whose document is tabulated.
  final JsonTreeController controller;

  /// Visual style override; resolved from the theme when omitted.
  final JsonTreeStyle? style;

  /// Localized labels override.
  final JsonTreeStrings? strings;

  /// Whether cells and row actions are editable.
  final bool readOnly;

  /// Array-of-objects node to tabulate; the document root when omitted.
  final JsonNodeId? nodeId;

  /// Fixed width of each data column in logical pixels.
  final double columnWidth;

  /// Maximum number of data columns shown (extra leaf paths collapse into
  /// a final `+N` indicator column).
  final int maxColumns;

  /// Whether nested objects/arrays flatten into leaf-path columns.
  ///
  /// When `false`, columns are the rows' direct keys only and collection
  /// cells show a read-only summary.
  final bool flattenNested;

  /// Whether each row shows the tree-style overlay action bar.
  final bool showRowActions;

  /// When the row action bar is shown.
  final JsonTreeRowActionsVisibility rowActionsVisibility;

  /// Copies a row node's value/subtree; the table copies to the system
  /// clipboard itself when omitted.
  final ValueChanged<JsonNode>? onCopyValue;

  /// Copies a row node's path; the table copies to the system clipboard
  /// itself when omitted.
  final ValueChanged<JsonNode>? onCopyPath;

  @override
  State<JsonTreeTableView> createState() => _JsonTreeTableViewState();
}

/// One flattened leaf column: a property path from a row object.
class _TableColumn {
  const _TableColumn(this.segments, this.label, this.identity);

  /// String keys and int array indices from the row object to the leaf.
  final List<Object> segments;

  /// Display label such as `address.city` or `tags[0]`.
  final String label;

  /// Collision-proof identity derived from [segments].
  final String identity;
}

class _JsonTreeTableViewState extends State<JsonTreeTableView> {
  final ScrollController _horizontal = ScrollController();
  final TextEditingController _cellText = TextEditingController();
  final FocusNode _cellFocus = FocusNode();

  String? _sortIdentity;
  bool _sortAscending = true;

  /// Node id of the cell being edited; for inserts, the row object id with
  /// [_editingInsertSegments] set instead.
  JsonNodeId? _editingNodeId;
  JsonNodeId? _editingRowId;
  List<Object>? _editingInsertSegments;
  String? _cellError;

  @override
  void dispose() {
    _horizontal.dispose();
    _cellText.dispose();
    _cellFocus.dispose();
    super.dispose();
  }

  JsonTreeStrings _resolveStrings(BuildContext context) =>
      widget.strings ??
      Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
      JsonTreeStrings.defaults;

  JsonNode? get _targetNode {
    final document = widget.controller.document;
    final node = widget.nodeId == null
        ? document.root
        : document.nodeById(widget.nodeId!);
    if (node == null || !node.isArray) return null;
    for (final child in document.childrenOf(node)) {
      if (!child.isObject) return null;
    }
    return node;
  }

  void _cycleSort(String identity) {
    setState(() {
      if (_sortIdentity != identity) {
        _sortIdentity = identity;
        _sortAscending = true;
      } else if (_sortAscending) {
        _sortAscending = false;
      } else {
        _sortIdentity = null;
      }
    });
  }

  void _beginEdit(JsonNode row, _TableColumn column, JsonNode? cell) {
    if (widget.readOnly) return;
    setState(() {
      _editingNodeId = cell?.id;
      _editingRowId = cell == null ? row.id : null;
      _editingInsertSegments = cell == null ? column.segments : null;
      _cellError = null;
      _cellText.text = cell == null ? '' : _cellDisplayText(cell);
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _cellFocus.requestFocus(),
    );
  }

  void _beginEditFirstCell(JsonNode row, List<_TableColumn> columns) {
    final document = widget.controller.document;
    for (final column in columns) {
      final cell = _resolveSegments(document, row, column.segments);
      if (cell != null && !cell.isCollection && !cell.isCircularReference) {
        _beginEdit(row, column, cell);
        return;
      }
    }
  }

  void _cancelEdit() {
    setState(() {
      _editingNodeId = null;
      _editingRowId = null;
      _editingInsertSegments = null;
      _cellError = null;
    });
  }

  void _commitEdit() {
    final text = _cellText.text;
    final controller = widget.controller;
    final document = controller.document;
    if (_editingInsertSegments != null) {
      final rowId = _editingRowId;
      final segments = _editingInsertSegments!;
      if (rowId == null) return;
      final row = document.nodeById(rowId);
      if (row == null) {
        _cancelEdit();
        return;
      }
      // Resolve the deepest existing ancestor along the column path, then
      // insert the remaining path (with any missing intermediate objects)
      // as one nested value in a single undo step.
      var ancestor = row;
      var consumed = 0;
      while (consumed < segments.length) {
        final next = _childAtSegment(document, ancestor, segments[consumed]);
        if (next == null) break;
        ancestor = next;
        consumed++;
      }
      if (consumed == segments.length) {
        controller.setValue(ancestor.id, _parseCellText(text));
        _cancelEdit();
        return;
      }
      if (!ancestor.isCollection) {
        setState(
          () => _cellError = _resolveStrings(context).edit.errorInvalidParent,
        );
        return;
      }
      final remaining = segments.sublist(consumed);
      final value = _nestedValue(remaining.sublist(1), _parseCellText(text));
      final first = remaining.first;
      final result = first is String
          ? controller.insert(ancestor.id, value, key: first)
          : controller.insert(ancestor.id, value, index: first as int);
      if (!result.applied) {
        setState(() => _cellError = result.validation.message);
        return;
      }
      _cancelEdit();
      return;
    }
    final nodeId = _editingNodeId;
    final node = nodeId == null ? null : document.nodeById(nodeId);
    if (node == null) {
      _cancelEdit();
      return;
    }
    final parsed = _parseCellText(text, forKind: node.kind);
    if (parsed == _invalidCell) {
      setState(() => _cellError = 'Enter a valid number.');
      return;
    }
    controller.setValue(node.id, parsed);
    _cancelEdit();
  }

  static const Object _invalidCell = Object();

  Object? _parseCellText(String text, {JsonNodeKind? forKind}) {
    return switch (forKind) {
      JsonNodeKind.number => num.tryParse(text.trim()) ?? _invalidCell,
      JsonNodeKind.boolean =>
        text.trim() == 'true'
            ? true
            : (text.trim() == 'false' ? false : _invalidCell),
      JsonNodeKind.nullValue =>
        text.trim().isEmpty || text.trim() == 'null' ? null : _invalidCell,
      _ => _inferCellText(text),
    };
  }

  Object? _inferCellText(String text) {
    final trimmed = text.trim();
    if (trimmed == 'true') return true;
    if (trimmed == 'false') return false;
    if (trimmed == 'null') return null;
    return num.tryParse(trimmed) ?? text;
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

  void _insertRowAfter(JsonNode row) {
    if (widget.readOnly) return;
    final target = _targetNode;
    if (target == null) return;
    final index = (row.arrayIndex ?? target.childCount - 1) + 1;
    widget.controller.insert(target.id, <String, Object?>{}, index: index);
  }

  Future<void> _copyValue(JsonNode node) async {
    final external = widget.onCopyValue;
    if (external != null) {
      external(node);
      return;
    }
    final document = widget.controller.document;
    final text = node.isCollection || node.isCircularReference
        ? document.encodeNode(node)
        : '${node.value}';
    await _writeClipboard(text);
  }

  Future<void> _copyPath(JsonNode node) async {
    final external = widget.onCopyPath;
    if (external != null) {
      external(node);
      return;
    }
    await _writeClipboard(widget.controller.document.formatPath(node));
  }

  Future<void> _writeClipboard(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      return;
    }
    if (!mounted) return;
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
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonTreeTheme.resolve(context, style: widget.style);
    final strings = _resolveStrings(context);
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final muted = foreground.withValues(alpha: 0.6);

    return ListenableBuilder(
      listenable: widget.controller.documentListenable,
      builder: (context, _) {
        final document = widget.controller.document;
        final target = _targetNode;
        if (target == null) {
          return Center(
            child: Text(
              strings.tableUnavailable,
              key: const ValueKey('jsonTreeTableUnavailable'),
              style: TextStyle(color: muted),
            ),
          );
        }
        final rows = document.childrenOf(target).toList();
        final allColumns = _collectColumns(document, rows);
        final columns = allColumns.length > widget.maxColumns
            ? allColumns.sublist(0, widget.maxColumns)
            : allColumns;
        final hiddenCount = allColumns.length - columns.length;
        final columnByIdentity = <String, _TableColumn>{
          for (final column in allColumns) column.identity: column,
        };
        final displayedRows = _sortedRows(document, rows, columnByIdentity);

        final cellTextStyle = TextStyle(
          fontFamily: style.metrics.fontFamily,
          fontFamilyFallback: style.metrics.fontFamilyFallback,
          fontSize: style.metrics.fontSize,
          color: foreground,
        );
        final headerStyle = cellTextStyle.copyWith(
          fontWeight: FontWeight.w600,
          color: muted,
        );
        final borderColor = foreground.withValues(alpha: 0.14);

        Widget headerCell(
          String label, {
          double width = -1,
          VoidCallback? onTap,
          bool sorted = false,
          bool ascending = true,
        }) {
          final cellWidth = width >= 0 ? width : widget.columnWidth;
          return Container(
            width: cellWidth,
            height: _kTableRowHeight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: borderColor),
                bottom: BorderSide(color: borderColor),
              ),
            ),
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: onTap,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: headerStyle,
                    ),
                  ),
                  // The slot is always reserved so toggling the sort
                  // arrow never shifts the header text.
                  SizedBox(
                    width: _kTableSortSlotWidth,
                    child: sorted
                        ? Icon(
                            ascending
                                ? Icons.arrow_upward_rounded
                                : Icons.arrow_downward_rounded,
                            size: 14,
                            color: muted,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final viewportWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : MediaQuery.sizeOf(context).width;
            final columnCount = columns.length + (hiddenCount > 0 ? 1 : 0);
            final totalWidth =
                _kTableIndexWidth + widget.columnWidth * columnCount;
            // One horizontal scroll position for the whole grid: per-row
            // scroll views sharing a controller churn attach/detach on
            // every recycled row and sync-jump each other (jank).
            return SingleChildScrollView(
              controller: _horizontal,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: totalWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        headerCell(
                          strings.tableRowIndexHeader,
                          width: _kTableIndexWidth,
                        ),
                        for (final column in columns)
                          Tooltip(
                            message: column.label,
                            child: headerCell(
                              column.label,
                              sorted: _sortIdentity == column.identity,
                              ascending: _sortAscending,
                              onTap: () => _cycleSort(column.identity),
                            ),
                          ),
                        if (hiddenCount > 0) headerCell('+$hiddenCount'),
                      ],
                    ),
                    Expanded(
                      child: ListView.builder(
                        // Fixed extent: without it, jump-scrolls walk
                        // every row to correct the landing index.
                        itemExtent: _kTableRowHeight,
                        itemCount: displayedRows.length,
                        itemBuilder: (context, index) {
                          final row = displayedRows[index];
                          final cells = _cellsForRow(document, row);
                          return _JsonTreeTableRow(
                            key: ValueKey('jsonTreeTableRow-${row.id.index}'),
                            rowNode: row,
                            columns: columns,
                            cells: cells,
                            hiddenCount: hiddenCount,
                            style: style,
                            strings: strings,
                            readOnly: widget.readOnly,
                            columnWidth: widget.columnWidth,
                            cellTextStyle: cellTextStyle,
                            borderColor: borderColor,
                            editingNodeId: _editingNodeId,
                            editingInsertRowId: _editingRowId,
                            editingInsertIdentity:
                                _editingInsertSegments == null
                                ? null
                                : _identityForSegments(_editingInsertSegments!),
                            cellText: _cellText,
                            cellFocus: _cellFocus,
                            cellError: _cellError,
                            showRowActions: widget.showRowActions,
                            rowActionsVisibility: widget.rowActionsVisibility,
                            horizontalController: _horizontal,
                            viewportWidth: viewportWidth,
                            totalWidth: totalWidth,
                            onBeginEdit: _beginEdit,
                            onCancelEdit: _cancelEdit,
                            onCommitEdit: _commitEdit,
                            onEditFirstCell: (row) =>
                                _beginEditFirstCell(row, columns),
                            onInsertRowAfter: _insertRowAfter,
                            onDuplicateRow: (row) =>
                                widget.controller.duplicate(row.id),
                            onRemoveRow: (row) =>
                                widget.controller.remove(row.id),
                            onCopyValue: _copyValue,
                            onCopyPath: _copyPath,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<_TableColumn> _collectColumns(
    JsonDocument document,
    List<JsonNode> rows,
  ) {
    final ordered = <_TableColumn>[];
    final seen = <String>{};
    for (final row in rows) {
      _walkLeaves(document, row, widget.flattenNested, (node, segments) {
        if (segments.isEmpty) return;
        final identity = _identityForSegments(segments);
        if (seen.add(identity)) {
          ordered.add(
            _TableColumn(
              List<Object>.of(segments),
              _labelFor(segments),
              identity,
            ),
          );
        }
      });
    }
    return ordered;
  }

  Map<String, JsonNode> _cellsForRow(JsonDocument document, JsonNode row) {
    final cells = <String, JsonNode>{};
    _walkLeaves(document, row, widget.flattenNested, (node, segments) {
      if (segments.isEmpty) return;
      cells[_identityForSegments(segments)] = node;
    });
    return cells;
  }

  List<JsonNode> _sortedRows(
    JsonDocument document,
    List<JsonNode> rows,
    Map<String, _TableColumn> columnByIdentity,
  ) {
    final identity = _sortIdentity;
    final column = identity == null ? null : columnByIdentity[identity];
    if (column == null) return rows;
    final sorted = [...rows];
    int cellCompare(JsonNode a, JsonNode b) {
      final aCell = _resolveSegments(document, a, column.segments);
      final bCell = _resolveSegments(document, b, column.segments);
      final aValue = aCell == null ? null : document.subtreeJsonValue(aCell);
      final bValue = bCell == null ? null : document.subtreeJsonValue(bCell);
      final result = _compareJsonValues(aValue, bValue);
      return _sortAscending ? result : -result;
    }

    sorted.sort(cellCompare);
    return sorted;
  }

  /// Visits every leaf under [root] with its path segments from [root].
  ///
  /// With flattening, collections recurse (bounded by
  /// [_kTableMaxFlattenDepth]); empty collections and circular references
  /// are leaves. Without, only [root]'s direct children are leaves.
  static void _walkLeaves(
    JsonDocument document,
    JsonNode root,
    bool flatten,
    void Function(JsonNode node, List<Object> segments) visit,
  ) {
    void walk(JsonNode node, List<Object> prefix) {
      final expandable =
          node.isCollection &&
          !node.isCircularReference &&
          node.childCount > 0 &&
          prefix.length < _kTableMaxFlattenDepth &&
          (flatten || prefix.isEmpty);
      if (!expandable) {
        visit(node, prefix);
        return;
      }
      for (final child in document.childrenOf(node)) {
        final segment = child.key ?? child.arrayIndex;
        if (segment == null) continue;
        walk(child, [...prefix, segment]);
      }
    }

    walk(root, const []);
  }

  static String _identityForSegments(List<Object> segments) =>
      segments.map((s) => s is int ? '#$s' : 'k$s').join('\u0001');

  static String _labelFor(List<Object> segments) {
    final buffer = StringBuffer();
    for (final segment in segments) {
      if (segment is int) {
        buffer.write('[$segment]');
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
    for (final child in document.childrenOf(parent)) {
      if (segment is String
          ? child.key == segment
          : child.arrayIndex == segment) {
        return child;
      }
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

/// One table row with its own hover state and tree-style action overlay.
///
/// Hovering only rebuilds this row; the action bar overlays the cells
/// (pinned to the visible edge when the grid is wider than the viewport)
/// so appearing/disappearing never shifts cell layout.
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
    required this.columnWidth,
    required this.cellTextStyle,
    required this.borderColor,
    required this.editingNodeId,
    required this.editingInsertRowId,
    required this.editingInsertIdentity,
    required this.cellText,
    required this.cellFocus,
    required this.cellError,
    required this.showRowActions,
    required this.rowActionsVisibility,
    required this.horizontalController,
    required this.viewportWidth,
    required this.totalWidth,
    required this.onBeginEdit,
    required this.onCancelEdit,
    required this.onCommitEdit,
    required this.onEditFirstCell,
    required this.onInsertRowAfter,
    required this.onDuplicateRow,
    required this.onRemoveRow,
    required this.onCopyValue,
    required this.onCopyPath,
  });

  final JsonNode rowNode;
  final List<_TableColumn> columns;
  final Map<String, JsonNode> cells;
  final int hiddenCount;
  final JsonTreeStyle style;
  final JsonTreeStrings strings;
  final bool readOnly;
  final double columnWidth;
  final TextStyle cellTextStyle;
  final Color borderColor;
  final JsonNodeId? editingNodeId;
  final JsonNodeId? editingInsertRowId;
  final String? editingInsertIdentity;
  final TextEditingController cellText;
  final FocusNode cellFocus;
  final String? cellError;
  final bool showRowActions;
  final JsonTreeRowActionsVisibility rowActionsVisibility;
  final ScrollController horizontalController;
  final double viewportWidth;
  final double totalWidth;
  final void Function(JsonNode row, _TableColumn column, JsonNode? cell)
  onBeginEdit;
  final VoidCallback onCancelEdit;
  final VoidCallback onCommitEdit;
  final ValueChanged<JsonNode> onEditFirstCell;
  final ValueChanged<JsonNode> onInsertRowAfter;
  final ValueChanged<JsonNode> onDuplicateRow;
  final ValueChanged<JsonNode> onRemoveRow;
  final Future<void> Function(JsonNode node) onCopyValue;
  final Future<void> Function(JsonNode node) onCopyPath;

  @override
  State<_JsonTreeTableRow> createState() => _JsonTreeTableRowState();
}

class _JsonTreeTableRowState extends State<_JsonTreeTableRow> {
  bool _hovered = false;
  String? _copiedKind;
  Timer? _copyTimer;

  static const _feedbackDuration = Duration(milliseconds: 1500);

  bool get _editingThisRow {
    final editId = widget.editingNodeId;
    if (editId != null) {
      return widget.cells.values.any((cell) => cell.id == editId);
    }
    return widget.editingInsertRowId == widget.rowNode.id;
  }

  bool get _hasEditableCell => widget.columns.any((column) {
    final cell = widget.cells[column.identity];
    return cell != null && !cell.isCollection && !cell.isCircularReference;
  });

  bool get _showActions =>
      widget.showRowActions &&
      !_editingThisRow &&
      (widget.rowActionsVisibility == JsonTreeRowActionsVisibility.always ||
          _hovered);

  @override
  void didUpdateWidget(covariant _JsonTreeTableRow old) {
    super.didUpdateWidget(old);
    if (old.rowNode.id != widget.rowNode.id) {
      _copyTimer?.cancel();
      _copiedKind = null;
      _hovered = false;
    }
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  void _flash(String kind) {
    _copyTimer?.cancel();
    if (!mounted) return;
    setState(() => _copiedKind = kind);
    _copyTimer = Timer(_feedbackDuration, () {
      if (mounted) setState(() => _copiedKind = null);
    });
  }

  void _copyValue() {
    unawaited(widget.onCopyValue(widget.rowNode));
    _flash('value');
  }

  void _copyPath() {
    unawaited(widget.onCopyPath(widget.rowNode));
    _flash('path');
  }

  /// Global position just below the row actions at the trailing edge.
  Offset? _actionsMenuPosition() {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    return Offset(
      Directionality.of(context) == TextDirection.rtl
          ? rect.left + 8
          : rect.right - 8,
      rect.bottom,
    );
  }

  Future<void> _showMoreMenu() async {
    final row = widget.rowNode;
    final style = widget.style;
    final strings = widget.strings;
    final errorColor =
        style.palette.error ?? Theme.of(context).colorScheme.error;
    final position = _actionsMenuPosition();
    if (position == null) return;
    final rect = Rect.fromLTWH(position.dx, position.dy, 1, 1);
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        rect,
        Offset.zero & MediaQuery.sizeOf(context),
      ),
      items: [
        PopupMenuItem<String>(
          value: 'copyJson',
          child: ListTile(
            leading: Icon(style.icons.copyValue),
            title: Text(strings.copyJson),
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'copyPath',
          child: ListTile(
            leading: Icon(style.icons.copyPath),
            title: Text(strings.copyPath),
            dense: true,
          ),
        ),
        if (!widget.readOnly) const PopupMenuDivider(),
        if (!widget.readOnly)
          PopupMenuItem<String>(
            value: 'duplicate',
            child: ListTile(
              leading: Icon(style.icons.duplicate),
              title: Text(strings.edit.duplicate),
              dense: true,
            ),
          ),
        if (!widget.readOnly)
          PopupMenuItem<String>(
            value: 'remove',
            child: ListTile(
              leading: Icon(style.icons.remove, color: errorColor),
              title: Text(
                strings.edit.remove,
                style: TextStyle(color: errorColor),
              ),
              dense: true,
            ),
          ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'copyJson':
        _copyValue();
      case 'copyPath':
        _copyPath();
      case 'duplicate':
        widget.onDuplicateRow(row);
      case 'remove':
        widget.onRemoveRow(row);
    }
  }

  Widget _buildActions(ColorScheme scheme) {
    final style = widget.style;
    final paletteBg = style.palette.background;
    final baseBg = paletteBg != null && paletteBg.a > 0
        ? paletteBg
        : scheme.surface;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final hoverColor =
        style.palette.hoverFill ?? foreground.withValues(alpha: 0.05);
    final effectiveBg = _hovered
        ? Color.alphaBlend(hoverColor, baseBg)
        : baseBg;
    final editable = !widget.readOnly;
    final isNarrow = widget.viewportWidth < _kTableNarrowBreakpoint;
    final actions = SelectionContainer.disabled(
      child: JsonTreeRowActions(
        node: widget.rowNode,
        style: style,
        strings: widget.strings,
        backgroundColor: effectiveBg,
        height: _kTableRowHeight,
        onCopyValue: _copyValue,
        onCopyPath: _copyPath,
        copiedKind: _copiedKind,
        isEditable: editable && _hasEditableCell,
        isNarrow: isNarrow,
        onEdit: editable && _hasEditableCell
            ? () => widget.onEditFirstCell(widget.rowNode)
            : null,
        onInsert: editable
            ? () => widget.onInsertRowAfter(widget.rowNode)
            : null,
        onMore: editable ? _showMoreMenu : null,
      ),
    );
    // Pin the bar to the visible edge when the grid is wider than the
    // viewport, mirroring tree rows under horizontal scrolling.
    if (widget.totalWidth > widget.viewportWidth) {
      final horizontal = widget.horizontalController;
      final maxOffset = math.max(0.0, widget.totalWidth - widget.viewportWidth);
      return Positioned.fill(
        child: ListenableBuilder(
          listenable: horizontal,
          builder: (context, child) {
            final offset =
                horizontal.hasClients && horizontal.positions.length == 1
                ? horizontal.offset
                : 0.0;
            final endInset = (maxOffset - offset).clamp(0.0, maxOffset);
            return Stack(
              children: [
                PositionedDirectional(
                  end: endInset,
                  top: 0,
                  bottom: 0,
                  child: child!,
                ),
              ],
            );
          },
          child: actions,
        ),
      );
    }
    return PositionedDirectional(end: 0, top: 0, bottom: 0, child: actions);
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final scheme = Theme.of(context).colorScheme;
    final row = widget.rowNode;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final muted = foreground.withValues(alpha: 0.6);
    final hoverColor =
        style.palette.hoverFill ?? foreground.withValues(alpha: 0.05);
    final baseBg =
        (style.palette.background != null && style.palette.background!.a > 0)
        ? style.palette.background!
        : scheme.surface;
    final rowBackground = _hovered && !_editingThisRow
        ? Color.alphaBlend(hoverColor, baseBg)
        : Colors.transparent;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ColoredBox(
        color: rowBackground,
        child: Stack(
          children: [
            Row(
              children: [
                Container(
                  key: const ValueKey('jsonTreeTableRowIndex'),
                  width: _kTableIndexWidth,
                  height: _kTableRowHeight,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(color: widget.borderColor),
                    ),
                  ),
                  child: Text(
                    '${(row.arrayIndex ?? 0) + 1}',
                    maxLines: 1,
                    style: widget.cellTextStyle.copyWith(color: muted),
                  ),
                ),
                for (final column in widget.columns)
                  _buildCell(
                    column: column,
                    cell: widget.cells[column.identity],
                  ),
                if (widget.hiddenCount > 0)
                  Container(
                    width: widget.columnWidth,
                    height: _kTableRowHeight,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(color: widget.borderColor),
                      ),
                    ),
                    child: Text(
                      '+${widget.hiddenCount}',
                      maxLines: 1,
                      style: TextStyle(color: muted),
                    ),
                  ),
              ],
            ),
            if (_showActions) _buildActions(scheme),
          ],
        ),
      ),
    );
  }

  Widget _buildCell({required _TableColumn column, required JsonNode? cell}) {
    final style = widget.style;
    final strings = widget.strings;
    final row = widget.rowNode;
    final isEditing = cell != null
        ? widget.editingNodeId == cell.id
        : widget.editingInsertRowId == row.id &&
              widget.editingInsertIdentity == column.identity;
    final decoration = BoxDecoration(
      border: Border(right: BorderSide(color: widget.borderColor)),
    );
    if (isEditing) {
      // The editor fits the fixed row extent: errors surface as a red
      // border (+ tooltip) instead of an extra line of text.
      final field = Focus(
        onKeyEvent: (node, event) {
          if (event.logicalKey == LogicalKeyboardKey.escape &&
              event is KeyDownEvent) {
            widget.onCancelEdit();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: TextField(
          key: const ValueKey('jsonTreeTableCellField'),
          controller: widget.cellText,
          focusNode: widget.cellFocus,
          autofocus: true,
          style: widget.cellTextStyle,
          decoration: InputDecoration(
            isDense: true,
            border: OutlineInputBorder(
              borderSide: BorderSide(
                color: widget.cellError != null
                    ? (style.palette.error ?? const Color(0xFFB00020))
                    : widget.borderColor,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4,
            ),
          ),
          onSubmitted: (_) => widget.onCommitEdit(),
        ),
      );
      return Container(
        width: widget.columnWidth,
        height: _kTableRowHeight,
        decoration: decoration,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: widget.cellError == null
            ? field
            : Tooltip(message: widget.cellError!, child: field),
      );
    }
    if (cell == null) {
      return Container(
        width: widget.columnWidth,
        height: _kTableRowHeight,
        decoration: decoration,
        child: InkWell(
          onTap: widget.readOnly
              ? null
              : () => widget.onBeginEdit(row, column, null),
          child: const SizedBox(height: _kTableRowHeight),
        ),
      );
    }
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
      display = '${cell.openBracket}… ${cell.childCount} $label';
      displayStyle = style.bracketTextStyle;
    } else {
      final value = cell.value;
      display = value is String ? value : '$value';
      displayStyle = switch (cell.kind) {
        JsonNodeKind.string => style.stringTextStyle,
        JsonNodeKind.number => style.numberTextStyle,
        JsonNodeKind.boolean => style.booleanTextStyle,
        _ => style.nullTextStyle,
      };
    }
    return Container(
      width: widget.columnWidth,
      height: _kTableRowHeight,
      decoration: decoration,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: widget.readOnly || isCollection
            ? null
            : () => widget.onBeginEdit(row, column, cell),
        child: Text(
          display,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: displayStyle,
        ),
      ),
    );
  }
}

/// Canonical JSON ordering for table sort compares (mirrors sort edits).
int _compareJsonValues(Object? a, Object? b) {
  int rank(Object? v) => switch (v) {
    null => 0,
    bool() => 1,
    num() => 2,
    String() => 3,
    List() => 4,
    Map() => 5,
    _ => 6,
  };
  final ra = rank(a);
  final rb = rank(b);
  if (ra != rb) return ra.compareTo(rb);
  return switch ((a, b)) {
    (bool x, bool y) => x == y ? 0 : (x ? 1 : -1),
    (num x, num y) => x.compareTo(y),
    (String x, String y) => x.compareTo(y),
    (List x, List y) => _compareLists(x, y),
    (Map x, Map y) => _compareMaps(x, y),
    _ => 0,
  };
}

int _compareLists(List<dynamic> a, List<dynamic> b) {
  final shared = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < shared; i++) {
    final result = _compareJsonValues(a[i], b[i]);
    if (result != 0) return result;
  }
  return a.length.compareTo(b.length);
}

int _compareMaps(Map<dynamic, dynamic> a, Map<dynamic, dynamic> b) {
  final aKeys = a.keys.map((k) => '$k').toList()..sort();
  final bKeys = b.keys.map((k) => '$k').toList()..sort();
  final shared = aKeys.length < bKeys.length ? aKeys.length : bKeys.length;
  for (var i = 0; i < shared; i++) {
    final byKey = aKeys[i].compareTo(bKeys[i]);
    if (byKey != 0) return byKey;
    final result = _compareJsonValues(a[aKeys[i]], b[bKeys[i]]);
    if (result != 0) return result;
  }
  return aKeys.length.compareTo(bKeys.length);
}
