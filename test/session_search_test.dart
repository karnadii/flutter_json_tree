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

  group('scrolls to a match in a closed part below the screen:', () {
    late JsonDocumentController folded;
    setUp(() {
      folded = JsonDocumentController()
        ..loadValue({
          'top': [for (var i = 0; i < 60; i++) 'first $i'],
          'big': [for (var i = 0; i < 900; i++) 'item $i'],
        });
    });
    tearDown(() => folded.dispose());

    Future<void> check(
      WidgetTester tester,
      JsonPaneSession session,
      Widget pane,
    ) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: pane)));
      await tester.pumpAndSettle();
      session.search('item 850');
      await tester.pumpAndSettle();
      expect(session.searchMatchCount, 1);
      expect(
        find.textContaining('item 850', findRichText: true),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    }

    for (final chunkSize in [null, 100]) {
      testWidgets('Tree, chunkSize $chunkSize', (tester) async {
        final session = JsonTreeSession(document: folded, chunkSize: chunkSize);
        addTearDown(session.dispose);
        session.setExpanded(folded.document.nodeAtPath(['big'])!, false);
        await check(
          tester,
          session,
          JsonTree.controlled(
            document: folded,
            session: session,
            options: JsonTreeOptions(chunkSize: chunkSize),
          ),
        );
      });
    }

    for (final readOnly in [true, false]) {
      testWidgets('Code, readOnly $readOnly', (tester) async {
        final session = JsonCodeSession(document: folded);
        addTearDown(session.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: JsonCode.controlled(
                document: folded,
                session: session,
                readOnly: readOnly,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        session.collapseAll();
        await tester.pumpAndSettle();
        // Opens the first part again, which fills the screen.
        session.search('first 3');
        await tester.pumpAndSettle();
        await check(
          tester,
          session,
          JsonCode.controlled(
            document: folded,
            session: session,
            readOnly: readOnly,
          ),
        );
      });
    }
  });
}
