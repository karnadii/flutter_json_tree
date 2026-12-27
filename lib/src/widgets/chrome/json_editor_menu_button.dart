import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../theme/json_tree_style.dart';
import '../../theme/json_tree_theme.dart';
import 'json_editor_button.dart';
import 'json_editor_menu.dart';

/// A [JsonEditorButton] that opens a shared [JsonEditorMenuAnchor] panel.
///
/// The trigger and the panel use the same radius, border, and accent fills.
/// A labeled trigger carries a trailing chevron and collapses to an
/// icon-only square at narrow widths (see [JsonEditorButtonLabelMode]); the
/// chevron is dropped with the label. While the panel is open the trigger
/// stays filled and reports `expanded` to assistive technology.
@internal
class JsonEditorMenuButton extends StatelessWidget {
  /// Creates a menu button.
  const JsonEditorMenuButton({
    super.key,
    this.label,
    this.icon,
    this.tooltip,
    this.items = const [],
    this.itemsBuilder,
    this.variant = JsonEditorButtonVariant.ghost,
    this.size,
    this.labelMode = JsonEditorButtonLabelMode.auto,
    this.collapseBelow = 520,
    this.showChevron = true,
    this.alignment = AlignmentDirectional.topStart,
    this.enabled = true,
    this.reserveLabels = const [],
    this.ellipsize = false,
    this.fill = false,
    this.controller,
    this.onClose,
    this.style,
  }) : assert(
         label != null || icon != null,
         'A menu button needs a label, an icon, or both.',
       ),
       assert(
         label != null || (tooltip != null && tooltip != ''),
         'A menu button without a label needs a tooltip.',
       );

  /// Visible label.
  final String? label;

  /// Leading icon, and the only glyph when icon-only.
  final IconData? icon;

  /// Tooltip and accessible name; defaults to [label].
  final String? tooltip;

  /// Menu entries.
  final List<JsonEditorMenuItem> items;

  /// Lazily built menu entries (see [JsonEditorMenuAnchor.itemsBuilder]).
  final List<JsonEditorMenuItem> Function(BuildContext context)? itemsBuilder;

  /// Visual variant of the trigger.
  final JsonEditorButtonVariant variant;

  /// Trigger size; `null` resolves with [JsonEditorButtonSize.forBar].
  final JsonEditorButtonSize? size;

  /// Whether the trigger shows its label.
  final JsonEditorButtonLabelMode labelMode;

  /// Available width under which [labelMode] `auto` drops the label.
  final double collapseBelow;

  /// Whether a labeled trigger shows a trailing chevron.
  final bool showChevron;

  /// Alignment of the panel relative to the trigger.
  final AlignmentGeometry alignment;

  /// Whether the trigger can be pressed.
  final bool enabled;

  /// Other labels the trigger can show; the widest sets its width.
  final List<String> reserveLabels;

  /// Whether a too-long label truncates with an ellipsis.
  final bool ellipsize;

  /// Whether the trigger looks like a select field (see
  /// [JsonEditorButton.fill]).
  final bool fill;

  /// Optional external menu controller.
  final MenuController? controller;

  /// Called when the panel closes.
  final VoidCallback? onClose;

  /// Style override.
  final JsonEditorStyle? style;

  @override
  Widget build(BuildContext context) {
    final resolved = JsonEditorTheme.resolve(context, style: style);
    return JsonEditorMenuAnchor(
      items: items,
      itemsBuilder: itemsBuilder,
      alignment: alignment,
      style: resolved,
      controller: controller,
      onClose: onClose,
      childBuilder: (context, menu) {
        return JsonEditorButton(
          label: label,
          icon: icon,
          trailingIcon: showChevron && label != null
              ? resolved.icons.expanded
              : null,
          tooltip: tooltip,
          variant: variant,
          size: size,
          labelMode: labelMode,
          collapseBelow: collapseBelow,
          expanded: menu.isOpen,
          reserveLabels: reserveLabels,
          ellipsize: ellipsize,
          fill: fill,
          style: resolved,
          onPressed: enabled
              ? () => menu.isOpen ? menu.close() : menu.open()
              : null,
        );
      },
    );
  }
}
