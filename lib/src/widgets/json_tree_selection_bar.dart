import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_session.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_selection_bar_row.dart';

/// Where `JsonTree` and `JsonTable` place the built-in selection bar.
enum JsonEditorSelectionBarPlacement {
  /// Replaces the top toolbar while rows are selected, falling back to
  /// [docked] when `showToolbar` is `false`.
  toolbar,

  /// Docked as a full-width strip above the status bar.
  docked,

  /// Elevated floating pill centered near the bottom of the viewport,
  /// avoiding vertical layout shifts when rows are selected.
  floating,
}

/// Built-in contextual action bar shown when one or more rows are selected.
///
/// Matches the tree's [JsonEditorStyle] automatically, adapts between labeled
/// buttons on wide layouts and icon buttons on narrow viewports, and collapses
/// to an empty box when nothing is selected.
class JsonTreeSelectionBar extends StatefulWidget {
  /// Creates a selection action bar bound to [session].
  const JsonTreeSelectionBar({
    super.key,
    required this.session,
    this.style,
    this.strings,
    required this.onCopySelection,
    this.onSelectAll,
    this.onClearSelection,
    this.onDuplicateSelection,
    this.onCutSelection,
    this.onRemoveSelection,
    this.placement = JsonEditorSelectionBarPlacement.toolbar,
    this.padding,
    this.trailing = const [],
    this.narrowLayoutBreakpoint = 380,
  });

  /// Session supplying live selection state.
  final JsonTreeSession session;

  /// Visual style override; resolves via [JsonEditorTheme.resolve] when omitted.
  final JsonEditorStyle? style;

  /// Localized action labels and count template.
  final JsonEditorStrings? strings;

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

  /// Where the selection bar renders: replacing the top toolbar, docked at
  /// the bottom, or as a floating pill.
  final JsonEditorSelectionBarPlacement placement;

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
    _copyTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session.selectionListenable,
      builder: (context, _) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final strings =
        widget.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;

    Widget buildBody(BuildContext context) {
      if (!widget.session.hasSelection) {
        return const SizedBox.shrink();
      }
      final count = widget.session.selectionCount;
      final paletteBg = style.palette.background;
      final surface = paletteBg != null && paletteBg.a > 0
          ? paletteBg
          : Theme.of(context).colorScheme.surface;
      final barColor = Color.alphaBlend(style.palette.selectionFill, surface);
      final accent = style.palette.selectionBorder ?? style.palette.focusRing;
      final hasBulkEdit =
          widget.onDuplicateSelection != null ||
          widget.onCutSelection != null ||
          widget.onRemoveSelection != null;
      final isFloating =
          widget.placement == JsonEditorSelectionBarPlacement.floating;
      final isToolbar =
          widget.placement == JsonEditorSelectionBarPlacement.toolbar;
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final barMetrics = JsonEditorButtonSize.forBar(
        context,
        style: style,
      ).metrics;
      final resolvedPadding = (widget.padding ?? chrome.barPadding).resolve(
        Directionality.of(context),
      );
      // Larger buttons carry wider labels, so the labeled layout needs
      // proportionally more room before it collapses to icons.
      final labelsFrom =
          (hasBulkEdit
              ? math.max(widget.narrowLayoutBreakpoint, 860.0)
              : widget.narrowLayoutBreakpoint) *
          math.max(1.0, barMetrics.height / 28);
      final edit = strings.edit;
      final row = JsonSelectionBarRow(
        count: count,
        style: style,
        strings: strings,
        labelsFrom: isFloating ? double.infinity : labelsFrom,
        shrinkWrap: isFloating,
        onClear: widget.onClearSelection,
        trailing: widget.trailing,
        actions: [
          if (widget.onSelectAll case final selectAll?)
            JsonSelectionBarAction(
              icon: style.icons.selectAll,
              label: strings.selectAll,
              onPressed: selectAll,
            ),
          JsonSelectionBarAction(
            icon: style.icons.copySelected,
            label: strings.copySelected,
            copied: _copied,
            keep: true,
            onPressed: _handleCopy,
          ),
          if (widget.onDuplicateSelection case final duplicate?)
            JsonSelectionBarAction(
              icon: style.icons.duplicate,
              label: edit.duplicate,
              onPressed: duplicate,
            ),
          if (widget.onCutSelection case final cut?)
            JsonSelectionBarAction(
              icon: style.icons.cut,
              label: edit.cut,
              onPressed: cut,
            ),
          if (widget.onRemoveSelection case final remove?)
            JsonSelectionBarAction(
              icon: style.icons.remove,
              label: edit.remove,
              destructive: true,
              keep: true,
              onPressed: remove,
            ),
        ],
      );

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
                  vertical: math.max(
                    0,
                    (style.metrics.verticalPadding * 0.5 + 3).clamp(3.0, 7.0) -
                        barMetrics.tapInset,
                  ),
                ),
            child: row,
          ),
        );
      }

      final barContent = Padding(
        padding: barMetrics.barPadding(resolvedPadding, left: rtl, right: !rtl),
        child: row,
      );
      return Material(
        color: barColor,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: isToolbar
                  ? BorderSide.none
                  : BorderSide(color: accent.withValues(alpha: 0.45)),
              bottom: isToolbar
                  ? BorderSide(color: accent.withValues(alpha: 0.45))
                  : BorderSide.none,
            ),
          ),
          child: isToolbar
              ? SizedBox(
                  height: barMetrics.barHeight(resolvedPadding),
                  child: barContent,
                )
              : barContent,
        ),
      );
    }

    return buildBody(context);
  }
}
