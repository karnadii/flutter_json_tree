import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../l10n/json_tree_strings.dart';
import '../../theme/chrome_metrics.dart';
import '../../theme/json_tree_style.dart';
import 'json_chrome_measure.dart';
import 'json_editor_button.dart';
import 'json_editor_menu.dart';
import 'json_editor_menu_button.dart';

/// One action on the selected rows.
@internal
@immutable
final class JsonSelectionBarAction {
  /// Creates an action.
  const JsonSelectionBarAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.copied,
    this.destructive = false,
    this.keep = false,
  });

  /// Its icon.
  final IconData icon;

  /// Its name.
  final String label;

  /// Runs it.
  final VoidCallback onPressed;

  /// For a copy action, whether it shows that the copy worked.
  final bool? copied;

  /// Whether it takes something away.
  final bool destructive;

  /// Whether it stays in the bar while others move to the menu.
  final bool keep;
}

/// What a selection bar shows, the same in Tree and Table: how many rows are
/// selected, the actions, and a button that ends the selection.
///
/// With little room the labels go first, then the words around the count,
/// and then actions move to a menu, so ending the selection is always in
/// reach.
@internal
class JsonSelectionBarRow extends StatelessWidget {
  /// Creates the contents of a selection bar.
  const JsonSelectionBarRow({
    super.key,
    required this.count,
    required this.actions,
    required this.style,
    required this.strings,
    required this.labelsFrom,
    this.onClear,
    this.trailing = const [],
    this.shrinkWrap = false,
  });

  /// How many rows are selected.
  final int count;

  /// The actions, in order.
  final List<JsonSelectionBarAction> actions;

  /// Ends the selection.
  final VoidCallback? onClear;

  /// Widgets of the app after the actions.
  final List<Widget> trailing;

  /// Width from which the actions show their labels, if they fit.
  final double labelsFrom;

  /// Whether the bar is as wide as its contents.
  final bool shrinkWrap;

  /// Resolved visual style.
  final JsonEditorStyle style;

  /// Resolved labels.
  final JsonEditorStrings strings;

  static const double _dividerWidth = 9;
  static const double _markerWidth = 11;

  /// Room kept for widgets of the app, which can scroll in it.
  static const double _trailingWidth = 160;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _buildRow(context, constraints.maxWidth),
  );

  Widget _buildRow(BuildContext context, double maxWidth) {
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final size = JsonEditorButtonSize.forBar(context, style: style);
    final metrics = size.metrics;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final accent = style.palette.selectionBorder ?? style.palette.focusRing;
    final countStyle = TextStyle(
      fontSize: chrome.fontSize,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: foreground,
    );
    final countText = strings.selectedCount(count);

    double widthOf(String text) => measureChromeTextWidth(
      text,
      countStyle,
      Directionality.of(context),
      MediaQuery.textScalerOf(context),
    ).ceilToDouble();

    final dividers =
        (actions.any((action) => action.destructive) ? 1 : 0) +
        (onClear == null ? 0 : 1);
    // Between the count and the first action.
    const spacer = 8.0;
    final trailingWidth = trailing.isEmpty
        ? 0.0
        : math.min(_trailingWidth, maxWidth * 0.4);
    // Room for the count and the actions.
    final available =
        maxWidth -
        _markerWidth -
        spacer -
        dividers * _dividerWidth -
        (onClear == null ? 0 : metrics.tapExtent) -
        trailingWidth;

    double labeledWidth(JsonSelectionBarAction action) {
      final labels = [action.label, if (action.copied != null) strings.copied];
      return metrics.labeledWidth(
        labelWidth: labels.map((l) => metrics.measureLabel(context, l)).max,
        hasIcon: true,
        hasTrailingIcon: false,
      );
    }

    var needed =
        widthOf(countText) +
        actions.fold(0.0, (sum, action) => sum + labeledWidth(action) + 4);
    final labeled = maxWidth >= labelsFrom && needed <= available;
    final gap = labeled ? 4.0 : metrics.iconGap;

    final shown = [...actions];
    final inMenu = <JsonSelectionBarAction>{};
    var shownCount = countText;
    if (!labeled) {
      double width() =>
          widthOf(shownCount) +
          (shown.length + (inMenu.isEmpty ? 0 : 1)) * (metrics.tapExtent + gap);
      if (width() > available) {
        shownCount = '$count';
        for (final action in actions.where((a) => !a.keep).toList().reversed) {
          if (width() <= available) break;
          shown.remove(action);
          inMenu.add(action);
        }
      }
      needed = width();
    }

    Widget divider() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        width: 1,
        height: (chrome.buttonExtent * 0.54).clamp(14.0, 18.0),
        child: ColoredBox(color: foreground.withValues(alpha: 0.16)),
      ),
    );

    Widget button(JsonSelectionBarAction action) {
      final copied = action.copied ?? false;
      return JsonEditorButton(
        icon: copied ? style.icons.copied : action.icon,
        label: copied ? strings.copied : action.label,
        tooltip: action.label,
        size: size,
        labelMode: labeled
            ? JsonEditorButtonLabelMode.always
            : JsonEditorButtonLabelMode.never,
        reserveLabels: action.copied == null
            ? const []
            : [action.label, strings.copied],
        variant: action.destructive
            ? JsonEditorButtonVariant.destructiveGhost
            : JsonEditorButtonVariant.ghost,
        onPressed: action.onPressed,
        style: style,
      );
    }

    final buttons = <Widget>[];
    void addGap() {
      if (gap > 0 && buttons.isNotEmpty) buttons.add(SizedBox(width: gap));
    }

    for (final action in shown.where((a) => !a.destructive)) {
      addGap();
      buttons.add(button(action));
    }
    if (inMenu.isNotEmpty) {
      addGap();
      buttons.add(
        JsonEditorMenuButton(
          icon: style.icons.more,
          tooltip: strings.more,
          size: size,
          labelMode: JsonEditorButtonLabelMode.never,
          alignment: AlignmentDirectional.topEnd,
          style: style,
          items: [
            for (final action in actions)
              if (inMenu.contains(action))
                JsonEditorMenuItem(
                  label: action.label,
                  icon: action.icon,
                  destructive: action.destructive,
                  onInvoke: action.onPressed,
                ),
          ],
        ),
      );
    }
    final destructive = shown.where((a) => a.destructive);
    if (destructive.isNotEmpty) {
      buttons.add(divider());
      for (final action in destructive) {
        buttons.add(button(action));
      }
    }
    if (onClear != null) {
      buttons
        ..add(divider())
        ..add(
          JsonEditorIconButton(
            icon: style.icons.clearSelection,
            tooltip: strings.clearSelection,
            size: size,
            onPressed: onClear,
            style: style,
          ),
        );
    }

    return Row(
      mainAxisSize: shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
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
        const SizedBox(width: _markerWidth - 3),
        Flexible(
          fit: shrinkWrap ? FlexFit.loose : FlexFit.tight,
          child: Semantics(
            liveRegion: true,
            child: Text(
              shownCount,
              semanticsLabel: countText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: countStyle,
            ),
          ),
        ),
        const SizedBox(width: spacer),
        ...buttons,
        if (trailing.isNotEmpty) ...[
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(
                0,
                trailingWidth + math.max(0, available - needed) - 4,
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(mainAxisSize: MainAxisSize.min, children: trailing),
            ),
          ),
        ],
      ],
    );
  }
}

extension on Iterable<double> {
  double get max => fold(0, math.max);
}
