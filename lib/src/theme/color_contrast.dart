import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// WCAG 2.1 contrast ratio between two opaque colors (`1.0` to `21.0`).
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// [color], moved [toward] another color just far enough to clear WCAG 4.5:1
/// against [on]. Stays as it is when [toward] is no easier to read.
Color readableColor(Color color, {required Color on, required Color toward}) {
  if (contrastRatio(toward, on) <= contrastRatio(color, on)) return color;
  for (var step = 0; step < 10; step++) {
    final mixed = Color.lerp(color, toward, step / 10)!;
    if (contrastRatio(mixed, on) >= 4.5) return mixed;
  }
  return toward;
}

/// WCAG 2.1 relative luminance of [color].
double relativeLuminance(Color color) {
  double channel(num component) {
    final value = component <= 1 ? component.toDouble() : component / 255.0;
    return value <= 0.04045
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}
