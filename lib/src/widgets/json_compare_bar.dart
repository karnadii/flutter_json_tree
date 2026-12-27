import 'package:material_ui/material_ui.dart';

import '../controller/json_compare_controller.dart';
import '../core/json_diff.dart';
import '../core/text_boundaries.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/color_contrast.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';
import 'json_mark_style.dart';

/// A bar with the number of differences between two documents and buttons to
/// step through them.
///
/// Put it above the two views of a [JsonCompareController].
class JsonCompareBar extends StatelessWidget {
  /// Creates a bar for [controller].
  const JsonCompareBar({
    super.key,
    required this.controller,
    this.onClose,
    this.style,
    this.strings,
  });

  /// The comparison to show and drive.
  final JsonCompareController controller;

  /// Adds a close button, for example to end the comparison.
  final VoidCallback? onClose;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Localized labels.
  final JsonEditorStrings? strings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: this.style);
    final strings =
        this.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final scheme = Theme.of(context).colorScheme;
    final surface = style.palette.background ?? scheme.surface;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final marks = JsonMarkStyle.of(context, style);
    final size = JsonEditorButtonSize.forBar(context, style: style);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final diff = controller.diff;
    final total = diff.entries.length;
    final current = controller.currentIndex;
    final text = total == 0
        ? strings.noDifferences
        : current < 0
        ? strings.differenceCount(total)
        : strings.currentDifference(current: current + 1, count: total);
    final textStyle = TextStyle(
      fontSize: chrome.fontSize,
      color: foreground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    Widget count(JsonDiffKind kind, String sign, int value) => Padding(
      padding: const EdgeInsetsDirectional.only(start: 10),
      child: Tooltip(
        message: strings.differenceName(kind),
        excludeFromSemantics: true,
        child: Text(
          '$sign$value',
          semanticsLabel: '${strings.differenceName(kind)}: $value',
          style: textStyle.copyWith(
            fontWeight: FontWeight.w600,
            color: readableColor(
              marks.color(kind),
              on: surface.a == 1 ? surface : scheme.surface,
              toward: foreground,
            ),
          ),
        ),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        border: Border(
          bottom: BorderSide(color: foreground.withValues(alpha: 0.14)),
        ),
      ),
      child: Padding(
        padding: size.metrics.barPadding(
          chrome.barPadding.resolve(Directionality.of(context)),
          left: rtl,
          right: !rtl,
        ),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        drawableText(text),
                        key: const ValueKey('jsonCompareCount'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textStyle.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  if (diff.addedCount > 0)
                    count(JsonDiffKind.added, '+', diff.addedCount),
                  if (diff.removedCount > 0)
                    count(JsonDiffKind.removed, '−', diff.removedCount),
                  if (diff.changedCount > 0)
                    count(JsonDiffKind.changed, '~', diff.changedCount),
                ],
              ),
            ),
            JsonEditorIconButton(
              icon: style.icons.previousMatch,
              tooltip: strings.previousDifference,
              size: size,
              onPressed: total == 0 ? null : controller.previous,
              style: style,
            ),
            SizedBox(width: size.metrics.iconGap / 2),
            JsonEditorIconButton(
              icon: style.icons.nextMatch,
              tooltip: strings.nextDifference,
              size: size,
              onPressed: total == 0 ? null : controller.next,
              style: style,
            ),
            if (onClose != null) ...[
              SizedBox(width: size.metrics.iconGap / 2),
              JsonEditorIconButton(
                icon: style.icons.closeSearch,
                tooltip: strings.close,
                size: size,
                onPressed: onClose,
                style: style,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
