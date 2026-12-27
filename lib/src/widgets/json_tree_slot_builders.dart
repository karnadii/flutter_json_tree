import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_code_session.dart';
import '../controller/json_table_session.dart';
import '../controller/json_tree_session.dart';
import '../core/json_node.dart';
import '../core/json_number.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'json_tree_selection_bar.dart';

/// An editing action whose availability can be gated per node.
///
/// Passed to [JsonEditorCanEdit] so hosts can hide or disable editing
/// affordances for specific nodes while structurally valid actions remain
/// available by default.
enum JsonEditAction {
  /// Editing an object property's key.
  editKey,

  /// Editing a node's value.
  editValue,

  /// Changing a node's [JsonNodeKind].
  changeType,

  /// Inserting a sibling before a node.
  insertBefore,

  /// Inserting a sibling after a node.
  insertAfter,

  /// Inserting a child at the end of a collection.
  insertInside,

  /// Duplicating a node.
  duplicate,

  /// Removing a node.
  remove,

  /// Cutting a node.
  cut,

  /// Pasting clipboard content.
  paste,

  /// Moving a node to another place in its collection.
  ///
  /// Moving it to another collection asks for [cut] on the node and [paste]
  /// on the collection too.
  move,

  /// Sorting a collection's children.
  sort,

  /// Extracting a subtree as the whole document.
  extractSubtree,

  /// Filtering, sorting, and reshaping a collection in the transform window.
  ///
  /// Replaces the collection's value, so [editValue] has to be allowed too.
  transform,
}

/// Where an edit is presented when the user starts one.
enum JsonTreeEditorPresentation {
  /// Chooses inline, dialog, or bottom sheet from the viewport width, the
  /// pointer that started the edit, and the value being edited.
  ///
  /// This is the default: narrow and touch layouts open a bottom sheet, long or
  /// multiline strings open a dialog on wide layouts, and everything else
  /// edits inline.
  auto,

  /// Always edits inside the row.
  inline,

  /// Always opens the modal editor.
  ///
  /// The modal is a bottom sheet on narrow or touch layouts and a dialog
  /// otherwise.
  modal,
}

/// A pending key, type, and value produced by the modal node editor.
@immutable
final class JsonTreeEditDraft {
  /// Creates a draft with an optional [key], a [kind], and an optional
  /// primitive [value].
  const JsonTreeEditDraft({this.key, required this.kind, Object? value})
    : exactValue = value;

  /// The object property key, or `null` for array elements and the root.
  final String? key;

  /// The JSON kind the edited node should have.
  final JsonNodeKind kind;

  /// The primitive payload for [kind].
  ///
  /// This is a [String] for [JsonNodeKind.string], a [num] for
  /// [JsonNodeKind.number], a [bool] for [JsonNodeKind.boolean], and `null`
  /// for [JsonNodeKind.nullValue] and collections. Create the draft with a
  /// [JsonNumber] to write a number that Dart cannot hold exactly.
  Object? get value => plainScalar(exactValue);

  /// Like [value], keeping a [JsonNumber].
  @internal
  final Object? exactValue;

  /// Returns a copy with the given fields replaced.
  ///
  /// For the nullable [key] and [value], omit the parameter to keep the
  /// current value, pass `() => null` to clear it, or pass a getter to set it.
  JsonTreeEditDraft copyWith({
    ValueGetter<String?>? key,
    JsonNodeKind? kind,
    ValueGetter<Object?>? value,
  }) => JsonTreeEditDraft(
    key: key == null ? this.key : key(),
    kind: kind ?? this.kind,
    value: value == null ? exactValue : value(),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeEditDraft &&
          other.key == key &&
          other.kind == kind &&
          other.exactValue == exactValue;

  @override
  int get hashCode => Object.hash(key, kind, exactValue);

  @override
  String toString() =>
      'JsonTreeEditDraft(key: $key, kind: $kind, value: $exactValue)';
}

/// Decides whether [node] may be edited with [action].
///
/// Return `false` to hide the matching context-menu entries, row actions, and
/// keyboard shortcuts for that node. Structural limits (the root cannot be
/// removed, closing brackets cannot be edited, and so on) are always enforced
/// on top of this callback.
typedef JsonEditorCanEdit = bool Function(JsonNode node, JsonEditAction action);

/// Builds the search bar slot shown while search is visible.
///
/// The slot is shown when `JsonTree.showSearchBar` is `true` or when the user
/// toggles it with `Ctrl`/`Cmd`+`F`. The builder is never called while the
/// slot is hidden.
///
/// Three common patterns:
///
/// 1. Wrap the default bar to add an action:
///
/// ```dart
/// searchBarBuilder: (context, details, defaultSearchBar) => Row(
///   children: [
///     Expanded(child: defaultSearchBar),
///     IconButton(icon: const Icon(Icons.tune), onPressed: ...),
///   ],
/// ),
/// ```
///
/// 2. Rebuild the built-in `JsonTreeSearchBar` with different parameters:
///
/// ```dart
/// searchBarBuilder: (context, details, defaultSearchBar) =>
///     JsonTreeSearchBar(
///       session: details.session,
///       focusNode: details.focusNode,
///       onClose: details.close,
///       style: details.style,
///       strings: details.strings,
///       showFilterToggle: false,
///       trailing: [IconButton(...)],
///     ),
/// ```
///
/// 3. Return a fully custom widget:
///
/// ```dart
/// searchBarBuilder: (context, details, defaultSearchBar) => TextField(
///   focusNode: details.focusNode,
///   onChanged: (value) => details.session.searchDebounced(value),
/// ),
/// ```
///
/// A [FocusNode] can be attached to only one widget at a time. Do not attach
/// [JsonTreeSearchBarDetails.focusNode] to your own field while also placing
/// `defaultSearchBar` in the tree.
typedef JsonTreeSearchBarBuilder = Widget Function(
  BuildContext context,
  JsonTreeSearchBarDetails details,
  Widget defaultSearchBar,
);

/// Builds the selection bar slot shown while at least one row is selected.
///
/// The slot is shown only when `JsonTree.enableSelection` and
/// `JsonTree.showSelectionBar` are both `true` and the selection is not empty.
/// The builder is never called while the slot is hidden.
///
/// Three common patterns:
///
/// 1. Wrap the default bar to add an action:
///
/// ```dart
/// selectionBarBuilder: (context, details, defaultSelectionBar) => Row(
///   children: [
///     Expanded(child: defaultSelectionBar),
///     IconButton(icon: const Icon(Icons.info), onPressed: ...),
///   ],
/// ),
/// ```
///
/// 2. Rebuild the built-in `JsonTreeSelectionBar` with different parameters:
///
/// ```dart
/// selectionBarBuilder: (context, details, defaultSelectionBar) =>
///     JsonTreeSelectionBar(
///       session: details.session,
///       style: details.style,
///       strings: details.strings,
///       onCopySelection: details.copySelection,
///       onSelectAll: details.selectAll,
///       onClearSelection: details.clearSelection,
///       trailing: [IconButton(...)],
///     ),
/// ```
///
/// 3. Return a fully custom widget:
///
/// ```dart
/// selectionBarBuilder: (context, details, defaultSelectionBar) => Text(
///   '${details.selectionCount} selected',
/// ),
/// ```
typedef JsonTreeSelectionBarBuilder = Widget Function(
  BuildContext context,
  JsonTreeSelectionBarDetails details,
  Widget defaultSelectionBar,
);

/// Builds the body of the modal node editor.
///
/// [defaultEditor] is the built-in key, type, and value form. Return it
/// unchanged, wrap it to add controls, or replace it entirely:
///
/// ```dart
/// valueEditorBuilder: (context, details, defaultEditor) => Column(
///   children: [
///     Expanded(child: defaultEditor),
///     Text(
///       details.isNewNode
///           ? 'Creating a new node'
///           : 'Editing ${details.initial.key ?? r'$'}',
///     ),
///   ],
/// ),
/// ```
///
/// [JsonTreeValueEditorDetails.validate] checks a draft without applying it
/// and [JsonTreeValueEditorDetails.submit] applies it atomically and closes
/// the modal when it succeeds. [JsonTreeValueEditorDetails.cancel] closes the
/// modal without changing anything.
typedef JsonTreeValueEditorBuilder = Widget Function(
  BuildContext context,
  JsonTreeValueEditorDetails details,
  Widget defaultEditor,
);

/// Builds the status bar slot shown while `JsonTree.showStatusBar` is
/// `true`.
///
/// The builder is called inside a listenable that tracks the focused row, so
/// it rebuilds whenever [JsonTreeStatusBarDetails.focusedNode] changes. It is
/// never called while the slot is hidden.
///
/// Three common patterns:
///
/// 1. Wrap the default status bar to add an action:
///
/// ```dart
/// statusBarBuilder: (context, details, defaultStatusBar) => Row(
///   children: [
///     Expanded(child: defaultStatusBar),
///     IconButton(icon: const Icon(Icons.info), onPressed: ...),
///   ],
/// ),
/// ```
///
/// 2. Rebuild the built-in `JsonTreeStatusBar` with different parameters:
///
/// ```dart
/// statusBarBuilder: (context, details, defaultStatusBar) => JsonTreeStatusBar(
///   session: details.session,
///   node: details.focusedNode,
///   onCopyPath: details.copyPath,
///   enableSelection: details.showSelectionControls,
///   onCopySelection: details.copySelection,
///   onClearSelection: details.clearSelection,
///   trailing: [IconButton(...)],
/// ),
/// ```
///
/// 3. Return a fully custom widget:
///
/// ```dart
/// statusBarBuilder: (context, details, defaultStatusBar) => Text(
///   details.focusedNode?.path ?? r'$',
/// ),
/// ```
typedef JsonTreeStatusBarBuilder = Widget Function(
  BuildContext context,
  JsonTreeStatusBarDetails details,
  Widget defaultStatusBar,
);

/// Builds the placeholder shown when a search query hides every row.
///
/// Receives the active [query]. The tree wraps the result in a live-region
/// [Semantics] node, so keep the content concise.
typedef JsonTreeNoMatchesBuilder = Widget Function(
  BuildContext context,
  String query,
);

/// Builds custom content for the "Show full value" dialog.
///
/// The builder replaces the dialog's scrollable text area and action buttons;
/// the surrounding dialog shell, semantic label, and `Escape` handling stay.
/// Use [JsonTreeFullValueDetails.close] to dismiss the dialog and
/// [JsonTreeFullValueDetails.copy] to copy the complete value through the
/// tree's clipboard path.
///
/// ```dart
/// fullValueBuilder: (context, details) => Column(
///   children: [
///     Expanded(child: Text(details.valueText)),
///     TextButton(onPressed: details.close, child: Text(details.strings.close)),
///   ],
/// ),
/// ```
typedef JsonTreeFullValueBuilder = Widget Function(
  BuildContext context,
  JsonTreeFullValueDetails details,
);

/// Context passed to a [JsonTreeSearchBarBuilder].
@immutable
final class JsonTreeSearchBarDetails {
  /// Creates search bar details.
  @internal
  const JsonTreeSearchBarDetails({
    required this.session,
    required this.focusNode,
    required this.close,
    required this.style,
    required this.strings,
    this.enableReplace = false,
    this.isReplaceExpanded = false,
    this.setReplaceExpanded,
  });

  /// Session whose search state the bar edits.
  final JsonTreeSession session;

  /// The tree's search focus node.
  ///
  /// Attach this to a custom text field so `Ctrl`/`Cmd`+`F` and `Escape`
  /// handling reach it. A [FocusNode] may be attached to only one widget at a
  /// time, so do not attach it while also rendering `defaultSearchBar`.
  final FocusNode focusNode;

  /// Closes the search slot, or `null` when closing is disabled.
  final VoidCallback? close;

  /// Resolved style for the surrounding tree.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;

  /// Whether the tree allows find-and-replace in this build.
  ///
  /// This mirrors `!JsonTree.readOnly`, so a custom bar can show or hide its
  /// replace controls the same way the default bar does.
  final bool enableReplace;

  /// Whether the default bar's replace row is expanded right now.
  final bool isReplaceExpanded;

  /// Shows or hides the replace row.
  ///
  /// `null` when the host does not allow replace, so callers must check
  /// [enableReplace] first. Calling it updates the tree's own state, so a
  /// custom bar that wraps `defaultSearchBar` stays in sync.
  final ValueChanged<bool>? setReplaceExpanded;
}

/// Context passed to a [JsonTreeSelectionBarBuilder].
@immutable
final class JsonTreeSelectionBarDetails {
  /// Creates selection bar details.
  @internal
  const JsonTreeSelectionBarDetails({
    required this.session,
    required this.selectionCount,
    required this.copySelection,
    required this.selectAll,
    required this.clearSelection,
    this.duplicateSelection,
    this.cutSelection,
    this.removeSelection,
    this.placement = JsonEditorSelectionBarPlacement.toolbar,
    required this.style,
    required this.strings,
  });

  /// Session supplying live selection state.
  final JsonTreeSession session;

  /// Number of selected nodes at the time of this build.
  final int selectionCount;

  /// Copies the current selection to the clipboard.
  final VoidCallback copySelection;

  /// Selects all visible data rows.
  final VoidCallback selectAll;

  /// Clears the active selection.
  final VoidCallback clearSelection;

  /// Bulk-duplicates the selected nodes, or `null` when unavailable.
  final VoidCallback? duplicateSelection;

  /// Bulk-cuts the selected nodes, or `null` when unavailable.
  final VoidCallback? cutSelection;

  /// Bulk-removes the selected nodes, or `null` when unavailable.
  final VoidCallback? removeSelection;

  /// Placement configured for the selection bar.
  final JsonEditorSelectionBarPlacement placement;

  /// Resolved style for the surrounding tree.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;
}

/// Builds the table row-selection bar slot shown while rows are selected.
///
/// The slot is shown only when `JsonTableOptions.enableSelection` and
/// `JsonTable.showSelectionBar` are both `true` and the selection is
/// not empty. The builder receives the selected rows in display order and
/// the same selection actions as the built-in bar; wrap
/// `defaultSelectionBar`, rebuild it, or return a fully custom widget.
typedef JsonTableSelectionBarBuilder = Widget Function(
  BuildContext context,
  JsonTableSelectionBarDetails details,
  Widget defaultSelectionBar,
);

/// Context passed to a [JsonTableSelectionBarBuilder].
@immutable
final class JsonTableSelectionBarDetails {
  /// Creates table selection bar details.
  @internal
  const JsonTableSelectionBarDetails({
    required this.session,
    required this.selectionCount,
    required this.displayedRows,
    required this.selectedRows,
    required this.copySelection,
    required this.selectAll,
    required this.clearSelection,
    this.duplicateSelection,
    this.removeSelection,
    this.placement = JsonEditorSelectionBarPlacement.toolbar,
    required this.style,
    required this.strings,
  });

  /// Session supplying live row-selection state.
  final JsonTableSession session;

  /// Number of selected rows at the time of this build.
  final int selectionCount;

  /// Every row currently displayed (sorted and filtered), in display order.
  final List<JsonNode> displayedRows;

  /// Selected rows among [displayedRows], in display order.
  final List<JsonNode> selectedRows;

  /// Copies the selected full rows as a JSON array to the clipboard.
  final VoidCallback copySelection;

  /// Selects every displayed (filtered) row.
  final VoidCallback selectAll;

  /// Clears the row selection.
  final VoidCallback clearSelection;

  /// Bulk-duplicates the selected rows, or `null` when unavailable
  /// (read-only).
  final VoidCallback? duplicateSelection;

  /// Bulk-removes the selected rows, or `null` when unavailable
  /// (read-only).
  final VoidCallback? removeSelection;

  /// Placement configured for the selection bar.
  final JsonEditorSelectionBarPlacement placement;

  /// Resolved style for the surrounding table.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;
}

/// Context passed to a [JsonTreeValueEditorBuilder].
@immutable
final class JsonTreeValueEditorDetails {
  /// Creates value editor details.
  @internal
  const JsonTreeValueEditorDetails({
    required this.node,
    required this.isNewNode,
    required this.initial,
    required this.validate,
    required this.submit,
    required this.cancel,
    required this.style,
    required this.strings,
  });

  /// The node being edited, or `null` when a new node is created.
  final JsonNode? node;

  /// Whether the editor creates a new node instead of editing [node].
  final bool isNewNode;

  /// The draft the editor starts from.
  final JsonTreeEditDraft initial;

  /// Checks `draft` without touching the document.
  ///
  /// Returns a localized error message when the draft cannot be applied, or
  /// `null` when it is valid.
  final String? Function(JsonTreeEditDraft draft) validate;

  /// Validates and applies `draft` as one atomic edit.
  ///
  /// Returns a localized error message when the edit is rejected, or `null` on
  /// success, which also closes the modal editor.
  final String? Function(JsonTreeEditDraft draft) submit;

  /// Closes the modal editor without applying anything.
  final VoidCallback cancel;

  /// Resolved style for the surrounding tree.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;
}

/// Context passed to a [JsonTreeStatusBarBuilder].
@immutable
final class JsonTreeStatusBarDetails {
  /// Creates footer details.
  @internal
  const JsonTreeStatusBarDetails({
    required this.session,
    required this.focusedNode,
    required this.copyPath,
    required this.showSelectionControls,
    required this.copySelection,
    required this.clearSelection,
    required this.style,
    required this.strings,
  });

  /// Session used to resolve ancestors and reveal nodes.
  final JsonTreeSession session;

  /// Node currently focused in the tree, or `null` when no row is focused.
  final JsonNode? focusedNode;

  /// Copies a node's JSONPath through the tree's callback path.
  final void Function(JsonNode) copyPath;

  /// Whether selection status and controls are shown in the footer.
  ///
  /// This is `true` when selection is enabled and the top selection bar is
  /// not shown.
  final bool showSelectionControls;

  /// Copies the current selection to the clipboard.
  final VoidCallback copySelection;

  /// Clears the active selection.
  final VoidCallback clearSelection;

  /// Resolved style for the surrounding tree.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;
}

/// Builds the search bar slot shown while Code search is visible.
///
/// The slot is shown when the pane's search visibility is on (the
/// `showSearchBar` seed or `Ctrl`/`Cmd`+`F`). The builder receives the
/// default shared find bar; wrap it, rebuild a `JsonFindBar`, or return a
/// fully custom widget. It is never called while the slot is hidden.
/// Attach [JsonCodeSearchBarDetails.focusNode] to only one field at a time.
typedef JsonCodeSearchBarBuilder = Widget Function(
  BuildContext context,
  JsonCodeSearchBarDetails details,
  Widget defaultSearchBar,
);

/// Context passed to a [JsonCodeSearchBarBuilder].
@immutable
final class JsonCodeSearchBarDetails {
  /// Creates Code search bar details.
  @internal
  const JsonCodeSearchBarDetails({
    required this.session,
    required this.focusNode,
    required this.replaceFocusNode,
    required this.close,
    required this.style,
    required this.strings,
    this.enableReplace = false,
    this.isReplaceExpanded = false,
    this.setReplaceExpanded,
  });

  /// Session whose search state the bar edits.
  final JsonCodeSession session;

  /// The Code pane's search focus node.
  final FocusNode focusNode;

  /// The Code pane's replace-field focus node.
  final FocusNode replaceFocusNode;

  /// Closes the search slot, or `null` when closing is disabled.
  final VoidCallback? close;

  /// Resolved style for the surrounding pane.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;

  /// Whether replace controls are available (`true` while editing).
  final bool enableReplace;

  /// Whether the replace row is expanded right now.
  final bool isReplaceExpanded;

  /// Shows or hides the replace row, or `null` when replace is disabled.
  final ValueChanged<bool>? setReplaceExpanded;
}

/// Builds the search bar slot shown while Table search is visible.
///
/// The slot is shown when the pane's search visibility is on (the
/// `showSearchBar` seed or `Ctrl`/`Cmd`+`F`). The builder receives the
/// default shared find bar; wrap it, rebuild a `JsonFindBar`, or return a
/// fully custom widget. It is never called while the slot is hidden or
/// while a cell edit is open.
typedef JsonTableSearchBarBuilder = Widget Function(
  BuildContext context,
  JsonTableSearchBarDetails details,
  Widget defaultSearchBar,
);

/// Context passed to a [JsonTableSearchBarBuilder].
@immutable
final class JsonTableSearchBarDetails {
  /// Creates Table search bar details.
  @internal
  const JsonTableSearchBarDetails({
    required this.session,
    required this.focusNode,
    required this.replaceFocusNode,
    required this.close,
    required this.style,
    required this.strings,
    this.enableReplace = false,
    this.isReplaceExpanded = false,
    this.setReplaceExpanded,
  });

  /// Session whose search state the bar edits.
  final JsonTableSession session;

  /// The Table pane's search focus node.
  final FocusNode focusNode;

  /// The Table pane's replace-field focus node.
  final FocusNode replaceFocusNode;

  /// Closes the search slot, or `null` when closing is disabled.
  final VoidCallback? close;

  /// Resolved style for the surrounding pane.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;

  /// Whether replace controls are available (`true` while editable).
  final bool enableReplace;

  /// Whether the replace row is expanded right now.
  final bool isReplaceExpanded;

  /// Shows or hides the replace row, or `null` when replace is disabled.
  final ValueChanged<bool>? setReplaceExpanded;
}

/// Builds the status bar slot shown while `JsonCode.showStatusBar` is
/// `true` (caret position, JSON validity, and line count).
///
/// The builder receives the default shared status bar; wrap it or return
/// a fully custom widget. It is never called while the slot is hidden.
typedef JsonCodeStatusBarBuilder = Widget Function(
  BuildContext context,
  JsonCodeStatusBarDetails details,
  Widget defaultStatusBar,
);

/// Context passed to a [JsonCodeStatusBarBuilder].
@immutable
final class JsonCodeStatusBarDetails {
  /// Creates Code status bar details.
  @internal
  const JsonCodeStatusBarDetails({
    required this.session,
    required this.caretLine,
    required this.caretColumn,
    required this.isValid,
    required this.lineCount,
    required this.style,
    required this.strings,
  });

  /// Session supplying live Code pane state.
  final JsonCodeSession session;

  /// 1-based caret line in edit mode, or `null` in view mode.
  final int? caretLine;

  /// 1-based caret column in edit mode, or `null` in view mode.
  final int? caretColumn;

  /// Whether the current text (draft while editing) is valid JSON.
  ///
  /// A draft longer than 256 KB counts as valid until typing pauses and it
  /// has been checked. `JsonCodeSession.syntaxError` says what is wrong.
  final bool isValid;

  /// Number of lines in the current text.
  final int lineCount;

  /// Resolved style for the surrounding pane.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;
}

/// Builds the status bar slot shown while `JsonTable.showStatusBar` is
/// `true` (target breadcrumb, item counts, copy-path action).
///
/// The builder receives the default shared status bar; wrap it or return
/// a fully custom widget. It is never called while the slot is hidden.
typedef JsonTableStatusBarBuilder = Widget Function(
  BuildContext context,
  JsonTableStatusBarDetails details,
  Widget defaultStatusBar,
);

/// Context passed to a [JsonTableStatusBarBuilder].
@immutable
final class JsonTableStatusBarDetails {
  /// Creates Table status bar details.
  @internal
  const JsonTableStatusBarDetails({
    required this.session,
    required this.target,
    required this.targetPath,
    required this.rowCount,
    required this.displayedRowCount,
    required this.copyPath,
    required this.style,
    required this.strings,
  });

  /// Session supplying live Table pane state.
  final JsonTableSession session;

  /// The array node currently tabulated.
  final JsonNode target;

  /// Formatted path of [target].
  final String targetPath;

  /// Total rows in [target] before filtering.
  final int rowCount;

  /// Rows currently displayed (after search filtering).
  final int displayedRowCount;

  /// Copies [targetPath] through the table's clipboard path.
  final VoidCallback copyPath;

  /// Resolved style for the surrounding pane.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;
}

/// Maximum number of characters the default "Show full value" dialog lays
/// out.
///
/// Copy still uses the complete value, so multi-megabyte strings stay fully
/// copyable without freezing text layout.
const int kMaxFullValuePreviewChars = 100000;

/// Context passed to a [JsonTreeFullValueBuilder].
@immutable
final class JsonTreeFullValueDetails {
  /// Creates full-value details.
  @internal
  const JsonTreeFullValueDetails({
    required this.node,
    required this.valueText,
    required this.copy,
    required this.close,
    required this.style,
    required this.strings,
  });

  /// The primitive node whose value is shown.
  final JsonNode node;

  /// The complete value text.
  ///
  /// Strings are raw (unquoted); numbers, booleans, and `null` use their
  /// rendered text.
  final String valueText;

  /// Copies [valueText] through the tree's clipboard path.
  final VoidCallback copy;

  /// Dismisses the dialog.
  final VoidCallback close;

  /// Resolved style for the surrounding tree.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;
}
