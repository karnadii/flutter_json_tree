import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_document.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

/// Table mode presentation of an array-of-objects document (or subtree).
///
/// Columns are the union of object keys in first-seen order (capped at
/// [maxColumns]); rows are the array elements. Tapping a header sorts the
/// display (view-only — the document order is untouched). Primitive cells
/// edit inline through the controller (one undo step per commit); missing
/// cells insert on edit. Collection cells show a summary and stay
/// read-only.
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
  });

  /// The controller whose document is tabulated.
  final JsonTreeController controller;

  /// Visual style override; resolved from the theme when omitted.
  final JsonTreeStyle? style;

  /// Localized labels override.
  final JsonTreeStrings? strings;

  /// Whether cells are editable.
  final bool readOnly;

  /// Array-of-objects node to tabulate; the document root when omitted.
  final JsonNodeId? nodeId;

  /// Fixed width of each column in logical pixels.
  final double columnWidth;

  /// Maximum number of data columns shown (extra keys collapse into a
  /// final `+N` indicator column).
  final int maxColumns;

  @override
  State<JsonTreeTableView> createState() => _JsonTreeTableViewState();
}

class _JsonTreeTableViewState extends State<JsonTreeTableView> {
  final ScrollController _horizontal = ScrollController();
  final TextEditingController _cellText = TextEditingController();
  final FocusNode _cellFocus = FocusNode();

  String? _sortKey;
  bool _sortAscending = true;

  /// Node id of the cell being edited; for inserts, the row object id with
  /// [_editingInsertKey] set instead.
  JsonNodeId? _editingNodeId;
  JsonNodeId? _editingRowId;
  String? _editingInsertKey;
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

  void _cycleSort(String key) {
    setState(() {
      if (_sortKey != key) {
        _sortKey = key;
        _sortAscending = true;
      } else if (_sortAscending) {
        _sortAscending = false;
      } else {
        _sortKey = null;
      }
    });
  }

  void _beginEdit(JsonNode row, String key, JsonNode? cell) {
    if (widget.readOnly) return;
    setState(() {
      _editingNodeId = cell?.id;
      _editingRowId = cell == null ? row.id : null;
      _editingInsertKey = cell == null ? key : null;
      _cellError = null;
      _cellText.text = cell == null ? '' : _cellDisplayText(cell);
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _cellFocus.requestFocus(),
    );
  }

  void _cancelEdit() {
    setState(() {
      _editingNodeId = null;
      _editingRowId = null;
      _editingInsertKey = null;
      _cellError = null;
    });
  }

  void _commitEdit() {
    final text = _cellText.text;
    final controller = widget.controller;
    if (_editingInsertKey != null) {
      final rowId = _editingRowId;
      if (rowId == null) return;
      final result = controller.insert(
        rowId,
        _parseCellText(text),
        key: _editingInsertKey,
      );
      if (!result.applied) {
        setState(() => _cellError = result.validation.message);
        return;
      }
      _cancelEdit();
      return;
    }
    final nodeId = _editingNodeId;
    final node = nodeId == null ? null : controller.document.nodeById(nodeId);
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

  String _cellDisplayText(JsonNode cell) {
    final value = cell.value;
    return value is String ? value : '$value';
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
        final allColumns = <String>[];
        final seen = <String>{};
        for (final row in rows) {
          for (final child in document.childrenOf(row)) {
            final key = child.key;
            if (key != null && seen.add(key)) allColumns.add(key);
          }
        }
        final columns = allColumns.length > widget.maxColumns
            ? allColumns.sublist(0, widget.maxColumns)
            : allColumns;
        final hiddenCount = allColumns.length - columns.length;
        final displayedRows = _sortedRows(document, rows);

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
          VoidCallback? onTap,
          bool sorted = false,
          bool ascending = true,
        }) {
          return Container(
            width: widget.columnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: borderColor),
                bottom: BorderSide(color: borderColor),
              ),
            ),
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
                  if (sorted)
                    Icon(
                      ascending
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: 14,
                      color: muted,
                    ),
                ],
              ),
            ),
          );
        }

        final columnCount = columns.length + (hiddenCount > 0 ? 1 : 0);
        // One horizontal scroll position for the whole grid: per-row
        // scroll views sharing a controller churn attach/detach on every
        // recycled row and sync-jump each other, which reads as jank.
        return SingleChildScrollView(
          controller: _horizontal,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: widget.columnWidth * columnCount,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    for (final key in columns)
                      headerCell(
                        key,
                        sorted: _sortKey == key,
                        ascending: _sortAscending,
                        onTap: () => _cycleSort(key),
                      ),
                    if (hiddenCount > 0) headerCell('+$hiddenCount'),
                  ],
                ),
                Expanded(
                  child: ListView.builder(
                    // Fixed extent: without it, jump-scrolls walk every
                    // row to correct the estimated landing index.
                    itemExtent: 36,
                    itemCount: displayedRows.length,
                    itemBuilder: (context, index) {
                      final row = displayedRows[index];
                      final cellsByKey = <String, JsonNode>{
                        for (final child in document.childrenOf(row))
                          if (child.key != null) child.key!: child,
                      };
                      return Row(
                        children: [
                          for (final key in columns)
                            _buildCell(
                              document: document,
                              style: style,
                              strings: strings,
                              row: row,
                              key: key,
                              cell: cellsByKey[key],
                              cellTextStyle: cellTextStyle,
                              borderColor: borderColor,
                            ),
                          if (hiddenCount > 0)
                            Container(
                              width: widget.columnWidth,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                border: Border(
                                  right: BorderSide(color: borderColor),
                                ),
                              ),
                              child: Text(
                                '+$hiddenCount',
                                style: TextStyle(color: muted),
                              ),
                            ),
                        ],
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
  }

  List<JsonNode> _sortedRows(JsonDocument document, List<JsonNode> rows) {
    final key = _sortKey;
    if (key == null) return rows;
    final sorted = [...rows];
    int cellCompare(JsonNode a, JsonNode b) {
      JsonNode? cellOf(JsonNode row) {
        for (final child in document.childrenOf(row)) {
          if (child.key == key) return child;
        }
        return null;
      }

      final aCell = cellOf(a);
      final bCell = cellOf(b);
      final aValue = aCell == null ? null : document.subtreeJsonValue(aCell);
      final bValue = bCell == null ? null : document.subtreeJsonValue(bCell);
      final result = _compareJsonValues(aValue, bValue);
      return _sortAscending ? result : -result;
    }

    sorted.sort(cellCompare);
    return sorted;
  }

  Widget _buildCell({
    required JsonDocument document,
    required JsonTreeStyle style,
    required JsonTreeStrings strings,
    required JsonNode row,
    required String key,
    required JsonNode? cell,
    required TextStyle cellTextStyle,
    required Color borderColor,
  }) {
    final isEditing = cell != null
        ? _editingNodeId == cell.id
        : _editingInsertKey == key && _editingRowId == row.id;
    final decoration = BoxDecoration(
      border: Border(right: BorderSide(color: borderColor)),
    );
    if (isEditing) {
      // The editor must fit the fixed 36px row extent: errors surface as a
      // red border (+ tooltip) instead of an extra line of text.
      final field = Focus(
        onKeyEvent: (node, event) {
          if (event.logicalKey == LogicalKeyboardKey.escape &&
              event is KeyDownEvent) {
            _cancelEdit();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: TextField(
          key: const ValueKey('jsonTreeTableCellField'),
          controller: _cellText,
          focusNode: _cellFocus,
          autofocus: true,
          style: cellTextStyle,
          decoration: InputDecoration(
            isDense: true,
            border: OutlineInputBorder(
              borderSide: BorderSide(
                color: _cellError != null
                    ? (style.palette.error ?? const Color(0xFFB00020))
                    : borderColor,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4,
            ),
          ),
          onSubmitted: (_) => _commitEdit(),
        ),
      );
      return Container(
        width: widget.columnWidth,
        height: 36,
        decoration: decoration,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: _cellError == null
            ? field
            : Tooltip(message: _cellError!, child: field),
      );
    }
    if (cell == null) {
      return Container(
        width: widget.columnWidth,
        decoration: decoration,
        child: InkWell(
          onTap: widget.readOnly ? null : () => _beginEdit(row, key, null),
          child: const SizedBox(height: 36),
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
      display = _cellDisplayText(cell);
      displayStyle = switch (cell.kind) {
        JsonNodeKind.string => style.stringTextStyle,
        JsonNodeKind.number => style.numberTextStyle,
        JsonNodeKind.boolean => style.booleanTextStyle,
        _ => style.nullTextStyle,
      };
    }
    return Container(
      width: widget.columnWidth,
      height: 36,
      decoration: decoration,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: widget.readOnly || isCollection
            ? null
            : () => _beginEdit(row, key, cell),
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
