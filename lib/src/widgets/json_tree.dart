import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_tree_format.dart';
import '../core/json_schema.dart' show propertySchemaForKey;
import '../core/json_tree_path_format.dart';
import '../l10n/json_tree_strings.dart';
import '../painters/scrollbar_match_painter.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_theme.dart';
import 'json_tree_action_sheet.dart';
import 'json_tree_clipboard.dart';
import 'json_tree_context_menu.dart';
import 'json_tree_edit_bar.dart';
import 'json_tree_footer.dart';
import 'json_tree_code_view.dart';
import 'json_tree_full_value_dialog.dart';
import 'json_tree_modes.dart';
import 'json_tree_node_editor.dart';
import 'json_tree_row.dart';
import 'json_tree_row_data.dart';
import 'json_tree_search_bar.dart';
import 'json_tree_selection_bar.dart';
import 'json_tree_slot_builders.dart';
import 'json_tree_sticky_parents.dart';
import 'json_tree_table_view.dart';
import 'json_tree_value_display.dart';
import 'json_tree_value_typing.dart';
import 'json_tree_web_context_menu.dart';
import 'row_actions.dart';
import 'row_text_builder.dart';

/// Builds custom trailing action widgets for a row.
typedef JsonTreeRowActionsBuilder = List<Widget> Function(
  BuildContext context,
  JsonNode node,
  Color iconColor,
);

/// Builds a custom error view when parsing fails.
typedef JsonTreeErrorBuilder = Widget Function(
  BuildContext context,
  Object error,
  StackTrace? stackTrace,
);

/// How a row handles content wider than the viewport.
enum JsonTreeValueOverflow {
  /// Clips long content with an ellipsis at the viewport edge.
  ///
  /// This is the default and matches the behavior of earlier releases.
  ellipsis,

  /// Widens rows to the widest row in the whole document and scrolls
  /// horizontally.
  ///
  /// The widest row is measured once per document and style rather than per
  /// visible row, so the horizontal extent does not jump while expanding or
  /// collapsing collections. Width is capped by [JsonTree.maxRowWidth]; text
  /// beyond the cap still ellipsizes.
  scroll,
}

/// A Flutter widget for displaying JSON in an expandable, searchable tree.
///
/// Use [JsonTree] with [data] when the widget should create, load, and dispose
/// its own controller. Use [JsonTree.controlled] when an externally owned
/// [JsonTreeController] supplies and persists the document.
class JsonTree extends StatefulWidget {
  /// Creates a tree that parses [data] with an internally owned controller.
  const JsonTree({
    super.key,
    this.data,
    this.initialExpandDepth,
    this.style,
    this.onJsonCopied,
    this.onPathCopied,
    this.onLinkTap,
    this.onNodeTap,
    this.showDefaultRowActions = true,
    this.rowActionsBuilder,
    this.rowBuilder,
    this.valueBuilder,
    this.enableContextMenu = true,
    this.contextMenuBuilder,
    this.enableSelection = false,
    this.showSelectionBar = true,
    this.selectionBarPlacement = JsonTreeSelectionBarPlacement.docked,
    this.selectionBarBuilder,
    this.showFooter = false,
    this.showSearchMarkers = true,
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.expandOnRowTap = true,
    this.rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus,
    this.selectOnRowTap = false,
    this.strings,
    this.maxParseDepth = kMaxJsonDepth,
    this.maxParseNodes = kMaxJsonNodes,
    this.parseInIsolate = false,
    this.parseNestedJsonStrings = false,
    this.nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    this.chunkSize,
    this.schema,
    this.viewMode = JsonTreeViewMode.tree,
    this.showSearchBar = false,
    this.searchBarBuilder,
    this.noMatchesBuilder,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.footerBuilder,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.enableTextSelection = false,
    this.scrollController,
    this.horizontalScrollController,
    this.valueOverflow = JsonTreeValueOverflow.ellipsis,
    this.maxRowWidth = 20000,
    this.scrollPhysics,
    this.padding,
    this.copyIndent,
    this.copyPathFormats = const [JsonTreePathFormat.jsonPath],
    this.fullValueBuilder,
    this.showStickyParents = false,
    this.maxStickyParents = 5,
    this.readOnly = true,
    this.narrowLayoutBreakpoint = 520,
    this.showEditBar = true,
    this.editBarBuilder,
    this.canEdit,
    this.enableEditShortcuts = true,
    this.onEditRejected,
    this.onChanged,
    this.validator,
    this.valueTyping = JsonTreeValueTyping.preserve,
    this.editorPresentation = JsonTreeEditorPresentation.auto,
    this.valueEditorBuilder,
  }) : controller = null;

  /// Creates a tree driven by an externally owned [controller].
  ///
  /// The controller is expected to have data already loaded, avoiding an empty
  /// first frame and a second source of truth.
  const JsonTree.controlled({
    super.key,
    required this.controller,
    this.style,
    this.onJsonCopied,
    this.onPathCopied,
    this.onLinkTap,
    this.onNodeTap,
    this.showDefaultRowActions = true,
    this.rowActionsBuilder,
    this.rowBuilder,
    this.valueBuilder,
    this.enableContextMenu = true,
    this.contextMenuBuilder,
    this.enableSelection = false,
    this.showSelectionBar = true,
    this.selectionBarPlacement = JsonTreeSelectionBarPlacement.docked,
    this.selectionBarBuilder,
    this.showFooter = false,
    this.showSearchMarkers = true,
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.expandOnRowTap = true,
    this.rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus,
    this.selectOnRowTap = false,
    this.strings,
    this.showSearchBar = false,
    this.searchBarBuilder,
    this.noMatchesBuilder,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.footerBuilder,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.enableTextSelection = false,
    this.scrollController,
    this.horizontalScrollController,
    this.valueOverflow = JsonTreeValueOverflow.ellipsis,
    this.maxRowWidth = 20000,
    this.scrollPhysics,
    this.padding,
    this.copyIndent,
    this.copyPathFormats = const [JsonTreePathFormat.jsonPath],
    this.fullValueBuilder,
    this.showStickyParents = false,
    this.maxStickyParents = 5,
    this.readOnly = true,
    this.narrowLayoutBreakpoint = 520,
    this.showEditBar = true,
    this.editBarBuilder,
    this.canEdit,
    this.enableEditShortcuts = true,
    this.onEditRejected,
    this.valueTyping = JsonTreeValueTyping.preserve,
    this.editorPresentation = JsonTreeEditorPresentation.auto,
    this.valueEditorBuilder,
    this.viewMode = JsonTreeViewMode.tree,
  }) : data = null,
       initialExpandDepth = null,
       maxParseDepth = kMaxJsonDepth,
       maxParseNodes = kMaxJsonNodes,
       parseInIsolate = false,
       parseNestedJsonStrings = false,
       nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
       chunkSize = null,
       schema = null,
       onChanged = null,
       validator = null;

  /// JSON data to display. May be a `Map`, `List`, JSON string, or scalar.
  ///
  /// Only used by the default constructor, which owns its controller. A
  /// controlled tree gets its data from the supplied controller.
  final Object? data;

  /// Externally owned controller, or `null` when the tree owns its controller.
  final JsonTreeController? controller;

  /// Depth at or below which collections are initially collapsed.
  final int? initialExpandDepth;

  /// Visual style override.
  final JsonTreeStyle? style;

  /// Called when a JSON value, subtree, or selection is copied.
  final ValueChanged<String>? onJsonCopied;

  /// Called when a path is copied.
  final ValueChanged<String>? onPathCopied;

  /// Called when a validated URL string is tapped.
  final ValueChanged<String>? onLinkTap;

  /// Called whenever a row is tapped.
  final ValueChanged<JsonNode>? onNodeTap;

  /// Whether built-in copy actions are shown.
  final bool showDefaultRowActions;

  /// Extra row actions.
  final JsonTreeRowActionsBuilder? rowActionsBuilder;

  /// Custom row content.
  final JsonTreeRowBuilder? rowBuilder;

  /// Custom value display for primitive values and collapsed collections.
  ///
  /// Return `null` from the builder to keep the default rendering. Expanded
  /// collections, closing brackets, and circular references are never passed
  /// to it. See [JsonTreeValueDisplay] for the supported text, style, leading,
  /// and trailing overrides.
  final JsonTreeValueBuilder? valueBuilder;

  /// Whether context menus are enabled.
  final bool enableContextMenu;

  /// Custom context menu builder.
  ///
  /// Receives the default items for the row so custom entries can be
  /// composed with them; see [JsonTreeContextMenuBuilder].
  final JsonTreeContextMenuBuilder? contextMenuBuilder;

  /// Whether multi-selection is enabled.
  final bool enableSelection;

  /// Whether the selection bar slot is shown while rows are selected.
  ///
  /// When `true` (and [enableSelection] is `true`), the built-in
  /// [JsonTreeSelectionBar] or [selectionBarBuilder] is shown while the
  /// selection is not empty. Set to `false` to move selection controls into
  /// the footer instead.
  final bool showSelectionBar;

  /// Where the built-in [JsonTreeSelectionBar] is placed when shown.
  ///
  /// Defaults to [JsonTreeSelectionBarPlacement.docked]. Set to
  /// [JsonTreeSelectionBarPlacement.floating] to render it as an elevated pill
  /// near the bottom of the tree viewport with zero vertical layout shift.
  final JsonTreeSelectionBarPlacement selectionBarPlacement;

  /// Builds custom content for the selection bar slot.
  ///
  /// Only called while the slot is visible: [enableSelection] and
  /// [showSelectionBar] are `true` and at least one row is selected.
  final JsonTreeSelectionBarBuilder? selectionBarBuilder;

  /// Whether the footer slot is shown.
  final bool showFooter;

  /// Whether search-match markers are painted on the scrollbar.
  final bool showSearchMarkers;

  /// Whether a vertical [Scrollbar] wraps the tree viewport.
  final bool showScrollbar;

  /// Overrides [Scrollbar.thumbVisibility] when [showScrollbar] is `true`.
  final bool? scrollbarThumbVisibility;

  /// Whether tapping anywhere on a collection row toggles expansion.
  ///
  /// When `false`, tapping a row focuses it and triggers [onNodeTap], while
  /// tapping its chevron toggles expansion.
  ///
  /// When [selectOnRowTap] applies to a row, selection takes precedence over
  /// this option for that row.
  final bool expandOnRowTap;

  /// When row overlay actions are shown.
  ///
  /// Defaults to [JsonTreeRowActionsVisibility.hoverOrFocus]. Use
  /// [JsonTreeRowActionsVisibility.always] to keep actions reachable on touch
  /// devices, where rows have neither hover nor keyboard focus.
  final JsonTreeRowActionsVisibility rowActionsVisibility;

  /// Whether a plain tap on a selectable row toggles its selection.
  ///
  /// Requires [enableSelection]. When `true`, tapping a non-closing-bracket
  /// row selects or deselects it like a `Ctrl`/`Cmd` click
  /// ([JsonTreeController.toggleSelected]), does not toggle expansion,
  /// and still calls [onNodeTap]. The chevron still expands or collapses the
  /// row, and modifier clicks keep their range/toggle behavior.
  ///
  /// This takes precedence over [expandOnRowTap] for selectable rows.
  final bool selectOnRowTap;

  /// Localized strings override.
  ///
  /// When omitted, resolves from [Localizations] or falls back to
  /// [JsonTreeStrings.defaults].
  final JsonTreeStrings? strings;

  /// Maximum nesting depth accepted when parsing [data] (default
  /// [kMaxJsonDepth]).
  ///
  /// This is a parser safety limit, not a display depth; use
  /// [initialExpandDepth] to control how much of the tree starts expanded.
  /// Deeper input throws a [FormatException], which the owning tree surfaces
  /// through its error UI. Only the default constructor parses data, so only
  /// it exposes this parameter.
  final int maxParseDepth;

  /// Maximum number of nodes emitted when parsing [data] (default
  /// [kMaxJsonNodes]).
  ///
  /// Forwarded to [JsonDocument.parse], this bounds the expansion of shared
  /// references in in-memory data. Exceeding it throws a [FormatException],
  /// which the owning tree surfaces through its error UI instead of rendering
  /// rows. Only the default constructor parses data, so only it exposes this
  /// parameter.
  final int maxParseNodes;

  /// Whether to parse in a background isolate.
  final bool parseInIsolate;

  /// Whether string values that decode as JSON objects or arrays expand
  /// into inspectable nested-JSON children (default `false`).
  ///
  /// Forwarded to [JsonDocument.parse]; see [JsonNode.hasNestedJson].
  /// Nested expansions share the [maxParseDepth] / [maxParseNodes] budgets
  /// and are additionally capped by [nestedJsonStringMaxLength]. Only the
  /// default constructor parses data, so only it exposes this parameter;
  /// controlled trees get the behavior from the document their controller
  /// loaded.
  final bool parseNestedJsonStrings;

  /// Maximum string length inspected for nested JSON (default
  /// [kDefaultNestedJsonStringMaxLength]).
  final int nestedJsonStringMaxLength;

  /// When non-null, expanded collections with more than this many children
  /// render synthetic chunk rows (`[0 … 99]`) instead of every child row;
  /// expanding a chunk row reveals just its slice. Collections at least
  /// twice the chunk size start collapsed as a guardrail.
  ///
  /// Applies to the tree's own controller; with [JsonTree.controlled], set
  /// `JsonTreeController.chunkSize` on the supplied controller instead.
  final int? chunkSize;

  /// JSON Schema (decoded JSON or boolean) the document is validated
  /// against.
  ///
  /// When set, validation problems appear as row badges with hover
  /// tooltips, are listed in `JsonTreeController.diagnostics`, and can be
  /// jumped to with **Next problem** / **Previous problem** (F8 / Shift+F8).
  /// Applies to the tree's own controller; with [JsonTree.controlled], set
  /// `JsonTreeController.schema` on the supplied controller instead.
  final Object? schema;

  /// Which presentation mode to show: tree (default), code, or table.
  ///
  /// All modes share the controller, document, and undo history. Search,
  /// selection, edit, and footer bars belong to tree mode and are hidden
  /// in code/table modes. Pair with [JsonTreeModeToggle] to let users
  /// switch. Editing-enabled code mode opens directly in its editor:
  /// **Cancel** reverts the draft and **Apply** commits it while staying
  /// in the editor. With a per-node [canEdit] callback, code mode is
  /// read-only because replacing the whole document can bypass field
  /// permissions.
  final JsonTreeViewMode viewMode;

  /// Whether the search bar slot starts visible.
  ///
  /// This decides whether the slot is shown; [searchBarBuilder] only decides
  /// what it renders. `Ctrl`/`Cmd`+`F` still toggles visibility at runtime
  /// when [enableSearchShortcut] is `true`.
  final bool showSearchBar;

  /// Builds custom content for the search bar slot.
  ///
  /// Only called while the slot is visible. The builder receives the tree's
  /// search [FocusNode] so custom fields work with the `Ctrl`/`Cmd`+`F`
  /// shortcut.
  final JsonTreeSearchBarBuilder? searchBarBuilder;

  /// Builds the placeholder shown when a search query hides every row.
  ///
  /// When omitted, [JsonTreeStrings.noMatches] is shown.
  final JsonTreeNoMatchesBuilder? noMatchesBuilder;

  /// Whether `Ctrl/Cmd+F` toggles the search bar visible/hidden.
  final bool enableSearchShortcut;

  /// Called when user interaction (`Ctrl/Cmd+F`, close button, or `Escape`)
  /// shows or hides the search bar.
  final ValueChanged<bool>? onSearchVisibilityChanged;

  /// Builds custom content for the footer slot.
  ///
  /// Only called while [showFooter] is `true`. The builder runs inside a
  /// listenable on the focused row, so it rebuilds when focus moves.
  final JsonTreeFooterBuilder? footerBuilder;

  /// Loading state builder.
  final WidgetBuilder? loadingBuilder;

  /// Error state builder.
  final JsonTreeErrorBuilder? errorBuilder;

  /// Empty state builder.
  final WidgetBuilder? emptyBuilder;

  /// Whether `SelectionArea` wraps the tree (off by default).
  final bool enableTextSelection;

  /// Optional external vertical scroll controller.
  final ScrollController? scrollController;

  /// Optional external horizontal scroll controller.
  final ScrollController? horizontalScrollController;

  /// How rows handle content wider than the viewport.
  ///
  /// Defaults to [JsonTreeValueOverflow.ellipsis]. In
  /// [JsonTreeValueOverflow.scroll] mode, rows widen to the widest row in the
  /// document (capped by [maxRowWidth]) and scroll horizontally.
  final JsonTreeValueOverflow valueOverflow;

  /// Maximum row width in [JsonTreeValueOverflow.scroll] mode.
  ///
  /// Text wider than this cap still ellipsizes at the row edge.
  final double maxRowWidth;

  /// Custom scroll physics for the vertical tree list.
  final ScrollPhysics? scrollPhysics;

  /// Optional padding applied around the vertical tree list.
  final EdgeInsetsGeometry? padding;

  /// Optional indentation string used when copying JSON values or selections.
  ///
  /// When `null` (the default), copied JSON is compact single-line output.
  /// Pass `'  '` for two-space formatted JSON.
  final String? copyIndent;

  /// Path formats offered when copying a node's path.
  ///
  /// The first entry is the default used by the row action, the footer, slot
  /// details objects, and keyboard shortcuts. When more than one format is
  /// provided, the context menu lists one item per format. Must not be empty.
  final List<JsonTreePathFormat> copyPathFormats;

  /// Builds custom content for the "Show full value" dialog.
  ///
  /// The default dialog shows the complete value in a scrollable, selectable
  /// monospace area with Copy and Close actions. A builder replaces that
  /// content while the dialog shell, semantic label, and `Escape` handling
  /// stay. Very large values are previewed up to
  /// [kMaxFullValuePreviewChars] characters; copying always uses the whole
  /// value.
  final JsonTreeFullValueBuilder? fullValueBuilder;

  /// Whether ancestor collection rows stay pinned above the viewport while
  /// scrolling.
  ///
  /// The pinned chain follows the first visible row, stacks outermost-first,
  /// and is limited by [maxStickyParents]. Defaults to `false`.
  final bool showStickyParents;

  /// Maximum number of pinned ancestor rows kept when [showStickyParents] is
  /// `true`.
  ///
  /// When the chain is deeper, the innermost ancestors are kept. Defaults to
  /// `5`.
  final int maxStickyParents;

  /// Whether the tree is read-only (the default) and only offers viewer
  /// actions.
  ///
  /// Set to `false` to enable the edit bar, editing row actions, editing
  /// context-menu entries, and editing keyboard shortcuts.
  final bool readOnly;

  /// Width below which chrome and row actions switch to compact layouts.
  final double narrowLayoutBreakpoint;

  /// Whether the edit bar slot is shown while [readOnly] is `false`.
  final bool showEditBar;

  /// Builds custom content for the edit bar slot.
  ///
  /// Only called while the slot is visible: [readOnly] is `false` and
  /// [showEditBar] is `true`.
  final JsonTreeEditBarBuilder? editBarBuilder;

  /// Gates editing affordances per node and action.
  ///
  /// When `null`, every structurally valid action is allowed. Returning
  /// `false` hides the matching context-menu entries, row actions, and
  /// keyboard shortcuts for that node.
  final JsonTreeCanEdit? canEdit;

  /// Whether editing keyboard shortcuts are enabled while [readOnly] is
  /// `false`.
  final bool enableEditShortcuts;

  /// Called whenever an edit is rejected by validation.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// Called after an edit is applied, undone, or redone.
  ///
  /// Only used by the default constructor, which owns its controller;
  /// forwarded to the owned [JsonTreeController].
  final ValueChanged<JsonDocumentChange>? onChanged;

  /// Validator run after built-in structural validation for every edit.
  ///
  /// Only used by the default constructor, which owns its controller;
  /// forwarded to the owned [JsonTreeController].
  final JsonEditValidator? validator;

  /// How inline editor drafts are converted to JSON values.
  ///
  /// Defaults to [JsonTreeValueTyping.preserve], which keeps the edited node's
  /// existing type. [JsonTreeValueTyping.infer] infers a type from every
  /// draft. Nodes without an existing type (`null`) and provisional inserts
  /// always infer, whatever the mode.
  final JsonTreeValueTyping valueTyping;

  /// Where edits are presented.
  ///
  /// Defaults to [JsonTreeEditorPresentation.auto], which edits short single-line
  /// values inline, opens a dialog for long or multiline values on wide
  /// viewports, and opens a bottom sheet on narrow or touch layouts.
  final JsonTreeEditorPresentation editorPresentation;

  /// Builds the body of the modal node editor.
  ///
  /// The modal opens from [JsonTreeEditorPresentation.modal], long or
  /// multiline values, touch layouts, `Alt`+`Enter`, and the mobile action
  /// sheet. The builder receives the default form as its third argument so it
  /// can wrap, extend, or replace it.
  final JsonTreeValueEditorBuilder? valueEditorBuilder;

  @override
  State<JsonTree> createState() => _JsonTreeState();
}

class _JsonTreeState extends State<JsonTree> {
  // Scope the editor draft and scroll positions to this viewer.
  PageStorageBucket _modeStorage = PageStorageBucket();

  late JsonTreeController _controller;
  bool _ownsController = true;
  late ScrollController _scrollController;
  bool _ownsScrollController = true;
  late ScrollController _horizontalController;
  bool _ownsHorizontalController = true;

  JsonDocument? _lastDocument;
  int _lastLoadGeneration = -1;
  JsonTreeStyle? _resolvedStyle;
  JsonTreeStrings? _resolvedStrings;
  Object? _error;
  StackTrace? _errorStackTrace;
  bool _isParsing = false;
  int _loadGeneration = 0;

  final Map<JsonNodeId, FocusNode> _focusNodes = {};
  final ValueNotifier<JsonNodeId?> _activeId = ValueNotifier<JsonNodeId?>(null);
  final ValueNotifier<JsonNodeId?> _footerId = ValueNotifier<JsonNodeId?>(null);
  final ValueNotifier<double> _stickyOffset = ValueNotifier<double>(0);
  late final FocusNode _searchFocus = FocusNode(
    debugLabel: 'JsonTreeSearch',
    onKeyEvent: _onSearchFocusKey,
  );
  late final FocusNode _replaceFocus = FocusNode(
    debugLabel: 'JsonTreeReplace',
    onKeyEvent: _onSearchFocusKey,
  );
  bool _isSearchVisible = false;
  bool _isReplaceExpanded = false;
  JsonNodeId? _pendingFocusId;
  JsonNodeId? _lastScrolledMatchId;
  double? _measuredRowHeight;
  TextStyle? _measuredTextStyle;
  TextScaler? _measuredTextScaler;
  TextDirection? _measuredTextDirection;
  bool? _measuredShowDefaultRowActions;
  Object? _measuredRowActionsBuilder;
  bool? _measuredEnableSelection;
  JsonTreeSelectionIndicator? _measuredSelectionIndicator;
  double? _measuredFontSize;
  double? _measuredActionExtent;
  double? _measuredVerticalPadding;
  double? _measuredWidestRowWidth;
  JsonDocument? _widestDocument;
  JsonTreeStyle? _widestStyle;
  JsonTreeStrings? _widestStrings;
  TextScaler? _widestTextScaler;
  TextDirection? _widestTextDirection;
  bool? _widestEnableSelection;
  bool? _widestShowRowActions;
  double? _widestMaxWidth;

  final MenuController _menuController = MenuController();
  JsonNode? _menuNode;
  List<JsonTreeContextMenuItem> _menuItems = const [];
  Offset? _menuPosition;
  bool _keyboardNavigationActive = false;
  bool _webContextMenuSuppressed = false;
  String? _editStatusMessage;
  Timer? _editStatusTimer;

  void _setKeyboardNavigation(bool active) {
    if (_keyboardNavigationActive == active) return;
    setState(() => _keyboardNavigationActive = active);
  }

  /// Suppresses the browser's native context menu while the pointer hovers
  /// this tree on web, so right-click shows only the tree's own menu.
  void _acquireWebContextMenuSuppression() {
    if (_webContextMenuSuppressed || !widget.enableContextMenu) return;
    _webContextMenuSuppressed = true;
    JsonTreeWebContextMenuSuppressor.acquire();
  }

  void _releaseWebContextMenuSuppression() {
    if (!_webContextMenuSuppressed) return;
    _webContextMenuSuppressed = false;
    JsonTreeWebContextMenuSuppressor.release();
  }

  // Single inline edit session. The draft lives here, not in the row, so
  // scrolling (or a kept-alive row being rebuilt) never loses typed text.
  final TextEditingController _inlineText = TextEditingController();
  late final FocusNode _inlineFocus = FocusNode(
    debugLabel: 'JsonTreeInlineEditor',
    onKeyEvent: _onInlineKey,
  );
  JsonNodeId? _inlineNodeId;
  JsonTreeEditField _inlineField = JsonTreeEditField.value;
  bool _inlineProvisional = false;
  bool _inlineDirty = false;
  String _draftKey = '';
  String _draftValue = '';
  String _initialValueText = '';
  String? _inlineError;
  Timer? _inlineValidationTimer;
  bool _endingInlineSession = false;

  /// Whether the inline editor's schema-enum menu is currently open.
  bool _inlineEnumMenuOpen = false;

  /// Width of the tree viewport from the most recent layout pass.
  double? _viewportWidth;

  JsonTreeController get controller => _controller;
  JsonTreeStyle get _style => _resolvedStyle ?? JsonTreeStyle.defaults;

  JsonTreeStrings get _strings =>
      widget.strings ??
      Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
      JsonTreeStrings.defaults;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ??
        JsonTreeController(
          strings: widget.strings,
          format: widget.style?.format ?? JsonTreeFormat.defaults,
          validator: widget.validator,
          onChanged: widget.onChanged,
          chunkSize: widget.chunkSize,
          schema: widget.schema,
        );
    _ownsScrollController = widget.scrollController == null;
    _scrollController = widget.scrollController ?? ScrollController();
    _scrollController.addListener(_onScroll);
    _ownsHorizontalController = widget.horizontalScrollController == null;
    _horizontalController =
        widget.horizontalScrollController ?? ScrollController();
    _isSearchVisible = widget.showSearchBar;
    if (_ownsController && widget.data != null) {
      if (!widget.parseInIsolate) {
        try {
          _controller.setDocument(
            JsonDocument.parse(
              widget.data,
              maxDepth: widget.maxParseDepth,
              maxNodes: widget.maxParseNodes,
              parseNestedJsonStrings: widget.parseNestedJsonStrings,
              nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
            ),
            initialExpandDepth: widget.initialExpandDepth,
          );
        } catch (error, stackTrace) {
          _error = error;
          _errorStackTrace = stackTrace;
        }
      } else {
        _isParsing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _load();
        });
      }
    }
    _lastDocument = _controller.document;
    _lastLoadGeneration = _controller.loadGeneration;
    _attachControllerListeners();
    _inlineFocus.addListener(_onInlineFocusChanged);
    _scheduleAdoptEditingTarget();
  }

  /// Starts a session when the controller is already editing as the tree
  /// mounts (for example a controlled tree created mid-edit).
  void _scheduleAdoptEditingTarget() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inlineNodeId != null) return;
      if (widget.readOnly) {
        // A controlled controller can arrive mid-edit from an editable tree;
        // drop the stale target instead of mounting an editor here.
        if (_controller.isEditing) _controller.cancelEdit();
        return;
      }
      final target = _controller.editingTarget;
      if (target != null) _startInlineSession(target);
    });
  }

  void _attachControllerListeners() {
    _controller.addListener(_onControllerChanged);
    _controller.revealListenable.addListener(_onRevealChanged);
    _controller.editingListenable.addListener(_onEditingChanged);
  }

  void _detachControllerListeners() {
    _controller.removeListener(_onControllerChanged);
    _controller.revealListenable.removeListener(_onRevealChanged);
    _controller.editingListenable.removeListener(_onEditingChanged);
  }

  /// Drops all per-document row state without touching controller ownership.
  void _resetFocusState() {
    for (final node in _focusNodes.values) {
      if (node.hasFocus) node.unfocus();
      node.dispose();
    }
    _focusNodes.clear();
    _pendingFocusId = null;
    _lastScrolledMatchId = null;
    _activeId.value = null;
    _footerId.value = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveStyle();
    final strings = _strings;
    if (strings != _resolvedStrings) {
      _resolvedStrings = strings;
      _syncPresentationSoon();
    }
  }

  @override
  void didUpdateWidget(covariant JsonTree old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller ||
        (!old.readOnly && widget.readOnly) ||
        (old.canEdit == null && widget.canEdit != null)) {
      _modeStorage = PageStorageBucket();
    }
    if (old.enableContextMenu && !widget.enableContextMenu) {
      _releaseWebContextMenuSuppression();
    }
    if (!old.readOnly && widget.readOnly) {
      _isReplaceExpanded = false;
      // Switching to read-only unmounts the inline field. End the session
      // first so its blur cannot commit into a tree that no longer edits.
      if (_inlineNodeId != null) {
        _endingInlineSession = true;
        _controller.cancelEdit();
        _endingInlineSession = false;
      } else if (_controller.isEditing) {
        _controller.cancelEdit();
      }
      _resetInlineSession(clearText: false);
    }
    if (widget.scrollController != old.scrollController) {
      _scrollController.removeListener(_onScroll);
      if (_ownsScrollController) _scrollController.dispose();
      _ownsScrollController = widget.scrollController == null;
      _scrollController = widget.scrollController ?? ScrollController();
      _scrollController.addListener(_onScroll);
      _scheduleStickySync();
    }
    if (widget.showStickyParents != old.showStickyParents) {
      _scheduleStickySync();
    }
    if (widget.horizontalScrollController != old.horizontalScrollController) {
      if (_ownsHorizontalController) _horizontalController.dispose();
      _ownsHorizontalController = widget.horizontalScrollController == null;
      _horizontalController =
          widget.horizontalScrollController ?? ScrollController();
    }
    if (widget.controller != old.controller) {
      _detachControllerListeners();
      if (_ownsController) _controller.dispose();
      // Abandon any in-flight owned load before the controller changes so it
      // cannot paint a spinner, surface an old error, or write stale data.
      _loadGeneration++;
      _isParsing = false;
      _error = null;
      _errorStackTrace = null;
      _ownsController = widget.controller == null;
      _controller =
          widget.controller ??
          JsonTreeController(
            strings: widget.strings,
            format: widget.style?.format ?? JsonTreeFormat.defaults,
            validator: widget.validator,
            onChanged: widget.onChanged,
            chunkSize: widget.chunkSize,
            schema: widget.schema,
          );
      _attachControllerListeners();
      _resetFocusState();
      _resetInlineSession();
      _scheduleAdoptEditingTarget();
      _lastDocument = _controller.document;
      _lastLoadGeneration = _controller.loadGeneration;
      _syncPresentationSoon();
      if (_ownsController && widget.data != null) _load();
    }
    if (_ownsController) {
      if (widget.validator != old.validator) {
        _controller.validator = widget.validator;
      }
      if (widget.onChanged != old.onChanged) {
        _controller.onChanged = widget.onChanged;
      }
      if (widget.chunkSize != old.chunkSize) {
        _controller.chunkSize = widget.chunkSize;
      }
      if (!identical(widget.schema, old.schema)) {
        _controller.schema = widget.schema;
      }
    }
    final wasSearchVisible = _isSearchVisible;
    if (widget.showSearchBar != old.showSearchBar) {
      _isSearchVisible = widget.showSearchBar;
      if (!_isSearchVisible) _isReplaceExpanded = false;
    }
    if (!wasSearchVisible && _isSearchVisible) {
      _focusSearchSoon();
    } else if (wasSearchVisible && !_isSearchVisible) {
      if (_controller.hasSearchQuery) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_isSearchVisible && _controller.hasSearchQuery) {
            _controller.clearSearch();
          }
        });
      }
      _restoreTreeFocus();
    }
    if (widget.style != old.style || widget.strings != old.strings) {
      _resolveStyle();
    }
    if (widget.strings != old.strings) {
      // _resolveStyle() may early-return when only strings changed. Defer the
      // sync so listeners are never notified during build.
      _syncPresentationSoon();
    }
    if (_ownsController &&
        (widget.data != old.data ||
            widget.initialExpandDepth != old.initialExpandDepth ||
            widget.maxParseDepth != old.maxParseDepth ||
            widget.maxParseNodes != old.maxParseNodes ||
            widget.parseInIsolate != old.parseInIsolate ||
            widget.parseNestedJsonStrings != old.parseNestedJsonStrings ||
            widget.nestedJsonStringMaxLength !=
                old.nestedJsonStringMaxLength)) {
      _load();
    }
  }

  @override
  void dispose() {
    _releaseWebContextMenuSuppression();
    _loadGeneration++;
    _editStatusTimer?.cancel();
    _editStatusTimer = null;
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _detachControllerListeners();
    if (_ownsController) _controller.dispose();
    _scrollController.removeListener(_onScroll);
    if (_ownsScrollController) _scrollController.dispose();
    if (_ownsHorizontalController) _horizontalController.dispose();
    _activeId.dispose();
    _footerId.dispose();
    _stickyOffset.dispose();
    _searchFocus.dispose();
    _replaceFocus.dispose();
    _inlineText.dispose();
    _inlineFocus.dispose();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    _focusNodes.clear();
    super.dispose();
  }

  /// Pushes resolved presentation options and strings to the controller after
  /// the current build frame.
  void _syncPresentationSoon() {
    final target = _controller;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_controller, target)) return;
      final resolved = _resolvedStyle ?? JsonTreeStyle.defaults;
      target.updatePresentation(strings: _strings, format: resolved.format);
    });
  }

  void _resolveStyle() {
    final resolved = JsonTreeTheme.resolve(context, style: widget.style);
    if (resolved == _resolvedStyle) return;
    _resolvedStyle = resolved;
    _measuredRowHeight = null;
    _measuredTextStyle = null;
    _measuredWidestRowWidth = null;
    _syncPresentationSoon();
  }

  void _load() {
    final generation = ++_loadGeneration;
    final data = widget.data;
    if (data == null) {
      _controller.setDocument(JsonDocument(const []));
      _error = null;
      _errorStackTrace = null;
      _isParsing = false;
      if (mounted) setState(() {});
      return;
    }
    if (!widget.parseInIsolate) {
      try {
        _controller.setDocument(
          JsonDocument.parse(
            data,
            maxDepth: widget.maxParseDepth,
            maxNodes: widget.maxParseNodes,
            parseNestedJsonStrings: widget.parseNestedJsonStrings,
            nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
          ),
          initialExpandDepth: widget.initialExpandDepth,
        );
        _error = null;
        _errorStackTrace = null;
      } catch (error, stackTrace) {
        _controller.setDocument(JsonDocument(const []));
        _error = error;
        _errorStackTrace = stackTrace;
      }
      _isParsing = false;
      if (mounted) setState(() {});
      return;
    }
    _isParsing = true;
    _error = null;
    _errorStackTrace = null;
    if (mounted) setState(() {});
    unawaited(_loadIsolate(generation, data));
  }

  Future<void> _loadIsolate(int generation, Object data) async {
    try {
      await controller.loadAsync(
        data,
        maxDepth: widget.maxParseDepth,
        maxNodes: widget.maxParseNodes,
        initialExpandDepth: widget.initialExpandDepth,
        parseNestedJsonStrings: widget.parseNestedJsonStrings,
        nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
      );
      if (!mounted || !_ownsController || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _isParsing = false;
        _error = null;
        _errorStackTrace = null;
      });
    } catch (error, stackTrace) {
      if (!mounted || !_ownsController || generation != _loadGeneration) {
        return;
      }
      controller.setDocument(JsonDocument(const []));
      setState(() {
        _isParsing = false;
        _error = error;
        _errorStackTrace = stackTrace;
      });
    }
  }

  FocusNode _focusNodeFor(JsonNodeId id) => _focusNodes.putIfAbsent(
    id,
    () => FocusNode(debugLabel: 'JsonTreeRow $id'),
  );

  /// Disposes a row's focus node when the row scrolls out of the viewport.
  ///
  /// The identity check keeps this safe for nodes already cleared during a
  /// document swap or tree disposal.
  void _onRowDisposed(JsonNodeId id, FocusNode node) {
    if (!identical(_focusNodes[id], node)) return;
    _focusNodes.remove(id);
    if (node.hasFocus) node.unfocus();
    node.dispose();
  }

  void _focusVisibleIndex(
    int index, {
    bool alignTop = false,
    bool requestFocus = true,
  }) {
    final nodes = controller.visibleNodes;
    if (index < 0 || index >= nodes.length) return;
    final id = nodes[index].id;
    _scrollToIndex(index, alignTop: alignTop);
    final focusNode = _focusNodeFor(id);
    setState(() {
      _activeId.value = id;
      _footerId.value = id;
    });
    if (!requestFocus) return;
    if (focusNode.canRequestFocus) {
      focusNode.requestFocus();
    } else {
      _pendingFocusId = id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pendingFocusId != id) return;
        _pendingFocusId = null;
        _focusNodeFor(id).requestFocus();
      });
    }
  }

  void _onScroll() {
    if (!widget.showStickyParents) return;
    final offset = _scrollController.hasClients
        ? _scrollController.offset
        : 0.0;
    if (_stickyOffset.value != offset) _stickyOffset.value = offset;
  }

  /// Refreshes the sticky offset after the current frame.
  ///
  /// Scroll-controller swaps and option changes happen during build, so the
  /// notifier must not be written synchronously there.
  void _scheduleStickySync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  /// Number of sticky rows that will cover the top of [index] once it is
  /// scrolled into view.
  ///
  /// Starts from the target's own ancestor count and corrects for chains that
  /// are deeper at the resulting offset, so a revealed row never lands under
  /// the pinned region.
  int _stickyInsetRows(int index, double rowHeight) {
    final nodes = controller.visibleNodes;
    if (!widget.showStickyParents ||
        widget.maxStickyParents <= 0 ||
        index < 0 ||
        index >= nodes.length) {
      return 0;
    }
    var inset = stickyAncestorCount(
      controller: controller,
      node: nodes[index],
      maxParents: widget.maxStickyParents,
    );
    for (var attempt = 0; attempt < 3; attempt++) {
      final offset = math.max(0.0, index * rowHeight - inset * rowHeight);
      final entries = computeStickyParents(
        controller: controller,
        scrollOffset: offset,
        rowHeight: rowHeight,
        maxParents: widget.maxStickyParents,
      );
      if (entries.length <= inset) break;
      inset = entries.length;
    }
    return inset;
  }

  void _scrollToIndex(int index, {bool alignTop = false}) {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return;
    final rowHeight = _rowHeight(context);
    // Pinned ancestors cover the top of the viewport, so scroll targets must
    // stay below them.
    final inset = _stickyInsetRows(index, rowHeight) * rowHeight;
    final top = index * rowHeight;
    final bottom = top + rowHeight;
    final viewport = position.viewportDimension;
    double? target;
    if (alignTop) {
      target = math.max(0.0, top - inset);
    } else if (top < position.pixels + inset) {
      target = math.max(0.0, top - inset);
    } else if (bottom > position.pixels + viewport) {
      target = bottom - viewport;
    }
    if (target == null || (target - position.pixels).abs() < 0.5) return;
    unawaited(
      _scrollController.animateTo(
        target.clamp(0.0, position.maxScrollExtent),
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      ),
    );
  }

  void _onStickyTap(JsonNode node) {
    final index = controller.visibleIndexOf(node);
    if (index >= 0) _focusVisibleIndex(index, alignTop: true);
  }

  void _onStickyToggle(JsonNode node) {
    controller.toggleExpanded(node);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final index = controller.visibleIndexOf(node);
      if (index >= 0) _focusVisibleIndex(index, alignTop: true);
    });
  }

  void _onNavigate(
    JsonNode node,
    LogicalKeyboardKey key, {
    bool shift = false,
  }) {
    final nodes = controller.visibleNodes;
    final index = controller.visibleIndexOf(node);
    if (index < 0) return;
    int? target;
    switch (key) {
      case LogicalKeyboardKey.arrowDown:
        target = index + 1;
      case LogicalKeyboardKey.arrowUp:
        target = index - 1;
      case LogicalKeyboardKey.home:
        target = 0;
      case LogicalKeyboardKey.end:
        target = nodes.length - 1;
      case LogicalKeyboardKey.pageUp:
        target = index - _pageSize;
      case LogicalKeyboardKey.pageDown:
        target = index + _pageSize;
      case LogicalKeyboardKey.arrowRight:
        if (node.isCollection &&
            controller.isExpanded(node) &&
            node.childCount > 0) {
          final child = node.flatIndex + 1 < controller.document.length
              ? controller.document.nodes[node.flatIndex + 1]
              : null;
          if (child != null) target = controller.visibleIndexOf(child);
        }
      case LogicalKeyboardKey.arrowLeft:
        final parent = controller.document.parentOf(node);
        if (parent != null) target = controller.visibleIndexOf(parent);
      default:
        break;
    }
    final rawTarget = target;
    if (rawTarget == null) return;
    var resolved = rawTarget;
    if (shift &&
        widget.enableSelection &&
        (key == LogicalKeyboardKey.pageUp ||
            key == LogicalKeyboardKey.pageDown)) {
      resolved = math.max(0, math.min(resolved, nodes.length - 1));
    }
    if (shift &&
        widget.enableSelection &&
        resolved >= 0 &&
        resolved < nodes.length &&
        nodes[resolved].isClosingBracket) {
      // Closing-bracket rows cannot be selected. Resolve them according to
      // travel direction: forward crosses to the next sibling after the
      // collection, backward (and the end of the list) falls back to the last
      // selectable row before it.
      if (resolved >= index) {
        var next = resolved + 1;
        while (next < nodes.length && nodes[next].isClosingBracket) {
          next++;
        }
        if (next < nodes.length) {
          resolved = next;
        } else {
          while (resolved > 0 && nodes[resolved].isClosingBracket) {
            resolved--;
          }
        }
      } else {
        while (resolved > 0 && nodes[resolved].isClosingBracket) {
          resolved--;
        }
      }
    }
    if (resolved < 0 || resolved >= nodes.length) return;
    final targetNode = nodes[resolved];
    _focusVisibleIndex(resolved);
    if (shift && widget.enableSelection) {
      if (controller.selectionAnchor == null) {
        controller.setSelectionAnchor(node);
      }
      controller.selectRangeTo(targetNode, replace: true);
    }
  }

  int get _pageSize {
    final height =
        _scrollController.hasClients && _scrollController.positions.length == 1
        ? _scrollController.position.viewportDimension
        : 600.0;
    return math.max(1, (height / _rowHeight(context)).floor());
  }

  /// Reveal requests have their own monotonic channel so repeated reveals of
  /// the same node are never swallowed by the generic controller listener.
  void _onRevealChanged() {
    final reveal = controller.takeRevealId();
    if (reveal == null) return;
    final node = controller.document.nodeById(reveal);
    if (node == null) return;
    final index = controller.visibleIndexOf(node);
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // An active inline editor or search field owns focus; revealing only
        // scrolls in that case.
        final keepFocus =
            controller.isEditing ||
            _searchFocus.hasFocus ||
            _replaceFocus.hasFocus;
        _focusVisibleIndex(index, requestFocus: !keepFocus);
      }
    });
  }

  void _onControllerChanged() {
    if (!identical(controller.document, _lastDocument)) {
      final previous = _lastDocument;
      final freshLoad = controller.loadGeneration != _lastLoadGeneration;
      _lastDocument = controller.document;
      _lastLoadGeneration = controller.loadGeneration;
      if (freshLoad) {
        _resetFocusState();
      } else if (previous != null) {
        _preserveFocusAcrossEdit(previous);
      }
      _scheduleStickySync();
    }
    final matchIndex = controller.currentMatchIndex;
    final matches = controller.visibleMatchIndices;
    if (matchIndex < 0 || matchIndex >= matches.length) {
      _lastScrolledMatchId = null;
      return;
    }
    final visibleIndex = matches[matchIndex];
    if (visibleIndex >= controller.visibleNodes.length) return;
    final id = controller.visibleNodes[visibleIndex].id;
    if (id == _lastScrolledMatchId) return;
    _lastScrolledMatchId = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = controller.currentMatchIndex;
      final currentMatches = controller.visibleMatchIndices;
      if (current < 0 || current >= currentMatches.length) return;
      final target = currentMatches[current];
      if (target >= controller.visibleNodes.length) return;
      if (controller.visibleNodes[target].id != id) return;
      _scrollToIndex(target);
    });
  }

  /// Keeps roving focus and search scroll position stable across an in-place
  /// edit, undo, or redo.
  ///
  /// Unlike a fresh load, an edit must not clear [_lastScrolledMatchId] (that
  /// would jump the viewport back to the current match) or drop focus nodes
  /// for rows that still exist. Rows removed by the edit are pruned and, when
  /// the tree owned keyboard focus, focus moves to the nearest surviving
  /// ancestor (or the first visible row).
  void _preserveFocusAcrossEdit(JsonDocument previousDocument) {
    final hadFocus = _focusNodes.values.any((node) => node.hasFocus);
    final active = _activeId.value;
    _pruneFocusNodes();
    if (active == null) return;

    final activeNode = controller.document.nodeById(active);
    if (activeNode != null && controller.visibleIndexOf(activeNode) >= 0) {
      return;
    }

    JsonNode? fallback;
    var ancestor = previousDocument.nodeById(active);
    while (ancestor != null) {
      final parent = previousDocument.parentOf(ancestor);
      if (parent == null) break;
      final survivor = controller.document.nodeById(parent.id);
      if (survivor != null && controller.visibleIndexOf(survivor) >= 0) {
        fallback = survivor;
        break;
      }
      ancestor = parent;
    }
    fallback ??= controller.visibleNodes.isEmpty
        ? null
        : controller.visibleNodes.first;

    _footerId.value = fallback?.id;
    _activeId.value = fallback?.id;
    if (!hadFocus || fallback == null) return;
    final fallbackId = fallback.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _activeId.value != fallbackId) return;
      final node = controller.document.nodeById(fallbackId);
      if (node == null) return;
      final index = controller.visibleIndexOf(node);
      if (index >= 0) _focusVisibleIndex(index);
    });
  }

  /// Disposes focus nodes whose rows no longer exist in the document.
  ///
  /// Surviving rows keep their focus nodes (and focus) untouched.
  void _pruneFocusNodes() {
    final stale = <JsonNodeId>[
      for (final id in _focusNodes.keys)
        if (controller.document.nodeById(id) == null) id,
    ];
    for (final id in stale) {
      final node = _focusNodes.remove(id);
      if (node == null) continue;
      if (node.hasFocus) node.unfocus();
      node.dispose();
    }
  }

  double _rowHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final fontSize = _style.metrics.fontSize;
    final actionExtent = _style.metrics.actionExtent;
    final verticalPadding = _style.metrics.verticalPadding;
    // Token styles may change weight or decoration but must not influence the
    // fixed row extent, so measure with the base style.
    final textStyle = _style.measurementTextStyle;
    if (_measuredRowHeight != null &&
        _measuredTextScaler == scaler &&
        _measuredTextDirection == direction &&
        _measuredShowDefaultRowActions == widget.showDefaultRowActions &&
        identical(_measuredRowActionsBuilder, widget.rowActionsBuilder) &&
        _measuredEnableSelection == widget.enableSelection &&
        _measuredSelectionIndicator == _style.selectionIndicator &&
        identical(_measuredTextStyle, textStyle) &&
        _measuredFontSize == fontSize &&
        _measuredActionExtent == actionExtent &&
        _measuredVerticalPadding == verticalPadding) {
      return _measuredRowHeight!;
    }
    final scaled = scaler.scale(fontSize);
    final painter = TextPainter(
      text: TextSpan(text: 'Mg', style: textStyle),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final textHeight = painter.height;
    painter.dispose();
    // Chevrons are 1.4x the scaled font size; include them so they are never
    // clipped by the fixed item extent.
    final iconSize = scaled * 1.4;
    final showCheckbox =
        widget.enableSelection &&
        _style.selectionIndicator == JsonTreeSelectionIndicator.checkbox;
    final selectionExtent = showCheckbox
        ? JsonTreeChromeMetrics.selectionExtentFor(_style.metrics)
        : 0.0;
    final content = math.max(
      math.max(textHeight, iconSize),
      math.max(
        selectionExtent,
        (widget.showDefaultRowActions || widget.rowActionsBuilder != null)
            ? actionExtent
            : 0.0,
      ),
    );
    // Round up to an integer pixel height so adjacent rows share flush seams
    // with continuous indent guides.
    final leadingExtra = verticalPadding > 0 ? scaled * 0.2 : 0.0;
    final height = (content + verticalPadding * 2 + leadingExtra)
        .ceilToDouble();
    _measuredRowHeight = height;
    _measuredTextStyle = textStyle;
    _measuredTextScaler = scaler;
    _measuredTextDirection = direction;
    _measuredShowDefaultRowActions = widget.showDefaultRowActions;
    _measuredRowActionsBuilder = widget.rowActionsBuilder;
    _measuredEnableSelection = widget.enableSelection;
    _measuredSelectionIndicator = _style.selectionIndicator;
    _measuredFontSize = fontSize;
    _measuredActionExtent = actionExtent;
    _measuredVerticalPadding = verticalPadding;
    return height;
  }

  /// Estimated width of the widest row in the whole document.
  ///
  /// Computed once per document and presentation inputs, then cached, so
  /// expanding or collapsing collections never changes the horizontal extent.
  /// Only the widest row is measured exactly with a [TextPainter]; every other
  /// node contributes its monospace character count.
  double _widestRowWidth(BuildContext context) {
    final document = controller.document;
    final style = _style;
    final strings = _strings;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final enableSelection = widget.enableSelection;
    final showRowActions =
        widget.showDefaultRowActions || widget.rowActionsBuilder != null;
    final maxWidth = widget.maxRowWidth;
    if (_measuredWidestRowWidth != null &&
        identical(_widestDocument, document) &&
        _widestStyle == style &&
        _widestStrings == strings &&
        _widestTextScaler == scaler &&
        _widestTextDirection == direction &&
        _widestEnableSelection == enableSelection &&
        _widestShowRowActions == showRowActions &&
        _widestMaxWidth == maxWidth) {
      return _measuredWidestRowWidth!;
    }

    final width = estimateWidestRowWidth(
      document: document,
      style: style,
      strings: strings,
      textScaler: scaler,
      textDirection: direction,
      enableSelection: enableSelection,
      showRowActions: showRowActions,
      maxWidth: maxWidth,
    );
    _measuredWidestRowWidth = width;
    _widestDocument = document;
    _widestStyle = style;
    _widestStrings = strings;
    _widestTextScaler = scaler;
    _widestTextDirection = direction;
    _widestEnableSelection = enableSelection;
    _widestShowRowActions = showRowActions;
    _widestMaxWidth = maxWidth;
    return width;
  }

  /// One clipboard memo entry for [node], encoded now and decoded only when
  /// the memo is pasted.
  JsonTreeEncodedClipboardEntry _encodedClipboardEntry(JsonNode node) =>
      (key: node.key, encodedJson: controller.document.encodeNode(node));

  void _copyValue(JsonNode node) {
    if (node.isClosingBracket) return;
    final text = node.isRangeChunk
        ? controller.encodeChunk(node, indent: widget.copyIndent)
        : node.isCollection || node.isCircularReference
        ? controller.encodeNode(node, indent: widget.copyIndent)
        : '${node.value}';
    _copy(
      text,
      onCopied: widget.onJsonCopied,
      entries: widget.readOnly || node.isRangeChunk
          ? null
          : [_encodedClipboardEntry(node)],
    );
  }

  void _copyPath(JsonNode node, [JsonTreePathFormat? format]) {
    final path = controller.document.formatPath(
      node,
      format: format ?? widget.copyPathFormats.first,
    );
    _copy(path, onCopied: widget.onPathCopied);
  }

  void _copySelection() {
    if (controller.hasSelection) {
      _copy(
        controller.encodeSelection(indent: widget.copyIndent),
        onCopied: widget.onJsonCopied,
        entries: widget.readOnly
            ? null
            : [
                for (final node in controller.selectedNodes)
                  _encodedClipboardEntry(node),
              ],
      );
    } else {
      final id = _activeId.value;
      final node = id == null ? null : controller.document.nodeById(id);
      if (node != null) _copyValue(node);
    }
  }

  Future<void> _showFullValue(JsonNode node) async {
    final value = node.value;
    await showJsonTreeFullValueDialog(
      context: context,
      node: node,
      valueText: value is String ? value : '$value',
      style: _style,
      strings: _strings,
      onCopy: () => _copyValue(node),
      builder: widget.fullValueBuilder,
    );
    if (!mounted) return;
    final index = controller.visibleIndexOf(node);
    if (index >= 0) {
      _focusVisibleIndex(index);
    } else {
      final focusNode = _focusNodeFor(node.id);
      if (focusNode.canRequestFocus) focusNode.requestFocus();
    }
  }

  void _copy(
    String text, {
    required ValueChanged<String>? onCopied,
    List<JsonTreeEncodedClipboardEntry>? entries,
  }) {
    unawaited(_copyAsync(text, onCopied: onCopied, entries: entries));
  }

  Future<void> _copyAsync(
    String text, {
    required ValueChanged<String>? onCopied,
    List<JsonTreeEncodedClipboardEntry>? entries,
  }) async {
    if (!await _writeClipboard(text, entries)) return;
    if (!mounted) return;
    onCopied?.call(text);
    if (MediaQuery.supportsAnnounceOf(context)) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          _strings.copied,
          Directionality.of(context),
        ),
      );
    }
  }

  /// Writes [text] to the system clipboard and, when [entries] is non-null,
  /// records the key-preserving memo used by paste.
  ///
  /// Memo entries stay JSON-encoded until a paste decodes them, so copying
  /// never pays a decode. Read-only trees pass `null`: they never paste, so no
  /// memo is recorded.
  ///
  /// Returns `false` when the platform clipboard rejected the write.
  Future<bool> _writeClipboard(
    String text,
    List<JsonTreeEncodedClipboardEntry>? entries,
  ) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      return false;
    }
    if (entries != null) rememberClipboardPayload(text, entries);
    return true;
  }

  void _toggleSelection(
    JsonNode node, {
    bool range = false,
    bool replace = false,
  }) {
    if (range) {
      controller.selectRangeTo(node, replace: replace);
    } else {
      controller.setSelectionAnchor(node);
      controller.toggleSelected(node);
    }
  }

  void _showContextMenu(
    JsonNode node,
    Offset? position, {
    PointerDeviceKind? kind,
  }) {
    if (!widget.enableContextMenu) return;
    // Read-only trees keep the desktop popover on every width and pointer;
    // only editable trees use the touch-friendly action sheet.
    if (!widget.readOnly && (_isNarrowViewport || _isTouchKind(kind))) {
      unawaited(_showActionSheet(node));
      return;
    }
    final items = _menuItemsFor(node);
    if (items.isEmpty) return;
    final renderObject = context.findRenderObject();
    Offset local = Offset.zero;
    if (renderObject is RenderBox) {
      local = position == null
          ? renderObject.size.center(Offset.zero)
          : renderObject.globalToLocal(position);
    }
    setState(() {
      _menuNode = node;
      _menuItems = items;
      _menuPosition = local;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _menuNode?.id != node.id) return;
      _menuController.open(position: _menuPosition);
    });
  }

  /// Opens the touch-friendly action sheet for [node].
  Future<void> _showActionSheet(JsonNode node) async {
    final edit = _strings.edit;
    final icons = _style.icons;
    final multi = _isMultiSelection(node);
    final count = controller.selectionCount;
    final path = controller.document.formatPath(
      node,
      format: widget.copyPathFormats.first,
    );
    final actions = <JsonTreeActionSheetAction>[];
    if (!multi && !node.isClosingBracket) {
      final canEdit = !node.isCollection
          ? _isRowEditable(node) ||
                _canEditAction(node, JsonTreeEditAction.changeType)
          : (node.key != null &&
                    _canEditAction(node, JsonTreeEditAction.editKey)) ||
                _canEditAction(node, JsonTreeEditAction.changeType);
      if (canEdit) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.edit,
            icon: icons.edit,
            onSelected: () => _beginEdit(
              node,
              _defaultEditField(node),
              forceModal: true,
              forceBottomSheet: true,
            ),
          ),
        );
      }
    }
    if (!multi) {
      if (node.depth > 0 &&
          _canEditAction(node, JsonTreeEditAction.insertBefore)) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.insertBefore,
            icon: icons.insertBefore,
            onSelected: () => _insertNode(
              node,
              before: true,
              forceModal: true,
              forceBottomSheet: true,
            ),
          ),
        );
      }
      if (node.depth > 0 &&
          _canEditAction(node, JsonTreeEditAction.insertAfter)) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.insertAfter,
            icon: icons.insertAfter,
            onSelected: () =>
                _insertNode(node, forceModal: true, forceBottomSheet: true),
          ),
        );
      }
      if ((node.isCollection || node.isClosingBracket) &&
          _canEditAction(node, JsonTreeEditAction.insertInside)) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.insertInside,
            icon: icons.insertInside,
            onSelected: () => _insertNode(
              node,
              inside: true,
              forceModal: true,
              forceBottomSheet: true,
            ),
          ),
        );
      }
      if (_canEditAction(node, JsonTreeEditAction.duplicate)) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.duplicate,
            icon: icons.duplicate,
            onSelected: () => _duplicateNode(node),
          ),
        );
      }
    } else if (_canEditSelection(JsonTreeEditAction.duplicate)) {
      actions.add(
        JsonTreeActionSheetAction(
          label: edit.duplicateMultiple(count),
          icon: icons.duplicate,
          onSelected: () => _duplicateNode(node),
        ),
      );
    }

    final clipboard = <JsonTreeActionSheetAction>[];
    final canCut = multi
        ? _canEditSelection(JsonTreeEditAction.cut)
        : _canEditAction(node, JsonTreeEditAction.cut);
    if (canCut) {
      clipboard.add(
        JsonTreeActionSheetAction(
          label: multi ? edit.cutMultiple(count) : edit.cut,
          icon: icons.cut,
          onSelected: () => unawaited(_cutNode(node)),
        ),
      );
    }
    if (multi || !node.isClosingBracket) {
      clipboard.add(
        JsonTreeActionSheetAction(
          label: edit.copy,
          icon: multi ? icons.copySelected : icons.copyValue,
          onSelected: () => _copyNode(node),
        ),
      );
    }
    if (_canEditAction(node, JsonTreeEditAction.paste)) {
      clipboard.add(
        JsonTreeActionSheetAction(
          label: edit.paste,
          icon: icons.paste,
          onSelected: () => unawaited(_pasteNode(node, inside: false)),
        ),
      );
      if (node.isCollection || node.isClosingBracket) {
        clipboard.add(
          JsonTreeActionSheetAction(
            label: edit.pasteInside,
            icon: icons.paste,
            onSelected: () => unawaited(_pasteNode(node, inside: true)),
          ),
        );
      }
    }

    final canRemove = multi
        ? _canEditSelection(JsonTreeEditAction.remove)
        : _canEditAction(node, JsonTreeEditAction.remove);
    final viewer = <JsonTreeActionSheetAction>[
      JsonTreeActionSheetAction(
        label: _strings.copyPath,
        icon: icons.copyPath,
        onSelected: () => _copyPath(node),
      ),
      if (!node.isCollection &&
          !node.isClosingBracket &&
          !node.isCircularReference)
        JsonTreeActionSheetAction(
          label: _strings.showFullValue,
          icon: icons.showFullValue,
          onSelected: () => unawaited(_showFullValue(node)),
        ),
      if (node.isCollection)
        JsonTreeActionSheetAction(
          label: controller.isExpanded(node)
              ? _strings.collapseSubtree
              : _strings.expandSubtree,
          icon: controller.isExpanded(node)
              ? icons.collapseSubtree
              : icons.expandSubtree,
          onSelected: () =>
              controller.setExpanded(node, !controller.isExpanded(node)),
        ),
      if (controller.hasSelection)
        JsonTreeActionSheetAction(
          label: _strings.copySelectedCount(controller.selectionCount),
          icon: icons.copySelected,
          onSelected: _copySelection,
        ),
      if (widget.enableSelection && !node.isClosingBracket)
        JsonTreeActionSheetAction(
          label: controller.isSelected(node)
              ? _strings.deselect
              : _strings.select,
          icon: controller.isSelected(node)
              ? icons.checkboxChecked
              : icons.checkboxUnchecked,
          onSelected: () => _toggleSelection(node, range: false),
        ),
    ];

    setState(() => _menuNode = node);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor:
            _style.palette.background ?? Theme.of(context).colorScheme.surface,
        builder: (sheetContext) => JsonTreeActionSheet(
          title: node.key ?? path,
          subtitle: node.key == null ? null : path,
          style: _style,
          strings: _strings,
          actions: actions,
          clipboardActions: clipboard,
          removeAction: canRemove
              ? JsonTreeActionSheetAction(
                  label: multi ? edit.removeMultiple(count) : edit.remove,
                  icon: icons.remove,
                  onSelected: () => _removeNode(node),
                )
              : null,
          viewerActions: viewer,
        ),
      );
    } finally {
      if (mounted && _menuNode?.id == node.id) {
        setState(() => _menuNode = null);
      }
    }
  }

  void _onMenuClosed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _menuController.isOpen) return;
      if (_menuNode == null && _menuItems.isEmpty) return;
      final closedNode = _menuNode;
      setState(() {
        _menuNode = null;
        _menuItems = const [];
      });
      if (closedNode == null || _inlineNodeId != null) return;
      final activeFocus = FocusManager.instance.primaryFocus;
      final focusLostToRoot =
          activeFocus == null || activeFocus is FocusScopeNode;
      if (!focusLostToRoot) return;
      final visibleIdx = controller.visibleNodes.indexWhere(
        (n) => n.id == closedNode.id,
      );
      if (visibleIdx >= 0) {
        _focusVisibleIndex(visibleIdx, requestFocus: true);
      }
    });
  }

  // ---------------------------------------------------------------------
  // Editing actions
  // ---------------------------------------------------------------------

  /// Whether [node] may run [action]: structural limits first, then the
  /// host-provided [JsonTree.canEdit] gate.
  bool _canEditAction(JsonNode node, JsonTreeEditAction action) {
    if (widget.readOnly) return false;
    if (!_structurallyAllows(node, action)) return false;
    return widget.canEdit?.call(node, action) ?? true;
  }

  /// Whether [node] behaves as an object parent for editing: a real
  /// object, or a nested-JSON string originating from an object.
  bool _isObjectLikeForEdit(JsonNode? node) =>
      node != null &&
      (node.isObject ||
          (node.kind == JsonNodeKind.string &&
              node.hasNestedJson &&
              nestedStringOriginIsObject(node)));

  bool _structurallyAllows(JsonNode node, JsonTreeEditAction action) {
    // Chunk rows are view-level slices, not editable document nodes.
    if (node.isRangeChunk) return false;
    final parent = controller.document.parentOf(node);
    return switch (action) {
      JsonTreeEditAction.editKey =>
        !node.isClosingBracket &&
            node.key != null &&
            _isObjectLikeForEdit(parent),
      JsonTreeEditAction.editValue => !node.isClosingBracket,
      JsonTreeEditAction.changeType =>
        !node.isClosingBracket && !node.isCircularReference,
      JsonTreeEditAction.insertBefore || JsonTreeEditAction.insertAfter =>
        node.depth > 0 && !node.isClosingBracket,
      JsonTreeEditAction.insertInside =>
        node.isCollection || node.isClosingBracket,
      JsonTreeEditAction.duplicate ||
      JsonTreeEditAction.remove ||
      JsonTreeEditAction.cut => node.depth > 0 && !node.isClosingBracket,
      // A root primitive has nowhere to receive the pasted value.
      JsonTreeEditAction.paste => node.depth > 0 || node.isCollection,
      JsonTreeEditAction.sort => node.isCollection && node.childCount > 1,
      JsonTreeEditAction.extractSubtree =>
        node.depth > 0 && !node.isClosingBracket,
    };
  }

  /// Whether [node] is part of a multi-selection with more than one root.
  bool _isMultiSelection(JsonNode node) =>
      controller.selectionCount > 1 && controller.isSelected(node);

  bool _canEditSelection(JsonTreeEditAction action) {
    final selected = controller.selectedNodes;
    if (selected.isEmpty) return false;
    return selected.every((node) => _canEditAction(node, action));
  }

  /// Whether a row shows an edit affordance in its first action slot.
  bool _isRowEditable(JsonNode node) {
    if (node.isClosingBracket || node.isCircularReference) return false;
    if (node.isCollection) {
      return node.key != null &&
          _canEditAction(node, JsonTreeEditAction.editKey);
    }
    return _canEditAction(node, JsonTreeEditAction.editValue);
  }

  VoidCallback? _rowEditAction(JsonNode node) {
    if (!_isRowEditable(node)) return null;
    return () => _beginEdit(
      node,
      node.isCollection ? JsonTreeEditField.key : JsonTreeEditField.value,
    );
  }

  /// Whether the tree viewport is narrower than
  /// [JsonTree.narrowLayoutBreakpoint].
  bool get _isNarrowViewport =>
      (_viewportWidth ?? MediaQuery.sizeOf(context).width) <
      widget.narrowLayoutBreakpoint;

  /// Whether [kind] is a finger or stylus.
  static bool _isTouchKind(PointerDeviceKind? kind) =>
      kind == PointerDeviceKind.touch || kind == PointerDeviceKind.stylus;

  /// The field the modal editor focuses when [node] is edited directly.
  JsonTreeEditField _defaultEditField(JsonNode node) =>
      node.isCollection ? JsonTreeEditField.key : JsonTreeEditField.value;

  /// Raw text of [node]'s value as the inline editor shows it.
  String _rawEditText(JsonNode node) {
    final value = node.value;
    return value is String ? value : '$value';
  }

  /// Picks inline, bottom sheet, or dialog for an edit of [node].
  _NodeEditorPresentation _presentationFor(
    JsonNode node,
    JsonTreeEditField field, {
    PointerDeviceKind? kind,
    bool forceModal = false,
    bool forceBottomSheet = false,
  }) {
    if (forceBottomSheet) return _NodeEditorPresentation.bottomSheet;
    final modal =
        forceModal ||
        widget.editorPresentation == JsonTreeEditorPresentation.modal;
    if (widget.editorPresentation == JsonTreeEditorPresentation.inline &&
        !modal) {
      return _NodeEditorPresentation.inline;
    }
    if (_isNarrowViewport || _isTouchKind(kind)) {
      return _NodeEditorPresentation.bottomSheet;
    }
    if (modal) return _NodeEditorPresentation.dialog;
    final text = field == JsonTreeEditField.key
        ? node.key ?? ''
        : _rawEditText(node);
    final needsDialog =
        text.contains('\n') ||
        text.contains('\r') ||
        text.length > kMaxInlineEditChars;
    return needsDialog
        ? _NodeEditorPresentation.dialog
        : _NodeEditorPresentation.inline;
  }

  /// Starts editing [node], choosing inline or modal presentation.
  void _beginEdit(
    JsonNode node,
    JsonTreeEditField field, {
    PointerDeviceKind? kind,
    bool forceModal = false,
    bool forceBottomSheet = false,
  }) {
    if (widget.readOnly) return;
    if (field == JsonTreeEditField.key) {
      if (node.key == null ||
          node.isClosingBracket ||
          !_canEditAction(node, JsonTreeEditAction.editKey)) {
        field = JsonTreeEditField.value;
      }
    }
    final presentation = _presentationFor(
      node,
      field,
      kind: kind,
      forceModal: forceModal,
      forceBottomSheet: forceBottomSheet,
    );
    if (presentation == _NodeEditorPresentation.inline) {
      if (field == JsonTreeEditField.value) {
        if (node.isCollection || node.isClosingBracket) return;
        if (!_canEditAction(node, JsonTreeEditAction.editValue)) return;
      }
      _controller.beginEdit(node.id, field: field);
      return;
    }
    final canEditKey =
        node.key != null && _canEditAction(node, JsonTreeEditAction.editKey);
    final canChangeType = _canEditAction(node, JsonTreeEditAction.changeType);
    final canEditValue =
        !node.isCollection &&
        _canEditAction(node, JsonTreeEditAction.editValue);
    if (!canEditKey && !canChangeType && !canEditValue) return;
    unawaited(
      _openNodeEditor(
        node: node,
        parent: controller.document.parentOf(node),
        field: field,
        bottomSheet: presentation == _NodeEditorPresentation.bottomSheet,
      ),
    );
  }

  VoidCallback? _rowInsertAction(JsonNode node) {
    if (node.isCollection || node.isClosingBracket) {
      if (!_canEditAction(node, JsonTreeEditAction.insertInside)) return null;
      return () => _insertNode(node, inside: true);
    }
    if (!_canEditAction(node, JsonTreeEditAction.insertAfter)) return null;
    return () => _insertNode(node);
  }

  // ---------------------------------------------------------------------
  // Modal edit session
  // ---------------------------------------------------------------------

  /// Snapshot of [node] as an editable draft.
  JsonTreeEditDraft _draftForNode(JsonNode node) {
    final kind = switch (node.kind) {
      JsonNodeKind.circularReference => JsonNodeKind.object,
      JsonNodeKind.closingBracket => JsonNodeKind.nullValue,
      final other => other,
    };
    return JsonTreeEditDraft(
      key: node.key,
      kind: kind,
      value: switch (kind) {
        JsonNodeKind.string => node.value is String ? node.value : '',
        JsonNodeKind.number => node.value is num ? node.value : 0,
        JsonNodeKind.boolean => node.value is bool ? node.value : false,
        _ => null,
      },
    );
  }

  /// JSON value produced by [draft].
  Object? _draftJsonValue(JsonTreeEditDraft draft) => switch (draft.kind) {
    JsonNodeKind.string => draft.value is String ? draft.value : '',
    JsonNodeKind.number => draft.value is num ? draft.value : 0,
    JsonNodeKind.boolean => draft.value is bool ? draft.value : false,
    JsonNodeKind.object => <String, Object?>{},
    JsonNodeKind.array => <Object?>[],
    _ => null,
  };

  /// Local type check that needs no document.
  String? _localDraftError(JsonTreeEditDraft draft) {
    final edit = _strings.edit;
    return switch (draft.kind) {
      JsonNodeKind.string when draft.value is! String => edit.errorInvalidValue,
      JsonNodeKind.number when draft.value is! num => edit.invalidNumber,
      JsonNodeKind.boolean when draft.value is! bool => edit.errorInvalidValue,
      _ => null,
    };
  }

  /// Combines a draft's key, type, and value changes into one atomic batch.
  List<JsonEdit> _draftEdits(JsonNode node, JsonTreeEditDraft draft) {
    final edits = <JsonEdit>[];
    if (node.key != null &&
        draft.key != null &&
        draft.key != node.key &&
        _canEditAction(node, JsonTreeEditAction.editKey)) {
      edits.add(JsonRenameKeyEdit(targetId: node.id, newKey: draft.key!));
    }
    final valueEditable = _canEditAction(node, JsonTreeEditAction.editValue);
    final value = _draftJsonValue(draft);
    if (_canEditAction(node, JsonTreeEditAction.changeType) &&
        draft.kind != node.kind) {
      edits.add(
        JsonChangeTypeEdit(
          targetId: node.id,
          newKind: draft.kind,
          initialValue: valueEditable ? value : null,
        ),
      );
    } else if (valueEditable && !node.isCollection && value != node.value) {
      edits.add(JsonSetValueEdit(targetId: node.id, value: value));
    }
    return edits;
  }

  /// Dry-run validation for the modal editor.
  String? _validateEditorDraft(
    JsonTreeEditDraft draft, {
    required JsonNode? node,
    required JsonNode? parent,
    int? index,
  }) {
    final local = _localDraftError(draft);
    if (local != null) return local;
    final JsonEdit edit;
    if (node == null) {
      if (parent == null) return _strings.edit.errorInvalidParent;
      edit = JsonInsertEdit(
        parentId: parent.id,
        value: _draftJsonValue(draft),
        key: _isObjectLikeForEdit(parent) ? draft.key : null,
        index: index,
      );
    } else {
      final edits = _draftEdits(node, draft);
      if (edits.isEmpty) return null;
      edit = JsonBatchEdit(edits);
    }
    final result = controller.validateEdit(edit);
    return result.isValid ? null : _validationMessage(result);
  }

  /// Applies the modal editor draft as one undo step.
  ({JsonNodeId? id, String? error}) _submitEditorDraft(
    JsonTreeEditDraft draft, {
    required JsonNode? node,
    required JsonNode? parent,
    int? index,
  }) {
    final local = _localDraftError(draft);
    if (local != null) return (id: null, error: local);
    final JsonEditResult result;
    if (node == null) {
      if (parent == null) {
        return (id: null, error: _strings.edit.errorInvalidParent);
      }
      result = controller.insert(
        parent.id,
        _draftJsonValue(draft),
        key: _isObjectLikeForEdit(parent) ? draft.key : null,
        index: index,
      );
    } else {
      final edits = _draftEdits(node, draft);
      if (edits.isEmpty) return (id: node.id, error: null);
      result = controller.applyEdits(edits);
    }
    if (!result.applied) {
      widget.onEditRejected?.call(result);
      return (id: null, error: _validationMessage(result.validation));
    }
    _reportStatus(_strings.edit.updatedAnnouncement);
    return (id: result.affectedNodeId ?? node?.id, error: null);
  }

  /// Schema `enum` values from an already-resolved schema, or `null`.
  List<Object?>? _schemaEnumValues(Object? schema) {
    if (schema is Map && schema['enum'] is List) {
      return List<Object?>.from(schema['enum'] as List);
    }
    return null;
  }

  JsonNodeKind _kindOfSchemaValue(Object? value) => switch (value) {
    String() => JsonNodeKind.string,
    num() => JsonNodeKind.number,
    bool() => JsonNodeKind.boolean,
    Map() => JsonNodeKind.object,
    List() => JsonNodeKind.array,
    _ => JsonNodeKind.nullValue,
  };

  /// Required-property hints for inserting into object-like [parent]:
  /// schema-required keys that are not present yet, with seeded defaults.
  List<JsonTreeRequiredHint> _requiredHintsFor(JsonNode parent) {
    final schema = controller.schemaForNode(parent);
    if (schema is! Map) return const [];
    final required = schema['required'];
    if (required is! List) return const [];
    final existing = {
      for (final child in controller.document.childrenOf(parent)) child.key,
    };
    return [
      for (final entry in required)
        if (entry is String && !existing.contains(entry))
          _requiredHintFor(schema, entry),
    ];
  }

  JsonTreeRequiredHint _requiredHintFor(
    Map<dynamic, dynamic> parentSchema,
    String key,
  ) {
    final propSchema = propertySchemaForKey(
      parentSchema,
      key,
      controller.schema,
    );
    if (propSchema is Map) {
      final enumValues = propSchema['enum'];
      if (enumValues is List && enumValues.isNotEmpty) {
        final value = enumValues.first;
        return (key: key, kind: _kindOfSchemaValue(value), value: value);
      }
      String? typeName;
      final type = propSchema['type'];
      if (type is String) {
        typeName = type;
      } else if (type is List) {
        for (final candidate in type) {
          if (candidate is String) {
            typeName = candidate;
            break;
          }
        }
      }
      switch (typeName) {
        case 'number':
        case 'integer':
          return (key: key, kind: JsonNodeKind.number, value: 0);
        case 'boolean':
          return (key: key, kind: JsonNodeKind.boolean, value: false);
        case 'object':
          return (key: key, kind: JsonNodeKind.object, value: null);
        case 'array':
          return (key: key, kind: JsonNodeKind.array, value: null);
        case 'null':
          return (key: key, kind: JsonNodeKind.nullValue, value: null);
      }
    }
    return (key: key, kind: JsonNodeKind.string, value: '');
  }

  /// Opens the modal node editor and focuses the result after it closes.
  Future<void> _openNodeEditor({
    required JsonNode? node,
    required JsonNode? parent,
    int? index,
    String? suggestedKey,
    JsonTreeEditField field = JsonTreeEditField.value,
    required bool bottomSheet,
  }) async {
    if (widget.readOnly) return;
    final target = node;
    final initial = target == null
        ? JsonTreeEditDraft(
            key: suggestedKey,
            kind: JsonNodeKind.string,
            value: '',
          )
        : _draftForNode(target);
    final showKeyField = target == null
        ? _isObjectLikeForEdit(parent)
        : target.key != null && _isObjectLikeForEdit(parent);
    // Schema-assisted editing: enum suggestions for the value being edited
    // and required-property hints when inserting into an object.
    List<Object?>? enumValues;
    if (target != null) {
      enumValues = _schemaEnumValues(controller.schemaForNode(target));
    } else if (parent != null) {
      if (_isObjectLikeForEdit(parent) && suggestedKey != null) {
        enumValues = _schemaEnumValues(
          propertySchemaForKey(
            controller.schemaForNode(parent),
            suggestedKey,
            controller.schema,
          ),
        );
      } else if (parent.isArray || parent.hasNestedJson) {
        for (final sibling in controller.document.childrenOf(parent)) {
          enumValues = _schemaEnumValues(controller.schemaForNode(sibling));
          break;
        }
      }
    }
    final requiredHints =
        target == null && parent != null && _isObjectLikeForEdit(parent)
        ? _requiredHintsFor(parent)
        : null;
    JsonNodeId? appliedId;
    await showJsonTreeNodeEditor(
      context: context,
      node: target,
      isNewNode: target == null,
      initial: initial,
      bottomSheet: bottomSheet,
      valueEditorBuilder: widget.valueEditorBuilder,
      showKeyField: showKeyField,
      keyEditable:
          target == null || _canEditAction(target, JsonTreeEditAction.editKey),
      typeEditable:
          target == null ||
          _canEditAction(target, JsonTreeEditAction.changeType),
      valueEditable:
          target == null ||
          _canEditAction(target, JsonTreeEditAction.editValue),
      autofocusField: field,
      enumValues: enumValues,
      requiredHints: requiredHints,
      validate: (draft) => _validateEditorDraft(
        draft,
        node: target,
        parent: parent,
        index: index,
      ),
      submit: (draft) {
        final result = _submitEditorDraft(
          draft,
          node: target,
          parent: parent,
          index: index,
        );
        if (result.error == null) appliedId = result.id;
        return result.error;
      },
      style: _style,
      strings: _strings,
    );
    if (!mounted) return;
    final id = appliedId;
    if (id != null) _focusEditedNode(id);
  }

  void _showStatus(String? message) {
    _editStatusTimer?.cancel();
    _editStatusTimer = null;
    if (!mounted) return;
    setState(() => _editStatusMessage = message);
    if (message == null) return;
    _editStatusTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _editStatusMessage = null);
    });
  }

  void _announce(String message) {
    if (!MediaQuery.supportsAnnounceOf(context)) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        Directionality.of(context),
      ),
    );
  }

  void _reportStatus(String message) {
    _showStatus(message);
    // The edit bar's live region already announces the same message when it is
    // visible; announcing again would read it twice.
    if (!widget.readOnly && widget.showEditBar) return;
    _announce(message);
  }

  /// Handles an edit outcome: reports rejections and focuses the affected row.
  void _handleEditResult(
    JsonEditResult result, {
    String? successMessage,
    JsonNodeId? focusId,
  }) {
    if (!result.applied) {
      final message = _validationMessage(result.validation);
      _reportStatus(message);
      widget.onEditRejected?.call(result);
      return;
    }
    final target = focusId ?? result.affectedNodeId;
    if (target != null) _focusEditedNode(target);
    if (successMessage != null) {
      _reportStatus(successMessage);
    } else if (_editStatusMessage != null) {
      // A new edit without its own message clears the previous status.
      _showStatus(null);
    }
  }

  void _focusEditedNode(JsonNodeId id) {
    final node = controller.document.nodeById(id);
    if (node == null) return;
    controller.expandAncestors(node);
    final index = controller.visibleIndexOf(node);
    if (index < 0) return;
    final target = controller.visibleNodes[index].id;
    // Claim the roving index synchronously so other post-frame focus
    // restoration skips its fallback, then focus once the rebuild has made
    // the target row focusable.
    setState(() {
      _activeId.value = target;
      _footerId.value = target;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _activeId.value != target) return;
      final current = controller.document.nodeById(target);
      if (current == null) return;
      final currentIndex = controller.visibleIndexOf(current);
      if (currentIndex >= 0) _focusVisibleIndex(currentIndex);
    });
  }

  void _undo() {
    if (!controller.undo()) return;
    _reportStatus(_strings.edit.undoneAnnouncement);
  }

  void _redo() {
    if (!controller.redo()) return;
    _reportStatus(_strings.edit.redoneAnnouncement);
  }

  void _markClean() {
    controller.markClean();
    setState(() {});
  }

  /// Best row to focus after removing [node], resolved before the edit.
  JsonNodeId? _removalFocusTarget(JsonNode node, JsonDocument document) {
    final parent = document.parentOf(node);
    if (parent == null) return null;
    final children = document.childrenOf(parent).toList();
    final index = children.indexWhere((child) => child.id == node.id);
    if (index >= 0) {
      if (index + 1 < children.length) return children[index + 1].id;
      if (index > 0) return children[index - 1].id;
    }
    return parent.id;
  }

  /// Keeps a removal target only when it survived, otherwise climbs to the
  /// nearest surviving ancestor (or the first visible row).
  JsonNodeId? _resolveSurvivingFocus(
    JsonNodeId? target,
    JsonNode clicked,
    JsonDocument previous,
  ) {
    if (target != null && controller.document.nodeById(target) != null) {
      return target;
    }
    var ancestor = clicked;
    while (true) {
      final parent = previous.parentOf(ancestor);
      if (parent == null) break;
      if (controller.document.nodeById(parent.id) != null) return parent.id;
      ancestor = parent;
    }
    final visible = controller.visibleNodes;
    return visible.isEmpty ? null : visible.first.id;
  }

  /// The nodes an edit acts on: the whole multi-selection when [node] is part
  /// of it, otherwise just [node].
  List<JsonNode> _editTargetsFor(JsonNode node) =>
      _isMultiSelection(node) ? controller.selectedNodes : <JsonNode>[node];

  /// Whether every node in [targets] allows [action].
  bool _canEditTargets(List<JsonNode> targets, JsonTreeEditAction action) =>
      targets.every((target) => _canEditAction(target, action));

  void _removeNode(
    JsonNode node, {
    JsonTreeEditAction permission = JsonTreeEditAction.remove,
  }) {
    final targets = _editTargetsFor(node);
    if (!_canEditTargets(targets, permission)) return;
    final previous = controller.document;
    final target = _removalFocusTarget(node, previous);
    final JsonEditResult result;
    if (targets.length > 1) {
      result = controller.applyEdits([
        for (final selected in targets) JsonRemoveEdit(targetId: selected.id),
      ]);
    } else {
      result = controller.remove(node.id);
    }
    if (!result.applied) {
      _handleEditResult(result);
      return;
    }
    _handleEditResult(
      result,
      successMessage: _strings.edit.removedAnnouncement,
      focusId: _resolveSurvivingFocus(target, node, previous),
    );
  }

  void _sortNode(
    JsonNode node, {
    required JsonSortMode mode,
    bool descending = false,
  }) {
    if (!_canEditAction(node, JsonTreeEditAction.sort)) return;
    final result = controller.sortChildren(
      node.id,
      mode: mode,
      descending: descending,
    );
    _handleEditResult(result);
  }

  void _extractNode(JsonNode node) {
    if (!_canEditAction(node, JsonTreeEditAction.extractSubtree)) return;
    final result = controller.extractSubtree(node.id);
    _handleEditResult(
      result,
      successMessage: _strings.edit.extractedAnnouncement,
    );
  }

  void _duplicateNode(JsonNode node) {
    final targets = _editTargetsFor(node);
    if (!_canEditTargets(targets, JsonTreeEditAction.duplicate)) return;
    final JsonEditResult result;
    if (targets.length > 1) {
      result = controller.applyEdits([
        for (final selected in targets)
          JsonDuplicateEdit(targetId: selected.id),
      ]);
    } else {
      result = controller.duplicate(node.id);
    }
    _handleEditResult(result);
  }

  Future<void> _cutNode(JsonNode node) async {
    final multi = _isMultiSelection(node);
    final allowed = multi
        ? _canEditSelection(JsonTreeEditAction.cut)
        : _canEditAction(node, JsonTreeEditAction.cut);
    if (!allowed) return;
    final document = controller.document;
    final cutNodes = multi ? controller.selectedNodes : <JsonNode>[node];
    final text = multi
        ? controller.encodeSelection()
        : controller.encodeNode(node);
    final entries = <JsonTreeEncodedClipboardEntry>[
      for (final cut in cutNodes)
        (key: cut.key, encodedJson: document.encodeNode(cut)),
    ];
    if (!await _writeClipboard(text, entries)) return;
    if (!mounted) return;
    _removeNode(node, permission: JsonTreeEditAction.cut);
  }

  void _copyNode(JsonNode node) {
    if (_isMultiSelection(node)) {
      _copySelection();
    } else {
      _copyValue(node);
    }
  }

  Future<void> _pasteNode(JsonNode node, {required bool inside}) async {
    if (!_canEditAction(node, JsonTreeEditAction.paste)) return;
    if (controller.isEditing) return;
    final payload = await readJsonTreeClipboard(
      maxDepth: widget.maxParseDepth,
      maxNodes: widget.maxParseNodes,
    );
    if (!mounted || payload == null) return;
    final limitError = payload.errorCode;
    if (limitError != null) {
      // The clipboard holds valid JSON that is too large for this tree:
      // report the limit instead of pasting the whole blob as one string.
      final rejected = JsonEditResult(
        document: controller.document,
        edit: JsonInsertEdit(parentId: node.id, value: null),
        validation: JsonEditValidationResult.invalid(
          _strings.edit.errorMessage(limitError),
          code: limitError,
          source: JsonEditValidationSource.builtIn,
        ),
      );
      _reportStatus(_validationMessage(rejected.validation));
      widget.onEditRejected?.call(rejected);
      return;
    }
    if (payload.entries.isEmpty) return;
    final target = _insertionTarget(node, inside: inside);
    if (target == null) return;
    final collection = target.collection;
    final usedKeys = <String>{
      for (final child in controller.document.childrenOf(collection))
        if (child.key != null) child.key!,
    };
    final edits = <JsonEdit>[];
    var index = target.index;
    for (final entry in payload.entries) {
      String? key;
      if (collection.isObject) {
        key = entry.key == null
            ? _uniqueGeneratedKey(usedKeys, 'key')
            : _uniquePreservedKey(usedKeys, entry.key!);
        usedKeys.add(key);
      }
      edits.add(
        JsonInsertEdit(
          parentId: collection.id,
          value: entry.value,
          key: key,
          // Paste keeps its established placement: arrays at the resolved
          // index, objects appended.
          index: collection.isArray ? index : null,
        ),
      );
      if (index != null) index++;
    }
    final result = controller.applyEdits(edits);
    _handleEditResult(result, successMessage: _strings.edit.pastedAnnouncement);
    if (!result.applied ||
        payload.fromMemo ||
        payload.entries.length != 1 ||
        !collection.isObject) {
      return;
    }
    final pastedId = result.affectedNodeId;
    if (pastedId == null) return;
    final pasted = controller.document.nodeById(pastedId);
    if (pasted == null) return;
    if (!_canEditAction(pasted, JsonTreeEditAction.editKey)) return;
    if (_presentationFor(pasted, JsonTreeEditField.key) !=
        _NodeEditorPresentation.inline) {
      return;
    }
    controller.beginEdit(pastedId, field: JsonTreeEditField.key);
  }

  /// Resolves the collection and optional child position for an insert.
  ///
  /// Both object and array parents honor the resolved position: object
  /// properties are spliced at that exact child index, and `null` appends.
  ({JsonNode collection, int? index})? _insertionTarget(
    JsonNode node, {
    bool inside = false,
    bool before = false,
  }) {
    if (node.isClosingBracket) {
      final collection = controller.document.parentOf(node);
      if (collection == null || !collection.isCollection) return null;
      return (collection: collection, index: null);
    }
    if (inside || node.depth == 0) {
      if (!node.isCollection) return null;
      return (collection: node, index: null);
    }
    final parent = controller.document.parentOf(node);
    if (parent == null || !parent.isCollection) return null;
    final childIndex = node.arrayIndex ?? _childIndexIn(parent, node);
    return (collection: parent, index: before ? childIndex : childIndex + 1);
  }

  /// Position of [child] among [parent]'s children.
  int _childIndexIn(JsonNode parent, JsonNode child) {
    var index = 0;
    for (final candidate in controller.document.childrenOf(parent)) {
      if (candidate.id == child.id) return index;
      index++;
    }
    return parent.childCount;
  }

  String _uniqueChildKey(JsonNode parent, String base) {
    final used = <String?>{
      for (final child in controller.document.childrenOf(parent)) child.key,
    };
    if (!used.contains(base)) return base;
    var suffix = 2;
    while (used.contains('${base}_$suffix')) {
      suffix++;
    }
    return '${base}_$suffix';
  }

  /// Collision-free property name for a new child of [collection].
  ///
  /// Inserting inside a collection always suggests `key` (never the
  /// collection's own name), while inserting a sibling reuses the target's key
  /// as the base.
  String _suggestedInsertKey(
    JsonNode collection,
    JsonNode node, {
    required bool inside,
  }) {
    if (!inside && !node.isClosingBracket) {
      return _uniqueChildKey(collection, node.key ?? 'key');
    }
    final used = <String>{
      for (final child in controller.document.childrenOf(collection))
        if (child.key != null) child.key!,
    };
    return _uniqueGeneratedKey(used, 'key');
  }

  /// A collision-free name for a pasted object property that already had
  /// [key]: `key`, `key_copy`, `key_copy2`, ...
  String _uniquePreservedKey(Set<String> used, String key) {
    if (!used.contains(key)) return key;
    final base = '${key}_copy';
    if (!used.contains(base)) return base;
    var suffix = 2;
    while (used.contains('$base$suffix')) {
      suffix++;
    }
    return '$base$suffix';
  }

  /// A collision-free name for a pasted value without a key:
  /// [base], `base2`, `base3`, ...
  String _uniqueGeneratedKey(Set<String> used, String base) {
    if (!used.contains(base)) return base;
    var suffix = 2;
    while (used.contains('$base$suffix')) {
      suffix++;
    }
    return '$base$suffix';
  }

  /// Inserts a node, either through a provisional inline row or the modal
  /// editor.
  ///
  /// The provisional path makes the row visible immediately but records
  /// nothing in history or dirty state until the editor commits (Enter), and
  /// disappears without a trace when it is cancelled (Escape). The modal path
  /// leaves the document untouched until Save.
  void _insertNode(
    JsonNode node, {
    bool inside = false,
    bool before = false,
    bool forceModal = false,
    bool forceBottomSheet = false,
    PointerDeviceKind? kind,
  }) {
    final action = inside
        ? JsonTreeEditAction.insertInside
        : (before
              ? JsonTreeEditAction.insertBefore
              : JsonTreeEditAction.insertAfter);
    if (!_canEditAction(node, action)) return;
    final target = _insertionTarget(node, inside: inside, before: before);
    if (target == null) return;
    final key = target.collection.isObject
        ? _suggestedInsertKey(target.collection, node, inside: inside)
        : null;
    final modal =
        forceModal ||
        forceBottomSheet ||
        widget.editorPresentation == JsonTreeEditorPresentation.modal ||
        _isNarrowViewport ||
        _isTouchKind(kind);
    if (modal) {
      unawaited(
        _openNodeEditor(
          node: null,
          parent: target.collection,
          index: target.index,
          suggestedKey: key,
          bottomSheet:
              forceBottomSheet || _isNarrowViewport || _isTouchKind(kind),
        ),
      );
      return;
    }
    final result = _controller.beginProvisionalInsert(
      JsonInsertEdit(
        parentId: target.collection.id,
        value: null,
        key: key,
        index: target.index,
      ),
    );
    if (!result.applied) {
      _handleEditResult(result);
      return;
    }
    final insertedId = result.affectedNodeId;
    final inserted = insertedId == null
        ? null
        : _controller.document.nodeById(insertedId);
    if (inserted == null) return;
    _controller.beginEdit(
      inserted.id,
      field: target.collection.isObject
          ? JsonTreeEditField.key
          : JsonTreeEditField.value,
    );
  }

  void _changeType(JsonNode node, JsonNodeKind kind) {
    if (!_canEditAction(node, JsonTreeEditAction.changeType)) return;
    if (node.kind == kind) return;
    final result = controller.changeType(
      node.id,
      kind,
      initialValue: _conversionValue(node, kind),
    );
    _handleEditResult(
      result,
      successMessage: _strings.edit.updatedAnnouncement,
    );
  }

  /// Smart value kept when [node] changes to [kind].
  Object? _conversionValue(JsonNode node, JsonNodeKind kind) {
    final value = node.value;
    return switch (kind) {
      JsonNodeKind.string =>
        node.isCollection || node.isCircularReference
            ? controller.encodeNode(node)
            : (value == null ? 'null' : '$value'),
      JsonNodeKind.number => switch (value) {
        num number => number,
        String text => num.tryParse(text) ?? 0,
        bool flag => flag ? 1 : 0,
        _ => 0,
      },
      JsonNodeKind.boolean => switch (value) {
        bool flag => flag,
        String text => text == 'true',
        num number => number != 0,
        _ => false,
      },
      JsonNodeKind.nullValue => null,
      JsonNodeKind.object => <String, Object?>{},
      JsonNodeKind.array => <Object?>[],
      JsonNodeKind.circularReference || JsonNodeKind.closingBracket => null,
    };
  }

  void _toggleBoolean(JsonNode node) {
    if (node.kind != JsonNodeKind.boolean) return;
    if (!_canEditAction(node, JsonTreeEditAction.editValue)) return;
    final result = controller.setValue(node.id, !(node.value as bool));
    _handleEditResult(
      result,
      successMessage: _strings.edit.updatedAnnouncement,
    );
  }

  // ---------------------------------------------------------------------
  // Inline edit session
  // ---------------------------------------------------------------------

  /// Schedules a rebuild, deferring it when a build is already in progress.
  void _requestRebuild() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  /// Reacts to [JsonTreeController.editingTarget] changes.
  ///
  /// A new target starts (or restarts) the single session; a cleared target
  /// tears it down unless this state itself is ending it.
  void _onEditingChanged() {
    final target = _controller.editingTarget;
    if (target == null) {
      if (_endingInlineSession || _inlineNodeId == null) return;
      _inlineValidationTimer?.cancel();
      _inlineValidationTimer = null;
      _inlineNodeId = null;
      _inlineError = null;
      _inlineProvisional = false;
      _inlineDirty = false;
      _requestRebuild();
      return;
    }
    if (target.nodeId == _inlineNodeId && target.field == _inlineField) {
      return;
    }
    _startInlineSession(target);
  }

  /// Whether [field] of [node] cannot be represented by the single-line
  /// inline field and must open the modal editor instead.
  bool _needsModalEditor(JsonNode node, JsonTreeEditField field) {
    if (field != JsonTreeEditField.value) return false;
    if (node.isCollection) return true;
    if (node.kind != JsonNodeKind.string) return false;
    final text = node.value is String ? node.value as String : '';
    return text.contains('\n') ||
        text.contains('\r') ||
        text.length > kMaxInlineEditChars;
  }

  /// Initializes the session for [target] and focuses the inline field.
  ///
  /// Read-only trees never start a session, and targets the single-line field
  /// cannot represent (multiline or very long strings, collection values) are
  /// redirected to the modal editor so no text is ever truncated.
  void _startInlineSession(JsonTreeEditingTarget target) {
    if (widget.readOnly) {
      _controller.cancelEdit();
      return;
    }
    final node = _controller.document.nodeById(target.nodeId);
    if (node == null) {
      _controller.cancelEdit();
      return;
    }
    if (_needsModalEditor(node, target.field)) {
      // A collection has no inline value field; prefer its key when it has
      // one, otherwise the modal still exposes type changes.
      final field = node.isCollection && node.key != null
          ? JsonTreeEditField.key
          : target.field;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _controller.editingTarget != target) return;
        _controller.cancelEdit();
        _beginEdit(node, field, forceModal: true);
      });
      // addPostFrameCallback alone does not request a frame; make sure the
      // redirect runs even when beginEdit came from outside a frame.
      SchedulerBinding.instance.ensureVisualUpdate();
      return;
    }
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _inlineNodeId = node.id;
    _inlineField = target.field;
    _inlineProvisional = _controller.provisionalNodeId == node.id;
    _inlineDirty = false;
    _draftKey = node.key ?? '';
    _draftValue = _initialDraftValue(node);
    _initialValueText = _draftValue;
    _inlineError = null;
    _syncInlineText(selectAll: true);
    _controller.revealNode(node);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inlineNodeId != node.id) return;
      if (_inlineFocus.canRequestFocus) _inlineFocus.requestFocus();
    });
    _requestRebuild();
  }

  /// Clears the local session without touching the controller.
  ///
  /// Used when the tree switches to another controller or is disposed.
  /// [clearText] can be disabled when the shared text controller is still
  /// attached to a mounted field (for example mid-build), so its listeners are
  /// not notified during a build.
  void _resetInlineSession({bool clearText = true}) {
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _inlineNodeId = null;
    _inlineField = JsonTreeEditField.value;
    _inlineProvisional = false;
    _inlineDirty = false;
    _draftKey = '';
    _draftValue = '';
    _initialValueText = '';
    _inlineError = null;
    if (clearText) _inlineText.clear();
  }

  /// Initial draft text for [node].
  String _initialDraftValue(JsonNode node) {
    if (_inlineProvisional) return '';
    switch (node.kind) {
      case JsonNodeKind.string:
        return node.value as String;
      case JsonNodeKind.number:
      case JsonNodeKind.boolean:
        return '${node.value}';
      case JsonNodeKind.nullValue:
        // Empty so the placeholder hint is visible; committing an unchanged
        // draft keeps the node as null.
        return '';
      case JsonNodeKind.circularReference:
      case JsonNodeKind.closingBracket:
        return '';
      case JsonNodeKind.object:
      case JsonNodeKind.array:
        return _controller.encodeNode(node);
    }
  }

  /// Loads the active draft into the shared text controller.
  void _syncInlineText({bool selectAll = false}) {
    final text = _inlineField == JsonTreeEditField.key
        ? _draftKey
        : _draftValue;
    _inlineText.value = TextEditingValue(
      text: text,
      selection: selectAll
          ? TextSelection(baseOffset: 0, extentOffset: text.length)
          : TextSelection.collapsed(offset: text.length),
    );
  }

  /// The node of the active session, or `null` once it disappeared.
  JsonNode? _nodeForInlineSession() {
    final id = _inlineNodeId;
    return id == null ? null : _controller.document.nodeById(id);
  }

  /// Handles every text change: update the draft, check it locally, then
  /// debounce the dry-run validation that catches duplicate keys and custom
  /// validator rejections.
  void _onInlineChanged(String text) {
    if (_inlineNodeId == null) return;
    _inlineDirty = true;
    if (_inlineField == JsonTreeEditField.key) {
      _draftKey = text;
    } else {
      _draftValue = text;
    }
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    final local = _localInlineError();
    setState(() => _inlineError = local);
    if (local != null) return;
    _inlineValidationTimer = Timer(
      const Duration(milliseconds: 150),
      _validateInlineDraft,
    );
  }

  /// Local parse check run on every keystroke.
  String? _localInlineError() {
    if (_inlineField != JsonTreeEditField.value) return null;
    final parsed = parseJsonTreeInlineValue(
      text: _draftValue,
      node: _nodeForInlineSession(),
      typing: widget.valueTyping,
      strings: _strings,
      alwaysInfer: _inlineProvisional,
    );
    return parsed.error;
  }

  /// The edit the active draft would produce, or `null` when nothing changed.
  JsonEdit? _pendingInlineEdit(JsonNode node) {
    if (_inlineField == JsonTreeEditField.key) {
      if (node.key == null || _draftKey == node.key) return null;
      return JsonRenameKeyEdit(targetId: node.id, newKey: _draftKey);
    }
    final parsed = parseJsonTreeInlineValue(
      text: _draftValue,
      node: node,
      typing: widget.valueTyping,
      strings: _strings,
      alwaysInfer: _inlineProvisional,
    );
    if (!parsed.isValid) return null;
    if (_draftValue == _initialValueText) return null;
    if (parsed.value == node.value) return null;
    return JsonSetValueEdit(targetId: node.id, value: parsed.value);
  }

  /// Debounced dry-run validation of the active draft.
  void _validateInlineDraft() {
    _inlineValidationTimer = null;
    if (!mounted) return;
    final node = _nodeForInlineSession();
    if (node == null) return;
    // A local parse error is authoritative and must not be cleared here.
    final local = _localInlineError();
    if (local != null) {
      if (_inlineError != local) setState(() => _inlineError = local);
      return;
    }
    final edit = _pendingInlineEdit(node);
    if (edit == null) {
      if (_inlineError != null) setState(() => _inlineError = null);
      return;
    }
    final result = _controller.validateEdit(edit);
    if (!mounted || _inlineNodeId != node.id) return;
    setState(() {
      _inlineError = result.isValid ? null : _validationMessage(result);
    });
  }

  /// Dry-run validation of the key draft, for Tab and commit.
  String? _keyValidationError(JsonNode node) {
    if (node.key == null || _draftKey == node.key) return null;
    final result = _controller.validateEdit(
      JsonRenameKeyEdit(targetId: node.id, newKey: _draftKey),
    );
    return result.isValid ? null : _validationMessage(result);
  }

  /// Localized message for a rejected validation.
  String _validationMessage(JsonEditValidationResult validation) {
    if (validation.source == JsonEditValidationSource.validator) {
      return validation.message ?? _strings.edit.errorRejectedByValidator;
    }
    return _strings.edit.errorMessage(
      validation.code ?? JsonEditErrorCode.rejectedByValidator,
    );
  }

  void _showInlineError(String message) {
    if (!mounted) return;
    setState(() => _inlineError = message);
  }

  /// Commits key and value drafts as one atomic edit (or one provisional
  /// insert commit).
  void _commitInlineSession({bool focusResult = true}) {
    if (_endingInlineSession) return;
    if (_inlineNodeId == null) return;
    final node = _nodeForInlineSession();
    if (node == null) {
      _finishInlineSession();
      return;
    }

    final edits = <JsonEdit>[];
    if (node.key != null && _draftKey != node.key) {
      final keyError = _keyValidationError(node);
      if (keyError != null) {
        _showInlineError(keyError);
        return;
      }
      edits.add(JsonRenameKeyEdit(targetId: node.id, newKey: _draftKey));
    }

    if (!node.isCollection || _inlineProvisional) {
      final parsed = parseJsonTreeInlineValue(
        text: _draftValue,
        node: node,
        typing: widget.valueTyping,
        strings: _strings,
        alwaysInfer: _inlineProvisional,
      );
      if (!parsed.isValid) {
        _showInlineError(parsed.error!);
        return;
      }
      final changed =
          _draftValue != _initialValueText && parsed.value != node.value;
      if (changed) {
        final validation = _controller.validateEdit(
          JsonSetValueEdit(targetId: node.id, value: parsed.value),
        );
        if (!validation.isValid) {
          _showInlineError(_validationMessage(validation));
          return;
        }
        edits.add(JsonSetValueEdit(targetId: node.id, value: parsed.value));
      }
    }

    if (edits.isEmpty) {
      if (_inlineProvisional) {
        _commitProvisional(const [], focusResult: focusResult);
      } else {
        _finishInlineSession();
      }
      return;
    }
    if (_inlineProvisional) {
      _commitProvisional(edits, focusResult: focusResult);
      return;
    }
    final result = edits.length == 1
        ? _controller.applyEdit(edits.single)
        : _controller.applyEdits(edits);
    if (!result.applied) {
      _showInlineError(_validationMessage(result.validation));
      widget.onEditRejected?.call(result);
      return;
    }
    _finishInlineSession(restoreFocus: false);
    _reportCommitted(result, focusResult: focusResult);
  }

  /// Commits the provisional row together with [edits] as one undo step.
  void _commitProvisional(List<JsonEdit> edits, {bool focusResult = true}) {
    final result = _controller.commitProvisionalInsert(edits);
    if (!result.applied) {
      _showInlineError(_validationMessage(result.validation));
      widget.onEditRejected?.call(result);
      return;
    }
    _finishInlineSession(restoreFocus: false);
    _reportCommitted(result, focusResult: focusResult);
  }

  /// Reports a committed inline edit, optionally moving focus to its node.
  void _reportCommitted(JsonEditResult result, {required bool focusResult}) {
    if (focusResult) {
      _handleEditResult(
        result,
        successMessage: _strings.edit.updatedAnnouncement,
      );
    } else {
      _reportStatus(_strings.edit.updatedAnnouncement);
    }
  }

  /// Ends the session, discarding an uncommitted provisional insert.
  void _finishInlineSession({bool restoreFocus = true}) {
    _endingInlineSession = true;
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _inlineNodeId = null;
    _inlineError = null;
    _inlineProvisional = false;
    _inlineDirty = false;
    _controller.cancelEdit();
    _endingInlineSession = false;
    if (mounted) setState(() {});
    if (restoreFocus) _restoreTreeFocus();
  }

  KeyEventResult _onInlineKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.tab) {
      return _onInlineTab(shift: HardwareKeyboard.instance.isShiftPressed);
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      // Enter may only confirm an IME composition here; committing now would
      // cut a CJK candidate in half.
      final composing = _inlineText.value.composing;
      if (composing.isValid && !composing.isCollapsed) {
        return KeyEventResult.ignored;
      }
      _commitInlineSession();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _finishInlineSession();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Tab moves key → value without committing; Shift+Tab moves back.
  ///
  /// Tab from the value field (or from a key that has no value editor) commits.
  KeyEventResult _onInlineTab({required bool shift}) {
    final node = _nodeForInlineSession();
    if (shift) {
      if (_inlineField == JsonTreeEditField.value &&
          node != null &&
          node.key != null) {
        _switchInlineField(JsonTreeEditField.key);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (_inlineField == JsonTreeEditField.key) {
      if (node == null) return KeyEventResult.handled;
      final error = _keyValidationError(node);
      if (error != null) {
        _showInlineError(error);
        return KeyEventResult.handled;
      }
      if (_canEditValueInline(node)) {
        _switchInlineField(JsonTreeEditField.value);
        return KeyEventResult.handled;
      }
    }
    _commitInlineSession();
    return KeyEventResult.handled;
  }

  /// Whether [node] exposes a value field in the inline editor.
  bool _canEditValueInline(JsonNode node) =>
      _inlineProvisional || !node.isCollection;

  void _switchInlineField(JsonTreeEditField field) {
    if (_inlineField == field) return;
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _inlineField = field;
    _inlineError = null;
    _syncInlineText();
    setState(() {});
  }

  /// Whether the app is not in the foreground (for example while the user
  /// Alt-Tabs away).
  ///
  /// Focus loss in that state must never commit or discard the inline draft;
  /// the session resumes when the window comes back.
  bool get _appIsInactive {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle != null && lifecycle != AppLifecycleState.resumed;
  }

  /// Handles focus leaving the inline field.
  ///
  /// Deferred one frame so a field switch (which reparents the same text field)
  /// never looks like a blur. On a real blur a valid draft commits and an
  /// invalid one is discarded with an announcement, so focus is never trapped.
  /// Blur caused by window deactivation is ignored entirely.
  void _onInlineFocusChanged() {
    if (_inlineFocus.hasFocus) return;
    if (_endingInlineSession || _inlineNodeId == null) return;
    if (_appIsInactive) return;
    final nodeId = _inlineNodeId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inlineNodeId != nodeId) return;
      if (_inlineFocus.hasFocus) return;
      // The enum dropdown menu owns focus while open; the field is
      // refocused when it closes, so do not commit on this blur.
      if (_inlineEnumMenuOpen) return;
      if (_appIsInactive) return;
      _handleInlineBlur();
    });
  }

  void _handleInlineBlur() {
    if (_inlineProvisional && !_inlineDirty) {
      // An untouched placeholder insert disappears without an undo entry or a
      // dirty flag; only explicit Enter commits it.
      _finishInlineSession(restoreFocus: false);
      return;
    }
    final node = _nodeForInlineSession();
    final error =
        _inlineError ??
        _localInlineError() ??
        (node == null ? null : _keyValidationError(node));
    if (error == null) {
      // The pointer already moved focus elsewhere (for example into a context
      // menu), so committing must not pull focus back to the row.
      _commitInlineSession(focusResult: false);
      return;
    }
    _announce(error);
    _finishInlineSession(restoreFocus: false);
  }

  bool get _isApplePlatform {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
  }

  SingleActivator _platformShortcut(
    LogicalKeyboardKey key, {
    bool shift = false,
  }) {
    final apple = _isApplePlatform;
    return SingleActivator(key, meta: apple, control: !apple, shift: shift);
  }

  /// Whether an edit session can start for [field] of [node].
  bool _canBeginEdit(JsonNode node, JsonTreeEditField field) {
    if (widget.readOnly) return false;
    final canEditKey =
        node.key != null && _canEditAction(node, JsonTreeEditAction.editKey);
    if (field == JsonTreeEditField.key) return canEditKey;
    if (node.isCollection) {
      return canEditKey || _canEditAction(node, JsonTreeEditAction.changeType);
    }
    return _canEditAction(node, JsonTreeEditAction.editValue) ||
        _canEditAction(node, JsonTreeEditAction.changeType) ||
        canEditKey;
  }

  /// Editing shortcuts for the focused row.
  ///
  /// Returns [KeyEventResult.ignored] while an inline editor is active so a
  /// `TextField` keeps every key, and for every shortcut whose action is not
  /// allowed so a key that does nothing is never swallowed.
  KeyEventResult _onEditKey(JsonNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (controller.isEditing) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final ctrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    final shift = keyboard.isShiftPressed;

    if (key == LogicalKeyboardKey.enter && keyboard.isAltPressed) {
      final field = _defaultEditField(node);
      if (!_canBeginEdit(node, field)) return KeyEventResult.ignored;
      _beginEdit(node, field, forceModal: true);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyZ) {
      if (shift ? !controller.canRedo : !controller.canUndo) {
        return KeyEventResult.ignored;
      }
      shift ? _redo() : _undo();
      return KeyEventResult.handled;
    }
    if (!_isApplePlatform &&
        keyboard.isControlPressed &&
        key == LogicalKeyboardKey.keyY) {
      if (!controller.canRedo) return KeyEventResult.ignored;
      _redo();
      return KeyEventResult.handled;
    }
    final targets = _editTargetsFor(node);
    if (key == LogicalKeyboardKey.delete ||
        (_isApplePlatform && !ctrl && key == LogicalKeyboardKey.backspace)) {
      if (!_canEditTargets(targets, JsonTreeEditAction.remove)) {
        return KeyEventResult.ignored;
      }
      _removeNode(node);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyD) {
      if (!_canEditTargets(targets, JsonTreeEditAction.duplicate)) {
        return KeyEventResult.ignored;
      }
      _duplicateNode(node);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyX) {
      if (!_canEditTargets(targets, JsonTreeEditAction.cut)) {
        return KeyEventResult.ignored;
      }
      unawaited(_cutNode(node));
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyV) {
      if (!_canEditAction(node, JsonTreeEditAction.paste)) {
        return KeyEventResult.ignored;
      }
      unawaited(_pasteNode(node, inside: false));
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.enter) {
      final action = shift
          ? JsonTreeEditAction.insertBefore
          : JsonTreeEditAction.insertAfter;
      if (!_canEditAction(node, action)) return KeyEventResult.ignored;
      shift ? _insertNode(node, before: true) : _insertNode(node);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.insert) {
      if (!_canEditAction(node, JsonTreeEditAction.insertAfter)) {
        return KeyEventResult.ignored;
      }
      _insertNode(node);
      return KeyEventResult.handled;
    }
    if (!ctrl &&
        !shift &&
        key == LogicalKeyboardKey.space &&
        node.kind == JsonNodeKind.boolean) {
      if (!_canEditAction(node, JsonTreeEditAction.editValue)) {
        return KeyEventResult.ignored;
      }
      _toggleBoolean(node);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------------
  // Context menu
  // ---------------------------------------------------------------------

  JsonTreeRowData _rowDataFor(JsonNode node) {
    final isSelected = controller.isSelected(node);
    return JsonTreeRowData(
      node: node,
      isExpanded: controller.isExpanded(node),
      isCurrentMatch: false,
      isSelected: isSelected,
      isPartiallySelected: !isSelected && controller.isPartiallySelected(node),
      hasKeyboardFocus: _activeId.value == node.id,
      isHovered: false,
      hasSearchQuery: controller.hasSearchQuery,
      searchRegExp: controller.searchRegExp,
      matchColor:
          _style.palette.matchFill ??
          Theme.of(context).colorScheme.primaryContainer,
      matchTextColor: _style.palette.matchText,
      style: _style,
      strings: _strings,
    );
  }

  List<JsonTreeContextMenuItem> _menuItemsFor(JsonNode node) {
    // The default menu already includes the edit entries when editable, so a
    // host builder returning `const []` suppresses the whole menu and `null`
    // falls back to everything.
    final defaults = <JsonTreeContextMenuItem>[
      if (!widget.readOnly) ..._editMenuItems(node),
      ..._viewerMenuItems(node),
    ];
    return widget.contextMenuBuilder?.call(
          context,
          node,
          _rowDataFor(node),
          defaults,
        ) ??
        defaults;
  }

  List<Widget> _menuChildren() => [
    for (final item in _menuItems) _menuWidgetFor(item),
  ];

  MenuStyle _contextMenuStyle(BuildContext context, {bool isSubmenu = false}) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = _style.palette.foreground ?? _style.palette.bracket;
    return MenuStyle(
      backgroundColor: WidgetStatePropertyAll(
        _style.palette.background ?? scheme.surface,
      ),
      elevation: const WidgetStatePropertyAll(2),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 4)),
      minimumSize: const WidgetStatePropertyAll(Size.zero),
      maximumSize: WidgetStatePropertyAll(
        Size(360, math.max(0, MediaQuery.sizeOf(context).height - 32)),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_style.metrics.borderRadius),
          side: BorderSide(color: foreground.withValues(alpha: 0.16)),
        ),
      ),
      alignment: isSubmenu ? null : AlignmentDirectional.topStart,
    );
  }

  Widget _menuWidgetFor(JsonTreeContextMenuItem item) {
    final foreground = _style.palette.foreground ?? _style.palette.bracket;
    if (item.isDivider) {
      return Divider(
        height: 1,
        thickness: 1,
        color: foreground.withValues(alpha: 0.12),
      );
    }
    final chrome = JsonTreeChromeMetrics.from(_style.metrics);
    final scheme = Theme.of(context).colorScheme;
    final color = item.isDestructive
        ? (_style.palette.error ?? scheme.error)
        : foreground;
    final hover = (_style.palette.matchFill ?? scheme.primaryContainer)
        .withValues(alpha: 0.3);
    final buttonStyle = ButtonStyle(
      foregroundColor: WidgetStatePropertyAll(color),
      iconColor: WidgetStatePropertyAll(color),
      textStyle: WidgetStatePropertyAll(TextStyle(fontSize: chrome.fontSize)),
      minimumSize: WidgetStatePropertyAll(
        Size(160, _style.metrics.menuItemHeight),
      ),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: chrome.menuHorizontalPadding),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      overlayColor: WidgetStatePropertyAll(hover),
    );
    final leading = item.icon == null
        ? null
        : Icon(item.icon, size: chrome.menuIconSize);
    final child = Text(
      item.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    if (item.children.isNotEmpty) {
      return SubmenuButton(
        menuStyle: _contextMenuStyle(context, isSubmenu: true),
        alignmentOffset: const Offset(2, 0),
        style: buttonStyle,
        leadingIcon: leading,
        menuChildren: [
          for (final childItem in item.children) _menuWidgetFor(childItem),
        ],
        child: child,
      );
    }
    final shortcut = item.shortcut;
    return MenuItemButton(
      onPressed: item.enabled ? item.onSelected : null,
      style: buttonStyle,
      leadingIcon: leading,
      shortcut: shortcut is MenuSerializableShortcut ? shortcut : null,
      child: child,
    );
  }

  List<JsonTreeContextMenuItem> _editMenuItems(JsonNode node) {
    final strings = _strings;
    final edit = strings.edit;
    final icons = _style.icons;
    final multi = _isMultiSelection(node);
    final count = controller.selectionCount;
    final items = <JsonTreeContextMenuItem>[];

    void addDividerIfNeeded() {
      if (items.isEmpty || items.last.isDivider) return;
      items.add(const JsonTreeContextMenuItem.divider());
    }

    if (!multi && !node.isClosingBracket) {
      if (_canEditAction(node, JsonTreeEditAction.editKey)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.editKey,
            icon: icons.edit,
            shortcut: const SingleActivator(LogicalKeyboardKey.f2),
            onSelected: () => _beginEdit(node, JsonTreeEditField.key),
          ),
        );
      }
      if (!node.isCollection &&
          _canEditAction(node, JsonTreeEditAction.editValue)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.editValue,
            icon: icons.edit,
            shortcut: const SingleActivator(LogicalKeyboardKey.enter),
            onSelected: () => _beginEdit(node, JsonTreeEditField.value),
          ),
        );
      }
      if (_canEditAction(node, JsonTreeEditAction.changeType)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.changeType,
            icon: icons.changeType,
            children: _changeTypeMenuItems(node),
          ),
        );
      }
      addDividerIfNeeded();
    }

    if (!multi) {
      final insertItems = <JsonTreeContextMenuItem>[
        if (node.depth > 0 &&
            _canEditAction(node, JsonTreeEditAction.insertBefore))
          JsonTreeContextMenuItem(
            label: edit.insertBefore,
            icon: icons.insertBefore,
            onSelected: () => _insertNode(node, before: true),
          ),
        if (node.depth > 0 &&
            _canEditAction(node, JsonTreeEditAction.insertAfter))
          JsonTreeContextMenuItem(
            label: edit.insertAfter,
            icon: icons.insertAfter,
            onSelected: () => _insertNode(node),
          ),
        if ((node.isCollection || node.isClosingBracket) &&
            _canEditAction(node, JsonTreeEditAction.insertInside))
          JsonTreeContextMenuItem(
            label: edit.insertInside,
            icon: icons.insertInside,
            onSelected: () => _insertNode(node, inside: true),
          ),
      ];
      if (insertItems.isNotEmpty) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.insert,
            icon: icons.insert,
            children: insertItems,
          ),
        );
      }
      if (_canEditAction(node, JsonTreeEditAction.duplicate)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.duplicate,
            icon: icons.duplicate,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyD),
            onSelected: () => _duplicateNode(node),
          ),
        );
      }
      if (_canEditAction(node, JsonTreeEditAction.sort)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.sort,
            icon: icons.sort,
            children: [
              if (node.isObject) ...[
                JsonTreeContextMenuItem(
                  label: edit.sortKeysAscending,
                  onSelected: () => _sortNode(node, mode: JsonSortMode.byKeys),
                ),
                JsonTreeContextMenuItem(
                  label: edit.sortKeysDescending,
                  onSelected: () => _sortNode(
                    node,
                    mode: JsonSortMode.byKeys,
                    descending: true,
                  ),
                ),
              ],
              JsonTreeContextMenuItem(
                label: edit.sortValuesAscending,
                onSelected: () => _sortNode(node, mode: JsonSortMode.byValues),
              ),
              JsonTreeContextMenuItem(
                label: edit.sortValuesDescending,
                onSelected: () => _sortNode(
                  node,
                  mode: JsonSortMode.byValues,
                  descending: true,
                ),
              ),
            ],
          ),
        );
      }
      if (_canEditAction(node, JsonTreeEditAction.extractSubtree)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.extractSubtree,
            icon: icons.extractSubtree,
            onSelected: () => _extractNode(node),
          ),
        );
      }
      if (_canEditAction(node, JsonTreeEditAction.remove)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.remove,
            icon: icons.remove,
            shortcut: const SingleActivator(LogicalKeyboardKey.delete),
            isDestructive: true,
            onSelected: () => _removeNode(node),
          ),
        );
      }
      addDividerIfNeeded();
    }

    if (multi) {
      if (_canEditSelection(JsonTreeEditAction.duplicate)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.duplicateMultiple(count),
            icon: icons.duplicate,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyD),
            onSelected: () => _duplicateNode(node),
          ),
        );
      }
      if (_canEditSelection(JsonTreeEditAction.remove)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.removeMultiple(count),
            icon: icons.remove,
            shortcut: const SingleActivator(LogicalKeyboardKey.delete),
            isDestructive: true,
            onSelected: () => _removeNode(node),
          ),
        );
      }
      if (_canEditSelection(JsonTreeEditAction.cut)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.cutMultiple(count),
            icon: icons.cut,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyX),
            onSelected: () => unawaited(_cutNode(node)),
          ),
        );
      }
      items.add(
        JsonTreeContextMenuItem(
          label: edit.copy,
          icon: icons.copySelected,
          shortcut: _platformShortcut(LogicalKeyboardKey.keyC),
          onSelected: () => _copyNode(node),
        ),
      );
    } else {
      if (_canEditAction(node, JsonTreeEditAction.cut)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.cut,
            icon: icons.cut,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyX),
            onSelected: () => unawaited(_cutNode(node)),
          ),
        );
      }
      if (!node.isClosingBracket) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.copy,
            icon: icons.copyValue,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyC),
            onSelected: () => _copyNode(node),
          ),
        );
      }
      if (_canEditAction(node, JsonTreeEditAction.paste)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.paste,
            icon: icons.paste,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyV),
            onSelected: () => unawaited(_pasteNode(node, inside: false)),
          ),
        );
        if (node.isCollection || node.isClosingBracket) {
          items.add(
            JsonTreeContextMenuItem(
              label: edit.pasteInside,
              icon: icons.paste,
              onSelected: () => unawaited(_pasteNode(node, inside: true)),
            ),
          );
        }
      }
    }
    addDividerIfNeeded();
    return items;
  }

  List<JsonTreeContextMenuItem> _changeTypeMenuItems(JsonNode node) {
    final edit = _strings.edit;
    final icons = _style.icons;
    JsonTreeContextMenuItem typeItem(JsonNodeKind kind, IconData icon) {
      return JsonTreeContextMenuItem(
        label: edit.typeName(kind),
        icon: node.kind == kind ? icons.copied : icon,
        onSelected: () => _changeType(node, kind),
      );
    }

    return [
      typeItem(JsonNodeKind.string, icons.typeString),
      typeItem(JsonNodeKind.number, icons.typeNumber),
      typeItem(JsonNodeKind.boolean, icons.typeBoolean),
      typeItem(JsonNodeKind.nullValue, icons.typeNull),
      const JsonTreeContextMenuItem.divider(),
      typeItem(JsonNodeKind.object, icons.typeObject),
      typeItem(JsonNodeKind.array, icons.typeArray),
    ];
  }

  List<JsonTreeContextMenuItem> _viewerMenuItems(JsonNode node) {
    final strings = _strings;
    final icons = _style.icons;
    return [
      if (!node.isClosingBracket)
        JsonTreeContextMenuItem(
          label: node.isCollection || node.isCircularReference
              ? strings.copyJson
              : strings.copyValue,
          icon: icons.copyValue,
          onSelected: () => _copyValue(node),
        ),
      if (!node.isCollection &&
          !node.isClosingBracket &&
          !node.isCircularReference)
        JsonTreeContextMenuItem(
          label: strings.showFullValue,
          icon: icons.showFullValue,
          onSelected: () => unawaited(_showFullValue(node)),
        ),
      if (!node.isRangeChunk && widget.copyPathFormats.length == 1)
        JsonTreeContextMenuItem(
          label: strings.copyPath,
          icon: icons.copyPath,
          onSelected: () => _copyPath(node),
        )
      else if (!node.isRangeChunk)
        JsonTreeContextMenuItem(
          label: strings.copyPath,
          icon: icons.copyPath,
          children: [
            for (final format in widget.copyPathFormats)
              JsonTreeContextMenuItem(
                label: _copyPathLabel(format),
                onSelected: () => _copyPath(node, format),
              ),
          ],
        ),
      if (node.depth > 0 && !node.isRangeChunk)
        JsonTreeContextMenuItem(
          label: strings.expandPath,
          icon: icons.expandPath,
          onSelected: () => controller.revealNode(node),
        ),
      if (controller.hasSelection)
        JsonTreeContextMenuItem(
          label: strings.copySelectedCount(controller.selectionCount),
          icon: icons.copySelected,
          onSelected: _copySelection,
        ),
      if (widget.enableSelection &&
          !node.isClosingBracket &&
          !node.isRangeChunk)
        JsonTreeContextMenuItem(
          label: controller.isSelected(node)
              ? strings.deselect
              : strings.select,
          icon: controller.isSelected(node)
              ? icons.checkboxChecked
              : icons.checkboxUnchecked,
          onSelected: () => _toggleSelection(node, range: false),
        ),
      if (node.isCollection && !node.isRangeChunk) ...[
        JsonTreeContextMenuItem(
          label: strings.expandSubtree,
          icon: icons.expandSubtree,
          onSelected: () => controller.expandSubtree(node),
        ),
        JsonTreeContextMenuItem(
          label: strings.collapseSubtree,
          icon: icons.collapseSubtree,
          onSelected: () => controller.collapseSubtree(node),
        ),
      ],
      if (!node.isClosingBracket) ...[
        if (!controller.areAllExpanded)
          JsonTreeContextMenuItem(
            label: strings.expandAll,
            icon: icons.expandAll,
            onSelected: controller.expandAll,
          ),
        if (!controller.areAllCollapsed)
          JsonTreeContextMenuItem(
            label: strings.collapseAll,
            icon: icons.collapseAll,
            onSelected: controller.collapseAll,
          ),
        if (node.depth > 0)
          JsonTreeContextMenuItem(
            label: strings.collapseToThisDepth,
            icon: icons.collapseToDepth,
            onSelected: () {
              controller.collapseToDepth(node.depth);
              controller.revealNode(node);
            },
          ),
      ],
      if (controller.hasDiagnostics) ...[
        JsonTreeContextMenuItem(
          label: strings.nextProblem,
          icon: icons.error,
          shortcut: const SingleActivator(LogicalKeyboardKey.f8),
          onSelected: () => controller.nextDiagnostic(),
        ),
        JsonTreeContextMenuItem(
          label: strings.previousProblem,
          icon: icons.warning,
          shortcut: const SingleActivator(LogicalKeyboardKey.f8, shift: true),
          onSelected: () => controller.previousDiagnostic(),
        ),
      ],
    ];
  }

  String _copyPathLabel(JsonTreePathFormat format) => switch (format) {
    JsonTreePathFormat.jsonPath => _strings.copyPathAsJsonPath,
    JsonTreePathFormat.javaScript => _strings.copyPathAsJavaScript,
    JsonTreePathFormat.jq => _strings.copyPathAsJq,
  };

  KeyEventResult _onSearchFocusKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (widget.enableSearchShortcut &&
        !widget.readOnly &&
        _isReplaceShortcut(event)) {
      _showReplace();
      return KeyEventResult.handled;
    }
    if (widget.enableSearchShortcut &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        event.logicalKey == LogicalKeyboardKey.keyF) {
      _toggleSearchBar();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.f8) {
      final handled = keyboard.isShiftPressed
          ? controller.previousDiagnostic()
          : controller.nextDiagnostic();
      if (handled) {
        _setKeyboardNavigation(true);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _setSearchVisible(bool visible) {
    if (_isSearchVisible == visible) return;
    if (!visible && controller.hasSearchQuery) {
      controller.clearSearch();
    }
    setState(() {
      _isSearchVisible = visible;
      if (!visible) _isReplaceExpanded = false;
    });
    widget.onSearchVisibilityChanged?.call(visible);
    if (visible) {
      _focusSearchSoon();
    } else {
      _restoreTreeFocus();
    }
  }

  void _toggleSearchBar() => _setSearchVisible(!_isSearchVisible);

  /// Whether [event] is the platform's find-and-replace shortcut.
  ///
  /// `Ctrl`+`H` on Windows and Linux, `Cmd`+`Option`+`F` on macOS.
  bool _isReplaceShortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (_isApplePlatform) {
      return key == LogicalKeyboardKey.keyF &&
          keyboard.isMetaPressed &&
          keyboard.isAltPressed;
    }
    return key == LogicalKeyboardKey.keyH && keyboard.isControlPressed;
  }

  /// Opens the search bar with the replace row expanded and focuses it.
  void _showReplace() {
    if (widget.readOnly || !widget.enableSearchShortcut) return;
    final wasVisible = _isSearchVisible;
    setState(() {
      _isSearchVisible = true;
      _isReplaceExpanded = true;
    });
    if (!wasVisible) widget.onSearchVisibilityChanged?.call(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isSearchVisible && _isReplaceExpanded) {
        _replaceFocus.requestFocus();
      }
    });
  }

  void _focusSearchSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isSearchVisible && _searchFocus.canRequestFocus) {
        _searchFocus.requestFocus();
      }
    });
  }

  void _restoreTreeFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final active = _activeId.value;
      if (active == null) return;
      final focusNode = _focusNodes[active];
      if (focusNode != null && focusNode.canRequestFocus) {
        focusNode.requestFocus();
      }
    });
  }

  KeyEventResult _onTreeKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // The inline editor owns every key while it is active. A read-only tree
    // never has one, even if a stale editing target survived on the
    // controller, so navigation keeps working there.
    if (!widget.readOnly && controller.isEditing) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (widget.enableSearchShortcut &&
        !widget.readOnly &&
        _isReplaceShortcut(event)) {
      _showReplace();
      return KeyEventResult.handled;
    }
    if (widget.enableSearchShortcut &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        event.logicalKey == LogicalKeyboardKey.keyF) {
      _toggleSearchBar();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.f8) {
      final handled = keyboard.isShiftPressed
          ? controller.previousDiagnostic()
          : controller.nextDiagnostic();
      if (handled) {
        _setKeyboardNavigation(true);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  /// Keeps the roving-tabindex id on a visible row after expansions change.
  ///
  /// This never requests focus: on mount the tree is only made tab-reachable,
  /// and when a row disappears the nearest visible ancestor (or the first
  /// visible row) takes over the tabindex silently.
  void _ensureActiveVisible(List<JsonNode> nodes) {
    if (nodes.isEmpty) return;
    final active = _activeId.value;
    JsonNode? node;
    if (active != null) {
      node = controller.document.nodeById(active);
      if (node != null && controller.visibleIndexOf(node) >= 0) return;
    }

    while (node != null) {
      final parent = controller.document.parentOf(node);
      if (parent == null) break;
      if (controller.visibleIndexOf(parent) >= 0) {
        _activeId.value = parent.id;
        return;
      }
      node = parent;
    }
    _activeId.value = nodes.first.id;
  }

  /// Pinned ancestor rows above the viewport.
  ///
  /// Listens to the scroll offset alone, so scrolling rebuilds this overlay
  /// without rebuilding the list itself.
  Widget _buildStickyParents(
    BuildContext context, {
    required double rowHeight,
    required double scaledFontSize,
    required int currentVisibleMatch,
    required double viewportWidth,
    required double rowWidth,
  }) {
    return ExcludeSemantics(
      child: ValueListenableBuilder<double>(
        valueListenable: _stickyOffset,
        builder: (context, offset, _) {
          final topPadding =
              widget.padding?.resolve(Directionality.of(context)).top ?? 0.0;
          final entries = computeStickyParents(
            controller: controller,
            scrollOffset: offset,
            rowHeight: rowHeight,
            maxParents: widget.maxStickyParents,
            topPadding: topPadding,
          );
          if (entries.isEmpty) return const SizedBox.shrink();
          final scheme = Theme.of(context).colorScheme;
          final background = _style.palette.background ?? scheme.surface;
          final foreground =
              _style.palette.foreground ?? _style.palette.bracket;
          final height = math.max(0.0, entries.last.top + rowHeight);
          if (height <= 0) return const SizedBox.shrink();
          final slots = <Widget>[];
          for (var i = 0; i < entries.length; i++) {
            final entry = entries[i];
            // A pushed row tucks underneath the row above it: clip it at that
            // row's bottom edge so transparent rows never paint over each
            // other's text.
            final clipTop = i == 0
                ? 0.0
                : math.max(0.0, entries[i - 1].top + rowHeight);
            final slotBottom = entry.top + rowHeight;
            final visibleHeight = slotBottom - clipTop;
            if (visibleHeight <= 0) continue;
            slots.add(
              PositionedDirectional(
                top: clipTop,
                start: 0,
                end: 0,
                height: visibleHeight,
                child: ClipRect(
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      PositionedDirectional(
                        top: entry.top - clipTop,
                        start: 0,
                        end: 0,
                        height: rowHeight,
                        child: _buildStickyRow(
                          context,
                          entry,
                          rowHeight: rowHeight,
                          scaledFontSize: scaledFontSize,
                          currentVisibleMatch: currentVisibleMatch,
                          viewportWidth: viewportWidth,
                          rowWidth: rowWidth,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return SizedBox(
            key: const ValueKey('jsonTreeStickyParents'),
            height: height,
            child: ClipRect(
              child: Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: background)),
                  for (final slot in slots) slot,
                  PositionedDirectional(
                    start: 0,
                    end: 0,
                    bottom: 0,
                    height: 1,
                    child: ColoredBox(
                      color: foreground.withValues(alpha: 0.15),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStickyRow(
    BuildContext context,
    JsonTreeStickyParent entry, {
    required double rowHeight,
    required double scaledFontSize,
    required int currentVisibleMatch,
    required double viewportWidth,
    required double rowWidth,
  }) {
    final node = entry.node;
    final index = entry.visibleIndex;
    final nodes = controller.visibleNodes;
    final isRowSelected = controller.isRowVisuallySelected(node);
    final mergeTop =
        isRowSelected &&
        index > 0 &&
        controller.isRowVisuallySelected(nodes[index - 1]);
    final mergeBottom =
        isRowSelected &&
        index + 1 < nodes.length &&
        controller.isRowVisuallySelected(nodes[index + 1]);
    return JsonTreeRow(
      key: ValueKey('sticky-${node.id.index}'),
      node: node,
      visibleIndex: index,
      isActive: false,
      isCurrentMatch: index == currentVisibleMatch,
      isContextMenuTarget: _menuNode?.id == node.id,
      isRowSelected: isRowSelected,
      mergeSelectionTop: mergeTop,
      mergeSelectionBottom: mergeBottom,
      rowHeight: rowHeight,
      fontSize: scaledFontSize,
      style: _style,
      strings: _strings,
      controller: controller,
      document: controller.document,
      isSticky: true,
      onStickyTap: _onStickyTap,
      onFocused: (_) {},
      onNavigate: (_, _, {shift = false}) {},
      onToggle: _onStickyToggle,
      onCopyValue: _copyValue,
      onCopyPath: _copyPath,
      onCopySelection: _copySelection,
      onToggleSelection: _toggleSelection,
      onSelectAll: controller.selectAll,
      onContextMenu: _showContextMenu,
      onNextMatch: controller.nextMatch,
      onPreviousMatch: controller.previousMatch,
      onClearSearch: controller.clearSearch,
      showDefaultRowActions: widget.showDefaultRowActions,
      rowActionsBuilder: widget.rowActionsBuilder,
      rowBuilder: widget.rowBuilder,
      valueBuilder: widget.valueBuilder,
      enableContextMenu: false,
      enableSelection: widget.enableSelection,
      expandOnRowTap: widget.expandOnRowTap,
      rowActionsVisibility: widget.rowActionsVisibility,
      selectOnRowTap: widget.selectOnRowTap,
      allowValueTooltip: false,
      horizontalController: _horizontalController,
      viewportWidth: viewportWidth,
      rowWidth: rowWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: jsonTreeMaterialTheme(context, _style),
      child: Builder(builder: _buildThemed),
    );
  }

  Widget _buildThemed(BuildContext context) {
    assert(
      widget.copyPathFormats.isNotEmpty,
      'copyPathFormats must not be empty',
    );
    final background = _style.palette.background ?? Colors.transparent;
    final foreground = _style.palette.foreground ?? _style.palette.bracket;
    final errorColor =
        _style.palette.error ?? Theme.of(context).colorScheme.error;

    if (_isParsing) {
      return ColoredBox(
        color: background,
        child:
            widget.loadingBuilder?.call(context) ??
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: _style.palette.focusRing),
                  const SizedBox(height: 12),
                  Text(_strings.loading, style: TextStyle(color: foreground)),
                ],
              ),
            ),
      );
    }
    if (_error != null) {
      return ColoredBox(
        color: background,
        child:
            widget.errorBuilder?.call(context, _error!, _errorStackTrace) ??
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '${_strings.errorTitle}: $_error',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: errorColor),
                ),
              ),
            ),
      );
    }

    if (widget.viewMode != JsonTreeViewMode.tree) {
      final modeView = widget.viewMode == JsonTreeViewMode.code
          ? JsonTreeCodeView(
              key: const PageStorageKey('code'),
              controller: controller,
              style: _style,
              strings: _strings,
              // A full replacement cannot enforce individual field permissions.
              readOnly: widget.readOnly || widget.canEdit != null,
              onEditRejected: widget.onEditRejected,
              showScrollbar: widget.showScrollbar,
              scrollbarThumbVisibility: widget.scrollbarThumbVisibility,
            )
          : JsonTreeTableView(
              controller: controller,
              style: _style,
              strings: _strings,
              readOnly: widget.readOnly,
              canEdit: widget.canEdit,
              valueTyping: widget.valueTyping,
              onEditRejected: widget.onEditRejected,
              showScrollbar: widget.showScrollbar,
              scrollbarThumbVisibility: widget.scrollbarThumbVisibility,
              showRowActions: widget.showDefaultRowActions,
              rowActionsVisibility: widget.rowActionsVisibility,
              valueBuilder: widget.valueBuilder,
              onCopyValue: _copyValue,
              onCopyPath: (node) => _copyPath(node),
            );
      return ColoredBox(
        color: background,
        child: PageStorage(bucket: _modeStorage, child: modeView),
      );
    }

    final rowHeight = _rowHeight(context);
    final tree = ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final nodes = controller.visibleNodes;
        _ensureActiveVisible(nodes);
        if (nodes.isEmpty && controller.hasSearchQuery) {
          final query = controller.searchQuery;
          return Semantics(
            liveRegion: true,
            child:
                widget.noMatchesBuilder?.call(context, query) ??
                Center(
                  child: Text(
                    _strings.noMatches,
                    style: TextStyle(color: foreground),
                  ),
                ),
          );
        }
        if (nodes.isEmpty) {
          return widget.emptyBuilder?.call(context) ??
              Center(
                child: Text(
                  _strings.emptyTitle,
                  style: TextStyle(color: foreground.withValues(alpha: 0.7)),
                ),
              );
        }
        final matchIndex = controller.currentMatchIndex;
        final matches = controller.visibleMatchIndices;
        final currentVisible = matchIndex >= 0 && matchIndex < matches.length
            ? matches[matchIndex]
            : -1;
        final scaledFontSize = MediaQuery.textScalerOf(context)
            .scale(_style.metrics.fontSize);

        // The vertical scrollbar and match markers are pinned to the viewport.
        // Only the row content scrolls horizontally, so neither overlay can be
        // pushed off-screen by a deeply indented document.
        Widget viewport = Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final boundedWidth = constraints.hasBoundedWidth
                    ? constraints.maxWidth
                    : MediaQuery.sizeOf(context).width;
                _viewportWidth = boundedWidth;
                final hasCheckbox =
                    widget.enableSelection &&
                    _style.selectionIndicator ==
                        JsonTreeSelectionIndicator.checkbox;
                final checkboxSpace = hasCheckbox
                    ? JsonTreeChromeMetrics.selectionExtentFor(_style.metrics) +
                          8
                    : 0.0;
                final double rowWidth;
                if (widget.valueOverflow == JsonTreeValueOverflow.scroll) {
                  // Fit the widest row in the whole document, capped so a
                  // pathological value cannot create an unbounded surface.
                  rowWidth = math.max(
                    boundedWidth,
                    math.min(_widestRowWidth(context), widget.maxRowWidth),
                  );
                } else {
                  final minWidth =
                      controller.document.depth * _style.metrics.indentWidth +
                      240 +
                      checkboxSpace;
                  rowWidth = math.max(boundedWidth, minWidth);
                }
                // In scroll mode the whole row is reachable horizontally, so
                // only capped rows can still hide part of a value.
                final allowValueTooltip =
                    widget.valueOverflow == JsonTreeValueOverflow.ellipsis ||
                    rowWidth >= widget.maxRowWidth;

                final list = ListView.builder(
                  controller: _scrollController,
                  physics: widget.scrollPhysics,
                  padding: widget.padding,
                  itemExtent: rowHeight,
                  itemCount: nodes.length,
                  itemBuilder: (context, index) {
                    final node = nodes[index];
                    final isEditingRow = _inlineNodeId == node.id;
                    final isRowSelected = controller.isRowVisuallySelected(
                      node,
                    );
                    final mergeSelectionTop =
                        isRowSelected &&
                        index > 0 &&
                        controller.isRowVisuallySelected(nodes[index - 1]);
                    final mergeSelectionBottom =
                        isRowSelected &&
                        index + 1 < nodes.length &&
                        controller.isRowVisuallySelected(nodes[index + 1]);
                    return JsonTreeRow(
                      key: ValueKey(node.id),
                      node: node,
                      visibleIndex: index,
                      isActive: _activeId.value == node.id,
                      isCurrentMatch: index == currentVisible,
                      isContextMenuTarget: _menuNode?.id == node.id,
                      showFocusRing: _keyboardNavigationActive,
                      onKeyboardActivity: () => _setKeyboardNavigation(true),
                      isRowSelected: isRowSelected,
                      mergeSelectionTop: mergeSelectionTop,
                      mergeSelectionBottom: mergeSelectionBottom,
                      rowHeight: rowHeight,
                      fontSize: scaledFontSize,
                      style: _style,
                      strings: _strings,
                      controller: controller,
                      document: controller.document,
                      focusNode: _focusNodeFor(node.id),
                      onFocused: (id) {
                        // Blur must not clear the roving tabindex or the
                        // footer: the search field may now own focus and must
                        // keep it.
                        if (id == null) return;
                        if (_activeId.value != id || _footerId.value != id) {
                          setState(() {
                            _activeId.value = id;
                            _footerId.value = id;
                          });
                        }
                        // A tap calls focusNode.requestFocus() immediately
                        // after this callback, before the rebuild makes the row
                        // focusable. Mark the node focusable now so that
                        // request succeeds; Focus keeps it in sync on rebuild.
                        _focusNodeFor(id).canRequestFocus = true;
                        // After an edit moved focus programmatically, the
                        // first tap can lose the race against the rebuild that
                        // disables the previously focused row. Retry once the
                        // frame settles so the tapped row really gets focus.
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          final node = _focusNodes[id];
                          if (node == null ||
                              node.hasFocus ||
                              !node.canRequestFocus) {
                            return;
                          }
                          node.requestFocus();
                        });
                      },
                      onRowDisposed: _onRowDisposed,
                      onNavigate: _onNavigate,
                      onToggle: controller.toggleExpanded,
                      onCopyValue: _copyValue,
                      onCopyPath: _copyPath,
                      onCopySelection: _copySelection,
                      onToggleSelection: _toggleSelection,
                      onSelectAll: controller.selectAll,
                      onContextMenu: _showContextMenu,
                      onNextMatch: controller.nextMatch,
                      onPreviousMatch: controller.previousMatch,
                      onClearSearch: controller.clearSearch,
                      onLinkTap: widget.onLinkTap,
                      onNodeTap: widget.onNodeTap,
                      showDefaultRowActions: widget.showDefaultRowActions,
                      rowActionsBuilder: widget.rowActionsBuilder,
                      rowBuilder: widget.rowBuilder,
                      valueBuilder: widget.valueBuilder,
                      enableContextMenu: widget.enableContextMenu,
                      enableSelection: widget.enableSelection,
                      expandOnRowTap: widget.expandOnRowTap,
                      rowActionsVisibility: widget.rowActionsVisibility,
                      selectOnRowTap: widget.selectOnRowTap,
                      enableTextSelection: widget.enableTextSelection,
                      readOnly: widget.readOnly,
                      enableEditShortcuts: widget.enableEditShortcuts,
                      isEditable: _isRowEditable(node),
                      canEditKey: _canEditAction(
                        node,
                        JsonTreeEditAction.editKey,
                      ),
                      canEditValue: _canEditAction(
                        node,
                        JsonTreeEditAction.editValue,
                      ),
                      narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
                      onEdit: _rowEditAction(node),
                      onInsert: _rowInsertAction(node),
                      onMore: !widget.readOnly && widget.enableContextMenu
                          ? (position) => _showContextMenu(node, position)
                          : null,
                      onDuplicate:
                          _canEditAction(node, JsonTreeEditAction.duplicate)
                          ? () => _duplicateNode(node)
                          : null,
                      onRemove: _canEditAction(node, JsonTreeEditAction.remove)
                          ? () => _removeNode(node)
                          : null,
                      onEditKey: widget.readOnly || !widget.enableEditShortcuts
                          ? null
                          : _onEditKey,
                      onDismissContextMenu: () {
                        if (!_menuController.isOpen) return false;
                        _menuController.close();
                        return true;
                      },
                      isEditingRow: isEditingRow,
                      inlineField: _inlineField,
                      inlineEnumValues: isEditingRow
                          ? _schemaEnumValues(controller.schemaForNode(node))
                          : null,
                      onInlineEnumMenuOpen: (open) =>
                          _inlineEnumMenuOpen = open,
                      inlineController: _inlineText,
                      inlineFocusNode: _inlineFocus,
                      inlineError: isEditingRow ? _inlineError : null,
                      inlineProvisional: isEditingRow && _inlineProvisional,
                      valueTyping: widget.valueTyping,
                      onInlineChanged: _onInlineChanged,
                      onInlineSubmitted: _commitInlineSession,
                      onBeginInlineEdit: _beginEdit,
                      onToggleBoolean:
                          _canEditAction(node, JsonTreeEditAction.editValue)
                          ? _toggleBoolean
                          : null,
                      horizontalController: _horizontalController,
                      viewportWidth: boundedWidth,
                      rowWidth: rowWidth,
                      allowValueTooltip: allowValueTooltip,
                    );
                  },
                );

                return SingleChildScrollView(
                  controller: _horizontalController,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: rowWidth,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        list,
                        if (widget.showStickyParents)
                          PositionedDirectional(
                            top: 0,
                            start: 0,
                            end: 0,
                            child: _buildStickyParents(
                              context,
                              rowHeight: rowHeight,
                              scaledFontSize: scaledFontSize,
                              currentVisibleMatch: currentVisible,
                              viewportWidth: boundedWidth,
                              rowWidth: rowWidth,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            if (widget.showSearchMarkers && controller.hasSearchQuery)
              PositionedDirectional(
                top: 0,
                bottom: 0,
                // Sit just inside the trailing scrollbar so neither covers
                // the other; both stay pinned to the viewport.
                end: 12,
                width: 8,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: ScrollbarMatchPainter(
                      matchIndices: matches,
                      totalNodes: nodes.length,
                      markerColor:
                          (_style.palette.matchFill ??
                                  Theme.of(context)
                                      .colorScheme
                                      .primaryContainer)
                              .withValues(alpha: 0.8),
                      activeMatchIndex: currentVisible >= 0
                          ? currentVisible
                          : null,
                      activeMarkerColor:
                          _style.palette.currentMatchFill ??
                          _style.palette.focusRing,
                    ),
                  ),
                ),
              ),
          ],
        );
        if (widget.enableTextSelection) {
          viewport = SelectionArea(child: viewport);
        }
        if (!widget.showScrollbar) return viewport;
        return Scrollbar(
          controller: _scrollController,
          thumbVisibility: widget.scrollbarThumbVisibility,
          // The vertical list is nested below a horizontal Scrollable, so the
          // default depth-based predicate would drop its notifications.
          // Notifications carry FixedScrollMetrics copies, so the scrollbar
          // must match on axis instead of controller identity.
          notificationPredicate: (notification) =>
              notification.metrics.axis == Axis.vertical,
          child: viewport,
        );
      },
    );

    Widget? searchBar;
    if (_isSearchVisible) {
      final close =
          (widget.enableSearchShortcut ||
              widget.onSearchVisibilityChanged != null)
          ? () => _setSearchVisible(false)
          : null;
      final defaultSearchBar = JsonTreeSearchBar(
        controller: controller,
        style: _style,
        strings: _strings,
        focusNode: _searchFocus,
        replaceFocusNode: _replaceFocus,
        enableReplace: !widget.readOnly,
        replaceExpanded: _isReplaceExpanded,
        onReplaceExpandedChanged: (expanded) {
          if (mounted && _isReplaceExpanded != expanded) {
            setState(() => _isReplaceExpanded = expanded);
          }
        },
        canEdit: widget.canEdit,
        editValidator: widget.validator,
        onClose: close,
      );
      final details = JsonTreeSearchBarDetails(
        controller: controller,
        focusNode: _searchFocus,
        close: close,
        style: _style,
        strings: _strings,
        enableReplace: !widget.readOnly,
        isReplaceExpanded: _isReplaceExpanded,
        setReplaceExpanded: !widget.readOnly
            ? (expanded) {
                if (mounted && _isReplaceExpanded != expanded) {
                  setState(() => _isReplaceExpanded = expanded);
                }
              }
            : null,
      );
      searchBar =
          widget.searchBarBuilder?.call(context, details, defaultSearchBar) ??
          defaultSearchBar;
    }

    Widget? editBar;
    if (!widget.readOnly && widget.showEditBar) {
      editBar = ListenableBuilder(
        listenable: controller.documentListenable,
        builder: (context, _) {
          final defaultEditBar = JsonTreeEditBar(
            controller: controller,
            style: _style,
            strings: _strings,
            statusMessage: _editStatusMessage,
            narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
            onUndo: _undo,
            onRedo: _redo,
          );
          final builder = widget.editBarBuilder;
          if (builder == null) return defaultEditBar;
          return builder(
            context,
            JsonTreeEditBarDetails(
              controller: controller,
              undo: _undo,
              redo: _redo,
              canUndo: controller.canUndo,
              canRedo: controller.canRedo,
              isDirty: controller.isDirty,
              markClean: _markClean,
              statusMessage: _editStatusMessage,
              style: _style,
              strings: _strings,
            ),
            defaultEditBar,
          );
        },
      );
    }

    Widget? selectionBar;
    if (widget.enableSelection && widget.showSelectionBar) {
      selectionBar = ListenableBuilder(
        listenable: controller.selectionListenable,
        builder: (context, _) {
          if (!controller.hasSelection) return const SizedBox.shrink();
          final anchor = controller.selectedNodes.first;
          final duplicateSelection =
              !widget.readOnly &&
                  _canEditSelection(JsonTreeEditAction.duplicate)
              ? () => _duplicateNode(anchor)
              : null;
          final cutSelection =
              !widget.readOnly && _canEditSelection(JsonTreeEditAction.cut)
              ? () => unawaited(_cutNode(anchor))
              : null;
          final removeSelection =
              !widget.readOnly && _canEditSelection(JsonTreeEditAction.remove)
              ? () => _removeNode(anchor)
              : null;
          final defaultSelectionBar = JsonTreeSelectionBar(
            controller: controller,
            style: _style,
            strings: _strings,
            onCopySelection: _copySelection,
            onSelectAll: controller.selectAll,
            onClearSelection: controller.clearSelection,
            onDuplicateSelection: duplicateSelection,
            onCutSelection: cutSelection,
            onRemoveSelection: removeSelection,
            placement: widget.selectionBarPlacement,
          );
          final builder = widget.selectionBarBuilder;
          if (builder == null) return defaultSelectionBar;
          return builder(
            context,
            JsonTreeSelectionBarDetails(
              controller: controller,
              selectionCount: controller.selectionCount,
              copySelection: _copySelection,
              selectAll: controller.selectAll,
              clearSelection: controller.clearSelection,
              duplicateSelection: duplicateSelection,
              cutSelection: cutSelection,
              removeSelection: removeSelection,
              placement: widget.selectionBarPlacement,
              style: _style,
              strings: _strings,
            ),
            defaultSelectionBar,
          );
        },
      );
    }

    final isFloatingSelectionBar =
        selectionBar != null &&
        widget.selectionBarPlacement == JsonTreeSelectionBarPlacement.floating;
    final Widget viewportContent = ColoredBox(
      color: background,
      child: Material(type: MaterialType.transparency, child: tree),
    );
    final Widget content = isFloatingSelectionBar
        ? Stack(
            children: [
              Positioned.fill(child: viewportContent),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: selectionBar,
                ),
              ),
            ],
          )
        : viewportContent;

    final showSelectionControls =
        widget.enableSelection && !widget.showSelectionBar;

    Widget? footer;
    if (widget.showFooter) {
      footer = ValueListenableBuilder<JsonNodeId?>(
        valueListenable: _footerId,
        builder: (context, id, _) {
          final node = id == null ? null : controller.document.nodeById(id);
          final defaultFooter = JsonTreeFooter(
            node: node,
            controller: controller,
            style: _style,
            strings: _strings,
            onCopyPath: _copyPath,
            enableSelection: showSelectionControls,
            onCopySelection: _copySelection,
            onClearSelection: controller.clearSelection,
          );
          final builder = widget.footerBuilder;
          if (builder == null) return defaultFooter;
          return builder(
            context,
            JsonTreeFooterDetails(
              controller: controller,
              focusedNode: node,
              copyPath: _copyPath,
              showSelectionControls: showSelectionControls,
              copySelection: _copySelection,
              clearSelection: controller.clearSelection,
              style: _style,
              strings: _strings,
            ),
            defaultFooter,
          );
        },
      );
    }

    final Widget body = ColoredBox(
      color: background,
      child: Column(
        children: [
          ?searchBar,
          ?editBar,
          if (!isFloatingSelectionBar) ?selectionBar,
          Expanded(key: const ValueKey('jsonTreeViewport'), child: content),
          ?footer,
        ],
      ),
    );

    final Widget treeContent = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setKeyboardNavigation(false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onTreeKey,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            body,
            // Keep MenuAnchor as a zero-sized sibling at (0, 0) rather than
            // wrapping `body`, so tapping anywhere inside the tree counts as an
            // outside tap and dismisses the context menu immediately.
            Positioned(
              left: 0,
              top: 0,
              child: MenuAnchor(
                controller: _menuController,
                style: _contextMenuStyle(context),
                consumeOutsideTap: true,
                onClose: _onMenuClosed,
                menuChildren: _menuItems.isEmpty
                    ? const <Widget>[]
                    : _menuChildren(),
                child: const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );

    if (!widget.enableContextMenu) return treeContent;
    // On web, keep the browser's native context menu out of the way while
    // hovering the tree so right-click opens only the tree's menu. The
    // suppressor is reference-counted across trees and only touches the
    // platform on web, so the region is harmless elsewhere.
    return MouseRegion(
      onEnter: (_) => _acquireWebContextMenuSuppression(),
      onExit: (_) => _releaseWebContextMenuSuppression(),
      child: treeContent,
    );
  }
}

/// Estimates the width needed to display the widest row in [document].
///
/// Every node contributes its monospace character count in O(n); only the
/// widest row is measured exactly with a [TextPainter]. Collections are
/// measured in their expanded form because collapsed summaries are short.
///
/// Internal: `JsonTree` caches this per document and presentation inputs.
@internal
double estimateWidestRowWidth({
  required JsonDocument document,
  required JsonTreeStyle style,
  required JsonTreeStrings strings,
  required TextScaler textScaler,
  required TextDirection textDirection,
  required bool enableSelection,
  required bool showRowActions,
  double maxWidth = double.infinity,
}) {
  final metrics = style.metrics;
  final scaledFontSize = textScaler.scale(metrics.fontSize);
  final iconSize = scaledFontSize * 1.4;
  final contentGap = metrics.verticalPadding <= 0 ? 2.0 : 4.0;
  final hasCheckbox =
      enableSelection &&
      style.selectionIndicator == JsonTreeSelectionIndicator.checkbox;
  final checkboxExtent = hasCheckbox
      ? JsonTreeChromeMetrics.selectionExtentFor(metrics)
      : 0.0;

  final baseStyle = style.measurementTextStyle;
  final charPainter = TextPainter(
    text: TextSpan(text: 'M', style: baseStyle),
    textDirection: textDirection,
    textScaler: textScaler,
  )..layout();
  final charAdvance = charPainter.width;
  charPainter.dispose();

  // Compare leading indentation plus text, not text alone: a short row nested
  // deeply can be wider than a long row near the root.
  var widestEstimate = 0.0;
  JsonNode? widestNode;
  var widestLeading = 0.0;
  for (final node in document.nodes) {
    var leading =
        node.depth * metrics.indentWidth +
        metrics.horizontalPadding +
        iconSize +
        contentGap;
    if (hasCheckbox && !node.isClosingBracket) {
      leading += checkboxExtent + contentGap;
    }
    final estimate =
        leading + _rowTextLength(node, style, strings) * charAdvance;
    if (estimate > widestEstimate) {
      widestEstimate = estimate;
      widestNode = node;
      widestLeading = leading;
    }
  }

  var textWidth = widestEstimate - widestLeading;
  // Measure the widest row exactly only when the result can matter: past the
  // cap the row ellipsizes anyway, and laying out a multi-megabyte string
  // would stall the frame.
  if (widestNode != null && widestEstimate <= maxWidth) {
    // Reuse the span builder for the single widest row so the measured text
    // stays in sync with what actually renders (quoted keys, separators,
    // bracket summaries, and root labels).
    final spans = buildRowSpans(
      node: widestNode,
      style: style,
      strings: strings,
      isExpanded: widestNode.isCollection,
      searchRegExp: null,
      matchColor: const Color(0x00000000),
    );
    final text = TextSpan(children: spans).toPlainText();
    if (text.isNotEmpty) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: baseStyle),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      textWidth = math.max(textWidth, painter.width);
      painter.dispose();
    }
  }

  final actionsRoom = showRowActions ? metrics.actionExtent : 0.0;
  return widestLeading + textWidth + metrics.horizontalPadding + actionsRoom;
}

/// Display length of [node]'s row text, mirroring `buildRowSpans`.
int _rowTextLength(
  JsonNode node,
  JsonTreeStyle style,
  JsonTreeStrings strings,
) {
  if (node.isRangeChunk) return node.rangeLabel?.length ?? 0;
  final format = style.format;
  var length = 0;
  if (node.key != null) {
    length += node.key!.length + (format.quoteKeys ? 2 : 0);
    length += format.keyValueSeparator.length;
  } else if (node.arrayIndex != null && format.showArrayIndices) {
    length += '[${node.arrayIndex}]'.length;
    length += format.keyValueSeparator.length;
  } else if (node.depth == 0 && !node.isClosingBracket) {
    final configured = format.rootLabel;
    if (configured != null && configured.isNotEmpty) {
      length += configured.length;
      final omitSeparator = node.isCollection && !format.showBrackets;
      if (!omitSeparator) length += format.keyValueSeparator.length;
    } else if (!format.showBrackets && node.isCollection) {
      length += r'$'.length;
    }
  }
  switch (node.kind) {
    case JsonNodeKind.circularReference:
      length += strings.circularReference.length;
    case JsonNodeKind.string:
      length += (node.value as String).length + 2;
      if (node.hasNestedJson) length += 1 + strings.nestedJsonBadge.length;
    case JsonNodeKind.number:
    case JsonNodeKind.boolean:
    case JsonNodeKind.nullValue:
      length += '${node.value}'.length;
    case JsonNodeKind.object:
    case JsonNodeKind.array:
      length += node.openBracket.length;
    case JsonNodeKind.closingBracket:
      if (format.showBrackets) length += node.closeBracket.length;
  }
  return length;
}

/// How the node editor is presented for one edit.
enum _NodeEditorPresentation { inline, bottomSheet, dialog }
