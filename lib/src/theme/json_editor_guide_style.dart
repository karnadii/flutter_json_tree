import 'package:material_ui/material_ui.dart';

/// Visual line pattern for indentation guides.
enum JsonEditorGuidePattern {
  /// A continuous line.
  solid,

  /// A dashed line with short segments.
  dashed,

  /// A dotted line with very short segments.
  dotted,
}

/// Structural layout of indentation guides.
enum JsonEditorGuideLayout {
  /// Code-editor style vertical scope guides running from each opening
  /// collection down to its matching closing bracket.
  code,

  /// Folder-tree style guides with horizontal branch connectors (`├─` / `└─`)
  /// leading into each child row.
  tree,
}

/// Appearance of indentation guide lines.
@immutable
final class JsonEditorGuideStyle {
  /// Creates a guide style.
  const JsonEditorGuideStyle({
    this.visible = true,
    this.pattern = JsonEditorGuidePattern.dashed,
    this.layout = JsonEditorGuideLayout.code,
    this.width = 1.2,
    this.color,
  });

  /// Whether guides are drawn.
  final bool visible;

  /// Dash pattern.
  final JsonEditorGuidePattern pattern;

  /// Structural guide layout ([JsonEditorGuideLayout.code] vs
  /// [JsonEditorGuideLayout.tree]).
  final JsonEditorGuideLayout layout;

  /// Stroke width.
  final double width;

  /// Optional explicit stroke color; derived from the palette when `null`.
  final Color? color;

  /// Default visible guide style.
  static const JsonEditorGuideStyle defaults = JsonEditorGuideStyle();

  /// Returns a copy with the given fields replaced.
  ///
  /// For the nullable [color], omit the parameter to keep the current
  /// value, pass `() => null` to clear it, or pass `() => color` to set it.
  JsonEditorGuideStyle copyWith({
    bool? visible,
    JsonEditorGuidePattern? pattern,
    JsonEditorGuideLayout? layout,
    double? width,
    ValueGetter<Color?>? color,
  }) {
    return JsonEditorGuideStyle(
      visible: visible ?? this.visible,
      pattern: pattern ?? this.pattern,
      layout: layout ?? this.layout,
      width: width ?? this.width,
      color: color == null ? this.color : color(),
    );
  }

  /// Linearly interpolates between two guide styles.
  static JsonEditorGuideStyle? lerp(
    JsonEditorGuideStyle? a,
    JsonEditorGuideStyle? b,
    double t,
  ) {
    if (a == null) return b;
    if (b == null) return a;
    if (t <= 0) return a;
    if (t >= 1) return b;
    return JsonEditorGuideStyle(
      visible: t < 0.5 ? a.visible : b.visible,
      pattern: t < 0.5 ? a.pattern : b.pattern,
      layout: t < 0.5 ? a.layout : b.layout,
      width: a.width + (b.width - a.width) * t,
      color: Color.lerp(a.color, b.color, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorGuideStyle &&
          visible == other.visible &&
          pattern == other.pattern &&
          layout == other.layout &&
          width == other.width &&
          color == other.color;

  @override
  int get hashCode => Object.hash(visible, pattern, layout, width, color);
}
