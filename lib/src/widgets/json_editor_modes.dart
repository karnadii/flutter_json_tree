// ignore_for_file: prefer_initializing_formals

import 'package:material_ui/material_ui.dart';

import '../controller/json_editor_controller.dart';
import '../l10n/json_tree_strings.dart';

/// Which presentation a `JsonEditor` shows for its document.
///
/// Tree mode is the virtualized row tree. Code mode shows the document as
/// syntax-highlighted text that can be edited and applied as one undoable
/// step. Table mode tabulates an array of objects with sortable columns
/// and inline cell editing. All modes share one document controller, its
/// history, and one lazy session per mode; only `JsonEditor` switches
/// modes, through `JsonEditorController.requestMode`.
enum JsonEditorMode {
  /// The virtualized expandable row tree.
  tree,

  /// Syntax-highlighted JSON text; opens directly in its editor when
  /// editing is enabled.
  code,

  /// Arrays of objects as a sortable, cell-editable table.
  table,
}

/// Segmented switch between the [JsonEditorMode]s.
///
/// Detachable like the other chrome widgets: place it in an app bar or
/// toolbar. The value form reports taps through `onChanged`; the
/// `controlled` form binds directly to a [JsonEditorController] and calls
/// its guarded `requestMode`, so detachable and built-in switches behave
/// identically.
class JsonModeToggle extends StatelessWidget {
  /// Creates a mode toggle bound to [viewMode] / [onChanged].
  const JsonModeToggle({
    super.key,
    required this.viewMode,
    required this.onChanged,
    this.strings,
  }) : _controller = null;

  /// Creates a mode toggle bound to an editor [controller].
  ///
  /// Taps call `controller.requestMode`, so a built-in guard (for example
  /// an invalid in-progress edit in the active mode) can refuse the switch.
  const JsonModeToggle.controlled({
    super.key,
    required JsonEditorController controller,
    this.strings,
  }) : _controller = controller,
       viewMode = JsonEditorMode.tree,
       onChanged = _neverChanges;

  static void _neverChanges(JsonEditorMode _) {}

  final JsonEditorController? _controller;

  /// The currently active mode (value form only).
  final JsonEditorMode viewMode;

  /// Called when another mode is tapped (value form only).
  final ValueChanged<JsonEditorMode> onChanged;

  /// Labels override; falls back to localized [JsonEditorStrings], then
  /// English defaults.
  final JsonEditorStrings? strings;

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return _buildToggle(context, viewMode, onChanged);
    }
    return ListenableBuilder(
      listenable: controller.modeListenable,
      builder: (context, _) => _buildToggle(
        context,
        controller.mode,
        (next) => controller.requestMode(next),
      ),
    );
  }

  Widget _buildToggle(
    BuildContext context,
    JsonEditorMode mode,
    ValueChanged<JsonEditorMode> handler,
  ) {
    final resolved =
        strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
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
        return SegmentedButton<JsonEditorMode>(
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
          segments: [
            for (final value in JsonEditorMode.values)
              ButtonSegment<JsonEditorMode>(
                value: value,
                icon: Icon(icons[value.index], size: 17),
                tooltip: labels[value.index],
                label: compact
                    ? null
                    : Text(
                        labels[value.index],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
          ],
          selected: {mode},
          onSelectionChanged: (value) => handler(value.first),
        );
      },
    );
  }
}
