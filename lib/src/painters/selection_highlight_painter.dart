import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Paints the selection fill, perimeter border, and optional leading accent
/// stripe for a single selected row, seamlessly merging borders with adjacent
/// selected rows above or below it.
class SelectionHighlightPainter extends CustomPainter {
  /// Creates a selection highlight painter.
  const SelectionHighlightPainter({
    required this.fillColor,
    required this.borderColor,
    required this.accentColor,
    required this.showAccentStripe,
    this.showBorder = true,
    required this.mergeTop,
    required this.mergeBottom,
    required this.textDirection,
    this.radius = 4.0,
    this.accentWidth = 3.0,
    this.startInset = 1.0,
    this.borderWidth = 1.0,
  });

  /// Tinted surface fill color.
  final Color fillColor;

  /// Outer perimeter stroke color.
  final Color borderColor;

  /// Leading accent stripe color.
  final Color accentColor;

  /// Whether to paint the leading vertical accent stripe.
  final bool showAccentStripe;

  /// Whether to paint the outer perimeter border.
  final bool showBorder;

  /// Whether the row immediately above is also selected.
  final bool mergeTop;

  /// Whether the row immediately below is also selected.
  final bool mergeBottom;

  /// Layout direction used to place the leading accent stripe.
  final TextDirection textDirection;

  /// Outer corner radius for unmerged ends of a selection run.
  final double radius;

  /// Width of the leading accent stripe.
  final double accentWidth;

  /// Horizontal inset from the leading edge (start in LTR, right in RTL).
  final double startInset;

  /// Stroke width of the perimeter border when [showBorder] is true.
  final double borderWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 0) return;
    final top = mergeTop ? 0.0 : 1.0;
    final bottom = mergeBottom ? size.height : size.height - 1.0;
    if (bottom <= top) return;

    final left = textDirection == TextDirection.rtl ? 1.0 : startInset;
    final right = textDirection == TextDirection.rtl
        ? size.width - startInset
        : size.width - 1.0;
    if (right <= left) return;
    final rect = Rect.fromLTRB(left, top, right, bottom);
    final topRadius = mergeTop ? Radius.zero : Radius.circular(radius);
    final bottomRadius = mergeBottom ? Radius.zero : Radius.circular(radius);
    final rrect = RRect.fromRectAndCorners(
      rect,
      topLeft: topRadius,
      topRight: topRadius,
      bottomLeft: bottomRadius,
      bottomRight: bottomRadius,
    );

    canvas.drawRRect(rrect, Paint()..color = fillColor);

    if (showAccentStripe) {
      canvas.save();
      canvas.clipRRect(rrect);
      final stripeRect = textDirection == TextDirection.rtl
          ? Rect.fromLTWH(
              rect.right - accentWidth,
              top,
              accentWidth,
              bottom - top,
            )
          : Rect.fromLTWH(rect.left, top, accentWidth, bottom - top);
      canvas.drawRect(stripeRect, Paint()..color = accentColor);
      canvas.restore();
    }

    if (!showBorder) return;

    final borderPaint = Paint()
      ..color = borderColor
      ..strokeWidth = borderWidth
      ..style = PaintingStyle.stroke;

    final inner = rrect.deflate(borderWidth / 2);
    if (!mergeTop && !mergeBottom) {
      canvas.drawRRect(inner, borderPaint);
      return;
    }

    final l = inner.left;
    final r = inner.right;
    if (mergeTop && mergeBottom) {
      canvas.drawLine(Offset(l, 0), Offset(l, size.height), borderPaint);
      canvas.drawLine(Offset(r, 0), Offset(r, size.height), borderPaint);
      return;
    }

    final cr = math.min(
      math.max(0.0, radius - 0.5),
      math.min(inner.width / 2, inner.height),
    );
    final corner = Radius.circular(cr);
    if (!mergeTop && mergeBottom) {
      final t = inner.top;
      final path = Path()
        ..moveTo(l, size.height)
        ..lineTo(l, t + cr)
        ..arcToPoint(Offset(l + cr, t), radius: corner, clockwise: true)
        ..lineTo(r - cr, t)
        ..arcToPoint(Offset(r, t + cr), radius: corner, clockwise: true)
        ..lineTo(r, size.height);
      canvas.drawPath(path, borderPaint);
      return;
    }

    final b = inner.bottom;
    final path = Path()
      ..moveTo(l, 0)
      ..lineTo(l, b - cr)
      ..arcToPoint(Offset(l + cr, b), radius: corner, clockwise: false)
      ..lineTo(r - cr, b)
      ..arcToPoint(Offset(r, b - cr), radius: corner, clockwise: false)
      ..lineTo(r, 0);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant SelectionHighlightPainter old) =>
      fillColor != old.fillColor ||
      borderColor != old.borderColor ||
      accentColor != old.accentColor ||
      showAccentStripe != old.showAccentStripe ||
      showBorder != old.showBorder ||
      mergeTop != old.mergeTop ||
      mergeBottom != old.mergeBottom ||
      textDirection != old.textDirection ||
      radius != old.radius ||
      accentWidth != old.accentWidth ||
      startInset != old.startInset ||
      borderWidth != old.borderWidth;
}
