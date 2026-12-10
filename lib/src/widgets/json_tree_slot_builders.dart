import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'json_tree_selection_bar.dart';

/// An editing action whose availability can be gated per node.
///
/// Passed to [JsonTreeCanEdit] so hosts can hide or disable editing
/// affordances for specific nodes while structurally valid actions remain
/// available by default.
enum JsonTreeEditAction {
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

  /// Sorting a collection's children.
  sort,

  /// Extracting a subtree as the whole document.
  extractSubtree,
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
class JsonTreeEditDraft {
  /// Creates a draft with an optional [key], a [kind], and an optional
  /// primitive [value].
  const JsonTreeEditDraft({this.key, required this.kind, this.value});

  /// The object property key, or `null` for array elements and the root.
  final String? key;

  /// The JSON kind the edited node should have.
  final JsonNodeKind kind;

  /// The primitive payload for [kind].
  ///
  /// This is a [String] for [JsonNodeKind.string], a [num] for
  /// [JsonNodeKind.number], a [bool] for [JsonNodeKind.boolean], and `null`
  /// for [JsonNodeKind.nullValue] and collections.
  final Object? value;

  /// Returns a copy with the given fields replaced.
  ///
  /// Passing `null` for [key] or [value] keeps the current value; set
  /// [clearKey] or [clearValue] to reset them to `null`.
  JsonTreeEditDraft copyWith({
    String? key,
    JsonNodeKind? kind,
    Object? value,
    bool clearKey = false,
    bool clearValue = false,
  }) => JsonTreeEditDraft(
    key: clearKey ? null : key ?? this.key,
    kind: kind ?? this.kind,
    value: clearValue ? null : value ?? this.value,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeEditDraft &&
          other.key == key &&
          other.kind == kind &&
          other.value == value;

  @override
  int get hashCode => Object.hash(key, kind, value);

  @override
  String toString() =>
      'JsonTreeEditDraft(key: $key, kind: $kind, value: $value)';
}

/// Decides whether [node] may be edited with [action].
///
/// Return `false` to hide the matching context-menu entries, row actions, and
/// keyboard shortcuts for that node. Structural limits (the root cannot be
/// removed, closing brackets cannot be edited, and so on) are always enforced
/// on top of this callback.
typedef JsonTreeCanEdit = bool Function(
  JsonNode node,
  JsonTreeEditAction action,
);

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
///       controller: details.controller,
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
///   onChanged: (value) => details.controller.searchDebounced(value),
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
///       controller: details.controller,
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

/// Builds the edit bar slot shown while editing is enabled.
///
/// The slot is shown only when `JsonTree.readOnly` is `false` and
/// `JsonTree.showEditBar` is `true`. The builder is never called while the
/// slot is hidden.
///
/// Three common patterns:
///
/// 1. Wrap the default bar to add an action:
///
/// ```dart
/// editBarBuilder: (context, details, defaultEditBar) => Row(
///   children: [
///     Expanded(child: defaultEditBar),
///     IconButton(icon: const Icon(Icons.save), onPressed: details.markClean),
///   ],
/// ),
/// ```
///
/// 2. Rebuild the built-in `JsonTreeEditBar` with different parameters:
///
/// ```dart
/// editBarBuilder: (context, details, defaultEditBar) => JsonTreeEditBar(
///   controller: details.controller,
///   style: details.style,
///   strings: details.strings,
///   statusMessage: details.statusMessage,
///   trailing: [IconButton(...)],
/// ),
/// ```
///
/// 3. Return a fully custom widget:
///
/// ```dart
/// editBarBuilder: (context, details, defaultEditBar) => Text(
///   details.isDirty ? 'Unsaved' : 'Saved',
/// ),
/// ```
typedef JsonTreeEditBarBuilder = Widget Function(
  BuildContext context,
  JsonTreeEditBarDetails details,
  Widget defaultEditBar,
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

/// Builds the footer slot shown while `JsonTree.showFooter` is `true`.
///
/// The builder is called inside a listenable that tracks the focused row, so
/// it rebuilds whenever [JsonTreeFooterDetails.focusedNode] changes. It is
/// never called while the slot is hidden.
///
/// Three common patterns:
///
/// 1. Wrap the default footer to add an action:
///
/// ```dart
/// footerBuilder: (context, details, defaultFooter) => Row(
///   children: [
///     Expanded(child: defaultFooter),
///     IconButton(icon: const Icon(Icons.info), onPressed: ...),
///   ],
/// ),
/// ```
///
/// 2. Rebuild the built-in `JsonTreeFooter` with different parameters:
///
/// ```dart
/// footerBuilder: (context, details, defaultFooter) => JsonTreeFooter(
///   controller: details.controller,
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
/// footerBuilder: (context, details, defaultFooter) => Text(
///   details.focusedNode?.path ?? r'$',
/// ),
/// ```
typedef JsonTreeFooterBuilder = Widget Function(
  BuildContext context,
  JsonTreeFooterDetails details,
  Widget defaultFooter,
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
class JsonTreeSearchBarDetails {
  /// Creates search bar details.
  const JsonTreeSearchBarDetails({
    required this.controller,
    required this.focusNode,
    required this.close,
    required this.style,
    required this.strings,
    this.enableReplace = false,
    this.isReplaceExpanded = false,
    this.setReplaceExpanded,
  });

  /// Controller whose search state the bar edits.
  final JsonTreeController controller;

  /// The tree's search focus node.
  ///
  /// Attach this to a custom text field so `Ctrl`/`Cmd`+`F` and `Escape`
  /// handling reach it. A [FocusNode] may be attached to only one widget at a
  /// time, so do not attach it while also rendering `defaultSearchBar`.
  final FocusNode focusNode;

  /// Closes the search slot, or `null` when closing is disabled.
  final VoidCallback? close;

  /// Resolved style for the surrounding tree.
  final JsonTreeStyle style;

  /// Resolved localized strings.
  final JsonTreeStrings strings;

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
class JsonTreeSelectionBarDetails {
  /// Creates selection bar details.
  const JsonTreeSelectionBarDetails({
    required this.controller,
    required this.selectionCount,
    required this.copySelection,
    required this.selectAll,
    required this.clearSelection,
    this.duplicateSelection,
    this.cutSelection,
    this.removeSelection,
    this.placement = JsonTreeSelectionBarPlacement.docked,
    required this.style,
    required this.strings,
  });

  /// Controller supplying live selection state.
  final JsonTreeController controller;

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
  final JsonTreeSelectionBarPlacement placement;

  /// Resolved style for the surrounding tree.
  final JsonTreeStyle style;

  /// Resolved localized strings.
  final JsonTreeStrings strings;
}

/// Context passed to a [JsonTreeEditBarBuilder].
@immutable
class JsonTreeEditBarDetails {
  /// Creates edit bar details.
  const JsonTreeEditBarDetails({
    required this.controller,
    required this.undo,
    required this.redo,
    required this.canUndo,
    required this.canRedo,
    required this.isDirty,
    required this.markClean,
    required this.statusMessage,
    required this.style,
    required this.strings,
  });

  /// Controller supplying the document and edit history state.
  final JsonTreeController controller;

  /// Undoes the last edit.
  final VoidCallback undo;

  /// Redoes the last undone edit.
  final VoidCallback redo;

  /// Whether there is an edit to undo at the time of this build.
  final bool canUndo;

  /// Whether there is an undone edit to redo at the time of this build.
  final bool canRedo;

  /// Whether edits were made since the last clean baseline.
  final bool isDirty;

  /// Marks the current document as the clean baseline.
  final VoidCallback markClean;

  /// Transient status text (a rejected edit message or an edit
  /// announcement), or `null` when the status area is empty.
  final String? statusMessage;

  /// Resolved style for the surrounding tree.
  final JsonTreeStyle style;

  /// Resolved localized strings.
  final JsonTreeStrings strings;
}

/// Context passed to a [JsonTreeValueEditorBuilder].
@immutable
class JsonTreeValueEditorDetails {
  /// Creates value editor details.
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
  final JsonTreeStyle style;

  /// Resolved localized strings.
  final JsonTreeStrings strings;
}

/// Context passed to a [JsonTreeFooterBuilder].
@immutable
class JsonTreeFooterDetails {
  /// Creates footer details.
  const JsonTreeFooterDetails({
    required this.controller,
    required this.focusedNode,
    required this.copyPath,
    required this.showSelectionControls,
    required this.copySelection,
    required this.clearSelection,
    required this.style,
    required this.strings,
  });

  /// Controller used to resolve ancestors and reveal nodes.
  final JsonTreeController controller;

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
  final JsonTreeStyle style;

  /// Resolved localized strings.
  final JsonTreeStrings strings;
}

/// Maximum number of characters the default "Show full value" dialog lays
/// out.
///
/// Copy still uses the complete value, so multi-megabyte strings stay fully
/// copyable without freezing text layout.
const int kMaxFullValuePreviewChars = 100000;

/// Context passed to a [JsonTreeFullValueBuilder].
@immutable
class JsonTreeFullValueDetails {
  /// Creates full-value details.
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
  final JsonTreeStyle style;

  /// Resolved localized strings.
  final JsonTreeStrings strings;
}
