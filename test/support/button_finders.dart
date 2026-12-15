import 'package:flutter_json_tree/src/widgets/chrome/json_editor_button.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds the bar button with [label] whether it currently renders its text
/// or is icon-only (touch sizes, narrow bars, or icon buttons).
Finder buttonLabeled(String label) => find.byWidgetPredicate(
  (widget) =>
      (widget is JsonEditorButton && widget.label == label) ||
      (widget is JsonEditorIconButton && widget.tooltip == label),
  description: 'JsonEditorButton or JsonEditorIconButton labeled "$label"',
);
