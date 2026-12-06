import 'package:material_ui/material_ui.dart';

import 'json_tree_style.dart';

/// A [ThemeExtension] supplying a default [JsonTreeStyle].
///
/// Register it in `ThemeData.extensions` to theme every tree in the app. An
/// explicit `JsonTree.style` still takes precedence.
@immutable
class JsonTreeTheme extends ThemeExtension<JsonTreeTheme> {
  /// Creates a theme extension wrapping [style].
  const JsonTreeTheme({required this.style});

  /// Creates a theme extension from a Material [ColorScheme].
  factory JsonTreeTheme.fromColorScheme(ColorScheme scheme) =>
      JsonTreeTheme(style: JsonTreeStyle.fromColorScheme(scheme));

  /// Creates a theme extension adapted to [context]'s platform, window width,
  /// and Material [ColorScheme].
  factory JsonTreeTheme.adaptive(BuildContext context) =>
      JsonTreeTheme(style: JsonTreeStyle.adaptive(context));

  /// The style used when `JsonTree.style` is omitted.
  final JsonTreeStyle style;

  /// Returns the registered [JsonTreeTheme] from [context], if any.
  static JsonTreeTheme? of(BuildContext context) =>
      Theme.of(context).extension<JsonTreeTheme>();

  /// Returns the registered [JsonTreeStyle] from [context], if any.
  static JsonTreeStyle? styleOf(BuildContext context) => of(context)?.style;

  /// Resolves explicit [style] → [styleOf] → [JsonTreeStyle.adaptive].
  static JsonTreeStyle resolve(BuildContext context, {JsonTreeStyle? style}) {
    return style ?? styleOf(context) ?? JsonTreeStyle.adaptive(context);
  }

  @override
  JsonTreeTheme copyWith({JsonTreeStyle? style}) =>
      JsonTreeTheme(style: style ?? this.style);

  @override
  JsonTreeTheme lerp(covariant JsonTreeTheme? other, double t) => JsonTreeTheme(
    style: JsonTreeStyle.lerp(style, other?.style ?? style, t)!,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is JsonTreeTheme && style == other.style;

  @override
  int get hashCode => style.hashCode;
}
