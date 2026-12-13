import 'package:meta/meta.dart';

import 'json_tree_search_options.dart';

/// A compiled search pattern or the reason it could not be compiled.
@immutable
@internal
class SearchPattern {
  /// Creates a pattern result.
  const SearchPattern({this.regExp, this.error});

  /// The compiled pattern, or `null` when [error] is set.
  final RegExp? regExp;

  /// Human-readable compilation error, or `null` on success.
  final String? error;
}

/// Compiles [query] with [options] into a [RegExp].
///
/// Shared by `SearchState` and the find-and-replace core so both match text
/// with exactly the same rules: literal queries are escaped, whole-word
/// matching uses Unicode-aware boundaries, and regex patterns are validated
/// before and after wrapping. Returns a [SearchPattern] whose [SearchPattern.error]
/// mirrors the messages the search bar shows.
@internal
SearchPattern compileSearchPattern(
  String query,
  JsonTreeSearchOptions options, {
  bool dotAll = false,
}) {
  if (options.regex && query.length > options.maxPatternLength) {
    return SearchPattern(
      error:
          'Regex pattern exceeds the maximum length of '
          '${options.maxPatternLength} characters.',
    );
  }
  var pattern = options.regex ? query : RegExp.escape(query);
  // Validate the raw pattern first. Wrapping an invalid pattern such as `[`
  // in a non-capturing group can turn it into a syntactically valid pattern,
  // which would hide the user's error.
  try {
    RegExp(
      pattern,
      caseSensitive: options.caseSensitive,
      unicode: true,
      dotAll: dotAll,
    );
  } on FormatException catch (error) {
    return SearchPattern(error: error.message);
  }
  if (options.wholeWord && pattern.isNotEmpty) {
    // Unicode-aware boundaries: letters, digits, and underscore are word
    // characters regardless of script. Applied to every pattern (including
    // regex patterns such as \d+) so "a123b" is not a whole-word match.
    pattern = '(?<![\\p{L}\\p{N}_])(?:$pattern)(?![\\p{L}\\p{N}_])';
  }
  if (hasNestedQuantifiedGroup(pattern)) {
    return const SearchPattern(
      error:
          'Regex pattern contains a quantified group with a nested '
          'quantifier and was rejected.',
    );
  }
  try {
    return SearchPattern(
      regExp: RegExp(
        pattern,
        caseSensitive: options.caseSensitive,
        unicode: true,
        dotAll: dotAll,
      ),
    );
  } on FormatException catch (error) {
    return SearchPattern(error: error.message);
  }
}

/// Expands `$&`, `$0`, `$1`-`$9`, and `$$` in [replacement] for [match].
///
/// Shared by the tree find-and-replace core and the plain-text search used
/// by Code and Table.
@internal
String expandRegexReplacement(Match match, String replacement) {
  final buffer = StringBuffer();
  for (var i = 0; i < replacement.length; i++) {
    final char = replacement[i];
    if (char != r'$' || i + 1 >= replacement.length) {
      buffer.write(char);
      continue;
    }
    final next = replacement[i + 1];
    if (next == r'$') {
      buffer.write(r'$');
      i++;
    } else if (next == '&' || next == '0') {
      buffer.write(match[0] ?? '');
      i++;
    } else if (next.codeUnitAt(0) >= 0x31 && next.codeUnitAt(0) <= 0x39) {
      final group = int.parse(next);
      if (group <= match.groupCount) {
        buffer.write(match.group(group) ?? '');
      } else {
        // Out-of-range capture references stay literal instead of throwing.
        buffer.write(r'$');
        buffer.write(next);
      }
      i++;
    } else {
      buffer.write(char);
    }
  }
  return buffer.toString();
}

/// Conservative guard against shapes like `(a+)+`, `(a*)*`, or `(a+)*`,
/// where a quantified group's body already contains a quantifier.
///
/// This is deliberately a text scan, not a full regex parser: escaped
/// characters and character classes are skipped so literal searches and
/// patterns such as `[+]` never trigger a false positive.
@internal
bool hasNestedQuantifiedGroup(String pattern) {
  final groupHasQuantifier = <bool>[];
  var inClass = false;
  var escaped = false;
  for (var i = 0; i < pattern.length; i++) {
    final char = pattern[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (char == r'\') {
      escaped = true;
      continue;
    }
    if (inClass) {
      if (char == ']') inClass = false;
      continue;
    }
    if (char == '[') {
      inClass = true;
      continue;
    }
    if (char == '(') {
      groupHasQuantifier.add(false);
      continue;
    }
    if (char == ')') {
      final hadQuantifier = groupHasQuantifier.isEmpty
          ? false
          : groupHasQuantifier.removeLast();
      if (hadQuantifier && _isQuantifierAt(pattern, i + 1)) return true;
      if (hadQuantifier && groupHasQuantifier.isNotEmpty) {
        groupHasQuantifier[groupHasQuantifier.length - 1] = true;
      }
      continue;
    }
    // `?` directly after `(` is a group modifier (?:, ?=, ?!, ?<=, ?<!),
    // not a quantifier.
    if (char == '?' && i > 0 && pattern[i - 1] == '(') continue;
    if (_isQuantifierAt(pattern, i)) {
      if (groupHasQuantifier.isNotEmpty) {
        groupHasQuantifier[groupHasQuantifier.length - 1] = true;
      }
      final close = char == '{' ? pattern.indexOf('}', i + 1) : -1;
      if (close != -1) i = close;
    }
  }
  return false;
}

/// Whether a quantifier starts at [index] in [pattern].
bool _isQuantifierAt(String pattern, int index) {
  if (index >= pattern.length) return false;
  final char = pattern[index];
  if (char == '+' || char == '*' || char == '?') return true;
  if (char != '{') return false;
  final close = pattern.indexOf('}', index + 1);
  if (close <= index + 1) return false;
  for (var i = index + 1; i < close; i++) {
    final digit = pattern.codeUnitAt(i);
    final isDigit = digit >= 0x30 && digit <= 0x39;
    if (!isDigit && digit != 0x2C) return false;
  }
  return true;
}
