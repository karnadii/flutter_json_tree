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

  @override
  Widget build(BuildContext context) {
    final content = SingleChildScrollView(
      controller: _horizontal,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: widget.width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?widget.header,
            Expanded(
              child: ListView.builder(
                key: widget.listKey,
                controller: _vertical,
                // Leave the last row clear of the horizontal scrollbar.
                padding: EdgeInsets.only(bottom: widget.rowHeight),
                itemExtent: widget.rowHeight,
                itemCount: widget.count,
                itemBuilder: widget.buildRow,
              ),
            ),
          ],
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
