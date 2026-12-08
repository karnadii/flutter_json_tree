import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';

/// Controls when a row's overlay action bar is shown.
enum JsonTreeRowActionsVisibility {
  /// Actions appear while the row is hovered or has keyboard focus.
  ///
  /// This is the default and matches pointer and keyboard use, but leaves the
  /// actions unreachable on touch devices.
  hoverOrFocus,

  /// Actions are always visible on every non-closing-bracket row.
  ///
  /// Use this to keep copy and custom actions reachable on touch devices.
  always,
}

/// Overlay hover/focus action bar for a row.
///
/// Renders plain action buttons at the trailing edge of the row so showing
/// them never shifts or re-ellipsizes text.
class JsonTreeRowActions extends StatelessWidget {
  /// Creates a row action bar.
  const JsonTreeRowActions({
    super.key,
    required this.node,
    required this.style,
    required this.strings,
    this.backgroundColor = Colors.transparent,
    required this.height,
    required this.onCopyValue,
    required this.onCopyPath,
    this.showDefaultRowActions = true,
    this.rowActionsBuilder,
    this.copiedKind,
  });

  /// The row's node.
  final JsonNode node;

  /// Resolved style.
  final JsonTreeStyle style;

  /// Localized labels.
  final JsonTreeStrings strings;

  /// Ambient tree background color kept for caller context.
  final Color backgroundColor;

  /// Row height; the overlay bar never grows taller than its row.
  final double height;

  /// Copies the node value/subtree.
  final VoidCallback onCopyValue;

  /// Copies the node path.
  final VoidCallback onCopyPath;

  /// Whether built-in copy buttons are shown.
  final bool showDefaultRowActions;

  /// Extra custom actions.
  final List<Widget> Function(BuildContext, JsonNode, Color)? rowActionsBuilder;

  /// Which copy button shows confirmation (`'value'` or `'path'`).
  final String? copiedKind;

  @override
  Widget build(BuildContext context) {
    final iconColor =
        style.palette.actionIcon ??
        style.palette.bracket.withValues(alpha: 0.8);
    final extent = JsonTreeChromeMetrics.selectionExtentFor(style.metrics);
    final buttonHeight = math.min(extent, height);
    final iconSize = math.min(
      JsonTreeChromeMetrics.rowActionIconSizeFor(extent),
      buttonHeight * 0.78,
    );
    final gap = style.metrics.verticalPadding <= 0 ? 1.0 : 2.0;
    final endPadding = style.metrics.horizontalPadding
        .clamp(2.0, 8.0)
        .toDouble();
    final actions = <Widget>[];

    if (showDefaultRowActions) {
      actions.addAll([
        IconButton(
          style: const ButtonStyle(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(
            copiedKind == 'value' ? style.icons.copied : style.icons.copyValue,
            size: iconSize,
            color: iconColor,
          ),
          tooltip: node.isCollection ? strings.copyJson : strings.copyValue,
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(
            width: extent,
            height: buttonHeight,
          ),
          onPressed: onCopyValue,
        ),
        SizedBox(width: gap),
        IconButton(
          style: const ButtonStyle(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(
            copiedKind == 'path' ? style.icons.copied : style.icons.copyPath,
            size: iconSize,
            color: iconColor,
          ),
          tooltip: strings.copyPath,
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(
            width: extent,
            height: buttonHeight,
          ),
          onPressed: onCopyPath,
        ),
      ]);
    }

    final custom = rowActionsBuilder?.call(context, node, iconColor) ?? [];
    if (custom.isNotEmpty && actions.isNotEmpty) {
      actions.add(SizedBox(width: gap));
    }
    actions.addAll(custom);

    if (actions.isEmpty) return const SizedBox.shrink();

    Widget bar = Row(mainAxisSize: MainAxisSize.min, children: actions);
    if (style.palette.actionBackground != null) {
      bar = ColoredBox(color: style.palette.actionBackground!, child: bar);
    }

    return SizedBox(
      height: height,
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Padding(
          padding: EdgeInsetsDirectional.only(end: endPadding),
          child: bar,
        ),
      ),
    );
  }
}
