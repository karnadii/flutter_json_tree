import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../theme/chrome_metrics.dart';
import '../../theme/json_tree_style.dart';
import '../../theme/json_tree_theme.dart';
import 'json_editor_button.dart';

/// The one bottom status bar rendered by every pane (Tree breadcrumb,
/// Table target summary, Code caret/validity summary).
///
/// One surface color, top divider, padding ([JsonEditorChromeMetrics.barPadding]),
/// minimum height (an extra-small button plus bar padding, so every
/// pane's status bar is the same height), and icon size in every
/// pane. [content] forms the main row (the first widget typically
/// expands); [trailing] holds compact actions such as the copy-path
/// button.
@internal
class JsonEditorStatusBar extends StatelessWidget {
  /// Creates a shared status bar.
  const JsonEditorStatusBar({
    super.key,
    required this.content,
    this.trailing = const [],
    this.style,
    this.padding,
  });

  /// Main content widgets, laid out left-to-right (start-to-end).
  final List<Widget> content;

  /// Trailing actions after the main content.
  final List<Widget> trailing;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Padding override; defaults to `JsonEditorChromeMetrics.barPadding`.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: this.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final scheme = Theme.of(context).colorScheme;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final baseSurface = style.palette.background ?? scheme.surface;
    final isDark =
        ThemeData.estimateBrightnessForColor(baseSurface) == Brightness.dark;
    final barColor = Color.alphaBlend(
      foreground.withValues(alpha: isDark ? 0.04 : 0.025),
      baseSurface,
    );
    final resolvedPadding = (padding ?? chrome.barPadding).resolve(
      Directionality.of(context),
    );
    final minHeight =
        JsonEditorButtonSize.forBar(
          context,
          style: style,
        ).stepDown(2).metrics.height +
        resolvedPadding.vertical +
        // The top border, so a bar with no buttons matches one with buttons.
        1;
    // Its own node: loose text would otherwise name the whole pane.
    return Semantics(
      container: true,
      child: Container(
        key: const ValueKey('jsonEditorStatusBar'),
        width: double.infinity,
        constraints: BoxConstraints(minHeight: minHeight),
        padding: resolvedPadding,
        alignment: AlignmentDirectional.centerStart,
        decoration: BoxDecoration(
          color: barColor,
          border: Border(
            top: BorderSide(color: foreground.withValues(alpha: 0.14)),
          ),
        ),
        child: Row(
          children: [
            for (final child in content) child,
            for (final widget in trailing) widget,
          ],
        ),
      ),
    );
  }
}

/// A single run of status-bar text sized with the shared secondary font.
@internal
class JsonEditorStatusBarText extends StatelessWidget {
  /// Creates status-bar text.
  const JsonEditorStatusBarText(
    this.text, {
    super.key,
    this.style,
    this.color,
    this.emphasized = false,
  });

  /// The text to show.
  final String text;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Foreground color override (validity indicator).
  final Color? color;

  /// Whether this is the pane's current location (the Tree's last
  /// breadcrumb, the Table's target path): full color and semibold.
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: this.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final foreground = style.palette.foreground ?? style.palette.bracket;
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: chrome.secondaryFontSize,
        fontFeatures: const [FontFeature.tabularFigures()],
        fontWeight: emphasized ? FontWeight.w600 : null,
        color: color ?? foreground.withValues(alpha: emphasized ? 1 : 0.8),
      ),
    );
  }
}

/// The dot between status-bar items, with the same spacing in every pane.
@internal
class JsonEditorStatusBarSeparator extends StatelessWidget {
  /// Creates a status-bar separator.
  const JsonEditorStatusBarSeparator({super.key, this.style});

  /// Visual style override.
  final JsonEditorStyle? style;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ExcludeSemantics(
        child: JsonEditorStatusBarText('\u00b7', style: style),
      ),
    );
  }
}

/// A compact icon action for a status bar, the same size in every pane.
@internal
class JsonEditorStatusBarButton extends StatelessWidget {
  /// Creates a status-bar icon button.
  const JsonEditorStatusBarButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.style,
  });

  /// Glyph to show.
  final IconData icon;

  /// Tooltip and accessible name.
  final String tooltip;

  /// Called on press.
  final VoidCallback? onPressed;

  /// Visual style override.
  final JsonEditorStyle? style;

  @override
  Widget build(BuildContext context) {
    return JsonEditorIconButton(
      icon: icon,
      tooltip: tooltip,
      size: JsonEditorButtonSize.forBar(context, style: style).stepDown(2),
      onPressed: onPressed,
      style: style,
    );
  }
}
