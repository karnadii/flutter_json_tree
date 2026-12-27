import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../core/text_boundaries.dart';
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

  /// Whether a pane of [paneHeight] has room for a status bar.
  ///
  /// On a phone on its side the keyboard leaves so little that the rows need
  /// all of it.
  static bool fits(
    BuildContext context,
    double paneHeight, {
    required JsonEditorStyle style,
  }) {
    final metrics = JsonEditorButtonSize.forBar(context, style: style).metrics;
    return metrics.tapInset == 0 || paneHeight >= metrics.tapExtent * 5;
  }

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
    final barSize = JsonEditorButtonSize.forBar(context, style: style);
    final touch = barSize.metrics.tapInset > 0;
    // The top border too, so a bar with no buttons matches one with buttons.
    final minHeight =
        1 +
        (touch
            ? barSize.metrics.tapExtent
            : barSize.stepDown(2).metrics.height + resolvedPadding.vertical);
    // Its own node: loose text would otherwise name the whole pane.
    return Semantics(
      container: true,
      child: Container(
        key: const ValueKey('jsonEditorStatusBar'),
        width: double.infinity,
        constraints: BoxConstraints(minHeight: minHeight),
        // On touch the buttons reach from edge to edge of the bar.
        padding: touch
            ? EdgeInsets.only(
                left: resolvedPadding.left,
                right: resolvedPadding.right,
              )
            : resolvedPadding,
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
      drawableText(text),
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

/// Status-bar items on one line, each as wide as its text while there is
/// room.
///
/// When they do not fit, only the widest items shrink, all to the same
/// width, so a short "Ln 5, Col 2" stays whole while a long message is cut.
@internal
class JsonEditorStatusBarItems extends MultiChildRenderObjectWidget {
  /// Creates a line of status-bar items.
  const JsonEditorStatusBarItems({super.key, required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderStatusBarItems(Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderStatusBarItems).textDirection = Directionality.of(
      context,
    );
  }
}

class _StatusBarItemParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderStatusBarItems extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _StatusBarItemParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _StatusBarItemParentData> {
  _RenderStatusBarItems(this._textDirection);

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _StatusBarItemParentData) {
      child.parentData = _StatusBarItemParentData();
    }
  }

  /// The width no item may exceed so that all [widths] fit in [available].
  static double _widthLimit(List<double> widths, double available) {
    var remaining = available;
    final sorted = [...widths]..sort();
    for (var i = 0; i < sorted.length; i++) {
      final share = remaining / (sorted.length - i);
      if (sorted[i] > share) return math.max(0, share);
      remaining -= sorted[i];
    }
    return double.infinity;
  }

  Size _layout(BoxConstraints constraints, ChildLayouter layoutChild) {
    final loose = BoxConstraints(maxHeight: constraints.maxHeight);
    final children = getChildrenAsList();
    final widths = [
      for (final child in children) child.getDryLayout(loose).width,
    ];
    final limit = _widthLimit(widths, constraints.maxWidth);
    var width = 0.0;
    var height = 0.0;
    for (final child in children) {
      final size = layoutChild(child, loose.copyWith(maxWidth: limit));
      width += size.width;
      height = math.max(height, size.height);
    }
    return constraints.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _layout(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  void performLayout() {
    size = _layout(constraints, ChildLayoutHelper.layoutChild);
    final rtl = _textDirection == TextDirection.rtl;
    var x = rtl ? size.width : 0.0;
    for (final child in getChildrenAsList()) {
      if (rtl) x -= child.size.width;
      (child.parentData! as _StatusBarItemParentData).offset = Offset(
        x,
        (size.height - child.size.height) / 2,
      );
      if (!rtl) x += child.size.width;
    }
  }

  double _sum(double Function(RenderBox child) extent) =>
      getChildrenAsList().fold(0, (sum, child) => sum + extent(child));

  double _max(double Function(RenderBox child) extent) => getChildrenAsList()
      .fold(0, (largest, child) => math.max(largest, extent(child)));

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _sum((child) => child.getMaxIntrinsicWidth(height));

  @override
  double computeMinIntrinsicHeight(double width) =>
      _max((child) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _max((child) => child.getMaxIntrinsicHeight(width));

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToHighestActualBaseline(baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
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
    final barSize = JsonEditorButtonSize.forBar(context, style: style);
    return JsonEditorIconButton(
      icon: icon,
      tooltip: tooltip,
      size: barSize.stepDown(2),
      tapExtent: barSize.metrics.tapInset > 0
          ? barSize.metrics.tapExtent
          : null,
      onPressed: onPressed,
      style: style,
    );
  }
}
