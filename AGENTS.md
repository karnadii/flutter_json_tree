# Contributor & Agent Guidelines for `flutter_json_tree`

Standalone guidance for working in `flutter_json_tree` (`https://github.com/karnadii/flutter_json_tree`). Excluded from pub archives via `.pubignore`.

## Requirements

- Dart `^3.14.0`
- Flutter `>=3.50.0`
- Widgets rely on `package:material_ui/material_ui.dart` (`MaterialApp` or `MaterialLocalizations`, `Directionality`, and `Theme` ancestors).

## Verification Commands

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos lib test benchmark
flutter test
flutter test benchmark/json_tree_benchmark_test.dart
dart doc --dry-run
dart pub publish --dry-run

cd example
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test
flutter build web --release --wasm --base-href /flutter_json_tree/
```

## Architecture

- `lib/flutter_json_tree.dart` — curated public Flutter + core barrel (`JsonTreeMenuEntry` stays hidden; `@internal` symbols are not exported).
- `lib/flutter_json_tree_core.dart` — pure-Dart core barrel (`JsonDocument`, `JsonNode`, `JsonTreeFormat`, `JsonTreePathFormat`, `JsonTreeSearchOptions`, `JsonTreeStrings`, `kMaxJsonDepth`, `kMaxJsonNodes`) with zero Flutter widget imports.
- `lib/src/core/` — immutable `JsonNode` / `JsonDocument`, iterative parser (`parseJson`) and encoder (`encodeJsonNode`, `encodeJsonSelection`), JSONPath evaluator (`evaluateJsonPath`), path formatting (`JsonTreePathFormat`), internal `SearchMatcher`, `JsonTreeFormat`, and `JsonTreeSearchOptions`.
- `lib/src/controller/` — `JsonTreeController` and decomposed expansion, selection, and search state.
- `lib/src/theme/` — `color_contrast.dart`, `JsonTreePalette`, `JsonTreeMetrics`, `JsonTreeGuideStyle` (`JsonTreeGuidePattern`, `JsonTreeGuideLayout`), `JsonTreeIcons`, `JsonTreeStyle` (`JsonTreeSelectionIndicator`), `JsonTreeTokenStyles`, and `JsonTreeTheme`.
- `lib/src/l10n/` — `JsonTreeStrings` and `JsonTreeStringsDelegate`.
- `lib/src/widgets/` — `JsonTree`, `JsonTreeRow`, `JsonTreeRowData`, `JsonTreeRowActions`, `JsonTreeSearchBar`, `JsonTreeSelectionBar`, `JsonTreeFooter`, context-menu entry, text builders, `json_tree_value_display.dart` (value display builder typedef plus immutable details and display objects), `json_tree_full_value_dialog.dart` (themed full-value dialog), `json_tree_sticky_parents.dart` (sticky ancestor chain computation), and `json_tree_slot_builders.dart` (slot builder typedefs plus immutable details objects for search, selection, footer, and full-value customization).
- `lib/src/painters/` — `IndentGuidePainter`, `SelectionHighlightPainter`, and `ScrollbarMatchPainter`.
- `example/` — interactive responsive showcase app.
- `benchmark/` — manual performance benchmark harness.

## Design Invariants

- Keep `JsonNode` and all style/format/metrics/strings models `@immutable`; store mutable view state in `JsonTreeController`.
- Keep `allNodes`, `visibleNodes`, `selectedNodes`, and `visibleMatchIndices` as unmodifiable views.
- Keep widget/render plumbing (`SearchMatcher`, `parseJson`, `encodeJsonNode`, `encodeJsonSelection`, `evaluateJsonPath`, `contrastRatio`, `relativeLuminance`, `subtreeEndIndex`, `revealListenable`, etc.) non-exported or `@internal`.
- `JsonTree(data: ...)` parses synchronously on frame 1 (when `parseInIsolate` is `false`), creates, loads, and disposes its own controller; `JsonTree.controlled(controller: ...)` never loads or disposes the caller's controller.
- Never call `notifyListeners()` synchronously during `initState` or `didChangeDependencies` / `build`.
- Keep parser, encoder, and tree traversals iterative (no recursion proportional to JSON depth).
- Route all user-visible labels and semantic announcements through `JsonTreeStrings`.
- Keep all public members documented (`public_member_api_docs: true`, `comment_references: true`) and verify zero warnings with `dart doc --dry-run`.
- Preserve RTL layout, text scaling, keyboard navigation, focus rings, and screen-reader semantics on every UI change.

## Commit Rules

Keep commit messages standard and concise without AI attribution, `Co-authored-by` footers, or tool signatures.
