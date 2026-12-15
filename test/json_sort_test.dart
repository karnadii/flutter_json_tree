// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

List<String> _childKeys(JsonDocument document, JsonNode parent) => [
  for (final child in document.childrenOf(parent)) child.key ?? '?',
];

List<Object?> _childValues(JsonDocument document, JsonNode parent) => [
  for (final child in document.childrenOf(parent))
    child.isCollection ? document.encodeNode(child) : child.value,
];

void main() {
  group('JsonDocument.sortChildren', () {
    test('sorts object keys ascending and descending, preserving ids', () {
      final document = JsonDocument.fromValue({'b': 2, 'a': 1, 'c': 3});
      final root = document.root!;
      final idOfB = document.nodeAtPath(['b'])!.id;

      final ascending = document.sortChildren(root.id);
      expect(ascending.applied, isTrue);
      expect(_childKeys(ascending.document, ascending.document.root!), [
        'a',
        'b',
        'c',
      ]);
      expect(ascending.document.nodeAtPath(['b'])!.id, idOfB);
      expect(ascending.document.encode(), '{"a":1,"b":2,"c":3}');

      final descending = document.sortChildren(root.id, descending: true);
      expect(_childKeys(descending.document, descending.document.root!), [
        'c',
        'b',
        'a',
      ]);
    });

    test('sorts arrays by value with canonical JSON ordering', () {
      final document = JsonDocument.fromValue({
        'items': [
          3,
          'a',
          null,
          true,
          1,
          false,
          [1],
          {'x': 1},
        ],
      });
      final items = document.nodeAtPath(['items'])!;
      final result = document.sortChildren(
        items.id,
        mode: JsonSortMode.byValues,
      );
      expect(result.applied, isTrue);
      final sorted = result.document.nodeAtPath(['items'])!;
      expect(_childValues(result.document, sorted), [
        null,
        false,
        true,
        1,
        3,
        'a',
        '[1]',
        '{"x":1}',
      ]);

      final reversed = document.sortChildren(
        items.id,
        mode: JsonSortMode.byValues,
        descending: true,
      );
      final sortedDesc = reversed.document.nodeAtPath(['items'])!;
      expect(_childValues(reversed.document, sortedDesc), [
        '{"x":1}',
        '[1]',
        'a',
        3,
        1,
        true,
        false,
        null,
      ]);
    });

    test('sorts objects by values, stably for equal values', () {
      final document = JsonDocument.fromValue({'b': 1, 'a': 1, 'c': 0});
      final result = document.sortChildren(
        document.root!.id,
        mode: JsonSortMode.byValues,
      );
      // c (0) first; b before a because equal values keep original order.
      expect(_childKeys(result.document, result.document.root!), [
        'c',
        'b',
        'a',
      ]);
    });

    test('compares nested arrays and objects element-wise', () {
      final document = JsonDocument.fromValue([
        [2],
        [1, 9],
        [1, 2],
        {'b': 1},
        {'a': 2},
        {'a': 1},
      ]);
      final result = document.sortChildren(
        document.root!.id,
        mode: JsonSortMode.byValues,
      );
      expect(_childValues(result.document, result.document.root!), [
        '[1,2]',
        '[1,9]',
        '[2]',
        '{"a":1}',
        '{"a":2}',
        '{"b":1}',
      ]);
    });

    test('rejects invalid targets', () {
      final document = JsonDocument.fromValue({
        'n': 1,
        'arr': [2, 1],
      });
      final primitive = document.nodeAtPath(['n'])!;
      expect(document.sortChildren(primitive.id).applied, isFalse);
      expect(
        document.sortChildren(primitive.id).validation.code,
        JsonEditErrorCode.invalidTarget,
      );
      final array = document.nodeAtPath(['arr'])!;
      expect(document.sortChildren(array.id).applied, isFalse);
      expect(document.sortChildren(const JsonNodeId(999)).applied, isFalse);
      expect(
        document.sortChildren(const JsonNodeId(999)).validation.code,
        JsonEditErrorCode.nodeNotFound,
      );
    });

    test('already-sorted and single-child collections still apply', () {
      final document = JsonDocument.fromValue({'a': 1, 'b': 2});
      final result = document.sortChildren(document.root!.id);
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"a":1,"b":2}');
    });
  });

  group('JsonTreeSession.sortChildren', () {
    test('sort is a single undo step', () {
      final document = JsonDocumentController()
        ..loadValue({'b': 2, 'a': 1, 'c': 3});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      final result = document.sortChildren(controller.document.root!.id);
      expect(result.applied, isTrue);
      expect(document.undoCount, 1);
      expect(document.encode(), '{"a":1,"b":2,"c":3}');

      expect(document.undo(), isTrue);
      expect(document.encode(), '{"b":2,"a":1,"c":3}');
      expect(document.redo(), isTrue);
      expect(document.encode(), '{"a":1,"b":2,"c":3}');
    });
  });

  testWidgets('Sort submenu in the context menu sorts children', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final document = JsonDocumentController()
      ..loadValue({
        'obj': {'b': 2, 'a': 1},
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

    final row = find.textContaining('obj :');
    await tester.tapAt(
      tester.getCenter(row),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keys ascending'));
    await tester.pumpAndSettle();

    expect(document.encode(), '{"obj":{"a":1,"b":2}}');
  });
}
