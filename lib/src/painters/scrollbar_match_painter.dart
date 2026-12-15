import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Draws search-match markers along the scrollbar track.
///
/// Positions are normalized against the full content height, so matches stay
/// spread across the track even when the tree fits on screen. Sparse matches
/// get single lines; dense clusters are painted as one filled band so the
/// interior of a fully matched track is never left blank. When
/// [activeMatchIndex] is provided, an extra emphasis bar highlights the active
/// match position.
class ScrollbarMatchPainter extends CustomPainter {
  /// Creates a match painter.
  ScrollbarMatchPainter({
    required this.matchIndices,
    required this.totalNodes,
    required this.markerColor,
    this.activeMatchIndex,
    this.activeMarkerColor,
  });

  /// Visible-row indices that match.
  final List<int> matchIndices;

  /// Total number of visible rows.
  final int totalNodes;

  /// Marker color for non-active matches.
  final Color markerColor;

  /// Visible-row index of the currently active match, if any.
  final int? activeMatchIndex;

  /// Emphasis color used for [activeMatchIndex].
  final Color? activeMarkerColor;

  static const double _minGap = 3.0;
  static const double _lineWidth = 2.0;

  /// Normalized vertical position for [index], in [0, 1].
  double fractionFor(int index) {
    if (totalNodes <= 0) return 0;
    return ((index + 0.5) / totalNodes).clamp(0.0, 1.0).toDouble();
  }

  double _yFor(int index, Size size) => fractionFor(index) * size.height;

  @override
  void paint(Canvas canvas, Size size) {
    if (totalNodes <= 0 || matchIndices.isEmpty) return;

    final paint = Paint()
      ..color = markerColor
      ..strokeWidth = _lineWidth
      ..strokeCap = StrokeCap.round;

    if (matchIndices.length * _minGap <= size.height) {
      for (final index in matchIndices) {
        final y = _yFor(index, size);
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    } else {
      var clusterStart = matchIndices.first;
      var clusterEnd = matchIndices.first;
      for (var i = 1; i < matchIndices.length; i++) {
        final index = matchIndices[i];
        if (_yFor(index, size) - _yFor(clusterEnd, size) < _minGap) {
          clusterEnd = index;
        } else {
          _drawCluster(canvas, size, paint, clusterStart, clusterEnd);
          clusterStart = index;
          clusterEnd = index;
        }
      }
      _drawCluster(canvas, size, paint, clusterStart, clusterEnd);
    }

    final active = activeMatchIndex;
    if (active != null && active >= 0 && active < totalNodes) {
      final y = _yFor(active, size);
      final activePaint = Paint()
        ..color = activeMarkerColor ?? markerColor
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), activePaint);
    }
  }

  void _drawCluster(Canvas canvas, Size size, Paint paint, int start, int end) {
    final startY = _yFor(start, size);
    final endY = _yFor(end, size);
    final top = math.min(startY, endY);
    final bottom = math.max(startY, endY);
    if (bottom - top <= _minGap) {
      canvas.drawLine(Offset(0, top), Offset(size.width, top), paint);
      return;
    }
    canvas.drawRect(Rect.fromLTRB(0, top, size.width, bottom), paint);
  }

  @override
  bool shouldRepaint(covariant ScrollbarMatchPainter old) =>
      !_same(matchIndices, old.matchIndices) ||
      totalNodes != old.totalNodes ||
      markerColor != old.markerColor ||
      activeMatchIndex != old.activeMatchIndex ||
      activeMarkerColor != old.activeMarkerColor;

  static bool _same(List<int> a, List<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
