import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../theme/json_tree_style.dart';
import 'json_editor_button.dart';

/// Keeps a find bar from filling a low pane.
///
/// With find and replace open, a phone on its side has little left above its
/// keyboard. The bar then scrolls, so the match stays in sight.
@internal
class JsonPaneSearchBar extends StatelessWidget {
  /// Creates the frame around [child].
  const JsonPaneSearchBar({
    super.key,
    required this.paneHeight,
    required this.hasToolbar,
    required this.style,
    required this.child,
  });

  /// Height of the whole pane.
  final double paneHeight;

  /// Whether the pane has a toolbar above the bar.
  final bool hasToolbar;

  /// Resolved visual style.
  final JsonEditorStyle style;

  /// The find bar.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final row = JsonEditorButtonSize.forBar(
      context,
      style: style,
    ).metrics.tapExtent;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.max(row, paneHeight - (hasToolbar ? 2 : 1) * row),
      ),
      child: SingleChildScrollView(primary: false, child: child),
    );
  }
}
