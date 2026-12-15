# flutter_json_tree

[![pub package](https://img.shields.io/pub/v/flutter_json_tree.svg?include_prereleases)](https://pub.dev/packages/flutter_json_tree)
[![CI](https://github.com/karnadii/flutter_json_tree/actions/workflows/ci.yml/badge.svg)](https://github.com/karnadii/flutter_json_tree/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

[Live Web Demo](https://karnadii.github.io/flutter_json_tree/)

A Flutter package with standalone JSON widgets — `JsonTree` (hierarchy), `JsonCode` (JSON text), and `JsonTable` (array grid) — plus a switchable `JsonEditor` host. Virtualized scrolling, literal and regular-expression search in every pane, JSONPath queries, multi-row selection, keyboard navigation, localization, RTL layout support, and composable theming.

## API stability

Before 1.0, minor releases may introduce breaking changes without a deprecation period. Patch releases stay compatible. Check the [changelog](CHANGELOG.md) and migration guide before upgrading to a new minor version. Starting with 1.0, breaking changes require a new major version.

## Screenshots

The tree view itself, in light and dark themes:

|                                                      |                                                    |
| ---------------------------------------------------- | -------------------------------------------------- |
| ![JSON tree, light](screenshots/json_tree_light.png) | ![JSON tree, dark](screenshots/json_tree_dark.png) |

## Features

- **Virtualized scrolling:** Fixed-extent `ListView.builder` with incremental subtree splicing on expand/collapse and optional background isolate parsing (`parseInIsolate` / `JsonDocumentController.loadAsync`).
- **Large documents:** Opt-in chunked range rows (`chunkSize`) page through huge collections slice by slice, and opt-in nested JSON parsing (`parseNestedJsonStrings`) expands JSON-encoded strings in place — size-capped, badged, and editable, with a raw fallback for invalid JSON.
- **Schema validation:** Opt-in JSON Schema (`schema`) validates the document in the pure-Dart core, marks problem rows with badges and tooltips, supports F8 problem navigation, and assists editing with enum suggestions and required-property hints.
- **Standalone widgets & switchable editor** — Use `JsonTree`, `JsonCode`, or `JsonTable` for a fixed presentation, or `JsonEditor` to switch between them over one document and one undo history. `JsonEditorController.requestMode` guards transitions (an invalid in-progress tree/table edit refuses the switch and keeps its draft); `JsonModeToggle` (value or `.controlled` form) is the detachable switcher. Editing is opt-in everywhere (`readOnly` defaults to `true`): Code opens directly in its editor when editable (a standalone `JsonCode` only takes focus with `autofocus: true`; `JsonEditor` focuses it for you), keeps syntax colors and folds while typing, applies the whole draft as one undoable edit, and offers a confirmed overwrite when the document moved under a diverged draft, and the mode toggle's Code segment shows a pending-draft indicator dot (tooltip and semantics from `JsonEditorStrings.codePendingDraft`) while the draft diverges — it clears on Apply or Revert. `Ctrl`/`Cmd`+`Enter` in the editor applies the draft, and hiding the toolbar (`showToolbar: false`) swaps in a compact Revert/Apply strip while the draft diverges, so the draft always has an accessible commit/discard route. Code pretty-printing uses four spaces by default, configurable via `JsonCodeOptions.indentSpaces`, with optional indent guides (`showIndentGuides`), Enter auto-indent, and opt-in Tab/Shift+Tab indent/outdent (`tabIndents`). Table lists arrays of objects by typed path, flattens nested fields, and supports sorting and inline editing (Tab/Shift+Tab commit and move, Escape cancels, expand button for multiline values, row-number actions to copy/insert/duplicate/remove) plus opt-in whole-row selection (`JsonTableOptions.enableRowSelection`), with shared copy settings (`JsonTableOptions.copyIndent`, `copyPathFormats`), selection-bar placement, and a `selectionBarBuilder` slot. The table toolbar Copy copies the selected rows (or the active row) as JSON in displayed order — labeled by its actual target — and is disabled when there is no target. When a per-node `canEdit` gate is supplied, Code in `JsonEditor` stays read-only. All panes share one toolbar system (history, copy feedback, status) with identical actions in standalone and hosted use.
- **Search and filter mode:** all three panes share the one `JsonFindBar` in the same slot under the toolbar — case-sensitive (`Aa`), whole-word (`ab`), regular-expression (`.*`) toggles inside the field, a scope dropdown after it (Tree replace scope All/Keys/Values, Table column scope), the `n of m` counter with previous/next navigation, and a filter-to-matches toggle outside the field (Tree and Table), plus labeled Replace / Replace all on the expanded replace row (icon-only when narrow). `JsonTreeSearchBar` is a thin Tree adapter over it bound to a `JsonTreeSession`; match navigation uses `F3` / `Shift+F3` and `Enter` / `Shift+Enter`, the tree adds scrollbar match markers, and `Ctrl`/`Cmd+F` controls visibility in every pane. Code search runs over the draft source (UTF-16 ranges, multiline and invalid drafts, fold-aware reveal; Replace edits the draft only), and Table search matches primitive cell values with column scope, optional row filtering, and atomic validated Replace All. Each pane keeps independent search state in its session. Errors and rejections in every pane surface in the same dismissible notice strip below the find bar (live-region announced), and copies give the same feedback everywhere: announcement plus a copied check on the invoking control for ~1.5 s.
- **JSONPath queries:** Evaluate nodes via `JsonDocumentController.queryJsonPath` / `queryFirstJsonPath` (or `JsonDocument.queryJsonPath` in core) and reveal them through the tree session (`revealJsonPath`, `revealNode`). For escape-free access, `nodeAtPath(['items', 50, 'id'])` / `revealPath` walk plain key/index segments.
- **Copy paths & depth actions:** `copyPathFormats` copies a node's location as JSONPath (default), a JavaScript accessor, or a jq filter, with one context-menu item per format. The context menu also expands all, collapses all, or collapses to the focused row's depth, and `*` expands the focused collection's subtree.
- **Full-value viewing:** Hovering a row whose value is truncated shows a themed tooltip with the complete value after a short delay. Primitive rows also offer a "Show full value" context-menu action that opens a selectable, scrollable dialog with Copy and Close, customizable through `fullValueBuilder`.
- **Sticky parent rows:** `showStickyParents` pins the chain of ancestor collection rows above the viewport while scrolling (VS Code-style sticky scroll), capped by `maxStickyParents`, with push-up at each collection's end, horizontal scrolling, and tap-to-reveal.
- **Multi-row selection:** Built-in `JsonTreeSelectionBar` (`Select all`, `Copy selected`, `Clear selection`), click to anchor, `Shift`+click / `Shift`+arrow for contiguous ranges, `Ctrl`/`Cmd`+click for disjoint toggles, and `Ctrl`/`Cmd`+`Shift`+click to add ranges. Parent selection represents subtrees canonically so copied output never duplicates descendants. Displays as row highlights (`JsonEditorSelectionIndicator.highlight`) or checkboxes inline at each row's indentation, like a nested Markdown task list (`JsonEditorSelectionIndicator.checkbox`). Tables offer opt-in whole-row selection (`JsonTableOptions.enableRowSelection`) with checkboxes, a tri-state header, Shift ranges, and a matching selection bar (JSON-array copy, atomic Duplicate/Remove).
- **Adaptive sizing and theming:** `JsonEditorStyle.adaptive`, `JsonEditorMetrics.adaptive`, and `JsonEditorSize` (`adaptive`, `xs`, `sm`, `md`, `lg`) adjust spacing, hit targets, font size, indentation, and surrounding chrome consistently across rows, search/selection bars, and the status bar. Customize colors (`JsonEditorPalette`), sizing (`JsonEditorMetrics`), indent guides (`JsonEditorGuideStyle` with `JsonEditorGuidePattern` and `JsonEditorGuideLayout`), icons (`JsonEditorIcons`), and inherited app defaults (`JsonEditorTheme`). Tree label formatting (`JsonTreeFormat`: brackets, indices, quoted keys, root label) lives in `JsonTreeOptions.format` and never affects Code text or Table columns.
- **Custom rendering and slots:** Override rows (`rowBuilder`), row overlay actions (`rowActionsBuilder`, `rowActionsVisibility`), context menus (`contextMenuBuilder`), search (`searchBarBuilder`, `noMatchesBuilder`), selection bars (`selectionBarBuilder`), status bars (`statusBarBuilder`), tap behavior (`selectOnRowTap`), toolbars (`toolbarBuilder`), and loading/error/empty states. Slot builders receive a details object and the default widget, so they can wrap, rebuild, or replace the built-in chrome. Tree settings live in `JsonTreeOptions`, Code settings in `JsonCodeOptions`, and Table settings in `JsonTableOptions` — one typed group per pane, shared between standalone and `JsonEditor` use.
- **Accessibility and localization:** Roving tabindex keyboard navigation, semantic labels and custom semantic actions, live-region announcements, RTL support, and `JsonEditorStrings` / `JsonEditorStringsDelegate`.
- **Opt-in editing:** With `readOnly: false`, edit inline or in a modal dialog/sheet: set values, rename keys, insert, duplicate, move, change type, cut/copy/paste, undo/redo, and Find & Replace — all undoable, validated, and announced. Hex color strings get a swatch-driven color picker in the modal editor. Collections can be sorted by key or value and any subtree extracted as the document from the context menu; `JsonDocumentController.transformJsonPath` / `filterJsonPath` map or prune by JSONPath as single undo steps. The validator lives on `JsonDocumentController`, so programmatic edits follow the same rules as UI edits.
- **Bounded parsing:** Iterative parser and encoder with `maxDepth` and `maxNodes` limits (`maxParseDepth` / `maxParseNodes` on the owned widget constructors), circular-reference markers, and non-finite number handling.

## Installation

```bash
flutter pub add flutter_json_tree
```

Or add `flutter_json_tree` to `pubspec.yaml`:

```yaml
dependencies:
  flutter_json_tree: ^0.7.0
```

### Requirements

- Dart `^3.14.0`
- Flutter `>=3.50.0`
- `package:material_ui` (`MaterialApp` or `MaterialLocalizations`, `Directionality`, and `Theme` ancestors from `package:material_ui/material_ui.dart`; `package:flutter/material.dart` is not required)

### Layout Note

`JsonTree` renders an internal vertically scrollable `ListView` and requires bounded height from its parent (such as `Expanded` inside a `Column`, or a fixed-height `SizedBox`).

## Quick Start

### Widget-owned controller

Pass `data` (`Map`, `List`, JSON `String`, or scalar) directly. Each standalone widget parses and disposes its own controllers. Tree-specific settings go in `JsonTreeOptions`:

```dart
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

class JsonViewer extends StatelessWidget {
  const JsonViewer({super.key, required this.data});

  final Object? data;

  @override
  Widget build(BuildContext context) {
    return JsonTree(
      data: data,
      showSearchBar: true,
      onJsonCopied: (json) => debugPrint('Copied JSON: $json'),
      onPathCopied: (path) => debugPrint('Copied path: $path'),
      options: JsonTreeOptions(
        copyIndent: '  ',
        onLinkTap: (url) => debugPrint('Open link: $url'),
      ),
    );
  }
}
```

### External controllers

`JsonDocumentController` owns the document, validation, and the single undo history. `JsonTreeSession` owns one tree pane's expansion, selection, and search. `JsonEditorController` owns mode switching and one lazy session per mode. Create controllers once outside `build`, and dispose the editor/sessions before the document controller:

```dart
class ControlledJsonViewer extends StatefulWidget {
  const ControlledJsonViewer({super.key, required this.data});

  final Object? data;

  @override
  State<ControlledJsonViewer> createState() => _ControlledJsonViewerState();
}

class _ControlledJsonViewerState extends State<ControlledJsonViewer> {
  final _document = JsonDocumentController();
  late final _editor = JsonEditorController(document: _document);

  @override
  void initState() {
    super.initState();
    _document.load(widget.data);
    _editor.treeSession.collapseToDepth(2);
  }

  @override
  void dispose() {
    _editor.dispose(); // also disposes the sessions it created
    _document.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Fixed tree pane:
    // return JsonTree.controlled(
    //   document: _document,
    //   session: _editor.treeSession,
    //   showSearchBar: true,
    //   options: const JsonTreeOptions(enableSelection: true),
    // );
    // Switchable host (the example app uses this form):
    return JsonEditor.controlled(
      controller: _editor,
      readOnly: false,
      showSearchBar: true,
    );
  }
}
```

Share one document across panes with a distinct session per pane (`JsonTreeSession` for trees, `JsonCodeSession` for code drafts, `JsonTableSession` for the table target/sort); standalone widgets create an internal session when none is supplied. A standalone `JsonCode`/`JsonTable` accepts `document:` plus an optional matching `session:` the same way.

## Adaptive & Responsive Behavior

When `style` is omitted, every pane checks `JsonEditorTheme.styleOf(context)` and falls back to `JsonEditorStyle.adaptive(context)`:

- **Colors:** Derived from `Theme.of(context).colorScheme` for both light and dark themes.
- **Platform targets:** Touch platforms (`android`, `ios`, `fuchsia`) use `6px` vertical padding, `36px` button targets, and `48px` menu rows; pointer platforms use `2px`, `24px`, and `40px`.
- **Narrow screens (`< 600px`):** `JsonEditorMetrics.adaptive` uses `13px` text and `12px` per tree indentation level (vs. `14px` and `16px` on wider layouts). Code indentation is separate literal spaces (`JsonCodeOptions.indentSpaces`, default 4).
- **Bars:** every pane stacks toolbar → find bar → notice strip → content → docked selection bar → footer/status in the same order. The shared find bar wraps its toggles and match controls onto a second row below `500px` (or when the measured wide row would not fit); toolbar labels never ellipsize — labeled buttons collapse to icon-only, then into a trailing **More** menu with Apply pinned; `JsonTreeSelectionBar` switches labeled actions to compact icon buttons below `380px`.
- **Horizontal scrolling:** Overlay row actions remain pinned to the trailing viewport edge, and `JsonTreeStatusBar` auto-scrolls breadcrumbs to keep the active segment visible.

## Styling & Theming

Compose `JsonEditorStyle` from `JsonEditorPalette`, `JsonEditorMetrics`, `JsonEditorGuideStyle`, and `JsonEditorIcons`. (Tree label formatting is not part of the shared style; pass `JsonTreeFormat` via `JsonTreeOptions.format` so it can never change Code text or Table columns.)

```dart
const style = JsonEditorStyle(
  palette: JsonEditorPalette(
    background: Color(0xFF1E1E2E),
    foreground: Color(0xFFCDD6F4),
    key: Color(0xFF89B4FA),
    string: Color(0xFFA6E3A1),
    number: Color(0xFFFAB387),
    boolean: Color(0xFFCBA6F7),
    nullValue: Color(0xFFF38BA8),
    bracket: Color(0xFF9399B2),
    focusRing: Color(0xFF89B4FA),
    selectionFill: Color(0x3389B4FA),
    selectionBorder: Color(0xAA89B4FA),
    actionBackground: Color(0xFF2B2B3C),
    link: Color(0xFF74C7EC),
  ),
  metrics: JsonEditorMetrics(
    fontSize: 14,
    fontFamily: 'JetBrains Mono',
    borderRadius: 10,
  ),
  guides: JsonEditorGuideStyle(
    visible: true,
    pattern: JsonEditorGuidePattern.solid,
    layout: JsonEditorGuideLayout.code,
    width: 1.2,
  ),
  icons: JsonEditorIcons(
    expanded: Icons.keyboard_arrow_down,
    collapsed: Icons.keyboard_arrow_right,
  ),
  selectionIndicator: JsonEditorSelectionIndicator.highlight,
);
```

Tree label formatting goes in `JsonTreeOptions`:

```dart
const options = JsonTreeOptions(
  format: JsonTreeFormat(
    showBrackets: true,
    showArrayIndices: true,
    quoteKeys: true,
    keyValueSeparator: ': ',
    rootLabel: 'root',
  ),
);
```

### App-wide theme extension

Register `JsonEditorTheme` on `ThemeData.extensions` (from `package:material_ui/material_ui.dart`):

```dart
ThemeData(
  extensions: [
    JsonEditorTheme.fromColorScheme(colorScheme),
  ],
)
```

Lookup precedence is: explicit `style` → `JsonEditorTheme.styleOf(context)` → `JsonEditorStyle.adaptive(context)`. Use `JsonEditorTheme.of(context)` and `JsonEditorTheme.styleOf(context)` when reading optional inherited configuration, or `JsonEditorTheme.resolve(context)` for the full fallback chain.

### Syntax highlighting themes

Create a palette or style from any highlight.js `Map<String, TextStyle>` (such as themes from `re_highlight`):

```dart
import 'package:re_highlight/styles/atom-one-dark.dart';

final style = JsonEditorStyle.fromHighlightTheme(atomOneDarkTheme);
```

### Long values and horizontal scrolling

Rows are single-line and ellipsize by default. Switch to
`JsonTreeValueOverflow.scroll` to widen rows to the widest row in the whole
document, so long values stay readable and the width does not jump while
expanding or collapsing collections:

```dart
JsonTree(
  data: data,
  options: const JsonTreeOptions(
    valueOverflow: JsonTreeValueOverflow.scroll, // default: ellipsis
    maxRowWidth: 20000, // cap for scroll mode; text beyond it ellipsizes
  ),
)
```

The width is estimated once per document from the monospace character advance
(plus one exact `TextPainter` measurement of the widest row) and cached until
the document, format, metrics, strings, or text scaler changes.

Rows keep a fixed extent, so long values are still single-line. Hovering a row
whose value does not fit shows a tooltip with the complete value after a short
delay (capped at 2,000 characters). In `scroll` mode the tooltip only appears
when `maxRowWidth` still truncates the row. Right-click a primitive row (or
long-press on touch) and choose **Show full value** to open the full value in a
selectable dialog with Copy and Close; `Escape` also closes it and focus
returns to the row:

```dart
JsonTree(
  data: data,
  options: JsonTreeOptions(
    fullValueBuilder: (context, details) => Column(
    children: [
      Expanded(child: Text(details.valueText)),
      TextButton(onPressed: details.copy, child: Text(details.strings.copyValue)),
      TextButton(onPressed: details.close, child: Text(details.strings.close)),
        ],
      ),
    ),
)
```

`JsonTreeFullValueDetails` exposes the node, the complete `valueText`, `copy`
and `close` callbacks, the resolved `style`, and `strings`. Very large values
(1 MB and up) preview only their first `kMaxFullValuePreviewChars` (100,000)
characters with a note, while Copy always copies the whole value.

### Sticky parent rows

Pin the ancestor collection chain above the viewport while scrolling deep
documents:

```dart
JsonTree(
  data: data,
  options: const JsonTreeOptions(
    showStickyParents: true, // default: false
    maxStickyParents: 5,     // keeps the innermost ancestors when deeper
  ),
)
```

Pinned rows reuse the normal row rendering (indentation, guides, chevron, key,
brackets, selection and match highlights) on an opaque background. Each row
slides up as its collection's last visible row reaches the top, scrolls
horizontally with the content, and works in RTL and filter-to-matches mode.
Tapping a pinned row scrolls it below the remaining stickies and focuses the
real row; its chevron collapses the collection and keeps it in view. Sticky
copies are excluded from the semantics tree, and reveal/search navigation
treats the pinned region as covered so targets never land underneath it.

### Custom value display

`valueBuilder` runs for primitive values (string, number, boolean, and `null`)
and for collapsed collections. It is not called for expanded collections,
closing brackets, or circular references. Return `null` to keep the default
rendering:

```dart
JsonTree(
  data: data,
  options: JsonTreeOptions(
    valueBuilder: (context, details) {
    final value = details.node.value;
    if (value is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      return JsonEditorValueDisplay(
        leading: WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(width: 12, height: 12, color: Color(int.parse(value.substring(1), radix: 16) | 0xFF000000)),
        ),
      );
    }
    if (value is bool) {
      return JsonEditorValueDisplay(
        leading: WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(value ? Icons.check_box : Icons.check_box_outline_blank),
        ),
      );
    }
    if (value is num) {
      return const JsonEditorValueDisplay(trailing: TextSpan(text: ' ms'));
    }
    return null;
    },
  ),
)
```

`JsonEditorValueDisplay.text` replaces the displayed value text; search
highlighting still applies to it, and a validated URL keeps its link
recognizer. `style` merges over the token style, while `leading` and `trailing`
spans render immediately before and after the value. Widgets in those spans
must fit within `details.rowHeight`, because rows have a fixed extent. In
`scroll` overflow mode the width estimate uses the default text, so a much
longer custom `text` may still ellipsize.

`JsonTreeRowData.buildSpans` also honors the resolved value display, so custom
`rowBuilder` content stays consistent.

### Per-token text styles

`JsonEditorTokenStyles` overrides individual syntax tokens on top of the palette:

```dart
JsonTree(
  data: data,
  style: JsonEditorStyle(
    tokenStyles: const JsonEditorTokenStyles(
      key: TextStyle(fontWeight: FontWeight.bold),
      string: TextStyle(fontStyle: FontStyle.italic),
      number: TextStyle(letterSpacing: 0.2),
    ),
  ),
)
```

Each override is merged over the palette-derived style, so a token style wins
for every property it sets. Do not change `fontSize` or `height` there: row
extents come from `JsonEditorMetrics`. Weight, style, decoration, color, and
letter spacing are safe to override.

## Controllers, Search & JSONPath

Document operations live on `JsonDocumentController`; tree view state (expansion, search, selection, reveal) lives on its bound `JsonTreeSession`:

```dart
final document = JsonDocumentController()..load(data);
final session = JsonTreeSession(document: document);

// Document-level (shared by every pane and by undo/redo):
final names = document.queryJsonPath(r'$.users[*].name');
final first = document.queryFirstJsonPath(r'$..id');
final nameNode = document.queryFirstJsonPath(r'$.users[0].name')!;
document.setValue(nameNode.id, 'Ada'); // validated; one undo step

// Tree-session-level:
final node = session.nodeById(const JsonNodeId(1));
if (node != null) {
  session.toggleExpanded(node);
  final prettyJson = session.encodeNode(node, indent: '  ');
}
final selectedJson = session.encodeSelection(indent: '  ');
session.search(
  r'^user_\d+$',
  options: const JsonSearchOptions(
    regex: true,
    wholeWord: true,
    caseSensitive: true,
  ),
);
session.searchDebounced('query'); // 150 ms default debounce
session.setFilterToMatches(true); // hide non-matching branches
session.nextMatch();
session.previousMatch();
session.clearSearch();
session.revealJsonPath(r'$.users[-1].name');

// Path formatting (also available on JsonDocument in core, reusing nameNode):
final asJsonPath = document.document.formatPath(nameNode); // $.users[0].name
final asJs = document.document.formatPath(
  nameNode,
  format: JsonPathFormat.javaScript,
); // data.users[0].name
final asJq = document.document.formatPath(
  nameNode,
  format: JsonPathFormat.jq,
); // .users[0].name
```

Supported JSONPath syntax:

- `$` root
- `.key`, `['key']`, `["key"]` (backslash escapes supported)
- `[0]`, `[-1]` (negative index from array end)
- `.*`, `[*]` direct children
- `..key`, `..*`, `..['key']`, `..[0]` strict recursive descent

Unsupported JSONPath syntax (filters, slices, unions) throws `FormatException`. Invalid regular expressions populate `session.searchError` without throwing.

## Builders & Standalone Components

Chrome slots share one rule: `showToolbar`, `showSearchBar`, `showSelectionBar`, and `showStatusBar` (direct parameters on `JsonTree`, `JsonCode`, `JsonTable`, and `JsonEditor`, all defaulting to `true`) decide whether a slot is available, and its builder only decides **what** it shows. For search, `showSearchBar` controls slot availability while visibility is a separate open state (`searchVisible`, initially collapsed); pass `initiallySearchVisible: true` to start open. When `showSearchBar: false`, the slot and its builder are never built, but shortcuts still update visibility state and `onSearchVisibilityChanged` for external chrome. Hiding a bar never disables its keyboard shortcuts or session updates. Every pane ends with the same status bar: the focused-node breadcrumb in Tree, the target path and item counts in Table, and caret position, JSON validity, and line count in Code.

Every slot builder receives a details object with the resolved session/document, style, strings, and actions, plus the default widget. Three patterns work for all of them:

1. **Wrap the default** widget to add an action:

   ```dart
   searchBarBuilder: (context, details, defaultSearchBar) => Row(
     children: [
       Expanded(child: defaultSearchBar),
       IconButton(icon: const Icon(Icons.tune), onPressed: ...),
     ],
   ),
   ```

2. **Rebuild the built-in widget** with different parameters:

   ```dart
   selectionBarBuilder: (context, details, defaultSelectionBar) =>
       JsonTreeSelectionBar(
         session: details.session,
         style: details.style,
         strings: details.strings,
         onCopySelection: details.copySelection,
         onSelectAll: details.selectAll,
         onClearSelection: details.clearSelection,
         trailing: [IconButton(icon: const Icon(Icons.info), onPressed: ...)],
       ),
   ```

3. **Fully custom** content:

   ```dart
   statusBarBuilder: (context, details, defaultStatusBar) => Text(
     details.focusedNode?.path ?? r'$',
   ),
   ```

- **`searchBarBuilder` / `noMatchesBuilder`:** Replace or extend the search bar and the no-matches placeholder. `JsonTreeSearchBarDetails.focusNode` is the tree's search focus node; attach it to custom fields so `Ctrl`/`Cmd`+`F` and `Escape` keep working. A `FocusNode` may be attached only once: don't attach it while also rendering `defaultSearchBar`.
- **`selectionBarBuilder`:** Receives `session`, `selectionCount`, `copySelection`, `selectAll`, `clearSelection`, `style`, and `strings`. Set `showSelectionBar: false` to move selection controls into the status bar instead.
- **`toolbarBuilder`:** Every pane (tree, code, table, and hosted in `JsonEditor`) offers a shared-toolbar slot. `JsonEditorToolbarDetails` exposes the document controller, mode-scoped undo/redo availability and callbacks, dirty state, status, and the resolved `JsonEditorCommand` list, so custom bars follow identical permission rules. Suppressing the toolbar must leave an accessible route to commit or discard an active draft.
- **`statusBarBuilder`:** The shared bottom status bar in every pane. Tree receives `focusedNode`, `copyPath`, `showSelectionControls`, `copySelection`, `clearSelection`, `style`, and `strings`, and rebuilds whenever focus moves; Code receives the caret line/column, validity, and line count (`JsonCodeStatusBarDetails`); Table receives the target node/path, row and displayed counts, and a `copyPath` action (`JsonTableStatusBarDetails`).
- **`rowBuilder`:** Return a custom `Widget` for a row, or `null` for default rendering. Inside custom builders, call `data.buildSpans(leadingValueSpan: ...)` and `data.highlightText(...)` to preserve syntax coloring and cross-segment search highlighting.
- **`expandOnRowTap` / `selectOnRowTap` / `onNodeTap`** (all in `JsonTreeOptions`): Set `expandOnRowTap: false` to restrict toggling to the chevron while still handling taps via `onNodeTap`. With `selectOnRowTap: true` (and `enableSelection: true`), a plain tap toggles selection instead of expanding; the chevron still expands.
- **`rowActionsBuilder` (`JsonTreeRowActionsBuilder`) / `rowActionsVisibility` / `showDefaultRowActions`** (in `JsonTreeOptions`/`JsonTableOptions`): Append custom trailing row actions, keep overlay actions always visible on touch devices (`JsonEditorRowActionsVisibility.always`), or hide the built-in copy actions.
- **`contextMenuBuilder` / `enableContextMenu`:** Replace context-menu items or compose with the built-in ones it receives as `defaultItems` (`[...defaultItems, item]`), return `null` for the defaults, or return `const []` to suppress menus for a row. On web, hovering the tree suppresses the browser's native context menu so right-click opens only this menu. The default menu copies the path in every `copyPathFormats` entry, offers expand-all, collapse-all, and collapse-to-depth actions, and opens the full value of primitive rows.
- **`fullValueBuilder`:** Replace the content of the "Show full value" dialog. `JsonTreeFullValueDetails` provides the node, complete value text, working `copy` and `close` callbacks, `style`, and `strings`; the dialog shell, semantic label, and `Escape` handling stay.
- **`loadingBuilder` / `errorBuilder` / `emptyBuilder`:** Customize state views (`errorBuilder` receives `(BuildContext context, Object error, StackTrace? stackTrace)`).
- **Standalone chrome:** `JsonTreeSearchBar` (including `hintStyle`) is a thin adapter over the shared `JsonFindBar` bound to a `JsonTreeSession`; `JsonTreeSelectionBar` and `JsonTreeStatusBar` (`JsonTreeStatusBar(session: session)`) also bind to a session, and each can be mounted independently of `JsonTree`. All three accept `trailing` widgets; the two bars also accept `narrowLayoutBreakpoint`. `JsonEditorToolbar` is the detachable shared toolbar (explicit commands + callbacks), and `JsonFindBar` can be driven standalone through its plain values and callbacks.

## Custom chrome / headless

Every built-in bar is optional, and every built-in bar action is a public, documented method or getter on the pane's session — the built-in toolbar, find bar, selection bar, and status bar call the same methods your own chrome can. Hide all of them and drive the panes from app-owned widgets with a `ListenableBuilder` over the session (plus the document/editor controllers for undo/redo and mode):

```dart
final document = JsonDocumentController()..load(data);
final editor = JsonEditorController(document: document);

JsonEditor.controlled(
  controller: editor,
  readOnly: false,
  showToolbar: false,
  showSearchBar: false,
  showSelectionBar: false,
  showStatusBar: false, // every built-in bar hidden
)

// Your own toolbar, driven only by the public session API:
ListenableBuilder(
  listenable: Listenable.merge([
    editor.codeSession,
    editor.tableSession,
    editor.treeSession,
  ]),
  builder: (context, _) => Wrap(children: [
    TextButton(
      onPressed: editor.codeSession.canApply
          ? () => editor.codeSession.apply()
          : null,
      child: const Text('Apply'),
    ),
    TextButton(
      onPressed: () => editor.codeSession.revert(),
      child: const Text('Revert'),
    ),
    TextButton(
      onPressed: () => editor.tableSession.duplicateSelectedRows(),
      child: const Text('Duplicate'),
    ),
    TextButton(
      onPressed: () => editor.treeSession.expandAll(),
      child: const Text('Expand all'),
    ),
  ]),
)
```

The surfaces by pane:

- **`JsonCodeSession`**: `apply()` / `revert()` / `format()` / `minify()` / `replaceWithDraft()` returning a `JsonCodeDraftResult` (`succeeded`, a `JsonCodeDraftFailure` reason such as `staleDraft` or `invalidJson`, a localized `message`, and the rejected/accepted `JsonEditResult`); `replaceCurrent(String)` / `replaceAll(String)` find-and-replace in the draft (one local typing-undo step each); `copyTargetText()` (exact draft while editing, else document text; `null` when no target); `search(query, {options})` / `setSearchOptions(options)` / `clearSearch()` and `nextMatch()` / `previousMatch()` returning `bool`; status getters `canApply`, `isStale` / `hasConflict`, `errorMessage`, `caretLine` / `caretColumn`, `isValid`, and `isMounted`. Actions need a mounted Code pane (the live draft buffer) and are no-op `notMounted` failures without one; `replaceWithDraft()` performs the confirmed overwrite immediately — confirmation and any revision re-check are the caller's job (`isStale`). Note Code keeps its compact Revert/Apply commit strip while a draft diverges even with `showToolbar: false`, so a hidden-toolbar app always has a built-in commit route unless it provides its own.
- **`JsonTableSession`**: `selectTarget(List<Object> path)` returning `JsonTableTargetResult`; synchronous, unmodifiable `columns` (`JsonTableColumn` with typed `segments`, `label`, and `JsonTableColumnId`); `setSort(id, ascending:)` and `setSearchColumn(id)` returning `JsonTableColumnResult` (`JsonTableColumnFailure.invalidColumn` for foreign/stale/hidden IDs); `search(query, {options})` / `setSearchOptions(options)` / `clearSearch()`, `nextMatch()` / `previousMatch()` returning `bool`, `setFilterToMatches(bool)`; `isMounted`; `encodeSelectedRows({String? indent})`, `encodeActiveRow({String? indent})` (omitted/null compact, empty string multiline zero-indent, spaces indent), and `copyTargetText()` (selected displayed rows, else the active displayed row, else `null` — built-in Copy applies the pane's `copyIndent`); `activeRowId` / `setActiveRow`; `replaceCurrent(String)` / `replaceAll(String)` (atomic batch), `duplicateSelectedRows()`, and `removeSelectedRows()` returning a `JsonTableEditResult` with a `JsonTableEditFailure` reason and affected count; `selectAllDisplayedRows()`; status getters `formattedTargetPath`, `rowCount`, `displayedRowCount`, `searchMatchCount`, and `currentSearchMatchIndex` (`targetPath` keeps the typed segments). Row actions need a mounted Table pane.
- **`JsonTreeSession`**: the existing `expandAll()` / `collapseAll()`, `encodeSelection` / `encodeNode`, `search` / `nextMatch` / `previousMatch` (both return `bool`) / `replaceCurrent` / `replaceAll`, `filterToMatches` (with `setFilterToMatches`), and `setSearchOptions`, plus `focusedNode` / `focusedPath`, `encodeFocusedNode`, explicit encoders with the compact/zero-indent/spaced `indent` contract, `copyTargetText()`, `setSearchOptions(options)`, `searchVisible` / `setSearchVisible`, `isMounted`, and the permission-gated `duplicateSelected()` / `removeSelected()` bulk edits.
- **`JsonEditorController`**: `mode`, `requestMode`, and `hasPendingCodeDraft`, with the lazy per-mode sessions (`treeSession`, `codeSession`, `tableSession`).

The example app's **Custom chrome** toggle demonstrates the whole path against the showcased `JsonEditor`.

## Keyboard Shortcuts

| Shortcut                                               | Action                                                                                                   |
| ------------------------------------------------------ | -------------------------------------------------------------------------------------------------------- |
| `Up` / `Down` / `Home` / `End` / `PageUp` / `PageDown` | Move focus across visible rows                                                                           |
| `Right` / `Left`                                       | Expand/collapse collection or move to child/parent                                                       |
| `*`                                                    | Expand the focused collection's whole subtree                                                            |
| `Enter` / `Space`                                      | Toggle focused collection                                                                                |
| `Ctrl`/`Cmd`+`C` or `Ctrl`/`Cmd`+`Shift`+`C`           | Copy focused value/subtree or selection (`Ctrl`/`Cmd`+`Shift`+`C` when `enableTextSelection` is enabled) |
| `Ctrl`/`Cmd`+`F`                                       | Toggle and focus search bar (`enableSearchShortcut: true`)                                               |
| `Ctrl`/`Cmd`+`A`                                       | Select all visible data rows (`enableSelection: true`)                                                   |
| `Ctrl`/`Cmd`+`Enter`                                   | Apply the code draft (`JsonCode` editor; disabled while the draft is stale)                               |
| `Shift` + navigation / click                           | Select or resize contiguous range from anchor                                                            |
| `Ctrl`/`Cmd`+click / `Space`                           | Toggle row/subtree selection without expanding/collapsing                                                |
| `Ctrl`/`Cmd`+`Shift`+click                             | Add another contiguous range to existing selection                                                       |
| `F3` / `Shift+F3`                                      | Next / previous search match                                                                             |
| `Escape`                                               | Clear active search, or clear selection when no search is active                                         |
| `Shift+F10` / `Menu`                                   | Open row context menu                                                                                    |

## Localization & RTL

Provide translations through the `strings` parameter or register `JsonEditorStringsDelegate` (or `JsonEditorStringsDelegate.byLocale(...)` for dynamic locale switching) in `MaterialApp.localizationsDelegates`. Indentation, guide strokes, chevrons, breadcrumb separators, and overlay actions adapt to the ambient `Directionality`.

## Pure-Dart Core

Import `package:flutter_json_tree/flutter_json_tree_core.dart` without Flutter UI dependencies to use `JsonDocument` (`JsonDocument.parse`, `encodeNode`, `encodeSelection`, `queryJsonPath`, `formatPath`), `JsonNode`, `JsonNodeId`, `JsonNodeKind`, `kMaxJsonDepth`, `kMaxJsonNodes`, `JsonTreeFormat`, `JsonPathFormat`, `JsonSearchOptions`, `JsonTextMatch` (UTF-16 offsets for Code search matches), and `JsonEditorStrings`:

```dart
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

final document = JsonDocument.parse({'users': [{'id': 1, 'name': 'Ada'}]});
final matches = document.queryJsonPath(r'$.users[*].name');
final json = document.encodeNode(matches.single, indent: '  ');
```

## Migrating from the pre-split API

This release replaces the single-widget API (`JsonTree(viewMode: …)`, `JsonTreeController`, `JsonTreeCodeView`, `JsonTreeTableView`) with standalone panes plus a switchable host. There are no compatibility aliases. Typical moves:

| Before | After |
| --- | --- |
| `JsonTree(viewMode: JsonTreeViewMode.code)` | `JsonCode(...)` for a fixed pane, or `JsonEditor(initialMode: JsonEditorMode.code, ...)` for switching |
| `JsonTreeViewMode` / `JsonTreeModeToggle` | `JsonEditorMode` / `JsonModeToggle` (`.controlled` binds to a `JsonEditorController`) |
| `JsonTreeCodeView(controller: c)` / `JsonTreeTableView(controller: c)` | `JsonCode.controlled(document: c)` / `JsonTable.controlled(document: c)` — and pass `readOnly: false` explicitly where editing was intended (both default to read-only now) |
| `JsonTreeController` (document + view state) | `JsonDocumentController` (document, edits, history) + `JsonTreeSession(document: ...)` (expansion, selection, search, reveal) |
| `JsonTree.controlled(controller: c)` | `JsonTree.controlled(document: doc, session: session)` (`session` optional) |
| Flat tree arguments (`enableSelection:`, `copyIndent:`, …) | `options: JsonTreeOptions(...)`; table arguments move to `JsonTableOptions`, Code indent to `JsonCodeOptions(indentSpaces:)` |
| `JsonTreeStyle` / `JsonTreeTheme` / `JsonTreeStrings` / `JsonTreePalette` / `JsonTreeMetrics` / `JsonTreeIcons` | `JsonEditorStyle` / `JsonEditorTheme` / `JsonEditorStrings` / `JsonEditorPalette` / `JsonEditorMetrics` / `JsonEditorIcons` |
| `JsonTreeStyle(format: ...)` / `style.format` | `JsonTreeOptions(format: ...)` (tree labels/search only) |
| `JsonTreeEditBar` / `editBarBuilder` / `showEditBar` | Shared `JsonEditorToolbar` via `toolbarBuilder` / `showToolbar` on every pane |
| Search/selection/footer bars bound to a controller | Bound to a `JsonTreeSession` (`session:` parameter; `details.session`) |
| `JsonTreeCanEdit` | `JsonEditorCanEdit` |
| `JsonTreeEditAction` | `JsonEditAction` |
| `JsonTreeErrorBuilder` | `JsonEditorErrorBuilder` |
| `JsonTreeValueBuilder` / `JsonTreeValueDetails` / `JsonTreeValueDisplay` | `JsonEditorValueBuilder` / `JsonEditorValueDetails` / `JsonEditorValueDisplay` |
| `JsonTreeValueTyping` | `JsonValueTyping` |
| `JsonTreeRowActionsVisibility` | `JsonEditorRowActionsVisibility` |
| `JsonTreeSearchOptions` | `JsonSearchOptions` |
| `JsonTreeGuideStyle` / `JsonTreeGuidePattern` / `JsonTreeGuideLayout` | `JsonEditorGuideStyle` / `JsonEditorGuidePattern` / `JsonEditorGuideLayout` |
| `JsonTreePathFormat` | `JsonPathFormat` |
| `JsonTreeSelectionBarPlacement` | `JsonEditorSelectionBarPlacement` (shared by Tree and Table) |
| `JsonTreeOptions.onEditRejected` / `JsonCodeOptions.onEditRejected` / `JsonTableOptions.onEditRejected` | `onEditRejected:` directly on `JsonTree` / `JsonCode` / `JsonTable` / `JsonEditor` (the host forwards it to the active pane) |
| `JsonTree.searchBarBuilder` (and the same top-level parameters on `JsonEditor`) | `searchBarBuilder:` directly on `JsonTree` / `JsonCode` / `JsonTable` (`treeSearchBarBuilder` / `codeSearchBarBuilder` / `tableSearchBarBuilder` on `JsonEditor`); `noMatchesBuilder` stays in `JsonTreeOptions` |
| Hard-coded two-space Table copy and the single default path format | `JsonTableOptions.copyIndent` (same semantics as Tree: `null` = compact), `JsonTableOptions.copyPathFormats`, `JsonTableOptions.selectionBarPlacement`, and `JsonTable.selectionBarBuilder` |
| `copyWith` parameters such as `clearColor: true` (nullable fields could not be cleared) | `copyWith(color: () => null)` — every nullable `copyWith` parameter is now a `ValueGetter<T?>`: omit to keep, `() => null` to clear, `() => value` to set |
| Mutable `JsonCodeSession` / `JsonTableSession` fields (`draft`, `targetId`, `sortIdentity`, …) | Read-only getters plus intent methods (`isDiverged`, `search`, `selectTarget`, `setSort`, …); widget plumbing is `@internal` |

## License

Licensed under the MIT License. See [LICENSE](LICENSE).
