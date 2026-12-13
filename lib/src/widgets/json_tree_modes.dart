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

  /// Syntax-highlighted JSON text; opens directly in its editor when
  /// editing is enabled.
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
    final labels = [resolved.treeMode, resolved.codeMode, resolved.tableMode];
    const icons = [
      Icons.account_tree_outlined,
      Icons.code_rounded,
      Icons.table_chart_outlined,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final compact = constraints.maxWidth < 276 * scale;
        return SegmentedButton<JsonTreeViewMode>(
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
          segments: [
            for (final mode in JsonTreeViewMode.values)
              ButtonSegment<JsonTreeViewMode>(
                value: mode,
                icon: Icon(icons[mode.index], size: 17),
                tooltip: labels[mode.index],
                label: compact
                    ? null
                    : Text(
                        labels[mode.index],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
          ],
          selected: {viewMode},
          onSelectionChanged: (value) => onChanged(value.first),
        );
      },
    );
  }
}
