import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_tree_format.dart';
import 'json_tree_guide_style.dart';
import 'json_tree_icons.dart';
import 'json_tree_metrics.dart';
import 'json_tree_palette.dart';
import 'json_tree_token_styles.dart';

/// Visual indicator used to show selected rows when multi-selection is enabled.
enum JsonTreeSelectionIndicator {
  /// Highlights selected rows with a tinted fill, border, and leading accent
  /// bar without adding a checkbox column.
  highlight,

  /// Displays a checkbox inline at the row's indentation level, right after
  /// the expand/collapse chevron, like a nested Markdown task list, in
  /// addition to the selected-row fill and border.
  checkbox,
}

/// Composed styling configuration for a `JsonTree`.
///
/// Colors live in [palette], sizing in [metrics], formatting options in
/// [format], indentation guides in [guides], icons in [icons], and optional
/// per-token text overrides in [tokenStyles].
@immutable
class JsonTreeStyle {
  /// Creates a style from its composable parts.
  const JsonTreeStyle({
    this.palette = JsonTreePalette.defaults,
    this.metrics = JsonTreeMetrics.defaults,
    this.format = JsonTreeFormat.defaults,
    this.guides = JsonTreeGuideStyle.defaults,
    this.icons = JsonTreeIcons.defaults,
    this.tokenStyles = JsonTreeTokenStyles.defaults,
    this.selectionIndicator = JsonTreeSelectionIndicator.highlight,
    this.expandAnimationDuration = const Duration(milliseconds: 150),
  });

  /// Builds a style derived from a Material [ColorScheme].
  factory JsonTreeStyle.fromColorScheme(
    ColorScheme scheme, {
    JsonTreePalette? palette,
    JsonTreeMetrics metrics = JsonTreeMetrics.defaults,
    JsonTreeFormat format = JsonTreeFormat.defaults,
    JsonTreeGuideStyle guides = JsonTreeGuideStyle.defaults,
    JsonTreeIcons icons = JsonTreeIcons.defaults,
    JsonTreeTokenStyles tokenStyles = JsonTreeTokenStyles.defaults,
    JsonTreeSelectionIndicator selectionIndicator =
        JsonTreeSelectionIndicator.highlight,
    Duration expandAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonTreeStyle(
      palette: palette ?? JsonTreePalette.fromColorScheme(scheme),
      metrics: metrics,
      format: format,
      guides: guides,
      icons: icons,
      tokenStyles: tokenStyles,
      selectionIndicator: selectionIndicator,
      expandAnimationDuration: expandAnimationDuration,
    );
  }

  /// Builds a style from a highlight.js theme map.
  factory JsonTreeStyle.fromHighlightTheme(
    Map<String, TextStyle> theme, {
    JsonTreePalette? palette,
    JsonTreeMetrics metrics = JsonTreeMetrics.defaults,
    JsonTreeFormat format = JsonTreeFormat.defaults,
    JsonTreeGuideStyle guides = JsonTreeGuideStyle.defaults,
    JsonTreeIcons icons = JsonTreeIcons.defaults,
    JsonTreeTokenStyles tokenStyles = JsonTreeTokenStyles.defaults,
    JsonTreeSelectionIndicator selectionIndicator =
        JsonTreeSelectionIndicator.highlight,
    Duration expandAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonTreeStyle(
      palette: palette ?? JsonTreePalette.fromHighlightTheme(theme),
      metrics: metrics,
      format: format,
      guides: guides,
      icons: icons,
      tokenStyles: tokenStyles,
      selectionIndicator: selectionIndicator,
      expandAnimationDuration: expandAnimationDuration,
    );
  }

  /// Builds a style adapted to the current Material [ColorScheme], platform
  /// (touch vs pointer), and window width.
  factory JsonTreeStyle.adaptive(
    BuildContext context, {
    JsonTreePalette? palette,
    JsonTreeMetrics? metrics,
    JsonTreeFormat format = JsonTreeFormat.defaults,
    JsonTreeGuideStyle guides = JsonTreeGuideStyle.defaults,
    JsonTreeIcons icons = JsonTreeIcons.defaults,
    JsonTreeTokenStyles tokenStyles = JsonTreeTokenStyles.defaults,
    JsonTreeSelectionIndicator selectionIndicator =
        JsonTreeSelectionIndicator.highlight,
    Duration expandAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonTreeStyle(
      palette:
          palette ??
          JsonTreePalette.fromColorScheme(Theme.of(context).colorScheme),
      metrics: metrics ?? JsonTreeMetrics.adaptive(context),
      format: format,
      guides: guides,
      icons: icons,
      tokenStyles: tokenStyles,
      selectionIndicator: selectionIndicator,
      expandAnimationDuration: expandAnimationDuration,
    );
  }

  /// Default standalone style.
  static const JsonTreeStyle defaults = JsonTreeStyle();

  /// Color palette.
  final JsonTreePalette palette;

  /// Sizing, typography, and spacing measurements.
  final JsonTreeMetrics metrics;

  /// Text formatting and structural display options.
  final JsonTreeFormat format;

  /// Indentation guide appearance.
  final JsonTreeGuideStyle guides;

  /// Customizable icon set.
  final JsonTreeIcons icons;

  /// Optional per-token text style overrides.
  ///
  /// Each override is merged over the palette-derived style for its token, so
  /// it wins for every property it sets.
  final JsonTreeTokenStyles tokenStyles;

  /// Visual indicator mode used for selected rows.
  final JsonTreeSelectionIndicator selectionIndicator;

  /// Chevron transition duration.
  final Duration expandAnimationDuration;

  TextStyle _textStyle(Color? color) => TextStyle(
    fontSize: metrics.fontSize,
    fontFamily: metrics.fontFamily,
    color: color,
    fontFamilyFallback: metrics.fontFamilyFallback,
  );

  /// [TextStyle] for object keys.
  TextStyle get keyTextStyle => _textStyle(palette.key).merge(tokenStyles.key);

  /// [TextStyle] for string values.
  TextStyle get stringTextStyle =>
      _textStyle(palette.string).merge(tokenStyles.string);

  /// [TextStyle] for clickable URL string values.
  TextStyle get linkTextStyle =>
      _textStyle(palette.link ?? palette.string).merge(tokenStyles.link);

  /// [TextStyle] for circular reference values.
  TextStyle get circularReferenceTextStyle =>
      _textStyle(palette.circularReference ?? palette.nullValue)
          .copyWith(fontStyle: FontStyle.italic)
          .merge(tokenStyles.circularReference);

  /// [TextStyle] for number values.
  TextStyle get numberTextStyle =>
      _textStyle(palette.number).merge(tokenStyles.number);

  /// [TextStyle] for boolean values.
  TextStyle get booleanTextStyle =>
      _textStyle(palette.boolean).merge(tokenStyles.boolean);

  /// [TextStyle] for `null` values.
  TextStyle get nullTextStyle =>
      _textStyle(palette.nullValue).merge(tokenStyles.nullValue);

  /// [TextStyle] for brackets and punctuation.
  TextStyle get bracketTextStyle =>
      _textStyle(palette.bracket).merge(tokenStyles.bracket);

  /// Base row text style before token overrides, used to measure row extent.
  @internal
  TextStyle get measurementTextStyle => _textStyle(null);

  /// Returns a copy with selected sub-configurations replaced.
  JsonTreeStyle copyWith({
    JsonTreePalette? palette,
    JsonTreeMetrics? metrics,
    JsonTreeFormat? format,
    JsonTreeGuideStyle? guides,
    JsonTreeIcons? icons,
    JsonTreeTokenStyles? tokenStyles,
    JsonTreeSelectionIndicator? selectionIndicator,
    Duration? expandAnimationDuration,
  }) {
    return JsonTreeStyle(
      palette: palette ?? this.palette,
      metrics: metrics ?? this.metrics,
      format: format ?? this.format,
      guides: guides ?? this.guides,
      icons: icons ?? this.icons,
      tokenStyles: tokenStyles ?? this.tokenStyles,
      selectionIndicator: selectionIndicator ?? this.selectionIndicator,
      expandAnimationDuration:
          expandAnimationDuration ?? this.expandAnimationDuration,
    );
  }

  /// Linearly interpolates between two styles.
  static JsonTreeStyle? lerp(JsonTreeStyle? a, JsonTreeStyle? b, double t) {
    if (a == null) return b;
    if (b == null) return a;
    if (t <= 0) return a;
    if (t >= 1) return b;
    return JsonTreeStyle(
      palette: JsonTreePalette.lerp(a.palette, b.palette, t)!,
      metrics: JsonTreeMetrics.lerp(a.metrics, b.metrics, t)!,
      format: JsonTreeFormat.lerp(a.format, b.format, t)!,
      guides: JsonTreeGuideStyle.lerp(a.guides, b.guides, t)!,
      icons: t < 0.5 ? a.icons : b.icons,
      tokenStyles: JsonTreeTokenStyles.lerp(a.tokenStyles, b.tokenStyles, t)!,
      selectionIndicator: t < 0.5 ? a.selectionIndicator : b.selectionIndicator,
      expandAnimationDuration: Duration(
        milliseconds: lerpDouble(
          a.expandAnimationDuration.inMilliseconds,
          b.expandAnimationDuration.inMilliseconds,
          t,
        )!.round(),
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonTreeStyle &&
          palette == other.palette &&
          metrics == other.metrics &&
          format == other.format &&
          guides == other.guides &&
          icons == other.icons &&
          tokenStyles == other.tokenStyles &&
          selectionIndicator == other.selectionIndicator &&
          expandAnimationDuration == other.expandAnimationDuration;

  @override
  int get hashCode => Object.hash(
    palette,
    metrics,
    format,
    guides,
    icons,
    tokenStyles,
    selectionIndicator,
    expandAnimationDuration,
  );
}
