## Unreleased

### Breaking changes

- **Standalone panes and a switchable editor host replace view modes**: `JsonTree(viewMode: …)`, `JsonTreeCodeView`, and `JsonTreeTableView` are removed. Use `JsonTree` (hierarchy), `JsonCode` (JSON text), or `JsonTable` (array grid) for a fixed presentation, each with owned (`data:`) and controlled (`.controlled(document: …)`) constructors, or `JsonEditor` / `JsonEditor.controlled(controller: …)` to switch presentations over one document. Editing is opt-in everywhere: `readOnly` defaults to `true` on all four entry points (Code and Table previously defaulted to editable).
- **Controllers split by responsibility**: `JsonTreeController` is removed. `JsonDocumentController` owns the document, validated edits, and the single undo history; `JsonTreeSession` owns one tree pane's expansion, selection, and search; `JsonCodeSession` and `JsonTableSession` hold per-pane draft/target state; `JsonEditorController` owns guarded mode switching (`requestMode`, no writable mode property) and one lazy session per mode. Dispose the editor controller (and sessions) before its document controller. Calling `editor.requestMode(...)` with an invalid in-progress tree/table edit refuses the switch and keeps the draft, focus, and error; leaving Code never applies or discards its draft.
- **Typed options**: flat pane arguments move to exactly one immutable options group per pane — `JsonTreeOptions`, `JsonCodeOptions` (including `indentSpaces`, default 4), and `JsonTableOptions` — shared between standalone and hosted use. Common inputs (`readOnly`, `style`, `strings`, toolbar/search visibility, scrollbar and loading/error/empty builders) stay direct. `JsonTreeFormat` moves from the style into `JsonTreeOptions.format` (tree labels/search only; it never changes Code text or Table columns).
- **Shared types renamed**: `JsonTreeStyle` → `JsonEditorStyle`, `JsonTreeTheme` → `JsonEditorTheme`, `JsonTreeStrings` → `JsonEditorStrings` (and the delegate/edit strings), `JsonTreePalette` → `JsonEditorPalette`, `JsonTreeMetrics` → `JsonEditorMetrics`, `JsonTreeIcons` → `JsonEditorIcons`, `JsonTreeTokenStyles` → `JsonEditorTokenStyles`, `JsonTreeSize` → `JsonEditorSize`. `JsonEditorMode` / `JsonModeToggle` replace `JsonTreeViewMode` / `JsonTreeModeToggle`.
- **One shared toolbar**: `JsonTreeEditBar` is replaced by `JsonEditorToolbar` (history, mode commands, status) on every pane via `toolbarBuilder` / `showToolbar`, with one responsive labeled-to-icon policy. Tree search/selection/footer bars now bind to a `JsonTreeSession` (`session:` / `details.session`).
- **Code draft safeguards**: drafts live in `JsonCodeSession` (not route storage). A diverged draft whose document changed shows a conflict state; ordinary Apply is disabled and a confirmed **Replace document with draft** (valid same-load text only, history enabled) records one undoable edit. Fresh loads, controller swaps, and permission revocation clear drafts. Undo in Code routes to typing history while the draft diverges, otherwise to document history.
- Removed `JsonEditorStrings.editText`.
- **Shared types lose the `JsonTree` prefix**: `JsonTreeCanEdit` → `JsonEditorCanEdit`, `JsonTreeEditAction` → `JsonEditAction`, `JsonTreeErrorBuilder` → `JsonEditorErrorBuilder`, `JsonTreeValueBuilder` / `JsonTreeValueDetails` / `JsonTreeValueDisplay` → `JsonEditorValueBuilder` / `JsonEditorValueDetails` / `JsonEditorValueDisplay`, `JsonTreeValueTyping` → `JsonValueTyping`, `JsonTreeRowActionsVisibility` → `JsonEditorRowActionsVisibility`, `JsonTreeSearchOptions` → `JsonSearchOptions`, `JsonTreeGuideStyle` / `JsonTreeGuidePattern` / `JsonTreeGuideLayout` → `JsonEditorGuideStyle` / `JsonEditorGuidePattern` / `JsonEditorGuideLayout`, `JsonTreePathFormat` → `JsonPathFormat`, and `JsonTreeSelectionBarPlacement` → `JsonEditorSelectionBarPlacement` (now shared by Tree and Table). Tree-only types keep their `JsonTree` names.
- **`onEditRejected` moves to the widgets**: it is removed from `JsonTreeOptions`, `JsonCodeOptions`, and `JsonTableOptions` and is now a direct parameter on `JsonTree`, `JsonCode`, `JsonTable`, and `JsonEditor` (the host forwards it to the active pane).
- **Tree search builders move into `JsonTreeOptions`**: `searchBarBuilder` and `noMatchesBuilder` are no longer top-level parameters on `JsonTree` or `JsonEditor`; set them in `JsonTreeOptions`. `showSearchBar`, `enableSearchShortcut`, and `onSearchVisibilityChanged` stay common to all panes.
- **`copyWith` can clear nullable fields**: every nullable `copyWith` parameter on the options classes and the style/metrics models is now a `ValueGetter<T?>` — omit it to keep the current value, pass `() => null` to clear it, or `() => value` to set it. The old `clearColor:` / `clearFontFamily:` / `clearRootLabel:` style flags (and the palette equivalents) are removed.
- **Session state is encapsulated**: `JsonCodeSession` and `JsonTableSession` no longer expose mutable fields (`draft`, `baselineDocument`, `targetId`, `sortIdentity`, …). State is private with read-only getters (unmodifiable collections) and intent methods (`JsonCodeSession.isDiverged`, `setSearchQuery` / `setSearchOptions` / `clearSearch`, `JsonTableSession.selectTarget` / `setSort`, …); widget-to-session plumbing (`saveDraft`, `recordTypingUndo`, `updateSearch(source:)`, the `*Silently` family, `notifyDerivedChanged`, test counters) is `@internal`.
- **One permission gate across modes**: `JsonEditor.canEdit` gates every mode. The host combines it with any `JsonTreeOptions.canEdit` / `JsonTableOptions.canEdit` (all supplied gates must allow an action) and enforces the result in both Tree and Table; Code is read-only whenever any gate is supplied. Previously a gate set for one mode could be bypassed by switching to another.

### Improvements

- **Code mode opens in the editor directly**: entering Code mode with editing enabled lands in the focused text editor — the intermediate "Edit text" activation is gone. Cancel reverts the draft to the document instead of leaving the editor, Apply keeps editing the applied document, Copy JSON is available while editing (it copies the draft), and an untouched draft follows external document changes instead of going stale. Code mode's default pretty indent is four spaces (configurable via `JsonCodeOptions.indentSpaces`).
- **Showcase split by mode**: the example settings panel shows only controls affecting the active pane (tree indent width, code indent spaces, table flattening), and dataset loading no longer needs app-supplied undo/redo buttons — the package toolbar owns history in every mode.
- **Code indent guides and indentation commands**: `JsonCodeOptions.showIndentGuides` paints vertical guides aligned with leading whitespace in the viewer and editor (appearance via `indentGuideStyle`, reusing `JsonEditorGuideStyle`); Enter carries indentation and adds a level after `{`/`[` (`autoIndent`); opt-in Tab/Shift+Tab indent/outdent for single- and multi-line selections (`tabIndents`, Escape leaves the editor), each command one local typing-undo step. Tree `indentWidth` has no effect on Code.
- **Code search**: Find in `JsonCode` searches the draft source (never fold placeholders) by UTF-16 offsets, across lines, including invalid drafts; the read-only viewer gets Find without replace and stays virtualized. Case/whole-word/regex matching reuses the tree rules and pattern-length limit; Replace and Replace All change the draft only, Replace All computed from one snapshot (zero-width safe) as one local undo step; revealing a match opens only enclosing folds and scrolls both axes. The shared `JsonFindBar` drives Code and Table; search state is per pane in `JsonCodeSession` and never touches tree search.
- **Table search**: Find in `JsonTable` matches underlying primitive cell values in the chosen array (including off-screen rows), excluding headers, missing cells, collection summaries, and columns hidden by `maxColumns` (scope and hidden count are shown). Scope is all displayed columns or one column resolved by typed path segments; results follow displayed sort then column order, with optional "filter matching rows". Replace All checks `canEdit` and value typing per cell and applies as one atomic `applyEdits` batch (one notification, one undo step); a stale/invalid/denied batch changes nothing, reports the offending cell, and keeps the query. Matches recompute after edits and undo.
- **Pending-draft indicator**: `JsonModeToggle` (controlled form and the toggle built into `JsonEditor`) shows a dot on the Code segment — with a tooltip and semantics label from the new `JsonEditorStrings.codePendingDraft` — whenever the code draft diverges from the document. It uses the code session's cached `isDiverged` flag (no re-encode per build), appears after typing in Code and switching away, and disappears after Apply or Cancel. The value form of `JsonModeToggle` accepts `hasPendingCodeDraft` for hosts managing modes themselves.
- **Table copy and selection-bar options**: `JsonTableOptions` gains the shared Tree+Table settings — `copyIndent` (same semantics as Tree; selection copies no longer hard-code a two-space indent), `copyPathFormats` (the first format is used for copy-path), `selectionBarPlacement` (`docked` / `floating`), and a `selectionBarBuilder` slot.
- **Table row selection**: opt-in via `JsonTableOptions.enableRowSelection` (disabled by default) — row checkboxes and a tri-state header, Shift-click ranges in displayed order, keyboard toggling, and select-all-filtered; tracked by node id in `JsonTableSession`, kept through sorting, intersected on filter changes, cleared on target change/fresh load. The selection bar shows the count and copies full rows as a JSON array in display order; Duplicate/Remove check every target with `canEdit` and apply as one atomic undo step without mutating hidden rows (mutation buttons hidden read-only).

## 0.7.0

Multi-mode views: tree, code, and table presentations of the same document over one shared controller and undo history.

### Additions

- **View modes**: `JsonTreeViewMode` (`tree` / `code` / `table`), `JsonTree.viewMode`, and the detachable `JsonTreeModeToggle` segmented switch. Search/selection/edit/footer bars belong to tree mode; code and table modes are swapped in their place.
- **Code mode** (`JsonTreeCodeView`) keeps syntax colors, line numbers and fold controls visible during editing. Collapse multiline arrays and objects with the gutter arrows. Folding leaves the draft, clipboard selection and document history intact. Format and Minify operate on the entire draft. Apply commits it as a single undoable edit. Large drafts highlight the visible region, with a limit on style runs for very long minified lines.
- **Table mode** (`JsonTreeTableView`): arrays of objects as a grid — union-of-keys columns (capped, with a `+N` overflow indicator), header-tap sorting (view-only; document order untouched), inline cell editing for primitives, tap-to-insert for missing keys (each commit one undo step), and collection summaries for nested values.
- **Table flattening & row actions**: nested objects/arrays flatten by default into leaf columns from their property keys (`address.city`, `tags[0]`; opt out with `JsonTreeTableView.flattenNested: false`, which restores collection summaries). Missing flattened cells insert by creating any missing intermediate objects along their path, still as one undo step. Every row reserves space for tree-style `JsonTreeRowActions` on hover or focus (`showRowActions`, `rowActionsVisibility`) — copy value/path read-only, or edit/insert/more (copy JSON, copy path, duplicate row, remove row) when editable. All header/row extents are fixed and the sort arrow slot is always reserved, so sorting, hovering, and editing never shift the grid's layout.

### Usability and fixes

- The mode switch and code toolbar use labeled icons when space is tight. Code shows line numbers and places the caret at syntax errors. Unapplied code drafts survive mode changes in the same `JsonTree`. If the document changes, Apply stays disabled until the draft is cancelled.
- Table can show arrays of objects inside an object document. Choose the array by path, tap a header to cycle through ascending, descending and document order, or tap a row number to open the action menu. Actions leave the final cell accessible.
- The table editor shows the active path and value type, selects text for replacement, provides true/false choices and expands long values into a multiline field. Moving to another cell by tapping or using Tab or Shift+Tab commits a valid change. Escape cancels.
- Table edits honor `canEdit`, `valueTyping` and `onEditRejected`. Invalid and rejected edits leave the field open with a visible error. Code editing is disabled when a per-node `canEdit` callback is supplied.
- Both views respect text scaling and scrollbar visibility. The example exposes undo and redo while editing in either mode.

## 0.6.0

JSON Schema validation: a pure-Dart validator in the core library, opt-in diagnostics integrated with the tree UI, and schema-assisted editing.

### Additions

- **Core validator** (`validateJsonSchema`, `JsonSchemaDiagnostic`, `JsonSchemaDiagnosticSeverity` in `flutter_json_tree_core.dart`): validates a `JsonDocument` against decoded-JSON or boolean schemas with draft 2020-12 semantics for `type`, `enum`, `const`, `properties`/`required`/`additionalProperties`/`minProperties`/`maxProperties`, string length/`pattern`, numeric bounds/`multipleOf`, `prefixItems`/`items`/`uniqueItems`/`minItems`/`maxItems`, the combinators `allOf`/`anyOf`/`oneOf`/`not`/`if`-`then`-`else`, and local `#/...` `$ref`s. Malformed schema fragments and unresolvable refs produce warning diagnostics once instead of failing. Not supported: remote refs, `patternProperties`, `contains`, `propertyNames`, `dependentRequired`, `unevaluated*`, and `format` assertions.
- **Controller diagnostics**: `JsonTreeController(schema: ...)` / `controller.schema`, `diagnostics`, `diagnosticsForNode`, `errorCount`/`warningCount`, and `nextDiagnostic()` / `previousDiagnostic()` navigation. Diagnostics recompute after loads and every applied edit (full revalidation — ~80 ms at 100K nodes).
- **Tree UI**: `JsonTree(schema: ...)` for owned controllers; error/warning row badges with hover tooltips and screen-reader announcements; **Next/Previous problem** context-menu items and F8/Shift+F8 shortcuts; new `JsonTreeIcons.error` / `warning` and `JsonTreeStrings.nextProblem` / `previousProblem`.
- **Schema-assisted editing**: enum values from the edited node's schema appear as choice chips in the modal editor and as a dropdown in the inline editor; inserting into an object offers required-property hint chips that seed the key and a type-appropriate default value. New `JsonTreeEditStrings.allowedValues` label.

## 0.5.0

Data operations and large-document navigation on top of the editing core: sort children, extract a subtree as the new document, transform/filter by JSONPath, expand JSON-encoded strings in place, and page through huge collections with chunked range rows.

### Additions

- **Sorting** (`JsonSortEdit`, `JsonSortMode.byKeys` / `byValues`): `JsonDocument.sortChildren` and `JsonTreeController.sortChildren` reorder a collection's children stably (equal children keep their relative order in both directions), preserving node ids as one undo step. Value ordering is canonical JSON order: `null`, booleans (`false` before `true`), numbers, strings, arrays element-wise, then objects by sorted keys pairwise. The editing context menu gains a **Sort** submenu (gated by the new `JsonTreeEditAction.sort`), plus `JsonTreeIcons.sort` and `JsonTreeEditStrings.sort*` labels.
- **Extract subtree**: `JsonDocument.extractSubtree` / `JsonTreeController.extractSubtree` replace the document with a node's subtree (root id preserved, single undo step). Extracting the root is rejected with the new `JsonEditErrorCode.cannotExtractRoot`. The context menu gains **Extract as document** (`JsonTreeEditAction.extractSubtree`, `JsonTreeIcons.extractSubtree`).
- **JSONPath transform & filter**: `JsonDocument.transformJsonPath` / `filterJsonPath` and controller counterparts apply one atomic edit to the canonical matches of an expression (nested matches resolve to the outermost; duplicates and closing brackets are dropped). Transform maps each match's JSON value through a callback; filter prunes every node outside matched subtrees and their ancestors. No matches is an applied no-op that records no history entry.
- **Nested JSON-string parsing** (opt-in): `JsonTree.parseNestedJsonStrings` / `JsonDocument.parse(parseNestedJsonStrings: true)` expands string values that decode as JSON objects or arrays (up to `nestedJsonStringMaxLength`, default 32K, sharing the depth/node budgets) into inspectable children with a `JSON` badge, while invalid JSON stays a plain string. Encoding re-serializes the (possibly edited) children back into the string, and edits inside a nested string work through the normal editing operations.
- **Chunked range rows** (opt-in): `JsonTree.chunkSize` / `JsonTreeController.chunkSize` renders expanded collections larger than the chunk size as synthetic slice rows (`[0 … 99]`, `{entries 100 … 199}`) that expand to just their slice. Collections at least twice the chunk size start collapsed, chunk rows copy their slice as JSON, and reveal operations expand the slice containing their target. Chunk rows are view-level only — they never appear in the document, selection, or encodings of real nodes.

## 0.4.1

Editing polish and convenience APIs on top of 0.4.0.

### Breaking changes

- `JsonTreeContextMenuBuilder` now receives the row's default menu items as a fourth parameter (`defaultItems`), so custom entries can be composed with the built-in menu (`[...defaultItems, item]`) instead of rebuilding it. Existing closures must accept the extra parameter. Returning `null` still falls back to the defaults, and `[]` still suppresses the menu for the row.

### Additions

- Path-segment lookup and reveal: `JsonDocument.nodeAtPath(['items', 50, 'id'])`, plus `JsonTreeController.nodeAtPath` and `JsonTreeController.revealPath` — an escape-free convenience over JSONPath. `String` segments match object keys only and `int` segments array indices only (a numeric object key is addressed with `'50'`); unresolved paths return `null` / `false`.
- Hex color picker in the modal node editor: string values in `#RGB` / `#RGBA` / `#RRGGBB` / `#RRGGBBAA` form get a swatch button that opens a picker dialog with a hex field, RGB(A) sliders, and a preset palette. Output preserves the original form where possible: 3/4-digit values stay short when the picked color compresses to doubled nibbles, and expand to 6/8 digits otherwise. Inline editing remains text-only.
- `JsonTreeIcons.colorPicker` and `JsonTreeEditStrings.pickColor` / `apply` / `colorHexLabel` / `invalidHexColor` labels.

### Fixes

- On web, hovering a `JsonTree` with context menus enabled suppresses the browser's native context menu (hover-scoped and reference-counted across trees), so right-click shows only the tree's menu. Right-clicking elsewhere on the page keeps the browser menu.

## 0.4.0

Full JSON editing release — includes both the pure-Dart editing foundations (`0.3.0`, never released separately) and the complete Editing UI with Find & Replace (`0.4.0`). Editing is strictly opt-in (`readOnly: true` by default) so read-only trees pay zero overhead.

### Additions — Editing core (`flutter_json_tree_core.dart`)

- Immutable edit operations (`JsonEdit`: `JsonSetValueEdit`, `JsonRenameKeyEdit`, `JsonInsertEdit`, `JsonRemoveEdit`, `JsonMoveEdit`, `JsonDuplicateEdit`, `JsonChangeTypeEdit`, `JsonBatchEdit`) with structural sharing, stable `JsonNodeId` preservation, and incremental re-flattening.
- `JsonEditHistory` with undo/redo stacks, dirty tracking (`isDirty`, `markClean`), and `JsonDocumentChange` notifications (`onChanged`, `documentListenable`).
- Validation hooks (`JsonEditValidator`, `JsonEditValidationResult`, `JsonEditResult`, `JsonEditError`) with depth/node limits, duplicate-key rejection, and cycle/DAG-safe payload validation.
- Pure-Dart JSON-aware Find & Replace (`JsonTreeReplaceScope { all, keys, valuesOnly }`, `JsonTreeReplaceResult`) with case-sensitive, Unicode whole-word, and regex capture-group (`$&`, `$0`, `$1`–`$9`, `$$`) support, sibling key-collision tracking, and type-safe primitive coercion.
- `JsonTreeController` editing API: `setValue`, `renameKey`, `insert`, `remove`, `move`, `duplicate`, `changeType`, `applyEdit`, `applyEdits`, `undo`, `redo`, `markClean`, `replaceCurrent`, `replaceAll`, `canReplaceCurrent`, `hasReplaceableMatches`, `editingTarget`, `beginEdit`, and `cancelEdit`.

### Additions — Editing UI, Find & Replace, and UX (`flutter_json_tree.dart`)

- Opt-in editing on `JsonTree` (`readOnly: false`), per-node permission gating (`canEdit` / `JsonTreeEditAction`), `validator`, `onChanged`, `onEditRejected`, `valueTyping` (`preserve` / `infer`), and `editorPresentation` (`auto` / `inline` / `modal`).
- Inline row editing for keys and primitive values (`Enter`, `F2`, double-click, dynamic width matching text, boolean double-click toggle, `←`/`→` leaf key/value sub-focus, and `Insert` provisional rows).
- Adaptive modal node editor (dialog on desktop, bottom sheet on narrow/touch viewports) with `valueEditorBuilder`, `JsonTreeValueEditorDetails`, `JsonTreeEditDraft`, and a touch-friendly mobile action sheet.
- Built-in `JsonTreeEditBar` (`showEditBar`, `editBarBuilder`, `JsonTreeEditBarDetails`) with Undo, Redo, dirty indicator, status live region, and `trailing` slot.
- Built-in Find & Replace in `JsonTreeSearchBar` (`Ctrl+H` / `Cmd+Option+F`, collapsible Replace row, `All / Keys / Values` scope toggle, Zed-inspired `R⤵` / `R*` Replace & Replace All glyphs, single-step undo, and live-region announcements).
- Upgraded `JsonTreeSelectionBar` with bulk **Duplicate**, **Cut**, and **Remove** actions when editable, plus `JsonTreeSelectionBarPlacement` (`docked` / `floating` bottom pill with zero layout shift).
- Context menu editing section with cascading submenus (`Change type`, `Insert`), clipboard Cut/Copy/Paste, keyboard shortcuts (`Delete`, `Ctrl/Cmd+D`, `Ctrl/Cmd+Z`, `Ctrl/Cmd+Shift+Z`, `Ctrl/Cmd+X/C/V`), persistent target-row highlight while open, and focus restoration on dismiss.
- Visual polish: `:focus-visible` keyboard-only focus rings (no double borders with selection), borderless soft fill in checkbox mode, and smooth direction-aware gradient fade behind row action overlays so long values never collide with buttons.
- Localization (`JsonTreeEditStrings` on `JsonTreeStrings.edit`) and new `JsonTreeIcons` for editing, types, and replace.

## 0.2.0

Customization, navigation, and reading release. It includes every breaking API cleanup planned before editing support lands, so expect fewer breaking changes in later 0.x releases.

### Breaking changes

- Removed `JsonTree.headerBuilder`, `JsonTree.searchBar`, and the old `JsonTreeHeaderBuilder`, `JsonTreeSelectionBarBuilder`, and `JsonTreeFooterBuilder` typedefs.
- `JsonTree.selectionBarBuilder` and `JsonTree.footerBuilder` now use slot builders that receive a details object and the default widget.
- Slot visibility is uniform: `showSearchBar`, `showSelectionBar`, and `showFooter` decide whether a slot is shown; builders no longer force a slot visible.
- `JsonTree.footerBuilder` now requires `showFooter: true`; previously it rendered regardless.
- `JsonTreeSelectionIndicator` is now `{ highlight, checkbox }`. The left-gutter checkbox column is removed; `checkbox` renders inline at each row's indentation (formerly `inlineCheckbox`).
- Copied paths now default to dot-notation JSONPath (`$.users[0].name`) instead of bracket notation (`$['users'][0]['name']`). `JsonNode.path` is unchanged; choose the output with `JsonTree.copyPathFormats` or `JsonDocument.formatPath`.
- Removed the deprecated `JsonTreeStyle.compact` / `comfortable` and `JsonTreeMetrics.compact` / `comfortable` aliases; use `JsonTreeMetrics.sm` / `lg`.
- Removed `JsonTreeController.isNodeCollapsed` (use `!isExpanded(node)`) and `JsonNode.flatIndex` (use `node.id.index`).
- Renamed for clarity and consistency:

  | Before | After |
  |---|---|
  | `JsonTree.maxDepth` / `maxNodes` | `maxParseDepth` / `maxParseNodes` |
  | `JsonTree.actionsBuilder`, `showDefaultActions`, `JsonTreeActionsBuilder` | `rowActionsBuilder`, `showDefaultRowActions`, `JsonTreeRowActionsBuilder` |
  | `JsonDocument.maxDepth` | `JsonDocument.depth` |
  | `JsonDocument.nodeAt` | `JsonDocument.nodeById` |
  | `JsonDocument.encode` | `JsonDocument.encodeNode` |
  | `JsonNode.childrenCount` | `JsonNode.childCount` |
  | `controller.pruneNonMatches` | `controller.filterToMatches` |
  | `controller.findJsonPath` | `controller.queryFirstJsonPath` |
  | `controller.toggleAll` | `controller.toggleExpandAll` |
  | `controller.collapseToLevel(level)` | `controller.collapseToDepth(depth)` |
  | `controller.expandPathTo` | `controller.expandAncestors` |
  | `controller.isNodeExpanded` / `setNodeExpanded` | `isExpanded` / `setExpanded` |
  | `controller.isNodeSelected` / `setNodeSelected` / `toggleNodeSelection` / `isNodePartiallySelected` | `isSelected` / `setSelected` / `toggleSelected` / `isPartiallySelected` |
  | `JsonTreeSearchOptions.useRegex` | `JsonTreeSearchOptions.regex` |
  | `JsonTreeSearchBar.showPruneToggle`, `debounce` | `showFilterToggle`, `debounceDuration` |
  | `JsonTreePalette.highlight` / `highlightText` | `matchFill` / `matchText` |
  | `JsonTreePalette.activeMatch` / `activeMatchText` | `currentMatchFill` / `currentMatchText` |
  | `JsonTreeRowData.highlightColor` / `highlightTextColor` | `matchColor` / `matchTextColor` |
  | `JsonTreeMetrics.indentSize` | `JsonTreeMetrics.indentWidth` |
  | `JsonTreeStyle.iconAnimationDuration` | `JsonTreeStyle.expandAnimationDuration` |
  | `JsonTreeIcons.pruneMode` | `JsonTreeIcons.filter` |
  | `JsonTreeStrings.pruneMode` / `regexLabel` / `closingBracketLabel` | `filterToMatches` / `regex` / `closingBracket` |

### Additions

- `JsonTreeSize` (`adaptive`, `xs`, `sm`, `md`, `lg`), `JsonTreeMetrics.xs` / `sm` / `md` / `lg`, and `JsonTreeMetrics.fromSize`. The search bar, selection bar, footer, context menu, checkboxes, and row action buttons all scale with the metrics.
- `searchBarBuilder`, `noMatchesBuilder`, `JsonTreeSearchBarDetails`, `JsonTreeSelectionBarDetails`, `JsonTreeFooterDetails`, and `JsonTreeNoMatchesBuilder`.
- `JsonTree.rowActionsVisibility` with `JsonTreeRowActionsVisibility.hoverOrFocus` / `JsonTreeRowActionsVisibility.always`, and `JsonTree.selectOnRowTap`.
- `trailing` on `JsonTreeSearchBar`, `JsonTreeSelectionBar`, and `JsonTreeFooter`; `narrowLayoutBreakpoint` on the two bars.
- `JsonTreeIcons.clearSelection`.
- `JsonTree.valueOverflow` (`JsonTreeValueOverflow.ellipsis` / `JsonTreeValueOverflow.scroll`) and `JsonTree.maxRowWidth` for long values, with the widest row measured once per document and cached.
- `JsonTree.valueBuilder`, `JsonTreeValueBuilder`, `JsonTreeValueDetails`, and `JsonTreeValueDisplay` for custom value text, styles, and leading/trailing spans. `JsonTreeRowData.buildSpans` honors the resolved display.
- `JsonTreeTokenStyles` and `JsonTreeStyle.tokenStyles` for per-token text style overrides (bold keys, italic strings, and so on).
- `JsonTreePathFormat` (`jsonPath`, `javaScript`, `jq`) and `JsonDocument.formatPath`, with per-format context-menu items driven by `JsonTree.copyPathFormats`.
- `JsonTreeStrings.copyPathAsJsonPath`, `copyPathAsJavaScript`, and `copyPathAsJq`.
- Hover tooltips for truncated values: after a short delay, a row whose value does not fit shows the complete value (capped at 2,000 characters) in a themed popup.
- `Show full value` context-menu action for primitive rows, opening a themed, selectable dialog with Copy and Close. `JsonTree.fullValueBuilder`, `JsonTreeFullValueBuilder`, `JsonTreeFullValueDetails`, and `kMaxFullValuePreviewChars` customize it; very large values preview their first 100,000 characters while Copy uses the whole value.
- `JsonTree.showStickyParents` and `JsonTree.maxStickyParents` pin ancestor collection rows above the viewport (VS Code-style sticky scroll), with push-up as each collection ends, horizontal scrolling, and tap-to-reveal.
- `JsonTreeStrings.showFullValue`, `close`, and `fullValueTruncatedTemplate`; `JsonTreeIcons.showFullValue`.
- Context-menu actions to expand all, collapse all, or collapse to the focused row's depth, plus the `*` shortcut that expands the focused collection's subtree.
- `JsonTreeStrings.expandAll`, `collapseAll`, and `collapseToThisDepth`; `JsonTreeIcons.expandAll`, `collapseAll`, and `collapseToDepth`.

### Fixes

- Custom search bars now receive the tree's search focus node, so `Ctrl`/`Cmd`+`F` focuses them.
- Custom footers now rebuild when the focused row changes.
- Row overlay actions can be reached on touch devices via `rowActionsVisibility: JsonTreeRowActionsVisibility.always`.

## 0.0.1

Initial release of `flutter_json_tree`.

- **Core model, parser, encoder & JSONPath (`package:flutter_json_tree/flutter_json_tree_core.dart`):** Immutable `JsonDocument` and `JsonNode` with `JsonDocument.parse` (`maxDepth` / `maxNodes` bounds, circular-reference detection, non-finite number handling), `encode`, `encodeSelection`, and `queryJsonPath`, alongside `JsonTreeFormat`, `JsonTreeSearchOptions`, and `JsonTreeStrings`.
- **Controller:** `JsonTreeController` with `load`, `loadAsync`, `setDocument`, incremental subtree splicing, `nodeById`, `toggleExpanded`, canonical hierarchical selection, `encodeNode` / `encodeSelection`, JSONPath helpers (`queryJsonPath`, `findJsonPath`, `revealJsonPath`), and debounced/regex/whole-word search (`search`, `searchDebounced`, `pruneNonMatches`, `clearSearch`, `searchError`).
- **Tree widget & standalone chrome:** `JsonTree` and `JsonTree.controlled`, custom builders (`rowBuilder`, `actionsBuilder`, `contextMenuBuilder`, `selectionBarBuilder`, `headerBuilder`, `footerBuilder`, `loadingBuilder`, `errorBuilder`, `emptyBuilder`), `JsonTreeSearchBar`, `JsonTreeSelectionBar`, `JsonTreeFooter`, keyboard navigation, roving focus, context menus, and clipboard callbacks (`onJsonCopied`, `onPathCopied`).
- **Theming & localization:** Composable `@immutable` `JsonTreeStyle` (`JsonTreePalette`, `JsonTreeMetrics`, `JsonTreeFormat`, `JsonTreeGuideStyle` with `JsonTreeGuidePattern` / `JsonTreeGuideLayout`, `JsonTreeIcons`, `JsonTreeSelectionIndicator`), `JsonTreeTheme`, `fromColorScheme` / `fromHighlightTheme` factories, RTL layout support, and `JsonTreeStrings` / `JsonTreeStringsDelegate` (`byLocale`).
