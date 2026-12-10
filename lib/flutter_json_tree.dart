/// An adaptive, customizable Flutter widget for inspecting JSON trees.
///
/// Supports virtualized flat-list rendering, literal and regex search with
/// filter-to-matches mode, JSONPath querying, multi-row selection, context menus, keyboard
/// navigation, localization, RTL layouts, and composable theming via
/// `JsonTreeStyle`, `JsonTreeIcons`, and `JsonTreeTheme`.
///
/// For a Flutter-free API containing only the document model (parsing, encoding,
/// JSONPath queries), node model, formatting and search options, and
/// localization strings, import
/// `package:flutter_json_tree/flutter_json_tree_core.dart` instead.
library;

export 'flutter_json_tree_core.dart';

export 'src/controller/json_tree_controller.dart';
export 'src/l10n/json_tree_strings_delegate.dart';
export 'src/theme/json_tree_guide_style.dart';
export 'src/theme/json_tree_icons.dart';
export 'src/theme/json_tree_metrics.dart';
export 'src/theme/json_tree_palette.dart';
export 'src/theme/json_tree_style.dart';
export 'src/theme/json_tree_theme.dart';
export 'src/theme/json_tree_token_styles.dart';
export 'src/widgets/json_tree.dart' hide estimateWidestRowWidth;
export 'src/widgets/json_tree_code_view.dart' hide buildHighlightedJsonSpans;
export 'src/widgets/json_tree_modes.dart';
export 'src/widgets/json_tree_table_view.dart';
export 'src/widgets/json_tree_context_menu.dart';
export 'src/widgets/json_tree_edit_bar.dart';
export 'src/widgets/json_tree_footer.dart';
export 'src/widgets/json_tree_row_data.dart';
export 'src/widgets/json_tree_search_bar.dart';
export 'src/widgets/json_tree_selection_bar.dart';
export 'src/widgets/json_tree_slot_builders.dart';
export 'src/widgets/json_tree_value_display.dart';
export 'src/widgets/json_tree_value_typing.dart' show JsonTreeValueTyping;
export 'src/widgets/row_actions.dart' show JsonTreeRowActionsVisibility;
