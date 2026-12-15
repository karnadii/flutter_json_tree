import 'dart:collection';

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

const int _kMaxMeasuredChromeLabels = 128;

@immutable
final class _ChromeLabelKey {
  const _ChromeLabelKey(
    this.text,
    this.fontSize,
    this.fontWeight,
    this.fontFamily,
    this.textDirection,
    this.textScaler,
  );

  final String text;
  final double? fontSize;
  final FontWeight? fontWeight;
  final String? fontFamily;
  final TextDirection textDirection;
  final TextScaler textScaler;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _ChromeLabelKey &&
          other.text == text &&
          other.fontSize == fontSize &&
          other.fontWeight == fontWeight &&
          other.fontFamily == fontFamily &&
          other.textDirection == textDirection &&
          other.textScaler == textScaler;

  @override
  int get hashCode => Object.hash(
    text,
    fontSize,
    fontWeight,
    fontFamily,
    textDirection,
    textScaler,
  );
}

final LinkedHashMap<_ChromeLabelKey, double> _chromeWidthCache =
    LinkedHashMap<_ChromeLabelKey, double>();

/// Measures [text] with a bounded 128-entry LRU cache to avoid allocating and
/// laying out transient [TextPainter]s on every chrome rebuild.
@internal
double measureChromeTextWidth(
  String text,
  TextStyle style,
  TextDirection textDirection,
  TextScaler textScaler,
) {
  if (text.isEmpty) return 0;
  final key = _ChromeLabelKey(
    text,
    style.fontSize,
    style.fontWeight,
    style.fontFamily,
    textDirection,
    textScaler,
  );
  final existing = _chromeWidthCache.remove(key);
  if (existing != null) {
    _chromeWidthCache[key] = existing;
    return existing;
  }
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: textDirection,
    textScaler: textScaler,
  )..layout();
  final width = painter.width;
  painter.dispose();
  if (_chromeWidthCache.length >= _kMaxMeasuredChromeLabels) {
    _chromeWidthCache.remove(_chromeWidthCache.keys.first);
  }
  _chromeWidthCache[key] = width;
  return width;
}
