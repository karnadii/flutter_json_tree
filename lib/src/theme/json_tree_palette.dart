import 'package:material_ui/material_ui.dart';

import '../core/json_diff.dart' show JsonDiffKind;
import 'color_contrast.dart';

/// Syntax, highlight, focus, and selection colors for a JSON tree.
///
/// Defaults are contrast-checked for both light and dark surfaces and are
/// deliberately independent of raw Material primary swatches.
@immutable
final class JsonEditorPalette {
  /// Creates a palette with explicit colors.
  const JsonEditorPalette({
    this.background,
    this.foreground,
    required this.key,
    required this.string,
    required this.number,
    required this.boolean,
    required this.nullValue,
    required this.bracket,
    this.actionIcon,
    this.matchFill,
    this.matchText,
    this.currentMatchFill,
    this.currentMatchText,
    required this.focusRing,
    required this.selectionFill,
    this.selectionBorder,
    this.hoverFill,
    this.actionBackground,
    this.link,
    this.error,
    this.circularReference,
    this.added,
    this.removed,
    this.changed,
  });

  /// Builds a palette from a Material [ColorScheme], honoring overrides.
  ///
  /// Keys use [ColorScheme.primary]. Strings, numbers, and booleans keep the
  /// hues of [defaults], in a tone for a light or dark background, so a
  /// value's type is visible in any scheme and never looks like an error.
  /// Syntax colors move toward [ColorScheme.onSurface] when they would clear
  /// less than WCAG 4.5:1 against the background.
  factory JsonEditorPalette.fromColorScheme(
    ColorScheme scheme, {
    Color? background,
    Color? foreground,
    Color? key,
    Color? string,
    Color? number,
    Color? boolean,
    Color? nullValue,
    Color? bracket,
    Color? actionIcon,
    Color? matchFill,
    Color? matchText,
    Color? currentMatchFill,
    Color? currentMatchText,
    Color? focusRing,
    Color? selectionFill,
    Color? selectionBorder,
    Color? hoverFill,
    Color? actionBackground,
    Color? link,
    Color? error,
    Color? circularReference,
    Color? added,
    Color? removed,
    Color? changed,
  }) {
    final surface = background ?? scheme.surface;
    // What the text is really drawn on when the app's surface is translucent.
    final solid = surface.a == 1
        ? surface
        : Color.alphaBlend(
            surface,
            scheme.brightness == Brightness.dark ? Colors.black : Colors.white,
          );
    final isDark =
        ThemeData.estimateBrightnessForColor(solid) == Brightness.dark;
    final selected = Color.alphaBlend(
      scheme.primary.withValues(alpha: isDark ? 0.22 : 0.14),
      solid,
    );
    // Readable on a plain row and on a selected one.
    Color syntax(Color color) => readableColor(
      readableColor(color, on: solid, toward: scheme.onSurface),
      on: selected,
      toward: scheme.onSurface,
    );
    return JsonEditorPalette(
      background: surface,
      foreground: foreground ?? scheme.onSurface,
      key: key ?? syntax(scheme.primary),
      string: string ?? syntax(isDark ? _darkString : defaults.string),
      number: number ?? syntax(isDark ? _darkNumber : defaults.number),
      boolean: boolean ?? syntax(isDark ? _darkBoolean : defaults.boolean),
      nullValue: nullValue ?? syntax(scheme.outline),
      bracket: bracket ?? syntax(scheme.outline),
      actionIcon: actionIcon ?? scheme.onSurfaceVariant,
      matchFill: matchFill ?? scheme.primaryContainer,
      matchText: matchText ?? scheme.onPrimaryContainer,
      currentMatchFill: currentMatchFill ?? scheme.primary,
      currentMatchText: currentMatchText ?? scheme.onPrimary,
      focusRing: focusRing ?? scheme.primary,
      selectionFill:
          selectionFill ??
          scheme.primary.withValues(alpha: isDark ? 0.22 : 0.14),
      selectionBorder:
          selectionBorder ??
          scheme.primary.withValues(alpha: isDark ? 0.65 : 0.55),
      hoverFill: hoverFill ?? scheme.onSurface.withValues(alpha: 0.05),
      actionBackground: actionBackground,
      link: link ?? scheme.primary,
      error: error ?? scheme.error,
      circularReference: circularReference ?? scheme.outline,
      added: added,
      removed: removed,
      changed: changed,
    );
  }

  /// Builds a palette from a highlight.js style map, honoring overrides.
  ///
  /// The focus ring is chosen from a syntax accent that clears WCAG 3:1
  /// against [background]; when none does, white or black is picked by
  /// measured contrast. Selection fill, active-match contrast, hover fill, and
  /// error tones adapt to whether the highlight background is light or dark.
  factory JsonEditorPalette.fromHighlightTheme(
    Map<String, TextStyle> theme, {
    Color? background,
    Color? foreground,
    Color? key,
    Color? string,
    Color? number,
    Color? boolean,
    Color? nullValue,
    Color? bracket,
    Color? actionIcon,
    Color? matchFill,
    Color? matchText,
    Color? currentMatchFill,
    Color? currentMatchText,
    Color? focusRing,
    Color? selectionFill,
    Color? selectionBorder,
    Color? hoverFill,
    Color? actionBackground,
    Color? link,
    Color? error,
    Color? circularReference,
    Color? added,
    Color? removed,
    Color? changed,
  }) {
    Color? find(List<String> keys) {
      for (final token in keys) {
        final color = theme[token]?.color;
        if (color != null) return color;
      }
      return null;
    }

    final surface = background ?? theme['root']?.backgroundColor;
    final isDarkSurface = surface != null && relativeLuminance(surface) < 0.2;
    final accent = find(const ['keyword', 'attribute', 'string']);
    final resolvedRing =
        focusRing ??
        _focusRingFor(surface, [
          accent,
          theme['attribute']?.color,
          theme['string']?.color,
        ]);
    final resolvedHighlight =
        matchFill ??
        theme['addition']?.backgroundColor ??
        theme['keyword']?.color?.withValues(alpha: 0.3);
    final resolvedHighlightText =
        matchText ??
        theme['addition']?.color ??
        (resolvedHighlight != null && resolvedHighlight.a >= 0.8
            ? _contrastingOn(resolvedHighlight, over: surface)
            : defaults.matchText);
    final resolvedActiveMatch = currentMatchFill ?? resolvedRing;

    return JsonEditorPalette(
      background: surface,
      foreground:
          foreground ??
          _chromeForegroundFor(
            surface,
            theme['root']?.color,
            theme['plain']?.color,
          ),
      key: key ?? find(const ['attr', 'keyword', 'variable']) ?? defaults.key,
      string:
          string ?? find(const ['string', 'meta-string']) ?? defaults.string,
      number: number ?? find(const ['number']) ?? defaults.number,
      boolean:
          boolean ?? find(const ['literal', 'built_in']) ?? defaults.boolean,
      nullValue:
          nullValue ??
          find(const ['keyword']) ??
          find(const ['literal']) ??
          defaults.nullValue,
      bracket:
          bracket ??
          find(const ['punctuation', 'operator', 'root']) ??
          defaults.bracket,
      actionIcon:
          actionIcon ??
          find(const ['comment']) ??
          theme['root']?.color ??
          defaults.bracket,
      matchFill: resolvedHighlight,
      matchText: resolvedHighlightText,
      currentMatchFill: resolvedActiveMatch,
      currentMatchText:
          currentMatchText ??
          _contrastingOn(resolvedActiveMatch, over: surface),
      focusRing: resolvedRing,
      selectionFill:
          selectionFill ??
          resolvedRing.withValues(alpha: isDarkSurface ? 0.24 : 0.15),
      selectionBorder:
          selectionBorder ??
          resolvedRing.withValues(alpha: isDarkSurface ? 0.70 : 0.55),
      hoverFill:
          hoverFill ??
          (isDarkSurface ? const Color(0x12FFFFFF) : const Color(0x0D000000)),
      actionBackground: actionBackground,
      link: link ?? find(const ['link', 'symbol']),
      error:
          error ??
          (isDarkSurface ? const Color(0xFFF28B82) : const Color(0xFFB3261E)),
      circularReference: circularReference ?? find(const ['comment']),
      added: added,
      removed: removed,
      changed: changed,
    );
  }

  /// Background of the tree surface.
  final Color? background;

  /// Color of chrome text and icons (search bar, footer, context menu).
  ///
  /// Falls back to [bracket] when unset.
  final Color? foreground;

  /// Color of object keys.
  final Color key;

  /// Color of string values.
  final Color string;

  /// Color of number values.
  final Color number;

  /// Color of boolean values.
  final Color boolean;

  /// Color of `null` values.
  final Color nullValue;

  /// Color of brackets and punctuation.
  final Color bracket;

  /// Color of row action icons.
  final Color? actionIcon;

  /// Background of rows matching the search query.
  final Color? matchFill;

  /// Text color of rows matching the search query.
  final Color? matchText;

  /// Background of the current search match.
  final Color? currentMatchFill;

  /// Text color of the current search match.
  final Color? currentMatchText;

  /// High-contrast keyboard focus-ring color.
  final Color focusRing;

  /// Fill used for selected rows.
  final Color selectionFill;

  /// Border and leading accent color for selected rows.
  final Color? selectionBorder;

  /// Subtle fill painted behind hovered rows.
  final Color? hoverFill;

  /// Optional background color behind the row action buttons (transparent when
  /// unset).
  final Color? actionBackground;

  /// Color used for clickable URL string values (defaults to [string]).
  final Color? link;

  /// Color used for error states and invalid-regex notices.
  final Color? error;

  /// Color used for circular reference markers (defaults to [nullValue]).
  final Color? circularReference;

  /// Color of added nodes in a comparison, drawn thin behind them.
  ///
  /// A green that suits the background when unset; see [markColor].
  final Color? added;

  /// Color of removed nodes in a comparison (a red when unset).
  final Color? removed;

  /// Color of changed nodes in a comparison (an amber when unset).
  final Color? changed;

  /// The color for [kind] on a light or dark background.
  Color markColor(JsonDiffKind kind, {required bool isDark}) => switch (kind) {
    JsonDiffKind.added =>
      added ?? (isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A)),
    JsonDiffKind.removed =>
      removed ?? (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626)),
    JsonDiffKind.changed =>
      changed ?? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706)),
  };

  static const _darkString = Color(0xFF80CBC4);
  static const _darkNumber = Color(0xFF90CAF9);
  static const _darkBoolean = Color(0xFFFFB74D);

  /// Accessible standalone defaults.
  static const JsonEditorPalette defaults = JsonEditorPalette(
    foreground: Color(0xFF424242),
    key: Color(0xFF8E24AA),
    string: Color(0xFF00796B),
    number: Color(0xFF1565C0),
    boolean: Color(0xFFB45309),
    nullValue: Color(0xFFB3261E),
    bracket: Color(0xFF616161),
    focusRing: Color(0xFF1565C0),
    selectionFill: Color(0x241565C0),
    selectionBorder: Color(0x8C1565C0),
  );

  /// Returns a copy with the given colors replaced.
  ///
  /// For nullable colors, omit the parameter to keep the current value,
  /// pass `() => null` to clear it, or pass `() => color` to set it.
  JsonEditorPalette copyWith({
    ValueGetter<Color?>? background,
    ValueGetter<Color?>? foreground,
    Color? key,
    Color? string,
    Color? number,
    Color? boolean,
    Color? nullValue,
    Color? bracket,
    ValueGetter<Color?>? actionIcon,
    ValueGetter<Color?>? matchFill,
    ValueGetter<Color?>? matchText,
    ValueGetter<Color?>? currentMatchFill,
    ValueGetter<Color?>? currentMatchText,
    Color? focusRing,
    Color? selectionFill,
    ValueGetter<Color?>? selectionBorder,
    ValueGetter<Color?>? hoverFill,
    ValueGetter<Color?>? actionBackground,
    ValueGetter<Color?>? link,
    ValueGetter<Color?>? error,
    ValueGetter<Color?>? circularReference,
    ValueGetter<Color?>? added,
    ValueGetter<Color?>? removed,
    ValueGetter<Color?>? changed,
  }) {
    return JsonEditorPalette(
      background: background == null ? this.background : background(),
      foreground: foreground == null ? this.foreground : foreground(),
      key: key ?? this.key,
      string: string ?? this.string,
      number: number ?? this.number,
      boolean: boolean ?? this.boolean,
      nullValue: nullValue ?? this.nullValue,
      bracket: bracket ?? this.bracket,
      actionIcon: actionIcon == null ? this.actionIcon : actionIcon(),
      matchFill: matchFill == null ? this.matchFill : matchFill(),
      matchText: matchText == null ? this.matchText : matchText(),
      currentMatchFill: currentMatchFill == null
          ? this.currentMatchFill
          : currentMatchFill(),
      currentMatchText: currentMatchText == null
          ? this.currentMatchText
          : currentMatchText(),
      focusRing: focusRing ?? this.focusRing,
      selectionFill: selectionFill ?? this.selectionFill,
      selectionBorder: selectionBorder == null
          ? this.selectionBorder
          : selectionBorder(),
      hoverFill: hoverFill == null ? this.hoverFill : hoverFill(),
      actionBackground: actionBackground == null
          ? this.actionBackground
          : actionBackground(),
      link: link == null ? this.link : link(),
      error: error == null ? this.error : error(),
      circularReference: circularReference == null
          ? this.circularReference
          : circularReference(),
      added: added == null ? this.added : added(),
      removed: removed == null ? this.removed : removed(),
      changed: changed == null ? this.changed : changed(),
    );
  }

  /// Linearly interpolates between two palettes.
  static JsonEditorPalette? lerp(
    JsonEditorPalette? a,
    JsonEditorPalette? b,
    double t,
  ) {
    if (a == null) return b;
    if (b == null) return a;
    if (t <= 0) return a;
    if (t >= 1) return b;
    Color? mix(Color? x, Color? y) => Color.lerp(x, y, t);
    return JsonEditorPalette(
      background: mix(a.background, b.background),
      foreground: mix(a.foreground, b.foreground),
      key: Color.lerp(a.key, b.key, t)!,
      string: Color.lerp(a.string, b.string, t)!,
      number: Color.lerp(a.number, b.number, t)!,
      boolean: Color.lerp(a.boolean, b.boolean, t)!,
      nullValue: Color.lerp(a.nullValue, b.nullValue, t)!,
      bracket: Color.lerp(a.bracket, b.bracket, t)!,
      actionIcon: mix(a.actionIcon, b.actionIcon),
      matchFill: mix(a.matchFill, b.matchFill),
      matchText: mix(a.matchText, b.matchText),
      currentMatchFill: mix(a.currentMatchFill, b.currentMatchFill),
      currentMatchText: mix(a.currentMatchText, b.currentMatchText),
      focusRing: Color.lerp(a.focusRing, b.focusRing, t)!,
      selectionFill: Color.lerp(a.selectionFill, b.selectionFill, t)!,
      selectionBorder: mix(a.selectionBorder, b.selectionBorder),
      hoverFill: mix(a.hoverFill, b.hoverFill),
      actionBackground: mix(a.actionBackground, b.actionBackground),
      link: mix(a.link, b.link),
      error: mix(a.error, b.error),
      circularReference: mix(a.circularReference, b.circularReference),
      added: mix(a.added, b.added),
      removed: mix(a.removed, b.removed),
      changed: mix(a.changed, b.changed),
    );
  }

  /// Picks black or white with higher contrast over [color].
  static Color _contrastingOn(Color color, {Color? over}) {
    final opaque = _compositeOver(color, over ?? const Color(0xFFFFFFFF));
    const black = Color(0xFF000000);
    const white = Color(0xFFFFFFFF);
    return contrastRatio(white, opaque) >= contrastRatio(black, opaque)
        ? white
        : black;
  }

  static Color _compositeOver(Color fg, Color bg) {
    final alpha = fg.a;
    if (alpha >= 1.0) return fg;
    final inv = 1.0 - alpha;
    return Color.from(
      alpha: 1.0,
      red: fg.r * alpha + bg.r * inv,
      green: fg.g * alpha + bg.g * inv,
      blue: fg.b * alpha + bg.b * inv,
    );
  }

  /// Picks the first accent with at least 3:1 contrast against [background],
  /// falling back to whichever of black/white contrasts better.
  static Color _focusRingFor(Color? background, List<Color?> candidates) {
    final surface = background ?? const Color(0xFFFFFFFF);
    for (final candidate in candidates) {
      if (candidate != null && contrastRatio(candidate, surface) >= 3.0) {
        return candidate;
      }
    }
    const black = Color(0xFF000000);
    const white = Color(0xFFFFFFFF);
    return contrastRatio(black, surface) >= contrastRatio(white, surface)
        ? black
        : white;
  }

  /// Picks readable chrome text for [surface].
  ///
  /// A theme's `root`/`plain` color is used only when it clears 4.5:1 against
  /// the surface; without a surface there is nothing to check, so the neutral
  /// default is kept. Otherwise black or white is chosen by contrast.
  static Color _chromeForegroundFor(
    Color? surface,
    Color? rootColor,
    Color? plainColor,
  ) {
    if (surface == null) return defaults.foreground!;
    for (final candidate in [rootColor, plainColor]) {
      if (candidate != null && contrastRatio(candidate, surface) >= 4.5) {
        return candidate;
      }
    }
    const black = Color(0xFF000000);
    const white = Color(0xFFFFFFFF);
    return contrastRatio(white, surface) >= contrastRatio(black, surface)
        ? white
        : black;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorPalette &&
          background == other.background &&
          foreground == other.foreground &&
          key == other.key &&
          string == other.string &&
          number == other.number &&
          boolean == other.boolean &&
          nullValue == other.nullValue &&
          bracket == other.bracket &&
          actionIcon == other.actionIcon &&
          matchFill == other.matchFill &&
          matchText == other.matchText &&
          currentMatchFill == other.currentMatchFill &&
          currentMatchText == other.currentMatchText &&
          focusRing == other.focusRing &&
          selectionFill == other.selectionFill &&
          selectionBorder == other.selectionBorder &&
          hoverFill == other.hoverFill &&
          actionBackground == other.actionBackground &&
          link == other.link &&
          error == other.error &&
          circularReference == other.circularReference &&
          added == other.added &&
          removed == other.removed &&
          changed == other.changed;

  @override
  int get hashCode => Object.hashAll([
    background,
    foreground,
    key,
    string,
    number,
    boolean,
    nullValue,
    bracket,
    actionIcon,
    matchFill,
    matchText,
    currentMatchFill,
    currentMatchText,
    focusRing,
    selectionFill,
    selectionBorder,
    hoverFill,
    actionBackground,
    link,
    error,
    circularReference,
    added,
    removed,
    changed,
  ]);
}
