// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';

void main() {
  group('JsonDocument.transformJsonPath', () {
    test('transforms every match value atomically', () {
      final document = JsonDocument.fromValue({
        'users': [
          {'age': 1},
          {'age': 2},
        ],
      });
      final result = document.transformJsonPath(
        r'$.users[*].age',
        (value) => (value as num) + 10,
      );
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"users":[{"age":11},{"age":12}]}');
    });

    test('outermost match wins over nested matches', () {
      final document = JsonDocument.fromValue({
        'a': {'a': 5},
      });
      final result = document.transformJsonPath(r'$..a', (_) => 99);
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"a":99}');
    });

    test('transform receives subtree values for collections', () {
      final document = JsonDocument.fromValue({
        'items': [
          [1, 2],
          [3],
        ],
      });
      Object? seen;
      final result = document.transformJsonPath(r'$.items[*]', (value) {
        seen = value;
        return [...(value as List), 0];
      });
      expect(result.applied, isTrue);
      expect(seen, [3]);
      expect(result.document.encode(), '{"items":[[1,2,0],[3,0]]}');
    });

    test('no matches is an applied no-op', () {
      final document = JsonDocument.fromValue({'a': 1});
      final result = document.transformJsonPath(r'$.missing', (_) => 0);
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"a":1}');
    });

    test('non-JSON-compatible results reject the whole batch', () {
      final document = JsonDocument.fromValue([1, 2]);
      final result = document.transformJsonPath(r'$[*]', (_) => Object());
      expect(result.applied, isFalse);
      expect(result.document.encode(), '[1,2]');
    });

    test('malformed expressions throw', () {
      final document = JsonDocument.fromValue({'a': 1});
      expect(
        () => document.transformJsonPath(r'$[', (_) => 0),
        throwsFormatException,
      );
    });
  });

  group('JsonDocument.filterJsonPath', () {
    test('prunes to matched paths, keeping matched subtrees whole', () {
      final document = JsonDocument.fromValue({
        'keep': {'x': 1, 'y': 2},
        'drop': 3,
      });
      final result = document.filterJsonPath(r'$.keep.x');
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"keep":{"x":1}}');
    });

    test('filters array elements by index', () {
      final document = JsonDocument.fromValue([1, 2, 3]);
      final result = document.filterJsonPath(r'$[0]');
      expect(result.document.encode(), '[1]');
    });

    test('recursive matches anywhere prune their siblings only', () {
      final document = JsonDocument.fromValue({
        'a': {'x': 1, 'z': 9},
        'b': {'x': 2},
        'c': 3,
      });
      final result = document.filterJsonPath(r'$..x');
      expect(result.document.encode(), '{"a":{"x":1},"b":{"x":2}}');
    });

    test('matching the root keeps everything', () {
      final document = JsonDocument.fromValue({'a': 1});
      final result = document.filterJsonPath(r'$');
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"a":1}');
    });

    test('no matches leaves the document unchanged', () {
      final document = JsonDocument.fromValue({'a': 1});
      final result = document.filterJsonPath(r'$.missing');
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"a":1}');
    });
  });

  group('controller JSONPath operations', () {
    test('transform is a single undo step', () {
      final document = JsonDocumentController()
        ..loadValue({
          'users': [
            {'age': 1},
            {'age': 2},
          ],
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final result = document.transformJsonPath(
        r'$.users[*].age',
        (value) => (value as num) * 10,
      );
      expect(result.applied, isTrue);
      expect(document.undoCount, 1);
      expect(document.encode(), '{"users":[{"age":10},{"age":20}]}');
      expect(document.undo(), isTrue);
      expect(document.encode(), '{"users":[{"age":1},{"age":2}]}');
    });

    test('filter is a single undo step; no-match records no history', () {
      final document = JsonDocumentController()
        ..loadValue({'keep': 1, 'drop': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      final noop = document.filterJsonPath(r'$.missing');
      expect(noop.applied, isTrue);
      expect(document.undoCount, 0);

      final result = document.filterJsonPath(r'$.keep');
      expect(result.applied, isTrue);
      expect(document.undoCount, 1);
      expect(document.encode(), '{"keep":1}');
      expect(document.undo(), isTrue);
      expect(document.encode(), '{"keep":1,"drop":2}');
    });

    test('transform with no matches records no history', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final result = document.transformJsonPath(r'$.missing', (_) => 0);
      expect(result.applied, isTrue);
      expect(document.undoCount, 0);
    });
  });
}
