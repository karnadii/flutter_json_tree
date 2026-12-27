import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The example of RFC 6901.
  final document = JsonDocument.fromValue({
    'foo': ['bar', 'baz'],
    '': 0,
    'a/b': 1,
    'c%d': 2,
    'e^f': 3,
    'g|h': 4,
    r'i\j': 5,
    'k"l': 6,
    ' ': 7,
    'm~n': 8,
    '10': {r'$defs': 'ä/€'},
  });

  test('reads and writes the pointers of RFC 6901', () {
    const pointers = {
      '/foo/0': ('#/foo/0', 'bar'),
      '/': ('#/', 0),
      '/a~1b': ('#/a~1b', 1),
      '/c%d': ('#/c%25d', 2),
      '/e^f': ('#/e%5Ef', 3),
      '/g|h': ('#/g%7Ch', 4),
      r'/i\j': ('#/i%5Cj', 5),
      '/k"l': ('#/k%22l', 6),
      '/ ': ('#/%20', 7),
      '/m~0n': ('#/m~0n', 8),
      r'/10/$defs': (r'#/10/$defs', 'ä/€'),
    };
    for (final MapEntry(key: pointer, value: (fragment, value))
        in pointers.entries) {
      final node = document.nodeAtPointer(pointer)!;
      expect(node.value, value, reason: pointer);
      expect(document.nodeAtPointer(fragment), same(node), reason: fragment);
      expect(
        document.formatPath(node, format: JsonPathFormat.jsonPointer),
        pointer,
      );
      expect(
        document.formatPath(node, format: JsonPathFormat.jsonPointerFragment),
        fragment,
      );
    }
  });

  test('the root is an empty pointer', () {
    final root = document.root!;
    expect(document.nodeAtPointer(''), same(root));
    expect(document.nodeAtPointer('#'), same(root));
    expect(document.formatPath(root, format: JsonPathFormat.jsonPointer), '');
    expect(
      document.formatPath(root, format: JsonPathFormat.jsonPointerFragment),
      '#',
    );
    expect(JsonDocument.empty().nodeAtPointer(''), isNull);
  });

  test('pointers that name nothing', () {
    for (final pointer in [
      'foo', '#foo', '/foo/2', '/foo/-', '/foo/01', '/foo/-1', '/foo/0/x', //
      '/x',
      '/m~n',
      '/m~2',
      '#/%',
      '#/%FF',
      '/foo/bar',
      '/foo/99999999999999999999',
    ]) {
      expect(document.nodeAtPointer(pointer), isNull, reason: pointer);
    }
  });

  test('an escaped tilde is no slash', () {
    final document = JsonDocument.fromValue({'~1': 'x', '/': 'y'});
    expect(document.nodeAtPointer('/~01')!.value, 'x');
    expect(document.nodeAtPointer('/~1')!.value, 'y');
    expect(
      document.formatPath(
        document.nodeAtPath(['~1'])!,
        format: JsonPathFormat.jsonPointer,
      ),
      '/~01',
    );
  });

  test('every key comes back', () {
    const keys = ['é', '😀', '%41', '#', '?', '&=+', 'a b', '~0', '"', '<>'];
    final document = JsonDocument.fromValue({
      for (final key in keys) key: [key],
    });
    for (final format in [
      JsonPathFormat.jsonPointer,
      JsonPathFormat.jsonPointerFragment,
    ]) {
      for (final key in keys) {
        final node = document.nodeAtPath([key, 0])!;
        final pointer = document.formatPath(node, format: format);
        expect(document.nodeAtPointer(pointer), same(node), reason: pointer);
        if (format == JsonPathFormat.jsonPointerFragment) {
          expect(Uri.parse(pointer).toString(), pointer);
        }
      }
    }
  });

  test('a schema reference can be percent-encoded', () {
    final diagnostics = validateJsonSchema(
      JsonDocument.fromValue({'age': 'x'}),
      {
        r'$defs': {
          'whole number': {'type': 'integer'},
        },
        'properties': {
          'age': {r'$ref': r'#/$defs/whole%20number'},
        },
      },
    );
    expect(diagnostics.single.path, r"$['age']");
    expect(diagnostics.single.severity, JsonSchemaDiagnosticSeverity.error);
  });
}
