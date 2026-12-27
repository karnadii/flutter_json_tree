# flutter_json_tree

[![pub package](https://img.shields.io/pub/v/flutter_json_tree.svg?include_prereleases)](https://pub.dev/packages/flutter_json_tree)
[![CI](https://github.com/karnadii/flutter_json_tree/actions/workflows/ci.yml/badge.svg)](https://github.com/karnadii/flutter_json_tree/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**The only JSON editor your Flutter app will ever need.**

View and edit one document as a **tree**, **code**, or **table** with syntax highlighting, find and replace, undo and redo, JSONPath queries, and JSON Schema validation, on phones, desktops, and the web.

[Live web demo](https://karnadii.github.io/flutter_json_tree/)

| Tree | Code | Table |
| --- | --- | --- |
| ![Tree view](screenshots/tree.png) | ![Code view](screenshots/code.png) | ![Table view](screenshots/table.png) |

Light and dark themes follow your app theme.

## Features

- **Three views, one document:** `JsonTree`, `JsonCode`, and `JsonTable` work standalone; `JsonEditor` switches between them over one shared undo history.
- **Fast on large data:** virtualized scrolling in every view, background-isolate parsing, optional pages for huge arrays and objects in Tree, and depth/node limits.
- **Exact numbers:** big integers, trailing zeros, and exponents are shown and saved exactly as written, also on the web.
- **Repair:** broken JSON opens as text with a Repair button that fixes comments, commas, quotes, cut-off text, and more.
- **Typing help in Code:** closing brackets and quotes, automatic indentation, suggestions from your schema and data, and messages that say what is wrong, such as `Extra comma before }`.
- **Rearrange:** drag rows to another place in Tree and Table, and resize Table columns.
- **Transform:** filter, sort, and pick fields of an array, with a preview, as one undo step.
- **CSV:** import and export with a preview, and paste from a spreadsheet.
- **Compare:** differences between two documents, marked in every view, with next and previous.
- **Editing:** inline or dialog editing, insert, duplicate, move, change type, cut/copy/paste, and undo/redo. Colors, dates, times, durations, and references such as `#/users/0` get a picker, opened from a small icon beside the value.
- **Search and replace:** literal, whole-word, case-sensitive, and regular-expression search in every view, a preview of what a replacement changes, and filter-to-matches in Tree and Table.
- **JSONPath and schema:** query and reveal nodes with JSONPath; optional JSON Schema validation marks problem rows and suggests enum values.
- **Selection and copy:** multi-row selection, and copy values, subtrees, or paths (JSONPath, JavaScript, or jq).
- **Customizable:** palette, metrics, icons, per-token styles, syntax-highlight themes, and builders for rows, menus, bars, and value display.
- **Accessible:** keyboard navigation, screen-reader semantics, localization via `JsonEditorStrings`, and RTL layout.

## Install

```bash
flutter pub add flutter_json_tree
```

Requires Dart `^3.13.0` and Flutter `>=3.47.0`. Widgets need a `MaterialApp` (or `MaterialLocalizations`, `Directionality`, and `Theme` ancestors from `package:material_ui/material_ui.dart`) and a parent with bounded height, such as `Expanded` or a `SizedBox`.

Before 1.0, minor releases may include breaking changes. Read the [changelog](CHANGELOG.md) and the [migration guide](MIGRATION.md) before you upgrade.

Enums and `JsonEdit` can gain new values in any minor release, also after 1.0. Give your `switch` a default case.

## Quick start

Pass decoded JSON (`Map`, `List`, scalar) as `data`, or use the `.source` constructors for JSON text. Each widget parses and disposes its own controllers.

```dart
import 'package:flutter_json_tree/flutter_json_tree.dart';

// A fixed view:
JsonTree(data: {'name': 'Ada', 'tags': ['math', 'code']});

// An editable view you can switch between tree, code, and table:
JsonEditor(data: data, readOnly: false);
```

To share state or drive the widgets from code, own the controllers:

```dart
final document = JsonDocumentController()..load(jsonText);
final editor = JsonEditorController(document: document);

JsonEditor.controlled(controller: editor, readOnly: false);

// Dispose the editor first, then the document.
editor.dispose();
document.dispose();
```

`JsonDocumentController` owns the document, validated edits, and the undo history. Each pane keeps its own view state in a session (`JsonTreeSession`, `JsonCodeSession`, `JsonTableSession`).

Several editors can show one document, for example a tree beside its code. Give each its own `JsonEditorController` over the same `JsonDocumentController`: edits show up everywhere, while each keeps its own mode, search, and scroll position. The [two-panel sample](example/lib/two_panel_page.dart) does this, and copies between two documents.

![Two editors over one document](screenshots/two-panels.png)

Code normally keeps typing as a draft until the user presses Apply. With `JsonCodeOptions(autoApply: true)` it reaches the document after a short pause, so the views beside it follow along.

## Large documents

Only the rows on screen are built, so scrolling is as fast in 100 MB as in 1 MB. Measured in a release build for desktop, on a small virtual machine without a graphics card (4 cores), with users of 16 nodes each:

| | 1 MB | 10 MB | 100 MB |
| --- | --- | --- | --- |
| Nodes | 53,000 | 526,000 | 5,200,000 |
| Read the text | 0.06 s | 0.5 s | 5 s |
| Open in Tree, Code, Table | 0.1 s | 0.1 to 0.3 s | 0.1, 2.5, 0.7 s |
| A frame while scrolling Tree, Code, Table | 4, 3, 8 ms | 4, 3, 7 ms | 4, 3, 8 ms |
| Expand or collapse everything | 0.03 s | 0.1 s | 0.6 s |
| Search everything in Tree, Code | 0.05 s | 0.3, 0.1 s | 2.7, 0.5 s |
| Edit a value | 0.05 s | 0.1 s | 0.2 s |
| Add an item at the start of the longest list | 0.1 s | 0.4 s | 5 s |
| Type a key in Code | 0.05 s | 0.1 s | 0.4 to 0.8 s |
| Apply a draft in Code | 0.1 s | 0.5 s | 5 s |
| Memory of the whole app | 0.3 GB | 0.7 GB | 2.8 GB |

So 10 MB can be edited comfortably on a desktop, and 100 MB is for reading and small edits, with enough memory. A desktop browser handles 10 MB too. Phones are slower and have less memory: plan for a few megabytes there.

- By default a document may have 1,000,000 nodes, about 20 MB. Pass a higher `maxNodes` (`maxParseNodes` on the widgets) for more.
- `parseInIsolate: true` reads a document in the background, so the app does not stop meanwhile.
- Code checks a draft longer than 256 KB when typing pauses, and offers suggestions in the first 2 MB.

### Pages


Tree can show them in pages, so that 100,000 entries are not 100,000 rows to scroll past:

```dart
JsonTree(data: data, options: const JsonTreeOptions(chunkSize: 100));
```

An array with more items than that shows rows such as `[100 … 199]`, and an object the keys it goes from and to, such as `{entries maple … oak}`. Search, `revealPath`, and moving a row open the page they need. Selecting across a closed page includes everything in it.

## Opening text that may be broken

`editor.openText(text)` loads valid JSON. Anything else opens in Code, where the user can fix it by hand or press Repair:

```dart
final loaded = editor.openText(await file.readAsString());
```

`repairJson(text)` does the same repair without a widget. It is part of the pure-Dart core.

## Comparing two documents

```dart
final compare = JsonCompareController(left: before, right: after);

Column(
  children: [
    JsonCompareBar(controller: compare),
    Expanded(
      child: Row(
        children: [
          Expanded(child: JsonTree.controlled(document: before)),
          Expanded(child: JsonCode.controlled(document: after)),
        ],
      ),
    ),
  ],
);
```

![Two versions of an order, with the differences marked](screenshots/compare.png)

Any view works on either side, editable or not, and the marks follow every edit. Dispose the comparison before the documents.

`JsonDiff.between(a, b)` gives you the list of differences without a widget. Key order, whitespace, and how a number is written do not count. Array items pair up by a unique `id`, `_id`, `uuid`, or `key`, and otherwise by content; pass `JsonArrayMatching` for other keys or to pair by position.

## Transforming arrays

Tree and Table open a transform window from their toolbar. From code:

```dart
final users = controller.document.nodeAtPath(['users'])!;
controller.transform(
  users.id,
  const JsonTransform(
    filter: '@.age >= 18',
    sortBy: ['address', 'city'],
    fields: [['name'], ['address', 'city']],
  ),
);
```

`showJsonTransformDialog` opens the window for your own button and returns the `JsonTransform`.

## CSV

```dart
final csv = const JsonCsv().encode(controller.document);
final rows = const JsonCsv().decode(csv); // finds the separator by itself
```

`JsonCsv` has options for the separator, the header, nested columns like `address.city`, and whether cells become numbers and booleans. To let the user choose, open a window with a preview:

```dart
final rows = await showJsonCsvImportDialog(context, csv: fileText);
if (rows != null) controller.setRoot(rows);
```

`showJsonCsvExportDialog` returns the text to save. Excel reads it as UTF-8 only when the file starts with `\uFEFF`.

## Search, JSONPath, and copy

```dart
final names = document.queryJsonPath(r'$.users[*].name');
final cheap = document.queryJsonPath(r'$.books[?@.price < 10 && @.stock]');

final session = editor.treeSession;
session.search(r'^user_\d+$', options: const JsonSearchOptions(regex: true));
session.setFilterToMatches(true);
session.revealJsonPath(r'$.users[-1].name');
```

JSONPath follows RFC 9535:

| Selector | Finds |
| --- | --- |
| `$.users[0].name`, `$['a.b']` | One member or item; `[-1]` is the last |
| `$.users[*]`, `$..name` | Every child, or the name on every level |
| `$.users[1:3]`, `$.users[::-1]` | A slice: start, end, and step |
| `$['a', 'b']`, `$[0, 2:4]` | Several at once |
| `$.books[?@.price < 10 && @.stock]` | Items for which the filter is true |
| `$..[?search(@.name, '^A')]` | Text by pattern; also `match`, `length`, `count`, and `value` |

A JSON Pointer names one node: `document.nodeAtPointer('/users/0/name')`. `document.formatPath(node, format: JsonPathFormat.jsonPointer)` writes it.

## Theming

```dart
JsonTree(
  data: data,
  style: const JsonEditorStyle(
    palette: JsonEditorPalette(
      background: Color(0xFF1E1E2E),
      foreground: Color(0xFFCDD6F4),
      key: Color(0xFF89B4FA),
      string: Color(0xFFA6E3A1),
    ),
  ),
);
```

Anything a style leaves out follows your `ThemeData`, platform, and window width, so `JsonEditorStyle(metrics: ...)` alone keeps readable colors in a dark app. Use `JsonEditorTheme` to apply one style app-wide. View-specific settings go in `JsonTreeOptions`, `JsonCodeOptions`, and `JsonTableOptions`.

Values use the platform's monospace font. Browsers give Flutter none, so bundle one for the web, declare it in your `pubspec.yaml`, and name it here:

```dart
JsonEditorStyle(
  metrics: JsonEditorMetrics.adaptive(context).copyWith(
    fontFamily: () => 'JetBrains Mono',
  ),
);
```

## Customizing

Every built-in bar (toolbar, find bar, selection bar, status bar) can be hidden with `showToolbar`, `showSearchBar`, `showSelectionBar`, and `showStatusBar`, or replaced with a builder such as `toolbarBuilder`. Rows, menus, and value display have builders too (`rowBuilder`, `contextMenuBuilder`, `valueBuilder`). Color swatches and the icons of dates and durations can be turned off with `showColorSwatches` and `showDateTimeIcons`, and the gutter of Code with `showLineNumbers` and `enableFolding`.

A number does not say that it is a duration, so tell the editor which ones are and in which unit:

```dart
JsonTreeOptions(
  // timeoutMs, ttl_seconds, delayHours, ...
  durationFormat: (node) => JsonDurationFormat.ofKey(node.key),
)
```

`referenceFormat` does the same for strings that name another node, as a JSON Pointer or JSONPath. Without it, strings that start with `#/` are references.

For a toolbar of your own, `editor.activeSession` is the pane on screen, whatever its mode: undo, redo, search, replace, and copy work the same in all three. Call `editor.commitEdits()` before you save or copy the document yourself. It finishes what the user is still typing, and returns `false` when that text is not valid.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| Arrow keys | Move across rows in Tree and cells in Table |
| `Right` / `Left` in Tree | Expand or collapse, or move to child or parent |
| `Enter` / `Space` | Toggle the focused collection, or edit the focused cell |
| `F2`, or typing in a Table cell | Edit the value, or replace it |
| `Ctrl`/`Cmd` + `Z` / `Shift` + `Z` | Undo / redo |
| `Ctrl`/`Cmd` + `C` | Copy the focused value or selection |
| `Ctrl`/`Cmd` + `D`, `Delete` | Duplicate or remove the selection, or the focused row in Tree |
| `Alt` + `Up`/`Down` | Move the focused row or the selection |
| `Shift` + `Left`/`Right` | Resize the column of a focused Table header |
| `Ctrl`/`Cmd` + `F`, `F3` / `Shift`+`F3` | Open search, next or previous match |
| `Ctrl`/`Cmd` + `A` | Select all visible rows |
| `Ctrl` + `Space` | Open the suggestions in Code |
| `Tab` / `Shift` + `Tab` in Code | Move lines in or out; `Escape` leaves the editor |
| `Ctrl`/`Cmd` + `Enter` | Apply the code draft |
| `Ctrl`/`Cmd` + `S` | Save, when `onSave` is set |
| `Shift` / `Ctrl`/`Cmd` + click | Select a range or toggle a row |
| `Escape` | Clear search, then selection |
| `Shift` + `F10` / `Menu` | Open the context menu |

## Localization

Pass `strings: JsonEditorStrings(...)`, or register `JsonEditorStringsDelegate` in `MaterialApp.localizationsDelegates`. Right-to-left layouts are supported.

## Pure-Dart core

`package:flutter_json_tree/flutter_json_tree_core.dart` has no Flutter UI dependency:

```dart
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

final document = JsonDocument.fromValue({'users': [{'id': 1, 'name': 'Ada'}]});
final matches = document.queryJsonPath(r'$.users[*].name');
final json = document.encodeNode(matches.single, indent: '  ');
```

## Example and contributing

The [`example/`](example) app is an interactive showcase. Contributor and agent notes are in [AGENTS.md](AGENTS.md).

## License

MIT. See [LICENSE](LICENSE).
