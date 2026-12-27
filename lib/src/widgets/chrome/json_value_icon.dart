import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../theme/json_tree_style.dart';
import 'json_editor_button.dart';

/// [child], an icon in front of a value, as part of the row's text.
///
/// With [onTap] it is a button, with room for a finger around it on touch.
@internal
InlineSpan jsonValueIconSpan({
  required Key key,
  required String tooltip,
  required VoidCallback? onTap,
  required double iconWidth,
  required double rowHeight,
  required JsonEditorStyle style,
  required Widget child,
}) {
  final touch =
      onTap != null &&
      JsonEditorButtonSize.fromMetrics(style.metrics).metrics.tapInset > 0;
  Widget icon = child;
  if (onTap == null) {
    icon = KeyedSubtree(key: key, child: icon);
  } else {
    if (touch) {
      icon = SizedBox(
        width: iconWidth + 16,
        height: math.max(iconWidth, math.min(44, rowHeight - 4)),
        child: Center(child: icon),
      );
    }
    icon = MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: icon,
      ),
    );
  }
  if (tooltip.isNotEmpty) icon = Tooltip(message: tooltip, child: icon);
  return WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: Padding(
      padding: EdgeInsetsDirectional.only(end: touch ? 0 : 6),
      child: icon,
    ),
  );
}
