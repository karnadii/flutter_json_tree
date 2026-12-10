import 'package:material_ui/material_ui.dart';

import '../l10n/json_tree_strings.dart';

/// Which presentation a `JsonTree` uses for its document.
///
/// Tree mode is the virtualized row tree. Code mode shows the document as
/// syntax-highlighted text that can be edited and applied as one undoable
/// step. Table mode tabulates an array of objects with sortable columns
/// and inline cell editing. All modes share one `JsonTreeController`, its
/// document, and its undo history; search/selection bars belong to tree
/// mode only.
enum JsonTreeViewMode {
  /// The virtualized expandable row tree.
  tree,

  /// Syntax-highlighted JSON text with optional editing.
  code,

  /// Arrays of objects as a sortable, cell-editable table.
  table,
}

/// Segmented switch between the [JsonTreeViewMode]s.
///
/// Detachable like the other chrome widgets: place it in an app bar or
/// toolbar and feed [viewMode] back into `JsonTree.viewMode`.
class JsonTreeModeToggle extends StatelessWidget {
  /// Creates a mode toggle bound to [viewMode] / [onChanged].
  const JsonTreeModeToggle({
    super.key,
    required this.viewMode,
    required this.onChanged,
    this.strings,
  });

  /// The currently active mode.
  final JsonTreeViewMode viewMode;

  /// Called when another mode is tapped.
  final ValueChanged<JsonTreeViewMode> onChanged;

  /// Labels override; falls back to localized [JsonTreeStrings], then
  /// English defaults.
  final JsonTreeStrings? strings;

  @override
  Widget build(BuildContext context) {
    final resolved =
        strings ??
        Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
        JsonTreeStrings.defaults;
    return SegmentedButton<JsonTreeViewMode>(
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
      ),
      segments: [
        ButtonSegment<JsonTreeViewMode>(
          value: JsonTreeViewMode.tree,
          icon: const Icon(Icons.account_tree_outlined, size: 16),
          label: Text(
            resolved.treeMode,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ButtonSegment<JsonTreeViewMode>(
          value: JsonTreeViewMode.code,
          icon: const Icon(Icons.code_rounded, size: 16),
          label: Text(
            resolved.codeMode,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ButtonSegment<JsonTreeViewMode>(
          value: JsonTreeViewMode.table,
          icon: const Icon(Icons.table_chart_outlined, size: 16),
          label: Text(
            resolved.tableMode,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      selected: {viewMode},
      onSelectionChanged: (value) => onChanged(value.first),
    );
  }
}
