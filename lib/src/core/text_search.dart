import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'json_search_options.dart';
import 'search_pattern.dart';

/// One match in a plain text source, as UTF-16 code-unit offsets.
///
/// Dart string indices are UTF-16 code units, so these offsets line up
/// directly with `TextSelection` offsets in the Code editor.
@immutable
final class JsonTextMatch {
  /// Creates a match.
  const JsonTextMatch(this.start, this.end)
    : assert(start >= 0, 'start must not be negative'),
      assert(end >= start, 'end must not precede start');

  /// Start offset in UTF-16 code units (inclusive), matching Dart string
  /// indices and `TextSelection` offsets.
  final int start;

  /// End offset in UTF-16 code units (exclusive); equal to [start] for a
  /// zero-width match.
  final int end;

  /// Number of UTF-16 code units spanned by this match.
  int get length => end - start;

  /// Whether this match spans zero code units (`start == end`).
  bool get isEmpty => start == end;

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

/// Precompiled linear-time O(n + m) case-insensitive ASCII literal matcher
/// using Knuth-Morris-Pratt (KMP) prefix tables, with zero lowercase-string
/// allocation.
///
/// Queries or sources containing non-ASCII code units (`>= 0x80`) yield `null`
/// so callers fall back to `RegExp(..., unicode: true)` for Unicode case
/// folding.
@internal
final class AsciiCaseInsensitivePattern {
  AsciiCaseInsensitivePattern._(this._queryLower, this._lps);

  static const int _kNoMatch = -1;
  static const int _kNonAscii = -2;

  final Uint8List _queryLower;
  final Int32List? _lps;

  /// Compiles [query] for repeated ASCII case-insensitive searches, or returns
  /// `null` when [query] is empty or contains non-ASCII code units (`>= 0x80`).
  static AsciiCaseInsensitivePattern? tryCompile(String query) {
    final qLen = query.length;
    if (qLen == 0) return null;
    final lower = Uint8List(qLen);
    for (var i = 0; i < qLen; i++) {
      final c = query.codeUnitAt(i);
      if (c >= 0x80) return null;
      lower[i] = (c >= 0x41 && c <= 0x5A) ? c + 32 : c;
    }
    Int32List? lps;
    if (qLen > 1) {
      final table = Int32List(qLen);
      var len = 0;
      var i = 1;
      while (i < qLen) {
        if (lower[i] == lower[len]) {
          len++;
          table[i] = len;
          i++;
        } else if (len != 0) {
          len = table[len - 1];
        } else {
          table[i] = 0;
          i++;
        }
      }
      lps = table;
    }
    return AsciiCaseInsensitivePattern._(lower, lps);
  }

  /// Returns `true` if [source] contains at least one match, `false` if all
  /// code units are ASCII and none match, or `null` if a non-ASCII code unit
  /// (`>= 0x80`) is encountered before any match.
  bool? hasMatch(String source) {
    final hit = _indexOf(source, 0);
    if (hit == _kNonAscii) return null;
    return hit >= 0;
  }

  /// Finds all non-overlapping matches in [source], or returns `null` if any
  /// code unit in [source] is non-ASCII (`>= 0x80`).
  List<JsonTextMatch>? findAll(String source) {
    final first = _indexOf(source, 0);
    if (first == _kNonAscii) return null;
    if (first == _kNoMatch) return const [];
    final qLen = _queryLower.length;
    final matches = <JsonTextMatch>[JsonTextMatch(first, first + qLen)];
    var offset = first + qLen;
    while (true) {
      final hit = _indexOf(source, offset);
      if (hit == _kNonAscii) return null;
      if (hit == _kNoMatch) return matches;
      matches.add(JsonTextMatch(hit, hit + qLen));
      offset = hit + qLen;
    }
  }

  int _indexOf(String source, int start) {
    final sLen = source.length;
    final qLen = _queryLower.length;
    if (sLen - start < qLen) {
      for (var i = start; i < sLen; i++) {
        if (source.codeUnitAt(i) >= 0x80) return _kNonAscii;
      }
      return _kNoMatch;
    }
    if (qLen == 1) {
      final target = _queryLower[0];
      for (var i = start; i < sLen; i++) {
        final raw = source.codeUnitAt(i);
        if (raw >= 0x80) return _kNonAscii;
        final c = (raw >= 0x41 && raw <= 0x5A) ? raw + 32 : raw;
        if (c == target) return i;
      }
      return _kNoMatch;
    }
    final lps = _lps!;
    var i = start;
    var j = 0;
    while (i < sLen) {
      final raw = source.codeUnitAt(i);
      if (raw >= 0x80) return _kNonAscii;
      final c = (raw >= 0x41 && raw <= 0x5A) ? raw + 32 : raw;
      if (c == _queryLower[j]) {
        i++;
        j++;
        if (j == qLen) return i - qLen;
      } else if (j != 0) {
        while (true) {
          j = lps[j - 1];
          if (c == _queryLower[j]) {
            i++;
            j++;
            break;
          }
          if (j == 0) {
            i++;
            break;
          }
        }
      } else {
        i++;
      }
    }
    return _kNoMatch;
  }
}

/// Literal case-insensitive ASCII search without regex or lowercase-string
/// allocation. Returns `null` when either [source] or [query] contains
/// non-ASCII code units (`>= 0x80`) so Unicode case folding falls back to
/// `RegExp(..., unicode: true)`.
@internal
List<JsonTextMatch>? tryFindAsciiCaseInsensitiveLiteralMatches(
  String source,
  String query,
) {
  if (query.isEmpty) return const [];
  return AsciiCaseInsensitivePattern.tryCompile(query)?.findAll(source);
}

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
  if (!options.regex && !options.wholeWord) {
    if (options.caseSensitive) {
      final matches = <JsonTextMatch>[];
      final step = query.length;
      var offset = 0;
      while (true) {
        final hit = source.indexOf(query, offset);
        if (hit < 0) break;
        matches.add(JsonTextMatch(hit, hit + step));
        offset = hit + step;
      }
      return (matches: matches, error: null);
    }
    final asciiMatches = tryFindAsciiCaseInsensitiveLiteralMatches(
      source,
      query,
    );
    if (asciiMatches != null) {
      return (matches: asciiMatches, error: null);
    }
  }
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

/// Replaces all matches of an already-compiled [pattern] in [source] in a
/// single snapshot pass without recompiling per cell.
@internal
({
  String text,
  int count,
  List<({int start, int end, int replacementLength})> replacements,
})
replaceAllWithPattern(
  String source,
  RegExp pattern,
  String replacement, {
  required bool regex,
}) {
  final buffer = StringBuffer();
  final replacements = <({int start, int end, int replacementLength})>[];
  var last = 0;
  var count = 0;
  for (final match in pattern.allMatches(source)) {
    buffer.write(source.substring(last, match.start));
    final expanded = regex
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
    return (text: source, count: 0, replacements: const []);
  }
  buffer.write(source.substring(last));
  return (text: buffer.toString(), count: count, replacements: replacements);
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
  final result = replaceAllWithPattern(
    source,
    pattern,
    replacement,
    regex: options.regex,
  );
  return (
    text: result.text,
    count: result.count,
    error: null,
    replacements: result.replacements,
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
  int index, {
  JsonTextMatch? knownMatch,
}) {
  if (query.isEmpty || index < 0) return null;
  if (knownMatch != null &&
      !options.regex &&
      knownMatch.start >= 0 &&
      knownMatch.end >= knownMatch.start &&
      knownMatch.end <= source.length) {
    final text = source.replaceRange(
      knownMatch.start,
      knownMatch.end,
      replacement,
    );
    return (
      text: text,
      start: knownMatch.start,
      end: knownMatch.start + replacement.length,
      error: null,
    );
  }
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
  final text = source.replaceRange(target.start, target.end, expanded);
  return (
    text: text,
    start: target.start,
    end: target.start + expanded.length,
    error: null,
  );
}
