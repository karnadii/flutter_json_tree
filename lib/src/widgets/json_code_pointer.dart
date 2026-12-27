part of 'json_code.dart';

/// Claims primary mouse presses over the code text, reporting every press,
/// move, and release.
///
/// It wins the gesture at once, so the mounted text field, which holds only
/// a part of a large document, never sees the press.
class _CodeMouseRecognizer extends OneSequenceGestureRecognizer {
  _CodeMouseRecognizer() : super(supportedDevices: {PointerDeviceKind.mouse});

  /// Whether a press at a global position belongs to this recognizer.
  late bool Function(Offset position) accepts;

  /// Reports a press and its consecutive click count, starting at one.
  late void Function(Offset position, int clicks) onDown;

  /// Reports a move with the button held.
  late ValueChanged<Offset> onMove;

  /// Reports the end of the press.
  late VoidCallback onEnd;

  int _clicks = 0;
  Offset _lastPosition = Offset.zero;
  Duration _lastTime = Duration.zero;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      event.buttons == kPrimaryMouseButton &&
      super.isPointerAllowed(event) &&
      accepts(event.position);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
    final repeated =
        _clicks > 0 &&
        event.timeStamp - _lastTime < kDoubleTapTimeout &&
        (event.position - _lastPosition).distance < kPrecisePointerHitSlop * 4;
    _clicks = repeated ? _clicks + 1 : 1;
    _lastTime = event.timeStamp;
    _lastPosition = event.position;
    onDown(event.position, _clicks);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) onMove(event.position);
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      onEnd();
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'code mouse selection';
}

/// Mouse selection over a document larger than the mounted window.
///
/// Rows outside the window are plain text, so a drag that starts on them or
/// leaves the window is mapped onto draft offsets here. Smaller documents
/// use the text field's own selection.
mixin _CodeMouseSelection on State<JsonCode> {
  _CodeBuffer get _text;
  ScrollController get _editorScroll;
  double get _codeLineHeight;

  /// Lays out [line] near the horizontal viewport; `from` is the first
  /// column of the slice and `x` where it starts, relative to the pane text.
  ({TextPainter painter, int from, double x}) _layoutLine(int line);

  /// Left edge of the code text in the scrolled content.
  double get _textLeft;

  /// Focuses the field with the window around [offset], moving the window
  /// only when it does not hold [offset] yet.
  void _mountWindowAt(int offset);

  /// Moves the draft selection without moving the window.
  void _selectInPlace(TextSelection selection);

  /// Moves the window back under the finished selection.
  void _finishMouseSelection();

  /// Identifies the scrolled list, for mapping pointer positions.
  final _listBoxKey = GlobalKey();

  bool _mouseSelecting = false;
  int _mouseClicks = 1;

  /// Range picked by the press itself: a caret, a word, or a whole line.
  TextRange _mouseAnchor = TextRange.empty;
  Offset _mousePosition = Offset.zero;
  Timer? _mouseScrollTimer;

  void _configureMouse(_CodeMouseRecognizer recognizer) => recognizer
    ..accepts = _acceptsMouse
    ..onDown = _onMouseDown
    ..onMove = _onMouseMove
    ..onEnd = _onMouseEnd;

  @override
  void dispose() {
    _mouseScrollTimer?.cancel();
    super.dispose();
  }

  RenderBox get _listBox =>
      _listBoxKey.currentContext!.findRenderObject()! as RenderBox;

  bool _acceptsMouse(Offset position) =>
      _listBox.globalToLocal(position).dx >= _textLeft;

  /// The line, word, and offset nearest to a global [position].
  ({int line, TextRange word, int offset}) _hitTest(Offset position) {
    final lines = _text.lines;
    final local = _listBox.globalToLocal(position);
    final row = ((local.dy + _editorScroll.offset) / _codeLineHeight)
        .floor()
        .clamp(0, lines.visibleCount - 1);
    final line = lines.visibleLineAt(row);
    final start = lines.starts[line];
    final end = lines.isCollapsed(line)
        ? lines.folds[line]!.start
        : lines.endOf(line);
    final (:painter, :from, :x) = _layoutLine(line);
    final hit = painter.getPositionForOffset(
      Offset(local.dx - _textLeft - x, _codeLineHeight / 2),
    );
    final word = painter.getWordBoundary(hit);
    painter.dispose();
    int source(int column) => math.min(start + from + column, end);
    return (
      line: line,
      word: TextRange(start: source(word.start), end: source(word.end)),
      offset: source(hit.offset),
    );
  }

  /// The caret, word, or line at [position], by click count.
  TextRange _rangeAt(Offset position) {
    final hit = _hitTest(position);
    if (_mouseClicks == 1) return TextRange.collapsed(hit.offset);
    if (_mouseClicks == 2) return hit.word;
    final lines = _text.lines;
    final last = lines.isCollapsed(hit.line)
        ? lines.folds[hit.line]!.lastLine
        : hit.line;
    return TextRange(
      start: lines.starts[hit.line],
      end: math.min(lines.endOf(last) + 1, lines.source.length),
    );
  }

  void _onMouseDown(Offset position, int clicks) {
    _mouseSelecting = true;
    _mouseClicks = math.min(clicks, 3);
    _mousePosition = position;
    final range = _rangeAt(position);
    final previous = _text.selection;
    _mountWindowAt(range.end);
    if (HardwareKeyboard.instance.isShiftPressed && previous.isValid) {
      _mouseAnchor = TextRange.collapsed(previous.baseOffset);
      _extendMouseSelection();
      return;
    }
    _mouseAnchor = range;
    _selectInPlace(
      TextSelection(baseOffset: range.start, extentOffset: range.end),
    );
  }

  void _onMouseMove(Offset position) {
    _mousePosition = position;
    _extendMouseSelection();
    final y = _listBox.globalToLocal(position).dy;
    final outside = y < 0 || y > _listBox.size.height;
    if (!outside) {
      _mouseScrollTimer?.cancel();
      _mouseScrollTimer = null;
    } else {
      _mouseScrollTimer ??= Timer.periodic(
        const Duration(milliseconds: 16),
        (_) => _scrollTowardMouse(),
      );
    }
  }

  void _onMouseEnd() {
    _mouseScrollTimer?.cancel();
    _mouseScrollTimer = null;
    _mouseSelecting = false;
    if (mounted) _finishMouseSelection();
  }

  /// Selects from the press to the pointer, by the press's granularity.
  void _extendMouseSelection() {
    final range = _rangeAt(_mousePosition);
    final forward = range.end >= _mouseAnchor.end;
    _selectInPlace(
      TextSelection(
        baseOffset: forward ? _mouseAnchor.start : _mouseAnchor.end,
        extentOffset: forward ? range.end : range.start,
      ),
    );
  }

  /// Scrolls while the pointer is held above or below the pane, faster the
  /// farther away it is.
  void _scrollTowardMouse() {
    if (!mounted || !_editorScroll.hasClients) return;
    final y = _listBox.globalToLocal(_mousePosition).dy;
    final distance = y < 0 ? y : y - _listBox.size.height;
    final step = (distance.abs() * 0.4).clamp(2.0, 80.0) * distance.sign;
    final position = _editorScroll.position;
    final target = (position.pixels + step).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return;
    _editorScroll.jumpTo(target);
    _extendMouseSelection();
  }
}
