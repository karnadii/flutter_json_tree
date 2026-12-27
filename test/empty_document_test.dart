import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/button_finders.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(900, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

void _clipboard(String? text) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.getData') {
      return text == null ? null : {'text': text};
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

JsonDocumentController _emptyDocument() {
  final document = JsonDocumentController();
  addTearDown(document.dispose);
  return document;
}

void main() {
  group('setRoot', () {
    test('gives an empty document any value, and undo empties it', () {
      for (final value in [
        {
          'a': [1, null],
        },
        <Object?>[],
        'text',
        JsonNumber('1.10'),
        null,
      ]) {
        final controller = JsonDocumentController();
        final result = controller.setRoot(value);
        expect(result.applied, isTrue);
        expect(result.affectedNodeId, controller.document.root!.id);
        expect(controller.document.root!.path, r'$');
        expect(controller.toJson(exactNumbers: true), value);
        expect(controller.isDirty, isTrue);
        expect(controller.undo(), isTrue);
        expect(controller.document.root, isNull);
        expect(controller.encode(), '');
        expect(controller.redo(), isTrue);
        expect(controller.toJson(exactNumbers: true), value);
        controller.dispose();
      }
    });

    test('replaces a document and keeps the ids of what stays', () {
      final document = JsonDocument.fromValue({
        'a': {'x': 1},
        'b': 2,
      });
      final next = document.setRoot({
        'a': {'x': 1},
        'c': 3,
      }).document;
      expect(next.toJson(), {
        'a': {'x': 1},
        'c': 3,
      });
      expect(next.root!.id, document.root!.id);
      expect(
        next.nodeAtPath(['a', 'x'])!.id,
        document.nodeAtPath(['a', 'x'])!.id,
      );
    });

    test('respects validators, limits, and JSON', () {
      final empty = JsonDocument.empty();
      expect(
        empty
            .setRoot([
              [1],
            ], maxDepth: 1)
            .validation
            .code,
        JsonEditErrorCode.maxDepthExceeded,
      );
      expect(
        empty.setRoot([1, 2, 3], maxNodes: 3).validation.code,
        JsonEditErrorCode.maxNodesExceeded,
      );
      expect(
        empty.setRoot(double.nan).validation.code,
        JsonEditErrorCode.invalidValue,
      );
      JsonEdit? seen;
      final refused = empty.setRoot(
        1,
        validator: (document, edit) {
          seen = edit;
          return const JsonEditValidationResult.invalid('No');
        },
      );
      expect(refused.applied, isFalse);
      expect(refused.document.root, isNull);
      expect(seen, JsonSetRootEdit(1));
    });

    test('works as a step of a batch', () {
      final result = JsonDocument.empty().applyEdits([
        JsonSetRootEdit(const <String, Object?>{}),
      ]);
      expect(result.document.toJson(), <String, Object?>{});
    });

    test('edits have value semantics', () {
      final payload = <String, Object?>{'a': 1};
      final edit = JsonSetRootEdit(payload);
      payload['a'] = 2;
      expect(edit.value, {'a': 1});
      expect(edit, JsonSetRootEdit(const {'a': 1}));
      expect(edit.hashCode, JsonSetRootEdit(const {'a': 1}).hashCode);
      expect(edit, isNot(JsonSetRootEdit(const {'a': 2})));
      expect('$edit', contains('{a: 1}'));
    });
  });

  group('Tree', () {
    testWidgets('starts with an object or an array', (tester) async {
      for (final (label, value) in [
        ('New object', <String, Object?>{}),
        ('New array', <Object?>[]),
      ]) {
        final document = _emptyDocument();
        await _pump(
          tester,
          JsonTree.controlled(document: document, readOnly: false),
        );
        expect(find.text('No JSON data'), findsOneWidget);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(document.toJson(), value);
        expect(find.text('No JSON data'), findsNothing);
        await tester.tap(buttonLabeled('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('No JSON data'), findsOneWidget);
        await tester.tap(buttonLabeled('Redo'));
        await tester.pumpAndSettle();
        expect(document.toJson(), value);
      }
    });

    testWidgets('pastes JSON with the button or the keyboard', (tester) async {
      final document = _emptyDocument();
      await _pump(
        tester,
        JsonTree.controlled(document: document, readOnly: false),
      );
      _clipboard('not json');
      await tester.tap(find.text('Paste JSON'));
      await tester.pumpAndSettle();
      expect(document.document.root, isNull);
      expect(find.text('The clipboard has no valid JSON.'), findsOneWidget);

      _clipboard('{"id": 12345678901234567890}');
      await tester.tap(find.text('No JSON data'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(document.encode(), '{"id":12345678901234567890}');
    });

    testWidgets('says why a first value was refused', (tester) async {
      final document = JsonDocumentController(
        validator: (_, _) =>
            const JsonEditValidationResult.invalid('Start with an array.'),
      );
      addTearDown(document.dispose);
      JsonEditResult? rejected;
      await _pump(
        tester,
        JsonTree.controlled(
          document: document,
          readOnly: false,
          onEditRejected: (result) => rejected = result,
        ),
      );
      await tester.tap(find.text('New object'));
      await tester.pumpAndSettle();
      expect(find.text('Start with an array.'), findsOneWidget);
      expect(rejected!.edit, isA<JsonSetRootEdit>());
    });

    testWidgets('offers nothing without permission', (tester) async {
      for (final tree in [
        const JsonTree(),
        JsonTree(readOnly: false, canEdit: (_, _) => true),
        JsonTree(readOnly: false, emptyBuilder: (_) => const Text('Mine')),
      ]) {
        await _pump(tester, tree);
        expect(find.text('New object'), findsNothing);
      }
      expect(find.text('Mine'), findsOneWidget);
    });

    testWidgets('a permission gate decides about undoing the first value', (
      tester,
    ) async {
      final document = _emptyDocument()..setRoot(const {'a': 1});
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      var allow = false;
      await _pump(
        tester,
        JsonTree.controlled(
          document: document,
          session: session,
          readOnly: false,
          canEdit: (_, _) => allow,
        ),
      );
      expect(session.undo().succeeded, isFalse);
      allow = true;
      expect(session.undo().succeeded, isTrue);
      expect(document.document.root, isNull);
    });
  });

  group('Code', () {
    final field = find.byKey(const ValueKey('jsonCodeField'));

    testWidgets('types the first value', (tester) async {
      final document = _emptyDocument();
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonCode.controlled(
          document: document,
          session: session,
          readOnly: false,
        ),
      );
      expect(find.text('Type or paste JSON'), findsOneWidget);
      expect(find.text('No JSON data'), findsOneWidget);
      expect(session.isDiverged, isFalse);
      expect(session.apply().succeeded, isTrue);
      expect(session.format().succeeded, isTrue);
      expect(document.document.root, isNull);

      await tester.enterText(field, 'null');
      await tester.pumpAndSettle();
      expect(find.text('Type or paste JSON'), findsNothing);
      expect(session.isDiverged, isTrue);

      // Deleting everything again is no mistake and nothing to apply.
      await tester.enterText(field, ' ');
      await tester.pumpAndSettle();
      expect(find.text('No JSON data'), findsOneWidget);
      expect(session.isDiverged, isFalse);

      await tester.enterText(field, 'null');
      await tester.pumpAndSettle();
      expect(session.apply().succeeded, isTrue);
      expect(document.document.root!.kind, JsonNodeKind.nullValue);

      document.undo();
      await tester.pumpAndSettle();
      expect(session.draft!.text, '');
      expect(find.text('Type or paste JSON'), findsOneWidget);
      expect(session.isDiverged, isFalse);
    });

    testWidgets('no text is still a mistake in a document with a value', (
      tester,
    ) async {
      await _pump(tester, const JsonCode(data: {'a': 1}, readOnly: false));
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(find.textContaining('The text is empty'), findsOneWidget);
    });

    testWidgets('read-only shows that there is nothing', (tester) async {
      await _pump(tester, const JsonCode());
      expect(field, findsNothing);
      expect(find.text('No JSON data'), findsOneWidget);
    });
  });

  testWidgets('Table pastes rows and keeps history within reach', (
    tester,
  ) async {
    final document = _emptyDocument();
    await _pump(
      tester,
      JsonTable.controlled(document: document, readOnly: false),
    );
    expect(find.text('New object'), findsNothing);
    _clipboard('[{"name": "Ada"}]');
    await tester.tap(find.text('Paste JSON'));
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);
    await tester.tap(buttonLabeled('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Paste JSON'), findsOneWidget);
    await tester.tap(buttonLabeled('Redo'));
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);

    // The same for a document that stops being a table.
    document.setRoot(const {'a': 1});
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('jsonTableUnavailable')), findsOneWidget);
    await tester.tap(buttonLabeled('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);
  });

  testWidgets('source without text is an empty document, not an error', (
    tester,
  ) async {
    await _pump(
      tester,
      const JsonEditor.source(
        source: ' \n',
        readOnly: false,
        initialMode: JsonEditorMode.code,
      ),
    );
    expect(find.text('Type or paste JSON'), findsOneWidget);
    await tester.tap(find.text('Tree'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New array'));
    await tester.pumpAndSettle();
    expect(find.text('['), findsWidgets);
    await _pump(tester, const JsonEditor.source(source: '{'));
    expect(find.text('No JSON data'), findsNothing);
  });
}
