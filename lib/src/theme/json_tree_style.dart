import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../core/json_tree_format.dart';
import 'json_tree_guide_style.dart';
import 'json_tree_icons.dart';
import 'json_tree_metrics.dart';
import 'json_tree_palette.dart';

/// Visual indicator used to show selected rows when multi-selection is enabled.
enum JsonTreeSelectionIndicator {
  /// Highlights selected rows with a tinted fill, border, and leading accent
  /// bar without adding a checkbox column.
  highlight,

  /// Displays a leading checkbox column on selectable rows in addition to the
  /// selected-row fill and border.
  checkbox,

  /// Displays a checkbox inline at the row's indentation level (right after
  /// the expand/collapse chevron) in addition to the selected-row fill and
  /// border.
  inlineCheckbox,
}

/// Composed styling configuration for a `JsonTree`.
///
/// Colors live in [palette], sizing in [metrics], formatting options in
/// [format], indentation guides in [guides], and icons in [icons].
@immutable
class JsonTreeStyle {
  /// Creates a style from its composable parts.
  const JsonTreeStyle({
    this.palette = JsonTreePalette.defaults,
    this.metrics = JsonTreeMetrics.defaults,
    this.format = JsonTreeFormat.defaults,
    this.guides = JsonTreeGuideStyle.defaults,
    this.icons = JsonTreeIcons.defaults,
    this.selectionIndicator = JsonTreeSelectionIndicator.highlight,
    this.iconAnimationDuration = const Duration(milliseconds: 150),
  });

  /// Builds a style derived from a Material [ColorScheme].
  factory JsonTreeStyle.fromColorScheme(
    ColorScheme scheme, {
    JsonTreePalette? palette,
    JsonTreeMetrics metrics = JsonTreeMetrics.defaults,
    JsonTreeFormat format = JsonTreeFormat.defaults,
    JsonTreeGuideStyle guides = JsonTreeGuideStyle.defaults,
    JsonTreeIcons icons = JsonTreeIcons.defaults,
    JsonTreeSelectionIndicator selectionIndicator =
        JsonTreeSelectionIndicator.highlight,
    Duration iconAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonTreeStyle(
      palette: palette ?? JsonTreePalette.fromColorScheme(scheme),
      metrics: metrics,
      format: format,
      guides: guides,
      icons: icons,
      selectionIndicator: selectionIndicator,
      iconAnimationDuration: iconAnimationDuration,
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
    JsonTreeSelectionIndicator selectionIndicator =
        JsonTreeSelectionIndicator.highlight,
    Duration iconAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonTreeStyle(
      palette: palette ?? JsonTreePalette.fromHighlightTheme(theme),
      metrics: metrics,
      format: format,
      guides: guides,
      icons: icons,
      selectionIndicator: selectionIndicator,
      iconAnimationDuration: iconAnimationDuration,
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
    JsonTreeSelectionIndicator selectionIndicator =
        JsonTreeSelectionIndicator.highlight,
    Duration iconAnimationDuration = const Duration(milliseconds: 150),
  }) {
    return JsonTreeStyle(
      palette:
          palette ??
          JsonTreePalette.fromColorScheme(Theme.of(context).colorScheme),
      metrics: metrics ?? JsonTreeMetrics.adaptive(context),
      format: format,
      guides: guides,
      icons: icons,
      selectionIndicator: selectionIndicator,
      iconAnimationDuration: iconAnimationDuration,
    );
  }

  /// Default standalone style.
  static const JsonTreeStyle defaults = JsonTreeStyle();

  /// Ultra-dense code-editor preset with zero vertical line padding.
  static const JsonTreeStyle tight = JsonTreeStyle(
    metrics: JsonTreeMetrics.tight,
  );

  /// Touch-friendly preset.
  static const JsonTreeStyle comfortable = JsonTreeStyle(
    metrics: JsonTreeMetrics.comfortable,
  );

  /// Dense pointer preset.
  static const JsonTreeStyle compact = JsonTreeStyle(
    metrics: JsonTreeMetrics.compact,
  );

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

  /// Visual indicator mode used for selected rows.
  final JsonTreeSelectionIndicator selectionIndicator;

  /// Chevron transition duration.
  final Duration iconAnimationDuration;

  TextStyle _textStyle(Color? color) => TextStyle(
    fontSize: metrics.fontSize,
    fontFamily: metrics.fontFamily,
    color: color,
    fontFamilyFallback: metrics.fontFamilyFallback,
  );

  /// [TextStyle] for object keys.
  TextStyle get keyTextStyle => _textStyle(palette.key);

  /// [TextStyle] for string values.
  TextStyle get stringTextStyle => _textStyle(palette.string);

  /// [TextStyle] for clickable URL string values.
  TextStyle get linkTextStyle => _textStyle(palette.link ?? palette.string);

  /// [TextStyle] for circular reference values.
  TextStyle get circularReferenceTextStyle =>
      _textStyle(palette.circularReference ?? palette.nullValue)
          .copyWith(fontStyle: FontStyle.italic);

  /// [TextStyle] for number values.
  TextStyle get numberTextStyle => _textStyle(palette.number);

  /// [TextStyle] for boolean values.
  TextStyle get booleanTextStyle => _textStyle(palette.boolean);

  /// [TextStyle] for `null` values.
  TextStyle get nullTextStyle => _textStyle(palette.nullValue);

  /// [TextStyle] for brackets and punctuation.
  TextStyle get bracketTextStyle => _textStyle(palette.bracket);

  /// Returns a copy with selected sub-configurations replaced.
  JsonTreeStyle copyWith({
    JsonTreePalette? palette,
    JsonTreeMetrics? metrics,
    JsonTreeFormat? format,
    JsonTreeGuideStyle? guides,
    JsonTreeIcons? icons,
    JsonTreeSelectionIndicator? selectionIndicator,
    Duration? iconAnimationDuration,
  }) {
    return JsonTreeStyle(
      palette: palette ?? this.palette,
      metrics: metrics ?? this.metrics,
      format: format ?? this.format,
      guides: guides ?? this.guides,
      icons: icons ?? this.icons,
      selectionIndicator: selectionIndicator ?? this.selectionIndicator,
      iconAnimationDuration:
          iconAnimationDuration ?? this.iconAnimationDuration,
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
      selectionIndicator: t < 0.5 ? a.selectionIndicator : b.selectionIndicator,
      iconAnimationDuration: Duration(
        milliseconds: lerpDouble(
          a.iconAnimationDuration.inMilliseconds,
          b.iconAnimationDuration.inMilliseconds,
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
          selectionIndicator == other.selectionIndicator &&
          iconAnimationDuration == other.iconAnimationDuration;

  @override
  int get hashCode => Object.hash(
    palette,
    metrics,
    format,
    guides,
    icons,
    selectionIndicator,
    iconAnimationDuration,
  );
}
