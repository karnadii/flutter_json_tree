// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

void main() {
  final document = JsonDocument.parse({
    'users': [
      {'id': 1, 'name': 'a'},
      {'id': 2, 'name': 'b'},
    ],
    'a.b': 10,
    '50': 'numeric key',
    'nested': {
      'deep': [true, null],
    },
  });

  group('JsonDocument.nodeAtPath', () {
    test('empty path returns the root', () {
      expect(document.nodeAtPath(const []), same(document.root));
    });

    test('walks object keys and array indices', () {
      expect(document.nodeAtPath(['users', 1, 'name'])?.value, 'b');
      expect(document.nodeAtPath(['users', 0, 'id'])?.value, 1);
      expect(document.nodeAtPath(['nested', 'deep', 0])?.value, isTrue);
      expect(document.nodeAtPath(['nested', 'deep', 1])?.value, isNull);
    });

    test('keys needing JSONPath escaping resolve as plain segments', () {
      expect(document.nodeAtPath(['a.b'])?.value, 10);
    });

    test('segment types are strict', () {
      // int never matches an object key, even a numeric one.
      expect(document.nodeAtPath([50]), isNull);
      expect(document.nodeAtPath(['50'])?.value, 'numeric key');
      // String never matches an array element.
      expect(document.nodeAtPath(['users', '0']), isNull);
    });

    test('missing segments return null', () {
      expect(document.nodeAtPath(['missing']), isNull);
      expect(document.nodeAtPath(['users', 2]), isNull);
      expect(document.nodeAtPath(['users', -1]), isNull);
      expect(document.nodeAtPath(['users', 0, 'id', 'deeper']), isNull);
    });

    test('unsupported segment types return null', () {
      expect(document.nodeAtPath([1.5]), isNull);
      expect(document.nodeAtPath([true]), isNull);
    });

    test('empty document returns null', () {
      expect(JsonDocument(const []).nodeAtPath(['a']), isNull);
      expect(JsonDocument(const []).nodeAtPath(const []), isNull);
    });
  });

  group('JsonTreeController path lookup', () {
    test('nodeAtPath delegates to the document', () {
      final controller = JsonTreeController()
        ..load({
          'x': [42],
        });
      addTearDown(controller.dispose);
      expect(controller.nodeAtPath(['x', 0])?.value, 42);
      expect(controller.nodeAtPath(['y']), isNull);
    });

    test('revealPath expands ancestors and makes node visible', () {
      final controller = JsonTreeController()
        ..load({
          'a': {
            'b': {'c': 7},
          },
        });
      addTearDown(controller.dispose);
      controller.collapseAll();

      final target = controller.document.nodeAtPath(['a', 'b', 'c'])!;
      expect(controller.visibleIndexOf(target), -1);

      expect(controller.revealPath(['a', 'b', 'c']), isTrue);
      expect(controller.visibleIndexOf(target), greaterThanOrEqualTo(0));
      expect(
        controller.isExpanded(controller.document.nodeAtPath(['a'])!),
        isTrue,
      );
    });

    test('revealPath returns false for unresolved paths', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      expect(controller.revealPath(['missing']), isFalse);
      expect(controller.revealPath(['a', 0]), isFalse);
    });
  });
}
