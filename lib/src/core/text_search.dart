import 'package:meta/meta.dart';

import 'json_search_options.dart';
import 'search_pattern.dart';

/// One match in a plain text source, as UTF-16 code-unit offsets.
///
/// Dart string indices are UTF-16 code units, so these offsets line up
/// directly with `TextSelection` offsets in the Code editor.
@immutable
class JsonTextMatch {
  /// Creates a match.
  const JsonTextMatch(this.start, this.end);

  /// Start offset in UTF-16 code units (inclusive), matching Dart string
  /// indices and `TextSelection` offsets.
  final int start;

  /// End offset in UTF-16 code units (exclusive); equal to [start] for a
  /// zero-width match.
  final int end;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTextMatch && start == other.start && end == other.end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'JsonTextMatch($start, $end)';
}

/// Compiles [query] for a multiline-capable plain-text search.
SearchPattern _compile(String query, JsonSearchOptions options) =>
    compileSearchPattern(query, options, dotAll: true);

/// Finds every match of [query] in [source] with [options].
///
/// Matching follows the tree search rules (case sensitivity, Unicode-aware
/// whole-word boundaries, validated regex with the pattern-length limit),
/// except that `.` also matches line breaks so matches can span lines.
/// An empty query matches nothing; an invalid pattern returns its error.
@internal
({List<JsonTextMatch> matches, String? error}) findTextMatches(
  String source,
  String query,
  JsonSearchOptions options,
) {
  if (query.isEmpty) return (matches: const [], error: null);
  final compiled = _compile(query, options);
  final pattern = compiled.regExp;
  if (pattern == null) return (matches: const [], error: compiled.error);
  return (
    matches: [
      for (final match in pattern.allMatches(source))
        JsonTextMatch(match.start, match.end),
    ],
    error: null,
  );
}

/// Replaces every match of [query] in [source] from one snapshot.
///
/// Zero-width matches are safe: Dart's `allMatches` advances past each
/// empty match, and the substitution below only ever moves forward over
/// the snapshot, so replacement text is never rescanned. When
/// [JsonSearchOptions.regex] is set, capture references (`$&`, `$0`,
/// `$1`-`$9`, `$$`) in [replacement] are expanded per match.
///
/// Each replacement is reported as its snapshot range plus the expanded
/// replacement length, so callers can map caret/selection offsets through
/// the substitution with [mapOffsetThroughReplacements].
@internal
({
  String text,
  int count,
  String? error,
  List<({int start, int end, int replacementLength})> replacements,
})
replaceAllTextMatches(
  String source,
  String query,
  String replacement,
  JsonSearchOptions options,
) {
  if (query.isEmpty) {
    return (text: source, count: 0, error: null, replacements: const []);
  }
  final compiled = _compile(query, options);
  final pattern = compiled.regExp;
  if (pattern == null) {
    return (
      text: source,
      count: 0,
      error: compiled.error,
      replacements: const [],
    );
  }
  final buffer = StringBuffer();
  final replacements = <({int start, int end, int replacementLength})>[];
  var last = 0;
  var count = 0;
  for (final match in pattern.allMatches(source)) {
    buffer.write(source.substring(last, match.start));
    final expanded = options.regex
        ? expandRegexReplacement(match, replacement)
        : replacement;
    buffer.write(expanded);
    replacements.add((
      start: match.start,
      end: match.end,
      replacementLength: expanded.length,
    ));
    last = match.end;
    count++;
  }
  if (count == 0) {
    return (text: source, count: 0, error: null, replacements: const []);
  }
  buffer.write(source.substring(last));
  return (
    text: buffer.toString(),
    count: count,
    error: null,
    replacements: replacements,
  );
}

/// Maps a snapshot [offset] through [replacements] (snapshot ranges from
/// [replaceAllTextMatches]) to the corresponding offset in the new text.
///
/// Offsets before a replacement keep their position (shifted by earlier
/// replacements), offsets at its boundaries land at the replacement's
/// boundaries, and offsets inside a replaced range scale proportionally
/// into the replacement text so the caret stays on the same logical text.
@internal
int mapOffsetThroughReplacements(
  int offset,
  List<({int start, int end, int replacementLength})> replacements,
) {
  var delta = 0;
  for (final replacement in replacements) {
    final replacementStart = replacement.start + delta;
    if (offset <= replacement.start) return offset + delta;
    if (offset >= replacement.end) {
      delta +=
          replacement.replacementLength - (replacement.end - replacement.start);
      continue;
    }
    final span = replacement.end - replacement.start;
    return replacementStart +
        ((offset - replacement.start) * replacement.replacementLength) ~/ span;
  }
  return offset + delta;
}

/// Replaces only the match at [index] (snapshot order) in [source].
///
/// Returns the new text plus the range the replacement occupies in it so
/// callers can place the caret. Capture references expand as in
/// [replaceAllTextMatches].
@internal
({String text, int start, int end, String? error})? replaceTextMatchAt(
  String source,
  String query,
  String replacement,
  JsonSearchOptions options,
  int index,
) {
  if (query.isEmpty || index < 0) return null;
  final compiled = _compile(query, options);
  final pattern = compiled.regExp;
  if (pattern == null) return null;
  Match? target;
  var i = 0;
  for (final match in pattern.allMatches(source)) {
    if (i == index) {
      target = match;
      break;
    }
    i++;
  }
  if (target == null) return null;
  final expanded = options.regex
      ? expandRegexReplacement(target, replacement)
      : replacement;
  final text =
      source.substring(0, target.start) +
      expanded +
      source.substring(target.end);
  return (
    text: text,
    start: target.start,
    end: target.start + expanded.length,
    error: null,
  );
}
