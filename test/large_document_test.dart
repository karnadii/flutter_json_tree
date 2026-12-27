import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/code_perf_counters.dart';

Map<String, Object?> _users(int count) => {
  'users': [
    for (var i = 0; i < count; i++)
      {
        'id': i,
        'name': 'user $i',
        'tags': ['a', 'b'],
      },
  ],
};

void main() {
  group('replacing a whole value', () {
    test('keeps the nodes of what stays the same', () {
      final document = JsonDocument.fromValue(_users(50));
      final value = _users(50);
      ((value['users']! as List)[20] as Map)['name'] = 'changed';
      final result = document.applyEdit(
        JsonSetValueEdit(targetId: document.root!.id, value: value),
      );
      expect(result.applied, isTrue);
      expect(result.document.toJson(), value);

      final changed = document.nodeAtPath(['users', 20, 'name'])!;
      for (final node in document.nodes) {
        final now = result.document.nodeById(node.id)!;
        expect(now.path, node.path);
        // Only what the changed name is in differs.
        if (!changed.path.startsWith(node.path)) {
          expect(now, same(node), reason: node.path);
        }
      }
      // No ids are used up, so many replacements do not wear them out.
      expect(result.document.nextId, document.nextId);
    });

    test('gives new entries new ids and moves the others', () {
      final document = JsonDocument.fromValue(_users(3));
      final value = _users(3);
      (value['users']! as List).insert(1, {'id': 'new'});
      final next = document
          .applyEdit(
            JsonSetValueEdit(targetId: document.root!.id, value: value),
          )
          .document;
      expect(next.toJson(), value);
      expect(
        next.nodeById(document.nodeAtPath(['users', 2])!.id)!.path,
        r"$['users'][3]",
      );
      final ids = {for (final node in next.nodes) node.id};
      expect(ids, hasLength(next.length));
      for (final node in next.nodes) {
        expect(next.nodeById(node.id), same(node));
      }
    });
  });

  test('nodes are found by id after ids got sparse', () {
    var document = JsonDocument.fromValue(_users(2));
    final kept = document.nodeAtPath(['users', 0])!.id;
    for (var i = 0; i < 400; i++) {
      final users = document.nodeAtPath(['users'])!;
      final last = document.nodeAtPath(['users', 1])!;
      document = document
          .applyEdit(JsonRemoveEdit(targetId: last.id))
          .document
          .applyEdit(
            JsonInsertEdit(
              parentId: users.id,
              value: {
                'id': i,
                'tags': [1, 2, 3, 4],
              },
            ),
          )
          .document;
    }
    expect(document.nodeById(kept)!.path, r"$['users'][0]");
    expect(document.nodeById(const JsonNodeId(1 << 30)), isNull);
    for (final node in document.nodes) {
      expect(document.nodeById(node.id), same(node));
    }
  });

  group('a large draft in Code', () {
    late JsonDocumentController document;
    late JsonCodeSession session;

    Future<void> pump(WidgetTester tester) async {
      document = JsonDocumentController()..loadValue(_users(8000));
      session = JsonCodeSession(document: document);
      addTearDown(document.dispose);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonCode.controlled(
              document: document,
              session: session,
              readOnly: false,
            ),
          ),
        ),
      );
      await tester.showKeyboard(find.byKey(const ValueKey('jsonCodeField')));
      await tester.pump();
    }

    /// Types [text] after the first [after].
    Future<void> type(WidgetTester tester, String text, String after) async {
      final field = tester
          .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
          .controller!;
      final at = field.text.indexOf(after) + after.length;
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: field.text.replaceRange(at, at, text),
          selection: TextSelection.collapsed(offset: at + text.length),
        ),
      );
      await tester.pump();
    }

    /// Pauses long enough for the check, which runs in an isolate.
    Future<void> pause(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 450));
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (find.text('Checking JSON…').evaluate().isEmpty) return;
      }
    }

    testWidgets('is checked after a pause, not with every key', (tester) async {
      await pump(tester);
      expect(find.text('Valid JSON'), findsOne);
      JsonCodePerfCounters.reset();
      await type(tester, '7', '"id": ');
      await type(tester, ',', '"id": 70');
      expect(find.text('Checking JSON…'), findsOne);
      expect(session.isDiverged, isTrue);
      expect(JsonCodePerfCounters.syntaxDecodes, 0);

      await pause(tester);
      expect(find.textContaining('Extra comma before "name"'), findsOne);
      expect(JsonCodePerfCounters.syntaxDecodes, 0);
    });

    testWidgets('applies only what changed', (tester) async {
      await pump(tester);
      final before = document.document;
      await type(tester, '7', '"id": ');
      await pause(tester);
      expect(find.text('Valid JSON'), findsOne);
      expect(session.apply().succeeded, isTrue);
      await tester.pump();
      expect(session.isDiverged, isFalse);
      expect(find.text('Pending draft'), findsNothing);

      final after = document.document;
      expect(after.nodeAtPath(['users', 0, 'id'])!.value, 70);
      expect(
        after.nodeAtPath(['users', 1]),
        same(before.nodeAtPath(['users', 1])),
      );
      document.undo();
      await tester.pump();
      expect(find.text('Valid JSON'), findsOne);
      expect(session.isDiverged, isFalse);
    });

    testWidgets('is not a change when only the formatting differs', (
      tester,
    ) async {
      await pump(tester);
      final before = document.document;
      expect(session.minify().succeeded, isTrue);
      await tester.pump();
      expect(session.isDiverged, isFalse);
      final minified = session.draft!.text;

      await type(tester, ' ', '[');
      expect(session.isDiverged, isTrue);
      expect(session.apply().succeeded, isTrue);
      await tester.pump();
      expect(session.isDiverged, isFalse);
      expect(session.draft!.text, minified.replaceFirst('[', '[ '));
      expect(document.document, same(before));
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a broken one is refused with the reason', (tester) async {
      await pump(tester);
      await type(tester, 'x', '"id": ');
      expect(session.apply().succeeded, isFalse);
      await tester.pump();
      expect(find.textContaining('x0 needs double quotes'), findsWidgets);
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
