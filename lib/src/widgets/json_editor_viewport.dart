import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

/// Shared scrolling surface for a fixed header and virtualized rows.
@internal
class JsonEditorViewport extends StatefulWidget {
  /// Creates a two-axis viewport with one horizontal position for all rows.
  const JsonEditorViewport({
    super.key,
    required this.width,
    required this.rowHeight,
    required this.count,
    required this.buildRow,
    required this.showScrollbar,
    required this.thumbVisibility,
    this.header,
    this.listKey,
    this.horizontalController,
    this.verticalController,
    this.window,
    this.listBoxKey,
    this.listGestures = const {},
  });

  /// Width of the complete content, including any gutter or action slots.
  final double width;

  /// Fixed extent used for virtualized rows.
  final double rowHeight;

  /// Total rows in the list.
  final int count;

  /// Builds a visible row.
  final IndexedWidgetBuilder buildRow;

  /// Optional header that scrolls horizontally with the body.
  final Widget? header;

  /// Optional identifier for the list.
  final Key? listKey;

  /// Whether to show scrollbars.
  final bool showScrollbar;

  /// Explicit thumb visibility for both scrollbars.
  final bool? thumbVisibility;

  /// Optional external horizontal scroll controller (for reveal jumps).
  ///
  /// When supplied, the viewport does not dispose it.
  final ScrollController? horizontalController;

  /// Optional external vertical scroll controller (for reveal jumps).
  ///
  /// When supplied, the viewport does not dispose it.
  final ScrollController? verticalController;

  /// Optional box that replaces rows `[start, end)`.
  ///
  /// The box is laid out at exactly `(end - start) * rowHeight` and isolated
  /// in its own repaint boundary, so scrolling only moves it. Code edit mode
  /// mounts its text field here, around the caret, instead of laying out the
  /// whole draft in one paragraph.
  final ({int start, int end, Widget child})? window;

  /// Optional identifier of the box that scrolls horizontally around the
  /// rows: its x coordinates are content coordinates, its y coordinates
  /// start at the top of the visible rows.
  final GlobalKey? listBoxKey;

  /// Gestures recognized over the rows, but not over the scrollbars.
  final Map<Type, GestureRecognizerFactory> listGestures;

  @override
  State<JsonEditorViewport> createState() => _JsonEditorViewportState();
}

class _JsonEditorViewportState extends State<JsonEditorViewport> {
  final _ownHorizontal = ScrollController(keepScrollOffset: false);
  final _ownVertical = ScrollController();

  ScrollController get _horizontal =>
      widget.horizontalController ?? _ownHorizontal;
  ScrollController get _vertical => widget.verticalController ?? _ownVertical;

  @override
  void dispose() {
    _ownHorizontal.dispose();
    _ownVertical.dispose();
    super.dispose();
  }

  Widget _rows(int start, int end) => SliverFixedExtentList(
    itemExtent: widget.rowHeight,
    delegate: SliverChildBuilderDelegate(
      (context, index) => widget.buildRow(context, start + index),
      childCount: end - start,
      addAutomaticKeepAlives: false,
    ),
  );

  Widget _buildList() {
    final window = widget.window;
    if (window == null) {
      return ListView.builder(
        key: widget.listKey,
        controller: _vertical,
        // Leave the last row clear of the horizontal scrollbar.
        padding: EdgeInsets.only(bottom: widget.rowHeight),
        itemExtent: widget.rowHeight,
        itemCount: widget.count,
        addAutomaticKeepAlives: false,
        itemBuilder: widget.buildRow,
      );
    }
    final start = window.start.clamp(0, widget.count);
    final end = window.end.clamp(start, widget.count);
    // Keep the three-sliver structure stable (even with empty ranges) so
    // the window box keeps its element, and with it the text field's focus,
    // when the window moves.
    return CustomScrollView(
      key: widget.listKey,
      controller: _vertical,
      slivers: [
        _rows(0, start),
        SliverToBoxAdapter(
          child: SizedBox(
            height: (end - start) * widget.rowHeight,
            child: RepaintBoundary(child: window.child),
          ),
        ),
        _rows(end, widget.count),
        SliverPadding(padding: EdgeInsets.only(bottom: widget.rowHeight)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = SingleChildScrollView(
      controller: _horizontal,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: widget.width,
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // With no room for a row below it, the header gives way.
              if (constraints.maxHeight >= widget.rowHeight * 2) ?widget.header,
              Expanded(
                child: RawGestureDetector(
                  key: widget.listBoxKey,
                  gestures: widget.listGestures,
                  child: _buildList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: !widget.showScrollbar
          ? content
          : Scrollbar(
              controller: _vertical,
              thumbVisibility: widget.thumbVisibility,
              notificationPredicate: (event) =>
                  event.metrics.axis == Axis.vertical,
              child: Scrollbar(
                controller: _horizontal,
                thumbVisibility: widget.thumbVisibility ?? true,
                child: content,
              ),
            ),
    );
  }
}
