## 0.7.0

Tree, code, and table presentations of one JSON document over a single document controller and one shared undo history, as standalone panes plus a switchable editor host.

### Breaking changes

- **Controllers split by responsibility**: `JsonTreeController` is removed. `JsonDocumentController` owns the document, validated edits, schema diagnostics, and the single undo history; `JsonTreeSession` owns one tree pane's expansion, selection, search, reveal, and inline-edit state (bound to its document controller for life — `JsonTree.controlled` with a session bound to a different document now throws a `StateError` in every build mode instead of only asserting in debug); `JsonCodeSession` and `JsonTableSession` hold per-pane code-draft and table-target state; `JsonEditorController` owns guarded mode switching (`requestMode`, no writable mode property) and one lazy session per mode. Dispose the editor controller (and its sessions) before its borrowed document controller.
- **Standalone panes and a switchable host**: use `JsonTree` (hierarchy), `JsonCode` (JSON text), or `JsonTable` (array grid) for a fixed presentation, each with owned (`data:`) and controlled (`.controlled(document: …)`) constructors, or `JsonEditor` / `JsonEditor.controlled(controller: …)` to switch presentations over one document. Editing is opt-in everywhere: `readOnly` defaults to `true` on all four entry points. `JsonTree.controlled` now takes `document:` plus an optional `session:`.
- **Typed options**: flat pane arguments move to exactly one immutable options group per pane — `JsonTreeOptions`, `JsonCodeOptions` (including `indentSpaces`, default 4), and `JsonTableOptions` — shared between standalone and hosted use. Common inputs (`readOnly`, `style`, `strings`, toolbar/search visibility, scrollbar and loading/error/empty builders) stay direct. `JsonTreeFormat` moves from the style into `JsonTreeOptions.format` (tree labels/search only; it never changes Code text or Table columns). `onEditRejected` moves from the options classes to a direct parameter on `JsonTree`, `JsonCode`, `JsonTable`, and `JsonEditor` (the host forwards it to the active pane). `noMatchesBuilder` stays in `JsonTreeOptions`; `showSearchBar`, `enableSearchShortcut`, and `onSearchVisibilityChanged` stay common to all panes.
- **Shared types renamed**: `JsonTreeStyle` → `JsonEditorStyle`, `JsonTreeTheme` → `JsonEditorTheme`, `JsonTreeStrings` → `JsonEditorStrings` (and the delegate/edit strings), `JsonTreePalette` → `JsonEditorPalette`, `JsonTreeMetrics` → `JsonEditorMetrics`, `JsonTreeIcons` → `JsonEditorIcons`, `JsonTreeTokenStyles` → `JsonEditorTokenStyles`, `JsonTreeSize` → `JsonEditorSize`, `JsonTreeCanEdit` → `JsonEditorCanEdit`, `JsonTreeEditAction` → `JsonEditAction`, `JsonTreeErrorBuilder` → `JsonEditorErrorBuilder`, `JsonTreeValueBuilder` / `JsonTreeValueDetails` / `JsonTreeValueDisplay` → `JsonEditorValueBuilder` / `JsonEditorValueDetails` / `JsonEditorValueDisplay`, `JsonTreeValueTyping` → `JsonValueTyping`, `JsonTreeRowActionsVisibility` → `JsonEditorRowActionsVisibility`, `JsonTreeSearchOptions` → `JsonSearchOptions`, `JsonTreeGuideStyle` / `JsonTreeGuidePattern` / `JsonTreeGuideLayout` → `JsonEditorGuideStyle` / `JsonEditorGuidePattern` / `JsonEditorGuideLayout`, `JsonTreePathFormat` → `JsonPathFormat`, and `JsonTreeSelectionBarPlacement` → `JsonEditorSelectionBarPlacement` (now shared by Tree and Table). Tree-only types keep their `JsonTree` names. `JsonEditorMode` / `JsonModeToggle` are the mode-switching types.
- **One shared toolbar**: `JsonTreeEditBar` is replaced by `JsonEditorToolbar` (history, mode commands, status) on every pane via `toolbarBuilder` / `showToolbar`, with one responsive labeled-to-icon policy. Tree search/selection/footer bars now bind to a `JsonTreeSession` (`session:` / `details.session`).
- **Consistent chrome in every pane**: all panes now stack the same bars in the same order — toolbar, find bar, notice strip, content, docked selection bar, footer/status (the Tree search bar moves below the toolbar). `JsonTreeSearchBar` is a thin adapter over the one shared `JsonFindBar` (Tree replace scope All/Keys/Values and Table column scope sit in the find bar's scope slot after the field; the filter toggle moved outside the field; the glyph Replace/Replace all buttons are replaced by labeled buttons, icon-only when narrow); its text fields now use the shared keys `jsonFindField` / `jsonFindReplaceField` instead of `jsonTreeSearchField` / `jsonTreeReplaceField`, and `JsonTreeOptions.searchBarBuilder` receives the new default bar. Toolbar labels never ellipsize: commands collapse labeled → icon-only → a trailing **More** menu (`JsonEditorStrings.more`, new), with Apply and its secondary action pinned; **Find** shows the same toggled (tonal + semantics) state in every pane while open (`JsonEditorCommand.toggle` / `selected`, new; the Table target picker is a toolbar mode action via the new `JsonEditorToolbar.modeActions`). Errors and rejections render in a shared notice strip instead of bare text or snackbars — Code parse/draft errors (the message keeps the `jsonCodeError` key, and the stale-draft notice carries the Replace-with-draft action, replacing the commit-strip entry), Table edit/Replace All rejections (no `ScaffoldMessenger` dependency; no `SnackBar` anywhere in the package), Tree rejections outside an editor, and the modal editor's error banner — dismissible except blocking conflicts, with live-region semantics. Copy feedback is identical everywhere: the screen-reader announcement plus the copied icon/label on the invoking control for ~1.5 s at reserved width (menu-invoked copies only announce; `JsonEditorCommand.copied`, new). `JsonFindBar.onClose` is now optional, and `JsonEditorChromeMetrics` gains required `buttonHorizontalPadding` / `buttonRadius` / `menuItemHeight` fields with the shared button extent raised to a 32px minimum.
- **Optional bars unified; shared menus, dialogs, and status bar**: `showToolbar`, `showSearchBar`, `showSelectionBar`, and `showStatusBar` are direct parameters (all default `true`) on `JsonTree`, `JsonCode`, `JsonTable`, and `JsonEditor` (Code has no selection bar), each with a `(context, details, defaultWidget)` builder slot (`toolbarBuilder`, `searchBarBuilder`, `selectionBarBuilder`, `statusBarBuilder`; on `JsonEditor` the pane-specific `treeSearchBarBuilder` / `codeSearchBarBuilder` / `tableSearchBarBuilder`, `treeSelectionBarBuilder` / `tableSelectionBarBuilder`, and `treeStatusBarBuilder` / `codeStatusBarBuilder` / `tableStatusBarBuilder`). `JsonTreeOptions.showSelectionBar`, `JsonTableOptions.showSelectionBar`, `JsonTreeOptions.showFooter`, and the options-level `searchBarBuilder` / `selectionBarBuilder` / `footerBuilder` are removed; the Tree breadcrumb footer is now the shared status bar, shown by default (`JsonTreeFooter` remains the Tree status-bar widget, and `JsonTreeFooterBuilder` / `JsonTreeFooterDetails` remain as aliases). Hiding any bar never disables its shortcuts or session updates. All popover menus — Tree context menu, Table row menu, Table target picker, inline value picker, toolbar More, and find-bar scopes — render through one shared menu component (Table touch rows use the Tree action sheet), and the Code overwrite confirmation, full-value dialog, color picker, and modal node editor dialog share one dialog scaffold. The Table toolbar no longer carries status text: target path, item counts, and a copy-path action live in the Table status bar (Tree: focused-node breadcrumb; Code: `Ln/Col`, validity, line count). New `JsonEditorStrings`: `validJson`, `codeLineColumnTemplate`, `line` / `lines`, and `tableShownTemplate`.
- **`copyWith` can clear nullable fields**: every nullable `copyWith` parameter on the options classes and the style/metrics models is now a `ValueGetter<T?>` — omit it to keep the current value, pass `() => null` to clear it, or `() => value` to set it. The old `clearColor:` / `clearFontFamily:` / `clearRootLabel:` style flags (and the palette equivalents) are removed.
- **Session state is encapsulated**: `JsonCodeSession` and `JsonTableSession` no longer expose mutable fields (`draft`, `baselineDocument`, `targetId`, `sortIdentity`, …). State is private with read-only getters (unmodifiable collections) and intent methods (`JsonCodeSession.isDiverged`, `setSearchQuery` / `setSearchOptions` / `clearSearch`, `JsonTableSession.selectTarget` / `setSort`, …); widget-to-session plumbing (`saveDraft`, `recordTypingUndo`, `updateSearch(source:)`, the `*Silently` family, `notifyDerivedChanged`, test counters) is `@internal`.
- **One permission gate across modes**: `JsonEditor.canEdit` gates every mode. The host combines it with any `JsonTreeOptions.canEdit` / `JsonTableOptions.canEdit` (all supplied gates must allow an action) and enforces the result in Tree, Code, and Table; Code is read-only whenever any gate is supplied.
- Removed `JsonEditorStrings.editText`.

### Additions

- **`JsonCode`**: JSON text with syntax highlighting, line numbers, and fold controls that stay visible while editing. Entering Code with editing enabled opens directly in the focused editor. Format and Minify reformat the whole draft locally; Apply commits it as one undoable edit and keeps editing the applied document; **Revert** (`JsonEditorStrings.revert`, new) discards the draft back to the document without leaving the editor (Tree and Table use Cancel because their edits end). `Ctrl`/`Cmd`+`Enter` in the editor applies the draft with the toolbar Apply enablement, and with `showToolbar: false` a compact Revert / Apply commit strip appears while the draft diverges or is stale (the confirmed Replace-with-draft overwrite lives in the stale-draft notice instead), so commit/discard always has an accessible route. A diverged draft whose document changed shows a conflict state: ordinary Apply is disabled and a confirmed **Replace document with draft** (valid same-load text only, history enabled) records one undoable overwrite. Fresh loads, controller swaps, and permission revocation clear drafts. Copy JSON is available while editing (it copies the draft). Undo in Code routes to typing history while the draft diverges, otherwise to document history.
- **Code indentation**: default pretty indent is four spaces (`JsonCodeOptions.indentSpaces`). `JsonCodeOptions.showIndentGuides` paints vertical guides aligned with leading whitespace in viewer and editor (appearance via `indentGuideStyle`, reusing `JsonEditorGuideStyle`); Enter carries indentation and adds a level after `{`/`[` (`autoIndent`); opt-in Tab/Shift+Tab indent/outdent for single- and multi-line selections (`tabIndents`, Escape leaves the editor), each command one local typing-undo step. Tree `indentWidth` has no effect on Code.
- **Code search**: Find in `JsonCode` searches the draft source (never fold placeholders) by UTF-16 offsets, across lines, including invalid drafts; the read-only viewer gets Find without replace and stays virtualized. Case/whole-word/regex matching reuses the tree rules and pattern-length limit; Replace and Replace All change the draft only, Replace All computed from one snapshot (zero-width safe) as one local undo step; revealing a match opens only enclosing folds and scrolls both axes. The shared `JsonFindBar` drives Tree, Code, and Table; search state is per pane in each pane's session and never touches another pane's search. Matches are exported as `JsonTextMatch` (UTF-16 `start`/`end`) from both barrels.
- **`JsonTable`**: arrays of objects as a grid, chosen by typed path (`JsonTableOptions.targetPath`) or the target picker. Columns are the union of leaf property paths across rows in first-seen order, capped by `maxColumns` with a hidden-count indicator; header taps cycle ascending/descending/document order (view-only, document order untouched). Nested objects/arrays flatten by default into leaf columns from their property keys (`address.city`, `tags[0]`; opt out with `JsonTableOptions.flattenNested: false`, which restores collection summaries). Primitive cells edit inline (Tab/Shift+Tab commit and move, Escape cancels, expand button for multiline values, boolean toggle); missing cells insert on edit, creating any missing intermediate objects along their path, still as one undo step. Every row reserves space for tree-style `JsonTreeRowActions` on hover or focus (copy value/path when read-only; edit/insert/more — copy JSON, copy path, duplicate row, remove row — when editable). All header/row extents are fixed and the sort-arrow slot is always reserved, so sorting, hovering, and editing never shift the grid.
- **Table search**: Find in `JsonTable` matches underlying primitive cell values in the chosen array (including off-screen rows), excluding headers, missing cells, collection summaries, and columns hidden by `maxColumns` (scope and hidden count are shown). Scope is all displayed columns or one column resolved by typed path segments; results follow displayed sort then column order, with optional "filter matching rows". Replace All checks `canEdit` and value typing per cell and applies as one atomic `applyEdits` batch (one notification, one undo step); a stale/invalid/denied batch changes nothing, reports the offending cell, and keeps the query. Matches recompute after edits and undo.
- **Table row selection and copy**: opt-in via `JsonTableOptions.enableRowSelection` (disabled by default) — row checkboxes and a tri-state header, Shift-click ranges in displayed order, keyboard toggling, and select-all-filtered; tracked by node id in `JsonTableSession`, kept through sorting, intersected on filter changes, cleared on target change/fresh load. The selection bar shows the count and copies full rows as a JSON array in display order; Duplicate/Remove check every target with `canEdit` and apply as one atomic undo step without mutating hidden rows (mutation buttons hidden read-only). `JsonTableOptions` gains the shared Tree+Table settings — `copyIndent` (same semantics as Tree; selection copies no longer hard-code a two-space indent), `copyPathFormats` (the first format is used for copy-path), `selectionBarPlacement` (`docked` / `floating`). The table toolbar Copy follows the same rule: it copies the selected rows, or the active row when that row is currently displayed, labels the actual target (`JsonEditorStrings.copyRow` / `copySelectedCount`), and is disabled with no target.
- **`JsonEditor` and `JsonModeToggle`**: switch presentations over one document through `JsonEditorController.requestMode` only; an invalid in-progress tree/table edit refuses the switch and keeps its draft, focus, and error, and leaving Code never applies or discards its draft. Only the active pane's renderer is mounted. The toggle (value or `.controlled` form, and the toggle built into `JsonEditor`) shows a dot on the Code segment — with a tooltip and semantics label from `JsonEditorStrings.codePendingDraft` — whenever the code draft diverges from the document, using the code session's cached `isDiverged` flag (no re-encode per build); it appears after typing in Code and switching away, and disappears after Apply or Revert. The value form accepts `hasPendingCodeDraft` for hosts managing modes themselves.
- **`JsonTextMatch`** is exported from `flutter_json_tree_core.dart` (and therefore the main barrel) as the public match type returned by `JsonCodeSession.searchMatches` / `currentSearchMatch`; the plain-text search functions remain internal.
- **New strings**: `JsonEditorStrings.revert` ("Revert", for Code), `JsonEditorStrings.copyRow` ("Copy row", for the table toolbar Copy target), and `JsonEditorStrings.more` ("More", for the toolbar overflow menu).

### Improvements

- **One menu, dialog, and status-bar look in every pane**: shared-action menus keep the same naming and order (Copy JSON, Copy path, Insert, Duplicate, destructive Remove), dialogs share padding/radius/title/actions, and every pane ends with the same bottom status bar at the same height — see the breaking-changes bullet above.
- **Session restore is bound to the document controller's identity**: a code draft, table target, sort, or row selection is restored only when it was saved against the same controller (load generations collide across independent controllers). Mounting a session against a different controller resets it and starts fresh instead of offering a foreign draft, target, or selection.
- **Code mode opens in the editor directly**: entering Code mode with editing enabled lands in the focused text editor. Revert restores the draft to the document instead of leaving the editor, Apply keeps editing the applied document, and an untouched draft follows external document changes instead of going stale.
- **Hidden toolbars keep a commit route**: with `showToolbar: false`, Code still applies via `Ctrl`/`Cmd`+`Enter` and shows a compact docked Revert/Replace/Apply strip for diverged or stale drafts; Table cell editors and Tree inline/modal editors own their Apply/Cancel (or Enter/Escape) without the toolbar.
- **Showcase split by mode**: the example settings panel shows only controls affecting the active pane (tree indent width, code indent spaces, table flattening), and dataset loading no longer needs app-supplied undo/redo buttons — the package toolbar owns history in every mode.
- **Pending-draft indicator** on the Code mode segment tracks the diverged-draft lifecycle across mode switches (see Additions).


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
