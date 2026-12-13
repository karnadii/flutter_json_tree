import 'package:meta/meta.dart';

import 'json_tree_search_options.dart';
import 'search_pattern.dart';

/// One match in a plain text source, as UTF-16 code-unit offsets.
///
/// Dart string indices are UTF-16 code units, so these offsets line up
/// directly with `TextSelection` offsets in the Code editor.
@immutable
class TextSearchMatch {
  /// Creates a match.
  const TextSearchMatch(this.start, this.end);

  /// Start offset (inclusive).
  final int start;

  /// End offset (exclusive); equal to [start] for a zero-width match.
  final int end;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TextSearchMatch && start == other.start && end == other.end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'TextSearchMatch($start, $end)';
}

/// Compiles [query] for a multiline-capable plain-text search.
SearchPattern _compile(String query, JsonTreeSearchOptions options) =>
    compileSearchPattern(query, options, dotAll: true);

/// Finds every match of [query] in [source] with [options].
///
/// Matching follows the tree search rules (case sensitivity, Unicode-aware
/// whole-word boundaries, validated regex with the pattern-length limit),
/// except that `.` also matches line breaks so matches can span lines.
/// An empty query matches nothing; an invalid pattern returns its error.
@internal
({List<TextSearchMatch> matches, String? error}) findTextMatches(
  String source,
  String query,
  JsonTreeSearchOptions options,
) {
  if (query.isEmpty) return (matches: const [], error: null);
  final compiled = _compile(query, options);
  final pattern = compiled.regExp;
  if (pattern == null) return (matches: const [], error: compiled.error);
  return (
    matches: [
      for (final match in pattern.allMatches(source))
        TextSearchMatch(match.start, match.end),
    ],
    error: null,
  );
}

/// Replaces every match of [query] in [source] from one snapshot.
///
/// Zero-width matches are safe: Dart's `allMatches` advances past each
/// empty match, and the substitution below only ever moves forward over
/// the snapshot, so replacement text is never rescanned. When
/// [JsonTreeSearchOptions.regex] is set, capture references (`$&`, `$0`,
/// `$1`-`$9`, `$$`) in [replacement] are expanded per match.
@internal
({String text, int count, String? error}) replaceAllTextMatches(
  String source,
  String query,
  String replacement,
  JsonTreeSearchOptions options,
) {
  if (query.isEmpty) return (text: source, count: 0, error: null);
  final compiled = _compile(query, options);
  final pattern = compiled.regExp;
  if (pattern == null) return (text: source, count: 0, error: compiled.error);
  final buffer = StringBuffer();
  var last = 0;
  var count = 0;
  for (final match in pattern.allMatches(source)) {
    buffer.write(source.substring(last, match.start));
    buffer.write(
      options.regex ? expandRegexReplacement(match, replacement) : replacement,
    );
    last = match.end;
    count++;
  }
  if (count == 0) return (text: source, count: 0, error: null);
  buffer.write(source.substring(last));
  return (text: buffer.toString(), count: count, error: null);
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
  JsonTreeSearchOptions options,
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
