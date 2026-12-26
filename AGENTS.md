# Contributor & Agent Guidelines for `flutter_json_tree`

Standalone guidance for working in `flutter_json_tree` (`https://github.com/karnadii/flutter_json_tree`). Excluded from pub archives via `.pubignore`.

## Requirements

- Dart `^3.13.0`
- Flutter `>=3.47.0`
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

- `lib/flutter_json_tree.dart` — curated public Flutter + core barrel (`@internal` symbols are not exported).
- `lib/flutter_json_tree_core.dart` — pure-Dart core barrel (`JsonDocument`, `JsonNode`, `JsonTreeFormat`, `JsonPathFormat`, `JsonSearchOptions`, `JsonTextMatch`, `JsonEditorStrings`, `kMaxJsonDepth`, `kMaxJsonNodes`) with zero Flutter widget imports.
- `lib/src/core/` — immutable `JsonNode` / `JsonDocument`, iterative parser (`parseJson`) and encoder (`encodeJsonNode`, `encodeJsonSelection`), JSONPath evaluator (`evaluateJsonPath`), path formatting (`JsonPathFormat`), internal `SearchMatcher`, `JsonTreeFormat`, `JsonSearchOptions`, and plain-text search (`text_search.dart`: exported `JsonTextMatch` type (UTF-16 ranges) plus internal snapshot replace-all/zero-width-safe substitution) shared by Code and Table search.
- `lib/src/controller/` — `JsonDocumentController` (thin public facade), the internal `JsonDocumentCore` it delegates to (the single owner of the document, validated edits, schema diagnostics computed once per change, load identity/content revision, remembered parse limits, and the one shared undo history; no expansion, visible rows, selection, or search state), `JsonTreeSession` (one tree pane's expansion, selection, search, reveal, inline-edit target, and provisional inserts, layered directly over the core document with no separate copy or two-way sync; headless `focusedNode`/`focusedPath`, `encodeFocusedNode`/`copyTargetText`, `filterToMatches`/`setFilterToMatches`, `searchVisible`/`setSearchVisible`, and permission-gated `duplicateSelected`/`removeSelected` delegated to handlers the mounted pane registers), `JsonCodeSession` (private code draft/baseline/revision plus the owning document controller's identity, folds, typing history, cached `isDiverged`, per-pane text search matches as UTF-16 `JsonTextMatch` ranges; read-only getters and intent methods, widget plumbing `@internal`; headless draft actions `apply`/`revert`/`format`/`minify`/`replaceWithDraft` returning `JsonCodeDraftResult`, `replaceCurrent`/`replaceAll`, `copyTargetText`, `canApply`/`isStale`, delegated to handlers the mounted pane registers and unregisters — no-op `notMounted` failures when unmounted), `JsonTableSession` (private array target by id + typed path plus owning-controller identity, sort, per-pane cell search/filter state, row selection by node id, active row, last derived status counts; read-only getters and intent methods, widget plumbing `@internal`; headless `encodeSelectedRows`/`encodeActiveRow`/`copyTargetText`, `replaceCurrent`/`replaceAll`/`duplicateSelectedRows`/`removeSelectedRows` returning `JsonTableEditResult`, `selectAllDisplayedRows`, similarly handler-delegated), `JsonEditorController` (guarded `requestMode`, lazy per-mode sessions, `hasPendingCodeDraft`, borrows its document controller), the internal view-only `JsonTreeEngine` backing each tree session, and decomposed expansion, selection, and search state.
- `lib/src/theme/` — `color_contrast.dart`, `JsonEditorPalette`, `JsonEditorMetrics`, `JsonEditorGuideStyle` (`JsonEditorGuidePattern`, `JsonEditorGuideLayout`), `JsonEditorIcons`, `JsonEditorStyle` (`JsonEditorSelectionIndicator`), `JsonEditorTokenStyles`, and `JsonEditorTheme`.
- `lib/src/l10n/` — `JsonEditorStrings` and `JsonEditorStringsDelegate`.
- `lib/src/widgets/` — `JsonTree`, `JsonCode`, `JsonTable`, `JsonEditor` (the only mode-switching host), `JsonModeToggle`, typed `JsonTreeOptions` / `JsonCodeOptions` / `JsonTableOptions`, the shared `JsonEditorToolbar` (`JsonEditorCommand` / details) and the one `JsonFindBar` used by Tree, Code, and Table search (`JsonTreeSearchBar` is a thin Tree adapter over it), the internal owned-document host, `JsonTreeRow`, `JsonTreeRowData`, `JsonTreeRowActions`, `JsonTreeSelectionBar`, `JsonTreeStatusBar`, context menu, text builders, `json_editor_value_display.dart` (value display builder typedef plus immutable details and display objects), `json_editor_date_time_picker.dart` (internal date/time recognizer, inline calendar-icon value display, and themed picker dialog; `JsonTreeColorPicker` has the hex equivalent), `json_tree_full_value_dialog.dart` (themed full-value dialog), `json_tree_sticky_parents.dart` (sticky ancestor chain computation), and `json_tree_slot_builders.dart` (slot builder typedefs plus immutable details objects for search, selection, status bar, and full-value customization).
- `lib/src/widgets/chrome/` — internal shared chrome primitives (`@internal`, not exported): `JsonEditorButton` / `JsonEditorIconButton` (the shadcn-style button for the toolbar and find bar: xxs–xl sizes, primary/secondary/outline/ghost/destructive variants, accent-tinted toggle state, labels that collapse to icon-only; every bar shares `JsonEditorButtonSize.forBar`) and `JsonEditorMenuButton` (its dropdown form over `JsonEditorMenuAnchor`, used for the toolbar More menu and the find-bar and Table scope/target selects), legacy `JsonEditorChromeButton` is gone: the selection bars, status bars (`JsonEditorStatusBarButton` / `JsonEditorStatusBarSeparator`), notices, dialogs, and cell editors all use `JsonEditorButton` / `JsonEditorIconButton`; bar button size derives from the active `JsonEditorSize` via `JsonEditorButtonSize.forBar` (`stepDown` for in-field and status-bar controls), and custom painted glyphs (replace, replace all) live in `json_editor_glyphs.dart`; the built-in Save button (`onSave` on every pane and `JsonEditor`) lives in `JsonEditorToolbar`, ``JsonEditorNotice` (severity strip with live-region message, trailing actions, dismiss), and `JsonEditorMenuAnchor` / `JsonEditorMenuItem` (the one shared `MenuAnchor` menu for the toolbar More menu, find-bar scope dropdowns, Tree context menu, Table row menu/target picker, and inline value picker, plus `showJsonEditorPositionedMenu` for positioned menus), `JsonEditorStatusBar` (the one bottom status bar shell — Tree breadcrumb via `JsonTreeStatusBar`, Table target/counts, Code caret/validity/lines), and `JsonEditorDialog` (the one dialog scaffold for the overwrite confirmation, full-value dialog, color picker, and modal node editor dialog).
- `lib/src/painters/` — `IndentGuidePainter`, `SelectionHighlightPainter`, and `ScrollbarMatchPainter`.
- `example/` — interactive responsive showcase app.
- `benchmark/` — manual performance benchmark harness.

## Design Invariants

- Keep `JsonNode` and all style/format/metrics/strings/options models `@immutable`; store mutable view state in the sessions (`JsonTreeSession`, `JsonCodeSession`, `JsonTableSession`) and document/mode state in `JsonDocumentController` / `JsonEditorController`. The internal `JsonDocumentCore` is the single document owner (one history, one schema computation per change, a document-change listenable plus a separate metadata listenable); sessions are bound to one document controller for life and update view state incrementally by stable node id, resetting on a new load generation or when a pane restores saved Code/Table state only if the owning controller identity still matches (load generations collide across controllers); a tree session rejects a mismatched document outright. Provisional inserts are session-local previews the core discards before any edit/undo/redo/load (a committing session exempts only itself). Never notify during build.
- Keep `allNodes`, `visibleNodes`, `selectedNodes`, and `visibleMatchIndices` as unmodifiable views.
- Keep widget/render plumbing (`SearchMatcher`, `parseJson`, `encodeJsonNode`, `encodeJsonSelection`, `evaluateJsonPath`, `contrastRatio`, `relativeLuminance`, `subtreeEndIndex`, `revealListenable`, etc.) non-exported or `@internal`.
- Owned constructors (`JsonTree(data: ...)`, `JsonCode`, `JsonTable`, `JsonEditor`) parse synchronously on frame 1 (when `parseInIsolate` is `false`) and create/load/dispose their own controllers; `.controlled` constructors never load or dispose caller-supplied controllers or sessions. `JsonEditorController` disposes its sessions but never its borrowed document controller (dispose editor before document).
- Only `JsonEditor` switches modes, always through `JsonEditorController.requestMode` (guarded; no writable mode property). Mount only the active pane's renderer; standalone panes must not initialize other modes' sessions.
- Stack every pane's bars in one order — toolbar, find bar, notice strip, content, docked selection bar, footer/status — and render bar buttons/notices/menus only through the `lib/src/widgets/chrome/` primitives. Each built-in bar is optional via direct widget parameters `showToolbar` / `showSearchBar` / `showSelectionBar` / `showStatusBar` (all default `true`; Code has no selection bar) with matching `(context, details, defaultWidget)` builder slots, and hiding a bar never disables its shortcuts or session updates. The package must not depend on `ScaffoldMessenger`/`SnackBar` (rejections use the notice strip); toolbar labels never ellipsize (labeled → icon-only → trailing More menu, with Apply and its secondary action pinned).
- Suppressing a bar must leave an accessible route to commit or discard an active draft: Code keeps `Ctrl`/`Cmd`+`Enter` (Apply) plus a compact Revert/Apply commit strip when `showToolbar` is false and the draft diverges (Code discards via `JsonEditorStrings.revert`; Tree/Table edits end, so they use Cancel); Table/Tree cell and inline editors own their Apply/Cancel (or Enter/Escape) without the toolbar. The Table toolbar Copy targets the selected rows or the active displayed row (labeled by target, disabled with no target), never a document-order fallback.
- Never call `notifyListeners()` synchronously during `initState` or `didChangeDependencies` / `build`.
- Keep scrolling virtualized in every pane: Code, read-only or not, mounts its `TextField` only over a bounded window of lines around the caret (`_kWindowLines`) inside `JsonEditorViewport`'s window sliver, synced two-way with the full draft buffer; never attach the whole draft to one field. Avoid per-row/per-cell `InkWell`, `LayoutBuilder`, or redundant `Focus`/`Semantics` layers in Tree rows and Table cells. Check `example/integration_test/scroll_perf_test.dart` (`flutter drive --profile -d macos --driver=test_driver/perf_driver.dart --target=integration_test/scroll_perf_test.dart`) after row/cell changes.
- Numbers keep their source text. Display, search, copy, encode, and compare them through `JsonNode.exactValue` (or the public `numberText`), and decode text with `decodeJson`, never `jsonDecode`. `JsonNode.value` is only the nearest `num` for callers who want arithmetic.
- Keep parser, encoder, and tree traversals iterative (no recursion proportional to JSON depth).
- Route all user-visible labels and semantic announcements through `JsonEditorStrings`.
- Keep all public members documented (`public_member_api_docs: true`, `comment_references: true`) and verify zero warnings with `dart doc --dry-run`.
- Preserve RTL layout, text scaling, keyboard navigation, focus rings, and screen-reader semantics on every UI change.

## Commit Rules

Keep commit messages standard and concise without AI attribution, `Co-authored-by` footers, or tool signatures.
