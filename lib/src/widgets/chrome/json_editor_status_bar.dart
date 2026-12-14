import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../theme/chrome_metrics.dart';
import '../../theme/json_tree_style.dart';
import '../../theme/json_tree_theme.dart';

/// The one bottom status bar rendered by every pane (Tree breadcrumb,
/// Table target summary, Code caret/validity summary).
///
/// One surface color, top divider, padding ([JsonEditorChromeMetrics.barPadding]),
/// minimum height (the shared chrome button extent plus bar padding, so
/// every pane's status bar is the same height), and icon size in every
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
    final minHeight = chrome.buttonExtent + resolvedPadding.vertical;
    return Container(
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
    );
  }
}

/// A single run of status-bar text sized with the shared secondary font.
@internal
class JsonEditorStatusBarText extends StatelessWidget {
  /// Creates status-bar text.
  const JsonEditorStatusBarText(this.text, {super.key, this.style, this.color});

  /// The text to show.
  final String text;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Foreground color override (validity indicator).
  final Color? color;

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
        color: color ?? foreground.withValues(alpha: 0.8),
      ),
    );
  }
}
