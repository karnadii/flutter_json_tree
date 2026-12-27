import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_suggestions.dart';
import '../core/text_boundaries.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_menu.dart';

/// Shows [suggestions] beside [anchor], below it or above it.
///
/// The focus stays in the text field, which moves [selected] with the arrow
/// keys.
@internal
class JsonCodeSuggestionList extends StatefulWidget {
  /// Creates the list.
  const JsonCodeSuggestionList({
    super.key,
    required this.suggestions,
    required this.selected,
    required this.anchor,
    required this.bounds,
    required this.onSelected,
    required this.style,
    required this.strings,
  });

  /// What to offer.
  final List<JsonSuggestion> suggestions;

  /// The index of the marked suggestion.
  final int selected;

  /// Where the text to complete is.
  final Rect anchor;

  /// Where the list may be: the screen without the keyboard.
  final Rect bounds;

  /// Called with the suggestion that the user picks.
  final ValueChanged<JsonSuggestion> onSelected;

  /// The look of the pane.
  final JsonEditorStyle style;

  /// The words of the pane.
  final JsonEditorStrings strings;

  @override
  State<JsonCodeSuggestionList> createState() => _JsonCodeSuggestionListState();
}

class _JsonCodeSuggestionListState extends State<JsonCodeSuggestionList> {
  static const double _gap = 4;
  static const double _padding = 4;

  final ScrollController _scroll = ScrollController();
  double _rowHeight = 0;

  @override
  void didUpdateWidget(JsonCodeSuggestionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected == widget.selected &&
        identical(oldWidget.suggestions, widget.suggestions)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _showSelected());
  }

  void _showSelected() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final top = widget.selected * _rowHeight;
    final target = position.pixels.clamp(
      top + _rowHeight - position.viewportDimension,
      top,
    );
    if (target != position.pixels) {
      _scroll.jumpTo(target.clamp(0, position.maxScrollExtent));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final metrics = JsonEditorButtonSize.forBar(context, style: style).metrics;
    final touch = metrics.tapInset > 0;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    _rowHeight = math.max(
      touch ? metrics.tapExtent : 28,
      MediaQuery.textScalerOf(context).scale(style.metrics.fontSize) + 12,
    );

    final Rect(:left, :top, :bottom) = widget.anchor;
    final bounds = widget.bounds;
    final wanted =
        math.min(widget.suggestions.length, touch ? 4 : 8) * _rowHeight +
        2 * _padding;
    final below = bounds.bottom - bottom - _gap;
    final above = top - _gap - bounds.top;
    final isBelow = wanted <= below || below >= above;
    final height = math.min(wanted, isBelow ? below : above);
    if (height < _rowHeight) return const SizedBox.shrink();
    final width = math.min(touch ? 300.0 : 340.0, bounds.width);

    return Stack(
      children: [
        Positioned(
          left: math.max(bounds.left, math.min(left, bounds.right - width)),
          top: isBelow ? bottom + _gap : top - _gap - height,
          width: width,
          height: height,
          child: TextFieldTapRegion(
            child: Semantics(
              container: true,
              liveRegion: true,
              label: widget.strings.suggestionCount(widget.suggestions.length),
              child: Material(
                key: const ValueKey('jsonCodeSuggestions'),
                color: jsonEditorMenuSurface(context, style),
                surfaceTintColor: Colors.transparent,
                elevation: 3,
                shadowColor: Colors.black.withValues(alpha: 0.28),
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    style.metrics.borderRadius.clamp(0.0, 8.0),
                  ),
                  side: BorderSide(color: foreground.withValues(alpha: 0.14)),
                ),
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(_padding),
                  itemExtent: _rowHeight,
                  itemCount: widget.suggestions.length,
                  itemBuilder: (context, index) =>
                      _buildRow(index, chrome, foreground),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRow(int index, JsonEditorChromeMetrics chrome, Color color) {
    final style = widget.style;
    final suggestion = widget.suggestions[index];
    final kind = suggestion.kind;
    final note =
        suggestion.note ??
        (kind == null ? null : widget.strings.edit.typeName(kind));
    final isSelected = index == widget.selected;
    return Semantics(
      selected: isSelected,
      button: true,
      child: InkWell(
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(4),
        onTap: () => widget.onSelected(suggestion),
        child: Ink(
          decoration: BoxDecoration(
            color: isSelected ? style.palette.selectionFill : null,
            borderRadius: BorderRadius.circular(4),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  drawableText(suggestion.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.measurementTextStyle.copyWith(
                    color: color,
                    // Without a family of its own it would be in the font of
                    // the app.
                    fontFamily:
                        style.metrics.fontFamily ??
                        style.metrics.fontFamilyFallback.firstOrNull,
                  ),
                ),
              ),
              if (note != null) ...[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    drawableText(note),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: chrome.secondaryFontSize,
                      color: color.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
