# Public API stabilization specification and exit gates

**Status** · Implemented for 0.7.0 in `7dd27a9` (on top of `74b4d64`). G1-G7 contracts have passing evidence below. G8 is deferred to 0.8.0 by the release table. Release sign-off is on **HOLD** until REL-02 (five measured performance runs against the baseline, run with `docs/tool/rel02.sh` on an idle machine) is recorded. It was postponed, not waived. The Dart excerpts define the intended consumer experience and are executable fixtures.

## Release policy

Before 1.0, a minor release may remove, rename or narrow an API immediately. Do not ship compatibility wrappers, legacy aliases, duplicate constructors or a deprecation period for superseded designs. Patch releases stay compatible. Every break needs a specific benefit, a consumer migration example and a regression test for the behavior it protects. Preserve user capabilities, including data access and keyboard workflows. Never treat permission bypass, lost data or silently changed JSON as a migration strategy.

Use the [published registry](https://pub.dev/api/packages/flutter_json_tree) to confirm the baseline at kickoff. At planning time the latest [archive was 0.4.0](https://pub.dev/api/archives/flutter_json_tree-0.4.0.tar.gz). Record its checksum. Compare that API with the candidate and separately track development-only changes. Reassign breaking work to the next unpublished minor if the release boundary moves.

| Release | Required exit |
|---|---|
| 0.7.0 | G1–G7 and G9 against the same candidate. Include all currently planned signature changes, the permission and lifecycle fixes, and one migration guide from the published version. |
| 0.8.0 | G8 and repeat G9. Trial the public API in two consumers. Further justified breaks require updated specs and migration examples. Structural Diff is independent. |
| 0.9.0 | Repeat G9, resolve consumer findings and minimize churn. Any new break reopens the relevant gate and restarts affected trials. |
| 1.0.0 | All gates green on the candidate, including the stability checks in G9. After release, preserve source and behavioral compatibility within 1.x. |

## How to implement a requirement

1. Select one numbered contract below. Record existing behavior, target behavior, failure semantics, affected public symbols and test path. For any design change, amend the contract and examples before changing production code.
2. Write the smallest failing consumer test. Record the observed failure on the baseline. For an API addition a compile failure is valid. For a removal, prove the old call compiled and the replacement works. Keep expected analyzer failures outside normal source roots.
3. Implement through the existing owner. Migrate package callers, showcase and fixtures together. A commit that changes a public signature must build without transitional shims.
4. Re-run the focused tests, formatting, fatal analysis and package tests. Run example analysis and tests when public or example code changes. Record evidence. Any failed, skipped, missing or stale required check keeps the gate open.
5. On a relevant change, reopen the gate and its dependents. Reuse focused test definitions but rerun them on the release candidate. Keep earlier measurements as comparison evidence.

**Dependency order** · G1 → G2 → G3 → G4 → G5 → G6 → G7 → G9 for 0.7. G8 follows G7 and precedes G9 for later releases. Land the constructor and session binding changes in a single buildable change if G3 and G4 overlap. Keep their evidence separate.

**Evidence record** · Store one row per contract in the release PR or release checklist. Use OPEN, FAIL, BLOCKED or PASS. Only PASS advances the gate.

| Contract | Candidate SHA and SDK | Baseline result | Test name and command | Observed result or artifact | State |
|---|---|---|---|---|---|
| BASE-01 | `74b4d64` clean `git archive` extract · Flutter 3.50.2 / Dart 3.14.2 | clean checkout has no failing check | `flutter analyze --fatal-infos lib test benchmark`, `flutter test` | analyze clean, 986 tests pass. Patch inventory `git diff --stat 74b4d64 bb0c4ea`: 139 files, +15772/-2721. Logs: [evidence/rel-01-bb0c4ea.md](evidence/rel-01-bb0c4ea.md) | PASS |
| BASE-02 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | 0.4.0 archive SHA-256 `cde50851…103e77` | `docs/tool/api_inventory`; [api-inventory.md](api-inventory.md) | 84 → 130 exported symbols; 33 removed, all with migration entries | PASS |
| BASE-03 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | consumer builds against pinned 0.4.0 | `docs/fixtures/consumer_04`: `flutter analyze`, `flutter test` | analyze clean, 1 test passes on 0.4.0 | PASS (performance comparison under REL-02) |
| CORE-01 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | `parse(Object?)` ambiguity | `core_parser_encoder_test.dart`, `controller_test.dart` | fromValue/parse, empty vs null root, superseded async load | PASS |
| CORE-02 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | `extractSubtree` had no edit type | `extract_subtree_test.dart` | root, missing, closing-bracket, validator-once, single undo | PASS |
| CORE-03 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | schema order by node index | `json_schema_test.dart` | order after move, `refCycle` vs hop limit, unmodifiable empty | PASS |
| CORE-04 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | shallow edit equality | `json_edit_test.dart` | snapshot, key-order equality, deep freeze | PASS |
| CORE-05 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | negative history and bad widths accepted in release | `json_edit_history_test.dart`, `controller_edit_test.dart`, `table_search_test.dart`, `core_import_test.dart` | includes `dart run` with assertions off | PASS |
| API-01 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | nullable controlled arguments | `public_api_test.dart` | owned and controlled forms, disposal counts | PASS |
| API-02 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | — | `public_api_negative_test.dart` | isolated analyzer fixtures for null, removed and external-implementation cases | PASS |
| API-03 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | — | `public_api_negative_test.dart`, `core_import_test.dart`; [api-inventory.md](api-inventory.md) | core barrel under plain Dart, no internal types exported | PASS |
| API-04 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | — | `public_api_test.dart` | `data:` literal, `.source:` parsed, owned/controlled switching | PASS |
| LIFE-01 … LIFE-06 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | old dispose could clear a new binding | `session_sync_test.dart` | rekey/move, host swap, duplicate mount, pending draft, notifications, async load races | PASS |
| CMD-01 … CMD-03, CMD-05 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | Tree replace bypassed read-only | `headless_session_api_test.dart` | permission, history and overwrite-confirmation matrix | PASS |
| CMD-04 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | — | `find_and_replace_test.dart`, `headless_session_api_test.dart` | one undo step, skips, zero-count success, no-selection failure | PASS |
| VIEW-01 … VIEW-04 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | encoded column identity, no discovery API | `table_search_test.dart`, `code_search_test.dart`, `table_selection_test.dart`, `clipboard_editing_test.dart` | typed columns and targets, search wrap, copy bytes | PASS |
| UI-01 … UI-03 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | `false` defaults overrode fallbacks | `slot_builders_test.dart`, `ui_consistency_test.dart`, `rtl_text_ordering_test.dart` | `fromDetails` parity, show/visible matrix, narrow RTL large text | PASS |
| UI-04 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | showcase Undo went to `document.undo` in every mode | `example/test/widget_test.dart` (UI-04) | custom chrome Undo uses Code typing history; document history untouched | PASS |
| UI-05 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | 0.4 consumer fixture | `test/migration_from_04_test.dart` against `docs/fixtures/consumer_04` | migrated with `MIGRATION.md` and public imports only; no shim | PASS |
| UX-01 … UX-03 | `74b4d64` + working tree · Flutter 3.50.2 / Dart 3.14.2 | — | not started | deferred to 0.8.0 | OPEN |
| REL-01 | `bb0c4ea` · Flutter 3.50.2 / Dart 3.14.2 | — | every command in §9 on the committed candidate | all 13 commands exit 0: 1066 + 7 tests, 3 benchmark tests, 0 analyzer issues, 0 doc warnings, publish dry-run 0 warnings, web WASM build, macOS profile drive 9 passed. Archive list and API diff retained. See [evidence/rel-01-bb0c4ea.md](evidence/rel-01-bb0c4ea.md) | PASS |
| REL-02 | — | — | `docs/tool/rel02.sh` (baseline `74b4d64` vs candidate, alternating macOS profile runs, one discarded warm-up, five measured) | postponed: the machine was not quiet enough for timing runs. One earlier macOS scroll drive passed (9 tests), which is correctness evidence only, not a comparison | OPEN |
| REL-03 | `7dd27a9` · Flutter 3.50.2 / Dart 3.14.2 | — | `dart pub publish --dry-run`; packaged-archive consumer outside the repository | dry-run: 0 warnings, 1 version hint. The 292 files pub lists were copied to an empty directory (counts match; no `docs/`, `.github/` or `AGENTS.md`, `MIGRATION.md` included). A separate app depending on that copy analyzed clean, passed the migrated-consumer widget test, and ran the core barrel under plain Dart. `--to-archive` does not exist in this Dart version | PASS |

**Invariants** · Keep one document owner, one history, one schema computation per content change, independent pane state and lazy renderer creation. Keep the core runnable under plain Dart. Maintain iterative traversal, stable IDs, unmodifiable views and bounded rendering. No whole-draft text field or eager creation of inactive sessions.

## 1 · Restore a trustworthy baseline

- Preserve the uncommitted core work. Re-run analysis before editing. At review time two editor switches lacked JsonExtractSubtreeEdit, invalidArrayIndex conflicted with indexOutOfRange, and nullable operands failed analysis in json_edit.dart. Inspect controller dispatch and tests too. Handle every edit explicitly without a catch-all.
- Capture public exports, named parameters, defaults, annotations, class modifiers, enum members and sealed variants from both baselines. Compile a small external consumer against the archive. Store a separate expected migration diff. A show list alone cannot catch changed members.
- Add a failing test for each confirmed behavior before repair. For lifecycle and performance claims that came from inspection, reproduce the issue first. Record current benchmark medians and fixture sizes on a fixed device and SDK. Keep the existing SDK floors until a lower pair passes the entire matrix.
- Exit when core and package analysis are clean and each remaining failure has a focused regression test in the change that fixes it.

### G1 · Baseline and scope

- **BASE-01** Capture a clean checkout SHA and a separate patch inventory for in-progress edits. Run analysis on both. Attribute every failure to the correct baseline. Fix incomplete core edits in place without discarding unrelated work.
- **BASE-02** Classify each exported symbol as retain, change, replace or remove. Include constructors, callbacks, default values, nullability and inheritance restrictions. Record which consumer behavior motivates each change.
- **BASE-03** Run the published consumer fixture against its pinned archive. Use the latest buildable development revision for Code and Table performance comparisons since 0.4 has neither.

**Exit** · Attach the two API inventories, successful baseline fixture, clean development analysis and test results, and performance environment. A pre-existing failure needs a reproducer and resolution before advancing. Tests for future behavior may fail on the recorded baseline and must stay outside the passing suite until their implementation lands.

## 2 · Make document operations unambiguous

```dart
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

void checkRoundTrip() {
  final decoded = JsonDocument.fromValue('false');
  final parsed = JsonDocument.parse('false');
  assert(decoded.toJson() == 'false');
  assert(parsed.toJson() == false);
  final again = JsonDocument.fromValue(decoded.toJson());
  assert(again.toJson() == 'false');

  final doc = JsonDocument.parse('{"items":[1,2]}');
  final items = doc.nodeAtPath(['items'])!;
  final result = doc.extractSubtree(items.id);
  assert(result.applied && result.edit is JsonExtractSubtreeEdit);
}
```

- Replace parse(Object?) with JsonDocument.parse(String source) for encoded JSON. Use JsonDocument.fromValue(Object?) for decoded values, including literal strings. Both enter the same iterative builder after the source decoding step. Preserve nested-string options, cycle handling and limits. Use load(String source) and loadValue(Object? value), with loadAsync and loadValueAsync following the same distinction. Use setDocument for already built documents. Owned widgets treat data as decoded values and expose a named .source constructor for JSON text. Preserve synchronous first-frame parsing when parseInIsolate is false. Provide JsonDocument.empty() distinct from a JSON null root. Hide unchecked node-list construction after migrating all callers. Do not promise const for a document with mutable caches.
- Make extractSubtree a wrapper over one JsonExtractSubtreeEdit dispatch. Check missing ID, synthetic closing row, root, unsupported synthetic value and limits before mutation. Report nodeNotFound, invalidTarget or cannotExtractRoot as appropriate. Run the custom validator exactly once with the original intent. Preserve it in success, rejection, history and change callbacks. A rejection changes no state. Successful extraction gives one undo step and one schema recomputation.
- Freeze collection payloads at the edit boundary. Compare JSON lists in order and objects by key/value independent of insertion order with matching hashes. Use iterative traversal with cycle detection and bounded work. Preserve invalidValue rejection for unsupported payloads. Audit const call sites if snapshotting requires non-const constructors. Keep document identity in JsonEditResult equality, compare all remaining fields by value and document that distinction. Test mutation after construction, nullable payloads, deep input, shared references and hash collections.
- Require non-null failure arguments in failure constructors even when stored fields are nullable on success. Require code and source for invalid validation. Keep valid custom validator use cases documented. Validate maxHistoryEntries ≥ 0, chunkSize > 0 and finite positive column widths in release paths, including updates. Zero history retains change callbacks. Preserve const options by checking at consumption as well as debug assertions.
- Sort schema diagnostics by current flat position, severity and code with a deterministic final tie-breaker. Resolve positions once per validation pass. Emit refCycle on repeated reference chains and invalidRef for missing pointers. Distinguish a hop limit from a cycle. Preserve legal recursive schemas that advance to a child. Return unmodifiable lists even for empty documents. Keep validateJsonSchema as the single public entry point.
- Test IDs after inserts, moves, deletion and undo. Use document.nodeById for membership. Never infer validity from length. For the same numeric ID in another document, require owner checks in session restoration.

### G2 · Core contract

Extend `test/core_parser_encoder_test.dart`, `test/extract_subtree_test.dart`, `test/json_edit_test.dart`, `test/json_edit_history_test.dart` and `test/json_schema_test.dart`.

| ID | Given and action | Expected observation |
|---|---|---|
| CORE-01 | Parse source false, quoted false, null and malformed JSON. Load decoded strings 'false', 'null', '123', '{}', '' and decoded null through sync and async APIs. | Types and values agree across the parser and controller entry points. Invalid source raises FormatException at the parser boundary. Failed controller load leaves the last valid document intact. An empty document has no root. JSON null has one. |
| CORE-02 | Extract an object, scalar, root, closing bracket and missing ID. Repeat with a rejecting validator. | Only valid non-root values commit. One undo restores the prior document and redo restores the extract. A rejection preserves revision, history and diagnostics and exposes the attempted edit. |
| CORE-03 | Insert before existing nodes, move and undo with multiple schema violations. Validate cyclic and missing references. | Diagnostic positions follow current rows. Codes and immutable empty results meet §2. No infinite traversal. |
| CORE-04 | Mutate input collections after constructing edits, compare equal maps in different key orders, traverse deep data at and beyond limits. | Stable equality and hash, no stack overflow, bounded rejection. Verify both equality and inequality cases. |
| CORE-05 | Run release fixtures with negative history, zero chunk size, infinite or NaN width, and zero history. | Invalid configuration throws ArgumentError or its RangeError subtype before work begins. Zero history commits and notifies without retaining undo. |

**Exit** · All five cases pass with a plain Dart core consumer and appropriate Flutter controller tests. Capture the release-mode invocation with assertions disabled. Include no-op and rejection callback counts.

## 3 · Clarify ownership and extension points

```dart
// Fields on the embedding State. Create once outside build.
final document = JsonDocumentController()..loadValue({'items': [1, 2]});
late final editor = JsonEditorController(document: document);

@override
Widget build(BuildContext context) => JsonEditor.controlled(
  controller: editor,
  readOnly: false,
  autofocus: false,
  showSearchBar: false,
);

@override
void dispose() {
  editor.dispose();
  document.dispose();
  super.dispose();
}
```

- Use explicitly typed required JsonDocumentController document parameters in Tree, Code and Table controlled constructors and required JsonEditorController controller in Editor. Assign nullable backing fields in the initializer list. Reject null at analysis time. Keep standalone sessions optional. A supplied Tree session must belong to the given document. Verify synchronous first frame and disposal only for owned resources, including switching constructor forms with the same key.
- Move transition guard registration to an internal host binding and selection observation to a private bar implementation. Remove unused loading/error builders from controlled constructors after testing borrowed async loads. Keep empty content handling. Expose no generation, owner object, engine, text controller or registration token through supported signatures.
- Use explicit exports for both barrels. Keep editing-target UI types in the Flutter barrel. Make concrete immutable models, controllers and sessions final. Keep JsonEdit sealed. Review widgets and localization subclasses against real extension uses before restricting them. Use callbacks and builders as supported extension points. Mark package-created details constructors internal or library-private, retain readable fields and provide builder test fixtures. Keep public configuration constructors additive with optional defaults.
- Compile negative fixtures separately for nullable controls, unsupported construction and imports. Assert expected analyzer diagnostics rather than leaving invalid Dart in the normal analysis tree.

### G3 · Public surface

- **API-01** Compile owned and controlled forms for all four widgets through package imports. Verify non-null borrowed dependencies, optional sessions, first-frame behavior and disposal by recording owner creation, load and disposal counts.
- **API-02** Compile isolated negative fixtures for null controlled arguments, removed constructors and forbidden external implementations. Add owner/generation cases with G6 and former Footer names with G7. Recheck the complete list in G9. Match each expected diagnostic to its source location. An unrelated analyzer failure cannot satisfy this test.
- **API-03** Diff both exported libraries and all public member signatures against BASE-02. Require an intentional list of extensible classes. Ensure no internal-only type appears in supported parameters or return types. Run the core consumer under plain Dart.
- **API-04** Exercise data and .source on each owned pane with identical string input. Verify decoded data stays literal and source is parsed. Test switching owned to controlled and back without double disposal.

**Exit** · Extend `test/public_api_test.dart` and `test/core_import_test.dart`. Attach the external analyzer reports and reviewed API diff. Every removed symbol has a migration entry or documented rationale for removal without a replacement.

## 4 · Fix lifecycle and notifications before exposing more commands

Adopt lifetime document binding for explicit sessions in the next breaking release. It makes invalid cross-controller restoration impossible through normal use. This deliberately changes today's unbound Code/Table contract. Update contributor guidance, standalone hosts and tests in the same change. Retain generation checks for fresh loads on the same controller. Controller-free owned widgets create their own sessions. Controlled panes may borrow an explicit session or create a private one for their borrowed document.

```dart
final document = JsonDocumentController();
final code = JsonCodeSession(document: document);
final table = JsonTableSession(document: document);
final codePane = JsonCode.controlled(document: document, session: code);
final tablePane = JsonTable.controlled(document: document, session: table);
// After unmount, dispose code and table before document.
// For JsonEditor use editor.codeSession and editor.tableSession instead.
```

| Transition | Required behavior |
|---|---|
| Before first mount | Allow query, options and visibility intent. Pane commands return notMounted. Reading pending draft never creates Code. |
| Attach | Validate controller identity before changing state. Register one binding per session. Publish derived state after build. |
| Deactivate or move | Save current caret, scroll, folds and draft before a replacement restores. Suspend old callbacks. Reactivate on GlobalKey moves. |
| Rekey or replace controller | Release through the old owner and guard sink. Remove listeners and invalidate deferred writes before using the new owner. |
| Concurrent mount | Reject the second active mount with one actionable error. Leave the first usable. Two panes sharing a document use two sessions. |
| Ordinary edit, undo, redo | Reconcile by stable ID. Pristine Code follows content. Diverged Code retains text and becomes stale. Metadata alone cannot cause conflict. |
| New load | Invalidate outstanding callbacks, drafts, provisional inserts, target and history, including inactive sessions. Ignore an older async completion. |
| Detach or dispose | Detach retains view state. Mounted commands fail after detach. Disposal removes listeners, timers, guards and closures. No callbacks after disposal. |

Use an internal registration handle for pane commands **and** mode guards. A release is idempotent and clears only its own registration. Check the handle and load generation in asynchronous completions. Never let an old dispose overwrite a newly restored buffer. Retain editor-before-document disposal as the supported order. Test defensive reverse teardown separately.

**Notification rules**

- Session listeners observe query, matches, visibility, focus/path, edit target, selection, mount state and applicable capability changes. In Code this includes external changes to isStale and canApply even when the buffer stays untouched. In Table publish columns, target, counts, sort, active row and selection together. Forward existing narrow listenables without duplicating notifications.
- Editor listeners observe mode and hasPendingCodeDraft transitions. Expose ValueListenable<bool> pendingCodeDraftListenable for narrow consumers. Subscribe only when Code is created. Drop polling in the mode toggle. Notify on divergence transitions including revert, apply and reload, never on every keystroke when the flag stays true.
- Complete a logical mutation before notifying. Notify ordinary commands synchronously once per changed owner. Coalesce lifecycle and build-time changes after the frame with ownership checks. Move chunk updates out of build and separate silent configuration from publication. A no-op emits nothing. Avoid rebuilding rows or rescanning documents for a caret change.

**Acceptance** · Rekey all panes, move via GlobalKey, swap editor A to B during a dirty cell, call A.requestMode and verify B is untouched. Exercise duplicate mounts, disposal with deferred work, same-generation controller mismatch, async load races, scroll restoration and pristine versus dirty external edits. Check callback counts and values inside listeners with custom chrome as the only observer.

### G4 · Binding and notification contract

Extend `test/session_sync_test.dart` and `test/json_tree_modes_test.dart`. Use exact pump counts for notification assertions so repeated scheduling cannot hide behind pumpAndSettle.

| ID | Trigger | Required observation |
|---|---|---|
| LIFE-01 | Rekey each pane with the same session, then move by GlobalKey. | One active binding after settlement. Original scroll offset, selection and draft survive. Old callbacks cannot clear the new binding. |
| LIFE-02 | Replace host A with B while a cell is dirty, then request a mode on A. | B's draft, document and focus stay untouched. A no longer invokes the prior guard. |
| LIFE-03 | Mount the same session twice, then try a different controller with the same generation. | Reject each invalid attachment without disturbing the first binding. Separate sessions on one document work. |
| LIFE-04 | Read pending status before Code exists, diverge, type again, switch modes, reload. | No eager creation. Pending transitions false → true → false. Switching modes preserves the draft. A load clears it. |
| LIFE-05 | Edit externally during a dirty draft. Change focus, search visibility, inline target and chunk size. | Listeners see complete current values. Stale Apply becomes disabled. No synchronous lifecycle notifications, duplicate no-op notifications or build exceptions. |
| LIFE-06 | Finish older async load last, dispose with callbacks pending, then flush frames. | Latest load wins. No callbacks reach disposed owners. Editors release borrowed documents without disposing them. |

**Exit** · All six sequences pass with the built-in bars hidden. Capture notification logs per owner. No uncaught framework errors or scheduled work left by disposed sessions.

## 5 · Make headless actions equivalent to built-in actions

Use one command implementation for buttons, shortcuts, menus and session calls. A pane is headless when mounted with its bars hidden. Direct trusted edits through JsonDocumentController remain available without a renderer and still run structural and custom validators. Pane permissions are UI policy. Applications requiring document-wide enforcement must also use the document validator.

| Operation | Proposed return | Required data |
|---|---|---|
| Document edit | JsonEditResult | applied, edit, validation, document, affectedNodeId |
| Tree replace, duplicate, remove, beginEdit | JsonTreeEditResult | succeeded, failure, count, editResult, replace details when relevant |
| Code apply, revert, format, minify, replace, undo, redo | JsonCodeDraftResult | succeeded, failure, count, editResult when committed or rejected |
| Table replace, duplicate, remove | JsonTableEditResult | succeeded, failure, count, editResult |
| Table target switch | JsonTableTargetResult | succeeded, failure, resolved target path on success |

- Keep failures typed per domain. Success has no failure. Failed actions always have a reason. Preserve the actual rejected edit, including Tree replace. For replacement, count substitutions and keep affected nodes/rows and skips separate. No matches is successful with count zero. No selection is a distinct failure for selection-only actions. Never use zero to signal denial.
- Verify mount, explicit read-only, combined permissions, target validity and stale state before writing. Check every affected node before a bulk commit. Reject denied batches atomically with no history entry. Preserve documented non-permission skips and report them. Revalidate at commit if permissions change mid-edit. Cancel and revert remain available to discard drafts.
- Keep a shared canEdit on the host and standalone Tree/Table widgets. Move pane option gates there in the breaking migration. Remove option-level gates. Show hosts how to compose existing predicates with logical AND in the migration guide. Any gate locks whole-document Code writes with permissionRestricted and a localized, announced reason. Never remove a restriction on mode switch.
- Code undo/redo consume draft history first. Fall back to document history only when pristine and current. Add canUndo, canRedo, undo(), redo(), undoTyping() and redoTyping(). Typing-only commands never fall back. Keep buffer values, stack resets and draft resets internal. Preserve explicit confirmed overwrite for stale drafts and recheck revision after confirmation.
- Tests cross every mutation with mounted, detached, read-only, denied, invalid and stale states where applicable. Record document identity, history, callbacks, draft and selection before/after. Exhaust the bounded typing stack while diverged and verify undo never touches the document. Test an invalid draft, stale overwrite and a second external edit while confirmation is open.

```dart
// Inside a custom Code toolbar. The session owns the undo decision.
Widget codeActions(JsonCodeSession code, JsonEditorStrings strings) {
  return ListenableBuilder(
    listenable: code,
    builder: (context, _) => Row(children: [
      TextButton(
        onPressed: code.canUndo ? () => code.undo() : null,
        child: Text(strings.edit.undo),
      ),
      TextButton(
        onPressed: code.canApply ? () => code.apply() : null,
        child: Text(strings.edit.apply),
      ),
    ]),
  );
}
```

### G5 · Permission and history contract

Use `test/headless_session_api_test.dart`, `test/controller_edit_test.dart` and `test/find_and_replace_test.dart`. Run each supported action through session, keyboard, menu and built-in control where available.

- **CMD-01** For each mutation test allowed, read-only, denied, invalid and detached. For bulk edits deny the last target. Verify zero partial commits, zero new undo entries and zero change callbacks on rejection. Check failure reason and original validation details.
- **CMD-02** Attempt replacement and beginEdit on a read-only Tree, then revoke permission mid-edit. Confirm neither path writes. Verify Code reports permissionRestricted for a host with a node gate and that the disabled state has an accessible reason.
- **CMD-03** Exhaust typing history while diverged. Undo and redo must leave document history intact. After revert, verify document fallback, with equivalent results from shortcuts and custom controls. Recheck overwrite confirmation after an intervening edit.
- **CMD-04** Distinguish zero replacements, no selection, denied, stale and detached. Confirm skip counts, substitution counts and affected rows independently. Verify successful bulk mutation creates exactly one undo entry.
- **CMD-05** For each session expose canUndo, canRedo, undo() and redo(). Tree and Table delegate to shared history after checking the active edit guard and permissions. Block document history through panes under a node gate unless the operation can authorize every affected node. Return the pane's typed result. Code follows its typing rules in §5.

**Exit** · Attach the action-by-state matrix, explicitly marking inapplicable paths. Each applicable cell has a passing test. A single bypass, lost draft or write to the wrong owner fails the gate.

## 6 · Make Table and search usable through public imports

```dart
final document = JsonDocumentController()..loadValue({
  'items': [
    {'name': 'Zoe', 'price': 3},
    {'name': 'Ada', 'price': 1},
  ],
});
final editor = JsonEditorController(
  document: document,
  initialMode: JsonEditorMode.table,
);
// Mount JsonEditor.controlled(controller: editor) first.
// Call from a toolbar action after mount, outside build.
void sortItems(JsonTableSession table) {
  final result = table.selectTarget(['items']);
  if (!result.succeeded) return; // Surface result.failure in the host.
  final price = table.columns.singleWhere(
    (c) => c.segments.length == 1 && c.segments.first == 'price',
  );
  table.setSort(price.id, ascending: true);
  table.setSearchColumn(price.id);
  table.search('3');
}
```

- selectTarget(List<Object> path) resolves a root-relative path internally. Empty path means root. Distinguish notMounted, notFound, notTabular, fixedByOptions and blockedByEdit. Selecting the current path is a no-op success. Validate before leaving the active cell and resolve again after commit. Failure preserves the previous target. On change clear old selection, sort, active row and column scope. Retain the query and rederive matches.
- Reuse the existing cached derivation. Publish an unmodifiable List<JsonTableColumn> synchronously on success, with immutable typed segments, localized label and JsonTableColumnId. Expose this ID in matches, sort and scope. Compare typed segments within the active target. Distinguish literal dotted keys, nested paths, integer indices and numeric strings. Reject foreign/stale IDs without changing state. Passing null clears sort or searches all columns. Keep encoded strings private.
- Use targetPath for typed segments and formattedTargetPath for display in sessions and status details. Test immediate column access without a pump, target option precedence, invalid cell guard, column hiding, sorting after edits and target removal.

| Intent | Common spelling | Semantics |
|---|---|---|
| Search | search, setSearchOptions, clearSearch | Immediate by default. Clear query, matches and current index, preserve options. Keep Tree debounce as explicit convenience. |
| Navigation | nextMatch, previousMatch | Wrap once, return false for no match. Retain Tree reveal, Code UTF-16 ranges and Table cell navigation. |
| Visibility | isMounted, searchVisible, setSearchVisible | Visibility survives hidden chrome. No session creation from unrelated modes. |
| Copy | String? copyTargetText() | Tree selection then focus, Table selected then active displayed row, Code exact draft. Null means no target. |
| Encoding | explicit encode methods with indent | Omitted or null uses compact JSON, empty string gives multiline zero-indent JSON, spaces indent. Never reformat raw Code copy. |
| Filtering | setFilterToMatches | Tree and Table only. Keep Tree ancestors and Table row semantics. |

Keep encoding side-effect free. Route actual clipboard writes through one command. Define a handled override separately from the success callback. Report success exactly once after a completed write and use a localized notice for failure.

### G6 · Public search, Table and copy contract

- **VIEW-01** With the Table fixture above, select items and sort immediately. Expect Ada before Zoe. Fixed options, invalid paths, scalar arrays and blocked edits return distinct failures with no silent fallback.
- **VIEW-02** Use keys 'a.b' and nested a → b, numeric string '0' and index 0. Assert unique identities. Pass IDs from a different target and after reload. Return a typed invalidColumn failure from setSort and setSearchColumn. Keep the prior state intact.
- **VIEW-03** For each pane search, advance, wrap, reverse, clear and repeat with a changed option. Include emoji, a zero-width regular expression, folded Code and filtered Table rows. Check UTF-16 offsets, bounded completion and retained options.
- **VIEW-04** Copy in sorted and filtered views, with selection, focus, active row and no target. Compare exact output bytes for compact, empty indent and spaced output. Assert one success callback per completed write and none on failure.

**Exit** · Extend `test/table_search_test.dart`, `test/table_selection_test.dart`, `test/code_search_test.dart` and `test/clipboard_editing_test.dart`. Run the Table snippet from an external fixture without importing private column types or pumping between selection and column access.

## 7 · Make chrome replaceable without losing behavior

- Remove false defaults from nullable toolbar canUndo, canRedo and isDirty. Resolve explicit override, then document, then false. Explicit false must win. Listen to borrowed document changes when using fallback state. Retain read-only gating.
- Give JsonEditorToolbarDetails the complete action set, modeActions, undo/redo tooltips, enabled states, strings and style. Offer JsonEditorToolbar.fromDetails(details). Use the same constructor internally. Test custom rebuilding preserves the Table picker, Code typing history, status and pinned Apply/Revert at narrow widths.
- Follow the repository default of true for all applicable show flags. Make showSearchBar control whether the built-in slot is available. Keep searchVisible as separate open state, initially false to preserve the published collapsed layout. Add initiallySearchVisible for explicitly open search. When the slot is suppressed, shortcuts still update the session and invoke visibility callbacks for external chrome. Document both states in README, changelog and examples. Test all four combinations, including builder invocation counts.
- Use shared toolbar, find bar, notices, content, selection and status order. Keep compact Code commit controls with hidden toolbar. Supply replaceFocusNode consistently and disable replace expansion and callbacks when restricted. Use the configured Table breakpoint. Keep autofocus false on initial embedding, transfer focus after an explicit successful user mode switch and preserve it on refusal.
- Standardize on mode and statusBar names. Replace JsonTreeFooter, JsonTreeFooterDetails and JsonTreeFooterBuilder with JsonTreeStatusBar, JsonTreeStatusBarDetails and JsonTreeStatusBarBuilder. Retain breadcrumb behavior and remove old exports. Style the mode toggle through the same resolved style as its host. Verify no toolbar label truncation, directional focus, keyboard shortcuts and accessible names.

```dart
JsonEditor.controlled(
  controller: editor,
  showSearchBar: true,
  initiallySearchVisible: true,
  toolbarBuilder: (context, details, defaultWidget) =>
      JsonEditorToolbar.fromDetails(details),
)
```

### Consumer migration checklist

| Previous use | Replacement |
|---|---|
| JsonDocument.parse(map) or parse(decodedString) | JsonDocument.fromValue(map) or fromValue(decodedString). Use parse only for encoded source. |
| Passing JSON source as widget data | Use JsonTree.source(source: text) or the equivalent pane constructor. Passing data: text now displays a string. |
| Mixed controller input | Use loadValue for decoded objects and load for source, including the async equivalents. |
| JsonTreeFooter family | JsonTreeStatusBar family. The builder still receives the default breadcrumb. |
| Published JsonTreeController | JsonDocumentController for data/history plus JsonTreeSession for view state. Dispose session first. |
| Published JsonTreeStyle, JsonTreeTheme and JsonTreeStrings | JsonEditorStyle, JsonEditorTheme and JsonEditorStrings. Document constructor field mappings. |
| Published showSearchBar: true to start open | initiallySearchVisible: true with slot enabled. For permanently custom search set showSearchBar: false. |
| Development Code/Table sessions without owner | Pass document at construction. Create a fresh session when changing controllers. |
| Development selectTarget with generation and owner | Pass the typed path. Read columns from the result state. |
| Development setSearchQuery, nextSearchMatch, previousSearchMatch | search, nextMatch, previousMatch on all panes. Use setSearchOptions before querying. |
| Code copyText or Tree encodeCopyTarget | copyTargetText() for common copy. Retain explicit encoders for formatting. |
| Direct document undo in Code toolbar | code.undo() guarded by code.canUndo. |
| Tree or Table option-level permissions | Compose gates on the enclosing editor or standalone pane. |
| Public construction of render details | Use builder-supplied details and wrap defaultWidget or rebuild from details. |

Update the showcase first as a consumer. Run it with only public imports and all built-in chrome hidden. Remove dead enum reasons only after mapping every command outcome. Preserve public helpers with independent consumer value. Wire unused icon/string overrides into their intended controls or explicitly retire them in this migration.

### G7 · Chrome and migration contract

| ID | Check | Pass criterion |
|---|---|---|
| UI-01 | Compare default toolbar with fromDetails, including true, false and omitted overrides. | Same enabled state, callbacks, picker and tooltips. A document change updates both. |
| UI-02 | Cross showSearchBar and searchVisible in every pane and host. | Only true/true builds the slot. A hidden slot never invokes its builder. Shortcuts update state even when hidden. |
| UI-03 | Suppress all bars in narrow RTL layout with large text. | Apply, Revert and Cancel remain keyboard and screen-reader accessible. No overflow, clipped action or focus theft. |
| UI-04 | Compile and operate the migrated showcase using public imports. | Custom chrome exercises copy, search, history, edits and guarded transitions without private state or polling. |
| UI-05 | Migrate the pinned 0.4 consumer following the guide alone. | The migrated fixture passes equivalent behavior checks. No compatibility shim remains. |

**Exit** · Run `test/slot_builders_test.dart`, `test/ui_consistency_test.dart`, `test/rtl_text_ordering_test.dart` and example tests. Attach the migration diff, semantics results and guide. Proceed to G9 for 0.7.

## 8 · Finish theme, localization and accessibility

Settle known public signatures in G3. Complete the visual and localization refinements in 0.8. Accessibility regressions in changed UI block the release that introduces them.

- Resolve explicit pane overrides, editor style, inherited theme and adaptive defaults in that order. Derive Code guides from shared guides unless overridden. One effective visibility flag. Document Tree-only selection and animation properties. Route shared commands through JsonEditorIcons. Use a neutral boolean token distinguishable from errors.
- Test light, dark, high contrast, absent MediaQuery and custom schemes. Check foreground/background pairs against the package contrast tests. Cover nullable interpolation endpoints, copyWith/clear, equality and hash parity. Add diagnostic descriptions for complex styles where useful. Avoid logging document content.
- Provide JsonEditorStrings.of(context), script-aware locale resolution and count callbacks that can represent zero, one, few, many and other forms. Keep existing English defaults. Resolve schema messages from stable codes and structured arguments in Flutter while retaining English fallback in pure Dart. Cover missing translations and interpolation. Route notices, copy errors, disabled reasons and semantic announcements through strings.
- Test RTL, large text, high contrast, keyboard-only operation, focus restoration after dialogs and screen-reader announcements. Include wide and narrow layouts and the showcase. No additional row-level focus, layout or semantics wrappers without profiling.

### G8 · Appearance and language contract

- **UX-01** Exercise theme resolution with no override, shared override and pane override. Verify every advertised command icon and guide override at the point of rendering. Test endpoint equality and copyWith clearing.
- **UX-02** Test English fallback, a script-sensitive locale, RTL and a custom plural function at 0, 1, 2, 5 and 11. Override a schema message and verify the core code stays unchanged.
- **UX-03** Run keyboard and screen-reader flows for search, refusal, copy failure, edit confirmation and returning focus. Capture contrast results, focus order and semantic labels. Repeat at 200% text scale and narrow width.

**Exit** · Extend `test/theme_test.dart`, `test/token_styles_test.dart` and `test/core_and_delegate_test.dart`. Attach automated results plus manual assistive-technology observations. Resolve every inaccessible action before sign-off.

## 9 · Release verification and sign-off

Run focused regressions and analysis with each work package. Before publishing, run the full repository matrix from a clean checkout.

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
flutter drive --profile -d macos --driver=test_driver/perf_driver.dart \
  --target=integration_test/scroll_perf_test.dart
```

- Compile the examples above as complete external fixtures with imports and lifecycle scaffolding. Test both public barrels, including a plain Dart process with no Flutter imports. Check the published archive contains intended files only. Keep the design plan outside the package archive.
- Run release-mode invalid input tests and bounded deep JSON fixtures. Compare scrolling, memory, typing and search with the recorded baseline on identical hardware. Investigate reproducible regressions before release. Assert the Code field stays windowed, session creation stays lazy and metadata changes never rerun schema validation.
- Trial two independent consumers, one controlled multi-pane host and one custom toolbar host. Test shared undo, independent selection, guarded transitions, rekeying, stale drafts and disposal. Document expected failed actions. Review the API snapshot, including exhaustive switches, with migration examples for every intentional break.
- Freeze only after all gates pass, documentation has zero warnings, publish diagnostics are explained and no known permission bypass, cross-document write, silent draft loss or disconnected handler remains.

### G9 · Candidate acceptance

- **REL-01** Run every command above on the exact release candidate. Retain logs, lockfile resolution, toolchain versions, archive file list and API diff. Current CI covers the main package and example checks. Attach separate benchmark, consumer, release-mode and macOS profile evidence until automated.
- **REL-02** Compare five measured runs after warm-up on the same device, SDK, build mode and fixture. Record median elapsed time and available frame timing percentiles per pane. As an initial project budget, investigate any slowdown over 10%. Repeat paired measurements. A repeatable regression above that threshold blocks release until fixed or the budget is explicitly revised with measured justification. Structural violations such as a full-draft field always fail.
- **REL-03** Require zero analyzer issues, failed tests, documentation warnings, unexplained public changes and publish errors or warnings. Record version hints separately. Confirm the archive excludes internal planning files and includes the migration guide. Test the packaged contents in a consumer outside the repository.
- **REL-04** For 1.0, compile the last accepted 0.9 consumer fixtures unchanged against the candidate. Exercise both real workflows with no private imports. Resolve outstanding permission, ownership, stale-state, draft-loss, performance and accessibility defects. Any newly required migration returns to a pre-1.0 minor.

**Exit** · Attach a release decision listing candidate SHA, applicable gate states, migration guide, known limitations and supporting evidence. Only all applicable PASS results permit release. A blocked platform check remains BLOCKED. If a defect is discovered after publishing, preserve the last working version, issue a compatible correction where possible and reserve further breaks for the next permitted version boundary.

## Release decision template

Copy this block into the release checklist. Track each ID from the gate tables separately in the evidence record above.

```text
Version / candidate SHA / published baseline
SDK / device / fixture versions
Required gates / PASS count / blocked or failed IDs
API diff / migration guide / consumer fixture results
Analysis / tests / docs / archive / performance reports
Known limitations / impact / follow-up
Decision (HOLD or RELEASE) / reviewer / date
```

Start at HOLD. For example, a passing widget suite with LIFE-02 untested is HOLD. A documentation-only change after verification requires rerunning the archive and documentation checks and confirming the tested code is unchanged.

## Review decisions

Claude Opus 5.5 at High challenged the draft and reported reproductions against a scratch export of HEAD. Adopted one breaking migration, activation-aware binding ownership, guard cleanup through the old owner, lifetime document binding, explicit undo fallback conditions, and synchronous Table column access. The initial scalar array example was replaced with an array of objects. Keep the repository's search-slot default and separate initial visibility to preserve collapsed startup. Treat reverse disposal as defensive coverage.

Gemini 4 Neon at High could not run on either configured connection because both reported quota exhaustion. No Gemini endorsement is assumed. The contracts above cover lifetime binding, search migration and typed Table identity through consumer tests.

