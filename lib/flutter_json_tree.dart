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
export 'src/controller/json_code_session.dart'
    show JsonCodeDraftFailure, JsonCodeDraftResult, JsonCodeSession;
export 'src/controller/json_compare_controller.dart' show JsonCompareController;
export 'src/controller/json_document_controller.dart'
    show JsonDocumentController;
export 'src/controller/json_editor_controller.dart' show JsonEditorController;
export 'src/controller/json_pane_session.dart'
    show JsonPaneResult, JsonPaneSession;
export 'src/controller/json_replace_preview.dart'
    show JsonReplaceChange, JsonReplacePreview, JsonReplaceProblem;
export 'src/controller/json_table_session.dart'
    show
        JsonTableColumn,
        JsonTableColumnFailure,
        JsonTableColumnId,
        JsonTableColumnResult,
        JsonTableEditFailure,
        JsonTableEditResult,
        JsonTableSearchMatch,
        JsonTableSession,
        JsonTableTargetFailure,
        JsonTableTargetResult;
export 'src/controller/json_tree_editing_target.dart'
    show JsonTreeEditField, JsonTreeEditingTarget;
export 'src/controller/json_tree_session.dart'
    show JsonTreeEditFailure, JsonTreeEditResult, JsonTreeSession;
export 'src/l10n/json_tree_strings_delegate.dart'
    show JsonEditorStringsBuilder, JsonEditorStringsDelegate;
export 'src/theme/json_editor_guide_style.dart'
    show JsonEditorGuideLayout, JsonEditorGuidePattern, JsonEditorGuideStyle;
export 'src/theme/json_tree_icons.dart' show JsonEditorIcons;
export 'src/theme/json_tree_metrics.dart'
    show JsonEditorMetrics, JsonEditorSize;
export 'src/theme/json_tree_palette.dart' show JsonEditorPalette;
export 'src/theme/json_tree_style.dart'
    show JsonEditorSelectionIndicator, JsonEditorStyle;
export 'src/theme/json_tree_theme.dart' show JsonEditorTheme;
export 'src/theme/json_tree_token_styles.dart' show JsonEditorTokenStyles;
export 'src/widgets/json_code.dart' show JsonCode;
export 'src/widgets/json_compare_bar.dart' show JsonCompareBar;
export 'src/widgets/json_csv_dialog.dart'
    show showJsonCsvExportDialog, showJsonCsvImportDialog;
export 'src/widgets/json_editor.dart' show JsonEditor;
export 'src/widgets/json_editor_modes.dart' show JsonEditorMode, JsonModeToggle;
export 'src/widgets/json_editor_options.dart'
    show
        JsonCodeOptions,
        JsonDurationFormatResolver,
        JsonEditorErrorBuilder,
        JsonReferenceFormatResolver,
        JsonTableOptions,
        JsonTreeOptions,
        JsonTreeRowActionsBuilder,
        JsonTreeValueOverflow;
export 'src/widgets/json_editor_toolbar.dart'
    show
        JsonEditorCommand,
        JsonEditorSaveCallback,
        JsonEditorToolbar,
        JsonEditorToolbarBuilder,
        JsonEditorToolbarDetails;
export 'src/widgets/json_editor_value_display.dart'
    show JsonEditorValueBuilder, JsonEditorValueDetails, JsonEditorValueDisplay;
export 'src/widgets/json_find_bar.dart' show JsonFindBar, JsonFindReplaceAction;
export 'src/widgets/json_replace_preview_dialog.dart'
    show showJsonReplacePreviewDialog;
export 'src/widgets/json_table.dart' show JsonTable;
export 'src/widgets/json_transform_dialog.dart' show showJsonTransformDialog;
export 'src/widgets/json_tree.dart' show JsonTree;
export 'src/widgets/json_tree_context_menu.dart'
    show
        JsonTreeContextMenuBuilder,
        JsonTreeContextMenuItem,
        JsonTreeContextMenuTarget;
export 'src/widgets/json_tree_row_data.dart'
    show JsonTreeRowBuilder, JsonTreeRowData;
export 'src/widgets/json_tree_search_bar.dart'
    show JsonTreeReplaceAction, JsonTreeSearchBar;
export 'src/widgets/json_tree_selection_bar.dart'
    show JsonEditorSelectionBarPlacement, JsonTreeSelectionBar;
export 'src/widgets/json_tree_slot_builders.dart'
    show
        JsonCodeSearchBarBuilder,
        JsonCodeSearchBarDetails,
        JsonCodeStatusBarBuilder,
        JsonCodeStatusBarDetails,
        JsonEditAction,
        JsonEditorCanEdit,
        JsonTableSearchBarBuilder,
        JsonTableSearchBarDetails,
        JsonTableSelectionBarBuilder,
        JsonTableSelectionBarDetails,
        JsonTableStatusBarBuilder,
        JsonTableStatusBarDetails,
        JsonTreeEditDraft,
        JsonTreeEditorPresentation,
        JsonTreeFullValueBuilder,
        JsonTreeFullValueDetails,
        JsonTreeNoMatchesBuilder,
        JsonTreeSearchBarBuilder,
        JsonTreeSearchBarDetails,
        JsonTreeSelectionBarBuilder,
        JsonTreeSelectionBarDetails,
        JsonTreeStatusBarBuilder,
        JsonTreeStatusBarDetails,
        JsonTreeValueEditorBuilder,
        JsonTreeValueEditorDetails,
        kMaxFullValuePreviewChars;
export 'src/widgets/json_tree_status_bar.dart' show JsonTreeStatusBar;
export 'src/widgets/json_value_typing.dart' show JsonValueTyping;
export 'src/widgets/row_actions.dart' show JsonEditorRowActionsVisibility;
