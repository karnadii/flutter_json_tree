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
    final document = JsonDocument.fromValue({
      'shallow': 'a' * 40,
      'deep': deep,
    });
    final indentWidth = JsonEditorStyle.defaults.metrics.indentWidth;

    // The deepest leaf alone needs at least 61 indent columns.
    expect(_estimate(document), greaterThan(61 * indentWidth));
  });

  test('values past the cap skip exact measurement but stay over the cap', () {
    final document = JsonDocument.fromValue({'huge': 'a' * 200000});
    expect(_estimate(document, maxWidth: 1000), greaterThan(1000));
  });

  testWidgets('scalar edits reuse the widest estimate unless it can change', (
    tester,
  ) async {
    final controller = JsonDocumentController()
      ..loadValue({'short': 'a', 'long': 'b' * 80});
    addTearDown(controller.dispose);
    final session = JsonTreeSession(document: controller);
    addTearDown(session.dispose);

    Widget tree({JsonTreeFormat format = JsonTreeFormat.defaults}) =>
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 600,
              child: JsonTree.controlled(
                document: controller,
                session: session,
                options: JsonTreeOptions(
                  valueOverflow: JsonTreeValueOverflow.scroll,
                  format: format,
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(tree());
    await tester.pump();
    final state = tester.state(find.byType(JsonTree)) as dynamic;
    final initial = state.widestRowComputations as int;
    expect(initial, greaterThan(0));

    // The short row cannot become the widest: reuse the cached measurement.
    final short = controller.document.nodeAtPath(['short'])!;
    expect(controller.setValue(short.id, 'still short').applied, isTrue);
    await tester.pump();
    expect(state.widestRowComputations, initial);

    // Presentation inputs changed: recompute.
    await tester.pumpWidget(
      tree(format: const JsonTreeFormat(quoteKeys: true)),
    );
    await tester.pump();
    final afterFormat = state.widestRowComputations as int;
    expect(afterFormat, greaterThan(initial));

    // The edited row is the widest one: its winner may have changed.
    final long = controller.document.nodeAtPath(['long'])!;
    expect(controller.setValue(long.id, 'c' * 200).applied, isTrue);
    await tester.pump();
    final afterWinner = state.widestRowComputations as int;
    expect(afterWinner, greaterThan(afterFormat));

    // Two edits before the next layout. Looking only at the second change
    // would miss that the original winner shrank on the first edit.
    expect(controller.setValue(long.id, 'x').applied, isTrue);
    expect(controller.setValue(short.id, 'new winner').applied, isTrue);
    await tester.pump();
    expect(state.widestRowComputations as int, greaterThan(afterWinner));
  });
}
