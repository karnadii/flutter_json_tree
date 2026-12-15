import 'package:consumer_04/consumer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const source = '{"users":[{"name":"Ada","age":36},{"name":"Zoe","age":41}]}';

void main() {
  testWidgets('0.4 consumer: load, search, filter, query, edit, undo', (
    tester,
  ) async {
    final key = GlobalKey<Consumer04State>();
    await tester.pumpWidget(Consumer04(key: key, source: source));
    final state = key.currentState!;

    expect(state.searchNames('Zoe'), ['Ada', 'Zoe']);
    expect(state.controller.visibleMatchCount, greaterThan(0));
    expect(state.controller.filterToMatches, isTrue);

    final age = state.controller.queryFirstJsonPath(r'$.users[0].age')!;
    final edited = state.controller.document.nodeById(age.id)!;
    expect(state.controller.encodeNode(edited), '36');
    expect(state.controller.canUndo, isFalse);
    await tester.pumpAndSettle();
  });
}
