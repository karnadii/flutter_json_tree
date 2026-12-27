import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import 'json_row_drag.dart';

/// Controls when a row's overlay action bar is shown.
enum JsonEditorRowActionsVisibility {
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
///
/// With no editing callbacks the bar shows the built-in copy actions exactly
/// as before. When [onEdit], [onInsert], or [onMore] is provided (editable
/// trees), it switches to a fixed four-slot edit layout so icons never jump
/// horizontally between rows.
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
    this.showRowActions = true,
    this.rowActionsBuilder,
    this.copiedKind,
    this.isEditable = false,
    this.isNarrow = false,
    this.onEdit,
    this.onInsert,
    this.onMore,
    this.onDragStart,
  });

  /// The row's node.
  final JsonNode node;

  /// Resolved style.
  final JsonEditorStyle style;

  /// Localized labels.
  final JsonEditorStrings strings;

  /// Ambient tree background color kept for caller context.
  final Color backgroundColor;

  /// Row height; the overlay bar never grows taller than its row.
  final double height;

  /// Copies the node value/subtree.
  final VoidCallback onCopyValue;

  /// Copies the node path.
  final VoidCallback onCopyPath;

  /// Whether built-in copy buttons are shown.
  final bool showRowActions;

  /// Extra custom actions.
  final List<Widget> Function(BuildContext, JsonNode, Color)? rowActionsBuilder;

  /// Which copy button shows confirmation (`'value'` or `'path'`).
  final String? copiedKind;

  /// Whether this row exposes an edit affordance in the first edit slot.
  final bool isEditable;

  /// Whether the bar is laid out for a narrow viewport.
  ///
  /// Narrow layouts show only the more-actions button so rows stay clean on
  /// mobile.
  final bool isNarrow;

  /// Opens the inline editor for this row.
  final VoidCallback? onEdit;

  /// Inserts a child or sibling for this row.
  final VoidCallback? onInsert;

  /// Opens the context menu for this row.
  final VoidCallback? onMore;

  /// Follows the pointer that drags the row by its handle; `null` shows no
  /// handle.
  final PointerDownEventListener? onDragStart;

  @override
  Widget build(BuildContext context) {
    final iconColor =
        style.palette.actionIcon ??
        style.palette.bracket.withValues(alpha: 0.8);
    final extent = JsonEditorChromeMetrics.selectionExtentFor(style.metrics);
    final buttonHeight = math.min(extent, height);
    final iconSize = math.min(
      JsonEditorChromeMetrics.rowActionIconSizeFor(extent),
      buttonHeight * 0.78,
    );
    final gap = style.metrics.verticalPadding <= 0 ? 1.0 : 2.0;
    final endPadding = style.metrics.horizontalPadding
        .clamp(2.0, 8.0)
        .toDouble();
    final actions = <Widget>[];

    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final buttonStyle = ButtonStyle(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            chrome.buttonRadius.clamp(0.0, buttonHeight / 2),
          ),
        ),
      ),
    );
    final accent = style.palette.focusRing;

    Widget actionButton({
      required IconData icon,
      required String tooltip,
      required VoidCallback onPressed,
      Color? color,
    }) => IconButton(
      style: buttonStyle,
      icon: Icon(icon, size: iconSize, color: color ?? iconColor),
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: extent, height: buttonHeight),
      onPressed: onPressed,
    );

    Widget spacer() => SizedBox(width: extent, height: buttonHeight);

    final editMode = onEdit != null || onInsert != null || onMore != null;

    if (showRowActions && editMode && !node.isClosingBracket) {
      if (onDragStart case final onDragStart?) {
        actions.addAll([
          JsonRowDragHandle(
            tooltip: strings.edit.dragToMove,
            onPointerDown: onDragStart,
            child: SizedBox(
              width: extent,
              height: buttonHeight,
              child: Icon(
                style.icons.dragHandle,
                size: iconSize,
                color: iconColor,
              ),
            ),
          ),
          SizedBox(width: gap),
        ]);
      } else if (!isNarrow) {
        actions.addAll([spacer(), SizedBox(width: gap)]);
      }
    }
    if (showRowActions) {
      if (editMode) {
        if (isNarrow) {
          if (onMore != null) {
            actions.add(
              actionButton(
                icon: style.icons.more,
                tooltip: strings.edit.moreActions,
                onPressed: onMore!,
              ),
            );
          }
        } else if (node.isClosingBracket) {
          // Closing rows only append a child at the end of their collection.
          if (onInsert != null) {
            actions.add(
              actionButton(
                icon: style.icons.insert,
                tooltip: strings.edit.insert,
                onPressed: onInsert!,
              ),
            );
          }
        } else {
          actions.addAll([
            if (isEditable && onEdit != null)
              actionButton(
                icon: style.icons.edit,
                tooltip: strings.edit.edit,
                onPressed: onEdit!,
              )
            else
              spacer(),
            SizedBox(width: gap),
            if (onInsert != null)
              actionButton(
                icon: style.icons.insert,
                tooltip: strings.edit.insert,
                onPressed: onInsert!,
              )
            else
              spacer(),
            SizedBox(width: gap),
            if (onMore != null)
              actionButton(
                icon: style.icons.more,
                tooltip: strings.edit.moreActions,
                onPressed: onMore!,
              )
            else
              spacer(),
          ]);
        }
      } else {
        actions.addAll([
          actionButton(
            icon: copiedKind == 'value'
                ? style.icons.copied
                : style.icons.copyValue,
            tooltip: node.isCollection ? strings.copyJson : strings.copyValue,
            color: copiedKind == 'value' ? accent : iconColor,
            onPressed: onCopyValue,
          ),
          SizedBox(width: gap),
          actionButton(
            icon: copiedKind == 'path'
                ? style.icons.copied
                : style.icons.copyPath,
            tooltip: strings.copyPath,
            color: copiedKind == 'path' ? accent : iconColor,
            onPressed: onCopyPath,
          ),
        ]);
      }
    }

    final custom = rowActionsBuilder?.call(context, node, iconColor) ?? [];
    if (custom.isNotEmpty && actions.isNotEmpty) {
      actions.add(SizedBox(width: gap));
    }
    actions.addAll(custom);

    if (actions.isEmpty) return const SizedBox.shrink();

    final fill = style.palette.actionBackground ?? backgroundColor;
    Widget bar = Row(mainAxisSize: MainAxisSize.min, children: actions);
    if (fill.a > 0) {
      bar = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IgnorePointer(
            child: SizedBox(
              width: 24,
              height: height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    colors: [fill.withValues(alpha: 0), fill],
                  ),
                ),
              ),
            ),
          ),
          ColoredBox(
            color: fill,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: endPadding),
              child: SizedBox(height: height, child: bar),
            ),
          ),
        ],
      );
    } else {
      bar = Padding(
        padding: EdgeInsetsDirectional.only(end: endPadding),
        child: bar,
      );
    }

    return SizedBox(
      height: height,
      child: Align(alignment: AlignmentDirectional.centerEnd, child: bar),
    );
  }
}
