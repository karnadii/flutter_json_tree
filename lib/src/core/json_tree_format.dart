import 'package:meta/meta.dart';

/// Text formatting and structural display options for a JSON tree.
///
/// Controls how keys, brackets, array indices, separators, and the root label
/// are displayed and matched during search.
@immutable
class JsonTreeFormat {
  /// Creates display formatting options.
  const JsonTreeFormat({
    this.showBrackets = true,
    this.showArrayIndices = true,
    this.quoteKeys = false,
    this.keyValueSeparator = ' : ',
    this.rootLabel,
  });

  /// Whether opening and closing collection brackets (`{`, `}`, `[`, `]`) are
  /// displayed.
  final bool showBrackets;

  /// Whether `[index]` prefixes are displayed before array elements.
  final bool showArrayIndices;

  /// Whether object keys are wrapped in double quotes.
  final bool quoteKeys;

  /// Separator inserted between a key (or array index) and its value.
  final String keyValueSeparator;

  /// Optional display label for the root node (for example `'root'` or
  /// `'response'`).
  ///
  /// When `null` (the default), the root shows `{` / `[` when [showBrackets]
  /// is `true`, and falls back to `r'$'` when brackets are hidden on an
  /// expanded root collection.
  final String? rootLabel;

  /// Default formatting options.
  static const JsonTreeFormat defaults = JsonTreeFormat();

  /// Returns a copy with selected fields replaced.
  ///
  /// For the nullable [rootLabel], omit the parameter to keep the current
  /// value, pass `() => null` to clear it, or pass `() => label` to set it.
  /// (The parameter type is a `ValueGetter`-shaped function type so this
  /// pure-Dart core file needs no Flutter import.)
  JsonTreeFormat copyWith({
    bool? showBrackets,
    bool? showArrayIndices,
    bool? quoteKeys,
    String? keyValueSeparator,
    String? Function()? rootLabel,
  }) {
    return JsonTreeFormat(
      showBrackets: showBrackets ?? this.showBrackets,
      showArrayIndices: showArrayIndices ?? this.showArrayIndices,
      quoteKeys: quoteKeys ?? this.quoteKeys,
      keyValueSeparator: keyValueSeparator ?? this.keyValueSeparator,
      rootLabel: rootLabel == null ? this.rootLabel : rootLabel(),
    );
  }

  /// Linearly interpolates discrete formatting options between [a] and [b].
  static JsonTreeFormat? lerp(JsonTreeFormat? a, JsonTreeFormat? b, double t) {
    if (a == null) return b;
    if (b == null) return a;
    if (t <= 0) return a;
    if (t >= 1) return b;
    T discrete<T>(T x, T y) => t < 0.5 ? x : y;
    return JsonTreeFormat(
      showBrackets: discrete(a.showBrackets, b.showBrackets),
      showArrayIndices: discrete(a.showArrayIndices, b.showArrayIndices),
      quoteKeys: discrete(a.quoteKeys, b.quoteKeys),
      keyValueSeparator: discrete(a.keyValueSeparator, b.keyValueSeparator),
      rootLabel: discrete(a.rootLabel, b.rootLabel),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeFormat &&
          showBrackets == other.showBrackets &&
          showArrayIndices == other.showArrayIndices &&
          quoteKeys == other.quoteKeys &&
          keyValueSeparator == other.keyValueSeparator &&
          rootLabel == other.rootLabel;

  @override
  int get hashCode => Object.hash(
    showBrackets,
    showArrayIndices,
    quoteKeys,
    keyValueSeparator,
    rootLabel,
  );
}
