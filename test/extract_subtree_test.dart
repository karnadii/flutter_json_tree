// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('CORE-02 JsonDocument.extractSubtree', () {
    test('replaces the document with the subtree', () {
      final document = JsonDocument.fromValue({
        'user': {
          'name': 'a',
          'tags': ['x', 'y'],
        },
        'other': 1,
      });
      final user = document.nodeAtPath(['user'])!;
      final result = document.extractSubtree(user.id);
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"name":"a","tags":["x","y"]}');
      expect(result.document.root!.id, document.root!.id);
    });

    test('extracts primitives and arrays', () {
      final document = JsonDocument.fromValue({
        'n': 42,
        'arr': [1, 2],
      });
      expect(
        document
            .extractSubtree(document.nodeAtPath(['n'])!.id)
            .document
            .encode(),
        '42',
      );
      expect(
        document
            .extractSubtree(document.nodeAtPath(['arr'])!.id)
            .document
            .encode(),
        '[1,2]',
      );
    });

    test('rejects root and missing targets', () {
      final document = JsonDocument.fromValue({'a': 1});
      final rootResult = document.extractSubtree(document.root!.id);
      expect(rootResult.applied, isFalse);
      expect(rootResult.validation.code, JsonEditErrorCode.cannotExtractRoot);
      expect(rootResult.document.encode(), '{"a":1}');

      final missing = document.extractSubtree(const JsonNodeId(999));
      expect(missing.applied, isFalse);
      expect(missing.validation.code, JsonEditErrorCode.nodeNotFound);
    });

    test('rejects closing-bracket rows and synthetic chunk ids', () {
      final document = JsonDocument.fromValue({
        'a': [1, 2],
      });
      final closing = document.nodes.firstWhere((n) => n.isClosingBracket);
      final closingResult = document.extractSubtree(closing.id);
      expect(closingResult.applied, isFalse);
      expect(closingResult.validation.code, JsonEditErrorCode.invalidTarget);
      expect(closingResult.document, same(document));

      // Chunk rows use negative, document-independent ids, so they fail the
      // node lookup instead of resolving to a real node.
      final chunkResult = document.extractSubtree(const JsonNodeId(-7));
      expect(chunkResult.applied, isFalse);
      expect(chunkResult.validation.code, JsonEditErrorCode.nodeNotFound);
    });

    test('honours depth and node limits before mutating', () {
      final document = JsonDocument.fromValue({
        'deep': {
          'a': {
            'b': {'c': 1},
          },
        },
      });
      final deep = document.nodeAtPath(['deep'])!;
      final tooDeep = document.extractSubtree(deep.id, maxDepth: 1);
      expect(tooDeep.applied, isFalse);
      expect(tooDeep.validation.code, JsonEditErrorCode.maxDepthExceeded);
      expect(tooDeep.document, same(document));

      final tooMany = document.extractSubtree(deep.id, maxNodes: 1);
      expect(tooMany.applied, isFalse);
      expect(tooMany.validation.code, JsonEditErrorCode.maxNodesExceeded);
      expect(tooMany.document, same(document));
    });

    test('a rejecting validator runs once and preserves all state', () {
      final document = JsonDocument.fromValue({
        'a': {'b': 2},
        'c': 3,
      });
      final target = document.nodeAtPath(['a'])!;
      var calls = 0;
      JsonEdit? seenEdit;
      final result = document.extractSubtree(
        target.id,
        validator: (current, edit) {
          calls++;
          seenEdit = edit;
          expect(current, same(document));
          return const JsonEditValidationResult.invalid(
            'rejected by policy',
            code: JsonEditErrorCode.rejectedByValidator,
          );
        },
      );

      expect(calls, 1);
      expect(seenEdit, JsonExtractSubtreeEdit(targetId: target.id));
      expect(result.applied, isFalse);
      expect(result.edit, JsonExtractSubtreeEdit(targetId: target.id));
      expect(result.validation.message, 'rejected by policy');
      expect(result.validation.code, JsonEditErrorCode.rejectedByValidator);
      expect(result.validation.source, JsonEditValidationSource.validator);
      expect(result.document, same(document));
      expect(document.encode(), '{"a":{"b":2},"c":3}');
    });
  });

  group('CORE-02 JsonTreeSession.extractSubtree', () {
    test('is a single undo step', () {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'b': 2},
          'c': 3,
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final inner = controller.document.nodeAtPath(['a'])!;

      final result = document.extractSubtree(inner.id);
      expect(result.applied, isTrue);
      expect(document.undoCount, 1);
      expect(document.encode(), '{"b":2}');

      expect(document.undo(), isTrue);
      expect(document.encode(), '{"a":{"b":2},"c":3}');
      expect(document.redo(), isTrue);
      expect(document.encode(), '{"b":2}');
    });

    test('rejects extracting the root through the controller', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final result = document.extractSubtree(controller.document.root!.id);
      expect(result.applied, isFalse);
      expect(result.validation.code, JsonEditErrorCode.cannotExtractRoot);
      expect(document.undoCount, 0);
      expect(document.encode(), '{"a":1}');
    });

    test('a rejected extraction keeps revision, history and diagnostics', () {
      final document = JsonDocumentController()
        ..loadValue({
          'keep': {'x': 1},
        });
      addTearDown(document.dispose);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      document.schema = {
        'properties': {
          'keep': {'type': 'string'},
        },
      };
      final revision = document.contentRevision;
      final diagnostics = document.diagnostics;
      expect(diagnostics, isNotEmpty);
      final target = document.document.nodeAtPath(['keep'])!;

      var calls = 0;
      final result = document.extractSubtree(
        target.id,
        validator: (current, edit) {
          calls++;
          return const JsonEditValidationResult.invalid('policy');
        },
      );

      expect(calls, 1);
      expect(result.applied, isFalse);
      expect(result.edit, JsonExtractSubtreeEdit(targetId: target.id));
      expect(document.contentRevision, revision);
      expect(document.undoCount, 0);
      expect(document.diagnostics, same(diagnostics));
      expect(document.encode(), '{"keep":{"x":1}}');
    });
  });

  testWidgets('Extract as document in the context menu', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final document = JsonDocumentController()
      ..loadValue({
        'keep': {'x': 1},
        'drop': 2,
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final keepNode = document.document.nodes.firstWhere((n) => n.key == 'keep');
    final row = find.byKey(ValueKey(keepNode.id));
    await tester.tapAt(
      tester.getCenter(row),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Extract as document'), findsOneWidget);

    await tester.tap(find.text('Extract as document'));
    await tester.pumpAndSettle();
    expect(document.encode(), '{"x":1}');
    expect(document.undo(), isTrue);
    expect(document.encode(), '{"keep":{"x":1},"drop":2}');
  });
}
