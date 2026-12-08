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
