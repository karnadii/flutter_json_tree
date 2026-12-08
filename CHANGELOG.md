## Unreleased

### Breaking changes

- Removed `JsonTree.headerBuilder`, `JsonTree.searchBar`, and the old `JsonTreeHeaderBuilder`, `JsonTreeSelectionBarBuilder`, and `JsonTreeFooterBuilder` typedefs.
- `JsonTree.selectionBarBuilder` and `JsonTree.footerBuilder` now use slot builders that receive a details object and the default widget.
- Slot visibility is uniform: `showSearchBar`, `showSelectionBar`, and `showFooter` decide whether a slot is shown; builders no longer force a slot visible.
- `JsonTree.footerBuilder` now requires `showFooter: true`; previously it rendered regardless.

### Additions

- `searchBarBuilder`, `noMatchesBuilder`, `JsonTreeSearchBarDetails`, `JsonTreeSelectionBarDetails`, `JsonTreeFooterDetails`, and `JsonTreeNoMatchesBuilder`.
- `JsonTree.rowActionsVisibility` with `JsonTreeRowActionsVisibility.hoverOrFocus` / `JsonTreeRowActionsVisibility.always`, and `JsonTree.selectOnRowTap`.
- `trailing` on `JsonTreeSearchBar`, `JsonTreeSelectionBar`, and `JsonTreeFooter`; `narrowLayoutBreakpoint` on the two bars.
- `JsonTreeIcons.clearSelection`.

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
