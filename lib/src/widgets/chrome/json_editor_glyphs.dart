import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

/// Builds a custom-painted icon for the editor button widgets.
///
/// Used where Material has no fitting glyph; receives the resolved
/// foreground color and icon size so the glyph follows state and size like
/// an ordinary icon.
@internal
typedef JsonEditorGlyphBuilder = Widget Function(Color color, double size);

/// The "replace one match" glyph: a capital `R` with a curved downward arrow.
@internal
Widget jsonEditorReplaceGlyph(Color color, double size) => SizedBox.square(
  dimension: size,
  child: CustomPaint(painter: _ReplacePainter(color: color, all: false)),
);

/// The "replace all matches" glyph: a capital `R` with an eight-ray starburst.
@internal
Widget jsonEditorReplaceAllGlyph(Color color, double size) => SizedBox.square(
  dimension: size,
  child: CustomPaint(painter: _ReplacePainter(color: color, all: true)),
);

/// The "toggle replace row" glyph: the found text (outlined) flows into its
/// replacement (filled).
@internal
Widget jsonEditorReplaceToggleGlyph(Color color, double size) =>
    SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _ReplaceTogglePainter(color: color)),
    );

class _ReplacePainter extends CustomPainter {
  const _ReplacePainter({required this.color, required this.all});

  final Color color;
  final bool all;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    canvas.scale(unit);
    final letterStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Capital "R" in the upper-left.
    final rPath = Path()
      ..moveTo(3.5, 13.5)
      ..lineTo(3.5, 3.2)
      ..lineTo(7.4, 3.2)
      ..cubicTo(10.0, 3.2, 10.0, 8.4, 7.4, 8.4)
      ..lineTo(3.5, 8.4)
      ..moveTo(7.0, 8.4)
      ..lineTo(9.8, 13.5);
    canvas.drawPath(rPath, letterStroke);

    final accentStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (all) {
      // Eight-ray starburst in the lower-right.
      const cx = 16.5;
      const cy = 16.5;
      const radius = 4.6;
      for (var i = 0; i < 4; i++) {
        final angle = i * math.pi / 4;
        final dx = math.cos(angle) * radius;
        final dy = math.sin(angle) * radius;
        canvas.drawLine(
          Offset(cx - dx, cy - dy),
          Offset(cx + dx, cy + dy),
          accentStroke,
        );
      }
    } else {
      // Curved downward arrow in the lower-right.
      final arrow = Path()
        ..moveTo(11.8, 11.6)
        ..quadraticBezierTo(17.4, 11.6, 17.4, 17.4)
        ..lineTo(17.4, 20.0);
      canvas.drawPath(arrow, accentStroke);
      final head = Path()
        ..moveTo(14.2, 17.0)
        ..lineTo(17.4, 20.4)
        ..lineTo(20.6, 17.0);
      canvas.drawPath(head, accentStroke);
    }
  }

  @override
  bool shouldRepaint(_ReplacePainter old) =>
      old.color != color || old.all != all;
}

class _ReplaceTogglePainter extends CustomPainter {
  const _ReplaceTogglePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    canvas.scale(unit);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;

    RRect box(double l, double t, double r, double b) =>
        RRect.fromLTRBR(l, t, r, b, const Radius.circular(2.2));

    canvas.drawRRect(box(2.5, 3.5, 13, 10.5), stroke);
    canvas.drawRRect(box(11, 13.5, 21.5, 20.5), fill);
    final arrow = Path()
      ..moveTo(13, 7)
      ..quadraticBezierTo(17.2, 7, 16.5, 11.6);
    canvas.drawPath(arrow, stroke);
    final head = Path()
      ..moveTo(14.7, 10.2)
      ..lineTo(16.5, 12)
      ..lineTo(18.3, 10.2);
    canvas.drawPath(head, stroke);
  }

  @override
  bool shouldRepaint(_ReplaceTogglePainter old) => old.color != color;
}
