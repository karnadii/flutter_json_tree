import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/text_boundaries.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_button.dart';

/// One tappable action rendered by a [JsonTreeActionSheet].
@internal
class JsonTreeActionSheetAction {
  /// Creates a sheet action.
  const JsonTreeActionSheetAction({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.enabled = true,
  });

  /// Localized action label.
  final String label;

  /// Leading icon.
  final IconData icon;

  /// Called after the sheet closes.
  final VoidCallback onSelected;

  /// Whether the action can be tapped.
  final bool enabled;
}

/// Touch-friendly modal bottom sheet listing a row's actions.
///
/// Shown instead of the desktop popover menu on narrow viewports and for
/// touch long-presses. Actions close the sheet before running so a following
/// dialog or bottom sheet opens on a clean navigator stack.
@internal
class JsonTreeActionSheet extends StatelessWidget {
  /// Creates an action sheet.
  const JsonTreeActionSheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.style,
    required this.strings,
    required this.actions,
    required this.clipboardActions,
    required this.viewerActions,
    required this.isOpenerMounted,
    this.removeAction,
  });

  /// Header title: the node key when it has one, otherwise its path.
  final String title;

  /// Header subtitle with the formatted path, or `null` when [title] is the
  /// path already.
  final String? subtitle;

  /// Resolved tree style.
  final JsonEditorStyle style;

  /// Localized strings.
  final JsonEditorStrings strings;

  /// Main edit actions (edit, insert, duplicate).
  final List<JsonTreeActionSheetAction> actions;

  /// Compact clipboard actions (cut, copy, paste).
  final List<JsonTreeActionSheetAction> clipboardActions;

  /// Viewer actions shown after a divider.
  final List<JsonTreeActionSheetAction> viewerActions;

  /// Destructive remove action, or `null` when removal is unavailable.
  final JsonTreeActionSheetAction? removeAction;

  /// Whether what opened the sheet is still there. Without it, an action only
  /// closes the sheet.
  final bool Function() isOpenerMounted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metrics = style.metrics;
    final chrome = JsonEditorChromeMetrics.from(metrics);
    final palette = style.palette;
    final baseSurface = palette.background ?? scheme.surface;
    final isDark =
        ThemeData.estimateBrightnessForColor(baseSurface) == Brightness.dark;
    final background = isDark
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.05), baseSurface)
        : baseSurface;
    final foreground = palette.foreground ?? palette.bracket;
    final muted = foreground.withValues(alpha: 0.7);
    final error = palette.error ?? scheme.error;
    final titleStyle = TextStyle(
      fontSize: chrome.fontSize + 1.5,
      fontWeight: FontWeight.w600,
      color: foreground,
    );
    final subtitleStyle = TextStyle(
      fontFamily: metrics.fontFamily,
      fontFamilyFallback: metrics.fontFamilyFallback,
      fontSize: chrome.secondaryFontSize,
      color: muted,
    );
    final remove = removeAction;

    return Material(
      key: const ValueKey('jsonTreeActionSheet'),
      color: background,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          drawableText(title),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle,
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            drawableText(subtitle!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: subtitleStyle,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  JsonEditorIconButton(
                    icon: style.icons.closeSearch,
                    tooltip: strings.close,
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: style,
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: foreground.withValues(alpha: 0.12)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 2),
                children: [
                  for (final action in actions) _tile(context, action, chrome),
                  if (clipboardActions.isNotEmpty)
                    _clipboardRow(context, chrome),
                  if (viewerActions.isNotEmpty) ...[
                    Divider(
                      height: 9,
                      indent: 16,
                      endIndent: 16,
                      color: foreground.withValues(alpha: 0.12),
                    ),
                    for (final action in viewerActions)
                      _tile(context, action, chrome),
                  ],
                  if (remove != null) ...[
                    Divider(
                      height: 9,
                      indent: 16,
                      endIndent: 16,
                      color: foreground.withValues(alpha: 0.12),
                    ),
                    _tile(context, remove, chrome, color: error),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    JsonTreeActionSheetAction action,
    JsonEditorChromeMetrics chrome, {
    Color? color,
  }) {
    final foreground =
        color ?? style.palette.foreground ?? style.palette.bracket;
    final effective = action.enabled
        ? foreground
        : foreground.withValues(alpha: 0.35);
    return ListTile(
      key: ValueKey('jsonTreeActionSheetAction-${action.label}'),
      enabled: action.enabled,
      leading: Icon(action.icon, size: 19, color: effective),
      title: Text(
        action.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: chrome.fontSize + 0.5, color: effective),
      ),
      minLeadingWidth: 24,
      visualDensity: VisualDensity.compact,
      onTap: action.enabled ? () => _run(context, action) : null,
    );
  }

  Widget _clipboardRow(BuildContext context, JsonEditorChromeMetrics chrome) {
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final labelSize = math.max(chrome.secondaryFontSize, 11.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          for (var i = 0; i < clipboardActions.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Tooltip(
                message: clipboardActions[i].label,
                child: TextButton(
                  key: ValueKey(
                    'jsonTreeActionSheetAction-${clipboardActions[i].label}',
                  ),
                  onPressed: clipboardActions[i].enabled
                      ? () => _run(context, clipboardActions[i])
                      : null,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    foregroundColor: foreground,
                    backgroundColor: foreground.withValues(alpha: 0.06),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(chrome.buttonRadius),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(clipboardActions[i].icon, size: 18),
                      const SizedBox(height: 3),
                      Text(
                        clipboardActions[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: labelSize,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _run(BuildContext context, JsonTreeActionSheetAction action) {
    Navigator.of(context).pop();
    if (isOpenerMounted()) action.onSelected();
  }
}
