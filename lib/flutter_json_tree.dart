/// Standalone JSON widgets with a consistent editor host.
///
/// Pick one fixed presentation — `JsonTree` (hierarchy), `JsonCode` (JSON
/// text), or `JsonTable` (array grid) — or use `JsonEditor` to switch
/// between them over one document. Editing is opt-in everywhere
/// (`readOnly` defaults to `true`); `JsonDocumentController` owns the
/// document and its single undo history, mode sessions hold per-pane view
/// state, and `JsonEditorController` coordinates guarded mode switches.
/// Supports virtualized rendering, search with filter-to-matches (tree),
/// JSONPath querying, multi-row tree selection, context menus, keyboard
/// navigation, localization, RTL layouts, and composable theming via
/// `JsonEditorStyle`, `JsonEditorIcons`, and `JsonEditorTheme`.
///
/// For a Flutter-free API containing only the document model (parsing,
/// encoding, JSONPath queries), node model, formatting and search options,
/// validation, and localization strings, import
/// `package:flutter_json_tree/flutter_json_tree_core.dart` instead.
library;

export 'flutter_json_tree_core.dart';

export 'src/controller/json_code_session.dart';
export 'src/controller/json_document_controller.dart';
export 'src/controller/json_editor_controller.dart';
export 'src/controller/json_table_session.dart';
export 'src/controller/json_tree_session.dart';
export 'src/l10n/json_tree_strings_delegate.dart';
export 'src/theme/json_editor_guide_style.dart';
export 'src/theme/json_tree_icons.dart';
export 'src/theme/json_tree_metrics.dart';
export 'src/theme/json_tree_palette.dart';
export 'src/theme/json_tree_style.dart';
export 'src/theme/json_tree_theme.dart';
export 'src/theme/json_tree_token_styles.dart';
export 'src/widgets/json_code.dart'
    hide
        debugCodeDisplayRange,
        debugCodeLineCachesMatch,
        debugCompareCodeLineIndex,
        debugCompareCodeLineSequence;
export 'src/widgets/json_find_bar.dart';
export 'src/widgets/json_editor.dart';
export 'src/widgets/json_editor_modes.dart';
export 'src/widgets/json_editor_options.dart';
export 'src/widgets/json_editor_toolbar.dart';
export 'src/widgets/json_table.dart';
export 'src/widgets/json_tree.dart'
    hide
        estimateWidestRowWidth,
        estimateWidestRow,
        estimateSingleRowExtent,
        WidestRowEstimate;
export 'src/widgets/json_tree_context_menu.dart';
export 'src/widgets/json_tree_footer.dart';
export 'src/widgets/json_tree_row_data.dart';
export 'src/widgets/json_tree_search_bar.dart';
export 'src/widgets/json_tree_selection_bar.dart';
export 'src/widgets/json_tree_slot_builders.dart';
export 'src/widgets/json_editor_value_display.dart';
export 'src/widgets/json_value_typing.dart' show JsonValueTyping;
export 'src/widgets/row_actions.dart' show JsonEditorRowActionsVisibility;
