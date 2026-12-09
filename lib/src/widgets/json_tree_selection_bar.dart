import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

/// Where `JsonTree` places the built-in [JsonTreeSelectionBar].
enum JsonTreeSelectionBarPlacement {
  /// Docked as a full-width strip above the tree viewport.
  docked,

  /// Elevated floating pill centered near the bottom of the tree viewport,
  /// avoiding vertical layout shifts when rows are selected.
  floating,
}

/// Built-in contextual action bar shown when one or more rows are selected.
///
/// Matches the tree's [JsonTreeStyle] automatically, adapts between labeled
/// buttons on wide layouts and icon buttons on narrow viewports, and collapses
/// to an empty box when nothing is selected.
class JsonTreeSelectionBar extends StatefulWidget {
  /// Creates a selection action bar bound to [controller].
  const JsonTreeSelectionBar({
    super.key,
    required this.controller,
    this.style,
    this.strings,
    required this.onCopySelection,
    this.onSelectAll,
    this.onClearSelection,
    this.onDuplicateSelection,
    this.onCutSelection,
    this.onRemoveSelection,
    this.placement = JsonTreeSelectionBarPlacement.docked,
    this.padding,
    this.trailing = const [],
    this.narrowLayoutBreakpoint = 380,
  });

  /// Controller supplying live selection state.
  final JsonTreeController controller;

  /// Visual style override; resolves via [JsonTreeTheme.resolve] when omitted.
  final JsonTreeStyle? style;

  /// Localized action labels and count template.
  final JsonTreeStrings? strings;

  /// Copies the current selection to the clipboard.
  final VoidCallback onCopySelection;

  /// Optional action to select all visible data rows.
  final VoidCallback? onSelectAll;

  /// Optional action to clear the active selection.
  final VoidCallback? onClearSelection;

  /// Optional bulk action to duplicate the selected nodes.
  final VoidCallback? onDuplicateSelection;

  /// Optional bulk action to cut the selected nodes to the clipboard.
  final VoidCallback? onCutSelection;

  /// Optional bulk action to remove the selected nodes.
  final VoidCallback? onRemoveSelection;

  /// Whether the bar renders as a full-width docked strip or a floating pill.
  final JsonTreeSelectionBarPlacement placement;

  /// Padding around the bar contents; defaults from `style.metrics`.
  final EdgeInsetsGeometry? padding;

  /// Extra widgets appended after the built-in actions.
  ///
  /// They appear in both the wide labeled layout and the narrow icon layout,
  /// follow the ambient [Directionality], and should stay compact so the bar
  /// does not overflow.
  final List<Widget> trailing;

  /// Width below which the bar switches to compact icon buttons.
  final double narrowLayoutBreakpoint;

  @override
  State<JsonTreeSelectionBar> createState() => _JsonTreeSelectionBarState();
}

class _JsonTreeSelectionBarState extends State<JsonTreeSelectionBar> {
  bool _copied = false;
  Timer? _copyTimer;

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  void _handleCopy() {
    widget.onCopySelection();
    _copyTimer?.cancel();
    if (!mounted) return;
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonTreeTheme.resolve(context, style: widget.style);
    final chrome = JsonTreeChromeMetrics.from(style.metrics);
    final strings =
        widget.strings ??
        Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
        JsonTreeStrings.defaults;

    return ListenableBuilder(
      listenable: widget.controller.selectionListenable,
      builder: (context, _) {
        if (!widget.controller.hasSelection) {
          return const SizedBox.shrink();
        }
        final count = widget.controller.selectionCount;
        final paletteBg = style.palette.background;
        final surface = paletteBg != null && paletteBg.a > 0
            ? paletteBg
            : Theme.of(context).colorScheme.surface;
        final barColor = Color.alphaBlend(style.palette.selectionFill, surface);
        final foreground = style.palette.foreground ?? style.palette.bracket;
        final accent = style.palette.selectionBorder ?? style.palette.focusRing;
        final errorColor =
            style.palette.error ?? Theme.of(context).colorScheme.error;
        final buttonExtent = chrome.buttonExtent;
        final iconSize = chrome.iconSize;
        final labelPadding = EdgeInsets.symmetric(
          horizontal: (style.metrics.horizontalPadding + 4).clamp(5.0, 10.0),
          vertical: (style.metrics.verticalPadding * 0.5 + 1.5).clamp(1.5, 6.0),
        );
        final hasBulkEdit =
            widget.onDuplicateSelection != null ||
            widget.onCutSelection != null ||
            widget.onRemoveSelection != null;
        final isFloating =
            widget.placement == JsonTreeSelectionBarPlacement.floating;

        return LayoutBuilder(
          builder: (context, constraints) {
            final effectiveBreakpoint = hasBulkEdit
                ? math.max(widget.narrowLayoutBreakpoint, 860.0)
                : widget.narrowLayoutBreakpoint;
            final isNarrow =
                isFloating || constraints.maxWidth < effectiveBreakpoint;
            final edit = strings.edit;

            final countIndicator = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                  child: SizedBox(
                    width: 3,
                    height: (chrome.fontSize + 1.5).clamp(12.0, 16.0),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      strings.selectedCount(count),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: chrome.fontSize,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: foreground,
                      ),
                    ),
                  ),
                ),
              ],
            );

            final actions = <Widget>[
              if (widget.onSelectAll != null)
                _SelectionActionButton(
                  icon: style.icons.selectAll,
                  label: strings.selectAll,
                  compact: isNarrow,
                  color: foreground,
                  extent: buttonExtent,
                  iconSize: iconSize,
                  fontSize: chrome.fontSize,
                  padding: labelPadding,
                  onPressed: widget.onSelectAll!,
                ),
              const SizedBox(width: 2),
              _SelectionActionButton(
                icon: _copied ? style.icons.copied : style.icons.copySelected,
                label: strings.copySelected,
                compact: isNarrow,
                color: foreground,
                extent: buttonExtent,
                iconSize: iconSize,
                fontSize: chrome.fontSize,
                padding: labelPadding,
                onPressed: _handleCopy,
              ),
              if (widget.onDuplicateSelection != null) ...[
                const SizedBox(width: 2),
                _SelectionActionButton(
                  icon: style.icons.duplicate,
                  label: edit.duplicate,
                  compact: isNarrow,
                  color: foreground,
                  extent: buttonExtent,
                  iconSize: iconSize,
                  fontSize: chrome.fontSize,
                  padding: labelPadding,
                  onPressed: widget.onDuplicateSelection!,
                ),
              ],
              if (widget.onCutSelection != null) ...[
                const SizedBox(width: 2),
                _SelectionActionButton(
                  icon: style.icons.cut,
                  label: edit.cut,
                  compact: isNarrow,
                  color: foreground,
                  extent: buttonExtent,
                  iconSize: iconSize,
                  fontSize: chrome.fontSize,
                  padding: labelPadding,
                  onPressed: widget.onCutSelection!,
                ),
              ],
              if (widget.onRemoveSelection != null) ...[
                const SizedBox(width: 2),
                _SelectionActionButton(
                  icon: style.icons.remove,
                  label: edit.remove,
                  compact: isNarrow,
                  color: errorColor,
                  extent: buttonExtent,
                  iconSize: iconSize,
                  fontSize: chrome.fontSize,
                  padding: labelPadding,
                  onPressed: widget.onRemoveSelection!,
                ),
              ],
              if (widget.onClearSelection != null) ...[
                const SizedBox(width: 2),
                IconButton(
                  icon: Icon(
                    style.icons.clearSelection,
                    size: iconSize,
                    color: foreground.withValues(alpha: 0.85),
                  ),
                  tooltip: strings.clearSelection,
                  padding: EdgeInsets.zero,
                  style: const ButtonStyle(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  constraints: BoxConstraints.tightFor(
                    width: buttonExtent,
                    height: buttonExtent,
                  ),
                  onPressed: widget.onClearSelection,
                ),
              ],
              if (widget.trailing.isNotEmpty) ...[
                const SizedBox(width: 2),
                ...widget.trailing,
              ],
            ];

            if (isFloating) {
              return Material(
                color: barColor,
                elevation: 6,
                shadowColor: Colors.black.withValues(alpha: 0.32),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: accent.withValues(alpha: 0.55)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding:
                      widget.padding ??
                      EdgeInsets.symmetric(
                        horizontal: (style.metrics.horizontalPadding + 8).clamp(
                          8.0,
                          14.0,
                        ),
                        vertical: (style.metrics.verticalPadding * 0.5 + 3)
                            .clamp(3.0, 7.0),
                      ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        countIndicator,
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: SizedBox(
                            width: 1,
                            height: (chrome.fontSize + 4).clamp(14.0, 18.0),
                            child: ColoredBox(
                              color: foreground.withValues(alpha: 0.18),
                            ),
                          ),
                        ),
                        ...actions,
                      ],
                    ),
                  ),
                ),
              );
            }

            return Material(
              color: barColor,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: accent.withValues(alpha: 0.45)),
                  ),
                ),
                child: Padding(
                  padding: widget.padding ?? chrome.barPadding,
                  child: Row(
                    children: [
                      Expanded(child: countIndicator),
                      ...actions,
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SelectionActionButton extends StatelessWidget {
  const _SelectionActionButton({
    required this.icon,
    required this.label,
    required this.compact,
    required this.color,
    required this.extent,
    required this.iconSize,
    required this.fontSize,
    required this.padding,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final Color color;
  final double extent;
  final double iconSize;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return IconButton(
        icon: Icon(icon, size: iconSize, color: color),
        tooltip: label,
        padding: EdgeInsets.zero,
        style: const ButtonStyle(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        constraints: BoxConstraints.tightFor(width: extent, height: extent),
        onPressed: onPressed,
      );
    }
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: padding,
        minimumSize: Size(0, extent),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w500),
      ),
      icon: Icon(icon, size: iconSize),
      label: Text(label),
    );
  }
}
