import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';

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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metrics = style.metrics;
    final palette = style.palette;
    final background = palette.background ?? scheme.surface;
    final foreground = palette.foreground ?? palette.bracket;
    final muted = foreground.withValues(alpha: 0.6);
    final error = palette.error ?? scheme.error;
    final textStyle = TextStyle(
      fontFamily: metrics.fontFamily,
      fontFamilyFallback: metrics.fontFamilyFallback,
      fontSize: metrics.fontSize,
      color: foreground,
    );
    final remove = removeAction;

    return Material(
      key: const ValueKey('jsonTreeActionSheet'),
      color: background,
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
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: muted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 8),
              child: Row(
                children: [
                  Icon(style.icons.more, size: 18, color: muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textStyle.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textStyle.copyWith(
                              fontSize: metrics.fontSize - 1,
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: strings.close,
                    icon: Icon(Icons.close_rounded, size: 18, color: muted),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: foreground.withValues(alpha: 0.12)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  for (final action in actions) _tile(context, action),
                  if (clipboardActions.isNotEmpty) _clipboardRow(context),
                  if (remove != null) _tile(context, remove, color: error),
                  if (viewerActions.isNotEmpty) ...[
                    Divider(
                      height: 9,
                      indent: 16,
                      endIndent: 16,
                      color: foreground.withValues(alpha: 0.12),
                    ),
                    for (final action in viewerActions) _tile(context, action),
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
    JsonTreeActionSheetAction action, {
    Color? color,
  }) {
    final metrics = style.metrics;
    final foreground =
        color ?? style.palette.foreground ?? style.palette.bracket;
    final effective = action.enabled
        ? foreground
        : foreground.withValues(alpha: 0.35);
    return ListTile(
      key: ValueKey('jsonTreeActionSheetAction-${action.label}'),
      enabled: action.enabled,
      leading: Icon(action.icon, size: 20, color: effective),
      title: Text(
        action.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: metrics.fontFamily,
          fontFamilyFallback: metrics.fontFamilyFallback,
          fontSize: metrics.fontSize,
          color: effective,
        ),
      ),
      minLeadingWidth: 24,
      visualDensity: VisualDensity.compact,
      onTap: action.enabled ? () => _run(context, action) : null,
    );
  }

  Widget _clipboardRow(BuildContext context) {
    final metrics = style.metrics;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          for (final action in clipboardActions)
            Expanded(
              child: Tooltip(
                message: action.label,
                child: TextButton(
                  key: ValueKey('jsonTreeActionSheetAction-${action.label}'),
                  onPressed: action.enabled
                      ? () => _run(context, action)
                      : null,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    foregroundColor: foreground,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(action.icon, size: 18),
                      const SizedBox(height: 2),
                      Text(
                        action.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: metrics.fontFamily,
                          fontFamilyFallback: metrics.fontFamilyFallback,
                          fontSize: metrics.fontSize - 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _run(BuildContext context, JsonTreeActionSheetAction action) {
    Navigator.of(context).pop();
    action.onSelected();
  }
}
