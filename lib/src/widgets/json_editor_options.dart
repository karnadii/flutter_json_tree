import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../theme/json_tree_guide_style.dart';
import '../core/json_tree_format.dart';
import '../core/json_tree_path_format.dart';
import 'json_tree_context_menu.dart';
import 'json_tree_row_data.dart';
import 'json_tree_selection_bar.dart';
import 'json_tree_slot_builders.dart';
import 'json_tree_value_display.dart';
import 'json_tree_value_typing.dart';
import 'row_actions.dart';

/// Builds custom trailing action widgets for a tree row.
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

/// How a tree row handles content wider than the viewport.
enum JsonTreeValueOverflow {
  /// Clips long content with an ellipsis at the viewport edge.
  ///
  /// This is the default.
  ellipsis,

  /// Widens rows to the widest row in the whole document and scrolls
  /// horizontally.
  ///
  /// The widest row is measured once per document and style rather than per
  /// visible row, so the horizontal extent does not jump while expanding or
  /// collapsing collections. Width is capped by
  /// [JsonTreeOptions.maxRowWidth]; text beyond the cap still ellipsizes.
  scroll,
}

/// Typed behavior settings for a `JsonTree` pane.
///
/// Common inputs (`readOnly`, `style`, `strings`, toolbar/search visibility,
/// scrollbar and loading/error/empty builders) stay directly on the widget;
/// everything tree-specific lives here exactly once and is shared between
/// standalone `JsonTree` and `JsonEditor` hosted use. Changing one option
/// group in `JsonEditor` never affects the other two.
///
/// All fields are immutable configuration; mutable view state lives in the
/// pane's `JsonTreeSession`.
@immutable
class JsonTreeOptions {
  /// Creates tree options.
  const JsonTreeOptions({
    this.format = JsonTreeFormat.defaults,
    this.indentWidth,
    this.initialExpandDepth,
    this.chunkSize,
    this.showDefaultRowActions = true,
    this.rowActionsBuilder,
    this.rowBuilder,
    this.valueBuilder,
    this.enableContextMenu = true,
    this.contextMenuBuilder,
    this.onLinkTap,
    this.onNodeTap,
    this.enableSelection = false,
    this.showSelectionBar = true,
    this.selectionBarPlacement = JsonTreeSelectionBarPlacement.docked,
    this.selectionBarBuilder,
    this.showFooter = false,
    this.footerBuilder,
    this.showSearchMarkers = true,
    this.expandOnRowTap = true,
    this.rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus,
    this.selectOnRowTap = false,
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
    this.canEdit,
    this.enableEditShortcuts = true,
    this.onEditRejected,
    this.valueTyping = JsonTreeValueTyping.preserve,
    this.editorPresentation = JsonTreeEditorPresentation.auto,
    this.valueEditorBuilder,
  }) : assert(maxRowWidth > 0, 'maxRowWidth must be positive'),
       assert(maxStickyParents >= 0, 'maxStickyParents must not be negative'),
       assert(
         chunkSize == null || chunkSize >= 1,
         'chunkSize must be positive when set',
       );

  /// Bracket, index, key-quoting, separator, and root-label formatting.
  ///
  /// Controls tree labels and tree search text only; it never changes Code
  /// text or Table column identity.
  final JsonTreeFormat format;

  /// Indent width per level in logical pixels, or `null` to use the style
  /// preset (medium 16, adaptive narrow 12).
  ///
  /// This is tree spacing only and has zero effect on Code indentation.
  final double? indentWidth;

  /// Depth at or below which collections start collapsed on owned loads.
  ///
  /// Only applied when the owning widget loads its own data; controlled
  /// trees keep the session's existing expansion.
  final int? initialExpandDepth;

  /// Chunk size for very large collections on owned sessions.
  ///
  /// When set on a controlled tree, the supplied session's chunk size is
  /// updated to match. Collections at least twice the chunk size start
  /// collapsed as a guardrail.
  final int? chunkSize;

  /// Whether built-in copy row actions are shown.
  final bool showDefaultRowActions;

  /// Extra row actions.
  final JsonTreeRowActionsBuilder? rowActionsBuilder;

  /// Custom row content.
  final JsonTreeRowBuilder? rowBuilder;

  /// Custom value display for primitive values and collapsed collections.
  final JsonTreeValueBuilder? valueBuilder;

  /// Whether context menus are enabled.
  final bool enableContextMenu;

  /// Custom context menu builder.
  final JsonTreeContextMenuBuilder? contextMenuBuilder;

  /// Called when a validated URL string is tapped.
  final ValueChanged<String>? onLinkTap;

  /// Called whenever a row is tapped.
  final ValueChanged<JsonNode>? onNodeTap;

  /// Whether multi-selection is enabled.
  final bool enableSelection;

  /// Whether the selection bar slot is shown while rows are selected.
  final bool showSelectionBar;

  /// Where the built-in selection bar is placed when shown.
  final JsonTreeSelectionBarPlacement selectionBarPlacement;

  /// Builds custom content for the selection bar slot.
  final JsonTreeSelectionBarBuilder? selectionBarBuilder;

  /// Whether the breadcrumb footer slot is shown.
  final bool showFooter;

  /// Builds custom content for the footer slot.
  final JsonTreeFooterBuilder? footerBuilder;

  /// Whether search-match markers are painted on the scrollbar.
  final bool showSearchMarkers;

  /// Whether tapping anywhere on a collection row toggles expansion.
  final bool expandOnRowTap;

  /// When row overlay actions are shown.
  final JsonTreeRowActionsVisibility rowActionsVisibility;

  /// Whether a plain tap on a selectable row toggles its selection.
  ///
  /// Requires [enableSelection].
  final bool selectOnRowTap;

  /// Whether `SelectionArea` wraps the tree (off by default).
  final bool enableTextSelection;

  /// Optional external vertical scroll controller.
  final ScrollController? scrollController;

  /// Optional external horizontal scroll controller.
  final ScrollController? horizontalScrollController;

  /// How rows handle content wider than the viewport.
  final JsonTreeValueOverflow valueOverflow;

  /// Maximum row width in [JsonTreeValueOverflow.scroll] mode.
  final double maxRowWidth;

  /// Custom scroll physics for the vertical tree list.
  final ScrollPhysics? scrollPhysics;

  /// Optional padding applied around the vertical tree list.
  final EdgeInsetsGeometry? padding;

  /// Optional indentation string used when copying JSON values.
  ///
  /// When `null` (the default), copied JSON is compact single-line output.
  final String? copyIndent;

  /// Path formats offered when copying a node's path.
  ///
  /// The first entry is the default. Must not be empty.
  final List<JsonTreePathFormat> copyPathFormats;

  /// Builds custom content for the "Show full value" dialog.
  final JsonTreeFullValueBuilder? fullValueBuilder;

  /// Whether ancestor collection rows stay pinned above the viewport.
  final bool showStickyParents;

  /// Maximum number of pinned ancestor rows kept when [showStickyParents]
  /// is `true`.
  final int maxStickyParents;

  /// Gates editing affordances per node and action.
  ///
  /// When `null`, every structurally valid action is allowed.
  final JsonTreeCanEdit? canEdit;

  /// Whether editing keyboard shortcuts are enabled while editable.
  final bool enableEditShortcuts;

  /// Called whenever an edit is rejected by validation.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// How inline editor drafts are converted to JSON values.
  final JsonTreeValueTyping valueTyping;

  /// Where edits are presented (`auto` / `inline` / `modal`).
  final JsonTreeEditorPresentation editorPresentation;

  /// Builds the body of the modal node editor.
  final JsonTreeValueEditorBuilder? valueEditorBuilder;

  /// Returns a copy with the given fields replaced.
  ///
  /// Nullable fields keep their current value when omitted; there is no way
  /// to clear them with `copyWith`.
  JsonTreeOptions copyWith({
    JsonTreeFormat? format,
    double? indentWidth,
    int? initialExpandDepth,
    int? chunkSize,
    bool? showDefaultRowActions,
    JsonTreeRowActionsBuilder? rowActionsBuilder,
    JsonTreeRowBuilder? rowBuilder,
    JsonTreeValueBuilder? valueBuilder,
    bool? enableContextMenu,
    JsonTreeContextMenuBuilder? contextMenuBuilder,
    ValueChanged<String>? onLinkTap,
    ValueChanged<JsonNode>? onNodeTap,
    bool? enableSelection,
    bool? showSelectionBar,
    JsonTreeSelectionBarPlacement? selectionBarPlacement,
    JsonTreeSelectionBarBuilder? selectionBarBuilder,
    bool? showFooter,
    JsonTreeFooterBuilder? footerBuilder,
    bool? showSearchMarkers,
    bool? expandOnRowTap,
    JsonTreeRowActionsVisibility? rowActionsVisibility,
    bool? selectOnRowTap,
    bool? enableTextSelection,
    ScrollController? scrollController,
    ScrollController? horizontalScrollController,
    JsonTreeValueOverflow? valueOverflow,
    double? maxRowWidth,
    ScrollPhysics? scrollPhysics,
    EdgeInsetsGeometry? padding,
    String? copyIndent,
    List<JsonTreePathFormat>? copyPathFormats,
    JsonTreeFullValueBuilder? fullValueBuilder,
    bool? showStickyParents,
    int? maxStickyParents,
    JsonTreeCanEdit? canEdit,
    bool? enableEditShortcuts,
    ValueChanged<JsonEditResult>? onEditRejected,
    JsonTreeValueTyping? valueTyping,
    JsonTreeEditorPresentation? editorPresentation,
    JsonTreeValueEditorBuilder? valueEditorBuilder,
  }) {
    return JsonTreeOptions(
      format: format ?? this.format,
      indentWidth: indentWidth ?? this.indentWidth,
      initialExpandDepth: initialExpandDepth ?? this.initialExpandDepth,
      chunkSize: chunkSize ?? this.chunkSize,
      showDefaultRowActions:
          showDefaultRowActions ?? this.showDefaultRowActions,
      rowActionsBuilder: rowActionsBuilder ?? this.rowActionsBuilder,
      rowBuilder: rowBuilder ?? this.rowBuilder,
      valueBuilder: valueBuilder ?? this.valueBuilder,
      enableContextMenu: enableContextMenu ?? this.enableContextMenu,
      contextMenuBuilder: contextMenuBuilder ?? this.contextMenuBuilder,
      onLinkTap: onLinkTap ?? this.onLinkTap,
      onNodeTap: onNodeTap ?? this.onNodeTap,
      enableSelection: enableSelection ?? this.enableSelection,
      showSelectionBar: showSelectionBar ?? this.showSelectionBar,
      selectionBarPlacement:
          selectionBarPlacement ?? this.selectionBarPlacement,
      selectionBarBuilder: selectionBarBuilder ?? this.selectionBarBuilder,
      showFooter: showFooter ?? this.showFooter,
      footerBuilder: footerBuilder ?? this.footerBuilder,
      showSearchMarkers: showSearchMarkers ?? this.showSearchMarkers,
      expandOnRowTap: expandOnRowTap ?? this.expandOnRowTap,
      rowActionsVisibility: rowActionsVisibility ?? this.rowActionsVisibility,
      selectOnRowTap: selectOnRowTap ?? this.selectOnRowTap,
      enableTextSelection: enableTextSelection ?? this.enableTextSelection,
      scrollController: scrollController ?? this.scrollController,
      horizontalScrollController:
          horizontalScrollController ?? this.horizontalScrollController,
      valueOverflow: valueOverflow ?? this.valueOverflow,
      maxRowWidth: maxRowWidth ?? this.maxRowWidth,
      scrollPhysics: scrollPhysics ?? this.scrollPhysics,
      padding: padding ?? this.padding,
      copyIndent: copyIndent ?? this.copyIndent,
      copyPathFormats: copyPathFormats ?? this.copyPathFormats,
      fullValueBuilder: fullValueBuilder ?? this.fullValueBuilder,
      showStickyParents: showStickyParents ?? this.showStickyParents,
      maxStickyParents: maxStickyParents ?? this.maxStickyParents,
      canEdit: canEdit ?? this.canEdit,
      enableEditShortcuts: enableEditShortcuts ?? this.enableEditShortcuts,
      onEditRejected: onEditRejected ?? this.onEditRejected,
      valueTyping: valueTyping ?? this.valueTyping,
      editorPresentation: editorPresentation ?? this.editorPresentation,
      valueEditorBuilder: valueEditorBuilder ?? this.valueEditorBuilder,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeOptions &&
          format == other.format &&
          indentWidth == other.indentWidth &&
          initialExpandDepth == other.initialExpandDepth &&
          chunkSize == other.chunkSize &&
          showDefaultRowActions == other.showDefaultRowActions &&
          rowActionsBuilder == other.rowActionsBuilder &&
          rowBuilder == other.rowBuilder &&
          valueBuilder == other.valueBuilder &&
          enableContextMenu == other.enableContextMenu &&
          contextMenuBuilder == other.contextMenuBuilder &&
          onLinkTap == other.onLinkTap &&
          onNodeTap == other.onNodeTap &&
          enableSelection == other.enableSelection &&
          showSelectionBar == other.showSelectionBar &&
          selectionBarPlacement == other.selectionBarPlacement &&
          selectionBarBuilder == other.selectionBarBuilder &&
          showFooter == other.showFooter &&
          footerBuilder == other.footerBuilder &&
          showSearchMarkers == other.showSearchMarkers &&
          expandOnRowTap == other.expandOnRowTap &&
          rowActionsVisibility == other.rowActionsVisibility &&
          selectOnRowTap == other.selectOnRowTap &&
          enableTextSelection == other.enableTextSelection &&
          scrollController == other.scrollController &&
          horizontalScrollController == other.horizontalScrollController &&
          valueOverflow == other.valueOverflow &&
          maxRowWidth == other.maxRowWidth &&
          scrollPhysics == other.scrollPhysics &&
          padding == other.padding &&
          copyIndent == other.copyIndent &&
          listEquals(copyPathFormats, other.copyPathFormats) &&
          fullValueBuilder == other.fullValueBuilder &&
          showStickyParents == other.showStickyParents &&
          maxStickyParents == other.maxStickyParents &&
          canEdit == other.canEdit &&
          enableEditShortcuts == other.enableEditShortcuts &&
          onEditRejected == other.onEditRejected &&
          valueTyping == other.valueTyping &&
          editorPresentation == other.editorPresentation &&
          valueEditorBuilder == other.valueEditorBuilder;

  @override
  int get hashCode => Object.hashAll([
    format,
    indentWidth,
    initialExpandDepth,
    chunkSize,
    showDefaultRowActions,
    rowActionsBuilder,
    rowBuilder,
    valueBuilder,
    enableContextMenu,
    contextMenuBuilder,
    onLinkTap,
    onNodeTap,
    enableSelection,
    showSelectionBar,
    selectionBarPlacement,
    selectionBarBuilder,
    showFooter,
    footerBuilder,
    showSearchMarkers,
    expandOnRowTap,
    rowActionsVisibility,
    selectOnRowTap,
    enableTextSelection,
    scrollController,
    horizontalScrollController,
    valueOverflow,
    maxRowWidth,
    scrollPhysics,
    padding,
    copyIndent,
    Object.hashAll(copyPathFormats),
    fullValueBuilder,
    showStickyParents,
    maxStickyParents,
    canEdit,
    enableEditShortcuts,
    onEditRejected,
    valueTyping,
    editorPresentation,
    valueEditorBuilder,
  ]);
}

/// Typed behavior settings for a `JsonCode` pane.
@immutable
class JsonCodeOptions {
  /// Creates code options. [indentSpaces] must be positive.
  const JsonCodeOptions({
    this.indentSpaces = 4,
    this.showIndentGuides = false,
    this.indentGuideStyle = JsonTreeGuideStyle.defaults,
    this.autoIndent = true,
    this.tabIndents = false,
    this.onEditRejected,
  }) : assert(indentSpaces > 0, 'indentSpaces must be positive');

  /// Number of literal spaces per indent level when pretty-printing.
  ///
  /// Defaults to **4**. Used for the read-only source, the opening draft,
  /// pristine-draft comparison, Format, and the Indent/Outdent commands.
  /// Minify stays compact. Changing the count refreshes generated text but
  /// leaves a user-edited draft untouched until Format or Revert. Tree
  /// indent width (`JsonTreeOptions.indentWidth`) never affects this.
  final int indentSpaces;

  /// Whether vertical indent guides are painted in the viewer and editor.
  ///
  /// Off by default to preserve the plain appearance. Guides align with the
  /// actual leading whitespace of each (possibly incomplete) draft line and
  /// are painted for visible lines only.
  final bool showIndentGuides;

  /// Appearance of the Code indent guides (pattern, width, color).
  ///
  /// Shares [JsonTreeGuideStyle] with the tree; the style's `visible` flag
  /// must also be true for guides to paint (see [showIndentGuides]).
  final JsonTreeGuideStyle indentGuideStyle;

  /// Whether Enter carries the current indentation into the new line and
  /// adds one [indentSpaces] level after an opening `{` or `[` outside a
  /// string. Defaults to `true`.
  final bool autoIndent;

  /// Whether Tab and Shift+Tab indent/outdent instead of moving focus.
  ///
  /// Defaults to `false`, which keeps normal Tab focus traversal. When
  /// `true`, Tab indents the caret line (or every line touched by a
  /// selection) by [indentSpaces] spaces and Shift+Tab outdents by up to
  /// one level; each command is one local typing-undo step. Press Escape
  /// to leave the editor by keyboard (focus returns to the enclosing
  /// scope) or to close the Find panel first when it is open.
  final bool tabIndents;

  /// Called when the controller rejects an applied draft.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// Indentation string for [indentSpaces].
  String get indent => ' ' * indentSpaces;

  /// Returns a copy with the given fields replaced.
  JsonCodeOptions copyWith({
    int? indentSpaces,
    bool? showIndentGuides,
    JsonTreeGuideStyle? indentGuideStyle,
    bool? autoIndent,
    bool? tabIndents,
    ValueChanged<JsonEditResult>? onEditRejected,
  }) => JsonCodeOptions(
    indentSpaces: indentSpaces ?? this.indentSpaces,
    showIndentGuides: showIndentGuides ?? this.showIndentGuides,
    indentGuideStyle: indentGuideStyle ?? this.indentGuideStyle,
    autoIndent: autoIndent ?? this.autoIndent,
    tabIndents: tabIndents ?? this.tabIndents,
    onEditRejected: onEditRejected ?? this.onEditRejected,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonCodeOptions &&
          indentSpaces == other.indentSpaces &&
          showIndentGuides == other.showIndentGuides &&
          indentGuideStyle == other.indentGuideStyle &&
          autoIndent == other.autoIndent &&
          tabIndents == other.tabIndents &&
          onEditRejected == other.onEditRejected;

  @override
  int get hashCode => Object.hash(
    indentSpaces,
    showIndentGuides,
    indentGuideStyle,
    autoIndent,
    tabIndents,
    onEditRejected,
  );
}

/// Typed behavior settings for a `JsonTable` pane.
@immutable
class JsonTableOptions {
  /// Creates table options.
  const JsonTableOptions({
    this.columnWidth = 160,
    this.maxColumns = 24,
    this.flattenNested = true,
    this.targetPath,
    this.enableRowSelection = false,
    this.showSelectionBar = true,
    this.showRowActions = true,
    this.rowActionsVisibility = JsonTreeRowActionsVisibility.hoverOrFocus,
    this.valueBuilder,
    this.valueTyping = JsonTreeValueTyping.preserve,
    this.canEdit,
    this.onEditRejected,
    this.onCopyValue,
    this.onCopyPath,
  }) : assert(maxColumns >= 1, 'maxColumns must be at least 1');

  /// Data column width in logical pixels, with a 64 pixel minimum applied
  /// by the widget.
  final double columnWidth;

  /// Maximum number of data columns shown (extra leaf paths collapse into
  /// a final overflow indicator column).
  final int maxColumns;

  /// Whether nested objects/arrays flatten into leaf-path columns.
  ///
  /// When `false`, columns are the rows' direct keys only and collection
  /// cells show a read-only summary.
  final bool flattenNested;

  /// Typed path segments (`String` keys and `int` indices) of the array to
  /// tabulate, or `null` to tabulate an array-of-objects root (or, for an
  /// object root, the first array of objects with the on-widget picker).
  ///
  /// Unlike node ids, typed segments survive a root replacement such as
  /// Code Apply, so the same array can be re-resolved by location.
  final List<Object>? targetPath;

  /// Whether whole-row multi-selection is enabled (off by default).
  ///
  /// When enabled, rows show checkboxes with a tri-state header checkbox,
  /// Shift-click ranges in displayed order, and a selection bar with
  /// JSON-array copy and (when editable) Duplicate/Remove. Selection is
  /// tracked by node id in the `JsonTableSession`, kept through sorting,
  /// intersected with remaining rows when filtering changes, and cleared
  /// when the target array changes or on a fresh load.
  final bool enableRowSelection;

  /// Whether the built-in row-selection bar is shown while rows are
  /// selected. Requires [enableRowSelection].
  final bool showSelectionBar;

  /// Whether each row shows hover/focus row actions.
  final bool showRowActions;

  /// When the row action bar is shown.
  final JsonTreeRowActionsVisibility rowActionsVisibility;

  /// Custom value presentation shared with tree mode.
  final JsonTreeValueBuilder? valueBuilder;

  /// How to interpret primitive cell input. New properties always infer.
  final JsonTreeValueTyping valueTyping;

  /// Host permissions for editing cells and rows.
  final JsonTreeCanEdit? canEdit;

  /// Called when the document controller rejects a cell or row edit.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// Copies a row node's value/subtree; the table copies to the system
  /// clipboard itself when omitted (and no `onJsonCopied` is supplied).
  final ValueChanged<JsonNode>? onCopyValue;

  /// Copies a row node's path; the table copies to the system clipboard
  /// itself when omitted (and no `onPathCopied` is supplied).
  final ValueChanged<JsonNode>? onCopyPath;

  /// Returns a copy with the given fields replaced.
  JsonTableOptions copyWith({
    double? columnWidth,
    int? maxColumns,
    bool? flattenNested,
    List<Object>? targetPath,
    bool? enableRowSelection,
    bool? showSelectionBar,
    bool? showRowActions,
    JsonTreeRowActionsVisibility? rowActionsVisibility,
    JsonTreeValueBuilder? valueBuilder,
    JsonTreeValueTyping? valueTyping,
    JsonTreeCanEdit? canEdit,
    ValueChanged<JsonEditResult>? onEditRejected,
    ValueChanged<JsonNode>? onCopyValue,
    ValueChanged<JsonNode>? onCopyPath,
  }) {
    return JsonTableOptions(
      columnWidth: columnWidth ?? this.columnWidth,
      maxColumns: maxColumns ?? this.maxColumns,
      flattenNested: flattenNested ?? this.flattenNested,
      targetPath: targetPath ?? this.targetPath,
      enableRowSelection: enableRowSelection ?? this.enableRowSelection,
      showSelectionBar: showSelectionBar ?? this.showSelectionBar,
      showRowActions: showRowActions ?? this.showRowActions,
      rowActionsVisibility: rowActionsVisibility ?? this.rowActionsVisibility,
      valueBuilder: valueBuilder ?? this.valueBuilder,
      valueTyping: valueTyping ?? this.valueTyping,
      canEdit: canEdit ?? this.canEdit,
      onEditRejected: onEditRejected ?? this.onEditRejected,
      onCopyValue: onCopyValue ?? this.onCopyValue,
      onCopyPath: onCopyPath ?? this.onCopyPath,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTableOptions &&
          columnWidth == other.columnWidth &&
          maxColumns == other.maxColumns &&
          flattenNested == other.flattenNested &&
          listEquals(targetPath, other.targetPath) &&
          enableRowSelection == other.enableRowSelection &&
          showSelectionBar == other.showSelectionBar &&
          showRowActions == other.showRowActions &&
          rowActionsVisibility == other.rowActionsVisibility &&
          valueBuilder == other.valueBuilder &&
          valueTyping == other.valueTyping &&
          canEdit == other.canEdit &&
          onEditRejected == other.onEditRejected &&
          onCopyValue == other.onCopyValue &&
          onCopyPath == other.onCopyPath;

  @override
  int get hashCode => Object.hashAll([
    columnWidth,
    maxColumns,
    flattenNested,
    targetPath == null ? null : Object.hashAll(targetPath!),
    enableRowSelection,
    showSelectionBar,
    showRowActions,
    rowActionsVisibility,
    valueBuilder,
    valueTyping,
    canEdit,
    onEditRejected,
    onCopyValue,
    onCopyPath,
  ]);
}
