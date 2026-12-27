import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late JsonDocumentController document;

  setUp(() {
    document = JsonDocumentController()
      ..loadValue([
        for (var i = 0; i < 400; i++)
          {'id': i, 'name': i % 100 == 50 ? 'needle $i' : 'hay $i'},
      ]);
  });
  tearDown(() => document.dispose());

  final panes =
      <String, (JsonPaneSession Function(), Widget Function(JsonPaneSession))>{
        'Tree': (
          () => JsonTreeSession(document: document),
          (session) => JsonTree.controlled(
            document: document,
            session: session as JsonTreeSession,
          ),
        ),
        'Code': (
          () => JsonCodeSession(document: document),
          (session) => JsonCode.controlled(
            document: document,
            session: session as JsonCodeSession,
          ),
        ),
        'editable Code': (
          () => JsonCodeSession(document: document),
          (session) => JsonCode.controlled(
            document: document,
            session: session as JsonCodeSession,
            readOnly: false,
          ),
        ),
        'Table': (
          () => JsonTableSession(document: document),
          (session) => JsonTable.controlled(
            document: document,
            session: session as JsonTableSession,
          ),
        ),
      };

  for (final MapEntry(key: name, value: (create, build)) in panes.entries) {
    testWidgets('$name scrolls to matches of a search from outside', (
      tester,
    ) async {
      final session = create();
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: build(session))),
      );
      await tester.pumpAndSettle();
      Finder match(int i) =>
          find.textContaining('needle $i', findRichText: true);

      session.search('needle');
      await tester.pumpAndSettle();
      expect(match(50), findsWidgets);
      session.nextMatch();
      await tester.pumpAndSettle();
      expect(match(150), findsWidgets);
      expect(match(50), findsNothing);
      session
        ..previousMatch()
        ..previousMatch();
      await tester.pumpAndSettle();
      expect(match(350), findsWidgets);

      // The only match, after scrolling away from it.
      session.search('needle 250');
      await tester.pumpAndSettle();
      expect(match(250), findsWidgets);
      await tester.flingFrom(
        const Offset(300, 300),
        const Offset(0, 250),
        9000,
      );
      await tester.pumpAndSettle();
      expect(match(250), findsNothing);
      session.nextMatch();
      await tester.pumpAndSettle();
      expect(match(250), findsWidgets);
      (session as ChangeNotifier).dispose();
      await tester.pumpWidget(const SizedBox());
    });
  }
}
