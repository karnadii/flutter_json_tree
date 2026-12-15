import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

/// Builds a custom-painted icon for the editor button widgets.
///
/// Used where Material has no fitting glyph; receives the resolved
/// foreground color and icon size so the glyph follows state and size like
/// an ordinary icon.
@internal
typedef JsonEditorGlyphBuilder = Widget Function(Color color, double size);

/// The "replace one match" glyph: the found text (outlined) flows into its
/// replacement (filled).
@internal
Widget jsonEditorReplaceGlyph(Color color, double size) => SizedBox.square(
  dimension: size,
  child: CustomPaint(painter: _ReplacePainter(color: color, all: false)),
);

/// The "replace all matches" glyph: like [jsonEditorReplaceGlyph] with the
/// replacement stacked to show many.
@internal
Widget jsonEditorReplaceAllGlyph(Color color, double size) => SizedBox.square(
  dimension: size,
  child: CustomPaint(painter: _ReplacePainter(color: color, all: true)),
);

class _ReplacePainter extends CustomPainter {
  const _ReplacePainter({required this.color, required this.all});

  final Color color;
  final bool all;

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
    if (all) {
      canvas.drawRRect(
        box(8, 17, 18.5, 22),
        Paint()..color = color.withValues(alpha: color.a * 0.4),
      );
    }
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
  bool shouldRepaint(_ReplacePainter old) =>
      old.color != color || old.all != all;
}
