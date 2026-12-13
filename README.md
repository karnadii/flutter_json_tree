# flutter_json_tree

[![pub package](https://img.shields.io/pub/v/flutter_json_tree.svg?include_prereleases)](https://pub.dev/packages/flutter_json_tree)
[![CI](https://github.com/karnadii/flutter_json_tree/actions/workflows/ci.yml/badge.svg)](https://github.com/karnadii/flutter_json_tree/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

[Live Web Demo](https://karnadii.github.io/flutter_json_tree/)

A Flutter widget for rendering and inspecting JSON trees with virtualized list scrolling, literal and regular-expression search, JSONPath queries, multi-row selection, keyboard navigation, localization, RTL layout support, and composable theming.

## Screenshots

The tree view itself, in light and dark themes:

|                                                      |                                                    |
| ---------------------------------------------------- | -------------------------------------------------- |
| ![JSON tree, light](screenshots/json_tree_light.png) | ![JSON tree, dark](screenshots/json_tree_dark.png) |

## Features

- **Virtualized scrolling:** Fixed-extent `ListView.builder` with incremental subtree splicing on expand/collapse and optional background isolate parsing (`parseInIsolate` / `JsonTreeController.loadAsync`).
- **Large documents:** Opt-in chunked range rows (`chunkSize`) page through huge collections slice by slice, and opt-in nested JSON parsing (`parseNestedJsonStrings`) expands JSON-encoded strings in place — size-capped, badged, and editable, with a raw fallback for invalid JSON.
- **Schema validation:** Opt-in JSON Schema (`schema`) validates the document in the pure-Dart core, marks problem rows with badges and tooltips, supports F8 problem navigation, and assists editing with enum suggestions and required-property hints.
- **View modes** — Switch between Tree, Code and Table using `viewMode` and `JsonTreeModeToggle`. Code opens directly in its editor when editing is enabled, keeps syntax colors and fold controls visible while typing, and applies the whole draft as one undoable edit; Cancel reverts the draft to the document. Table lists arrays of objects by path, flattens nested fields, and supports sorting and inline editing. Use Tab and Shift+Tab to commit and move between cells, Escape to cancel, and the expand button for multiline values. Tap a row number to copy, insert, duplicate or remove a row. When `canEdit` restricts individual nodes, Code stays read-only.
- **Search and filter mode:** `JsonTreeSearchBar` provides case-sensitive (`Aa`), whole-word (`ab`), regular-expression (`.*`), and filter-to-matches toggles, match navigation (`F3` / `Shift+F3`, `Enter` / `Shift+Enter`), scrollbar match markers, and `Ctrl`/`Cmd+F` visibility control.
- **JSONPath queries:** Evaluate and reveal nodes via `JsonTreeController.queryJsonPath`, `queryFirstJsonPath`, and `revealJsonPath` (or `JsonDocument.queryJsonPath` in core). For escape-free access, `nodeAtPath(['items', 50, 'id'])` / `revealPath` walk plain key/index segments.
- **Copy paths & depth actions:** `copyPathFormats` copies a node's location as JSONPath (default), a JavaScript accessor, or a jq filter, with one context-menu item per format. The context menu also expands all, collapses all, or collapses to the focused row's depth, and `*` expands the focused collection's subtree.
- **Full-value viewing:** Hovering a row whose value is truncated shows a themed tooltip with the complete value after a short delay. Primitive rows also offer a "Show full value" context-menu action that opens a selectable, scrollable dialog with Copy and Close, customizable through `fullValueBuilder`.
- **Sticky parent rows:** `showStickyParents` pins the chain of ancestor collection rows above the viewport while scrolling (VS Code-style sticky scroll), capped by `maxStickyParents`, with push-up at each collection's end, horizontal scrolling, and tap-to-reveal.
- **Multi-row selection:** Built-in `JsonTreeSelectionBar` (`Select all`, `Copy selected`, `Clear selection`), click to anchor, `Shift`+click / `Shift`+arrow for contiguous ranges, `Ctrl`/`Cmd`+click for disjoint toggles, and `Ctrl`/`Cmd`+`Shift`+click to add ranges. Parent selection represents subtrees canonically so copied output never duplicates descendants. Displays as row highlights (`JsonTreeSelectionIndicator.highlight`) or checkboxes inline at each row's indentation, like a nested Markdown task list (`JsonTreeSelectionIndicator.checkbox`).
- **Adaptive sizing and theming:** `JsonTreeStyle.adaptive`, `JsonTreeMetrics.adaptive`, and `JsonTreeSize` (`adaptive`, `xs`, `sm`, `md`, `lg`) adjust spacing, hit targets, font size, indentation, and surrounding chrome consistently across rows, search/selection bars, and the footer. Customize colors (`JsonTreePalette`), sizing (`JsonTreeMetrics`), formatting (`JsonTreeFormat`), indent guides (`JsonTreeGuideStyle` with `JsonTreeGuidePattern` and `JsonTreeGuideLayout`), icons (`JsonTreeIcons`), and inherited app defaults (`JsonTreeTheme`).
- **Custom rendering and slots:** Override rows (`rowBuilder`), row overlay actions (`rowActionsBuilder`, `rowActionsVisibility`), context menus (`contextMenuBuilder`), search (`searchBarBuilder`, `noMatchesBuilder`), selection bars (`selectionBarBuilder`), footers (`footerBuilder`), tap behavior (`selectOnRowTap`), and loading/error/empty states. Slot builders receive a details object and the default widget, so they can wrap, rebuild, or replace the built-in chrome.
- **Accessibility and localization:** Roving tabindex keyboard navigation, semantic labels and custom semantic actions, live-region announcements, RTL support, and `JsonTreeStrings` / `JsonTreeStringsDelegate`.
- **Opt-in editing:** With `readOnly: false`, edit inline or in a modal dialog/sheet: set values, rename keys, insert, duplicate, move, change type, cut/copy/paste, undo/redo, and Find & Replace — all undoable, validated, and announced. Hex color strings get a swatch-driven color picker in the modal editor. Collections can be sorted by key or value and any subtree extracted as the document from the context menu; `JsonTreeController.transformJsonPath` / `filterJsonPath` map or prune by JSONPath as single undo steps.
- **Bounded parsing:** Iterative parser and encoder with `maxDepth` and `maxNodes` limits (`maxParseDepth` / `maxParseNodes` on `JsonTree`), circular-reference markers, and non-finite number handling.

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

Pass `data` (`Map`, `List`, JSON `String`, or scalar) directly. `JsonTree` parses and disposes its own controller:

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
      showFooter: true,
      copyIndent: '  ',
      onJsonCopied: (json) => debugPrint('Copied JSON: $json'),
      onPathCopied: (path) => debugPrint('Copied path: $path'),
      onLinkTap: (url) => debugPrint('Open link: $url'),
    );
  }
}
```

### External controller

Use `JsonTree.controlled` when managing loading, expansion, search, selection, or JSONPath state externally:

```dart
class ControlledJsonViewer extends StatefulWidget {
  const ControlledJsonViewer({super.key, required this.data});

  final Object? data;

  @override
  State<ControlledJsonViewer> createState() => _ControlledJsonViewerState();
}

class _ControlledJsonViewerState extends State<ControlledJsonViewer> {
  final _controller = JsonTreeController();

  @override
  void initState() {
    super.initState();
    _controller.load(widget.data, initialExpandDepth: 2);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return JsonTree.controlled(
      controller: _controller,
      enableSelection: true,
      showSearchBar: true,
      showFooter: true,
    );
  }
}
```

## Adaptive & Responsive Behavior

When `style` is omitted, `JsonTree` checks `JsonTreeTheme.styleOf(context)` and falls back to `JsonTreeStyle.adaptive(context)`:

- **Colors:** Derived from `Theme.of(context).colorScheme` for both light and dark themes.
- **Platform targets:** Touch platforms (`android`, `ios`, `fuchsia`) use `6px` vertical padding, `36px` button targets, and `48px` menu rows; pointer platforms use `2px`, `24px`, and `40px`.
- **Narrow screens (`< 600px`):** `JsonTreeMetrics.adaptive` uses `13px` text and `12px` per indentation level (vs. `14px` and `16px` on wider layouts).
- **Bars:** `JsonTreeSearchBar` wraps toggles and match controls onto a second row below `500px`; `JsonTreeSelectionBar` switches labeled actions to compact icon buttons below `380px`.
- **Horizontal scrolling:** Overlay row actions remain pinned to the trailing viewport edge, and `JsonTreeFooter` auto-scrolls breadcrumbs to keep the active segment visible.

## Styling & Theming

Compose `JsonTreeStyle` from `JsonTreePalette`, `JsonTreeMetrics`, `JsonTreeFormat`, `JsonTreeGuideStyle`, and `JsonTreeIcons`:

```dart
const style = JsonTreeStyle(
  palette: JsonTreePalette(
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
  metrics: JsonTreeMetrics(
    fontSize: 14,
    fontFamily: 'JetBrains Mono',
    borderRadius: 10,
  ),
  format: JsonTreeFormat(
    showBrackets: true,
    showArrayIndices: true,
    quoteKeys: true,
    keyValueSeparator: ': ',
    rootLabel: 'root',
  ),
  guides: JsonTreeGuideStyle(
    visible: true,
    pattern: JsonTreeGuidePattern.solid,
    layout: JsonTreeGuideLayout.code,
    width: 1.2,
  ),
  icons: JsonTreeIcons(
    expanded: Icons.keyboard_arrow_down,
    collapsed: Icons.keyboard_arrow_right,
  ),
  selectionIndicator: JsonTreeSelectionIndicator.highlight,
);
```

### App-wide theme extension

Register `JsonTreeTheme` on `ThemeData.extensions` (from `package:material_ui/material_ui.dart`):

```dart
ThemeData(
  extensions: [
    JsonTreeTheme.fromColorScheme(colorScheme),
  ],
)
```

Lookup precedence is: explicit `JsonTree.style` → `JsonTreeTheme.styleOf(context)` → `JsonTreeStyle.adaptive(context)`. Use `JsonTreeTheme.of(context)` and `JsonTreeTheme.styleOf(context)` when reading optional inherited configuration, or `JsonTreeTheme.resolve(context)` for the full fallback chain.

### Syntax highlighting themes

Create a palette or style from any highlight.js `Map<String, TextStyle>` (such as themes from `re_highlight`):

```dart
import 'package:re_highlight/styles/atom-one-dark.dart';

final style = JsonTreeStyle.fromHighlightTheme(atomOneDarkTheme);
```

### Long values and horizontal scrolling

Rows are single-line and ellipsize by default. Switch to
`JsonTreeValueOverflow.scroll` to widen rows to the widest row in the whole
document, so long values stay readable and the width does not jump while
expanding or collapsing collections:

```dart
JsonTree(
  data: data,
  valueOverflow: JsonTreeValueOverflow.scroll, // default: ellipsis
  maxRowWidth: 20000, // cap for scroll mode; text beyond it ellipsizes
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
  fullValueBuilder: (context, details) => Column(
    children: [
      Expanded(child: Text(details.valueText)),
      TextButton(onPressed: details.copy, child: Text(details.strings.copyValue)),
      TextButton(onPressed: details.close, child: Text(details.strings.close)),
    ],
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
  showStickyParents: true, // default: false
  maxStickyParents: 5,     // keeps the innermost ancestors when deeper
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
  valueBuilder: (context, details) {
    final value = details.node.value;
    if (value is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      return JsonTreeValueDisplay(
        leading: WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(width: 12, height: 12, color: Color(...)),
        ),
      );
    }
    if (value is bool) {
      return JsonTreeValueDisplay(
        leading: WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(value ? Icons.check_box : Icons.check_box_outline_blank),
        ),
      );
    }
    if (value is num) {
      return const JsonTreeValueDisplay(trailing: TextSpan(text: ' ms'));
    }
    return null;
  },
)
```

`JsonTreeValueDisplay.text` replaces the displayed value text; search
highlighting still applies to it, and a validated URL keeps its link
recognizer. `style` merges over the token style, while `leading` and `trailing`
spans render immediately before and after the value. Widgets in those spans
must fit within `details.rowHeight`, because rows have a fixed extent. In
`scroll` overflow mode the width estimate uses the default text, so a much
longer custom `text` may still ellipsize.

`JsonTreeRowData.buildSpans` also honors the resolved value display, so custom
`rowBuilder` content stays consistent.

### Per-token text styles

`JsonTreeTokenStyles` overrides individual syntax tokens on top of the palette:

```dart
JsonTree(
  data: data,
  style: JsonTreeStyle(
    tokenStyles: const JsonTreeTokenStyles(
      key: TextStyle(fontWeight: FontWeight.bold),
      string: TextStyle(fontStyle: FontStyle.italic),
      number: TextStyle(letterSpacing: 0.2),
    ),
  ),
)
```

Each override is merged over the palette-derived style, so a token style wins
for every property it sets. Do not change `fontSize` or `height` there: row
extents come from `JsonTreeMetrics`. Weight, style, decoration, color, and
letter spacing are safe to override.

## Controller, Search & JSONPath

```dart
// Programmatic lookup, expansion, and JSON encoding
final node = controller.nodeById(const JsonNodeId(1));
if (node != null) {
  controller.toggleExpanded(node);
  final prettyJson = controller.encodeNode(node, indent: '  ');
}
final selectedJson = controller.encodeSelection(indent: '  ');

// Search
controller.search(
  r'^user_\d+$',
  options: const JsonTreeSearchOptions(
    regex: true,
    wholeWord: true,
    caseSensitive: true,
  ),
);
controller.searchDebounced('query'); // 150 ms default debounce
controller.filterToMatches = true;   // hide non-matching branches
controller.nextMatch();
controller.previousMatch();
controller.clearSearch();

// JSONPath
final names = controller.queryJsonPath(r'$.users[*].name');
final first = controller.queryFirstJsonPath(r'$..id');
controller.revealJsonPath(r'$.users[-1].name');

// Path formatting (also available on JsonDocument in core)
final nameNode = controller.queryFirstJsonPath(r'$.users[0].name')!;
final asJsonPath = controller.document.formatPath(nameNode); // $.users[0].name
final asJs = controller.document.formatPath(
  nameNode,
  format: JsonTreePathFormat.javaScript,
); // data.users[0].name
final asJq = controller.document.formatPath(
  nameNode,
  format: JsonTreePathFormat.jq,
); // .users[0].name
```

Supported JSONPath syntax:

- `$` root
- `.key`, `['key']`, `["key"]` (backslash escapes supported)
- `[0]`, `[-1]` (negative index from array end)
- `.*`, `[*]` direct children
- `..key`, `..*`, `..['key']`, `..[0]` strict recursive descent

Unsupported JSONPath syntax (filters, slices, unions) throws `FormatException`. Invalid regular expressions populate `controller.searchError` without throwing.

## Builders & Standalone Components

Chrome slots share one rule: `showSearchBar`, `showSelectionBar`, and `showFooter` decide **whether** a slot is shown; its builder only decides **what** it shows. Builders are never called while their slot is hidden.

Every slot builder receives a details object with the resolved controller, style, strings, and actions, plus the default widget. Three patterns work for all of them:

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
         controller: details.controller,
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
   footerBuilder: (context, details, defaultFooter) => Text(
     details.focusedNode?.path ?? r'$',
   ),
   ```

- **`searchBarBuilder` / `noMatchesBuilder`:** Replace or extend the search bar and the no-matches placeholder. `JsonTreeSearchBarDetails.focusNode` is the tree's search focus node; attach it to custom fields so `Ctrl`/`Cmd`+`F` and `Escape` keep working. A `FocusNode` may be attached only once: don't attach it while also rendering `defaultSearchBar`.
- **`selectionBarBuilder`:** Receives `selectionCount`, `copySelection`, `selectAll`, `clearSelection`, `style`, and `strings`. Set `showSelectionBar: false` to move selection controls into the footer instead.
- **`footerBuilder`:** Receives `focusedNode`, `copyPath`, `showSelectionControls`, `copySelection`, `clearSelection`, `style`, and `strings`, and rebuilds whenever focus moves.
- **`rowBuilder`:** Return a custom `Widget` for a row, or `null` for default rendering. Inside custom builders, call `data.buildSpans(leadingValueSpan: ...)` and `data.highlightText(...)` to preserve syntax coloring and cross-segment search highlighting.
- **`expandOnRowTap` / `selectOnRowTap` / `onNodeTap`:** Set `expandOnRowTap: false` to restrict toggling to the chevron while still handling taps via `onNodeTap`. With `selectOnRowTap: true` (and `enableSelection: true`), a plain tap toggles selection instead of expanding; the chevron still expands.
- **`rowActionsBuilder` (`JsonTreeRowActionsBuilder`) / `rowActionsVisibility` / `showDefaultRowActions`:** Append custom trailing row actions, keep overlay actions always visible on touch devices (`JsonTreeRowActionsVisibility.always`), or hide the built-in copy actions.
- **`contextMenuBuilder` / `enableContextMenu`:** Replace context-menu items or compose with the built-in ones it receives as `defaultItems` (`[...defaultItems, item]`), return `null` for the defaults, or return `const []` to suppress menus for a row. On web, hovering the tree suppresses the browser's native context menu so right-click opens only this menu. The default menu copies the path in every `copyPathFormats` entry, offers expand-all, collapse-all, and collapse-to-depth actions, and opens the full value of primitive rows.
- **`fullValueBuilder`:** Replace the content of the "Show full value" dialog. `JsonTreeFullValueDetails` provides the node, complete value text, working `copy` and `close` callbacks, `style`, and `strings`; the dialog shell, semantic label, and `Escape` handling stay.
- **`loadingBuilder` / `errorBuilder` / `emptyBuilder`:** Customize state views (`errorBuilder` receives `(BuildContext context, Object error, StackTrace? stackTrace)`).
- **Standalone chrome:** `JsonTreeSearchBar` (including `hintStyle`), `JsonTreeSelectionBar`, and `JsonTreeFooter` (`JsonTreeFooter(controller: controller)`) can be mounted independently of `JsonTree`. All three accept `trailing` widgets; the two bars also accept `narrowLayoutBreakpoint`.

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
| `Shift` + navigation / click                           | Select or resize contiguous range from anchor                                                            |
| `Ctrl`/`Cmd`+click / `Space`                           | Toggle row/subtree selection without expanding/collapsing                                                |
| `Ctrl`/`Cmd`+`Shift`+click                             | Add another contiguous range to existing selection                                                       |
| `F3` / `Shift+F3`                                      | Next / previous search match                                                                             |
| `Escape`                                               | Clear active search, or clear selection when no search is active                                         |
| `Shift+F10` / `Menu`                                   | Open row context menu                                                                                    |

## Localization & RTL

Provide translations through `JsonTree.strings` or register `JsonTreeStringsDelegate` (or `JsonTreeStringsDelegate.byLocale(...)` for dynamic locale switching) in `MaterialApp.localizationsDelegates`. Indentation, guide strokes, chevrons, breadcrumb separators, and overlay actions adapt to the ambient `Directionality`.

## Pure-Dart Core

Import `package:flutter_json_tree/flutter_json_tree_core.dart` without Flutter UI dependencies to use `JsonDocument` (`JsonDocument.parse`, `encodeNode`, `encodeSelection`, `queryJsonPath`, `formatPath`), `JsonNode`, `JsonNodeId`, `JsonNodeKind`, `kMaxJsonDepth`, `kMaxJsonNodes`, `JsonTreeFormat`, `JsonTreePathFormat`, `JsonTreeSearchOptions`, and `JsonTreeStrings`:

```dart
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

final document = JsonDocument.parse({'users': [{'id': 1, 'name': 'Ada'}]});
final matches = document.queryJsonPath(r'$.users[*].name');
final json = document.encodeNode(matches.single, indent: '  ');
```

## License

Licensed under the MIT License. See [LICENSE](LICENSE).
