import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../core/text_boundaries.dart';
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
    this.shortcut,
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
      shortcut = null,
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
  ///
  /// Ignored when [shortcut] is a [MenuSerializableShortcut] (the framework
  /// renders the accelerator label itself).
  final String? shortcutHint;

  /// Keyboard shortcut rendered as the trailing accelerator label.
  final ShortcutActivator? shortcut;

  /// Nested items rendered as a cascading submenu when non-empty.
  final List<JsonEditorMenuItem> children;

  /// Whether this item is a horizontal separator.
  final bool isDivider;

  /// Returns a copy with [onInvoke] replaced (used to observe selection).
  JsonEditorMenuItem _withOnInvoke(VoidCallback? invoke) => JsonEditorMenuItem(
    label: label,
    onInvoke: invoke,
    icon: icon,
    enabled: enabled,
    destructive: destructive,
    selected: selected,
    shortcutHint: shortcutHint,
    shortcut: shortcut,
    children: children,
  );
}

/// Shared menu built on [MenuAnchor] and [MenuItemButton] with one item
/// height, padding, icon size, always-reserved leading slot, shortcut
/// hints, dividers, submenus, and destructive styling for every pane
/// (toolbar More menu, find-bar scope dropdowns, context and row menus,
/// target and value pickers).
///
/// The [childBuilder] receives the [MenuController] so the trigger (usually
/// a chrome button) can toggle the menu on press.
@internal
class JsonEditorMenuAnchor extends StatefulWidget {
  /// Creates a shared menu anchor.
  const JsonEditorMenuAnchor({
    super.key,
    this.items = const [],
    this.itemsBuilder,
    required this.childBuilder,
    this.controller,
    this.alignment = AlignmentDirectional.topStart,
    this.style,
    this.onClose,
    this.consumeOutsideTap = false,
    this.lazyItems = true,
  }) : assert(
         itemsBuilder == null || items.length == 0,
         'Supply either items or itemsBuilder, not both.',
       );

  /// Menu entries in display order.
  final List<JsonEditorMenuItem> items;

  /// Lazily constructs menu entries only while the menu is open.
  final List<JsonEditorMenuItem> Function(BuildContext context)? itemsBuilder;

  /// Builds the trigger widget with access to the menu [MenuController].
  final Widget Function(BuildContext context, MenuController controller)
  childBuilder;

  /// Optional external controller.
  final MenuController? controller;

  /// Alignment of the menu panel relative to the trigger.
  final AlignmentGeometry alignment;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Called when the menu closes (selection, Escape, or outside tap).
  final VoidCallback? onClose;

  /// Whether an outside tap is consumed by the menu instead of reaching
  /// the widget underneath.
  final bool consumeOutsideTap;

  /// Whether closed menus defer building [MenuAnchor.menuChildren] until opened.
  @internal
  final bool lazyItems;

  @override
  State<JsonEditorMenuAnchor> createState() => _JsonEditorMenuAnchorState();
}

class _JsonEditorMenuAnchorState extends State<JsonEditorMenuAnchor> {
  late MenuController _ownedController;
  bool _ownsController = false;
  bool _isOpen = false;
  bool _hasShortcuts = false;

  MenuController get _controller => widget.controller ?? _ownedController;

  static bool _containsShortcut(List<JsonEditorMenuItem> items) {
    for (final item in items) {
      if (item.shortcut != null) return true;
      if (item.children.isNotEmpty && _containsShortcut(item.children)) {
        return true;
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _ownedController = MenuController();
    _hasShortcuts =
        widget.itemsBuilder == null && _containsShortcut(widget.items);
  }

  @override
  void didUpdateWidget(covariant JsonEditorMenuAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _ownsController = widget.controller == null;
    }
    if (!identical(widget.items, oldWidget.items) ||
        widget.itemsBuilder != oldWidget.itemsBuilder) {
      _hasShortcuts =
          widget.itemsBuilder == null && _containsShortcut(widget.items);
    }
  }

  @override
  void dispose() {
    if (_ownsController) _controller.close();
    super.dispose();
  }

  void _handleOpen() {
    if (mounted && !_isOpen) setState(() => _isOpen = true);
  }

  void _handleClose() {
    widget.onClose?.call();
    if (!mounted || !_isOpen) return;
    // MenuAnchor closes before MenuItemButton invokes its post-frame
    // onPressed callback; wait two frames before tearing down menuChildren.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isOpen && !_controller.isOpen) {
          setState(() => _isOpen = false);
        }
      });
    });
  }

  MenuStyle _menuStyle(
    BuildContext context,
    JsonEditorStyle style, {
    required bool measureViewport,
    bool submenu = false,
  }) {
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final maxHeight = measureViewport
        ? MediaQuery.sizeOf(context).height - 32
        : 600.0;
    return MenuStyle(
      backgroundColor: WidgetStatePropertyAll(
        jsonEditorMenuSurface(context, style),
      ),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(3),
      shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: 0.28)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      ),
      minimumSize: const WidgetStatePropertyAll(Size.zero),
      maximumSize: WidgetStatePropertyAll(Size(360, maxHeight)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            style.metrics.borderRadius.clamp(0.0, 8.0),
          ),
          side: BorderSide(color: foreground.withValues(alpha: 0.14)),
        ),
      ),
      // A submenu opens beside its parent item, never on top of it, whatever
      // alignment the root menu uses.
      alignment: submenu ? AlignmentDirectional.topEnd : widget.alignment,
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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(
          height: 1,
          thickness: 1,
          color: foreground.withValues(alpha: 0.12),
        ),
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
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return baseColor.withValues(alpha: 0.12);
        }
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)) {
          return baseColor.withValues(alpha: 0.08);
        }
        return null;
      }),
      // A button text style replaces the theme's: keep the app's font.
      textStyle: WidgetStatePropertyAll(
        (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(
          fontSize: chrome.fontSize,
        ),
      ),
      minimumSize: WidgetStatePropertyAll(Size(160, chrome.menuItemHeight)),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: chrome.menuHorizontalPadding - 2),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            (chrome.buttonRadius - 1).clamp(3.0, 6.0),
          ),
        ),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    final leading = SizedBox(
      width: chrome.menuIconSize,
      height: chrome.menuIconSize,
      child: Center(
        child: item.selected
            ? Icon(style.icons.copied, size: chrome.menuIconSize)
            : item.icon != null
            ? Icon(item.icon, size: chrome.menuIconSize)
            : const SizedBox.shrink(),
      ),
    );
    // A serializable shortcut renders its own accelerator label; only fall
    // back to the manual hint text otherwise.
    final activator = item.shortcut is MenuSerializableShortcut
        ? item.shortcut as MenuSerializableShortcut
        : null;
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            drawableText(item.label),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (activator == null && item.shortcutHint != null) ...[
          const SizedBox(width: 24),
          Text(
            item.shortcutHint!,
            style: TextStyle(
              fontFamily: style.metrics.fontFamily,
              fontFamilyFallback: style.metrics.fontFamilyFallback,
              fontSize: chrome.secondaryFontSize,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: baseColor.withValues(alpha: item.enabled ? 0.58 : 0.38),
            ),
          ),
        ],
      ],
    );
    if (item.children.isNotEmpty) {
      return SubmenuButton(
        menuStyle: _menuStyle(
          context,
          style,
          measureViewport: _isOpen,
          submenu: true,
        ),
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
      shortcut: activator,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final buildItems = !widget.lazyItems || _isOpen || _hasShortcuts;
    final List<Widget> menuChildren;
    if (!buildItems) {
      menuChildren = const <Widget>[];
    } else {
      final chrome = JsonEditorChromeMetrics.from(style.metrics);
      final resolvedItems = widget.itemsBuilder != null
          ? widget.itemsBuilder!(context)
          : widget.items;
      menuChildren = [
        for (final item in resolvedItems)
          _itemWidget(context, item, style, chrome),
      ];
    }
    return MenuAnchor(
      controller: _controller,
      style: _menuStyle(context, style, measureViewport: _isOpen),
      consumeOutsideTap: widget.consumeOutsideTap,
      onOpen: _handleOpen,
      onClose: _handleClose,
      menuChildren: menuChildren,
      builder: (context, controller, child) =>
          widget.childBuilder(context, controller),
    );
  }
}

/// The background of menus and other lists that open over a pane.
@internal
Color jsonEditorMenuSurface(BuildContext context, JsonEditorStyle style) {
  final surface =
      style.palette.background ?? Theme.of(context).colorScheme.surface;
  return ThemeData.estimateBrightnessForColor(surface) == Brightness.dark
      ? Color.alphaBlend(Colors.white.withValues(alpha: 0.05), surface)
      : surface;
}

/// Shows a shared menu at a global [position] (its top-left corner) and
/// completes with the [JsonEditorMenuItem] the user invoked, or `null`
/// when the menu closes without a selection (Escape or an outside tap).
///
/// This is the positioned replacement for `showMenu`: the caller triggers
/// from a non-focusable widget (for example the inline editor's value
/// picker suffix), so opening the menu never steals focus through a
/// `PopupMenuButton`-style trigger; callers that must defer focus-loss
/// handling observe the returned future, exactly as they did with
/// `showMenu`'s route. Item [JsonEditorMenuItem.onInvoke] callbacks run
/// (in order) before the future completes.
@internal
Future<JsonEditorMenuItem?> showJsonEditorPositionedMenu(
  BuildContext context, {
  required Offset position,
  required List<JsonEditorMenuItem> items,
  JsonEditorStyle? style,
}) {
  if (items.isEmpty) return Future<JsonEditorMenuItem?>.value(null);
  final overlay = Overlay.of(context);
  final completer = Completer<JsonEditorMenuItem?>();
  final controller = MenuController();
  JsonEditorMenuItem? selected;
  late OverlayEntry entry;

  void complete() {
    if (completer.isCompleted) return;
    completer.complete(selected);
    WidgetsBinding.instance.addPostFrameCallback((_) => entry.remove());
  }

  // MenuAnchor closes first and invokes the pressed item in a post-frame
  // callback registered after onClose, so an onClose-driven completion
  // must wait one extra frame to observe the selection the wrapper
  // records. The wrapper itself completes as soon as it has run.
  void finishFromClose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => complete());
    });
  }

  final wrapped = [
    for (final item in items)
      if (item.isDivider || item.children.isNotEmpty)
        item
      else
        item._withOnInvoke(() {
          // The view that opened the menu can go away below it.
          if (context.mounted) {
            selected = item;
            item.onInvoke?.call();
          }
          WidgetsBinding.instance.addPostFrameCallback((_) => complete());
        }),
  ];
  entry = OverlayEntry(
    builder: (context) {
      final size = MediaQuery.sizeOf(context);
      final clampedLeft = position.dx.clamp(
        8.0,
        (size.width - 8.0).clamp(8.0, double.infinity),
      );
      final clampedTop = position.dy.clamp(
        8.0,
        (size.height - 8.0).clamp(8.0, double.infinity),
      );
      return Stack(
        children: [
          Positioned(
            left: clampedLeft,
            top: clampedTop,
            child: JsonEditorMenuAnchor(
              items: wrapped,
              controller: controller,
              style: style,
              consumeOutsideTap: true,
              lazyItems: false,
              onClose: finishFromClose,
              childBuilder: (context, controller) => const SizedBox.shrink(),
            ),
          ),
        ],
      );
    },
  );
  overlay.insert(entry);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!completer.isCompleted) controller.open();
  });
  return completer.future;
}
