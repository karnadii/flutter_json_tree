import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controller/json_tree_controller.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

/// Built-in edit action bar shown while a tree is editable.
///
/// Matches the tree's [JsonTreeStyle] automatically, adapts between a labeled
/// and an icon-only dirty indicator on narrow viewports, and exposes the
/// undo/redo history plus a transient live-region status area.
class JsonTreeEditBar extends StatelessWidget {
  /// Creates an edit bar bound to [controller].
  const JsonTreeEditBar({
    super.key,
    required this.controller,
    this.style,
    this.strings,
    this.statusMessage,
    this.padding,
    this.trailing = const [],
    this.narrowLayoutBreakpoint = 520,
    this.onUndo,
    this.onRedo,
  });

  /// Controller supplying edit history state.
  final JsonTreeController controller;

  /// Visual style override; resolves via [JsonTreeTheme.resolve] when omitted.
  final JsonTreeStyle? style;

  /// Localized action labels.
  final JsonTreeStrings? strings;

  /// Transient status text shown in the live region, or `null`.
  final String? statusMessage;

  /// Padding around the bar contents; defaults from `style.metrics`.
  final EdgeInsetsGeometry? padding;

  /// Extra widgets appended after the built-in actions.
  final List<Widget> trailing;

  /// Width below which the dirty indicator collapses to a dot.
  final double narrowLayoutBreakpoint;

  /// Undo callback; defaults to [JsonTreeController.undo].
  final VoidCallback? onUndo;

  /// Redo callback; defaults to [JsonTreeController.redo].
  final VoidCallback? onRedo;

  @override
  Widget build(BuildContext context) {
    final style = JsonTreeTheme.resolve(context, style: this.style);
    final chrome = JsonTreeChromeMetrics.from(style.metrics);
    final strings =
        this.strings ??
        Localizations.of<JsonTreeStrings>(context, JsonTreeStrings) ??
        JsonTreeStrings.defaults;

    return ListenableBuilder(
      listenable: controller.documentListenable,
      builder: (context, _) {
        final canUndo = controller.canUndo;
        final canRedo = controller.canRedo;
        final isDirty = controller.isDirty;
        final paletteBg = style.palette.background;
        final surface = paletteBg != null && paletteBg.a > 0
            ? paletteBg
            : Theme.of(context).colorScheme.surface;
        final foreground = style.palette.foreground ?? style.palette.bracket;
        final accent = style.palette.focusRing;
        final resolvedPadding = (padding ?? chrome.barPadding).resolve(
          Directionality.of(context),
        );
        final barHeight = (chrome.buttonExtent + resolvedPadding.vertical)
            .clamp(32.0, 36.0)
            .toDouble();
        final disabledColor = foreground.withValues(alpha: 0.35);

        return LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < narrowLayoutBreakpoint;
            final dirtyLabel = Text(
              strings.edit.unsavedChanges,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: chrome.secondaryFontSize,
                fontWeight: FontWeight.w500,
                color: foreground.withValues(alpha: 0.8),
              ),
            );
            final dirtyDot = DecoratedBox(
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              child: const SizedBox(
                key: ValueKey('jsonTreeEditBarDirtyDot'),
                width: 7,
                height: 7,
              ),
            );
            return Material(
              color: surface,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: foreground.withValues(alpha: 0.15),
                    ),
                  ),
                ),
                child: SizedBox(
                  height: barHeight,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: resolvedPadding.left,
                      end: resolvedPadding.right,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            style.icons.undo,
                            size: chrome.iconSize,
                            color: canUndo ? foreground : disabledColor,
                          ),
                          tooltip: strings.edit.undo,
                          padding: EdgeInsets.zero,
                          style: const ButtonStyle(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          constraints: BoxConstraints.tightFor(
                            width: chrome.buttonExtent,
                            height: math.min(chrome.buttonExtent, barHeight),
                          ),
                          onPressed: canUndo
                              ? (onUndo ?? controller.undo)
                              : null,
                        ),
                        const SizedBox(width: 2),
                        IconButton(
                          icon: Icon(
                            style.icons.redo,
                            size: chrome.iconSize,
                            color: canRedo ? foreground : disabledColor,
                          ),
                          tooltip: strings.edit.redo,
                          padding: EdgeInsets.zero,
                          style: const ButtonStyle(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          constraints: BoxConstraints.tightFor(
                            width: chrome.buttonExtent,
                            height: math.min(chrome.buttonExtent, barHeight),
                          ),
                          onPressed: canRedo
                              ? (onRedo ?? controller.redo)
                              : null,
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              if (isDirty) ...[
                                const SizedBox(width: 6),
                                if (isNarrow)
                                  Tooltip(
                                    message: strings.edit.unsavedChanges,
                                    child: dirtyDot,
                                  )
                                else ...[
                                  dirtyDot,
                                  const SizedBox(width: 6),
                                  Flexible(child: dirtyLabel),
                                ],
                              ],
                              if (statusMessage != null &&
                                  statusMessage!.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      statusMessage!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: chrome.secondaryFontSize,
                                        color: foreground.withValues(
                                          alpha: 0.75,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (trailing.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          ...trailing,
                        ],
                      ],
                    ),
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
