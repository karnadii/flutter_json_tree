import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_node.dart';

/// Drags rows of one height to another place in their list.
///
/// Owned by the pane and not by a row, so a drag goes on while the row it
/// started from scrolls out of view. Notifies when [isActive], [gap], or
/// [target] change. [T] is a place to drop at.
@internal
class JsonRowDrag<T extends Object> extends ChangeNotifier {
  /// Creates a drag for the list that [scrollController] scrolls.
  JsonRowDrag({
    required this.scrollController,
    required this.rowHeight,
    required this.rowCount,
    required this.targetAt,
    required this.onDrop,
  });

  /// Vertical position of the list now.
  final ScrollController Function() scrollController;

  /// Height of a row now.
  final double Function() rowHeight;

  /// Number of rows now.
  final int Function() rowCount;

  /// The place above row `gap`, or `null` when nothing can be dropped there.
  final T? Function(int gap) targetAt;

  /// Called with the place where the rows were released.
  final ValueChanged<T> onDrop;

  /// The position of the list, or `null` while it is not on screen.
  ScrollPosition? get _position {
    final controller = scrollController();
    return controller.positions.length == 1 ? controller.position : null;
  }

  MultiDragGestureRecognizer? _recognizer;
  Timer? _autoScroll;
  var _pointerY = 0.0;
  var _startY = 0.0;
  var _startScroll = 0.0;
  var _startRow = 0.0;

  /// Whether rows are being dragged.
  bool get isActive => _isActive;
  bool _isActive = false;

  /// The row that the dragged ones would come before.
  int? get gap => _target == null ? null : _gap;
  int _gap = 0;

  /// Where a release drops the rows.
  T? get target => _target;
  T? _target;

  /// Follows the pointer of [event], which went down [yInRow] below the top
  /// of row [index].
  ///
  /// The drag starts when the pointer moves, or with [afterLongPress] once it
  /// was held, which leaves taps and scrolling alone.
  void start(
    PointerDownEvent event, {
    required int index,
    required double yInRow,
    bool afterLongPress = false,
  }) {
    if (_isActive || _position == null) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryButton) {
      return;
    }
    _recognizer?.dispose();
    final recognizer = _recognizer = afterLongPress
        ? DelayedMultiDragGestureRecognizer()
        : ImmediateMultiDragGestureRecognizer();
    recognizer.onStart = (_) {
      _startY = event.position.dy;
      _startScroll = _position?.pixels ?? 0;
      _startRow = index + yInRow / rowHeight();
      _isActive = true;
      HardwareKeyboard.instance.addHandler(_onKey);
      if (event.kind == PointerDeviceKind.touch) {
        unawaited(HapticFeedback.selectionClick());
      }
      _follow(event.position.dy);
      notifyListeners();
      return _RowDragUpdates(this);
    };
    recognizer.addPointer(event);
  }

  /// Ends the drag without moving anything.
  void cancel() {
    if (!_isActive) return;
    _end();
    notifyListeners();
  }

  void _drop() {
    final target = _target;
    cancel();
    if (target != null) onDrop(target);
  }

  @override
  void dispose() {
    _end();
    _recognizer?.dispose();
    super.dispose();
  }

  void _end() {
    _autoScroll?.cancel();
    _autoScroll = null;
    if (!_isActive) return;
    _isActive = false;
    _target = null;
    HardwareKeyboard.instance.removeHandler(_onKey);
  }

  bool _onKey(KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape) return false;
    cancel();
    return true;
  }

  void _follow(double pointerY) {
    if (!_isActive) return;
    _pointerY = pointerY;
    _update();
    _autoScroll ??= Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _scrollAtEdge(),
    );
  }

  void _update() {
    final position = _position;
    if (position == null) return cancel();
    final row =
        _startRow +
        (_pointerY - _startY + position.pixels - _startScroll) / rowHeight();
    final gap = row.round().clamp(0, rowCount());
    final target = targetAt(gap);
    if (gap == _gap && target == _target) return;
    _gap = gap;
    _target = target;
    notifyListeners();
  }

  /// Scrolls while the pointer is near or beyond the top or bottom, faster
  /// the farther it is.
  void _scrollAtEdge() {
    final position = _position;
    if (position == null) return cancel();
    final box = position.context.storageContext.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    const edge = 28.0;
    final top = box.localToGlobal(Offset.zero).dy;
    final past = _pointerY < top + edge
        ? _pointerY - top - edge
        : math.max(0.0, _pointerY - top - box.size.height + edge);
    if (past == 0) return;
    final next = (position.pixels + (past / 4).clamp(-16.0, 16.0)).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (next == position.pixels) return;
    position.jumpTo(next);
    _update();
  }
}

class _RowDragUpdates extends Drag {
  _RowDragUpdates(this.drag);

  final JsonRowDrag<Object> drag;

  @override
  void update(DragUpdateDetails details) =>
      drag._follow(details.globalPosition.dy);

  @override
  void end(DragEndDetails details) {
    if (drag._isActive) drag._drop();
  }

  @override
  void cancel() => drag.cancel();
}

/// Shows which rows are dragged and where they would go, over the list.
@internal
class JsonRowDropOverlay extends StatelessWidget {
  /// Creates the overlay of [drag].
  const JsonRowDropOverlay({
    super.key,
    required this.drag,
    required this.draggedRows,
    required this.indent,
    required this.color,
    required this.background,
    this.top = 0,
  });

  /// The drag to show.
  final JsonRowDrag<Object> drag;

  /// First row and the row after the last one of each dragged part.
  final List<(int, int)> Function() draggedRows;

  /// Where the line starts, to tell the level it stands for.
  final double Function() indent;

  /// Color of the line.
  final Color color;

  /// Color of the list, which fades the dragged rows.
  final Color background;

  /// Where the first row is when nothing is scrolled.
  final double top;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRect(
      child: CustomPaint(
        size: Size.infinite,
        painter: _DropPainter(
          this,
          Directionality.of(context),
          repaint: Listenable.merge([drag, drag.scrollController()]),
        ),
      ),
    ),
  );
}

class _DropPainter extends CustomPainter {
  _DropPainter(this.overlay, this.textDirection, {super.repaint});

  final JsonRowDropOverlay overlay;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final drag = overlay.drag;
    final position = drag._position;
    if (!drag.isActive || position == null) return;
    final height = drag.rowHeight();
    double yOf(int row) => overlay.top + row * height - position.pixels;
    canvas.clipRect(Rect.fromLTRB(0, overlay.top - 2, size.width, size.height));
    final fade = Paint()..color = overlay.background.withValues(alpha: 0.6);
    for (final (from, to) in overlay.draggedRows()) {
      canvas.drawRect(Rect.fromLTRB(0, yOf(from), size.width, yOf(to)), fade);
    }
    final gap = drag.gap;
    if (gap == null) return;
    final rtl = textDirection == TextDirection.rtl;
    final indent = math.min(overlay.indent(), size.width / 2);
    final y = math.max(overlay.top + 1, yOf(gap));
    final start = Offset(rtl ? size.width - indent : indent, y);
    final line = Paint()
      ..color = overlay.color
      ..strokeWidth = 2;
    canvas
      ..drawLine(start, Offset(rtl ? 0 : size.width, y), line)
      ..drawCircle(start, 3.5, line);
  }

  @override
  bool shouldRepaint(_DropPainter old) => true;
}

/// The steps that put [ids] before child [gap] of a collection with
/// [children], keeping their order.
///
/// Each index counts the children without the moved node, as `JsonMoveEdit`
/// does.
@internal
List<({JsonNodeId id, int index})> planRowMoves(
  List<JsonNodeId> ids,
  List<JsonNodeId> children,
  int gap,
) {
  final order = [...children];
  var at = gap;
  final moves = <({JsonNodeId id, int index})>[];
  for (final id in ids) {
    final from = order.indexOf(id);
    if (from >= 0) {
      order.removeAt(from);
      if (from < at) at--;
    }
    order.insert(at, id);
    if (from != at) moves.add((id: id, index: at));
    at++;
  }
  return moves;
}

/// The handle that a pointer drags a row by.
@internal
class JsonRowDragHandle extends StatelessWidget {
  /// Creates a handle that shows [child].
  const JsonRowDragHandle({
    super.key,
    required this.onPointerDown,
    required this.child,
    this.tooltip,
  });

  /// Called with the pointer to follow.
  final PointerDownEventListener onPointerDown;

  /// Tooltip, or `null` for none.
  final String? tooltip;

  /// What the handle looks like.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final handle = MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: onPointerDown,
        child: child,
      ),
    );
    return tooltip == null
        ? handle
        : Tooltip(
            message: tooltip,
            excludeFromSemantics: true,
            // A long press on the handle starts a drag, not the tooltip.
            triggerMode: TooltipTriggerMode.manual,
            child: handle,
          );
  }
}
