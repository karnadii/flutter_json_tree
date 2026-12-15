# REL-01 and BASE-01 evidence

Candidate: `bb0c4ea` (parent `7dd27a9`), clean working tree. Baseline: `74b4d64`, extracted with `git archive` into an empty directory.

## Toolchain

- Flutter 3.50.2 • channel stable • https://github.com/flutter/flutter.git
- Dart SDK version: 3.14.2 (stable) (Tue Dec 1 00:07:37 2026 -0800) on "macos_x64"
- macOS profile drive on this host (`-d macos`)
- Resolved: material_ui 1.12.0, meta 1.19.0 (root `pubspec.lock` is not tracked; versions recorded here)

## BASE-01: clean `74b4d64`

| Command | Exit | Result |
|---|---|---|
| `flutter pub get` | 0 | resolved |
| `flutter analyze --fatal-infos lib test benchmark` | 0 | No issues found! |
| `flutter test` | 0 | +986: All tests passed! |

The baseline has no failing check. Attribution: every later change is in the patch inventory `git diff --stat 74b4d64 bb0c4ea` (139 files, 15772 insertions, 2721 deletions). The failures noted during review (editor switches without `JsonExtractSubtreeEdit`, `invalidArrayIndex`, nullable operands) were in the uncommitted work, not in `74b4d64`.

## REL-01: candidate `bb0c4ea`

| Command | Exit | Result |
|---|---|---|
| `flutter pub get` | 0 | resolved |
| `dart format --output=none --set-exit-if-changed .` | 0 | Formatted 171 files (0 changed) in 1.52 seconds. |
| `flutter analyze --fatal-infos lib test benchmark` | 0 | No issues found! |
| `flutter test` | 0 | +1066: All tests passed! |
| `flutter test benchmark/json_tree_benchmark_test.dart` | 0 | +3: All tests passed! |
| `dart doc --dry-run` | 0 | Found 0 warnings and 0 errors. |
| `dart pub publish --dry-run` | 0 | Package has 0 warnings and 1 hint. (one version hint: 0.4.0 to 0.7.0) |
| example `flutter pub get` | 0 | resolved |
| example `dart format --output=none --set-exit-if-changed .` | 0 | Formatted 13 files (0 changed) in 0.15 seconds. |
| example `flutter analyze --fatal-infos` | 0 | No issues found! |
| example `flutter test` | 0 | +7: All tests passed! |
| example `flutter build web --release --wasm --base-href /flutter_json_tree/` | 0 | built `build/web` |
| example `flutter drive --profile -d macos … scroll_perf_test.dart` | 0 | flutter: 00:25 +9: All tests passed! |

Archive file list: [archive-files-0.7.0.txt](archive-files-0.7.0.txt) (292 files, matches the pub dry-run tree). API diff: [../api/diff-0.4.0-0.7.0.md](../api/diff-0.4.0-0.7.0.md). Example resolution is in `example/pubspec.lock` if tracked, otherwise as resolved on the date of this run.

The benchmark line printed by `json_tree_benchmark_test.dart` is a smoke test run after the full suite, not a baseline comparison. REL-02 needs five warm runs on identical hardware.
