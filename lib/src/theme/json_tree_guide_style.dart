import 'package:material_ui/material_ui.dart';

/// Visual line pattern for indentation guides.
enum JsonTreeGuidePattern {
  /// A continuous line.
  solid,

  /// A dashed line with short segments.
  dashed,

  /// A dotted line with very short segments.
  dotted,
}

/// Structural layout of indentation guides.
enum JsonTreeGuideLayout {
  /// Code-editor style vertical scope guides running from each opening
  /// collection down to its matching closing bracket.
  code,

  /// Folder-tree style guides with horizontal branch connectors (`├─` / `└─`)
  /// leading into each child row.
  tree,
}

/// Appearance of indentation guide lines.
@immutable
class JsonTreeGuideStyle {
  /// Creates a guide style.
  const JsonTreeGuideStyle({
    this.visible = true,
    this.pattern = JsonTreeGuidePattern.dashed,
    this.layout = JsonTreeGuideLayout.code,
    this.width = 1.2,
    this.color,
  });

  /// Whether guides are drawn.
  final bool visible;

  /// Dash pattern.
  final JsonTreeGuidePattern pattern;

  /// Structural guide layout ([JsonTreeGuideLayout.code] vs
  /// [JsonTreeGuideLayout.tree]).
  final JsonTreeGuideLayout layout;

  /// Stroke width.
  final double width;

  /// Optional explicit stroke color; derived from the palette when `null`.
  final Color? color;

  /// Default visible guide style.
  static const JsonTreeGuideStyle defaults = JsonTreeGuideStyle();

  /// Returns a copy with the given fields replaced.
  ///
  /// Pass `clearColor: true` to reset [color] back to `null`.
  JsonTreeGuideStyle copyWith({
    bool? visible,
    JsonTreeGuidePattern? pattern,
    JsonTreeGuideLayout? layout,
    double? width,
    Color? color,
    bool clearColor = false,
  }) {
    return JsonTreeGuideStyle(
      visible: visible ?? this.visible,
      pattern: pattern ?? this.pattern,
      layout: layout ?? this.layout,
      width: width ?? this.width,
      color: clearColor ? null : color ?? this.color,
    );
  }

  /// Linearly interpolates between two guide styles.
  static JsonTreeGuideStyle? lerp(
    JsonTreeGuideStyle? a,
    JsonTreeGuideStyle? b,
    double t,
  ) {
    if (a == null) return b;
    if (b == null) return a;
    if (t <= 0) return a;
    if (t >= 1) return b;
    return JsonTreeGuideStyle(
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
      other is JsonTreeGuideStyle &&
          visible == other.visible &&
          pattern == other.pattern &&
          layout == other.layout &&
          width == other.width &&
          color == other.color;

  @override
  int get hashCode => Object.hash(visible, pattern, layout, width, color);
}
