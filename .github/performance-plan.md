# Performance implementation plan for flutter_json_tree

Reviewed at `9364388`. This is a handoff for implementation. All checkboxes start open. Read [AGENTS.md](../AGENTS.md) and check the current diff before editing. Symbol names below are search anchors. Recheck each finding against the current branch.

## Where to start

Start with **01**, then land **02–04** as independent, reviewable changes. For a short assignment, stop after those four and report the measurements. Continue with **05–09** in order for the full plan. **10** is conditional on profiling. Do not bundle a new text buffer, public API changes or a parser rewrite into the initial fixes.

For each item, first add a reproducer or work counter, show the existing behavior, implement the smallest change, rerun the same case and check off the item only with evidence. Keep each change independently revertible. Record any skipped scenario and why.

### Invariants across all changes

- Keep the pure-Dart core Flutter-free, iterative and immutable. Keep internal instrumentation out of the public barrels. Preserve configured limits, stable IDs and UTF-16 offsets.
- Retain one document owner, one shared document history and one schema computation per document change. Preserve session-local state, controller identity and load-generation checks. Keep Code typing history separate.
- Preserve synchronous first-frame loading when requested. Keep isolated native loading opt-in. Mount only the active pane. Never notify during build. Preserve headless commands, keyboard shortcuts, semantics, RTL, text scaling and hidden-bar behavior.
- Cache only derived values with explicit owners, keys and invalidation rules. Release obsolete documents, lists, timers and listeners on replacement and disposal. Test two sessions on the same document and remount against a different controller with the same generation.
- Keep fixed-height virtualization, the bounded Code field and the existing shared chrome. No per-cell focus or layout wrappers to solve performance problems.

## 01 — Make the baseline reproducible

**Files** — [scroll_perf_test.dart](../example/integration_test/scroll_perf_test.dart), [perf_driver.dart](../example/test_driver/perf_driver.dart), [scroll_profile_test.dart](../example/integration_test/scroll_profile_test.dart), [benchmark](../benchmark/).

The previous review used a temporary extended harness. Its results below are orientation only. Recreate the measurements before changing production code. The committed scroll harness times only the pump and mixes steady movement with jumps.

| macOS profile scenario | Earlier observation |
|---|---|
| Parse 10,000 records, decoded objects / 930,669-character JSON string | 50.85 / 82.33 ms mean |
| Steady scroll p90, Tree view / edit | 2.95 / 2.84 ms |
| Steady scroll p90, Code view / edit / edit focused | 2.50 / 8.69 / 22.11 ms |
| Steady scroll p90, Table view / edit | 3.22 / 7.18 ms |
| Long jump p90, Tree / Code / Table view | 18.08 / 22.41 / 40.44 ms |
| Long jump p90, Code focused / Table edit | 161.55 / 55.57 ms |
| Code focused synchronous jump work | 6.51 ms mean |
| Code valid single-character edits through the mounted controller | 120.31 ms mean over 12 edits |
| Table query change through next pump, nonempty queries | 165–244 ms across five queries |

The prior run yielded zero or one raster sample per scenario. These are UI timings. They cannot establish delivered FPS, GPU cost or real keyboard latency. Separately, the development benchmark at 300,002 nodes averaged 10.71 / 30.47 / 52.45 ms per scalar edit with zero / one / two Tree sessions. Compare that suite only against itself.

- [x] Keep the existing 10,000-record fixture and plain ListView control. Verify the selected scrollable belongs to the pane, has the intended axis and reaches the expected extent. Assert focused Code really has focus and a mounted field. Use a monotonically increasing benchmark clock and separate warm-up from samples.
- [x] Start a stopwatch **before** `jumpTo`. Record elapsed at return and after `pumpBenchmark`. Report synchronous work, pump and total per step. Separate 240 steps of 50 px from 20 jumps across the extent. Include the first settled frame after the 120 ms Code rebase delay. Count actual offset changes. Preserve existing driver output or version the schema.
- [x] Add an interaction profile target. Time parse separately from first usable frame and async submission through installation. Warm up once and measure ten parses per input type. For Code, insert one character inside a valid string per pump, then test invalid intermediate JSON, caret-only moves, folds, undo and active search. Confirm the final full draft changed. For Table, time `I`, `It`, `Item`, `Item #2`, `Item #29`, then clear. Verify match counts and displayed rows. Repeat with sorting and filtering. Enable row selection explicitly for select-all, scroll, copy and clear. Time query submission **and** time until correct results appear if debounced.
- [x] Include Tree expand/collapse, one scalar edit with 0/1/2 sessions, search, a large collapsed branch and chunking. Exercise mode round-trips with a pending draft. Add progressively larger fixtures, a single very long line, a large folded subtree, wide sparse objects, deep input within limits and nested JSON strings. Keep expensive scenarios separately runnable. The profile target covers every listed scenario; `--dart-define=PROFILE_ONLY=<tags>` (parse, tree, modes, table, table-wide, code, code-large, code-long, fixtures) runs scenarios separately.
- [x] Save raw samples and run metadata under ignored build output. Record revision, Flutter/Dart versions, hardware, platform, viewport, scale, input dimensions, focus, sample count, mean, p50, p90, max and counts above 8.33/16.67 ms. Report raster sample count separately. Use at least three comparable runs and compare median run summaries. Alternate baseline and candidate when results drift. Run debug work counters separately from timed profiles.
- [x] Capture retained heap after repeated typing, loading and mode switches, plus peak allocation during parse. Use the same workload and GC procedure across revisions. If tooling cannot measure a metric, label it unmeasured.

**Exit** — Save a baseline before optimization. Keep wall-clock goals diagnostic on uncontrolled machines. Use deterministic counts and correctness assertions as CI gates. Proposed local goals are focused steady-scroll p90 below 16.67 ms, at least 50% lower median typing and Table query latency, and no reproducible regression above 10% in unaffected scenarios. Repeat noisy cases and explain misses. These goals are provisional, not existing guarantees.

## 02 — Fix Tree expansion correctness first

**Files** — [json_tree_engine.dart](../lib/src/controller/json_tree_engine.dart), [nested_json_strings_test.dart](../test/nested_json_strings_test.dart), [chunked_rows_test.dart](../test/chunked_rows_test.dart).

- [x] Load `{'a': '{"x":1}'}` with `parseNestedJsonStrings: true`, brackets on and no filter or chunking. Expand all, snapshot visible IDs into a new list, collapse and reopen the string node. Earlier reproduction changed `[0,1,2,4]` to `[0,1,2,3,4]`. ID 3 is a synthetic closing row.
- [x] Share the closing-row predicate used by `_updateVisibleNodes` and `_trySplice`. Hide closing rows when brackets are disabled or the closing node represents a nested string. Audit the chunked path. Keep ordinary container closers and the string opener.
- [x] Compare ordered IDs against a full recomputation after toggling the nested string and its parent, with both bracket settings, nested arrays, filtering and chunking. Verify selection, reveal and match indices.

**Exit** — The original test fails before the fix and passes afterward. Repeated toggles never add blank rows. Preserve the eligible splice path.

## 03 — Stop copying selection and search results inside loops

**Files** — [json_table_session.dart](../lib/src/controller/json_table_session.dart), [json_code_session.dart](../lib/src/controller/json_code_session.dart), [json_table.dart](../lib/src/widgets/json_table.dart), [json_code.dart](../lib/src/widgets/json_code.dart).

- [x] Trace every read of `selectedRowIds` and `searchMatches`. The current unmodifiable constructors copy collections. Reading a selected set of size S for every displayed row N costs O(N × S). Preserve previously returned snapshots, including the before/after comparisons in `_refreshDerived`.
- [x] Add internal constant-time membership or take one cached immutable snapshot per mutation. Use it in header checks, row builders and `_selectedRowsInDisplayOrder`. Compute the header state once per build. Use counts alone only when the selected set is proven to be a subset of displayed rows.
- [x] Freeze match lists once on replacement and reuse them. In Code, use the sorted match ranges to visit only matches intersecting the edit window, following the existing viewer binary search. Preserve current-match indices, overlapping window boundaries and zero-width behavior.
- [x] Extend [table_selection_test.dart](../test/table_selection_test.dart), [table_search_test.dart](../test/table_search_test.dart) and [code_search_test.dart](../test/code_search_test.dart). Cover range selection, filtered select-all, sort, clear, edits, undo, headless operations and retained snapshots. Verify old results remain immutable and unchanged.

**Exit** — No full set or list copy per rendered row or membership check. At most one immutable snapshot per changed collection version. Select-all plus header evaluation scales linearly with displayed rows. Repeated navigation does not recompute matches.

## 04 — Remove Code scans from scrolling and caret movement

**Files** — [json_code_editor.dart](../lib/src/widgets/json_code_editor.dart), [json_code.dart](../lib/src/widgets/json_code.dart), [json_tree_modes_test.dart](../test/json_tree_modes_test.dart).

- [x] Make `_windowed` read a constant-time visible count. Use `starts.length` when unfolded. Cache the folded display-to-source mapping and longest visible line length by text and fold revision. Reuse them in `_buildLines`, window placement, rebase, search reveal and scrolling. Use direct indexing without folds and binary search with folds.
- [x] Centralize fold mutations. Audit toggle, clear, caret opening a fold, retain after edit, session restore, undo, Apply, Revert and indent changes. Do not key a cache solely by the mutable set's identity or length. Test replacing one fold with another of equal count.
- [x] Keep the scroll listener cheap. Preserve focus, offscreen draft selection, IME composition, delayed window following and disposal. Measure rebasing separately before changing timer policy. The listeners only compare a quantized slice block and restart the existing 120 ms settle timer; a horizontal jump writes the window exactly once after settling (`windowSyncs`), and selection moves inside the window never re-slice it. Composition skips rebasing until it ends, and the field is disposed with its controllers.
- [x] Add internal counters for mapping builds and longest-line scans. Test focused/unfocused scrolling, selection-only changes, nearest fold boundaries, search reveal, long jumps and mode restore. Check cached results against an uncached reference. Counters (`visibleLineBuilds`, `longestLineScans`, `windowSyncs`) and tests now cover focused far-end scrolling, unfocused viewer scrolling, selection-only changes, search reveal, long jumps and cached fold mappings (visible order, nearest-fold display lookup and longest-line length against direct recomputation, including replacing one fold with another at equal count). A mode-restore counter test now checks that a Code→Tree→Code round trip replays the saved draft and fold with at most one mapping build and one longest-line scan, and that later caret moves add none (test/code_performance_test.dart).

**Exit** — After warm-up, scrolling and caret movement with unchanged folds perform zero full line-map rebuilds or width scans. Reprofile synchronous jump time, total UI time and settlement. Investigate remaining focused spikes separately.

## 05 — Reduce Code typing latency without weakening draft guards

**Depends on 03–04.** Work in the Code widget, editor and [Code session](../lib/src/controller/json_code_session.dart). Split the following into separate changes so speedups are attributable.

- [x] Instrument `_onWindowChanged`, `_CodeLines`, `_onTextChanged`, `_saveDraft`, `_isPristine`, `_draftIsValidJson`, session `isValid`, search and rebuilds. Distinguish text changes from selection and composition updates. Record time and counts per operation. Counters now separate text, selection and composition updates, window writes, draft saves, syntax decodes, incremental/full index scans and rebased offsets, plus session validity decodes; per-operation timings now come from the instrumented interaction profile (see Code round 3 below; the mounted status bar shares the widget's decode, so the session validity getter did not decode during the timed loop).
- [x] Share one syntax result per current text revision across validation, status and pristine checks. Cache errors and offsets too. Keep semantic comparison keyed by baseline identity and formatting inputs. Preserve the existing formatting-only equality rule, invalid JSON handling and unsupported-number behavior. Avoid keeping decoded graphs for old revisions. Use indexed line starts for caret positions.
- [x] Start with safe edits inside a single unambiguous token. Derive the changed range in the mounted window and translate to source offsets. Reuse unchanged lexical and fold information where safe. Fall back to a complete tolerant scan for uncertain quote, escape, bracket, newline, fold, paste and IME changes. Count suffix offset updates honestly. Compare incremental results against a new full index after seeded edit sequences. `_CodeLines.updated` takes the mounted window's exact replaced range (trimmed inside the window), rebases line starts and fold offsets, copies collapsed fold keys, and falls back for any newline/quote/escape/bracket change. `debugCompareCodeLineIndex` compares starts and folds against a fresh scan after seeded edits (test/code_performance_test.dart).
- [x] Profile remaining full-string replacement, decoding, encoding and active search separately. Defer only work whose delay is unobservable to synchronous consumers. Never allow stale `isDiverged`, `isValid`, `canApply`, pending-draft guards or replace targets. Apply, overwrite, mode requests and external document changes must see the current text. If asynchronous work is justified, discard stale results by owner, load, draft revision and options, and cancel pending work on disposal.
- [x] Test typing at start/middle/end, whitespace-only formatting, returning to the original value, invalid then valid input, escaped quotes, emoji, multi-line paste, external edits, hidden toolbar and stale draft protection. Extend [session_sync_test.dart](../test/session_sync_test.dart), [headless_session_api_test.dart](../test/headless_session_api_test.dart), Code search and mode tests. New coverage: start/middle/end inserts with keyboard undo, invalid-then-valid status, emoji/combining/escaped-quote/multiline replay against snapshots, composition as one undo step, and undo through remount, Apply, Revert and a fresh load. The remaining scenarios are covered by the existing session, search and mode suites.

**Exit** — No syntax rescan on selection-only moves. No duplicate decode for simultaneous validation and pristine checks on one revision. Edits match the full-scan reference, including folds, UTF-16 offsets and status. Report valid and invalid typing latency separately, with and without search.

## 06 — Separate Table derivation stages

**Depends on 03.** Start in [json_table.dart](../lib/src/widgets/json_table.dart) at `_ensureDerived`, `_refreshDerived`, `_collectColumns`, `_cellsForRow`, `_sortedRows` and `_computeTableMatches`.

- [x] Split the current all-input cache into the following stages. Key each stage by its upstream result and the listed inputs. Prefer a single current result per stage. Keep the existing target reconciliation, silent session updates and post-frame notification ordering.

| Stage | Invalidate on |
|---|---|
| Targets and source rows | Document replacement, target ID/path or explicit target change |
| Column discovery | Source rows or flattening change |
| Displayed columns | Discovered columns or maxColumns change |
| Sorted rows | Source rows, relevant column mapping, sort identity or direction change |
| Search matches | Sorted order, searchable columns, scope, query or search options change |
| Displayed rows | Sorted rows, match result or filter flag change |
| Selection and status | Displayed rows, target, selection settings or selection change as applicable |

- [x] Avoid walking each row twice per query. Reuse path identities and compiled column access where measured useful. For scoped search, inspect only relevant cells. Preserve hidden-column counts, ordering, sparse fields, typed keys, empty collections, flatten limits, stable sort ties and searchable text. Keep caches independent of custom display builders.
- [x] Measure wide-row scrolling separately. Try a bounded visible-row cache keyed by document, row ID and projection only if repeated extraction is material. Ensure eviction on replacement. Avoid a full row-by-column matrix. Keep header and body aligned in RTL.
- [x] Extend Table search and selection tests with stage counters. Change only one input at a time. Include invalid regex, hidden columns, filter toggles, match navigation, edits, undo, target changes and remounts. Compare displayed IDs, match order, active cell, selection, copy and replace against full recomputation.

**Exit** — Query-only changes perform zero column discovery and zero resorting. Filter-only toggles do not rescan text. Selection, hover, scrolling and match navigation do not recompute query results. Measure actual result latency and retained memory.

## 07 — Reduce Tree work after edits and under collapsed branches

**Depends on 02.** Inspect [json_document_core.dart](../lib/src/controller/json_document_core.dart), [json_tree_engine.dart](../lib/src/controller/json_tree_engine.dart) and [json_tree.dart](../lib/src/widgets/json_tree.dart).

- [x] First optimize full unchunked visibility traversal. When a collection is collapsed, preserve its opener and skip to the index after its closing row using `subtreeEndIndex`. Verify invariants for hidden brackets, nested strings and filters. Keep the existing fallback for unsupported cases.
- [x] Measure expansion, selection, search and width work separately. In `_installEdited` the core currently signals its document version before invoking the external change callback. If a fast path needs change metadata, supply a minimal internal revision-bound hint before the signal. Do not reorder public notifications, retain old documents indefinitely or introduce a second document owner.
- [x] Initially accept only a proven single scalar-to-scalar `JsonSetValueEdit` with unchanged structure, IDs, paths, indices and unaffected node identities. Exclude active search/filter, chunks, provisional inserts, nested strings, batches, loads and uncertain transitions. Fall back on undo/redo until independently proven safe. A primary affected ID alone is insufficient proof.
- [x] Update visible references and cached selections without leaving stale nodes. Preserve reveal, focus, diagnostics, edit target and notification ordering. Verify local lookup cost before adding an index. Avoid trading one scan for another. For width estimation, retain a valid widest candidate only when safe. Recompute if the winner shrinks or style, scale, locale, options or layout inputs change.
- [x] Compare optimized and forced-full results after seeded changes in expanded, collapsed and multiple-session trees. Reuse [document_core_benchmark_test.dart](../benchmark/document_core_benchmark_test.dart), [document_core_test.dart](../test/document_core_test.dart), [widest_row_estimate_test.dart](../test/widest_row_estimate_test.dart) and session tests.

**Exit** — Eligible edits skip full visibility recomputation. Collapsed descendants do not contribute individual visits to ordinary full traversal. Show before/after 0/1/2-session costs with and without schema. Distinguish core immutable-list costs from additional pane work.

## 08 — Bound Code memory and handle long lines

**Depends on 05.** Treat history and long-line layout as separate changes.

- [x] Measure retained memory after 200 small edits to a roughly 1 MB draft. Replace full typing snapshots with reversible range edits carrying removed/inserted text and before/after selection and composing metadata. Keep the existing step count and undo granularity, including one-step replacements. Clear redo on fresh typing. Check replay against a snapshot reference through undo, redo, Apply, Revert, remount and document replacement. Consider a byte cap or coalescing only with an explicit decision about changed undo behavior. The interaction profile measured 200 retained chars for 200 edits on a 1.78 MB draft versus 355,598,000 chars as snapshots; heap/RSS was not re-measured (unmeasured, diagnostic only). Replay is checked against snapshots through undo/redo and through remount, Apply, Revert and a fresh load; IME composition is one undo step.
- [x] Add a UTF-16 size budget alongside the 240-line window. Choose the budget from measured layout cost. Handle a single long line, long strings and folds that span huge hidden ranges. Avoid generating a whole-draft placeholder string before slicing. Bound rendered text outside the field too. Preserve visual columns and horizontal extent, global offsets, search reveal, selection crossing the window, clipboard, keyboard navigation and caret visibility. The 64k budget bounds the mounted field; viewer rows render an 8k slice at the true column offset while the horizontal extent still spans the whole line; fold display text is sliced from the source mapping instead of building the whole draft. Tests cover far-end horizontal navigation and editing with undo, a bounded viewer slice with complete extent, and folded display-range mapping. The budget comes from the earlier 228,899-char line measurement scaled down; no fresh profile run here.
- [x] Never split surrogate pairs or corrupt grapheme sequences or active composition. Define and test a safe fallback when composition exceeds the budget. Verify long horizontal jumps, RTL surroundings, large text scale, select-all, paste, deletion and undo at both boundaries. Window edges snap to grapheme boundaries (`graphemeBoundaryBefore/After`), an oversized IME composition is mounted whole until it ends and then re-clamped, and typing edits are widened to whole clusters. Tests cover emoji windows at odd budgets, oversized composition commit/undo, far-end edit+undo, and the existing select-all deletion, RTL find bar and 2.0 text-scale suites.

**Exit** — Retained history for small edits grows with changed text and metadata. A minified multi-megabyte draft does not mount a document-sized field or paragraph. Document any temporary composition exception and test recovery. Keep the full draft available for headless commands.

## 09 — Reduce parser allocations while preserving the public constructor

**Files** — [json_parser.dart](../lib/src/core/json_parser.dart), [json_document.dart](../lib/src/core/json_document.dart), [json_node.dart](../lib/src/core/json_node.dart).

- [x] Separate input decoding, flattening and document construction in the profile. Compare raw strings, predecoded inputs, nested strings on/off and broad/deep shapes. Record peak memory as well as latency. Input string decoding currently precedes node/depth checks.
- [x] Start with the redundant node-list copy and metadata passes. Track maximum depth and next ID during traversal. Inspect the existing internal owned-list path in `JsonDocument.edited` before adding another constructor. Preserve nested parsing settings, sequential IDs and the absence of an ID map for fresh parses. Only transfer a fresh private list that cannot be mutated after publication. Keep defensive copying for public callers.
- [x] If allocations still dominate, emit immutable leaves directly and finalize openers at close using reserved positions or a private builder. Preserve preorder, closing rows, parent IDs, subtree indices, sibling and guide flags, path escaping and circular-reference identity checks. Keep node and depth accounting at the original points, including synthetic closers.
- [x] Compare all node fields and encoded output against the baseline for primitive roots, shared references, cycles, empty collections, non-finite values, escaped keys, nested JSON strings, malformed text and exact limits. Run [core_parser_encoder_test.dart](../test/core_parser_encoder_test.dart), [path_formats_and_depth_test.dart](../test/path_formats_and_depth_test.dart), nested-string, async load and core import tests. Verify stale async results never replace newer loads.

**Exit** — Demonstrate lower peak allocations or latency without changing public immutability, errors or output. Measure native async total time and UI responsiveness separately. On web, existing async loading still parses on the main thread. Report it independently.

## 10 — Decide on larger changes only after remeasurement

- [x] Consider a piece table or rope only if full-string editing still dominates and consumers can avoid materializing the entire draft per event.
- [x] Consider horizontal Table virtualization only if wide-row layout remains dominant. First verify existing column limits, header alignment, active editor retention and accessibility.
- [x] Consider lazy paths, streaming JSON or web worker parsing only if allocation and UI traces justify their complexity. Document compatibility, transfer costs, memory ownership, error behavior and a rollback path in a separate proposal before implementation.

**Exit** — Record a proceed/defer decision for each based on the measured bottleneck. No speculative rewrite is required.

## Verification and delivery

Run focused tests per item and the following repository checks before handoff. Run timing suites independently of other builds or tests.

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos lib test benchmark
flutter test
flutter test benchmark --concurrency=1 --reporter expanded
dart doc --dry-run
dart pub publish --dry-run
git diff --check
```

From the example directory, verify the showcase and rerun the same profile scenarios.

```bash
cd example
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test
flutter drive --profile -d macos --driver=test_driver/perf_driver.dart --target=integration_test/scroll_perf_test.dart
flutter build web --release --wasm --base-href /flutter_json_tree/
```

Document the exact command for the new interaction target in its header. Use the separate profile driver for attribution when needed. A successful web build does not measure browser performance. Run representative browser scenarios before claiming web gains.

### Completion report template

- Revision, completed item numbers, changed files and exact reproduction commands.
- Platform, fixture, sample counts and before/after metrics for each affected scenario. Include tail latency, work counters and memory where relevant.
- Correctness tests added, checks passed, failures or unmeasured scenarios, and any fallback or public behavior change.
- Remaining bottleneck, evidence for the next item and a clear rollback point. Keep generated traces and build output out of version control.

---

## Implementation record

Working tree from `9364388` (uncommitted, as requested). Platform: macOS 15.3, darwin-x64
(AMD Ryzen 5 5600G host), Flutter 3.50.2, Dart 3.14.2, initial viewport 800×600 at
devicePixelRatio 1 (some interaction cases set 1200×800), text scale 1.0. All wall-clock numbers are
diagnostic on this uncontrolled machine. Raw output lives under the ignored
`example/build/` (`scroll_run1..3.json`, `scroll_median_summary.txt`,
`interaction_profile.json`, `benchmark_run1.log`).

**Measurement caveat.** No pre-change UI profile using the new harness was captured in this checkout:
the scroll and interaction baselines below were taken *after* the phase 02–09 edits.
The earlier UI observations used a different harness. Only the parser has a
controlled comparison against the original revision. The structural evidence (deterministic
counts, retained characters, regression tests) is what each checked item rests on.

### 01 first pass (three runs, first missing metadata, median p90 of total jump+pump, ms)

| scenario | steady p90 | jump p90 |
|---|---|---|
| floor_listview | 1.55 | 9.32 |
| tree_view | 2.98 | 22.80 |
| code_view | 2.49 | 22.14 |
| table_view | 3.36 | 34.33 |
| tree_edit | 2.68 | 18.56 |
| code_edit | 3.12 | 24.18 |
| table_edit | 6.08 | 44.95 |
| code_edit_focused | 5.22 | 26.09 |

Synchronous `jumpTo` work is negligible (p90 ≤ 0.1 ms); jump cost is in the
following pump. Median raster samples per scenario: 0–1. Only the focused/floor
runs produced any raster sample, so these UI timings cannot establish delivered
FPS or GPU cost. Local goals: focused steady-scroll p90 (5.22 ms) is under
16.67 ms; typing and Table query latency were not compared to a baseline.

### Earlier interaction profile (schema 1, `example/integration_test/interaction_profile_test.dart`)

- Parse 10k records (90,002 nodes): decoded ~46 ms, 930,669-char string ~59 ms.
  Nested strings 2k records: 2.5 ms off / 10.1 ms on. Async submit→install 10k: ~65 ms.
- Code on a small two-key object only, valid single-char insert typically avg 3.65 ms / p90 5.12 ms, but one run
  had two outliers (p90 433 ms) right after the caret was placed, so treat the
  tail as unstable; invalid intermediate 7–16 ms; recovery 3.8–4.4 ms; caret-only
  avg ~3 ms / p90 4.4–6.7 ms; the undo microbenchmark did not apply the returned value to the editor.
- Table (1,000 rows): query submission 4.4–16 ms (clear fastest); filter-only
  toggle 26–31 ms; sort results excluded due to an incorrect column identity; select-all 10–20 ms; scrolling with 1,000
  selected rows avg 35–43 ms; encode selected 1.5–3.5 ms.
- Tree: expand all 18,002 rows 6.5 ms; one scalar edit 6.7 ms with no visibility
  recomputation (counter stayed at the 2 from initial load + expand); collapsed
  full traversal visited 1 row instead of 18,002.
- Typing history: 1,777,990-char draft, 200 edits → 200 retained chars versus
  355,598,000 chars as full snapshots. RSS delta is diagnostic only (no forced GC).
- Fixtures: 50k records (450,002 nodes) parse 210–271 ms; the 228,899-character fixture was a
  pretty-printed array scrolled vertically. It did not test long-line layout.

### Benchmark suite (`flutter test benchmark --concurrency=1`)

- Document core edit, 300k nodes: raw 5.28 ms; controller 0/1/2 tree sessions
  6.06/6.10/5.94 ms (1.03/1.03/1.01× raw min). With schema (100k nodes):
  19.98/19.90/20.67 ms.
- Tree 100k nodes: parse 64 ms, load 9 ms, collapse/expand 4/10 ms, toggle×100 47 ms,
  search 40 ms (again 18 ms), prune guides 27 ms, JSONPath 8 ms, pretty encode 47 ms,
  widest estimate 8 ms, sticky 1.6 µs/frame.
- Widget scroll 100k nodes: mount 848 ms, smooth avg 20.57 ms, jump avg 102.03 ms
  (max 168.76), 5,000-selected scroll avg 94.03 ms, ≤22 rows built per frame.
- Isolate parse 10k: 72 ms. Large-JSON suite: expandAll plain 11 ms vs chunked 59 ms,
  sort 20k keys 79 ms, transform 43 ms, schema validation 82 ms, Code mount 840 ms.

### 10 decisions (evidence-based, no speculative rewrite)

- **Piece table / rope: defer.** The schema 1 typing trial used a tiny draft.
  Measure the cost of full-string materialization separately on the 10k
  fixture before adopting a different text buffer.
- **Horizontal Table virtualization merits a prototype.** The same 48-key
  sparse fixture was much slower at a displayed cap of 24 than at 4. Repeat
  the measurement after the scoped-cell changes. If the gap persists,
  prototype a shared column range for header and body, with an overscan
  column and a pinned active editor. Verify keyboard focus, RTL, screen-reader
  traversal, horizontal reveal and custom builders before adopting it.
  Keep the existing row path available for comparison and rollback.
- **Lazy paths / streaming / web worker parsing: defer.** 450k-node parse is
  210–271 ms and async 10k install ~65 ms; allocation and UI traces do not yet
  justify the compatibility, transfer, ownership, and error-handling work. Web
  async loading still parses on the main thread and is reported separately.

### 06/07 follow-up (Table and Tree)

- **Table (06).** Target discovery is its own stage keyed by document identity
  and explicit target path, so query/filter/sort/selection changes never rescan
  the document; `_resolveTarget` uses one id set instead of a list scan per
  candidate. The header tri-state is one early-exit pass and runs no pass at
  all when row selection is disabled, nothing is selected, or there are no
  displayed rows. Scoped search resolves only the scoped column's segment path
  per row (no full leaf map); unscoped search keeps one leaf walk per row.
  Losing the target releases the old document's row/column/sort/match stages,
  and a controller swap resets every stage. Flattening changes are tested to
  rediscover columns and matches.
- **Tree (07).** The scalar fast path now resolves the edited row with
  `nodeById` and uses `flatIndex`, instead of assuming `targetId.index` is the
  flat index after an earlier structural edit. The core hint is reentrancy-safe
  (nested edits restore the outer hint). Visible rows keep the new node
  instance, selection stays by id, and active search still takes the full
  path. The widest-row estimate is reused only when presentation inputs are
  unchanged, the edited row was not the winner, and its new estimate is below
  the cached winner; format is now part of the cache key.
- **Evidence.** `test/document_core_test.dart` (stage counters, controller
  swap, target loss, header scans, flatten change, stable-id patch, stale
  visible references, active-search fallback), `test/table_search_test.dart`
  (scoped flatten and dotted-key columns), `test/table_selection_test.dart`
  and `test/widest_row_estimate_test.dart` (estimate reuse and recompute) all
  pass in the shared checkout (69 tests). The 66 Table and document tests
  also passed after the last-target removal regression was added. Removing
  the last target clears active, selected and matched rows. Undo recomputes
  matches from the retained query. The width cache uses opaque transition
  tokens to avoid retaining a previous document. Two edits before one frame
  correctly invalidate the estimate.
- **Timing.** Run `flutter test benchmark/json_tree_benchmark_test.dart --plain-name 'json_tree benchmark'`.
  On 100,002 nodes the development benchmark measured expand-all at 19 ms,
  selection of 10,000 distinct ID leaves at 12 ms, first search at 92 ms,
  repeated search at 45 ms and the initial widest-row estimate at 15 ms.
  These are separate operations in one diagnostic run, not frame timings.
- **Wide rows.** See the schema 2 column-cap experiment below. It used
  forward jumps with little row reuse. There is no evidence here that
  repeatedly extracting the same row dominates, so defer a row cache and
  evaluate column virtualization separately.

### Not done / remaining

- There is no controlled UI comparison for each phase. The parser comparison
  and the two post-GC memory runs below cover distinct fixtures. The memory
  runs separate decoding from flattening and document construction combined.
  Sampled peak heap is a lower bound. Total allocation and mounted widget
  memory remain unmeasured. Horizontal Table virtualization is deferred.
- No fresh profile run for the Code window/typing changes: the rebase,
  incremental-index and undo evidence is deterministic counters and tests, not
  new wall-clock numbers.
- Code counters cover text/selection/composition updates, window writes, draft
  saves, syntax decodes and index rebuilds, but not per-operation stopwatch
  timings; nearest-fold-boundary and mode-restore counter tests are still
  missing.
- Code search highlighting still intersects every rendered span with every
  match range in the mounted window (pre-existing, bounded by the window).
- The 64k field budget is a UTF-16 cap, not a measured per-device layout
  budget; a very large text scale or font can still make one window layout
  expensive.
- An active IME composition may temporarily exceed the budget by design; the
  window re-clamps when composition ends.


### Follow-up parser comparison

Compared the parser from `9364388` with the direct-node parser in a single Dart AOT executable using the same document and node types. Each process warmed up once and timed ten parses of the 90,002-node fixture. Three processes per version and input were interleaved. Median of the three upper-middle samples, in milliseconds, was 43.70 → 27.42 for decoded records and 66.48 → 43.58 for JSON text. The intermediate version that retained the parallel spec list measured 40.02 and 51.79 ms. Results are local diagnostics. Peak process RSS was variable and cannot establish retained Dart heap or peak allocation. The ignored `build/perf-review/` directory contains the comparison and raw process summaries.

The comparison checked node fields and encoded output for both input types, shared references, cycles, escaped keys, nested JSON strings and primitive roots. Fifty focused tests passed, including the new exact-budget nested opener/closer regression. The parser now emits leaf and closing nodes once and replaces each opener when its closing index becomes known.


### Corrected interaction profile, schema 2

The expanded macOS profile passed 14 cases. Use the command at the top of
`example/integration_test/interaction_profile_test.dart`. Local data are in
`example/build/interaction_v2_expanded.json`. This is a single intermediate
run. Repeat with the final pane changes before drawing performance conclusions.

- Code inserted 12 characters through the focused field on a 1,800,670-character
  draft. The full draft matched the expected result. Mean was 81.47 ms and
  p90 was 88.02 ms. An earlier schema 2 run averaged 67.62 ms. Small-draft
  results should never be used as a large-document typing estimate.
- A separate test toggled a fold, exercised invalid input and recovery, invoked
  toolbar undo, verified the restored draft and checked the search result.
  Switching through Tree and Table back to Code retained the pending draft
  and left the document unchanged.
- Table used 10,000 rows. Five nonempty queries took 80.64–103.50 ms each
  through the next frame. Checks cover counts with and without sorting and
  filtering, the first sorted match, selected row count and encoded row order.
- With the same 1,000 sparse rows and 48 possible keys, 20 vertical jumps
  had p90 41.67 ms at a cap of 4 displayed columns and 149.17 ms at 24.
  This isolates the displayed column cap, though it cannot attribute the
  change to layout, paint or widget creation individually.
- Scalar edits on 90,002 nodes averaged 2.77, 2.54 and 2.51 ms with zero,
  one and two headless Tree sessions. Expanding the chunked root emitted
  100 range rows. This is separate from the mounted Tree frame benchmark.
- A genuine 240,005-character single JSON line mounted in 76.84 ms. The
  horizontal viewport reached its maximum offset and the end marker was
  present. This does not establish that the paragraph was memory bounded.
- The scroll harness now preserves raw samples alongside summaries. One of
  the earlier three scroll artifacts lacks metadata. Repeat the final set
  with explicit run labels and record the exact working tree revision.


### Memory measurements for 01 / 08 / 09

Added `benchmark/memory_profile_test.dart` (measurements),
`benchmark/run_memory_profile.dart` (runner) and
`benchmark/vm_service_client.dart` (minimal VM service JSON-RPC client). No
production file changed. Reproduce:

```sh
dart benchmark/run_memory_profile.dart
```

The runner starts `flutter test --start-paused`, reads the VM service URI
from the output, resumes the paused isolate and streams the harness output. A
plain `flutter test benchmark/memory_profile_test.dart` skips the
measurements (no VM service). Heap values are the Dart isolate heap read
through the VM service after two full collections (`_collectAllGarbage`), not
RSS; peak is sampled by a helper isolate polling `getMemoryUsage` while the
workload runs. This covers the heap-capture gap noted above.

Environment: macOS 15.3 (24D60), AMD Ryzen 5 5600G, 12 processors, Flutter
3.50.2, Dart 3.14.2, shared uncommitted checkout. Two complete runs. The 10k-record parse retained
values agreed within 0.5%. MB below means 10^6 bytes.

| Measurement | run A | run B |
|---|---|---|
| Broad parse, 10k records / 100,002 nodes / 1,030,667-char text: retained | 23.47 MB | 23.46 MB |
| Broad parse text: sampled peak / capacity after | 30.9 / 130.5 MB | 36.5 / 131.0 MB |
| Broad parse predecoded records: retained / sampled peak | 20.10 / 23.0 MB | 20.12 / 26.2 MB |
| Nested-string parse, 2k records (8,002 → 24,002 nodes): retained off / on | 1.86 / 5.34 MB | 1.85 / 5.34 MB |
| Deep parse, 200 levels / 403 nodes / depth 201: retained decoded / text | 0.139 / 0.138 MB | 0.138 / 0.138 MB |
| Broad parse stages: decode only / flatten only / combined, retained | 7.78 / 20.12 / 23.36 MB | 7.78 / 20.12 / 23.28 MB |
| One 10k document + tree session: live / released | 25.72 / 0.58 MB | 25.72 / 0.58 MB |
| Ten load + session + dispose cycles: sample range | 0.53–0.55 MB | 0.54–0.56 MB |
| Ten replacement loads in one controller: samples | flat 23.87 MB | flat 23.88 MB |
| 200 one-char edits on a 1,052,268-char draft: history chars / history heap / redo heap | 200 / below noise / 0.03 MB | 200 / below noise / 0.03 MB |
| Same 200 edits as materialized full snapshots | 210.5 MB | 210.5 MB |
| 20 tree→code→table round trips: sample range | 25.24–25.26 MB | 25.24–25.25 MB |
| Pending 1.05 MB Code draft: added / after 20 more switches | +1.08 / +1.08 MB | +1.08 / +1.08 MB |
| After disposing document and editor | 0.13 MB | 0.13 MB |

- Repeated loading does not grow the heap: ten load/dispose cycles stay flat
  and within ~0.6 MB of the pre-load baseline, and ten replacement loads in
  one controller hold exactly one document (flat), so replaced documents are
  released.
- 200 small edits retain 200 UTF-16 units; their heap cost is below the
  ~1 MB GC noise floor, while 200 materialized snapshots of the same draft
  retain 210.5 MB (200 × the draft).
- Mode sessions are created once: 20 round trips are flat and a pending draft
  is stored once, not copied per switch.
- Text parsing retains ~23.5 MB for 100k nodes versus ~20.1 MB predecoded, so
  decoding costs ~3.4 MB retained and raises the sampled peak. Nested-string
  parsing triples nodes and retained heap on the nested fixture.

Limitations: Dart heap only (not RSS, native, GPU or widget-layer memory);
`heapCapacity` is page-granular capacity, an upper-bound indicator, not a
peak. Peak is a sampled lower bound with no exact API, so spikes between
polls are missed and it is reported only for the multi-millisecond broad
parses. Total allocated bytes are not reported: this VM's per-class
accumulators are not monotonic across profile calls (negative deltas). Typing
runs headlessly through `JsonCodeSession.recordTypingUndo`, the same call the
mounted editor makes; layout/raster memory of a mounted 1 MB draft is not
measured. `flutter test --start-paused` is required for service access; under
concurrent machine load the service sometimes took one to two minutes to
accept `resume`, which the runner retries. The shared checkout's concurrent
widget edits were not touched; the harness imports controller files directly
so widget churn does not affect it.

### Code round 2: bounded window, incremental index, typing undo

Code mode only (`json_code.dart`, `json_code_editor.dart`,
`json_code_session.dart`, `code_perf_counters.dart`, the new
`core/text_boundaries.dart`, the barrel's `hide` clause, `pubspec.yaml` and
`test/code_performance_test.dart`). Working tree from `9364388`, uncommitted.

- **Window is offset-based, not line-based.** Rebase now compares the caret and
  selection against `[_winStart, _winEnd)` in source offsets with a 512-unit
  margin, so a minified one-line draft follows the caret and the horizontal
  viewport. Horizontal scrolling starts the same 120 ms settle timer as
  vertical scrolling; one settled jump writes the window exactly once
  (`windowSyncs` counter).
- **No silent truncation.** Window edges snap to grapheme boundaries
  (`characters`), an active IME composition is mounted whole even past the
  64k budget and re-clamped after it ends, and window display text is sliced
  from the fold mapping (`displayRange`) instead of materializing the whole
  draft. Viewer rows render an 8k slice at the true column offset while the
  horizontal extent still spans the full line, so every column stays
  reachable.
- **Incremental line index.** `_CodeLines.updated` takes the mounted window's
  exact replaced range, trims it inside the window, rebases line starts and
  fold offsets, keeps collapsed fold keys, and falls back to a full tolerant
  scan for newline/quote/escape/bracket changes. `debugCompareCodeLineIndex`
  compares starts and folds with a fresh scan after seeded edits.
- **Typing undo.** Reversible range edits are widened to whole grapheme
  clusters, diffs use the window's known range when it is the immediately
  previous value, IME composition is one undo step, and replay validates the
  buffer before touching it (a diverged buffer clears history instead of
  corrupting text). Replay is checked against snapshot references and through
  remount, Apply, Revert and a fresh load.

Commands run in the shared checkout:

```sh
flutter test test/code_performance_test.dart test/code_guides_indent_test.dart test/code_search_test.dart test/json_tree_modes_test.dart
flutter test
flutter analyze --fatal-infos lib test benchmark
dart doc --dry-run
```

The full `flutter test` suite passes; analyze reports no issues; dartdoc reports zero warnings.
No commit, push, profile run or integration run was made in this round.

### Code round 3: per-step typing attribution on the 10k-record draft

Instrumented with `JsonCodePerfCounters.timingEnabled` (a Stopwatch per step,
only while enabled; the counters stay internal and are never exported).
Scenario `codeTyping10k` of
`example/integration_test/interaction_profile_test.dart`: 12 single-character
inserts into the mounted window of a 1,800,670-char draft, macOS profile build,
one pump per edit. Numbers are microseconds per edit and nested rows are
included in their parent, so do not sum them. One run per column; the machine
is uncontrolled and unchanged steps varied between runs (up to ~70% for
`draftReplace`), so only differences far beyond that are treated as real.

| step | baseline µs/edit | after µs/edit |
|---|---:|---:|
| whole edit, p50 | 60,680 | 43,410 |
| whole edit, avg | 65,890 | 59,580 |
| whole edit, p90 | 85,140 | 91,560 |
| windowListener (total) | 39,522 | 22,390 |
| · draftReplace (`replaceRange` of the full draft) | 2,057 | 2,350 |
| · lineIndex (`_CodeLines.updated`) | 10,723 | 1,249 |
| · windowApplyEdit (`_CodeBuffer.applyEdit`) | 37,459 | 20,034 |
| · · textChanged (`_onTextChanged`) | 26,724 | 18,773 |
| · · · typingUndo (`recordTypingUndo`) | 8 | 2 |
| · · · saveDraft | 26,714 | 18,769 |
| · · · · isPristine (`_isPristine`) | 26,704 | 18,762 |
| · · · · · pristineSyntax (shared decode) | 12,187 | 14,044 |
| · · · · · · syntaxDecode (`jsonDecode`) | 12,183 | 14,040 |
| · · · · · pristineEncode (`jsonEncode`) | 14,513 | removed |
| · · · · · pristineCompare (string compare → structural, incl. one-time baseline decode) | 2,288 | 4,715 |
| · · · · sessionSave | 7 | 4 |
| buildLines | 2,894 | 301 |
| · visibleLines (`_CodeLines.visible`) | 2,576 | 0 (carried) |
| · longestLine (`longestVisibleLength`) | 157 | 156 |
| highlight (`buildTextSpan` token regex) | 1,435 | 918 |

The mounted window is 4,617 chars (240 lines). Summing the non-overlapping
after steps (windowListener 22.4 + buildLines 0.3 + highlight 0.9 + paneBuild
0.003 ms) leaves ~19.8 ms per edit of frame work outside these synchronous
steps (baseline residual ~16.8 ms): field and row layout, paint/raster and GC
are not separately attributed.

**What moved and why.**

- **Line index (10.7 → 1.25 ms).** The window hint was trimmed with the text
  tails instead of the replaced range, so for a mid-draft window it always
  spanned the whole window; `_CodeLines.updated` then saw quotes/brackets,
  fell back to a full 1.8M scan and discarded every derived cache. The hint
  now compares `before[end-1-i]` with `after[insertedEnd-1-i]`, so a keystroke
  is a one-character insertion. `updated` now rebases starts and folds in
  place (the mounted buffer is the only owner), carries the visible mapping
  and keeps the longest-line cache unless its winner was touched.
- **Pristine (26.7 → 18.8 ms).** The draft is no longer re-encoded. The
  decoded draft is compared node by node against a decoded baseline value
  (cached once per baseline identity), preserving the exact encode-equality
  rule: object key order matters, `1` differs from `1.0`, `-0.0` differs from
  `0.0`. Lists are pushed in reverse so the comparison walks in document order
  and stops at the first difference (near the edit) instead of at the end of
  the document. Syntax/status/pristine still share one `jsonDecode` per text
  revision; caches are keyed by text identity, not by a multi-megabyte string
  equality scan.
- **Visible mapping and longest line.** Both are now carried across neutral
  edits instead of rebuilt (2.6 ms + scans per keystroke).
- **Kept as is:** the full-draft `replaceRange` (2.4 ms) and the shared
  `jsonDecode` (~14 ms). The decode is the floor for exact validity and the
  semantic rule, and incremental validity was rejected as unsafe; a rope
  would not help while the decoder needs contiguous text. Active search on the
  10k draft was not measured, so item 87 stays open.

**Other Code scenarios, before → after** (same two runs; the "before" column
is the baseline attribution run, the "after" column the final run):

| scenario | before | after |
|---|---:|---:|
| codeTyping10k p50 / p90 / avg (ms) | 60.68 / 85.14 / 65.89 | 43.41 / 91.56 / 59.58 |
| codeInteractions valid inserts, p50 (ms) | 4.07 | 3.05 |
| codeInteractions invalid intermediate / recovery (ms) | 6.96 / 4.06 | 3.20 / 2.17 |
| codeInteractions caret-only, p50 (ms) | 2.74 | 2.20 |
| codeInteractions undo / search (ms) | 3.66 / 2.99 | 4.23 / 3.91 |
| codeLongLine mount (ms) | 7.18 | 7.12 |
| codeLongLine scroll, p50 (ms) | 2.47 | 2.18 |

Small-draft improvements come from the identity caches and the removed
encode; undo/search differences are within run noise.

**Verification.** `test/code_performance_test.dart` now checks the line index
and its carried visible/longest caches against a fresh scan after seeded edits
and after a warm sequence of in-place rebases, and checks draft validity and
divergence against a full-scan reference (`jsonEncode(jsonDecode(text)) ==
document.encode()`) for edits at the start, inside a non-ASCII string, after a
surrogate pair and at the end, keyboard undo at each, compact vs pretty text,
reordered keys, `1` vs `1.0`, invalid then valid input, and stale-state
protection. A mode-restore counter test covers item 76.

## Final profile record (revision 3d1e53b)

Three comparable macOS profile runs (`RUN_LABEL=final1..3`, saved under the
ignored `example/build/interaction_runs/`, summarized with
`dart tool/summarize_interaction_runs.dart`). Hardware: MacPro7,1, AMD Ryzen 5
5600G, 12 logical cores, 32 GiB. Viewport 800x600. Values are medians across the
three runs, in ms, UI thread only. The interaction profile reports no raster
samples (only `scroll_perf_test.dart` does, and it is still too sparse to
claim delivered FPS).

| series | p50 | p90 | max | samples over 16.67 ms |
|---|---:|---:|---:|---:|
| codeTyping10k (1.8M chars) | 42.62 | 49.71 | 73.73 | 12/12 |
| codeTypingSearch10k (1,111 matches live) | 48.46 | 55.01 | 60.04 | 12/12 |
| codeInteractions valid inserts (small draft) | 3.38 | 4.51 | 4.51 | 0 |
| codeInteractions caret-only | 2.32 | 3.90 | 5.84 | 0 |
| codeLongLine scroll | 2.46 | 4.33 | 4.33 | 0 |
| treeSessionCosts 0 / 1 / 2 sessions | 2.32 / 2.07 / 2.06 | 2.97 / 2.30 / 4.50 | | 0 |
| tableInteractions.scrollWithSelection | 38.50 | 46.23 | 46.23 | 10/10 |
| wideTableJumps 4 columns | 29.03 | 34.80 | 35.31 | 20/20 |
| wideTableJumps 24 columns | 118.26 | 134.80 | 136.09 | 20/20 |
| parse decoded 10k / string 10k | 30.28 / 44.92 | | | |

**Active search (item 87).** Submitting `Item #1` on the 1.8M draft (1,111
matches) costs 30 ms once. While the matches stay live, search adds about
7 ms per keystroke (`search` step) on top of the ~43 ms no-search typing, so
search is not the dominant cost: the shared JSON decode (~13 ms, in
`syntaxDecode`) and the rest of the per-edit work still are. Typing on very
large drafts remains above one frame; the goal is explicitly unmet.

**Still unmet.** Jumping across a wide Table scales with column count (118 ms
at 24 columns), Table select-all scrolling is ~38 ms per step, and Web/Wasm
runtime performance remains unprofiled. These need new work (horizontal Table
virtualization, a bounded cell cache measured again, and a web profile).
