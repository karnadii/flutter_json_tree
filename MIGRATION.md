# Migration guide

## From 0.7 to 0.10

Most apps can update without changes. (0.8 and 0.9 were never published.)

### New names

One idea now has one name in every view. The old names still work, show a deprecation warning, and will be removed in 1.0.0.

| 0.7 | 0.10 |
|---|---|
| `JsonTableOptions(enableRowSelection: true)` | `JsonTableOptions(enableSelection: true)`, as in `JsonTreeOptions` |
| `JsonTreeOptions(showDefaultRowActions: false)` | `JsonTreeOptions(showRowActions: false)`, as in `JsonTableOptions` |
| `JsonTableOptions(onCopyValue: ..., onCopyPath: ...)` | `JsonTable(onJsonCopied: ..., onPathCopied: ...)`, called with the copied text |
| `JsonModeToggle(viewMode: ...)` | `JsonModeToggle(mode: ...)` |
| `JsonTreeSession.visibleMatchCount`, `currentMatchIndex` | `searchMatchCount`, `currentSearchMatchIndex`, as in the Code and Table sessions |
| `JsonTreeSession.filterToMatches = true` | `setFilterToMatches(true)`, as in the Table session |
| `JsonTableSession.hasRowSelection`, `selectedRowCount` | `hasSelection`, `selectionCount`, as in the Tree session |
| `JsonTableSession.selectAllDisplayedRows()`, `clearRowSelection()` | `selectAll()`, `clearSelection()` |
| `JsonTableSession.duplicateSelectedRows()`, `removeSelectedRows()` | `duplicateSelected()`, `removeSelected()` |
| `JsonTableSession.encodeSelectedRows()` | `encodeSelection()` |

For example:

```dart
// 0.7
JsonTable.controlled(
  document: document,
  session: table,
  options: JsonTableOptions(
    enableRowSelection: true,
    onCopyValue: (node) => showCopied(node.path),
  ),
);
if (table.hasRowSelection) table.removeSelectedRows();

// 0.10
JsonTable.controlled(
  document: document,
  session: table,
  onJsonCopied: (json) => showCopied(json),
  options: const JsonTableOptions(enableSelection: true),
);
if (table.hasSelection) table.removeSelected();
```

### Changes with no old name to fall back on

- Three types have new values: `JsonEdit` has `JsonSetRootEdit`, `JsonEditAction` has `move` and `transform`, and `JsonPathFormat` has `jsonPointer` and `jsonPointerFragment`. A `switch` that listed every one needs more cases, or better, a default:

  ```dart
  final label = switch (edit) {
    JsonRemoveEdit() => 'Removed',
    JsonInsertEdit() => 'Added',
    _ => 'Changed',
  };
  ```

- A `JsonEditorStyle` follows the app for the parts it leaves out. Pass `palette: JsonEditorPalette.defaults` or `metrics: JsonEditorMetrics.defaults` to keep the light colors or desktop sizes of 0.7.
- A `canEdit` callback also gets `JsonEditAction.move` and `transform`. One that names the actions it refuses should name these too if they are not allowed:

  ```dart
  // Values can change, but the structure stays.
  canEdit: (node, action) =>
      action == JsonEditAction.editValue || action == JsonEditAction.editKey,
  ```

- `Tab` in Code moves lines in and out. In a form where `Tab` should go on to the next field, turn it off:

  ```dart
  JsonCode(data: data, options: const JsonCodeOptions(tabIndents: false));
  ```

- Text that is not JSON throws a `JsonSyntaxError`, which is a `FormatException`. Its `message` says what is wrong, such as `Extra comma before }`, and its `offset` is where the mistake starts, which can be a little earlier than before.
- `JsonEditorValueDetails.fontSize` is the size before the text scale of the device, as `Text` expects it. A `valueBuilder` that divided by the text scale should no longer do so.
- An editable `JsonEditor.source` or `JsonCode.source` opens text that is not valid JSON in Code, where it can be repaired. Pass an `errorBuilder` to keep an error page.
- JSONPath filters, slices, and unions used to throw a `FormatException` and now work.
- A number too large for a Dart `num`, such as `1e999`, is written back as it was instead of as `null`. `JsonNode.value` still returns the nearest `num`.
- Read-only Code shows its text in one `TextField`, so that all of it can be selected and copied. Widget tests that looked for its lines with `find.text` can read the `TextField` instead.
- `JsonCodeDraftResult.failure(...)` and `JsonTableEditResult.failure(...)` need a reason; `null` is no longer accepted.
- `resetForNewLoad`, `clearDraft`, `targetLoadGeneration`, and `baselineLoadGeneration` on the Code and Table sessions are internal. The view calls them itself. Use `JsonCodeSession.revert()` to discard a draft.

## From 0.4 to 0.7

`0.7.0` is a pre-1.0 breaking release: superseded APIs were removed rather than deprecated. Migrate in one pass using this checklist.

### Document input and controllers

- Use `JsonDocument.parse(source)` only for encoded JSON text; use `JsonDocument.fromValue(value)` for already-decoded Dart values (including literal strings). `JsonDocument.empty()` creates a document with no root, distinct from a JSON `null` root.
- Use `JsonDocumentController.load(source)` / `loadAsync(source)` for JSON source and `loadValue(value)` / `loadValueAsync(value)` for decoded values. A failed load leaves the previous document intact.
- Owned widgets treat `data:` as decoded values. Use `JsonTree.source(source: ...)`, `JsonCode.source(source: ...)`, `JsonTable.source(source: ...)` or `JsonEditor.source(source: ...)` to parse JSON text.
- `JsonTreeController` is gone. Use `JsonDocumentController` for document/history/edits and `JsonTreeSession(document: ...)` for pane state. `JsonCodeSession` and `JsonTableSession` require `document:` at construction and are bound to it for life. Create a fresh session when changing controllers; dispose sessions/editor before their document controller.
- `JsonTree.controlled` / `JsonCode.controlled` / `JsonTable.controlled` require a non-nullable `document:`; `JsonEditor.controlled` requires a non-nullable `controller:`. Unused controlled `loadingBuilder` / `errorBuilder` arguments were removed (`emptyBuilder` remains).
- Public construction of render details is internal. Capture the details passed to a slot builder and rebuild the default widget from them, or wrap the supplied default widget.

### Renamed types

The `JsonTree*` configuration family became shared `JsonEditor*` types because every pane uses it. Behavior and constructor fields are unchanged unless a later section says otherwise.

| 0.4 | 0.7 |
|---|---|
| `JsonTreeStyle`, `JsonTreeTheme`, `JsonTreePalette`, `JsonTreeMetrics`, `JsonTreeIcons`, `JsonTreeTokenStyles` | `JsonEditorStyle`, `JsonEditorTheme`, `JsonEditorPalette`, `JsonEditorMetrics`, `JsonEditorIcons`, `JsonEditorTokenStyles` |
| `JsonTreeGuideStyle`, `JsonTreeGuidePattern`, `JsonTreeGuideLayout` | `JsonEditorGuideStyle`, `JsonEditorGuidePattern`, `JsonEditorGuideLayout` |
| `JsonTreeSelectionIndicator`, `JsonTreeSize` | `JsonEditorSelectionIndicator`, `JsonEditorSize` |
| `JsonTreeStrings`, `JsonTreeEditStrings`, `JsonTreeStringsDelegate`, `JsonTreeStringsBuilder` | `JsonEditorStrings`, `JsonEditorEditStrings`, `JsonEditorStringsDelegate`, `JsonEditorStringsBuilder` |
| `JsonTreeValueDisplay`, `JsonTreeValueDetails`, `JsonTreeValueBuilder` | `JsonEditorValueDisplay`, `JsonEditorValueDetails`, `JsonEditorValueBuilder` |
| `JsonTreeValueTyping` | `JsonValueTyping` |
| `JsonTreeEditAction`, `JsonTreeCanEdit` | `JsonEditAction`, `JsonEditorCanEdit` |
| `JsonTreeErrorBuilder` | `JsonEditorErrorBuilder` |
| `JsonTreeSearchOptions`, `JsonTreePathFormat` | `JsonSearchOptions`, `JsonPathFormat` |
| `JsonTreeRowActionsVisibility`, `JsonTreeSelectionBarPlacement` | `JsonEditorRowActionsVisibility`, `JsonEditorSelectionBarPlacement` |
| `JsonTreeEditBar`, `JsonTreeEditBarDetails`, `JsonTreeEditBarBuilder` | `JsonEditorToolbar`, `JsonEditorToolbarDetails`, `JsonEditorToolbarBuilder` |

### `JsonTree` parameters

- `showEditBar` / `editBarBuilder` are `showToolbar` / `toolbarBuilder`. `showFooter` / `footerBuilder` are `showStatusBar` / `statusBarBuilder` (see the footer rename below).
- Presentation and interaction settings moved into `options: JsonTreeOptions(...)` and are shared by `JsonTree(...)`, `.source`, and `.controlled`: `initialExpandDepth`, `enableSelection`, `selectionBarPlacement`, `selectOnRowTap`, `expandOnRowTap`, `enableContextMenu`, `contextMenuBuilder`, `rowBuilder`, `valueBuilder`, `rowActionsBuilder`, `showDefaultRowActions`, `rowActionsVisibility`, `onNodeTap`, `onLinkTap`, `noMatchesBuilder`, `showSearchMarkers`, `enableTextSelection`, `scrollController`, `horizontalScrollController`, `scrollPhysics`, `padding`, `valueOverflow`, `maxRowWidth`, `copyIndent`, `copyPathFormats`, `fullValueBuilder`, `showStickyParents`, `maxStickyParents`, `enableEditShortcuts`, `valueTyping`, `editorPresentation`, and `valueEditorBuilder`.
- Still direct on the widget: `readOnly`, `canEdit`, `style`, `strings`, `onJsonCopied`, `onPathCopied`, `showSearchBar`, `searchBarBuilder`, `onSearchVisibilityChanged`, `showSelectionBar`, `selectionBarBuilder`, `emptyBuilder`, parse limits, `onEditRejected`, `onChanged`, and `validator`.

### `JsonTreeController` method map

| 0.4 `JsonTreeController` | 0.7 |
|---|---|
| `load(data, initialExpandDepth:)` | `JsonDocumentController.load(source)` or `loadValue(value)`; set `JsonTreeOptions(initialExpandDepth: n)` on the pane |
| `document`, `nodeById`, `encodeNode`, `queryJsonPath`, `queryFirstJsonPath` | The same members on `JsonDocumentController`; `JsonTreeSession` forwards them |
| `search`, `nextMatch`, `previousMatch`, `clearSearch`, `searchQuery`, `visibleMatchCount`, `currentMatchIndex` | The same names on `JsonTreeSession`; `search` takes `JsonSearchOptions` |
| `filterToMatches` (setter) | `JsonTreeSession.filterToMatches` or `setFilterToMatches(bool)` |
| `expandAll`, `collapseAll`, `revealJsonPath`, selection state | The same names on `JsonTreeSession` |
| `undo()` / `redo()` returning `bool`, `canUndo` / `canRedo` | `JsonDocumentController.undo()` / `redo()` still return `bool`; `JsonTreeSession.undo()` / `redo()` return `JsonTreeEditResult` and respect the pane's permissions |
| `JsonTree.controlled(controller: c)` | `JsonTree.controlled(document: document, session: session)`; `session` is optional |

### Other signature changes

- `JsonDocument.formatPath(node, format: JsonPathFormat.jsonPath)` takes `JsonPathFormat` (was `JsonTreePathFormat`).
- `JsonTreeFormat.copyWith(rootLabel:)` takes `String? Function()?`, so `copyWith(rootLabel: () => null)` clears the label. `clearRootLabel` was removed.
- `JsonTreeSearchBar` and `JsonTreeSelectionBar` take `session: JsonTreeSession` instead of `controller:`. Their replace callbacks (`JsonTreeReplaceAction`, `onReplace`, `onReplaceAll`) return `JsonTreeEditResult` instead of `JsonTreeReplaceResult`; read the replace counts from its `replaceResult`.
- `JsonTreeContextMenuBuilder` receives a fourth argument, the default menu items, so a builder can extend or filter them. Add the parameter to existing builders.
- `JsonTreeEditDraft.copyWith` takes `String? Function()? key` and `Object? Function()? value`, so `copyWith(key: () => null)` clears them. `clearKey` and `clearValue` were removed.
- `JsonDocument(Iterable<JsonNode>)` is internal; build documents with `parse`, `fromValue`, or `empty`.
- `JsonEditValidationResult.invalid` requires non-null `code` and `source` (defaults are unchanged).
- `JsonTreeReplaceResult` gained `deniedCount`; `JsonBatchEdit` accepts any `Iterable<JsonEdit>` and has `.empty()`.
- `JsonEditErrorCode` gained `cannotExtractRoot` and lost `invalidArrayIndex` (use `indexOutOfRange`).

### Editing and permissions

- `JsonSetValueEdit`, `JsonInsertEdit`, and `JsonChangeTypeEdit` deep-copy collection payloads at construction (they are no longer `const`). `JsonEditErrorCode.invalidArrayIndex` is `indexOutOfRange`; `JsonDocument.extractSubtree` now commits one validated, undoable `JsonExtractSubtreeEdit`; `JsonTreeFormat.lerp` was removed.
- `canEdit` lives directly on `JsonTree`, `JsonTable`, `JsonCode`, and `JsonEditor`; option-level gates were removed. Compose multiple predicates with logical AND. Any host gate locks whole-document Code writes with `JsonCodeDraftFailure.permissionRestricted` and an announced localized reason.
- Typed outcomes replace ad-hoc counts/booleans: `JsonTreeEditResult` / `JsonTreeEditFailure` (including `replaceResult`, `count`, rejected `editResult`, `permissionRestricted`), `JsonCodeDraftResult` (`count`, failures, rejected `editResult`), `JsonTableEditResult` / `JsonTableEditFailure`. No match replaces successfully with `count: 0`; denied batches are atomic and return `permissionRestricted`.
- Tree and Table sessions expose `undo()` / `redo()` / `canUndo` / `canRedo`; Code exposes `undo` / `redo` / `undoTyping` / `redoTyping` / `canUndo` / `canRedo`. Code undo consumes draft typing history first and only falls back to document history while the draft is pristine and current.

### Search, Table and copy

- Common search methods on every session: `search`, `setSearchOptions`, `clearSearch`; navigation: `nextMatch`, `previousMatch` (return `bool`); visibility: `searchVisible`, `setSearchVisible`, `isMounted`. Tree keeps `searchDebounced` as an explicit convenience.
- `JsonTableSession.selectTarget(List<Object> path)` resolves a root-relative typed path (empty path = root) and returns `JsonTableTargetResult` (`notMounted`, `notFound`, `notTabular`, `fixedByOptions`, `blockedByEdit`). On success `columns` is an unmodifiable `List<JsonTableColumn>` published synchronously; each column has typed `segments`, `label`, and a target-scoped `JsonTableColumnId`.
- `setSort(JsonTableColumnId? columnId, {bool ascending = true})` and `setSearchColumn(JsonTableColumnId? columnId)` return `JsonTableColumnResult`; foreign, hidden, or stale IDs return `JsonTableColumnFailure.invalidColumn` without changing state. Pass `null` to clear sort or search all columns.
- `JsonTableSearchMatch.columnId` replaces the encoded string identity. Old `sortIdentity` / `searchColumnIdentity` / `filterMatchingRows` are `sortColumnId` / `searchColumnId` / `filterToMatches`; `setFilterMatchingRows` is `setFilterToMatches`; `setSearchQuery` / `nextSearchMatch` / `previousSearchMatch` are `search` / `nextMatch` / `previousMatch`.
- Common Copy is `copyTargetText()` on Tree, Code, and Table. Keep explicit `encodeNode` / `encodeSelection` / `encodeFocusedNode` / `encodeSelectedRows` / `encodeActiveRow` for formatting: omitted/null indent is compact JSON, an empty string is multiline zero-indent JSON, and spaces indent. Code copy is always the exact draft and is never reformatted.
- `JsonTreeOptions.targetPath` still fixes the Table target; headless `selectTarget` then returns `fixedByOptions`.

### Chrome and search visibility

- `JsonTreeFooter`, `JsonTreeFooterDetails`, and `JsonTreeFooterBuilder` are `JsonTreeStatusBar`, `JsonTreeStatusBarDetails`, and `JsonTreeStatusBarBuilder`.
- `showToolbar` / `showSearchBar` / `showSelectionBar` / `showStatusBar` default to `true`. `showSearchBar` controls whether the built-in search slot exists; visibility is separate and starts collapsed (`initiallySearchVisible: false`). Use `initiallySearchVisible: true` to start open, or `showSearchBar: false` with external chrome; shortcuts still update `searchVisible` and `onSearchVisibilityChanged` when the slot is suppressed.
- `JsonEditorToolbar` nullable `canUndo` / `canRedo` / `isDirty` have no `false` default: omitted falls back to the document (and listens to it), while explicit `false` wins. `JsonEditorToolbarDetails` now carries the full action set, `modeActions`, `trailing`, undo/redo tooltips, enabled states, style, strings, and layout settings; rebuild with `JsonEditorToolbar.fromDetails(details)`.
- `JsonModeToggle` resolves the same `JsonEditorStyle` as its host (`style:` optional override).
