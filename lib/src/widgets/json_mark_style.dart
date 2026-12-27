import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_diff.dart';
import '../core/json_node_marks.dart';
import '../theme/json_tree_style.dart';

/// Colors of marked nodes on the surface of one view.
@internal
@immutable
final class JsonMarkStyle {
  /// Resolves the colors for [style] in [context].
  factory JsonMarkStyle.of(BuildContext context, JsonEditorStyle style) {
    final background = style.palette.background;
    final scheme = Theme.of(context).colorScheme;
    final surface = background != null && background.a > 0
        ? Color.alphaBlend(background, scheme.surface)
        : scheme.surface;
    return JsonMarkStyle._(
      style,
      isDark: ThemeData.estimateBrightnessForColor(surface) == Brightness.dark,
    );
  }

  const JsonMarkStyle._(this.style, {required this.isDark});

  /// The style of the view.
  final JsonEditorStyle style;

  /// Whether marks are drawn on a dark surface.
  final bool isDark;

  /// Width of the bar at the start of a marked row.
  static const double barWidth = 3;

  /// The full color of [kind].
  Color color(JsonDiffKind kind) =>
      style.palette.markColor(kind, isDark: isDark);

  /// The tint behind a node with [mark], or `null` when it has none.
  Color? fill(JsonNodeMark mark) => switch (mark.kind) {
    final kind? => color(kind).withValues(
      alpha: switch ((isDark, mark.isCurrent)) {
        (false, false) => 0.12,
        (false, true) => 0.26,
        (true, false) => 0.14,
        (true, true) => 0.30,
      },
    ),
    null => null,
  };

  /// The bar at the start of a row with [mark], or `null`.
  ///
  /// A closed collection with marks inside gets a paler one.
  Color? bar(JsonNodeMark mark) => switch (mark.kind) {
    final kind? => color(kind),
    null when mark.hasInside => color(
      JsonDiffKind.changed,
    ).withValues(alpha: 0.55),
    null => null,
  };
}
