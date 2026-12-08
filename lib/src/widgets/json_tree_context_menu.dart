import 'package:material_ui/material_ui.dart';

import '../core/json_node.dart';
import 'json_tree_row_data.dart';

/// An item shown in a row context menu.
@immutable
class JsonTreeContextMenuItem {
  /// Creates a menu item.
  const JsonTreeContextMenuItem({
    required this.label,
    required this.onSelected,
    this.icon,
    this.enabled = true,
  });

  /// Text shown in the menu.
  final String label;

  /// Called when the item is selected.
  final VoidCallback onSelected;

  /// Optional leading icon.
  final IconData? icon;

  /// Whether the item can be selected.
  final bool enabled;
}

/// Builds a row context menu. Return `null` for the default menu or an empty
/// list to suppress it for the row.
typedef JsonTreeContextMenuBuilder = List<JsonTreeContextMenuItem>? Function(
  BuildContext context,
  JsonNode node,
  JsonTreeRowData data,
);

/// A themed popup-menu entry without a Material ripple.
///
/// Internal to the tree widget; hidden from the public barrel.
class JsonTreeMenuEntry<T> extends PopupMenuEntry<T> {
  /// Creates a menu entry.
  const JsonTreeMenuEntry({
    super.key,
    required this.value,
    required this.itemHeight,
    required this.hoverColor,
    required this.iconColor,
    required this.labelColor,
    required this.child,
    this.fontSize,
    this.horizontalPadding = 12,
    this.enabled = true,
  });

  /// Value returned when selected.
  final T value;

  /// Row height.
  final double itemHeight;

  /// Hover/focus fill.
  final Color hoverColor;

  /// Leading icon color.
  final Color iconColor;

  /// Label color.
  final Color labelColor;

  /// Row content.
  final Widget child;

  /// Optional label font size overriding ambient [TextTheme.bodyMedium].
  final double? fontSize;

  /// Horizontal leading and trailing padding inside each menu entry.
  final double horizontalPadding;

  /// Whether the entry is enabled.
  final bool enabled;

  @override
  double get height => itemHeight;

  @override
  bool represents(T? value) => value == this.value;

  @override
  State<JsonTreeMenuEntry<T>> createState() => _JsonTreeMenuEntryState<T>();
}

class _JsonTreeMenuEntryState<T> extends State<JsonTreeMenuEntry<T>> {
  @override
  Widget build(BuildContext context) {
    final textStyle =
        (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
          color: widget.labelColor,
          fontSize: widget.fontSize,
        );
    final content = InkWell(
      onTap: widget.enabled ? () => Navigator.pop(context, widget.value) : null,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: widget.hoverColor,
      focusColor: widget.hoverColor,
      child: SizedBox(
        height: widget.itemHeight,
        child: Row(
          children: [
            SizedBox(width: widget.horizontalPadding),
            Expanded(
              child: DefaultTextStyle(style: textStyle, child: widget.child),
            ),
            SizedBox(width: widget.horizontalPadding),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: widget.enabled,
      child: widget.enabled ? content : Opacity(opacity: 0.4, child: content),
    );
  }
}
