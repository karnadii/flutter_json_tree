// ignore_for_file: prefer_const_constructors
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/core/json_node.dart'
    show kMaxGuideMaskBits;

void main() {
  group('deep documents', () {
    test('15,000-level document parses and encodes without stack overflow', () {
      Object deep = 'DEPTH_15000';
      for (var i = 0; i < 15000; i++) {
        deep = [deep];
      }

      final document = JsonDocument.fromValue(deep, maxDepth: 20000);
      expect(document.depth, 15000);

      final encoded = document.encodeNode(document.root!);
      expect(encoded, contains('DEPTH_15000'));

      // dart:convert's decoder handles the flat output without recursion
      // overflow; walking the decoded value confirms the full depth survived.
      final decoded = jsonDecode(encoded);
      var value = decoded;
      var depth = 0;
      while (value is List) {
        expect(value, hasLength(1));
        value = value.single;
        depth++;
      }
      expect(depth, 15000);
      expect(value, 'DEPTH_15000');
    });

    test('alternating list/object nesting also round-trips', () {
      Object deep = 'marker';
      for (var i = 0; i < 200; i++) {
        deep = i.isEven ? [deep] : {'n': deep};
      }
      final document = JsonDocument.fromValue(deep, maxDepth: 400);
      final encoded = document.encodeNode(document.root!);
      final decoded = jsonDecode(encoded);

      var value = decoded;
      var depth = 0;
      while (value is List || value is Map) {
        if (value is List) {
          expect(value, hasLength(1));
          value = value.single;
        } else {
          expect(value, hasLength(1));
          value = value['n'];
        }
        depth++;
      }
      expect(depth, 200);
      expect(value, 'marker');
    });
  });

  group('non-finite numbers', () {
    test('a number beyond the range of a double keeps its source text', () {
      final document = JsonDocument.parse('1e999');
      expect(document.root!.value, double.infinity);
      expect(document.encodeNode(document.root!), '1e999');
    });

    test('non-finite Dart numbers encode as JSON null', () {
      for (final value in <num>[
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final document = JsonDocument.fromValue({'x': value});
        final encoded = document.encodeNode(document.root!);
        expect(encoded, '{"x":null}', reason: 'value: $value');
        expect(jsonDecode(encoded), {'x': null});
      }
    });

    test('finite numbers are still encoded normally', () {
      final document = JsonDocument.fromValue({'x': 1.5});
      expect(document.encodeNode(document.root!), '{"x":1.5}');
    });
  });

  group('node cap', () {
    test('nested openers and closing rows share the exact node budget', () {
      final input = {'payload': '{"values":[1]}', 'empty': <int>[]};
      JsonDocument parse(int limit) => JsonDocument.fromValue(
        input,
        parseNestedJsonStrings: true,
        maxNodes: limit,
        maxDepth: 3,
      );

      // Root, payload, values, 1, ], nested closer, empty, ], }.
      expect(() => parse(8), throwsFormatException);
      final document = parse(9);
      expect(document.depth, 3);
      expect(document.nodes, hasLength(9));
      expect(document.nodes[5].hasNestedJson, isTrue);
      for (var i = 0; i < document.length; i++) {
        final node = document.nodes[i];
        expect(node.id.index, i);
        expect(node.flatIndex, i);
        expect(document.nodeById(node.id), same(node));
        if (!node.isCollection) continue;
        final closer = document.nodes[node.subtreeEndIndex];
        expect(closer.isClosingBracket, isTrue);
        expect(closer.parentId, node.id);
        expect(closer.path, node.path);
      }
      expect(() => document.nodes.clear(), throwsUnsupportedError);
      expect(jsonDecode(document.encode()), input);
    });

    test('default cap constant is one million', () {
      expect(kMaxJsonNodes, 1000000);
    });

    test('maxNodes stops exponential DAG expansion', () {
      Object? shared = {'v': 1};
      for (var i = 0; i < 30; i++) {
        shared = {'x': shared, 'y': shared};
      }
      expect(
        () => JsonDocument.fromValue(shared, maxNodes: 1000),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('too many nodes'),
          ),
        ),
      );
      // The default cap (kMaxJsonNodes) must reject the same DAG without an
      // explicit maxNodes argument.
      expect(() => JsonDocument.fromValue(shared), throwsFormatException);
    });

    test('finite shared references still parse within the cap', () {
      final shared = {'v': 1};
      final document = JsonDocument.fromValue({'a': shared, 'b': shared});
      // root, a, v, "}", b, v, "}", "}"
      expect(document.length, 8);
      expect(document.encodeNode(document.root!), '{"a":{"v":1},"b":{"v":1}}');
    });
  });

  group('malformed subtree bounds terminate', () {
    test(
      'collection with subtreeEndIndex -1 terminates childrenOf and encode',
      () {
        final malformed = JsonNode(
          id: JsonNodeId(0),
          kind: JsonNodeKind.object,
          depth: 0,
          path: r'$',
          childCount: 0,
          subtreeEndIndex: -1,
        );
        final document = JsonDocument.fromNodes([malformed]);

        expect(document.childrenOf(malformed).toList(), isEmpty);
        expect(document.subtreeOf(malformed).toList(), [malformed]);
        expect(document.isWithinSubtree(malformed, malformed), isFalse);
        expect(document.encodeNode(malformed), '{}');
      },
    );

    test(
      'a malformed child collection does not rewind its parent traversal',
      () {
        final parent = JsonNode(
          id: JsonNodeId(0),
          kind: JsonNodeKind.object,
          depth: 0,
          path: r'$',
          childCount: 2,
          subtreeEndIndex: 3,
        );
        final badChild = JsonNode(
          id: JsonNodeId(1),
          key: 'arr',
          kind: JsonNodeKind.array,
          depth: 1,
          path: r"$['arr']",
          parentId: JsonNodeId(0),
          subtreeEndIndex: -1,
        );
        final tail = JsonNode(
          id: JsonNodeId(2),
          key: 'x',
          kind: JsonNodeKind.number,
          value: 7,
          depth: 1,
          path: r"$['x']",
          parentId: JsonNodeId(0),
        );
        final closing = JsonNode(
          id: JsonNodeId(3),
          kind: JsonNodeKind.closingBracket,
          depth: 0,
          path: r'$',
          parentId: JsonNodeId(0),
          closesObject: true,
        );
        final document = JsonDocument.fromNodes([
          parent,
          badChild,
          tail,
          closing,
        ]);

        expect(document.childrenOf(parent).map((node) => node.id.index), [
          1,
          2,
        ]);
        expect(document.encodeNode(parent), '{"arr":[],"x":7}');
      },
    );
  });

  group('depth', () {
    test('depth is zero for empty documents and roots', () {
      expect(JsonDocument.empty().depth, 0);
      expect(JsonDocument.fromValue(null).depth, 0);
      expect(JsonDocument.fromValue(1).depth, 0);
    });

    test('depth matches the deepest node', () {
      final document = JsonDocument.fromValue({
        'a': {
          'b': [1],
        },
      });
      expect(document.depth, 3);
      expect(
        document.nodes
            .map((node) => node.depth)
            .reduce((a, b) => a > b ? a : b),
        document.depth,
      );
    });
  });

  group('guide mask cap', () {
    test('constant caps the mask at 30 bits', () {
      expect(kMaxGuideMaskBits, 30);
    });

    test('a sibling at depth 33 never wraps into a low guide column', () {
      Object nested(int depth) {
        if (depth == 32) {
          return {
            'a': {'deep': 0},
            'b': 0,
          };
        }
        return {'n': nested(depth + 1)};
      }

      final document = JsonDocument.fromValue(nested(0));
      final sibling = document.nodes.firstWhere((node) => node.key == 'a');
      expect(sibling.depth, 33);
      expect(sibling.hasNextSibling, isTrue);
      // Only the (unrepresentable) bit 32 would be set; it must be dropped
      // instead of wrapping to bit 0 on dart2js.
      expect(sibling.ancestorGuideMask, 0);
      expect(sibling.guideContinuesAt(0), isFalse);
      expect(sibling.guideContinuesAt(1), isFalse);
      expect(sibling.guideContinuesAt(30), isFalse);
      expect(sibling.guideContinuesAt(62), isFalse);

      final deep = document.nodes.firstWhere((node) => node.key == 'deep');
      expect(deep.depth, 34);
      expect(deep.guideContinuesAt(0), isFalse);
    });

    test('shallow sibling bits are still tracked', () {
      final document = JsonDocument.fromValue({
        'a': {'x': 1},
        'b': 2,
      });
      final nested = document.nodes.firstWhere((node) => node.key == 'x');
      expect(nested.guideContinuesAt(0), isTrue);
      expect(nested.guideContinuesAt(1), isFalse);
    });
  });

  group('encoder contracts', () {
    test('circular references use the sentinel', () {
      final map = <String, Object?>{};
      map['self'] = map;
      final document = JsonDocument.fromValue(map);
      expect(
        document.encodeNode(document.root!),
        '{"self":"[Circular Reference]"}',
      );
    });

    test('closing brackets are rejected', () {
      final document = JsonDocument.fromValue({
        'a': [1],
      });
      expect(
        () => document.encodeNode(document.nodes.last),
        throwsArgumentError,
      );
      expect(
        () => document.encodeSelection([document.nodes.last]),
        throwsArgumentError,
      );

      final numbers = document.nodes
          .where((node) => node.kind == JsonNodeKind.number)
          .toList();
      expect(
        () => document.encodeSelection([numbers.single, document.nodes.last]),
        throwsArgumentError,
      );
    });

    test('selections still encode as arrays', () {
      final document = JsonDocument.fromValue({'a': 1, 'b': 2});
      final numbers = document.nodes
          .where((node) => node.kind == JsonNodeKind.number)
          .toList();
      expect(document.encodeSelection(const []), '[]');
      expect(document.encodeSelection(numbers), '[1,2]');
    });
  });

  group('parse source vs decoded values', () {
    test('parse treats its argument as encoded JSON', () {
      expect(JsonDocument.parse('false').root!.value, false);
      expect(JsonDocument.parse('"false"').root!.value, 'false');
      expect(JsonDocument.parse('123').root!.value, 123);
      expect(JsonDocument.parse('{}').root!.isObject, isTrue);
      expect(JsonDocument.parse('""').root!.value, '');
      expect(JsonDocument.parse('null').root!.kind, JsonNodeKind.nullValue);
      expect(() => JsonDocument.parse('{bad json'), throwsFormatException);
      expect(() => JsonDocument.parse(''), throwsFormatException);
    });

    test('CORE-01 fromValue treats strings as data, never as JSON text', () {
      for (final text in ['false', 'null', '123', '{}', '']) {
        final document = JsonDocument.fromValue(text);
        expect(document.root!.kind, JsonNodeKind.string, reason: text);
        expect(document.root!.value, text);
        expect(document.encodeNode(document.root!), jsonEncode(text));
      }
      expect(JsonDocument.fromValue(null).root!.kind, JsonNodeKind.nullValue);
      expect(JsonDocument.fromValue(false).root!.value, false);
    });

    test('CORE-01 an empty document has no root while JSON null has one', () {
      final empty = JsonDocument.empty();
      expect(empty.root, isNull);
      expect(empty.nodes, isEmpty);
      expect(empty.length, 0);
      final nullRoot = JsonDocument.fromValue(null);
      expect(nullRoot.root, isNotNull);
      expect(nullRoot.nodes, hasLength(1));
    });

    test('source and value entry points agree on the same JSON', () {
      const source = '{"a":[1,true,null,"x"]}';
      final parsed = JsonDocument.parse(source);
      final wrapped = JsonDocument.fromValue(jsonDecode(source));
      expect(
        parsed.encodeNode(parsed.root!),
        wrapped.encodeNode(wrapped.root!),
      );
      expect(parsed.length, wrapped.length);
      expect(
        [for (final node in parsed.nodes) node.path],
        [for (final node in wrapped.nodes) node.path],
      );
    });
  });
}
