# Public API inventory: 0.4.0 baseline vs 0.7.0 candidate

Evidence for BASE-01, BASE-02, BASE-03 and API-03 in [api-stability-plan.md](api-stability-plan.md). This directory is excluded from the pub archive.

## Baseline

| Item | Value |
|---|---|
| Published baseline | `flutter_json_tree` 0.4.0 |
| Archive | `https://pub.dev/api/archives/flutter_json_tree-0.4.0.tar.gz` |
| SHA-256 | `cde5085118302690b069fd69822fb49a81e71fd627763690dc7097cb56103e77` |
| Candidate | working tree on top of `74b4d64`, version 0.7.0 |
| Toolchain | Dart 3.14 / Flutter 3.50.2, `analyzer` 14.7.0 |

## Method

`tool/api_inventory` resolves both barrels (`flutter_json_tree.dart` and `flutter_json_tree_core.dart`) and prints every exported symbol with its class modifiers, supertypes, public constructors, fields, methods, parameter names, types, defaults and `@internal` markers. Snapshots live in `api/0.4.0.txt` and `api/0.7.0.txt`. The member-level diff is `api/diff-0.4.0-0.7.0.md`.

```bash
cd docs/tool/api_inventory && dart pub get
dart run bin/inventory.dart /path/to/checkout > snapshot.txt
python3 -I summarize.py   # expects old.txt and new.txt beside it
```

## Classification (BASE-02)

| Class | Count | Disposition |
|---|---|---|
| Exported in 0.4.0 | 84 | |
| Retained unchanged | 27 | Kept |
| Changed | 24 | Narrowed (`final`), signature or parameter changes, all listed in the diff and `MIGRATION.md` |
| Removed | 33 | Every one has a replacement in `MIGRATION.md`; none removed without one |
| Added in 0.7.0 | 79 | Sessions, typed results, columns, `JsonTreeOptions` family, `JsonExtractSubtreeEdit` and related |
| Exported in 0.7.0 | 130 | |

Removed symbols and their replacements:

- Renamed to shared `JsonEditor*` or `Json*` types (29): the style, theme, palette, metrics, icons, token style, guide, selection indicator, size, strings, value display, value typing, edit action, search options, path format, row actions, selection bar placement, and edit bar families. See "Renamed types" in `MIGRATION.md`.
- `JsonTreeController` is `JsonDocumentController` plus `JsonTreeSession`.
- `JsonTreeFooter`, `JsonTreeFooterDetails` and `JsonTreeFooterBuilder` are the `JsonTreeStatusBar` family.

## Parameter-level change: `JsonTree`

All 36 parameters removed from the 0.4.0 `JsonTree` constructor are accounted for. 32 moved into `JsonTreeOptions`; `showEditBar`, `editBarBuilder`, `showFooter` and `footerBuilder` were renamed to `showToolbar`, `toolbarBuilder`, `showStatusBar` and `statusBarBuilder`. Nothing was dropped.

## Intentional extension points (API-03)

Only `JsonEditorStrings` and `JsonEditorEditStrings` are exported as open classes. Localizations can extend them. Every other exported model, controller, session, result and edit type is `final`, and `JsonEdit` is `sealed`. Barrels use explicit `show` lists, except `flutter_json_tree.dart` re-exporting the core barrel.

