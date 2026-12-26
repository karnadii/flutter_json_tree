import 'package:material_ui/material_ui.dart';

import 'json_tree_style.dart';

/// A [ThemeExtension] supplying a default [JsonEditorStyle].
///
/// Register it in `ThemeData.extensions` to theme every pane in the app. The
/// parts set in a pane's own `style` still take precedence.
@immutable
final class JsonEditorTheme extends ThemeExtension<JsonEditorTheme> {
  /// Creates a theme extension wrapping [style].
  const JsonEditorTheme({required this.style});

  /// Creates a theme extension from a Material [ColorScheme].
  factory JsonEditorTheme.fromColorScheme(ColorScheme scheme) =>
      JsonEditorTheme(style: JsonEditorStyle.fromColorScheme(scheme));

  /// Creates a theme extension adapted to [context]'s platform, window width,
  /// and Material [ColorScheme].
  factory JsonEditorTheme.adaptive(BuildContext context) =>
      JsonEditorTheme(style: JsonEditorStyle.adaptive(context));

  /// The style used when `JsonTree.style` is omitted.
  final JsonEditorStyle style;

  /// Returns the registered [JsonEditorTheme] from [context], if any.
  static JsonEditorTheme? of(BuildContext context) =>
      Theme.of(context).extension<JsonEditorTheme>();

  /// Returns the registered [JsonEditorStyle] from [context], if any.
  static JsonEditorStyle? styleOf(BuildContext context) => of(context)?.style;

  /// Resolves each part of the style: explicit [style] → [styleOf] →
  /// [JsonEditorStyle.adaptive].
  static JsonEditorStyle resolve(
    BuildContext context, {
    JsonEditorStyle? style,
  }) {
    if (style != null && style.isComplete) return style;
    final registered = styleOf(context);
    final resolved = style?.withFallback(registered) ?? registered;
    if (resolved != null && resolved.isComplete) return resolved;
    final adaptive = JsonEditorStyle.adaptive(context);
    return resolved?.withFallback(adaptive) ?? adaptive;
  }

  @override
  JsonEditorTheme copyWith({JsonEditorStyle? style}) =>
      JsonEditorTheme(style: style ?? this.style);

  @override
  JsonEditorTheme lerp(covariant JsonEditorTheme? other, double t) =>
      JsonEditorTheme(
        style: JsonEditorStyle.lerp(style, other?.style ?? style, t)!,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorTheme && style == other.style;

  @override
  int get hashCode => style.hashCode;
}
