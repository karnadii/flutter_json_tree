import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Overall size presets for a `JsonTree`, scaling rows, typography,
/// indentation, checkboxes, action buttons, and surrounding chrome.
enum JsonEditorSize {
  /// Adapts automatically to platform (touch vs pointer) and viewport width.
  adaptive,

  /// Extra-small code-editor preset (`0px` vertical padding, `18px` targets,
  /// `12px` font, `12px` indent; [JsonEditorMetrics.xs]).
  xs,

  /// Small compact pointer preset (`1px` vertical padding, `22px` targets,
  /// `13px` font, `14px` indent; [JsonEditorMetrics.sm]).
  sm,

  /// Medium default preset (`2px` vertical padding, `24px` targets,
  /// `14px` font, `16px` indent; [JsonEditorMetrics.md]).
  md,

  /// Large touch-oriented preset (`8px` vertical padding, `36px` targets,
  /// `48px` menus, `14px` font; [JsonEditorMetrics.lg]).
  lg,
}

/// Sizing, typography, and spacing measurements for JSON tree rows, actions,
/// and menus.
///
/// Structural text formatting lives in `JsonTreeFormat`, guide appearance in
/// `JsonEditorGuideStyle`, icon customization in `JsonEditorIcons`, and colors in
/// `JsonEditorPalette`.
@immutable
final class JsonEditorMetrics {
  /// Creates sizing and spacing measurements.
  const JsonEditorMetrics({
    this.fontSize = 14,
    this.fontFamily,
    this.fontFamilyFallback = defaultFontFamilyFallback,
    this.verticalPadding = 2,
    this.horizontalPadding = 4,
    this.actionExtent = 24,
    this.menuItemHeight = 40,
    this.indentWidth = 16,
    this.borderRadius = 12,
  });

  /// Adapts metrics to the current platform (touch vs pointer) and window width.
  factory JsonEditorMetrics.adaptive(BuildContext context) {
    final platform = Theme.of(context).platform;
    final touch =
        platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.fuchsia;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return JsonEditorMetrics(
      fontSize: narrow ? 13 : 14,
      verticalPadding: touch ? 6 : 2,
      actionExtent: touch ? 36 : (narrow ? 22 : 24),
      menuItemHeight: touch ? 48 : 40,
      indentWidth: narrow ? 12 : 16,
    );
  }

  /// Resolves a [JsonEditorSize] preset for the current [context].
  factory JsonEditorMetrics.fromSize(
    BuildContext context,
    JsonEditorSize size,
  ) {
    return switch (size) {
      JsonEditorSize.adaptive => JsonEditorMetrics.adaptive(context),
      JsonEditorSize.xs => xs,
      JsonEditorSize.sm => sm,
      JsonEditorSize.md => md,
      JsonEditorSize.lg => lg,
    };
  }

  /// Platform-adaptive monospace fallback font stack used when [fontFamily]
  /// is `null` or missing glyphs.
  static const List<String> defaultFontFamilyFallback = <String>[
    'SF Mono',
    'Menlo',
    'JetBrains Mono',
    'Cascadia Code',
    'Consolas',
    'Roboto Mono',
    'DejaVu Sans Mono',
    'Liberation Mono',
    'Noto Sans Mono',
    'monospace',
  ];

  /// Extra-small code-editor preset with zero vertical line gap.
  static const JsonEditorMetrics xs = JsonEditorMetrics(
    fontSize: 12,
    verticalPadding: 0,
    horizontalPadding: 2,
    actionExtent: 18,
    menuItemHeight: 32,
    indentWidth: 12,
    borderRadius: 6,
  );

  /// Small compact pointer-oriented preset.
  static const JsonEditorMetrics sm = JsonEditorMetrics(
    fontSize: 13,
    verticalPadding: 1,
    actionExtent: 22,
    menuItemHeight: 36,
    indentWidth: 14,
  );

  /// Medium default standalone measurements.
  static const JsonEditorMetrics md = JsonEditorMetrics();

  /// Large touch-oriented preset with 48px menu targets.
  static const JsonEditorMetrics lg = JsonEditorMetrics(
    verticalPadding: 8,
    actionExtent: 36,
    menuItemHeight: 48,
  );

  /// Default standalone measurements (identical to [md]).
  static const JsonEditorMetrics defaults = md;

  /// Base text size before [MediaQuery] text scaling.
  final double fontSize;

  /// Optional monospace font family; falls back to [fontFamilyFallback].
  final String? fontFamily;

  /// Fallback font family list passed to rendered row [TextStyle]s.
  final List<String> fontFamilyFallback;

  /// Vertical padding above and below each row.
  final double verticalPadding;

  /// Horizontal leading padding before the depth-0 chevron.
  final double horizontalPadding;

  /// Extent of row action buttons and optional selection checkboxes.
  final double actionExtent;

  /// Height of a context-menu row.
  final double menuItemHeight;

  /// Horizontal space per indentation level.
  final double indentWidth;

  /// Corner radius used by the search bar and context menu surface.
  final double borderRadius;

  /// Returns a copy with the given fields replaced.
  ///
  /// For the nullable [fontFamily], omit the parameter to keep the current
  /// value, pass `() => null` to clear it, or pass `() => family` to set it.
  JsonEditorMetrics copyWith({
    double? fontSize,
    ValueGetter<String?>? fontFamily,
    List<String>? fontFamilyFallback,
    double? verticalPadding,
    double? horizontalPadding,
    double? actionExtent,
    double? menuItemHeight,
    double? indentWidth,
    double? borderRadius,
  }) {
    return JsonEditorMetrics(
      fontSize: fontSize ?? this.fontSize,
      fontFamily: fontFamily == null ? this.fontFamily : fontFamily(),
      fontFamilyFallback: fontFamilyFallback ?? this.fontFamilyFallback,
      verticalPadding: verticalPadding ?? this.verticalPadding,
      horizontalPadding: horizontalPadding ?? this.horizontalPadding,
      actionExtent: actionExtent ?? this.actionExtent,
      menuItemHeight: menuItemHeight ?? this.menuItemHeight,
      indentWidth: indentWidth ?? this.indentWidth,
      borderRadius: borderRadius ?? this.borderRadius,
    );
  }

  /// Linearly interpolates between two metrics values.
  static JsonEditorMetrics? lerp(
    JsonEditorMetrics? a,
    JsonEditorMetrics? b,
    double t,
  ) {
    if (a == null) return b;
    if (b == null) return a;
    if (t <= 0) return a;
    if (t >= 1) return b;
    T discrete<T>(T x, T y) => t < 0.5 ? x : y;
    double mix(double x, double y) => x + (y - x) * t;
    return JsonEditorMetrics(
      fontSize: mix(a.fontSize, b.fontSize),
      fontFamily: discrete(a.fontFamily, b.fontFamily),
      fontFamilyFallback: discrete(a.fontFamilyFallback, b.fontFamilyFallback),
      verticalPadding: mix(a.verticalPadding, b.verticalPadding),
      horizontalPadding: mix(a.horizontalPadding, b.horizontalPadding),
      actionExtent: mix(a.actionExtent, b.actionExtent),
      menuItemHeight: mix(a.menuItemHeight, b.menuItemHeight),
      indentWidth: mix(a.indentWidth, b.indentWidth),
      borderRadius: mix(a.borderRadius, b.borderRadius),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorMetrics &&
          fontSize == other.fontSize &&
          fontFamily == other.fontFamily &&
          listEquals(fontFamilyFallback, other.fontFamilyFallback) &&
          verticalPadding == other.verticalPadding &&
          horizontalPadding == other.horizontalPadding &&
          actionExtent == other.actionExtent &&
          menuItemHeight == other.menuItemHeight &&
          indentWidth == other.indentWidth &&
          borderRadius == other.borderRadius;

  @override
  int get hashCode => Object.hashAll([
    fontSize,
    fontFamily,
    Object.hashAll(fontFamilyFallback),
    verticalPadding,
    horizontalPadding,
    actionExtent,
    menuItemHeight,
    indentWidth,
    borderRadius,
  ]);
}
