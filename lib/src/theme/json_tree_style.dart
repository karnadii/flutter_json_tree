import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import 'json_editor_guide_style.dart';
import 'json_tree_icons.dart';
import 'json_tree_metrics.dart';
import 'json_tree_palette.dart';
import 'json_tree_token_styles.dart';

/// Visual indicator used to show selected rows when multi-selection is enabled.
enum JsonEditorSelectionIndicator {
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
/// Colors live in [palette], sizing in [metrics], indentation guides in
/// [guides], icons in [icons], and optional
/// per-token text overrides in [tokenStyles].
@immutable
class JsonEditorStyle {
  /// Creates a style from its composable parts.
  const JsonEditorStyle({
    this.palette = JsonEditorPalette.defaults,
    this.metrics = JsonEditorMetrics.defaults,
    this.guides = JsonEditorGuideStyle.defaults,
    this.icons = JsonEditorIcons.defaults,
    this.tokenStyles = JsonEditorTokenStyles.defaults,
    this.selectionIndicator = JsonEditorSelectionIndicator.highlight,
    this.expandAnimationDuration = const Duration(milliseconds: 150),
  });

  /// Builds a style derived from a Material [ColorScheme].
  factory JsonEditorStyle.fromColorScheme(
    ColorScheme scheme, {
    JsonEditorPalette? palette,
    JsonEditorMetrics metrics = JsonEditorMetrics.defaults,
    JsonEditorGuideStyle guides = JsonEditorGuideStyle.defaults,
    JsonEditorIcons icons = JsonEditorIcons.defaults,
    JsonEditorTokenStyles tokenStyles = JsonEditorTokenStyles.defaults,
    JsonEditorSelectionIndicator selectionIndicator =
        JsonEditorSelectionIndicator.highlight,
    Duration expandAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonEditorStyle(
      palette: palette ?? JsonEditorPalette.fromColorScheme(scheme),
      metrics: metrics,
      guides: guides,
      icons: icons,
      tokenStyles: tokenStyles,
      selectionIndicator: selectionIndicator,
      expandAnimationDuration: expandAnimationDuration,
    );
  }

  /// Builds a style from a highlight.js theme map.
  factory JsonEditorStyle.fromHighlightTheme(
    Map<String, TextStyle> theme, {
    JsonEditorPalette? palette,
    JsonEditorMetrics metrics = JsonEditorMetrics.defaults,
    JsonEditorGuideStyle guides = JsonEditorGuideStyle.defaults,
    JsonEditorIcons icons = JsonEditorIcons.defaults,
    JsonEditorTokenStyles tokenStyles = JsonEditorTokenStyles.defaults,
    JsonEditorSelectionIndicator selectionIndicator =
        JsonEditorSelectionIndicator.highlight,
    Duration expandAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonEditorStyle(
      palette: palette ?? JsonEditorPalette.fromHighlightTheme(theme),
      metrics: metrics,
      guides: guides,
      icons: icons,
      tokenStyles: tokenStyles,
      selectionIndicator: selectionIndicator,
      expandAnimationDuration: expandAnimationDuration,
    );
  }

  /// Builds a style adapted to the current Material [ColorScheme], platform
  /// (touch vs pointer), and window width.
  factory JsonEditorStyle.adaptive(
    BuildContext context, {
    JsonEditorPalette? palette,
    JsonEditorMetrics? metrics,
    JsonEditorGuideStyle guides = JsonEditorGuideStyle.defaults,
    JsonEditorIcons icons = JsonEditorIcons.defaults,
    JsonEditorTokenStyles tokenStyles = JsonEditorTokenStyles.defaults,
    JsonEditorSelectionIndicator selectionIndicator =
        JsonEditorSelectionIndicator.highlight,
    Duration expandAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonEditorStyle(
      palette:
          palette ??
          JsonEditorPalette.fromColorScheme(Theme.of(context).colorScheme),
      metrics: metrics ?? JsonEditorMetrics.adaptive(context),
      guides: guides,
      icons: icons,
      tokenStyles: tokenStyles,
      selectionIndicator: selectionIndicator,
      expandAnimationDuration: expandAnimationDuration,
    );
  }

  /// Default standalone style.
  static const JsonEditorStyle defaults = JsonEditorStyle();

  /// Color palette.
  final JsonEditorPalette palette;

  /// Sizing, typography, and spacing measurements.
  final JsonEditorMetrics metrics;

  /// Indentation guide appearance.
  final JsonEditorGuideStyle guides;

  /// Customizable icon set.
  final JsonEditorIcons icons;

  /// Optional per-token text style overrides.
  ///
  /// Each override is merged over the palette-derived style for its token, so
  /// it wins for every property it sets.
  final JsonEditorTokenStyles tokenStyles;

  /// Visual indicator mode used for selected rows.
  final JsonEditorSelectionIndicator selectionIndicator;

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
  JsonEditorStyle copyWith({
    JsonEditorPalette? palette,
    JsonEditorMetrics? metrics,
    JsonEditorGuideStyle? guides,
    JsonEditorIcons? icons,
    JsonEditorTokenStyles? tokenStyles,
    JsonEditorSelectionIndicator? selectionIndicator,
    Duration? expandAnimationDuration,
  }) {
    return JsonEditorStyle(
      palette: palette ?? this.palette,
      metrics: metrics ?? this.metrics,
      guides: guides ?? this.guides,
      icons: icons ?? this.icons,
      tokenStyles: tokenStyles ?? this.tokenStyles,
      selectionIndicator: selectionIndicator ?? this.selectionIndicator,
      expandAnimationDuration:
          expandAnimationDuration ?? this.expandAnimationDuration,
    );
  }

  /// Linearly interpolates between two styles.
  static JsonEditorStyle? lerp(
    JsonEditorStyle? a,
    JsonEditorStyle? b,
    double t,
  ) {
    if (a == null) return b;
    if (b == null) return a;
    if (t <= 0) return a;
    if (t >= 1) return b;
    return JsonEditorStyle(
      palette: JsonEditorPalette.lerp(a.palette, b.palette, t)!,
      metrics: JsonEditorMetrics.lerp(a.metrics, b.metrics, t)!,
      guides: JsonEditorGuideStyle.lerp(a.guides, b.guides, t)!,
      icons: t < 0.5 ? a.icons : b.icons,
      tokenStyles: JsonEditorTokenStyles.lerp(a.tokenStyles, b.tokenStyles, t)!,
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
      other is JsonEditorStyle &&
          palette == other.palette &&
          metrics == other.metrics &&
          guides == other.guides &&
          icons == other.icons &&
          tokenStyles == other.tokenStyles &&
          selectionIndicator == other.selectionIndicator &&
          expandAnimationDuration == other.expandAnimationDuration;

  @override
  int get hashCode => Object.hash(
    palette,
    metrics,
    guides,
    icons,
    tokenStyles,
    selectionIndicator,
    expandAnimationDuration,
  );
}
