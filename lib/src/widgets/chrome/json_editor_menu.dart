import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../theme/chrome_metrics.dart';
import '../../theme/json_tree_style.dart';
import '../../theme/json_tree_theme.dart';

/// One entry of a shared editor menu rendered by [JsonEditorMenuAnchor].
@immutable
class JsonEditorMenuItem {
  /// Creates a menu item.
  const JsonEditorMenuItem({
    required this.label,
    this.onInvoke,
    this.icon,
    this.enabled = true,
    this.destructive = false,
    this.selected = false,
    this.shortcutHint,
    this.children = const [],
  }) : isDivider = false;

  /// Creates a horizontal separator.
  const JsonEditorMenuItem.divider()
    : label = '',
      onInvoke = null,
      icon = null,
      enabled = false,
      destructive = false,
      selected = false,
      shortcutHint = null,
      children = const [],
      isDivider = true;

  /// Visible label.
  final String label;

  /// Called when selected.
  final VoidCallback? onInvoke;

  /// Leading icon; the leading slot is reserved even when this is `null`.
  final IconData? icon;

  /// Whether the item can be selected.
  final bool enabled;

  /// Whether the item renders in the error color.
  final bool destructive;

  /// Whether the item is the current choice (check in the leading slot).
  final bool selected;

  /// Trailing shortcut hint text.
  final String? shortcutHint;

  /// Nested items rendered as a cascading submenu when non-empty.
  final List<JsonEditorMenuItem> children;

  /// Whether this item is a horizontal separator.
  final bool isDivider;
}

/// Shared menu built on [MenuAnchor] and [MenuItemButton] with one item
/// height, padding, icon size, reserved leading slot, and destructive
/// styling for every pane (toolbar More menu now; context, row, scope, and
/// picker menus migrate onto it next).
///
/// The [childBuilder] receives the [MenuController] so the trigger (usually
/// a chrome button) can toggle the menu on press.
@internal
class JsonEditorMenuAnchor extends StatefulWidget {
  /// Creates a shared menu anchor.
  const JsonEditorMenuAnchor({
    super.key,
    required this.items,
    required this.childBuilder,
    this.controller,
    this.alignment = AlignmentDirectional.topStart,
    this.style,
  });

  /// Menu entries in display order.
  final List<JsonEditorMenuItem> items;

  /// Builds the trigger widget with access to the menu [MenuController].
  final Widget Function(BuildContext context, MenuController controller)
  childBuilder;

  /// Optional external controller.
  final MenuController? controller;

  /// Alignment of the menu panel relative to the trigger.
  final AlignmentGeometry alignment;

  /// Visual style override.
  final JsonEditorStyle? style;

  @override
  State<JsonEditorMenuAnchor> createState() => _JsonEditorMenuAnchorState();
}

class _JsonEditorMenuAnchorState extends State<JsonEditorMenuAnchor> {
  late MenuController _ownedController;
  bool _ownsController = false;

  MenuController get _controller => widget.controller ?? _ownedController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _ownedController = MenuController();
  }

  @override
  void didUpdateWidget(covariant JsonEditorMenuAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _ownsController = widget.controller == null;
    }
  }

  @override
  void dispose() {
    if (_ownsController) _controller.close();
    super.dispose();
  }

  MenuStyle _menuStyle(BuildContext context, JsonEditorStyle style) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    return MenuStyle(
      backgroundColor: WidgetStatePropertyAll(
        style.palette.background ?? scheme.surface,
      ),
      elevation: const WidgetStatePropertyAll(2),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 4)),
      minimumSize: const WidgetStatePropertyAll(Size.zero),
      maximumSize: WidgetStatePropertyAll(
        Size(360, MediaQuery.sizeOf(context).height - 32),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style.metrics.borderRadius),
          side: BorderSide(color: foreground.withValues(alpha: 0.16)),
        ),
      ),
      alignment: widget.alignment,
    );
  }

  Widget _itemWidget(
    BuildContext context,
    JsonEditorMenuItem item,
    JsonEditorStyle style,
    JsonEditorChromeMetrics chrome,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    if (item.isDivider) {
      return Divider(
        height: 1,
        thickness: 1,
        color: foreground.withValues(alpha: 0.12),
      );
    }
    final errorColor = style.palette.error ?? scheme.error;
    final baseColor = item.destructive ? errorColor : foreground;
    final buttonStyle = ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return baseColor.withValues(alpha: 0.38);
        }
        return baseColor;
      }),
      iconColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return baseColor.withValues(alpha: 0.38);
        }
        return baseColor;
      }),
      textStyle: WidgetStatePropertyAll(TextStyle(fontSize: chrome.fontSize)),
      minimumSize: WidgetStatePropertyAll(Size(160, chrome.menuItemHeight)),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: chrome.menuHorizontalPadding),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    final leading = SizedBox(
      width: chrome.menuIconSize,
      height: chrome.menuIconSize,
      child: Center(
        child: item.selected
            ? Icon(Icons.check, size: chrome.menuIconSize, color: baseColor)
            : item.icon != null
            ? Icon(item.icon, size: chrome.menuIconSize, color: baseColor)
            : const SizedBox.shrink(),
      ),
    );
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (item.shortcutHint != null) ...[
          const SizedBox(width: 24),
          Text(
            item.shortcutHint!,
            style: TextStyle(
              fontSize: chrome.secondaryFontSize,
              color: baseColor.withValues(alpha: 0.6),
            ),
          ),
        ],
      ],
    );
    if (item.children.isNotEmpty) {
      return SubmenuButton(
        menuStyle: _menuStyle(context, style),
        alignmentOffset: const Offset(2, 0),
        style: buttonStyle,
        leadingIcon: leading,
        menuChildren: [
          for (final childItem in item.children)
            _itemWidget(context, childItem, style, chrome),
        ],
        child: child,
      );
    }
    return MenuItemButton(
      onPressed: item.enabled ? item.onInvoke : null,
      style: buttonStyle,
      leadingIcon: leading,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    return MenuAnchor(
      controller: _controller,
      style: _menuStyle(context, style),
      menuChildren: [
        for (final item in widget.items)
          _itemWidget(context, item, style, chrome),
      ],
      builder: (context, controller, child) =>
          widget.childBuilder(context, controller),
    );
  }
}
