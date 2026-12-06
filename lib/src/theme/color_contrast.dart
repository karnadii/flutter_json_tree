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

/// WCAG 2.1 relative luminance of [color].
double relativeLuminance(Color color) {
  double channel(num component) {
    final value = component <= 1 ? component.toDouble() : component / 255.0;
    return value <= 0.03928
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}
