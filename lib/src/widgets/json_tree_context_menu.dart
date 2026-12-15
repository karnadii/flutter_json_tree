import 'package:material_ui/material_ui.dart';

import '../core/json_node.dart';
import 'json_tree_row_data.dart';

/// Which part of a tree row opened a context menu.
enum JsonTreeContextMenuTarget {
  /// An object property key.
  key,

  /// A primitive or circular-reference value token.
  value,

  /// An object's opening/closing brace, collapsed summary, or chevron.
  object,

  /// An array's opening/closing bracket, collapsed summary, or chevron.
  array,

  /// The row background, gutter, checkbox, or keyboard/action trigger.
  row,
}

/// An item shown in a row context menu.
///
/// Items render as [MenuItemButton]s. An item with [children] renders as a
/// cascading [SubmenuButton], and [JsonTreeContextMenuItem.divider] renders a
/// horizontal separator.
@immutable
final class JsonTreeContextMenuItem {
  /// Creates a menu item.
  ///
  /// [onSelected] is required for regular items; leave it out only when the
  /// item opens a submenu through [children].
  const JsonTreeContextMenuItem({
    required this.label,
    this.onSelected,
    this.icon,
    this.enabled = true,
    this.children = const [],
    this.shortcut,
    this.isDestructive = false,
  }) : isDivider = false,
       assert(
         onSelected != null || children.length > 0,
         'A menu item needs onSelected or children.',
       );

  /// Creates a horizontal separator.
  const JsonTreeContextMenuItem.divider()
    : label = '',
      onSelected = null,
      icon = null,
      enabled = false,
      children = const [],
      shortcut = null,
      isDestructive = false,
      isDivider = true;

  /// Text shown in the menu.
  final String label;

  /// Called when the item is selected.
  ///
  /// May be `null` for submenu parents and dividers.
  final VoidCallback? onSelected;

  /// Optional leading icon.
  final IconData? icon;

  /// Whether the item can be selected.
  final bool enabled;

  /// Nested items rendered as a cascading submenu when non-empty.
  final List<JsonTreeContextMenuItem> children;

  /// Optional keyboard shortcut hint shown at the trailing edge.
  final ShortcutActivator? shortcut;

  /// Whether the item uses the theme's error color for its icon and label.
  final bool isDestructive;

  /// Whether this item is a horizontal separator.
  final bool isDivider;
}

/// Builds a row context menu.
///
/// [defaultItems] are the items `JsonTree` would show for [node] without a
/// builder, including the editing section when the tree is editable.
/// Compose with them — for example `[...defaultItems, myItem]` or
/// `[myItem, ...defaultItems]` — instead of rebuilding the built-in menu.
/// Return `null` to use [defaultItems] as-is, or an empty list to suppress
/// the menu for this row.
typedef JsonTreeContextMenuBuilder = List<JsonTreeContextMenuItem>? Function(
  BuildContext context,
  JsonNode node,
  JsonTreeRowData data,
  List<JsonTreeContextMenuItem> defaultItems,
);
