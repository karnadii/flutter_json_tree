# Plan for standalone JSON widgets and consistent controls

**Status** — Proposed breaking release. Backward compatibility is out of scope. Remove superseded APIs when their replacements land. Migrate the package, example, benchmarks and tests together. The names and defaults below are proposals with no assigned release number.

## 1. What changes for an app developer

Use one widget for a fixed presentation. Use `JsonEditor` to switch presentations without reloading the document. Editing is an independent choice in every case. Selecting editable Code opens and focuses the draft in one action. A standalone widget can mount without taking focus.

| Entry point | What it owns | What it accepts |
| --- | --- | --- |
| `JsonTree` | Hierarchy, expansion, node selection and node editing | Shared settings and `JsonTreeOptions` |
| `JsonCode` | JSON text, folds, draft editing and text search | Shared settings and `JsonCodeOptions` |
| `JsonTable` | Array target, columns, row selection and cell editing | Shared settings and `JsonTableOptions` |
| `JsonEditor` | Mode switching and restoration of each mode's state | Shared settings, the editor controller or an initial mode, and three typed option groups |

All four support owned data and controlled use. With owned data, the widget creates and disposes its controllers. With external state, a standalone widget accepts a document controller and an optional matching session. The switching host accepts an editor controller. These are proposed signatures for the first release.

```dart
JsonCode(
  data: data,
  readOnly: false,
  options: const JsonCodeOptions(indentSpaces: 4),
)
```

Create controllers once outside build. The caller owns both in this example.

```dart
final document = JsonDocumentController()..load(data);
final editor = JsonEditorController(
  document: document,
  initialMode: JsonEditorMode.tree,
);
```

Use the standalone or switchable form as needed.

```dart
JsonCode.controlled(
  document: document,
  readOnly: false,
  options: const JsonCodeOptions(indentSpaces: 4),
)
```

```dart
JsonEditor.controlled(
  controller: editor,
  readOnly: false,
  treeOptions: const JsonTreeOptions(enableSelection: true),
  codeOptions: const JsonCodeOptions(indentSpaces: 4),
  tableOptions: const JsonTableOptions(flattenNested: true),
)
```

- Only `JsonEditor` switches modes. Give `JsonEditor(data: …)` an `initialMode` defaulting to Tree. For controlled use, observe the controller's read-only mode listenable and call `editor.requestMode(JsonEditorMode.code)`. A detachable `JsonModeToggle` uses the same method. There is no writable mode property.
- Default all four entry points to `readOnly: true`. Switching widgets must never grant write access. Read-only users retain navigation, copy, folding, view sorting and any supported search or selection actions.
- An editor controller owns its lazy sessions and borrows its document controller. Dispose the editor before its document. Each standalone widget creates its own session unless supplied one. Share a document across panes, with a distinct session for each pane. Test independent focus, search and scroll state before advertising side-by-side use.

### Breaking API decisions

| Current surface | Proposed replacement |
| --- | --- |
| `JsonTree(viewMode: …)` | Use the corresponding standalone widget for a fixed mode or `JsonEditor(initialMode: …)` for switching. Remove `viewMode` from both Tree constructors. |
| `JsonTreeCodeView` and `JsonTreeTableView` | Use `JsonCode` and `JsonTable`. Migrate controller-based calls to `.controlled` and explicitly pass `readOnly: false` where editing is intended. |
| `JsonTreeController` with document and Tree commands together | Move data and history to `JsonDocumentController`, transitions to `JsonEditorController`, and expand, reveal and select to `JsonTreeSession`. |
| `JsonTreeViewMode` and `JsonTreeModeToggle` | Use `JsonEditorMode` and `JsonModeToggle`. |
| Flat widget-specific arguments and style fields that control behavior | Move each setting to exactly one typed options group. Share that type between standalone and hosted use. |
| Shared `JsonTreeStyle`, `JsonTreeTheme`, `JsonTreeStrings` and related shared types | Use `JsonEditorStyle`, `JsonEditorTheme`, `JsonEditorStrings` and the same prefix for shared metrics, icons, palette and localization delegate. Keep `JsonTree` names for genuinely hierarchical concepts. |
| Tree-bound shared bars and unused `JsonTreeStrings.editText` | Replace shared bars with mode-independent controls and remove the obsolete label. Keep genuinely Tree-specific controls with Tree. |

Publish a short migration table and updated examples. Remove old exports, forwarding constructors, type aliases and duplicate option paths. Retain useful behavior such as direct Code editing, four-space formatting and validated commits.

## 2. Findings from the current implementation

| Source | Current behavior | Consequence for the split |
| --- | --- | --- |
| [JsonTree](../lib/src/widgets/json_tree.dart) | Owns loading, scroll/focus state and Tree listeners, then branches to Code or Table during build. The branch precedes the Tree bars. | Move document ownership above the mode boundary. Mount Tree-specific machinery only in Tree. |
| [Code](../lib/src/widgets/json_tree_code_view.dart) and [Table](../lib/src/widgets/json_tree_table_view.dart) | Already exported, require a controller and default to editable. Code uses a private toolbar. Table swaps its target/path area for cell controls. | Reuse the renderers internally. Give both widgets the same ownership choices and opt-in editing as Tree. |
| [Edit bar](../lib/src/widgets/json_tree_edit_bar.dart), [Code](../lib/src/widgets/json_tree_code_view.dart), [Table](../lib/src/widgets/json_tree_table_view.dart) | Tree clamps its edit bar to 32–36 logical pixels. Code switches labels at scaled widths of 500 or 300. Table reserves at least 48 for its edit bar and switches at a scaled 520. | One sizing policy, one action order, one compact layout. Keep content row heights independent. |
| [Showcase](../example/lib/showcase_page.dart) and [settings](../example/lib/controls_panel.dart) | The app supplies Undo/Redo for Code and Table, exposes Find only in Tree, and offers Tree-specific settings across modes. | Put shared actions in the package. Show only settings that affect the active widget. |
| [Search bar](../lib/src/widgets/json_tree_search_bar.dart) and [selection bar](../lib/src/widgets/json_tree_selection_bar.dart) | Both depend on the controller's Tree state. Tree selection absorbs descendants of selected ancestors. | Extract reusable controls with mode-specific callbacks and counts. Keep hierarchical selection out of Table. |

## 3. Where options belong

The following tables describe the full target. Section 8 identifies the features in the first release. Use immutable options. Keep the common, frequently used inputs directly on each widget. Group the remaining settings by the behavior they control. A standalone widget takes only its own `options`. In `JsonEditor`, changing one option group must leave the other two intact.

| Owner | Settings and boundaries |
| --- | --- |
| Data constructor only | `data`, depth/node limits, isolate parsing, nested JSON-string parsing and size cap, schema, validator and `onChanged`. Controlled widgets take these from the caller's controller. |
| All widgets | `readOnly`, `style`, `strings`, `onEditRejected`, loading/error/empty builders, scrollbars and thumb visibility, toolbar visibility/builder, responsive breakpoint, search visibility/builder, shortcut policy, copy feedback. |
| Tree and Table | Value rendering, primitive typing, row action visibility, copy value/path callbacks, path formats, structured `copyIndent`, selection bar placement and bulk-action styling. Keep independent selection settings in each options object. |
| Tree only | Initial expansion depth and chunking on owned loads, bracket/index/key/root formatting, indent width, branch layout, node tap/link handlers, row and context menu builders, expand/select on tap, text selection, sticky parents, overflow/maximum width, Tree scroll controllers and physics, node editor presentation and builder, full-value dialog, search markers, breadcrumb footer and diagnostics navigation. |
| Code only | `indentSpaces`, `showIndentGuides`, auto-indent, Tab behavior, line numbers, folding, syntax highlighting, Format/Minify, draft lifecycle and error location. No node or row selection settings. |
| Table only | typed `targetPath` or array picker, `columnWidth` (160 by default), `maxColumns` (24), `flattenNested` (true), grid sort, column search scope, row filtering, `enableRowSelection`, row index and expanded cell editor. |
| Editor only | Initial mode for owned use, switcher placement/visibility and mode sessions. The editor controller owns the active mode. |

**Permissions.** Resolve `readOnly` and `canEdit` through one shared permission check on all four entry points. Tree and Table check each target and action. Code replaces the document as a whole, so supplying per-node restrictions forces read-only Code, including Replace and keyboard actions. The validator lives on the document controller so every commit, including a direct programmatic edit, follows the same validation rules. View permissions govern UI actions. They cannot protect a document from code with direct access to its controller.

**Style.** Reuse the palette, typography, icons, token styles, metrics and strings. Resolve geometry from the active pane. Move `JsonTreeFormat` into `JsonTreeOptions` so it controls Tree labels and Tree search only. Hiding brackets, omitting quotes or adding a root label must never change Code text or Table column identity. Keep appearance in the theme and behavior in options. Remove a field from its original location when moving it.

### Indentation and guides

| Setting | Tree | Code | Table |
| --- | --- | --- | --- |
| Indent per level | `JsonTreeOptions.indentWidth` in logical pixels, defaulting to the size preset. Medium is 16, adaptive narrow is 12. | `indentSpaces` in literal spaces. Default **4**, with 2 and 4 as quick choices. | None. Use column widths and cell padding. |
| Visual guides | Existing vertical scope or folder branches | Optional vertical scope lines in viewer and editor | None. Grid borders are separate. |
| Copy | Structured copy uses `copyIndent` | Copy JSON returns the exact draft or the formatted read-only source | Structured row/selection copy uses `copyIndent` |
| Keyboard | Arrows expand, collapse and navigate | Enter can auto-indent. Indent/outdent commands operate on text. | Tab and Shift+Tab validate and advance between cells. |

Today [Tree rows](../lib/src/widgets/json_tree_row.dart) paint guides. [Guide layout](../lib/src/theme/json_tree_guide_style.dart) named `code` describes the shape of those Tree guides. Code currently has four-space pretty printing, line numbers and folds, with no guide painter or custom indentation keys.

1. Replace the private Code indent constant with one positive space count. Use it for read-only encoding, opening/reverting a draft, pristine comparison, Format and typing commands. Minify stays compact. Changing the count refreshes generated text but leaves a user-edited draft untouched until Format or Revert.
2. Share guide visibility, color, thickness and solid/dashed/dotted appearance. Keep Tree's branch layout local. Start Code guides as opt-in to preserve the current appearance. Align them with actual leading whitespace using measured glyph positions, gutter width and scroll offsets. Reuse [the tolerant line index](../lib/src/widgets/json_tree_code_editor.dart) for folds and incomplete JSON. Paint visible lines only.
3. Add Indent and Outdent commands, including multiline selections. Enter preserves indentation and adds a level after an opening collection outside strings. Preserve selection direction and composing text. Keep Tab focus traversal by default, with opt-in Tab/Shift+Tab indentation and a documented way to leave the editor by keyboard.
4. Distinguish **Tree indent width**, **Code indent spaces**, **Indent guides** and **Pretty-print copied JSON** in the showcase. Changing one must never silently change the others.

## 4. One toolbar and button system

Build a reusable toolbar from [the existing chrome metrics](../lib/src/theme/chrome_metrics.dart), with shared action buttons, toggles, overflow menu, status area, search panel and selection bar. Provide the same builders and default controls in standalone and hosted use. Bind detachable bars to the active mode's actions and state.

Define each action once with its label, icon, shortcut, availability, disabled reason and invocation. Buttons, overflow menus, custom builders, semantics and keyboard shortcuts read the same action state. Recheck permissions and the target when invoking an action.

The following **target** layouts include later features. In the first release only Tree exposes Find. Omit unsupported commands until the feature works. The wide layouts show the optional switcher above the toolbar. Find and Replace open on demand. The selection bar appears only for selected nodes or rows.

```text
           [ Tree | Code | Table ]                         optional

Tree       Undo  Redo  |  Find  Copy  |  Expand all  Collapse all      Status   More
Code       Undo  Redo  |  Find  Copy  |  Format  Minify                Revert   Apply
Table      Undo  Redo  |  Find  Copy  |  Array path ▾  Row count       Status   More
Cell       Undo  Redo  |              |  Cell path · Type  Expand      Cancel   Apply

Find       Query   Aa  ab  .*   Scope   Filter     2 of 8   Previous   Next    Close
Replace    Replacement                            Replace   Replace all
Content    Active tree, text or grid
Selection  3 selected     Select all   Copy   Duplicate   Remove       Clear
```

- **Stable order.** History, Find and Copy occupy the same leading positions. Mode actions follow. Pin the secondary action then Apply to the trailing edge. Code uses Revert because the editor stays open. Tree and Table use Cancel because the edit ends. The Cell row replaces the Table toolbar while editing. Preserve existing inline Enter/Escape behavior.
- **Button roles.** Apply is the sole filled primary action. Revert, Cancel and ordinary commands use the same secondary treatment. Use the same check, close, copy, search, undo and redo icons in every mode. Give toggles selected semantics, destructive commands a distinct label and color, and disabled actions a stable location. Reserve enough space for copy feedback without shifting buttons.
- **Copy target.** Tree copies selected nodes or the focused value. Code copies the whole draft or generated source. Table copies selected rows or the active row. Label the actual target in the tooltip and accessibility name. Disable contextual Copy with no target. Native text selection owns the usual Copy shortcut inside fields.
- **Responsive behavior.** Measure the pane, localized labels and text scale. Start with labeled actions, switch to icons with localized tooltips, then move lower-priority actions into More. Keep Apply and its secondary action reachable together. In very short panes allow the expanded cell editor to use the remaining height above the keyboard. Use directional padding, visible focus rings, touch targets independent of icon size, and one shared surface/divider treatment.
- **Read-only.** Hide history and all editing commands, including Replace. Retain Find, Copy and applicable navigation. Hide unsupported controls entirely, such as Filter in Code. Disable temporarily unavailable commands such as Undo with empty history.
- **Customization.** Offer `(context, details, defaultWidget)` slots. Expose immutable action availability, callbacks, labels and status so custom bars follow identical permission rules. An app can relocate the switcher or a whole bar. Suppressing a bar must leave an accessible route to commit or discard an active draft.
- **Feedback.** Distinguish document dirty state from an unapplied draft. Announce copy success/failure, match counts, validation errors and stale drafts through localized live regions. Source all labels and semantic actions from `JsonEditorStrings`. Keep Save/mark-clean in the host app.

### Keyboard and history

Use the active session to resolve the content history target. Moving focus to the toolbar must preserve that target. Keep controls keyboard accessible, with visible focus rings. The active text field owns typing, selection and clipboard.

| Input | Behavior |
| --- | --- |
| Ctrl/Cmd+F | Open or focus Find in the active pane. |
| Ctrl+H or Cmd+Option+F on macOS | Open Replace where editing is permitted. |
| F3 / Shift+F3, Enter / Shift+Enter in Find | Next / previous result, revealing its node, text range or cell. |
| Escape | Close the innermost menu or search panel first and restore focus. Cancel an active cell or inline edit when that editor has focus. Never discard the entire Code draft on an accidental Escape. |
| Ctrl/Cmd+A | Select text in a field, otherwise applicable nodes or filtered rows when selection is enabled. |
| Undo / Redo | Use the history rules below for both toolbar and keyboard. Never fall through from exhausted text history to a document mutation in the same command. |

- While a Tree inline editor or Table cell is open, route Undo and Redo to that editor. Disable document history actions during a provisional insert. Find and Replace inputs keep their own native history for keyboard commands.
- In Code, route to draft history while text differs from its baseline or local redo is available. This includes formatting-only changes. Otherwise use document history. Label the current action, for example **Undo typing** or **Undo document change**.
- Apply, Revert, Cancel and controller replacement reset the relevant local history. Undoing a document change keeps the active mode. Reveal the affected target if available or announce the result. Test pointer, keyboard and screen-reader activation after focus moves to the toolbar.

## 5. Search, replacement and selection

Use the same Find panel, match colors, counter, previous/next actions, case sensitivity, whole-word matching, regex validation and capture substitutions. Reuse the existing pattern-length limit and Unicode rules. Give each mode its own query, replacement, scope, result list and active match. A Code or Table search must never expand, filter or select Tree nodes.

| Behavior | Tree | Code | Table |
| --- | --- | --- | --- |
| Search unit | Existing searchable node text | Source text ranges, including invalid drafts and folded text | Existing primitive cell values in the chosen array |
| Scope | Preserve existing Tree search and key/value/all replacement scopes | Entire source | Displayed columns or one chosen column, across all rows |
| Filter | Keep matching nodes and ancestors | Omit | Keep matching rows |
| Replace | Existing typed edits and key-collision checks | Change draft text only | Typed cell edits in the chosen scope |
| Selection | Hierarchical node selection, optional text selection | Native editor text selection only | Opt-in whole rows, independent of the active cell |
| Ordering | Tree order | Source order | Current displayed row order, then column order |

**Code.** Search the original source, never the fold placeholders. Store offsets in UTF-16 units. Reveal the active result by opening only enclosing folds and scrolling both axes. Match across lines and token boundaries. Compute Replace All from a single snapshot, handle zero-width matches safely, preserve the caret and make the operation one local undo step. Invalid JSON stays editable. Apply validates and commits one document edit. Keep the read-only viewer virtualized with Find and Copy.

**Table.** Match underlying primitive values, including off-screen rows. Exclude headers, missing cells, collection summaries and columns hidden by `maxColumns`. Show the scope and hidden-column count. Resolve columns by path segments, including keys containing dots/brackets. Sort and filter affect display order only. On Replace All, preview affected cells, check permission and value typing per cell, then use one atomic `applyEdits` batch. Reject a stale, invalid or denied batch without partial changes. Report the offending cell and preserve the query. Recompute matches after edits and undo.

**Table selection.** Start disabled. When enabled, provide row checkboxes, a tri-state header, Shift ranges in displayed order, keyboard toggling and Select all filtered rows. Preserve the row-number menu and cell tap-to-edit. Track target and row IDs, never visual indices. Keep selection through sorting. Intersect it with remaining rows on filter changes and clear it when switching arrays. State the affected count before a bulk operation. Copy full selected objects as a JSON array in display order, even for one row. Clearly distinguish full-row copy from visible-column search. Check every target before Duplicate or Remove and use one atomic undo step. Keep mutation buttons out of read-only mode. Defer rectangular cell selection and CSV export to separate proposals.

## 6. Ownership and mode transitions

### Responsibilities and lifetime

| Owner | Responsibilities |
| --- | --- |
| Internal document host | Owned controller creation, synchronous first frame, isolate parsing, rejection of late loads, loading/error/empty states and disposal. Never load or dispose caller-supplied controllers or sessions. |
| `JsonDocumentController` | Immutable document snapshots, load identity, content revisions, validated edits and batches, schema diagnostics, undo/redo, dirty state, `markClean` and `onChanged`. No formatting, focus, expansion or search dependencies. |
| `JsonEditorController` | Current mode, guarded transitions and lazy sessions for the same document. No second copy of history or document data. |
| `JsonTreeSession` | Expansion, chunking, visible rows, node selection, Tree search, reveal, focused node, inline target and provisional inserts. |
| `JsonCodeSession` | Source revision, text baseline, draft, caret/selection, folds, local history, errors and text search. Store drafts here instead of route storage. |
| `JsonTableSession` | Target array, sort, column identity, active cell and draft, row selection, search and filter. |
| Mounted view | Focus nodes, scrolling and painting. Restore logical anchors from the session. Detach listeners, stop pending searches and release resources when unmounted. |

Mount only the active renderer. A standalone Code or Table widget must never initialize Tree expansion, visible rows or the Tree matcher. Keep unmodifiable public collections, granular listenables and iterative traversal. Avoid synchronous notifications during initialization or build. Keep Flutter imports out of the pure-Dart barrel.

### One transition path

1. The built-in switcher, custom controls, shortcuts and app code all call `requestMode(next)`. Return success or failure. Publish the new mode only after a successful transition. Requests for the current mode are harmless.
2. Guard the transition before blur can commit. [Tree's blur handler](../lib/src/widgets/json_tree.dart) currently discards invalid input after a frame. Suppress a competing blur and validate exactly once. Cover ordinary focus loss and window deactivation separately.
3. Commit a valid dirty inline edit or cell. Leave an untouched provisional insert without adding history. If validation fails, keep the current mode, field text, focus and localized error. Programmatic requests follow the same rule. Never silently discard an invalid edit.
4. Leaving Code never applies or discards text. Show a localized pending-draft indicator on the Code segment. Restore the existing caret and folds on return. Selecting editable Code focuses the field immediately, including on touch, to preserve single activation. Standalone Code accepts `autofocus` defaulting to false so embedding it does not steal focus.
5. Distinguish history metadata from content changes. [Table](../lib/src/widgets/json_tree_table_view.dart) currently resets its cell editor on every document notification, including [markClean and clearHistory](../lib/src/controller/json_tree_controller.dart). Neither operation should discard a cell draft. A changed or removed target blocks a stale commit.

### Restoring state after edits

[Code Apply](../lib/src/widgets/json_tree_code_view.dart) replaces the root value. [Fragment construction](../lib/src/core/json_document_editor.dart) keeps the root ID and creates fresh descendant IDs. A one-character edit can therefore invalidate every selected row and the active Table target.

- For incremental edits, follow surviving node IDs. For a root replacement, restore navigation from typed key/index segments with [nodeAtPath](../lib/src/core/json_document.dart). Keep strings such as `"a.b"` and `"0"` distinct from nested keys and integer indices. Revalidate node kind and table shape. Clear missing anchors and show an unavailable state for a missing explicit target.
- A path identifies a location. Array reordering can put a different record there. Never restore a pending mutation, row selection or node selection from an index alone. Clear uncertain selections, discard stale match lists, and recompute search before enabling bulk actions. Test Code Apply, undo and redo with changed, removed and reordered rows.
- A fresh load creates a new document identity even if IDs or paths repeat. Reset sessions on load or controller replacement. Clear restricted drafts immediately when editing permissions are revoked. Structural diffing can be considered later.

### Code draft conflicts

Distinguish a local text change from a change to JSON values. Enable Revert for any text change, including formatting. Enable ordinary Apply only for a current draft with a semantic edit or text awaiting validation. Applying invalid text reveals its error and leaves the document unchanged.

| Situation | Behavior |
| --- | --- |
| Current document changes with no semantic draft changes | Follow the latest document, including after switching back. Reset the draft baseline. |
| Another mode edits the same document while Code has diverged | Keep the draft and flag the conflict. Disable ordinary Apply. Allow Copy, local typing, Format, Minify and Revert. Invalid text gets a parse error without losing the draft. |
| User chooses **Replace document with draft** | Offer only for valid stale text in the same load. Explain that intervening edits will be replaced and require explicit confirmation. Recheck revision, permissions and validation at commit. If the revision changed again, refresh the warning. Record one undoable edit so Undo recovers the intervening work. Hide overwrite when history is disabled. |
| User chooses **Revert** | Regenerate text from the current document, clear the conflict and keep the editor open. |
| New load, controller swap or revoked editing permission | Never offer overwrite across these boundaries. Clear the prior session and its local history. |

## 7. Showcase controls

Show only implemented settings. Keep dataset loading and appearance at the top of the settings panel. Render the active widget's section below it. Switching modes changes the visible controls without resetting stored preferences or reloading the sample.

| Section | Controls |
| --- | --- |
| Document and appearance | Dataset, custom JSON, isolate parsing, nested strings, schema, editable, theme, density, font size, RTL, scrollbars and shared toolbar settings |
| Tree | Indent width, guide appearance and layout, brackets, indices, quoted keys, root label, bold keys, chunking, sticky parents, overflow, node selection and tap behavior, text selection, search markers, breadcrumb footer and editor presentation |
| Code | Indent spaces, vertical guides and appearance, auto-indent, Tab behavior, line numbers, folds, syntax colors and bold keys |
| Table | Flattening, column width and cap, row selection and selection placement |
| Tree and Table | Value display, type inference, row actions, copy indentation and path formats. Show selection placement only when selection is enabled. |

Use the package toolbar for Find, history and mode actions. Keep dataset selection, custom JSON loading and theme switching in the app. Put the array picker in the Table toolbar and column scope and filtering in its Find panel. When no compatible array exists, explain the required data shape and keep the mode switcher available. Offer a sample with nested objects, repeated values and missing cells for testing all three modes.

## 8. Implementation order and acceptance tests

### First breaking release

Ship one coherent API with the controls that work today. Include configurable four-space Code formatting and the draft safeguards. Keep Find and structured selection in Tree for this release. Do not expose placeholder options for later features.

| Phase | Work | Exit criteria |
| --- | --- | --- |
| 1. Pin behavior | Extend [mode tests](../test/json_tree_modes_test.dart), lifecycle and example tests. Record the current large-document benchmark. | Cover first-frame load, direct Code focus, four spaces, stale drafts, permissions, table editing and custom builders. Identify intentional behavior changes separately. |
| 2a. Separate ownership | Extract the document host, document controller, editor controller and lazy sessions. Reuse the three renderers. | Switching parses once and retains one history. Test isolated sessions, invalid edits, blur races, mark-clean during cell editing, stale drafts and path restoration after Code Apply. |
| 2b. Switch the public API | Replace exports, constructors and shared names. Move options, including `indentSpaces`. Migrate package code, tests, benchmarks, README and showcase calls together. | All four widgets render with either constructor. Editing is opt-in. Caller-owned resources survive unmount. Cover 2/4-space formatting and independent Tree and copy settings. |
| 3. Unify controls and ship | Introduce shared commands and toolbar, guarded switching, accessible focus, Revert/Apply, conflict recovery and scoped Undo. Split [showcase controls](../example/lib/controls_panel.dart) by mode. Publish the migration table and update docs. | Compare standalone and hosted actions. Test keyboard and pointer history, failed transitions, invalid stale drafts, confirmed overwrite, disabled history, permission revocation and a new load during confirmation. |

### Additive follow-ups

Keep the remaining functionality in scope, with separate acceptance tests. Add the corresponding public options, showcase controls and documentation alongside each feature.

| Phase | Work | Exit criteria |
| --- | --- | --- |
| 4. Code guides and indentation commands | Add guide painting, Enter indentation and optional Tab commands. | Test incomplete drafts, multiline selections, custom fonts, zoom, folding and horizontal scrolling. Tree spacing has zero effect on Code output. |
| 5. Code search | Add source-range search and local draft replacement. | Test Unicode, regex captures, empty matches, multiline results, folds, read-only, stale drafts, local undo and one-step Apply. Tree search state stays intact. |
| 6. Table search | Implement column scope, row filtering, cell reveal and validated batch replace. | Exercise sorted, nested, missing, off-screen, typed, protected and capped columns. A failed batch edits nothing. A successful batch fires one change and undoes once. |
| 7. Table selection | Add checkboxes, ranges, the shared selection bar, JSON copy, duplicate and remove. | Verify identity after sorting, filtering, switching arrays, undo and reload. No hidden row is mutated. The last cell stays reachable. |

### Breaking release checks

- Verify the public barrel from a consumer test. Exercise all four entry points, each options type, the custom switcher and detached bars. Check for references to removed symbols outside historical documentation and migration examples.
- Document the new read-only defaults and changed edit semantics in the breaking changes section. Keep configuration models immutable and public members documented. Update contributor guidance to describe the new controller and session boundaries.
- Test all modes in light/dark themes, compact and touch presets, narrow RTL and wide LTR panes, large text, long translations, keyboard-only navigation, screen-reader labels and mobile keyboards. Verify no overflow or focus traps. Keep JSON source left-to-right inside a directional toolbar.
- Compare mount, scroll, query and replace costs on the same datasets before and after changes. Include deep trees, a long minified string, many folds and sorted grids. Check that search or selection updates do not reparse the document or rebuild inactive modes.
- Run the package and example verification commands in the repository's contributor guide, including analysis, tests, benchmarks, zero-warning API docs, publish dry-run and the release Wasm build. Also run the [large-document benchmarks](../benchmark/large_json_benchmark_test.dart) for Code and Table.
