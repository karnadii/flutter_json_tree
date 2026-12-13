import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree.dart'
    show estimateWidestRowWidth;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _estimate(JsonDocument document, {double maxWidth = double.infinity}) =>
    estimateWidestRowWidth(
      document: document,
      style: JsonEditorStyle.defaults,
      strings: JsonEditorStrings.defaults,
      textScaler: TextScaler.noScaling,
      textDirection: TextDirection.ltr,
      enableSelection: false,
      showRowActions: false,
      maxWidth: maxWidth,
    );

void main() {
  test('a deep short row can be wider than a shallow long row', () {
    Object? deep = 'x';
    for (var i = 0; i < 60; i++) {
      deep = {'k': deep};
    }
    final document = JsonDocument.parse({'shallow': 'a' * 40, 'deep': deep});
    final indentWidth = JsonEditorStyle.defaults.metrics.indentWidth;

    // The deepest leaf alone needs at least 61 indent columns.
    expect(_estimate(document), greaterThan(61 * indentWidth));
  });

  test('values past the cap skip exact measurement but stay over the cap', () {
    final document = JsonDocument.parse({'huge': 'a' * 200000});
    expect(_estimate(document, maxWidth: 1000), greaterThan(1000));
  });
}
