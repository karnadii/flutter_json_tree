import 'package:meta/meta.dart';

/// Options controlling how Tree, Code, and Table search match text.
@immutable
final class JsonSearchOptions {
  /// Creates search options.
  const JsonSearchOptions({
    this.caseSensitive = false,
    this.regex = false,
    this.wholeWord = false,
    this.maxPatternLength = 512,
  }) : assert(maxPatternLength >= 0, 'maxPatternLength must not be negative');

  /// Whether matching distinguishes uppercase and lowercase letters.
  final bool caseSensitive;

  /// Whether search treats the query as a regular expression instead of a
  /// literal string.
  final bool regex;

  /// Whether matches must be whole words.
  ///
  /// Boundaries are Unicode-aware: a match is only accepted when its first
  /// and last characters are not adjacent to a letter, number, or underscore
  /// (`\p{L}`, `\p{N}`, or `_`). For example, `über` does not match `übers`
  /// and `日本` does not match `日本語`. The rule also applies to regular
  /// expressions: the pattern `\d+` does not match the digits inside `a123b`
  /// because they are surrounded by letters.
  final bool wholeWord;

  /// Maximum accepted length of a regular-expression pattern.
  ///
  /// Patterns longer than this are rejected with a `searchError` instead of
  /// being compiled; this bounds the work done by Dart's synchronous
  /// backtracking `RegExp` engine. It has no effect on literal searches.
  final int maxPatternLength;

  /// The default literal, case-insensitive search.
  static const JsonSearchOptions defaults = JsonSearchOptions();

  /// Creates a copy with the given fields replaced.
  JsonSearchOptions copyWith({
    bool? caseSensitive,
    bool? regex,
    bool? wholeWord,
    int? maxPatternLength,
  }) {
    return JsonSearchOptions(
      caseSensitive: caseSensitive ?? this.caseSensitive,
      regex: regex ?? this.regex,
      wholeWord: wholeWord ?? this.wholeWord,
      maxPatternLength: maxPatternLength ?? this.maxPatternLength,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonSearchOptions &&
          caseSensitive == other.caseSensitive &&
          regex == other.regex &&
          wholeWord == other.wholeWord &&
          maxPatternLength == other.maxPatternLength;

  @override
  int get hashCode =>
      Object.hash(caseSensitive, regex, wholeWord, maxPatternLength);

  @override
  String toString() =>
      'JsonSearchOptions(caseSensitive: $caseSensitive, '
      'regex: $regex, wholeWord: $wholeWord, '
      'maxPatternLength: $maxPatternLength)';
}
