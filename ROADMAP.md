# Roadmap

Planned work for `flutter_json_tree` starts with small, self-contained changes
and builds toward larger editor features. The goal is an embeddable JSON editor
and studio that keeps read-only viewing fast.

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

## 0.7.0 — Multi-mode views: standalone panes and a switchable editor (shipped)

- ✅ Standalone `JsonTree`, `JsonCode`, and `JsonTable` with a shared
  `JsonEditor` host over one document and one undo history
- ✅ Controllers split by responsibility: `JsonDocumentController` (document,
  edits, history), per-mode sessions (`JsonTreeSession`, `JsonCodeSession`,
  `JsonTableSession`), and `JsonEditorController` with guarded mode switching
- ✅ Typed per-pane options (`JsonTreeOptions`, `JsonCodeOptions`,
  `JsonTableOptions`), configurable Code indentation, and draft-conflict
  recovery for stale code drafts
- ✅ Responsive toolbar More menu for commands that do not fit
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

- ✅ Clean break from 0.4.0 with a published [migration guide](MIGRATION.md)

## 0.7.1 — Code indentation fixes (shipped)

- ✅ Align Code indentation guides with rendered whitespace, including on WebAssembly.
- ✅ Reformat read-only Code when the indent setting changes, preserving collapsed folds.

## 0.7.2 — Nothing gets lost (part of 0.10.0)

Fixes found in a review of the API and every view before 1.0. This and the next
two sections were never released separately; they ship together with 0.10.0.

- ✅ Keep numbers exactly as written, in every view and on the web
- ✅ Warn when a source repeats an object key
- ✅ Keep edits when a parent rebuilds with the same data
- ✅ Copy exact text from Code and Tree, and select across large documents
- ✅ Keep folded and selected rows when a whole value is replaced
- ✅ Announce every control and row once, with its name

## 0.8.0 — Consistent names, empty documents, and editing polish (part of 0.10.0)

1. ✅ Give one name to one idea: selection, row actions, search counters, and
   the mode toggle are named differently per view today. Old names stay as
   deprecated aliases until 1.0.
2. ✅ Start from an empty document in every view: create an object, array, or
   value, paste JSON, or type it in Code.
3. ✅ Add `Ctrl`/`Cmd`+`A` to select displayed Table rows when focus is on the
   grid, with the other shortcuts of Tree, arrow keys between cells, and typing
   to replace. Keep the text-selection shortcut in search fields and cell
   editors.
4. ✅ Make long schema enum lists searchable in the value picker, and offer them
   in Table cells.
5. ✅ Showcase: Table column width, Code folding and line numbers, and a real
   monospace font on the web. Code can hide either and fold everything at once.
6. ✅ Trial custom chrome and independent panes over one document in a sample
   two-panel editor (`example/lib/two_panel_page.dart`). What it showed was
   missing is part of 0.8.0: one session type for every view, a way to finish
   open edits before saving or copying, `Ctrl`/`Cmd`+`S`, and keyboard focus
   that follows a click. The compare view of 0.9.0 gets its place in this
   sample.

## 0.9.0 — Repair, compare, and transform (part of 0.10.0)

1. ✅ Repair almost-valid JSON: comments, trailing commas, single quotes,
   unquoted keys, Python literals, cut-off text.
2. ✅ Build a pure-Dart structural diff for additions, removals, and changes,
   with documented array matching, then a view for two documents with next and
   previous change.
3. ✅ Extend JSONPath with filters, slices, and unions.
4. ✅ Transform with a preview: filter, sort by a nested field, and pick
   fields, applied as one undoable edit.
5. ✅ Optional live editing in Code, without an Apply step.

## 0.10.0 — Data workflows and large objects

1. ✅ Import and export CSV.
2. ✅ Drag rows to reorder them in Tree and Table, and drag to resize Table
   columns.
3. ✅ Preview what a find-and-replace will change before applying it.
4. ✅ Add a duration picker with explicit storage units or ISO 8601 output.
5. ✅ Add a reference picker that inserts a JSON Pointer or JSONPath to a node.
6. ✅ Add optional pages for very large objects in Tree. Search and path
   reveal open the page containing the match, and edits and selections keep
   using stable node ids across pages.
7. ✅ Help with typing in Code: pairs of brackets and quotes, indentation on
   every keyboard, the matching bracket, messages that say what is wrong, and
   suggestions from the schema and the document.
8. ✅ Fit fingers, large text, and low screens in every view.
9. ✅ Measure documents of 1, 10, and 100 MB, and say in the README what to
   expect.

## 0.11.0 — Pages with previous and next

- ⬜ Show one page of a large array or object at a time in Tree and Table, with
  previous, next, and a page number to go to. Search and path reveal go to the
  page of the match.

## 1.0.0 — Stable API commitment

- ⬜ Remove the names deprecated in 0.10.0.
- ⬜ Verify that the sample two-panel editor and 0.10 consumer code work
  unchanged before committing to the stable API.

## Later — Optional multiline wrapping

Wrapping is off by default in every pane. Keep the existing fixed-height
scrolling path for the default layout. Prototype variable-height virtualization
with bounded measurement around the viewport, and account for height changes
when available width or text scale changes. Benchmark large documents on desktop
and WebAssembly with wrapping both off and on. Check scroll frame times, memory
use, and scroll-position stability during resizing, editing, and search reveal.

1. ⬜ Prototype opt-in wrapping for long Tree values. Evaluate a visible line
   limit with the existing full-value dialog for longer text. Keep sticky
   parents and path reveal aligned with the measured row heights.
2. ⬜ Evaluate opt-in Table cell wrapping after the Tree prototype. Keep cells
   aligned to a shared row height as columns scroll in and out of view.
3. ⬜ Evaluate Code soft wrap separately, starting with the read-only viewer.
   Preserve logical line numbers, fold boundaries, and search offsets across
   visual wraps. Consider edit-mode wrapping once caret reveal and the bounded
   editing window work reliably with variable heights.
