// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('JsonDocument.extractSubtree', () {
    test('replaces the document with the subtree', () {
      final document = JsonDocument.parse({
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
      final document = JsonDocument.parse({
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
      final document = JsonDocument.parse({'a': 1});
      final rootResult = document.extractSubtree(document.root!.id);
      expect(rootResult.applied, isFalse);
      expect(rootResult.validation.code, JsonEditErrorCode.cannotExtractRoot);
      expect(rootResult.document.encode(), '{"a":1}');

      final missing = document.extractSubtree(const JsonNodeId(999));
      expect(missing.applied, isFalse);
      expect(missing.validation.code, JsonEditErrorCode.nodeNotFound);
    });
  });

  group('JsonTreeController.extractSubtree', () {
    test('is a single undo step', () {
      final controller = JsonTreeController()
        ..load({
          'a': {'b': 2},
          'c': 3,
        });
      addTearDown(controller.dispose);
      final inner = controller.document.nodeAtPath(['a'])!;

      final result = controller.extractSubtree(inner.id);
      expect(result.applied, isTrue);
      expect(controller.undoCount, 1);
      expect(controller.encode(), '{"b":2}');

      expect(controller.undo(), isTrue);
      expect(controller.encode(), '{"a":{"b":2},"c":3}');
      expect(controller.redo(), isTrue);
      expect(controller.encode(), '{"b":2}');
    });

    test('rejects extracting the root through the controller', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final result = controller.extractSubtree(controller.document.root!.id);
      expect(result.applied, isFalse);
      expect(result.validation.code, JsonEditErrorCode.cannotExtractRoot);
      expect(controller.undoCount, 0);
      expect(controller.encode(), '{"a":1}');
    });
  });

  testWidgets('Extract as document in the context menu', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = JsonTreeController()
      ..load({
        'keep': {'x': 1},
        'drop': 2,
      });
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonTree.controlled(controller: controller, readOnly: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.textContaining('keep :');
    await tester.tapAt(
      tester.getCenter(row),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Extract as document'), findsOneWidget);

    await tester.tap(find.text('Extract as document'));
    await tester.pumpAndSettle();
    expect(controller.encode(), '{"x":1}');
    expect(controller.undo(), isTrue);
    expect(controller.encode(), '{"keep":{"x":1},"drop":2}');
  });
}
