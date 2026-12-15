# Roadmap

See the [public API stabilization plan](docs/api-stability-plan.md) for the proposed 0.7 migration, regression tests and 1.0 release criteria.

Planned work for `flutter_json_tree`, smallest and most self-contained first.
The long-term goal is a full JSON editor in the spirit of tools like JSON
Editor Online, built on top of the read-only viewer without slowing it down.

Before 1.0, minor releases can remove superseded APIs immediately. Each break
needs a migration example and regression coverage. Patch releases stay
compatible. Starting with 1.0, breaking changes require a new major version.

Status: ✅ done · 🚧 in progress · ⬜ planned

## 0.1.0 — Customization (shipped in 0.2.0)

Make every part of the viewer customizable before the API settles. These items
were never released separately; they shipped together with 0.2.0.

- ✅ Inline checkbox selection indicator (`JsonTreeSelectionIndicator.checkbox`)
- ✅ Size presets (`JsonTreeSize`: `adaptive`, `xs`, `sm`, `md`, `lg`) and
  metric-adaptive chrome sizing
- ✅ One slot-builder pattern for the search bar, selection bar, and footer
  (`(context, details, defaultWidget)`), `noMatchesBuilder`, `trailing` slots,
  configurable narrow breakpoints
- ✅ Touch ergonomics: `rowActionsVisibility`, `selectOnRowTap`
- ✅ `JsonTreeIcons.clearSelection`
- ✅ Long values: `JsonTreeValueOverflow { ellipsis, scroll }`, with scroll
  width computed once per document from the monospace advance
- ✅ Custom value display: `valueBuilder` (dates, color swatches, boolean
  checkboxes, units) and collapsed-summary overrides (`{…} 12 keys`)
- ✅ Per-token `TextStyle` overrides (bold keys, italic strings)

## 0.2.0 — Navigation and reading (shipped)

- ✅ See full long values without variable row heights: hover tooltip, and a
  "Show full value" dialog with Copy / Close and `fullValueBuilder` customization
- ✅ Sticky parent rows while scrolling deep objects (`showStickyParents`,
  `maxStickyParents`)
- ✅ Copy path as JSONPath, JavaScript accessor, or jq
- ✅ Expand/collapse to a depth from the UI (`collapseToDepth` on the
  controller, exposed in the context menu and the `*` shortcut)

## 0.3.0 — Editing foundations (shipped in 0.4.0)

Editing stays opt-in; read-only trees must not pay for it. These items were
never released separately; they shipped together with 0.4.0.

- ✅ Edit operations in the pure-Dart core: set value, rename key, insert,
  remove, move, duplicate, change type
- ✅ Stable node ids across edits and incremental re-flattening (no full
  re-parse per edit)
- ✅ Undo/redo history
- ✅ `JsonTreeController` edit API and change notifications (`onChanged`)
- ✅ Validation hooks (reject or flag invalid edits)

## 0.4.0 — Editing UI (shipped)

- ✅ `readOnly` flag (default `true`)
- ✅ Inline edit for values and keys (Enter/F2 to edit, Escape to cancel)
- ✅ Modal node editor (dialog on desktop, bottom sheet on mobile) and
  `valueEditorBuilder` customization
- ✅ Change value type
- ✅ Insert before/after, insert object/array/value, duplicate, remove
- ✅ Cut/copy/paste of nodes
- ✅ Editing section in the context menu and keyboard shortcuts
  (Delete, Ctrl/Cmd+Z, Ctrl/Cmd+Shift+Z)
- ✅ Find & Replace in core, controller, and built-in `JsonTreeSearchBar`
  (keys/values/all scope, regex capture groups, single-step undo)
- ✅ Bulk edit actions (`Duplicate`, `Cut`, `Remove`) and `docked` / `floating`
  placement in `JsonTreeSelectionBar`

## 0.4.1 — Editing polish & convenience APIs (shipped)

Quality-of-life additions on top of 0.4.0.

- ✅ Simple path-segment lookup & reveal API (`JsonDocument.nodeAtPath` and
  `JsonTreeController.revealPath(['items', 50, 'id'])`) as an escape-free
  convenience over JSONPath
- ✅ Composable `contextMenuBuilder` (receives the default menu items so
  hosts can append/prepend custom entries without rebuilding the built-in
  menu)
- ✅ Web right-click polish: hover-scoped, ref-counted
  `BrowserContextMenu.disableContextMenu()` suppression so right-clicking inside
  `JsonTree` on web does not open the native browser menu alongside ours

## 0.5.0 — Large-document navigation & data operations (shipped)

- ✅ Chunked range rows (`[0 … 99]`, `{entries 100 … 199}`) as view-level
  synthetic rows for huge collections (`chunkSize`), paired with the
  auto-collapse guardrail for collections at least twice the chunk size
- ✅ Opt-in nested JSON-string parsing (`parseNestedJsonStrings` with size cap,
  expandable inspection, badge, and raw fallback for invalid JSON)
- ✅ Sort keys and arrays (ascending/descending, by key or value, single-step
  undo)
- ✅ Transform and filter/map subtrees via JSONPath
- ✅ Extract a subtree as the new document (reversible via undo)

## 0.6.0 — JSON Schema validation (shipped)

- ✅ Pure-Dart JSON Schema validator in `flutter_json_tree_core.dart`
- ✅ Inline row error/warning badges, hover diagnostic tooltips, and
  next/previous error navigation
- ✅ Schema-assisted editing (enum suggestions and required-property hints in
  inline and modal editors)

## 0.7.0 — Multi-mode views: standalone panes and a switchable editor (in development)

- ✅ Standalone `JsonTree`, `JsonCode`, and `JsonTable` with a shared
  `JsonEditor` host over one document and one undo history
- ✅ Controllers split by responsibility: `JsonDocumentController` (document,
  edits, history), per-mode sessions (`JsonTreeSession`, `JsonCodeSession`,
  `JsonTableSession`), and `JsonEditorController` with guarded mode switching
- ✅ Typed per-pane options (`JsonTreeOptions`, `JsonCodeOptions`,
  `JsonTableOptions`), configurable Code indentation, and draft-conflict
  recovery for stale code drafts
- ✅ Consistent toolbars, buttons, and shortcuts across modes; suppressing
  the toolbar still leaves an accessible Apply/Revert route for code drafts
  (`Ctrl`/`Cmd`+`Enter` plus a compact commit strip)
- ✅ Code guides, auto-indent, and indent/outdent commands
- ✅ Code find/replace over the draft source (UTF-16 ranges, fold-aware
  reveal)
- ✅ Table find/replace with column scope, row filtering, and validated
  batch replace
- ✅ Table row selection (checkboxes, ranges, shared selection bar actions)
  and a toolbar Copy that targets the selected/active row in displayed order
- ✅ Mode-specific showcase settings
- ✅ Hex color picker in Tree and Table, with editable swatches and
  support for `#RGB`, `#RGBA`, `#RRGGBB`, and `#RRGGBBAA`
- ✅ Date and time picker for ISO-style strings in Tree and Table. It
  preserves the existing date/time shape, seconds, fractional precision,
  and UTC or numeric offset.

- ⬜ Pass G1–G7 and G9 for the clean break from 0.4.0. Publish the migration guide.

## 0.8.0 — Consumer trials and Structural Diff view

- ⬜ Pass G8 and repeat G9. Trial custom chrome and independent panes over one document.

### Carried over from 0.7.0

- ⬜ Responsive "More" menu overflow in `JsonEditorToolbar`
- ⬜ Table `Ctrl`/`Cmd`+`A` select-all-rows shortcut
- ⬜ Table find/replace preview before applying
- ⬜ Showcase column-width, line-number, and fold controls
- ⬜ Pure-Dart structural JSON diff engine (added, removed, changed, moved)
- ⬜ Side-by-side and unified diff viewer widgets with jump-to-next-change
  navigation

### Additional value pickers

- ⬜ Searchable schema enum picker for longer lists of allowed values
- ⬜ JSON reference picker that inserts a JSON Pointer or JSONPath to a node
- ⬜ Duration picker with explicit storage units or ISO 8601 output

## 0.9.0 — Release candidate preparation

- ⬜ Resolve trial findings, record consumer fixtures and repeat G9.

## 1.0.0 — Stable API commitment

- ⬜ Pass all gates and verify unchanged 0.9 consumer fixtures against the candidate.
