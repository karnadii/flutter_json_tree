import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_session.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';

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
      final foreground = style.palette.foreground ?? style.palette.bracket;
      final accent = style.palette.selectionBorder ?? style.palette.focusRing;
      final hasBulkEdit =
          widget.onDuplicateSelection != null ||
          widget.onCutSelection != null ||
          widget.onRemoveSelection != null;
      final isFloating =
          widget.placement == JsonEditorSelectionBarPlacement.floating;
      final isToolbar =
          widget.placement == JsonEditorSelectionBarPlacement.toolbar;
      final resolvedPadding = (widget.padding ?? chrome.barPadding).resolve(
        Directionality.of(context),
      );

      return LayoutBuilder(
        builder: (context, constraints) {
          final barSize = JsonEditorButtonSize.forBar(context, style: style);
          final barHeight = math.max(
            32.0,
            barSize.metrics.height + resolvedPadding.vertical,
          );
          // Larger buttons carry wider labels, so the labeled layout needs
          // proportionally more room before it collapses to icons.
          final sizeScale = math.max(1.0, barSize.metrics.height / 28);
          final effectiveBreakpoint =
              (hasBulkEdit
                  ? math.max(widget.narrowLayoutBreakpoint, 860.0)
                  : widget.narrowLayoutBreakpoint) *
              sizeScale;
          final isNarrow =
              isFloating || constraints.maxWidth < effectiveBreakpoint;
          final edit = strings.edit;

          Widget actionDivider() => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox(
              width: 1,
              height: (chrome.buttonExtent * 0.54).clamp(14.0, 18.0),
              child: ColoredBox(color: foreground.withValues(alpha: 0.16)),
            ),
          );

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

          final labelMode = isNarrow
              ? JsonEditorButtonLabelMode.never
              : JsonEditorButtonLabelMode.always;
          final actions = <Widget>[
            if (widget.onSelectAll != null) ...[
              JsonEditorButton(
                icon: style.icons.selectAll,
                label: strings.selectAll,
                tooltip: strings.selectAll,
                size: barSize,
                labelMode: labelMode,
                onPressed: widget.onSelectAll!,
                style: style,
              ),
              const SizedBox(width: 4),
            ],
            JsonEditorButton(
              icon: _copied ? style.icons.copied : style.icons.copySelected,
              label: _copied ? strings.copied : strings.copySelected,
              tooltip: strings.copySelected,
              size: barSize,
              labelMode: labelMode,
              reserveLabels: [strings.copySelected, strings.copied],
              onPressed: _handleCopy,
              style: style,
            ),
            if (widget.onDuplicateSelection != null) ...[
              const SizedBox(width: 4),
              JsonEditorButton(
                icon: style.icons.duplicate,
                label: edit.duplicate,
                tooltip: edit.duplicate,
                size: barSize,
                labelMode: labelMode,
                onPressed: widget.onDuplicateSelection!,
                style: style,
              ),
            ],
            if (widget.onCutSelection != null) ...[
              const SizedBox(width: 4),
              JsonEditorButton(
                icon: style.icons.cut,
                label: edit.cut,
                tooltip: edit.cut,
                size: barSize,
                labelMode: labelMode,
                onPressed: widget.onCutSelection!,
                style: style,
              ),
            ],
            if (widget.onRemoveSelection != null) ...[
              actionDivider(),
              JsonEditorButton(
                icon: style.icons.remove,
                label: edit.remove,
                tooltip: edit.remove,
                size: barSize,
                labelMode: labelMode,
                variant: JsonEditorButtonVariant.destructiveGhost,
                onPressed: widget.onRemoveSelection!,
                style: style,
              ),
            ],
            if (widget.onClearSelection != null) ...[
              actionDivider(),
              JsonEditorIconButton(
                icon: style.icons.clearSelection,
                tooltip: strings.clearSelection,
                size: barSize,
                onPressed: widget.onClearSelection,
                style: style,
              ),
            ],
            if (widget.trailing.isNotEmpty) ...[
              const SizedBox(width: 4),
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
                      vertical: (style.metrics.verticalPadding * 0.5 + 3).clamp(
                        3.0,
                        7.0,
                      ),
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

          final barContent = Padding(
            padding: resolvedPadding,
            // Actions scroll instead of overflowing when larger buttons
            // (touch sizes) cannot fit beside the count.
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: countIndicator),
                Flexible(
                  flex: 3,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: actions,
                    ),
                  ),
                ),
              ],
            ),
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
                  ? SizedBox(height: barHeight, child: barContent)
                  : barContent,
            ),
          );
        },
      );
    }

    return buildBody(context);
  }
}
