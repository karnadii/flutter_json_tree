import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_document.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_theme.dart';
import 'json_tree_mode_viewport.dart';
import 'json_tree_slot_builders.dart';
import 'json_tree_value_typing.dart';
import 'json_tree_value_display.dart';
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
/// edit/insert/more when editable. The bar has a dedicated trailing space
/// and all header/row extents are fixed, so nothing in the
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
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.nodeId,
    this.canEdit,
    this.valueTyping = JsonTreeValueTyping.preserve,
    this.onEditRejected,
    this.valueBuilder,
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

  /// Whether both axes can display scrollbars.
  final bool showScrollbar;

  /// Optional visibility override for the scrollbar thumbs.
  final bool? scrollbarThumbVisibility;

  /// Optional host permissions for editing cells and rows.
  final JsonTreeCanEdit? canEdit;

  /// How to interpret primitive input. New properties always infer a type.
  final JsonTreeValueTyping valueTyping;

  /// Called when the controller rejects a cell or row edit.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// Custom value presentation shared with tree mode.
  final JsonTreeValueBuilder? valueBuilder;

  /// Array to tabulate. An object root offers its arrays of objects by path
  /// when no explicit target is supplied.
  final JsonNodeId? nodeId;

  /// Data column width in logical pixels, with a 64 pixel minimum.
  final double columnWidth;

  /// Maximum number of data columns shown (extra leaf paths collapse into
  /// a final `+N` indicator column).
  final int maxColumns;

  /// Whether nested objects/arrays flatten into leaf-path columns.
  ///
  /// When `false`, columns are the rows' direct keys only and collection
  /// cells show a read-only summary.
  final bool flattenNested;

  /// Whether each row shows the tree-style actions and index menu.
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
  final TextEditingController _cellText = TextEditingController();
  final FocusNode _cellFocus = FocusNode();

  JsonNodeId? _chosenId;
  String? _sortIdentity;
  bool _sortAscending = true;

  /// Existing node id, absent for a new property.
  JsonNodeId? _editingNodeId;
  JsonNodeId? _editingRowId;
  _TableColumn? _editingColumn;
  bool _expandedEditor = false;
  bool _dirty = false;
  String? _cellError;

  @override
  void dispose() {
    widget.controller.documentListenable.removeListener(_resetEdit);
    _cellText.dispose();
    _cellFocus.dispose();
    super.dispose();
  }

  JsonTreeStrings _resolveStrings(BuildContext context) =>
      widget.strings ??
      Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
      JsonTreeStrings.defaults;

  @override
  void initState() {
    super.initState();
    widget.controller.documentListenable.addListener(_resetEdit);
  }

  @override
  void didUpdateWidget(JsonTreeTableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.documentListenable.removeListener(_resetEdit);
      widget.controller.documentListenable.addListener(_resetEdit);
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.nodeId != widget.nodeId) {
      _chosenId = null;
      _sortIdentity = null;
      _resetEdit();
    } else if (widget.readOnly ||
        oldWidget.flattenNested != widget.flattenNested) {
      _resetEdit();
    }
  }

  List<JsonNode> _targets(JsonDocument document) {
    final node = widget.nodeId == null
        ? document.root
        : document.nodeById(widget.nodeId!);
    bool canTabulate(JsonNode n) =>
        n.isArray && document.childrenOf(n).every((child) => child.isObject);
    if (node == null) return [];
    if (canTabulate(node)) return [node];
    if (widget.nodeId != null || !node.isObject) return [];
    return document.nodes.where(canTabulate).toList();
  }

  bool _allowed(JsonNode node, JsonTreeEditAction action) =>
      !widget.readOnly && (widget.canEdit?.call(node, action) ?? true);

  // Resolve permissions on the actual insertion parent. A missing leaf
  // under a scalar or an incompatible collection cannot be inserted.
  JsonNode? _insertParent(JsonNode row, List<Object> segments) {
    var node = row;
    for (final segment in segments) {
      if (segment is String ? !node.isObject : !node.isArray) return null;
      final child = _childAtSegment(widget.controller.document, node, segment);
      if (child == null) {
        if (segment is int && segment > node.childCount) return null;
        return _allowed(node, JsonTreeEditAction.insertInside) ? node : null;
      }
      node = child;
    }
    return null;
  }

  bool _canEditCell(JsonNode row, _TableColumn column, JsonNode? cell) {
    if (widget.readOnly) return false;
    if (cell == null) return _insertParent(row, column.segments) != null;
    return !cell.isCollection &&
        !cell.isCircularReference &&
        _allowed(cell, JsonTreeEditAction.editValue);
  }

  void _toggleBoolean(JsonNode row, _TableColumn column, JsonNode cell) {
    if (!_canEditCell(row, column, cell) || !_leaveCell()) return;
    final current = widget.controller.document.nodeById(cell.id);
    if (current == null ||
        current.value is! bool ||
        !_allowed(current, JsonTreeEditAction.editValue)) {
      return;
    }
    _finishEdit(
      widget.controller.setValue(current.id, !(current.value as bool)),
    );
  }

  void _cycleSort(String identity) {
    if (!_leaveCell()) return;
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

  bool _leaveCell() {
    if (_editingColumn == null) return true;
    if (!_dirty) {
      _cancelEdit();
      return true;
    }
    _commitEdit();
    return _editingColumn == null;
  }

  void _beginEdit(JsonNode row, _TableColumn column, JsonNode? cell) {
    if (!_canEditCell(row, column, cell) || !_leaveCell()) return;
    final text = cell == null ? '' : _cellDisplayText(cell);
    setState(() {
      _editingNodeId = cell?.id;
      _editingRowId = row.id;
      _editingColumn = column;
      _expandedEditor = text.contains('\n') || text.length > 80;
      _cellError = null;
      _dirty = false;
      _cellText.value = TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      );
    });
    _focusEditor();
  }

  void _focusEditor() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _editingColumn == null || _cellFocus.context == null) {
        return;
      }
      _cellFocus.requestFocus();
      unawaited(
        Scrollable.ensureVisible(
          _cellFocus.context!,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
      unawaited(
        Scrollable.ensureVisible(
          _cellFocus.context!,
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
    final document = widget.controller.document;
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
    if (_cellError != null) setState(() => _cellError = null);
  }

  void _beginEditFirstCell(JsonNode row, List<_TableColumn> columns) {
    final document = widget.controller.document;
    for (final column in columns) {
      final cell = _resolveSegments(document, row, column.segments);
      if (cell != null && _canEditCell(row, column, cell)) {
        _beginEdit(row, column, cell);
        return;
      }
    }
  }

  void _resetEdit() {
    _editingNodeId = null;
    _editingRowId = null;
    _editingColumn = null;
    _expandedEditor = false;
    _dirty = false;
    _cellError = null;
  }

  void _cancelEdit() => setState(_resetEdit);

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
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(message)));
    }
    widget.onEditRejected?.call(result);
  }

  void _commitEdit() {
    final controller = widget.controller;
    final document = controller.document;
    final node = _editingNodeId == null
        ? null
        : document.nodeById(_editingNodeId!);
    final parsed = parseJsonTreeInlineValue(
      text: _cellText.text,
      node: node,
      typing: widget.valueTyping,
      strings: _resolveStrings(context),
    );
    if (!parsed.isValid) {
      _reject(parsed.error!);
      return;
    }
    if (node != null && _allowed(node, JsonTreeEditAction.editValue)) {
      if (node.value == parsed.value &&
          node.value.runtimeType == parsed.value.runtimeType) {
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
      final parent = _insertParent(row, segments);
      if (parent != null) {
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

  void _insertRowAfter(JsonNode row) {
    if (!_allowed(row, JsonTreeEditAction.insertAfter)) return;
    final target = widget.controller.document.parentOf(row);
    if (target == null) return;
    final index = (row.arrayIndex ?? target.childCount - 1) + 1;
    _finishEdit(
      widget.controller.insert(target.id, <String, Object?>{}, index: index),
    );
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
    return Theme(
      data: jsonTreeMaterialTheme(context, style),
      child: Builder(builder: _buildThemed),
    );
  }

  Widget _buildThemed(BuildContext context) {
    final style = JsonTreeTheme.resolve(context, style: widget.style);
    final strings = _resolveStrings(context);
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final muted = foreground.withValues(alpha: 0.6);

    return ListenableBuilder(
      listenable: widget.controller.documentListenable,
      builder: (context, _) {
        final document = widget.controller.document;
        final targets = _targets(document);
        if (targets.isEmpty) {
          return Center(
            child: Text(
              strings.tableUnavailable,
              key: const ValueKey('jsonTreeTableUnavailable'),
              style: TextStyle(color: muted),
            ),
          );
        }
        final target = targets.firstWhere(
          (node) => node.id == _chosenId,
          orElse: () => targets.firstWhere(
            (node) => node.childCount > 0,
            orElse: () => targets.first,
          ),
        );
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
        final headerStyle = cellTextStyle.copyWith(fontWeight: FontWeight.w600);
        final borderColor = foreground.withValues(alpha: 0.14);

        final scaledFont = MediaQuery.textScalerOf(context)
            .scale(style.metrics.fontSize);
        final rowHeight = math.max(
          _kTableRowHeight,
          (scaledFont * 1.6 + 16).ceilToDouble(),
        );
        final indexWidth = math.max(
          _kTableIndexWidth,
          rows.length.toString().length * scaledFont +
              (widget.showRowActions ? 26 : 12),
        );
        final columnWidth = math.max(64.0, widget.columnWidth);

        Widget headerCell(
          String label, {
          double? width,
          VoidCallback? onTap,
          bool sorted = false,
        }) {
          final sortLabel = sorted
              ? (_sortAscending
                    ? strings.edit.sortValuesAscending
                    : strings.edit.sortValuesDescending)
              : strings.edit.sort;
          return Semantics(
            header: true,
            value: onTap == null ? null : sortLabel,
            child: InkWell(
              onTap: onTap,
              child: Container(
                width: width ?? columnWidth,
                height: rowHeight,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: foreground.withValues(alpha: sorted ? 0.12 : 0.055),
                  border: BorderDirectional(
                    end: BorderSide(color: borderColor),
                    bottom: BorderSide(color: borderColor),
                  ),
                ),
                child: Row(
                  children: [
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
                          color: sorted ? foreground : muted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        final editing = _editingColumn;
        final activeNode = _editingNodeId == null
            ? null
            : document.nodeById(_editingNodeId!);
        final isBoolean =
            activeNode?.kind == JsonNodeKind.boolean &&
            widget.valueTyping == JsonTreeValueTyping.preserve;
        final accent = style.palette.focusRing;
        final activeRow = _editingRowId == null
            ? null
            : document.nodeById(_editingRowId!);
        final path = editing == null || activeRow == null
            ? ''
            : activeNode == null
            ? '${document.formatPath(activeRow)}${editing.label.startsWith('[') ? '' : '.'}${editing.label}'
            : document.formatPath(activeNode);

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
                      key: const ValueKey('jsonTreeTableCellField'),
                      controller: _cellText,
                      focusNode: _cellFocus,
                      autofocus: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      smartQuotesType: SmartQuotesType.disabled,
                      smartDashesType: SmartDashesType.disabled,
                      minLines: _expandedEditor ? 2 : 1,
                      maxLines: _expandedEditor ? 5 : 1,
                      keyboardType: _expandedEditor
                          ? TextInputType.multiline
                          : activeNode?.kind == JsonNodeKind.number &&
                                widget.valueTyping ==
                                    JsonTreeValueTyping.preserve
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
                      ),
                      onChanged: _changed,
                      onSubmitted: (_) => _commitEdit(),
                    ),
                  ),
          );
        }

        final grid = LayoutBuilder(
          builder: (context, constraints) {
            final viewportWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : MediaQuery.sizeOf(context).width;
            final columnCount = columns.length + (hiddenCount > 0 ? 1 : 0);
            final narrow = viewportWidth < _kTableNarrowBreakpoint;
            final actionExtent = JsonTreeChromeMetrics.selectionExtentFor(
              style.metrics,
            );
            final actionWidth = widget.showRowActions
                ? math.max(
                    72.0,
                    36 +
                        actionExtent *
                            (widget.readOnly
                                ? 2
                                : narrow
                                ? 1
                                : 3),
                  )
                : 0.0;
            final totalWidth =
                indexWidth + columnWidth * columnCount + actionWidth;
            return JsonTreeModeViewport(
              key: ValueKey(target.id),
              width: totalWidth,
              rowHeight: rowHeight,
              count: displayedRows.length,
              showScrollbar: widget.showScrollbar,
              thumbVisibility: widget.scrollbarThumbVisibility,
              header: Row(
                children: [
                  headerCell(strings.tableRowIndexHeader, width: indexWidth),
                  for (final column in columns)
                    Tooltip(
                      message: column.label,
                      waitDuration: const Duration(milliseconds: 500),
                      child: headerCell(
                        column.label,
                        sorted: _sortIdentity == column.identity,
                        onTap: () => _cycleSort(column.identity),
                      ),
                    ),
                  if (hiddenCount > 0) headerCell('+$hiddenCount'),
                  if (widget.showRowActions) headerCell('', width: actionWidth),
                ],
              ),
              buildRow: (context, index) {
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
                  columnWidth: columnWidth,
                  rowHeight: rowHeight,
                  indexWidth: indexWidth,
                  alternate: index.isOdd,
                  canEditCell: (column, cell) =>
                      _canEditCell(row, column, cell),
                  canAct: (action) => _allowed(row, action),
                  cellTextStyle: cellTextStyle,
                  borderColor: borderColor,
                  editingColumn: row.id == _editingRowId
                      ? editing?.identity
                      : null,
                  editor: _expandedEditor ? null : editor,
                  activeColor: accent,
                  showRowActions: widget.showRowActions,
                  actionsEnabled: editing == null,
                  rowActionsVisibility: widget.rowActionsVisibility,
                  viewportWidth: viewportWidth,
                  onBeginEdit: _beginEdit,
                  onToggleBoolean: _toggleBoolean,
                  valueBuilder: widget.valueBuilder,

                  onEditFirstCell: (row) => _beginEditFirstCell(row, columns),
                  onInsertRowAfter: _insertRowAfter,
                  onDuplicateRow: (row) =>
                      _finishEdit(widget.controller.duplicate(row.id)),
                  onRemoveRow: (row) =>
                      _finishEdit(widget.controller.remove(row.id)),
                  onCopyValue: _copyValue,
                  onCopyPath: _copyPath,
                );
              },
            );
          },
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            final barHeight = math.max(48.0, rowHeight);
            final available = constraints.maxHeight - barHeight;
            final shortEditor = _expandedEditor && available < rowHeight * 4;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (editing != null)
                  Container(
                    height: barHeight,
                    color: accent.withValues(alpha: 0.07),
                    padding: const EdgeInsetsDirectional.only(
                      start: 12,
                      end: 4,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final wide =
                            constraints.maxWidth >
                            520 *
                                MediaQuery.textScalerOf(context).scale(14) /
                                14;
                        return Row(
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
                                    style: cellTextStyle,
                                  ),
                                ),
                              ),
                            ),
                            if (wide && activeNode != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Text(
                                  strings.edit.typeName(activeNode.kind),
                                  style: cellTextStyle.copyWith(color: muted),
                                ),
                              ),
                            if (!isBoolean)
                              IconButton(
                                tooltip: _expandedEditor
                                    ? strings.collapseEditor
                                    : strings.expandEditor,
                                icon: Icon(
                                  _expandedEditor
                                      ? Icons.close_fullscreen_rounded
                                      : Icons.open_in_full_rounded,
                                  size: 18,
                                  color: foreground,
                                ),
                                onPressed: () {
                                  setState(
                                    () => _expandedEditor = !_expandedEditor,
                                  );
                                  _focusEditor();
                                },
                              ),
                            if (wide) ...[
                              TextButton(
                                onPressed: _cancelEdit,
                                child: Text(strings.edit.cancel),
                              ),
                              const SizedBox(width: 6),
                              FilledButton.icon(
                                onPressed: _commitEdit,
                                icon: const Icon(Icons.check_rounded, size: 16),
                                label: Text(strings.edit.apply),
                              ),
                            ] else ...[
                              IconButton(
                                tooltip: strings.edit.cancel,
                                onPressed: _cancelEdit,
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: foreground,
                                ),
                              ),
                              IconButton.filled(
                                tooltip: strings.edit.apply,
                                onPressed: _commitEdit,
                                icon: const Icon(Icons.check_rounded, size: 20),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  )
                else if (target != document.root && widget.nodeId == null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox(
                      width: 320,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<JsonNodeId>(
                            value: target.id,
                            isExpanded: true,
                            style: cellTextStyle,
                            dropdownColor: style.palette.background,
                            iconEnabledColor: foreground,
                            items: [
                              for (final node in targets)
                                DropdownMenuItem(
                                  value: node.id,
                                  child: Text(
                                    '${document.formatPath(node)}  ·  ${node.childCount} ${strings.childrenLabel(isObject: false, count: node.childCount)}',
                                    style: cellTextStyle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: targets.length < 2
                                ? null
                                : (id) {
                                    setState(() {
                                      _chosenId = id;
                                      _sortIdentity = null;
                                      _resetEdit();
                                    });
                                  },
                          ),
                        ),
                      ),
                    ),
                  )
                else if (!widget.readOnly)
                  Container(
                    height: barHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(
                      children: [
                        Icon(Icons.table_rows_outlined, color: muted, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${document.formatPath(target)}  ·  ${target.childCount} ${strings.childrenLabel(isObject: false, count: target.childCount)}',
                            style: cellTextStyle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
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
                      constraints: BoxConstraints(maxHeight: available * 0.5),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: editor(),
                      ),
                    ),
                if (_cellError != null)
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Text(
                        _cellError!,
                        style: TextStyle(
                          color:
                              style.palette.error ??
                              Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                if (shortEditor)
                  const SizedBox.shrink()
                else if (rows.isEmpty)
                  Expanded(
                    child: Center(
                      child: Text(
                        strings.tableEmpty,
                        style: TextStyle(color: muted),
                      ),
                    ),
                  )
                else
                  Expanded(child: grid),
              ],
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
    final values = <JsonNodeId, Object?>{};
    for (final row in rows) {
      final cell = _resolveSegments(document, row, column.segments);
      values[row.id] = cell == null ? null : document.subtreeJsonValue(cell);
    }
    int cellCompare(JsonNode a, JsonNode b) {
      final result = _compareJsonValues(values[a.id], values[b.id]);
      if (result == 0) return a.flatIndex.compareTo(b.flatIndex);
      return _sortAscending ? result : -result;
    }

    sorted.sort(cellCompare);
    return sorted;
  }

  /// Visits every leaf under [root] with its path segments from [root].
  ///
  /// With flattening, collections expand up to [_kTableMaxFlattenDepth].
  /// Empty collections and circular references
  /// are leaves. Without, only [root]'s direct children are leaves.
  static void _walkLeaves(
    JsonDocument document,
    JsonNode root,
    bool flatten,
    void Function(JsonNode node, List<Object> segments) visit,
  ) {
    final stack = [(root, <Object>[])];
    while (stack.isNotEmpty) {
      final (node, prefix) = stack.removeLast();
      if (!node.isCollection ||
          node.isCircularReference ||
          node.childCount == 0 ||
          prefix.length >= _kTableMaxFlattenDepth ||
          (!flatten && prefix.isNotEmpty)) {
        visit(node, prefix);
        continue;
      }
      for (final child in document.childrenOf(node).toList().reversed) {
        final segment = child.key ?? child.arrayIndex;
        if (segment != null) stack.add((child, [...prefix, segment]));
      }
    }
  }

  static String _identityForSegments(List<Object> segments) =>
      jsonEncode(segments);

  static String _labelFor(List<Object> segments) {
    final buffer = StringBuffer();
    for (final segment in segments) {
      if (segment is int) {
        buffer.write('[$segment]');
      } else if ((segment as String).isEmpty ||
          segment.contains(RegExp(r'[.\[\]]'))) {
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
    required this.columnWidth,
    required this.cellTextStyle,
    required this.borderColor,
    required this.editingColumn,
    required this.editor,
    required this.activeColor,
    required this.showRowActions,
    required this.actionsEnabled,
    required this.rowActionsVisibility,
    required this.rowHeight,
    required this.indexWidth,
    required this.alternate,
    required this.canEditCell,
    required this.canAct,
    required this.viewportWidth,
    required this.onBeginEdit,
    required this.onToggleBoolean,
    required this.valueBuilder,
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
  final String? editingColumn;
  final Widget Function()? editor;
  final Color activeColor;
  final bool showRowActions;
  final bool actionsEnabled;
  final JsonTreeRowActionsVisibility rowActionsVisibility;
  final double rowHeight;
  final double indexWidth;
  final bool alternate;
  final bool Function(_TableColumn column, JsonNode? cell) canEditCell;
  final bool Function(JsonTreeEditAction action) canAct;
  final double viewportWidth;
  final void Function(JsonNode row, _TableColumn column, JsonNode? cell)
  onBeginEdit;
  final void Function(JsonNode row, _TableColumn column, JsonNode cell)
  onToggleBoolean;
  final JsonTreeValueBuilder? valueBuilder;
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
  bool _focused = false;
  final _actionKey = GlobalKey();
  final _indexKey = GlobalKey();
  String? _copiedKind;
  Timer? _copyTimer;

  static const _feedbackDuration = Duration(milliseconds: 1500);

  bool get _editingThisRow => widget.editingColumn != null;

  bool get _hasEditableCell => widget.columns.any((column) {
    final cell = widget.cells[column.identity];
    return cell != null && widget.canEditCell(column, cell);
  });

  bool get _showActions =>
      widget.showRowActions &&
      widget.actionsEnabled &&
      (widget.rowActionsVisibility == JsonTreeRowActionsVisibility.always ||
          _hovered ||
          _focused);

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

  Future<void> _showMoreMenu({bool fromIndex = false}) async {
    final row = widget.rowNode;
    final style = widget.style;
    final strings = widget.strings;
    final errorColor =
        style.palette.error ?? Theme.of(context).colorScheme.error;
    final anchor = (fromIndex ? _indexKey : _actionKey).currentContext
        ?.findRenderObject();
    if (anchor is! RenderBox || !anchor.hasSize) return;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final origin = anchor.localToGlobal(Offset.zero, ancestor: overlay);
    final rect = Rect.fromLTWH(
      origin.dx,
      origin.dy + anchor.size.height,
      anchor.size.width,
      0,
    );
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(rect, Offset.zero & overlay.size),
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
        if (widget.canAct(JsonTreeEditAction.insertAfter))
          PopupMenuItem<String>(
            value: 'insert',
            child: ListTile(
              leading: Icon(style.icons.insert),
              title: Text(strings.edit.insertAfter),
              dense: true,
            ),
          ),
        if (widget.canAct(JsonTreeEditAction.duplicate))
          PopupMenuItem<String>(
            value: 'duplicate',
            child: ListTile(
              leading: Icon(style.icons.duplicate),
              title: Text(strings.edit.duplicate),
              dense: true,
            ),
          ),
        if (widget.canAct(JsonTreeEditAction.remove))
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
      case 'insert':
        if (widget.canAct(JsonTreeEditAction.insertAfter)) {
          widget.onInsertRowAfter(row);
        }
      case 'duplicate':
        if (widget.canAct(JsonTreeEditAction.duplicate)) {
          widget.onDuplicateRow(row);
        }
      case 'remove':
        if (widget.canAct(JsonTreeEditAction.remove)) widget.onRemoveRow(row);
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
    return SelectionContainer.disabled(
      key: _actionKey,
      child: JsonTreeRowActions(
        node: widget.rowNode,
        style: style,
        strings: widget.strings,
        backgroundColor: effectiveBg,
        height: widget.rowHeight,
        onCopyValue: _copyValue,
        onCopyPath: _copyPath,
        copiedKind: _copiedKind,
        isEditable: editable && _hasEditableCell,
        isNarrow: isNarrow,
        onEdit: editable && _hasEditableCell
            ? () => widget.onEditFirstCell(widget.rowNode)
            : null,
        onInsert: widget.canAct(JsonTreeEditAction.insertAfter)
            ? () => widget.onInsertRowAfter(widget.rowNode)
            : null,
        onMore: editable ? _showMoreMenu : null,
      ),
    );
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
    final rowBackground = (_hovered || _focused) && !_editingThisRow
        ? Color.alphaBlend(hoverColor, baseBg)
        : widget.alternate
        ? foreground.withValues(alpha: 0.028)
        : Colors.transparent;
    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Container(
          decoration: BoxDecoration(
            color: rowBackground,
            border: Border(bottom: BorderSide(color: widget.borderColor)),
          ),
          child: Row(
            children: [
              InkWell(
                key: _indexKey,
                onTap: widget.showRowActions && widget.actionsEnabled
                    ? () => _showMoreMenu(fromIndex: true)
                    : null,
                child: Container(
                  key: const ValueKey('jsonTreeTableRowIndex'),
                  width: widget.indexWidth,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: foreground.withValues(alpha: 0.035),
                    border: BorderDirectional(
                      end: BorderSide(color: widget.borderColor),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          '${(row.arrayIndex ?? 0) + 1}',
                          maxLines: 1,
                          style: widget.cellTextStyle.copyWith(color: muted),
                        ),
                      ),
                      if (widget.showRowActions)
                        Icon(
                          Icons.arrow_drop_down_rounded,
                          size: 16,
                          color: muted,
                          semanticLabel: widget.strings.edit.moreActions,
                        ),
                    ],
                  ),
                ),
              ),
              for (final column in widget.columns)
                _buildCell(column: column, cell: widget.cells[column.identity]),
              if (widget.hiddenCount > 0)
                SizedBox(
                  width: widget.columnWidth,
                  child: Center(
                    child: Text(
                      '+${widget.hiddenCount}',
                      style: TextStyle(color: muted),
                    ),
                  ),
                ),
              if (_showActions)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _buildActions(scheme),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCell({required _TableColumn column, required JsonNode? cell}) {
    final style = widget.style;
    final strings = widget.strings;
    final row = widget.rowNode;
    final isEditing = widget.editingColumn == column.identity;
    final decoration = isEditing
        ? BoxDecoration(
            color: widget.activeColor.withValues(alpha: 0.12),
            border: Border.all(color: widget.activeColor, width: 1.5),
          )
        : BoxDecoration(
            border: BorderDirectional(
              end: BorderSide(color: widget.borderColor),
            ),
          );
    if (isEditing && widget.editor != null) {
      return SizedBox(
        width: widget.columnWidth,
        height: widget.rowHeight,
        child: Center(child: widget.editor!()),
      );
    }
    final canEdit = widget.canEditCell(column, cell);
    Widget content(Widget child) => Container(
      width: widget.columnWidth,
      decoration: decoration,
      child: InkWell(
        onDoubleTap: canEdit && !isEditing && cell?.kind == JsonNodeKind.boolean
            ? () => widget.onToggleBoolean(row, column, cell!)
            : null,
        onTap: canEdit && !isEditing
            ? () => widget.onBeginEdit(row, column, cell)
            : null,
        child: Container(
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: child,
        ),
      ),
    );
    if (cell == null) {
      return content(
        Tooltip(
          message: canEdit ? strings.edit.insert : strings.tableMissing,
          child: canEdit
              ? Icon(
                  Icons.add_circle_outline_rounded,
                  size: 16,
                  color: widget.cellTextStyle.color?.withValues(alpha: 0.55),
                )
              : Text(
                  '—',
                  style: widget.cellTextStyle.copyWith(
                    color: widget.cellTextStyle.color?.withValues(alpha: 0.5),
                  ),
                ),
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
      display = value is String ? (value.isEmpty ? '""' : value) : '$value';
      displayStyle = switch (cell.kind) {
        JsonNodeKind.string => style.stringTextStyle,
        JsonNodeKind.number => style.numberTextStyle,
        JsonNodeKind.boolean => style.booleanTextStyle,
        _ => style.nullTextStyle,
      };
    }
    final custom = !cell.isCircularReference
        ? widget.valueBuilder?.call(
            context,
            JsonTreeValueDetails(
              node: cell,
              isExpanded: false,
              defaultText: display,
              style: style,
              strings: strings,
              fontSize: MediaQuery.textScalerOf(context)
                  .scale(style.metrics.fontSize),
              rowHeight: widget.rowHeight,
            ),
          )
        : null;
    final text = custom == null
        ? Text(
            display,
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
    final fontSize = MediaQuery.textScalerOf(context)
        .scale(displayStyle.fontSize ?? style.metrics.fontSize);
    final mayClip =
        display.contains('\n') ||
        display.length * fontSize > widget.columnWidth - 20;
    return content(
      mayClip
          ? Tooltip(
              message: display,
              waitDuration: const Duration(milliseconds: 450),
              excludeFromSemantics: true,
              child: text,
            )
          : text,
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
