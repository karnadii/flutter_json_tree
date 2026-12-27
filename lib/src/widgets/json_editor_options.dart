import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json_duration.dart';
import '../core/json_node.dart';
import '../core/json_path_format.dart';
import '../core/json_tree_format.dart';
import '../theme/json_editor_guide_style.dart';
import 'json_editor_value_display.dart';
import 'json_tree_context_menu.dart';
import 'json_tree_row_data.dart';
import 'json_tree_selection_bar.dart';
import 'json_tree_slot_builders.dart';
import 'json_value_typing.dart';
import 'row_actions.dart';

/// Builds custom trailing action widgets for a tree row.
typedef JsonTreeRowActionsBuilder = List<Widget> Function(
  BuildContext context,
  JsonNode node,
  Color iconColor,
);

/// Builds a custom error view when parsing fails.
typedef JsonEditorErrorBuilder = Widget Function(
  BuildContext context,
  Object error,
  StackTrace? stackTrace,
);

/// Tells how a number stores a duration, or `null` when it is none.
typedef JsonDurationFormatResolver = JsonDurationFormat? Function(
  JsonNode node,
);

/// Tells how a string refers to another node, or `null` when it does not.
typedef JsonReferenceFormatResolver = JsonPathFormat? Function(JsonNode node);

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
final class JsonTreeOptions {
  /// Creates tree options.
  const JsonTreeOptions({
    this.format = JsonTreeFormat.defaults,
    this.indentWidth,
    this.initialExpandDepth,
    this.chunkSize,
    bool showRowActions = true,
    @Deprecated('Use showRowActions. Will be removed in 1.0.0.')
    bool? showDefaultRowActions,
    this.rowActionsBuilder,
    this.rowBuilder,
    this.valueBuilder,
    this.showColorSwatches = true,
    this.showDateTimeIcons = true,
    this.durationFormat,
    this.referenceFormat,
    this.enableContextMenu = true,
    this.contextMenuBuilder,
    this.onLinkTap,
    this.onNodeTap,
    this.enableSelection = false,
    this.selectionBarPlacement = JsonEditorSelectionBarPlacement.toolbar,
    this.showSearchMarkers = true,
    this.expandOnRowTap = true,
    this.rowActionsVisibility = JsonEditorRowActionsVisibility.hoverOrFocus,
    this.selectOnRowTap = false,
    this.enableTextSelection = false,
    this.scrollController,
    this.horizontalScrollController,
    this.valueOverflow = JsonTreeValueOverflow.ellipsis,
    this.maxRowWidth = 20000,
    this.scrollPhysics,
    this.padding,
    this.copyIndent,
    this.copyPathFormats = const [JsonPathFormat.jsonPath],
    this.fullValueBuilder,
    this.showStickyParents = false,
    this.maxStickyParents = 5,
    this.enableEditShortcuts = true,
    this.valueTyping = JsonValueTyping.preserve,
    this.editorPresentation = JsonTreeEditorPresentation.auto,
    this.valueEditorBuilder,
    this.noMatchesBuilder,
  }) : showRowActions = showDefaultRowActions ?? showRowActions,
       assert(maxRowWidth > 0, 'maxRowWidth must be positive'),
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

  /// How many children an array or object can have before Tree shows them in
  /// pages of this size, or `null` (the default) for no pages.
  ///
  /// Each page is one row, such as `[100 … 199]` or `{entries maple … oak}`,
  /// that opens its part of the children. Search and reveal open the pages
  /// they need. Collections at least twice this size start collapsed.
  ///
  /// When set on a controlled tree, the supplied session's chunk size is
  /// updated to match.
  final int? chunkSize;

  /// Whether built-in copy row actions are shown.
  final bool showRowActions;

  /// The old name of [showRowActions].
  @Deprecated('Use showRowActions. Will be removed in 1.0.0.')
  bool get showDefaultRowActions => showRowActions;

  /// Extra row actions.
  final JsonTreeRowActionsBuilder? rowActionsBuilder;

  /// Custom row content.
  final JsonTreeRowBuilder? rowBuilder;

  /// Custom value display for primitive values and collapsed collections.
  final JsonEditorValueBuilder? valueBuilder;

  /// Whether hex color strings (`#RGB`, `#RGBA`, `#RRGGBB`, `#RRGGBBAA`) render
  /// an inline color swatch that opens the color picker when editable.
  ///
  /// When [valueBuilder] returns a non-null `JsonEditorValueDisplay` for a
  /// node, that custom display takes precedence.
  final bool showColorSwatches;

  /// Whether dates, times, and durations have a small icon that opens their
  /// picker when editable.
  ///
  /// These are ISO-style strings such as `2026-05-01T09:30` and `PT1H30M`, and
  /// the numbers for which [durationFormat] returns a unit.
  ///
  /// When [valueBuilder] returns a non-null `JsonEditorValueDisplay` for a
  /// node, that custom display takes precedence.
  final bool showDateTimeIcons;

  /// Tells which numbers are durations, and in which unit.
  ///
  /// They get the duration picker, which writes the same unit back. Return
  /// `null` for every other number. `JsonDurationFormat.ofKey` reads the unit
  /// from keys such as `timeoutMs`:
  ///
  /// ```dart
  /// durationFormat: (node) => JsonDurationFormat.ofKey(node.key),
  /// ```
  ///
  /// Text such as `PT1H30M` needs no format.
  final JsonDurationFormatResolver? durationFormat;

  /// Tells which strings are references to another node of the document, and
  /// how they are written.
  ///
  /// They get a link icon. It opens a window to pick another node, or goes to
  /// the node when the view is read-only. Both are in the menu too.
  ///
  /// When omitted, these are the strings that start with `#/`, and an empty
  /// `$ref`. Return `null` for every string that is no reference; `(_) => null`
  /// turns references off:
  ///
  /// ```dart
  /// referenceFormat: (node) =>
  ///     node.key == 'target' ? JsonPathFormat.jsonPath : null,
  /// ```
  final JsonReferenceFormatResolver? referenceFormat;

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

  /// Where the built-in selection bar is placed when shown.
  ///
  /// The selection bar's visibility flag (`JsonTree.showSelectionBar`) and
  /// its builder (`JsonTree.selectionBarBuilder`) live on the widget.
  final JsonEditorSelectionBarPlacement selectionBarPlacement;

  /// Whether search-match markers are painted on the scrollbar.
  final bool showSearchMarkers;

  /// Whether tapping anywhere on a collection row toggles expansion.
  final bool expandOnRowTap;

  /// When row overlay actions are shown.
  final JsonEditorRowActionsVisibility rowActionsVisibility;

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
  final List<JsonPathFormat> copyPathFormats;

  /// Builds custom content for the "Show full value" dialog.
  final JsonTreeFullValueBuilder? fullValueBuilder;

  /// Whether ancestor collection rows stay pinned above the viewport.
  final bool showStickyParents;

  /// Maximum number of pinned ancestor rows kept when [showStickyParents]
  /// is `true`.
  ///
  /// A low viewport keeps fewer, so at least two rows of the list stay in
  /// view.
  final int maxStickyParents;

  /// Whether editing keyboard shortcuts are enabled while editable.
  final bool enableEditShortcuts;

  /// How inline editor drafts are converted to JSON values.
  final JsonValueTyping valueTyping;

  /// Where edits are presented (`auto` / `inline` / `modal`).
  final JsonTreeEditorPresentation editorPresentation;

  /// Builds the body of the modal node editor.
  final JsonTreeValueEditorBuilder? valueEditorBuilder;

  /// Builds the placeholder shown when a tree search hides every row.
  ///
  /// When omitted, `JsonEditorStrings.noMatches` is shown.
  final JsonTreeNoMatchesBuilder? noMatchesBuilder;

  /// Returns a copy with the given fields replaced.
  ///
  /// For every nullable field, omit the parameter to keep the current
  /// value, pass `() => null` to clear it back to `null`, or pass
  /// `() => value` to set it. Non-nullable fields use the usual
  /// `parameter ?? this.field` convention.
  JsonTreeOptions copyWith({
    JsonTreeFormat? format,
    ValueGetter<double?>? indentWidth,
    ValueGetter<int?>? initialExpandDepth,
    ValueGetter<int?>? chunkSize,
    bool? showRowActions,
    @Deprecated('Use showRowActions. Will be removed in 1.0.0.')
    bool? showDefaultRowActions,
    ValueGetter<JsonTreeRowActionsBuilder?>? rowActionsBuilder,
    ValueGetter<JsonTreeRowBuilder?>? rowBuilder,
    ValueGetter<JsonEditorValueBuilder?>? valueBuilder,
    bool? showColorSwatches,
    bool? showDateTimeIcons,
    ValueGetter<JsonDurationFormatResolver?>? durationFormat,
    ValueGetter<JsonReferenceFormatResolver?>? referenceFormat,
    bool? enableContextMenu,
    ValueGetter<JsonTreeContextMenuBuilder?>? contextMenuBuilder,
    ValueGetter<ValueChanged<String>?>? onLinkTap,
    ValueGetter<ValueChanged<JsonNode>?>? onNodeTap,
    bool? enableSelection,
    JsonEditorSelectionBarPlacement? selectionBarPlacement,
    bool? showSearchMarkers,
    bool? expandOnRowTap,
    JsonEditorRowActionsVisibility? rowActionsVisibility,
    bool? selectOnRowTap,
    bool? enableTextSelection,
    ValueGetter<ScrollController?>? scrollController,
    ValueGetter<ScrollController?>? horizontalScrollController,
    JsonTreeValueOverflow? valueOverflow,
    double? maxRowWidth,
    ValueGetter<ScrollPhysics?>? scrollPhysics,
    ValueGetter<EdgeInsetsGeometry?>? padding,
    ValueGetter<String?>? copyIndent,
    List<JsonPathFormat>? copyPathFormats,
    ValueGetter<JsonTreeFullValueBuilder?>? fullValueBuilder,
    bool? showStickyParents,
    int? maxStickyParents,
    bool? enableEditShortcuts,
    JsonValueTyping? valueTyping,
    JsonTreeEditorPresentation? editorPresentation,
    ValueGetter<JsonTreeValueEditorBuilder?>? valueEditorBuilder,
    ValueGetter<JsonTreeNoMatchesBuilder?>? noMatchesBuilder,
  }) {
    return JsonTreeOptions(
      format: format ?? this.format,
      indentWidth: indentWidth == null ? this.indentWidth : indentWidth(),
      initialExpandDepth: initialExpandDepth == null
          ? this.initialExpandDepth
          : initialExpandDepth(),
      chunkSize: chunkSize == null ? this.chunkSize : chunkSize(),
      showRowActions:
          showRowActions ?? showDefaultRowActions ?? this.showRowActions,
      rowActionsBuilder: rowActionsBuilder == null
          ? this.rowActionsBuilder
          : rowActionsBuilder(),
      rowBuilder: rowBuilder == null ? this.rowBuilder : rowBuilder(),
      valueBuilder: valueBuilder == null ? this.valueBuilder : valueBuilder(),
      showColorSwatches: showColorSwatches ?? this.showColorSwatches,
      showDateTimeIcons: showDateTimeIcons ?? this.showDateTimeIcons,
      durationFormat: durationFormat == null
          ? this.durationFormat
          : durationFormat(),
      referenceFormat: referenceFormat == null
          ? this.referenceFormat
          : referenceFormat(),
      enableContextMenu: enableContextMenu ?? this.enableContextMenu,
      contextMenuBuilder: contextMenuBuilder == null
          ? this.contextMenuBuilder
          : contextMenuBuilder(),
      onLinkTap: onLinkTap == null ? this.onLinkTap : onLinkTap(),
      onNodeTap: onNodeTap == null ? this.onNodeTap : onNodeTap(),
      enableSelection: enableSelection ?? this.enableSelection,
      selectionBarPlacement:
          selectionBarPlacement ?? this.selectionBarPlacement,
      showSearchMarkers: showSearchMarkers ?? this.showSearchMarkers,
      expandOnRowTap: expandOnRowTap ?? this.expandOnRowTap,
      rowActionsVisibility: rowActionsVisibility ?? this.rowActionsVisibility,
      selectOnRowTap: selectOnRowTap ?? this.selectOnRowTap,
      enableTextSelection: enableTextSelection ?? this.enableTextSelection,
      scrollController: scrollController == null
          ? this.scrollController
          : scrollController(),
      horizontalScrollController: horizontalScrollController == null
          ? this.horizontalScrollController
          : horizontalScrollController(),
      valueOverflow: valueOverflow ?? this.valueOverflow,
      maxRowWidth: maxRowWidth ?? this.maxRowWidth,
      scrollPhysics: scrollPhysics == null
          ? this.scrollPhysics
          : scrollPhysics(),
      padding: padding == null ? this.padding : padding(),
      copyIndent: copyIndent == null ? this.copyIndent : copyIndent(),
      copyPathFormats: copyPathFormats ?? this.copyPathFormats,
      fullValueBuilder: fullValueBuilder == null
          ? this.fullValueBuilder
          : fullValueBuilder(),
      showStickyParents: showStickyParents ?? this.showStickyParents,
      maxStickyParents: maxStickyParents ?? this.maxStickyParents,
      enableEditShortcuts: enableEditShortcuts ?? this.enableEditShortcuts,
      valueTyping: valueTyping ?? this.valueTyping,
      editorPresentation: editorPresentation ?? this.editorPresentation,
      valueEditorBuilder: valueEditorBuilder == null
          ? this.valueEditorBuilder
          : valueEditorBuilder(),
      noMatchesBuilder: noMatchesBuilder == null
          ? this.noMatchesBuilder
          : noMatchesBuilder(),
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
          showRowActions == other.showRowActions &&
          rowActionsBuilder == other.rowActionsBuilder &&
          rowBuilder == other.rowBuilder &&
          valueBuilder == other.valueBuilder &&
          showColorSwatches == other.showColorSwatches &&
          showDateTimeIcons == other.showDateTimeIcons &&
          durationFormat == other.durationFormat &&
          referenceFormat == other.referenceFormat &&
          enableContextMenu == other.enableContextMenu &&
          contextMenuBuilder == other.contextMenuBuilder &&
          onLinkTap == other.onLinkTap &&
          onNodeTap == other.onNodeTap &&
          enableSelection == other.enableSelection &&
          selectionBarPlacement == other.selectionBarPlacement &&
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
          enableEditShortcuts == other.enableEditShortcuts &&
          valueTyping == other.valueTyping &&
          editorPresentation == other.editorPresentation &&
          valueEditorBuilder == other.valueEditorBuilder &&
          noMatchesBuilder == other.noMatchesBuilder;

  @override
  int get hashCode => Object.hashAll([
    format,
    indentWidth,
    initialExpandDepth,
    chunkSize,
    showRowActions,
    rowActionsBuilder,
    rowBuilder,
    valueBuilder,
    showColorSwatches,
    showDateTimeIcons,
    durationFormat,
    referenceFormat,
    enableContextMenu,
    contextMenuBuilder,
    onLinkTap,
    onNodeTap,
    enableSelection,
    selectionBarPlacement,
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
    enableEditShortcuts,
    valueTyping,
    editorPresentation,
    valueEditorBuilder,
    noMatchesBuilder,
  ]);
}

/// Typed behavior settings for a `JsonCode` pane.
@immutable
final class JsonCodeOptions {
  /// Creates code options. [indentSpaces] must be positive.
  const JsonCodeOptions({
    this.indentSpaces = 2,
    this.showIndentGuides = true,
    this.indentGuideStyle = JsonEditorGuideStyle.defaults,
    this.autoIndent = true,
    this.autoClosePairs = true,
    this.tabIndents = true,
    this.showSuggestions = true,
    this.showLineNumbers = true,
    this.enableFolding = true,
    this.autoApply = false,
  }) : assert(indentSpaces > 0, 'indentSpaces must be positive');

  /// Number of literal spaces per indent level when pretty-printing.
  ///
  /// Defaults to **2**. Used for the read-only source, the opening draft,
  /// pristine-draft comparison, Format, and the Indent/Outdent commands.
  /// Minify stays compact. Changing the count refreshes generated text but
  /// leaves a user-edited draft untouched until Format or Revert. Tree
  /// indent width (`JsonTreeOptions.indentWidth`) never affects this.
  final int indentSpaces;

  /// Whether vertical indent guides are painted in the viewer and editor.
  ///
  /// On by default. Guides align with the actual leading whitespace of each
  /// (possibly incomplete) draft line and are painted for visible lines only.
  final bool showIndentGuides;

  /// Appearance of the Code indent guides (pattern, width, color).
  ///
  /// Shares [JsonEditorGuideStyle] with the tree; the style's `visible` flag
  /// must also be true for guides to paint (see [showIndentGuides]).
  final JsonEditorGuideStyle indentGuideStyle;

  /// Whether a new line starts below the text of the one before it, one
  /// [indentSpaces] level deeper after an opening `{` or `[`.
  ///
  /// A closing bracket on a line of its own moves back to the line that it
  /// closes, and Backspace removes indentation one level at a time. Defaults
  /// to `true`.
  final bool autoIndent;

  /// Whether brackets and quotes come in pairs.
  ///
  /// Typing `{`, `[`, or `"` adds the closing one too, or puts the pair
  /// around the selected text. Typing the closing one moves past it, and
  /// Backspace removes an empty pair as a whole. Defaults to `true`.
  ///
  /// A `'` where JSON needs a quote types `"`, whatever this is.
  final bool autoClosePairs;

  /// Whether Tab and Shift+Tab indent/outdent instead of moving focus.
  ///
  /// Defaults to `true`: Tab adds [indentSpaces] spaces at the caret, or
  /// before every line touched by a selection, and Shift+Tab removes up to
  /// one level; each command is one local typing-undo step. Press Escape
  /// to leave the editor by keyboard (focus returns to the enclosing
  /// scope) or to close the Find panel first when it is open. With `false`,
  /// Tab moves the focus as it does elsewhere.
  final bool tabIndents;

  /// Whether a list at the caret offers what fits while the user types.
  ///
  /// It has the keys and allowed values of the `schema`, and the keys that
  /// objects at the same place in the document use. The arrow keys and Enter
  /// or Tab pick one, and Ctrl+Space opens the list. Defaults to `true`.
  final bool showSuggestions;

  /// Whether each line shows its number. Defaults to `true`.
  final bool showLineNumbers;

  /// Whether objects and arrays can be folded: a chevron beside their first
  /// line, and Expand all and Collapse all in the toolbar.
  ///
  /// Defaults to `true`. Turning it off opens every fold. With line numbers
  /// off too, the text starts at the edge of the pane.
  final bool enableFolding;

  /// Whether typing reaches the document by itself, after a short pause.
  ///
  /// Defaults to `false`: the user applies a finished draft with Apply or
  /// `Ctrl`/`Cmd`+`Enter`. With `true` there is no Apply step, so a Tree or
  /// Table on the same document follows while the user types. Each pause is
  /// one step for undo, which also brings back the text as it was typed.
  /// Text that is not valid JSON, or that the validator refuses, waits in
  /// the editor until it is fixed or reverted.
  final bool autoApply;

  /// Indentation string for [indentSpaces].
  String get indent => ' ' * indentSpaces;

  /// Returns a copy with the given fields replaced.
  ///
  /// This group has no nullable fields, so omitted parameters keep their
  /// current values.
  JsonCodeOptions copyWith({
    int? indentSpaces,
    bool? showIndentGuides,
    JsonEditorGuideStyle? indentGuideStyle,
    bool? autoIndent,
    bool? autoClosePairs,
    bool? tabIndents,
    bool? showSuggestions,
    bool? showLineNumbers,
    bool? enableFolding,
    bool? autoApply,
  }) => JsonCodeOptions(
    indentSpaces: indentSpaces ?? this.indentSpaces,
    showIndentGuides: showIndentGuides ?? this.showIndentGuides,
    indentGuideStyle: indentGuideStyle ?? this.indentGuideStyle,
    autoIndent: autoIndent ?? this.autoIndent,
    autoClosePairs: autoClosePairs ?? this.autoClosePairs,
    tabIndents: tabIndents ?? this.tabIndents,
    showSuggestions: showSuggestions ?? this.showSuggestions,
    showLineNumbers: showLineNumbers ?? this.showLineNumbers,
    enableFolding: enableFolding ?? this.enableFolding,
    autoApply: autoApply ?? this.autoApply,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonCodeOptions &&
          indentSpaces == other.indentSpaces &&
          showIndentGuides == other.showIndentGuides &&
          indentGuideStyle == other.indentGuideStyle &&
          autoIndent == other.autoIndent &&
          autoClosePairs == other.autoClosePairs &&
          tabIndents == other.tabIndents &&
          showSuggestions == other.showSuggestions &&
          showLineNumbers == other.showLineNumbers &&
          enableFolding == other.enableFolding &&
          autoApply == other.autoApply;

  @override
  int get hashCode => Object.hash(
    indentSpaces,
    showIndentGuides,
    indentGuideStyle,
    autoIndent,
    autoClosePairs,
    tabIndents,
    showSuggestions,
    showLineNumbers,
    enableFolding,
    autoApply,
  );
}

/// Typed behavior settings for a `JsonTable` pane.
@immutable
final class JsonTableOptions {
  /// Creates table options.
  const JsonTableOptions({
    this.columnWidth = 160,
    this.maxColumns = 24,
    this.resizableColumns = true,
    this.flattenNested = true,
    this.targetPath,
    bool enableSelection = false,
    @Deprecated('Use enableSelection. Will be removed in 1.0.0.')
    bool? enableRowSelection,
    this.selectOnRowTap = false,
    this.showRowActions = true,
    this.rowActionsVisibility = JsonEditorRowActionsVisibility.hoverOrFocus,
    this.valueBuilder,
    this.showColorSwatches = true,
    this.showDateTimeIcons = true,
    this.durationFormat,
    this.referenceFormat,
    this.valueTyping = JsonValueTyping.preserve,
    @Deprecated('Use JsonTable.onJsonCopied. Will be removed in 1.0.0.')
    this.onCopyValue,
    @Deprecated('Use JsonTable.onPathCopied. Will be removed in 1.0.0.')
    this.onCopyPath,
    this.copyIndent,
    this.copyPathFormats = const [JsonPathFormat.jsonPath],
    this.selectionBarPlacement = JsonEditorSelectionBarPlacement.toolbar,
  }) : enableSelection = enableRowSelection ?? enableSelection,
       assert(maxColumns >= 1, 'maxColumns must be at least 1'),
       assert(columnWidth > 0, 'columnWidth must be positive');

  /// Data column width in logical pixels, with a 64 pixel minimum applied
  /// by the widget.
  final double columnWidth;

  /// Maximum number of data columns shown (extra leaf paths collapse into
  /// a final overflow indicator column).
  final int maxColumns;

  /// Whether the user can drag the edge of a column header to resize the
  /// column, or double-tap it to fit the content.
  ///
  /// Defaults to `true`. `JsonTableSession.columnWidths` has the result.
  final bool resizableColumns;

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
  /// When enabled, rows support Ctrl/Cmd+click toggles, Shift-click ranges in
  /// displayed order, checkboxes (when `JsonEditorStyle.selectionIndicator` is
  /// `JsonEditorSelectionIndicator.checkbox`) or highlight accent bars (when
  /// `highlight`), and a selection bar with JSON-array copy and (when
  /// editable) Duplicate/Remove. Selection is tracked by node id in the
  /// `JsonTableSession`, kept through sorting, intersected with remaining rows
  /// when filtering changes, and cleared when the target array changes or on a
  /// fresh load.
  final bool enableSelection;

  /// The old name of [enableSelection].
  @Deprecated('Use enableSelection. Will be removed in 1.0.0.')
  bool get enableRowSelection => enableSelection;

  /// Whether a plain tap on a row selects it instead of starting a cell edit.
  ///
  /// Requires [enableSelection].
  final bool selectOnRowTap;

  /// Whether each row shows hover/focus row actions.
  final bool showRowActions;

  /// When the row action bar is shown.
  final JsonEditorRowActionsVisibility rowActionsVisibility;

  /// Custom value presentation shared with tree mode.
  final JsonEditorValueBuilder? valueBuilder;

  /// Whether hex color strings (`#RGB`, `#RGBA`, `#RRGGBB`, `#RRGGBBAA`) render
  /// an inline color swatch that opens the color picker when editable.
  ///
  /// When [valueBuilder] returns a non-null `JsonEditorValueDisplay` for a
  /// node, that custom display takes precedence.
  final bool showColorSwatches;

  /// Whether dates, times, and durations have a small icon that opens their
  /// picker when editable.
  ///
  /// These are ISO-style strings such as `2026-05-01T09:30` and `PT1H30M`, and
  /// the numbers for which [durationFormat] returns a unit.
  ///
  /// When [valueBuilder] returns a non-null `JsonEditorValueDisplay` for a
  /// node, that custom display takes precedence.
  final bool showDateTimeIcons;

  /// Tells which numbers are durations, and in which unit.
  ///
  /// They get the duration picker, which writes the same unit back. Return
  /// `null` for every other number. `JsonDurationFormat.ofKey` reads the unit
  /// from keys such as `timeoutMs`:
  ///
  /// ```dart
  /// durationFormat: (node) => JsonDurationFormat.ofKey(node.key),
  /// ```
  ///
  /// Text such as `PT1H30M` needs no format.
  final JsonDurationFormatResolver? durationFormat;

  /// Tells which strings are references to another node of the document, and
  /// how they are written.
  ///
  /// They get a link icon. It opens a window to pick another node, or goes to
  /// the node when the view is read-only. Both are in the menu too.
  ///
  /// When omitted, these are the strings that start with `#/`, and an empty
  /// `$ref`. Return `null` for every string that is no reference; `(_) => null`
  /// turns references off:
  ///
  /// ```dart
  /// referenceFormat: (node) =>
  ///     node.key == 'target' ? JsonPathFormat.jsonPath : null,
  /// ```
  final JsonReferenceFormatResolver? referenceFormat;

  /// How to interpret primitive cell input. New properties always infer.
  final JsonValueTyping valueTyping;

  /// Handles copying a value in place of the table, which then writes
  /// nothing to the clipboard.
  @Deprecated('Use JsonTable.onJsonCopied. Will be removed in 1.0.0.')
  final ValueChanged<JsonNode>? onCopyValue;

  /// Handles copying a path in place of the table, which then writes
  /// nothing to the clipboard.
  @Deprecated('Use JsonTable.onPathCopied. Will be removed in 1.0.0.')
  final ValueChanged<JsonNode>? onCopyPath;

  /// Optional indentation string used when copying JSON values.
  ///
  /// Same semantics as `JsonTreeOptions.copyIndent`: when `null` (the
  /// default for single-value copies and selection copies alike), copied
  /// JSON is compact single-line output; when set (for example `'  '`),
  /// copies are pretty-printed with that indentation.
  final String? copyIndent;

  /// Path formats offered when copying a row's path.
  ///
  /// Same semantics as `JsonTreeOptions.copyPathFormats`: the first entry
  /// is the format the table's copy-path actions use. Must not be empty.
  final List<JsonPathFormat> copyPathFormats;

  /// Where the built-in row-selection bar is placed when shown.
  ///
  /// Requires [enableSelection] and `JsonTable.showSelectionBar` (the
  /// visibility flag and builder live on the widget).
  final JsonEditorSelectionBarPlacement selectionBarPlacement;

  /// Returns a copy with the given fields replaced.
  ///
  /// For every nullable field, omit the parameter to keep the current
  /// value, pass `() => null` to clear it back to `null`, or pass
  /// `() => value` to set it. Non-nullable fields use the usual
  /// `parameter ?? this.field` convention.
  JsonTableOptions copyWith({
    double? columnWidth,
    int? maxColumns,
    bool? resizableColumns,
    bool? flattenNested,
    ValueGetter<List<Object>?>? targetPath,
    bool? enableSelection,
    @Deprecated('Use enableSelection. Will be removed in 1.0.0.')
    bool? enableRowSelection,
    bool? selectOnRowTap,
    bool? showRowActions,
    JsonEditorRowActionsVisibility? rowActionsVisibility,
    ValueGetter<JsonEditorValueBuilder?>? valueBuilder,
    bool? showColorSwatches,
    bool? showDateTimeIcons,
    ValueGetter<JsonDurationFormatResolver?>? durationFormat,
    ValueGetter<JsonReferenceFormatResolver?>? referenceFormat,
    JsonValueTyping? valueTyping,
    @Deprecated('Use JsonTable.onJsonCopied. Will be removed in 1.0.0.')
    ValueGetter<ValueChanged<JsonNode>?>? onCopyValue,
    @Deprecated('Use JsonTable.onPathCopied. Will be removed in 1.0.0.')
    ValueGetter<ValueChanged<JsonNode>?>? onCopyPath,
    ValueGetter<String?>? copyIndent,
    List<JsonPathFormat>? copyPathFormats,
    JsonEditorSelectionBarPlacement? selectionBarPlacement,
  }) {
    return JsonTableOptions(
      columnWidth: columnWidth ?? this.columnWidth,
      maxColumns: maxColumns ?? this.maxColumns,
      resizableColumns: resizableColumns ?? this.resizableColumns,
      flattenNested: flattenNested ?? this.flattenNested,
      targetPath: targetPath == null ? this.targetPath : targetPath(),
      enableSelection:
          enableSelection ?? enableRowSelection ?? this.enableSelection,
      selectOnRowTap: selectOnRowTap ?? this.selectOnRowTap,
      showRowActions: showRowActions ?? this.showRowActions,
      rowActionsVisibility: rowActionsVisibility ?? this.rowActionsVisibility,
      valueBuilder: valueBuilder == null ? this.valueBuilder : valueBuilder(),
      showColorSwatches: showColorSwatches ?? this.showColorSwatches,
      showDateTimeIcons: showDateTimeIcons ?? this.showDateTimeIcons,
      durationFormat: durationFormat == null
          ? this.durationFormat
          : durationFormat(),
      referenceFormat: referenceFormat == null
          ? this.referenceFormat
          : referenceFormat(),
      valueTyping: valueTyping ?? this.valueTyping,
      onCopyValue: onCopyValue == null ? this.onCopyValue : onCopyValue(),
      onCopyPath: onCopyPath == null ? this.onCopyPath : onCopyPath(),
      copyIndent: copyIndent == null ? this.copyIndent : copyIndent(),
      copyPathFormats: copyPathFormats ?? this.copyPathFormats,
      selectionBarPlacement:
          selectionBarPlacement ?? this.selectionBarPlacement,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTableOptions &&
          columnWidth == other.columnWidth &&
          maxColumns == other.maxColumns &&
          resizableColumns == other.resizableColumns &&
          flattenNested == other.flattenNested &&
          listEquals(targetPath, other.targetPath) &&
          enableSelection == other.enableSelection &&
          selectOnRowTap == other.selectOnRowTap &&
          showRowActions == other.showRowActions &&
          rowActionsVisibility == other.rowActionsVisibility &&
          valueBuilder == other.valueBuilder &&
          showColorSwatches == other.showColorSwatches &&
          showDateTimeIcons == other.showDateTimeIcons &&
          durationFormat == other.durationFormat &&
          referenceFormat == other.referenceFormat &&
          valueTyping == other.valueTyping &&
          onCopyValue == other.onCopyValue &&
          onCopyPath == other.onCopyPath &&
          copyIndent == other.copyIndent &&
          listEquals(copyPathFormats, other.copyPathFormats) &&
          selectionBarPlacement == other.selectionBarPlacement;

  @override
  int get hashCode => Object.hashAll([
    columnWidth,
    maxColumns,
    resizableColumns,
    flattenNested,
    targetPath == null ? null : Object.hashAll(targetPath!),
    enableSelection,
    selectOnRowTap,
    showRowActions,
    rowActionsVisibility,
    valueBuilder,
    showColorSwatches,
    showDateTimeIcons,
    durationFormat,
    referenceFormat,
    valueTyping,
    onCopyValue,
    onCopyPath,
    copyIndent,
    Object.hashAll(copyPathFormats),
    selectionBarPlacement,
  ]);
}
