# Roadmap

Planned work for `flutter_json_tree`, smallest and most self-contained first.
The long-term goal is a full JSON editor in the spirit of tools like JSON
Editor Online, built on top of the read-only viewer without slowing it down.

The package is pre-1.0, so breaking changes land in minor versions. The public
API is frozen at 1.0.0.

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

## Later

- ⬜ Color picker for hex color values (interactive swatch popover/dialog for
  editing `#RGB` / `#RRGGBB` / `#RRGGBBAA` strings, plus `valueEditorBuilder`
  integration)
- ⬜ Sort and transform (filter/map via JSONPath)
- ⬜ Extract a subtree as the new document
- ⬜ JSON Schema validation with inline errors
- ⬜ Text (code) mode alongside tree mode
- ⬜ Diff view between two documents
- ⬜ Table mode for arrays of objects
