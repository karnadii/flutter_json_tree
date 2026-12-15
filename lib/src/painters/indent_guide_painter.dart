import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/json_editor_guide_style.dart';

/// Draws indentation guides for one row.
///
/// [leadingOffset] is the fixed gap before the depth-0 chevron; the optional
/// selection checkbox lives in a separate slot outside this painter, so guides stay
/// centered under chevrons with selection enabled. [guideContinues] is
/// computed by the row from expansion state and sibling information, so
/// collapsed collections and bracketless trees never leave dangling lines.
/// A closing row bends at column [depth] (the opening chevron's column) while
/// the flags continue to describe only its ancestor columns.
class IndentGuidePainter extends CustomPainter {
  /// Creates an indent guide painter.
  IndentGuidePainter({
    required this.depth,
    required this.indentWidth,
    required this.leadingOffset,
    required this.iconSize,
    required this.guideContinues,
    required this.isClosingBracket,
    required this.pattern,
    required this.color,
    required this.textDirection,
    this.layout = JsonEditorGuideLayout.code,
    this.hasChevron = false,
    this.rowOffset = 0,
    this.width = 1.2,
    this.activeGuideDepth,
    this.activeGuideColor,
  });

  /// Nesting depth of the row.
  final int depth;

  /// Horizontal space per level.
  final double indentWidth;

  /// Fixed space to the left of the depth-0 chevron.
  final double leadingOffset;

  /// Chevron icon size.
  final double iconSize;

  /// One flag per guide column (length == [depth]).
  final List<bool> guideContinues;

  /// Whether this row is a collection's closing bracket.
  final bool isClosingBracket;

  /// Dash pattern.
  final JsonEditorGuidePattern pattern;

  /// Structural guide layout (`code` scope lines vs folder `tree` branches).
  final JsonEditorGuideLayout layout;

  /// Whether this row displays an expansion chevron (`tree` layout only).
  final bool hasChevron;

  /// Guide color.
  final Color color;

  /// Layout direction.
  final TextDirection textDirection;

  /// Vertical offset used to phase-align dashes across rows.
  final double rowOffset;

  /// Stroke width.
  final double width;

  /// Guide column depth highlighted for an active hovered/menu collection.
  final int? activeGuideDepth;

  /// Highlight color used for [activeGuideDepth].
  final Color? activeGuideColor;

  double _xFor(int column, double rowWidth) {
    final fromStart = leadingOffset + column * indentWidth + iconSize / 2;
    return textDirection == TextDirection.rtl
        ? rowWidth - fromStart
        : fromStart;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (color == Colors.transparent) return;
    if (depth == 0 && !isClosingBracket) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    final activePaint = activeGuideDepth != null && activeGuideColor != null
        ? (Paint()
            ..color = activeGuideColor!
            ..strokeWidth = width + 0.5
            ..style = PaintingStyle.stroke)
        : null;
    Paint paintFor(int column) =>
        activePaint != null && column == activeGuideDepth ? activePaint : paint;
    final dashHeight = pattern == JsonEditorGuidePattern.dotted ? 1.0 : 4.0;
    final dashSpace = pattern == JsonEditorGuidePattern.dotted ? 2.0 : 3.0;

    final verticalLimit =
        layout == JsonEditorGuideLayout.tree && !isClosingBracket && depth > 0
        ? depth - 1
        : depth;
    for (var column = 0; column < verticalLimit; column++) {
      final continues =
          column < guideContinues.length && guideContinues[column];
      if (!continues) continue;
      final x = _xFor(column, size.width);
      _vertical(
        canvas,
        x,
        0,
        size.height,
        paintFor(column),
        dashHeight,
        dashSpace,
      );
    }

    if (layout == JsonEditorGuideLayout.tree &&
        !isClosingBracket &&
        depth > 0) {
      final column = depth - 1;
      final x = _xFor(column, size.width);
      final colPaint = paintFor(column);
      final midY = size.height / 2;
      final tickLen = hasChevron
          ? math.max(2.0, indentWidth - iconSize / 2)
          : math.max(6.0, indentWidth + iconSize / 2 - 4);
      final tick = textDirection == TextDirection.rtl ? -tickLen : tickLen;
      final continues =
          column < guideContinues.length && guideContinues[column];
      if (continues) {
        _vertical(canvas, x, 0, size.height, colPaint, dashHeight, dashSpace);
        _horizontal(canvas, x, x + tick, midY, colPaint, dashHeight, dashSpace);
      } else if (pattern == JsonEditorGuidePattern.solid) {
        canvas.drawPath(
          Path()
            ..moveTo(x, 0)
            ..lineTo(x, midY)
            ..lineTo(x + tick, midY),
          colPaint,
        );
      } else {
        _dashedBend(canvas, x, midY, tick, colPaint, dashHeight, dashSpace);
      }
    }

    if (isClosingBracket) {
      // The parser stores a closing row's depth equal to its collection's
      // depth, so the bend sits at column `depth` (the opening chevron's
      // column), one past the last ancestor guide.
      final x = _xFor(depth, size.width);
      final closePaint = paintFor(depth);
      final midY = size.height / 2;
      final closingTickLen = math.max(6.0, iconSize / 2 - 4);
      final tick = textDirection == TextDirection.rtl
          ? -closingTickLen
          : closingTickLen;
      if (pattern == JsonEditorGuidePattern.solid) {
        canvas.drawPath(
          Path()
            ..moveTo(x, 0)
            ..lineTo(x, midY)
            ..lineTo(x + tick, midY),
          closePaint,
        );
      } else {
        _dashedBend(canvas, x, midY, tick, closePaint, dashHeight, dashSpace);
      }
    }
  }

  void _vertical(
    Canvas canvas,
    double x,
    double startY,
    double endY,
    Paint paint,
    double dashHeight,
    double dashSpace,
  ) {
    if (pattern == JsonEditorGuidePattern.solid) {
      canvas.drawLine(Offset(x, startY), Offset(x, endY), paint);
      return;
    }
    final period = dashHeight + dashSpace;
    final phase = period <= 0 ? 0.0 : rowOffset % period;
    var y = startY - phase;
    while (y < endY) {
      final from = y < startY ? startY : y;
      final to = (y + dashHeight).clamp(startY, endY).toDouble();
      if (to > from) canvas.drawLine(Offset(x, from), Offset(x, to), paint);
      y += period;
    }
  }

  void _horizontal(
    Canvas canvas,
    double startX,
    double endX,
    double y,
    Paint paint,
    double dashHeight,
    double dashSpace,
  ) {
    if (pattern == JsonEditorGuidePattern.solid) {
      canvas.drawLine(Offset(startX, y), Offset(endX, y), paint);
      return;
    }
    final period = dashHeight + dashSpace;
    final dir = endX >= startX ? 1.0 : -1.0;
    final total = (endX - startX).abs();
    var s = 0.0;
    while (s < total) {
      final to = math.min(total, s + dashHeight);
      canvas.drawLine(
        Offset(startX + dir * s, y),
        Offset(startX + dir * to, y),
        paint,
      );
      s += period;
    }
  }

  void _dashedBend(
    Canvas canvas,
    double x,
    double midY,
    double tick,
    Paint paint,
    double dashHeight,
    double dashSpace,
  ) {
    final period = dashHeight + dashSpace;
    final tickLen = tick.abs();
    final total = midY + tickLen;
    final phase = period <= 0 ? 0.0 : rowOffset % period;
    final dir = tick >= 0 ? 1.0 : -1.0;
    var s = -phase;
    while (s < total) {
      final from = s < 0 ? 0.0 : s;
      final to = (s + dashHeight).clamp(0.0, total).toDouble();
      if (to > from) {
        if (from < midY) {
          canvas.drawLine(
            Offset(x, from),
            Offset(x, math.min(to, midY)),
            paint,
          );
        }
        if (to > midY) {
          canvas.drawLine(
            Offset(x + dir * (math.max(from, midY) - midY), midY),
            Offset(x + dir * (to - midY), midY),
            paint,
          );
        }
      }
      s += period;
    }
  }

  @override
  bool shouldRepaint(covariant IndentGuidePainter old) =>
      depth != old.depth ||
      indentWidth != old.indentWidth ||
      leadingOffset != old.leadingOffset ||
      iconSize != old.iconSize ||
      color != old.color ||
      pattern != old.pattern ||
      layout != old.layout ||
      hasChevron != old.hasChevron ||
      width != old.width ||
      activeGuideDepth != old.activeGuideDepth ||
      activeGuideColor != old.activeGuideColor ||
      textDirection != old.textDirection ||
      (pattern != JsonEditorGuidePattern.solid && rowOffset != old.rowOffset) ||
      isClosingBracket != old.isClosingBracket ||
      !_sameFlags(guideContinues, old.guideContinues);

  static bool _sameFlags(List<bool> a, List<bool> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
