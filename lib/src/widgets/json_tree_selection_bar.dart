import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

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
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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

  /// Padding around the bar contents.
  final EdgeInsetsGeometry padding;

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
        final buttonExtent = style.metrics.actionExtent >= 32 ? 32.0 : 28.0;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 380;
            return Material(
              color: barColor,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: accent.withValues(alpha: 0.45)),
                  ),
                ),
                child: Padding(
                  padding: widget.padding,
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(1.5),
                              ),
                              child: const SizedBox(width: 3, height: 14),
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
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: foreground,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.onSelectAll != null)
                        _SelectionActionButton(
                          icon: style.icons.selectAll,
                          label: strings.selectAll,
                          compact: isNarrow,
                          color: foreground,
                          extent: buttonExtent,
                          onPressed: widget.onSelectAll!,
                        ),
                      const SizedBox(width: 2),
                      _SelectionActionButton(
                        icon: _copied
                            ? style.icons.copied
                            : style.icons.copySelected,
                        label: strings.copySelected,
                        compact: isNarrow,
                        color: foreground,
                        extent: buttonExtent,
                        onPressed: _handleCopy,
                      ),
                      if (widget.onClearSelection != null) ...[
                        const SizedBox(width: 2),
                        IconButton(
                          icon: Icon(
                            style.icons.clearSearch,
                            size: 16,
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
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final Color color;
  final double extent;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return IconButton(
        icon: Icon(icon, size: 16, color: color),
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size(0, extent),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
      ),
      icon: Icon(icon, size: 15),
      label: Text(label),
    );
  }
}
