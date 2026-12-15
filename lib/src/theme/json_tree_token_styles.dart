import 'package:material_ui/material_ui.dart';

/// Optional per-token [TextStyle] overrides for JSON syntax elements.
///
/// Each field is merged over the token style resolved from
/// `JsonEditorPalette` by `JsonEditorStyle`, so an override wins over the palette
/// color for every property it sets. For example, a bold key style only needs
/// `TextStyle(fontWeight: FontWeight.bold)` to keep the palette's key color.
///
/// Do not change [TextStyle.fontSize] or [TextStyle.height] here: row extents
/// are computed from `JsonEditorMetrics`. Weight, style, decoration, color,
/// letter spacing, and font features are safe to override.
@immutable
final class JsonEditorTokenStyles {
  /// Creates per-token style overrides. Unset tokens keep their palette style.
  const JsonEditorTokenStyles({
    this.key,
    this.string,
    this.number,
    this.boolean,
    this.nullValue,
    this.bracket,
    this.link,
    this.circularReference,
  });

  /// No overrides; every token keeps its palette-derived style.
  static const JsonEditorTokenStyles defaults = JsonEditorTokenStyles();

  /// Override for object keys and array-index prefixes.
  final TextStyle? key;

  /// Override for string values.
  final TextStyle? string;

  /// Override for number values.
  final TextStyle? number;

  /// Override for boolean values.
  final TextStyle? boolean;

  /// Override for `null` values.
  final TextStyle? nullValue;

  /// Override for brackets, punctuation, and collapsed summaries.
  final TextStyle? bracket;

  /// Override for clickable URL string values.
  final TextStyle? link;

  /// Override for circular-reference sentinel rows.
  ///
  /// The palette style is italic by default; set [TextStyle.fontStyle] here to
  /// replace that.
  final TextStyle? circularReference;

  /// Returns a copy with the given fields replaced.
  ///
  /// Every field is nullable: omit a parameter to keep the current value,
  /// pass `() => null` to clear it, or pass `() => style` to set it.
  JsonEditorTokenStyles copyWith({
    ValueGetter<TextStyle?>? key,
    ValueGetter<TextStyle?>? string,
    ValueGetter<TextStyle?>? number,
    ValueGetter<TextStyle?>? boolean,
    ValueGetter<TextStyle?>? nullValue,
    ValueGetter<TextStyle?>? bracket,
    ValueGetter<TextStyle?>? link,
    ValueGetter<TextStyle?>? circularReference,
  }) {
    return JsonEditorTokenStyles(
      key: key == null ? this.key : key(),
      string: string == null ? this.string : string(),
      number: number == null ? this.number : number(),
      boolean: boolean == null ? this.boolean : boolean(),
      nullValue: nullValue == null ? this.nullValue : nullValue(),
      bracket: bracket == null ? this.bracket : bracket(),
      link: link == null ? this.link : link(),
      circularReference: circularReference == null
          ? this.circularReference
          : circularReference(),
    );
  }

  /// Linearly interpolates between two token style sets.
  static JsonEditorTokenStyles? lerp(
    JsonEditorTokenStyles? a,
    JsonEditorTokenStyles? b,
    double t,
  ) {
    if (a == null) return b;
    if (b == null) return a;
    if (t <= 0) return a;
    if (t >= 1) return b;
    return JsonEditorTokenStyles(
      key: TextStyle.lerp(a.key, b.key, t),
      string: TextStyle.lerp(a.string, b.string, t),
      number: TextStyle.lerp(a.number, b.number, t),
      boolean: TextStyle.lerp(a.boolean, b.boolean, t),
      nullValue: TextStyle.lerp(a.nullValue, b.nullValue, t),
      bracket: TextStyle.lerp(a.bracket, b.bracket, t),
      link: TextStyle.lerp(a.link, b.link, t),
      circularReference: TextStyle.lerp(
        a.circularReference,
        b.circularReference,
        t,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorTokenStyles &&
          key == other.key &&
          string == other.string &&
          number == other.number &&
          boolean == other.boolean &&
          nullValue == other.nullValue &&
          bracket == other.bracket &&
          link == other.link &&
          circularReference == other.circularReference;

  @override
  int get hashCode => Object.hash(
    key,
    string,
    number,
    boolean,
    nullValue,
    bracket,
    link,
    circularReference,
  );
}
