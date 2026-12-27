import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../core/text_boundaries.dart';
import '../../l10n/json_tree_strings.dart';
import '../../theme/chrome_metrics.dart';
import '../../theme/color_contrast.dart';
import '../../theme/json_tree_style.dart';
import '../../theme/json_tree_theme.dart';
import 'json_editor_button.dart';

/// Severity of a [JsonEditorNotice].
enum JsonEditorNoticeSeverity {
  /// Informational message.
  info,

  /// Non-blocking conflict or caution.
  warning,

  /// Rejected edit or invalid input.
  error,
}

/// Full-width notice strip shown below the find bar in every pane.
///
/// Carries a severity icon, a live-region message, optional trailing actions,
/// and a dismiss button unless [onDismiss] is `null` (blocking conflicts).
@internal
class JsonEditorNotice extends StatelessWidget {
  /// Creates a notice strip.
  const JsonEditorNotice({
    super.key,
    required this.message,
    this.severity = JsonEditorNoticeSeverity.error,
    this.onDismiss,
    this.actions = const [],
    this.messageKey,
    this.style,
    this.strings,
  });

  /// Notice text announced to assistive technologies.
  final String message;

  /// Visual severity.
  final JsonEditorNoticeSeverity severity;

  /// Dismisses the notice; `null` hides the dismiss button.
  final VoidCallback? onDismiss;

  /// Trailing actions using the shared chrome button style.
  final List<JsonEditorButton> actions;

  /// Key placed on the message [Text] for host continuity.
  final Key? messageKey;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Localized labels (dismiss tooltip).
  final JsonEditorStrings? strings;

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: this.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final strings =
        this.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    final scheme = Theme.of(context).colorScheme;
    final surface = _surface(context, style);
    final isDark =
        ThemeData.estimateBrightnessForColor(surface) == Brightness.dark;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final errorColor = style.palette.error ?? scheme.error;
    final (icon, severityColor) = switch (severity) {
      JsonEditorNoticeSeverity.info => (
        style.icons.info,
        style.palette.link ?? scheme.primary,
      ),
      JsonEditorNoticeSeverity.warning => (
        style.icons.warning,
        warningColor(context, style),
      ),
      JsonEditorNoticeSeverity.error => (style.icons.error, errorColor),
    };
    final background = Color.alphaBlend(
      severityColor.withValues(alpha: isDark ? 0.15 : 0.09),
      surface,
    );
    final iconColor = _contrasting(severityColor, background);
    final textColor = _contrasting(foreground, background);

    Widget bar({required bool actionsBelow}) {
      final buttons = Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: actions,
      );
      final row = Row(
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: chrome.iconSize, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              drawableText(message),
              key: messageKey,
              style: TextStyle(fontSize: chrome.fontSize, color: textColor),
            ),
          ),
          if (actions.isNotEmpty && !actionsBelow) ...[
            const SizedBox(width: 8),
            buttons,
          ],
          if (onDismiss != null) ...[
            const SizedBox(width: 6),
            JsonEditorIconButton(
              icon: style.icons.closeSearch,
              tooltip: strings.close,
              size: JsonEditorButtonSize.forBar(
                context,
                style: style,
              ).stepDown(1),
              onPressed: onDismiss,
              style: style,
            ),
          ],
        ],
      );
      if (!actionsBelow) return row;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          row,
          Padding(
            padding: EdgeInsetsDirectional.only(start: chrome.iconSize + 8),
            child: buttons,
          ),
        ],
      );
    }

    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          border: BorderDirectional(
            start: BorderSide(color: iconColor, width: 3),
            bottom: BorderSide(color: severityColor.withValues(alpha: 0.25)),
          ),
        ),
        child: Padding(
          padding: chrome.barPadding,
          child: actions.isEmpty
              ? bar(actionsBelow: false)
              : LayoutBuilder(
                  builder: (context, constraints) => bar(
                    actionsBelow:
                        constraints.maxWidth - _actionsWidth(context) <
                        MediaQuery.textScalerOf(context).scale(180),
                  ),
                ),
        ),
      ),
    );
  }

  /// What the buttons need beside the message.
  double _actionsWidth(BuildContext context) {
    var width = 0.0;
    for (final button in actions) {
      final size =
          button.size ??
          JsonEditorButtonSize.forBar(context, style: button.style);
      final metrics = size.metrics;
      width +=
          6 +
          metrics.labeledWidth(
            labelWidth: metrics.measureLabel(context, button.label ?? ''),
            hasIcon: button.icon != null,
            hasTrailingIcon: false,
          );
    }
    return width;
  }

  /// Amber used for warnings, readable on the pane's light or dark surface.
  static Color warningColor(BuildContext context, JsonEditorStyle style) =>
      ThemeData.estimateBrightnessForColor(_surface(context, style)) ==
          Brightness.dark
      ? const Color(0xFFFBBF24)
      : const Color(0xFFB45309);

  static Color _surface(BuildContext context, JsonEditorStyle style) {
    final background = style.palette.background;
    return background != null && background.a > 0
        ? background
        : Theme.of(context).colorScheme.surface;
  }

  /// Moves [color] toward black or white until it reaches a 4.5:1 contrast
  /// ratio against [background].
  static Color _contrasting(Color color, Color background) {
    if (contrastRatio(color, background) >= 4.5) return color;
    final towardBlack = relativeLuminance(background) > 0.18;
    var result = color;
    for (var i = 0; i < 12; i++) {
      result = Color.lerp(
        result,
        towardBlack ? Colors.black : Colors.white,
        0.18,
      )!;
      if (contrastRatio(result, background) >= 4.5) return result;
    }
    return towardBlack ? Colors.black : Colors.white;
  }
}
