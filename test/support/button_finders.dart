import 'package:flutter_json_tree/src/widgets/chrome/json_editor_button.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds the bar button with [label] whether it currently renders its text
/// or has collapsed to icon-only (touch sizes and narrow bars hide labels).
Finder buttonLabeled(String label) => find.byWidgetPredicate(
  (widget) => widget is JsonEditorButton && widget.label == label,
  description: 'JsonEditorButton labeled "$label"',
);
