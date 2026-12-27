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
///
/// A part left out follows the app: a pane takes it from the registered
/// `JsonEditorTheme`, then from the Material color scheme, platform, and
/// window width. So `JsonEditorStyle(metrics: ...)` keeps readable colors in
/// a dark app. Read on its own, a missing part is the standalone default,
/// such as [JsonEditorPalette.defaults].
@immutable
final class JsonEditorStyle {
  /// Creates a style from its composable parts, each of which may be left
  /// out to follow the app.
  const JsonEditorStyle({
    this._palette,
    this._metrics,
    this._guides,
    this._icons,
    this._tokenStyles,
    this._selectionIndicator,
    this._expandAnimationDuration,
  });

  /// Builds a style derived from a Material [ColorScheme].
  factory JsonEditorStyle.fromColorScheme(
    ColorScheme scheme, {
    JsonEditorPalette? palette,
    JsonEditorMetrics? metrics,
    JsonEditorGuideStyle? guides,
    JsonEditorIcons? icons,
    JsonEditorTokenStyles? tokenStyles,
    JsonEditorSelectionIndicator? selectionIndicator,
    Duration? expandAnimationDuration,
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
    JsonEditorMetrics? metrics,
    JsonEditorGuideStyle? guides,
    JsonEditorIcons? icons,
    JsonEditorTokenStyles? tokenStyles,
    JsonEditorSelectionIndicator? selectionIndicator,
    Duration? expandAnimationDuration,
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

  /// The style with every part left out, so all of it follows the app.
  static const JsonEditorStyle defaults = JsonEditorStyle();

  final JsonEditorPalette? _palette;
  final JsonEditorMetrics? _metrics;
  final JsonEditorGuideStyle? _guides;
  final JsonEditorIcons? _icons;
  final JsonEditorTokenStyles? _tokenStyles;
  final JsonEditorSelectionIndicator? _selectionIndicator;
  final Duration? _expandAnimationDuration;

  /// Color palette.
  JsonEditorPalette get palette => _palette ?? JsonEditorPalette.defaults;

  /// Sizing, typography, and spacing measurements.
  JsonEditorMetrics get metrics => _metrics ?? JsonEditorMetrics.defaults;

  /// Indentation guide appearance.
  JsonEditorGuideStyle get guides => _guides ?? JsonEditorGuideStyle.defaults;

  /// Customizable icon set.
  JsonEditorIcons get icons => _icons ?? JsonEditorIcons.defaults;

  /// Optional per-token text style overrides.
  ///
  /// Each override is merged over the palette-derived style for its token, so
  /// it wins for every property it sets.
  JsonEditorTokenStyles get tokenStyles =>
      _tokenStyles ?? JsonEditorTokenStyles.defaults;

  /// Visual indicator mode used for selected rows.
  JsonEditorSelectionIndicator get selectionIndicator =>
      _selectionIndicator ?? JsonEditorSelectionIndicator.highlight;

  /// Chevron transition duration.
  Duration get expandAnimationDuration =>
      _expandAnimationDuration ?? const Duration(milliseconds: 150);

  /// Whether no part is left out.
  @internal
  bool get isComplete =>
      _palette != null &&
      _metrics != null &&
      _guides != null &&
      _icons != null &&
      _tokenStyles != null &&
      _selectionIndicator != null &&
      _expandAnimationDuration != null;

  /// This style with the parts it leaves out taken from [other].
  @internal
  JsonEditorStyle withFallback(JsonEditorStyle? other) {
    if (other == null || isComplete) return this;
    return JsonEditorStyle(
      palette: _palette ?? other._palette,
      metrics: _metrics ?? other._metrics,
      guides: _guides ?? other._guides,
      icons: _icons ?? other._icons,
      tokenStyles: _tokenStyles ?? other._tokenStyles,
      selectionIndicator: _selectionIndicator ?? other._selectionIndicator,
      expandAnimationDuration:
          _expandAnimationDuration ?? other._expandAnimationDuration,
    );
  }

  /// [TextStyle] for object keys.
  TextStyle get keyTextStyle => _ResolvedTokenStyles.of(this).keyTextStyle;

  /// [TextStyle] for string values.
  TextStyle get stringTextStyle =>
      _ResolvedTokenStyles.of(this).stringTextStyle;

  /// [TextStyle] for clickable URL string values.
  TextStyle get linkTextStyle => _ResolvedTokenStyles.of(this).linkTextStyle;

  /// [TextStyle] for circular reference values.
  TextStyle get circularReferenceTextStyle =>
      _ResolvedTokenStyles.of(this).circularReferenceTextStyle;

  /// [TextStyle] for number values.
  TextStyle get numberTextStyle =>
      _ResolvedTokenStyles.of(this).numberTextStyle;

  /// [TextStyle] for boolean values.
  TextStyle get booleanTextStyle =>
      _ResolvedTokenStyles.of(this).booleanTextStyle;

  /// [TextStyle] for `null` values.
  TextStyle get nullTextStyle => _ResolvedTokenStyles.of(this).nullTextStyle;

  /// [TextStyle] for brackets and punctuation.
  TextStyle get bracketTextStyle =>
      _ResolvedTokenStyles.of(this).bracketTextStyle;

  /// Base row text style before token overrides, used to measure row extent.
  @internal
  TextStyle get measurementTextStyle =>
      _ResolvedTokenStyles.of(this).measurementTextStyle;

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
      palette: palette ?? _palette,
      metrics: metrics ?? _metrics,
      guides: guides ?? _guides,
      icons: icons ?? _icons,
      tokenStyles: tokenStyles ?? _tokenStyles,
      selectionIndicator: selectionIndicator ?? _selectionIndicator,
      expandAnimationDuration:
          expandAnimationDuration ?? _expandAnimationDuration,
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
    // A part both sides leave out keeps following the app.
    T? both<T>(Object? left, Object? right, T? Function() lerped) =>
        left == null && right == null ? null : lerped();
    return JsonEditorStyle(
      palette: both(
        a._palette,
        b._palette,
        () => JsonEditorPalette.lerp(a.palette, b.palette, t),
      ),
      metrics: both(
        a._metrics,
        b._metrics,
        () => JsonEditorMetrics.lerp(a.metrics, b.metrics, t),
      ),
      guides: both(
        a._guides,
        b._guides,
        () => JsonEditorGuideStyle.lerp(a.guides, b.guides, t),
      ),
      icons: t < 0.5 ? a._icons : b._icons,
      tokenStyles: both(
        a._tokenStyles,
        b._tokenStyles,
        () => JsonEditorTokenStyles.lerp(a.tokenStyles, b.tokenStyles, t),
      ),
      selectionIndicator: t < 0.5
          ? a._selectionIndicator
          : b._selectionIndicator,
      expandAnimationDuration: both(
        a._expandAnimationDuration,
        b._expandAnimationDuration,
        () => Duration(
          milliseconds: lerpDouble(
            a.expandAnimationDuration.inMilliseconds,
            b.expandAnimationDuration.inMilliseconds,
            t,
          )!.round(),
        ),
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorStyle &&
          _palette == other._palette &&
          _metrics == other._metrics &&
          _guides == other._guides &&
          _icons == other._icons &&
          _tokenStyles == other._tokenStyles &&
          _selectionIndicator == other._selectionIndicator &&
          _expandAnimationDuration == other._expandAnimationDuration;

  @override
  int get hashCode => Object.hash(
    _palette,
    _metrics,
    _guides,
    _icons,
    _tokenStyles,
    _selectionIndicator,
    _expandAnimationDuration,
  );
}

final class _ResolvedTokenStyles {
  _ResolvedTokenStyles(this.style)
    : measurementTextStyle = _base(style, null),
      keyTextStyle = _base(
        style,
        style.palette.key,
      ).merge(style.tokenStyles.key),
      stringTextStyle = _base(
        style,
        style.palette.string,
      ).merge(style.tokenStyles.string),
      linkTextStyle = _base(
        style,
        style.palette.link ?? style.palette.string,
      ).merge(style.tokenStyles.link),
      circularReferenceTextStyle =
          _base(
                style,
                style.palette.circularReference ?? style.palette.nullValue,
              )
              .copyWith(fontStyle: FontStyle.italic)
              .merge(style.tokenStyles.circularReference),
      numberTextStyle = _base(
        style,
        style.palette.number,
      ).merge(style.tokenStyles.number),
      booleanTextStyle = _base(
        style,
        style.palette.boolean,
      ).merge(style.tokenStyles.boolean),
      nullTextStyle = _base(
        style,
        style.palette.nullValue,
      ).merge(style.tokenStyles.nullValue),
      bracketTextStyle = _base(
        style,
        style.palette.bracket,
      ).merge(style.tokenStyles.bracket);

  final JsonEditorStyle style;
  final TextStyle measurementTextStyle;
  final TextStyle keyTextStyle;
  final TextStyle stringTextStyle;
  final TextStyle linkTextStyle;
  final TextStyle circularReferenceTextStyle;
  final TextStyle numberTextStyle;
  final TextStyle booleanTextStyle;
  final TextStyle nullTextStyle;
  final TextStyle bracketTextStyle;

  static const int _capacity = 4;
  static final List<_ResolvedTokenStyles> _cache = [];

  static TextStyle _base(JsonEditorStyle style, Color? color) => TextStyle(
    fontSize: style.metrics.fontSize,
    fontFamily: style.metrics.fontFamily,
    color: color,
    fontFamilyFallback: style.metrics.fontFamilyFallback,
  );

  static _ResolvedTokenStyles of(JsonEditorStyle style) {
    for (var i = 0; i < _cache.length; i++) {
      final entry = _cache[i];
      if (identical(entry.style, style)) {
        if (i != 0) _promote(i, entry);
        return entry;
      }
    }
    for (var i = 0; i < _cache.length; i++) {
      final entry = _cache[i];
      if (entry.style == style) {
        if (i != 0) _promote(i, entry);
        return entry;
      }
    }
    final created = _ResolvedTokenStyles(style);
    if (_cache.length >= _capacity) _cache.removeLast();
    _cache.insert(0, created);
    return created;
  }

  static void _promote(int index, _ResolvedTokenStyles entry) {
    for (var i = index; i > 0; i--) {
      _cache[i] = _cache[i - 1];
    }
    _cache[0] = entry;
  }
}
