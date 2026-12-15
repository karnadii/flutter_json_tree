// ignore_for_file: prefer_const_constructors, prefer_single_quotes
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/core/search_matcher.dart';

void main() {
  group('JsonNode / JsonDocument', () {
    test('node ids are flat indices and lookup is O(1)', () {
      final document = JsonDocument.fromValue({
        'a': 1,
        'b': [true, null],
      });
      expect(document.length, 7);
      for (var i = 0; i < document.length; i++) {
        expect(document.nodeById(JsonNodeId(i)), same(document.nodes[i]));
      }
      expect(document.nodeById(JsonNodeId(-1)), isNull);
      expect(document.nodeById(JsonNodeId(999)), isNull);
    });

    test('object keys and array indices are strictly separated', () {
      final document = JsonDocument.fromValue({
        'a': [1],
      });
      final array = document.nodes[1];
      expect(array.kind, JsonNodeKind.array);
      expect(array.key, 'a');
      expect(array.arrayIndex, isNull);

      final element = document.nodes[2];
      expect(element.arrayIndex, 0);
      expect(element.key, isNull);
      expect(element.path, r"$['a'][0]");

      final literal = JsonDocument.fromValue({'[0]': 'x'}).nodes[1];
      expect(literal.key, '[0]');
      expect(literal.kind, JsonNodeKind.string);
    });

    test('root null and scalars are first-class', () {
      expect(JsonDocument.fromValue(null).root!.kind, JsonNodeKind.nullValue);
      expect(JsonDocument.fromValue(3).root!.kind, JsonNodeKind.number);
      expect(JsonDocument.fromValue(true).root!.kind, JsonNodeKind.boolean);
      expect(JsonDocument.parse('"hi"').root!.value, 'hi');
    });

    test('circular references use their own kind', () {
      final map = <String, Object?>{};
      map['self'] = map;
      final document = JsonDocument.fromValue(map);
      final circular = document.nodes.firstWhere(
        (node) => node.kind == JsonNodeKind.circularReference,
      );
      expect(circular.value, isNull);
      expect(circular.path, r"$['self']");
    });

    test('document helpers walk children and subtrees', () {
      final document = JsonDocument.fromValue({
        'a': {'b': 1},
        'c': 2,
      });
      final root = document.root!;
      final children = document.childrenOf(root).toList();
      expect(children.map((node) => node.key), ['a', 'c']);

      final a = children.first;
      expect(document.parentOf(a), same(root));
      expect(document.isWithinSubtree(document.nodes[2], a), isTrue);
      expect(document.isWithinSubtree(children.last, a), isFalse);
      expect(document.subtreeOf(a).map((node) => node.key), ['a', 'b', null]);
      expect(document.parentOf(root), isNull);
    });

    test('guide mask tracks sibling continuation per ancestor depth', () {
      final document = JsonDocument.fromValue({
        'a': {'x': 1},
        'b': 2,
      });
      final nested = document.nodes.firstWhere((node) => node.key == 'x');
      // Root has a next sibling ('b'), so bit 0 is set.
      expect(nested.guideContinuesAt(0), isTrue);
      // 'a' is the last child of the root, so bit 1 is clear.
      expect(nested.guideContinuesAt(1), isFalse);
      expect(nested.guideContinuesAt(-1), isFalse);
      expect(nested.guideContinuesAt(62), isFalse);
    });

    test('maxDepth is enforced iteratively', () {
      Object build(int depth) => depth == 0 ? 0 : {'n': build(depth - 1)};
      expect(
        () => JsonDocument.fromValue(build(4), maxDepth: 2),
        throwsFormatException,
      );
      expect(
        JsonDocument.fromValue(build(600), maxDepth: 700).length,
        greaterThan(600),
      );
    });
  });

  group('encoder', () {
    test('round-trips nested collections', () {
      final source = {
        'a': [1, 'two', true, null],
        'b': {'c': 3},
      };
      final document = JsonDocument.fromValue(source);
      final encoded = document.encodeNode(document.root!);
      expect(encoded, '{"a":[1,"two",true,null],"b":{"c":3}}');
    });

    test('rejects closing brackets and encodes circular sentinels', () {
      final document = JsonDocument.fromValue({
        'a': [1],
      });
      expect(
        () => document.encodeNode(document.nodes.last),
        throwsArgumentError,
      );
      final map = <String, Object?>{};
      map['self'] = map;
      final circular = JsonDocument.fromValue(map);
      expect(
        circular.encodeNode(circular.root!),
        '{"self":"[Circular Reference]"}',
      );
    });

    test('encodes selections', () {
      final document = JsonDocument.fromValue({'a': 1, 'b': 2});
      final selected = document.nodes
          .where((node) => node.kind == JsonNodeKind.number)
          .toList();
      expect(document.encodeSelection([]), '[]');
      expect(document.encodeSelection([selected.first]), '1');
      expect(document.encodeSelection(selected), '[1,2]');
    });

    test('pretty-prints nodes, empty collections, and deep trees', () {
      final document = JsonDocument.fromValue({
        'emptyObj': <String, Object?>{},
        'emptyArr': <Object?>[],
        'nested': [
          1,
          {'k': 'v'},
        ],
      });
      expect(
        document.encodeNode(document.root!, indent: '  '),
        '{\n'
        '  "emptyObj": {},\n'
        '  "emptyArr": [],\n'
        '  "nested": [\n'
        '    1,\n'
        '    {\n'
        '      "k": "v"\n'
        '    }\n'
        '  ]\n'
        '}',
      );

      final items = document.nodes
          .where((n) => n.key == 'emptyObj' || n.key == 'nested')
          .toList();
      expect(
        document.encodeSelection(items, indent: '  '),
        '[\n'
        '  {},\n'
        '  [\n'
        '    1,\n'
        '    {\n'
        '      "k": "v"\n'
        '    }\n'
        '  ]\n'
        ']',
      );

      Object deep = 42;
      for (var i = 0; i < 250; i++) {
        deep = [deep];
      }
      final deepDoc = JsonDocument.fromValue(deep, maxDepth: 300);
      final prettyDeep = deepDoc.encodeNode(deepDoc.root!, indent: '  ');
      expect(prettyDeep, contains('\n'));
      expect(prettyDeep, contains('42'));
    });
  });

  group('JSONPath', () {
    final document = JsonDocument.fromValue({
      'users': [
        {'id': 1, 'name': 'a'},
        {'id': 2, 'name': 'b'},
      ],
      'other': {'id': 99},
    });

    test('direct selectors and array indices', () {
      expect(document.queryJsonPath(r"$.users[1].name").single.value, 'b');
      expect(document.queryJsonPath(r'$.users[0].id').single.value, 1);
      expect(document.queryJsonPath(r"$.users['name']"), isEmpty);
    });

    test('recursive descent is scoped to current nodes', () {
      final users = document.queryJsonPath(r'$.users');
      final ids = document.queryJsonPath(r'$.users..id');
      expect(ids.map((node) => node.value), [1, 2]);
      expect(
        ids.every((node) => users.single.subtreeEndIndex >= node.id.index),
        isTrue,
      );

      final scoped = document.queryJsonPath(r'$.users[0]');
      expect(document.queryJsonPath(r'$.users[0]..id').map((n) => n.value), [
        1,
      ]);
      expect(scoped, hasLength(1));
    });

    test('recursive descent returns strict descendants only', () {
      final result = document.queryJsonPath(r'$.other..*');
      expect(result.map((node) => node.key), ['id']);
      expect(result.every((node) => !node.isClosingBracket), isTrue);

      // A node never matches itself under `..`.
      expect(
        JsonDocument.fromValue({
          'a': {'b': 1},
        }).queryJsonPath(r'$.a..a'),
        isEmpty,
      );
      expect(
        JsonDocument.fromValue({'a': 1})
            .queryJsonPath(r'$..*')
            .map((n) => n.key),
        ['a'],
      );
    });

    test('escaped brackets, quotes and trailing backslashes', () {
      final escaped = JsonDocument.fromValue({
        'foo\\': 1,
        "a\\'b": 2,
        'a"b': 3,
      });
      expect(escaped.queryJsonPath(r"$['foo\\']").single.value, 1);
      expect(escaped.queryJsonPath(r"$['a\\\'b']").single.value, 2);
      expect(escaped.queryJsonPath(r'$["a\"b"]').single.value, 3);
    });

    test('malformed expressions throw FormatException', () {
      expect(() => document.queryJsonPath('users'), throwsFormatException);
      expect(() => document.queryJsonPath(r'$[]'), throwsFormatException);
      expect(() => document.queryJsonPath(r'$..'), throwsFormatException);
      expect(
        () => document.queryJsonPath(r"$.users['oops'"),
        throwsFormatException,
      );
      expect(() => document.queryJsonPath(r'$@'), throwsFormatException);
    });
  });

  group('SearchMatcher', () {
    const matcher = SearchMatcher(
      strings: JsonEditorStrings.defaults,
      showBrackets: true,
    );
    final document = JsonDocument.fromValue({
      'a': [1],
    });

    test('builds searchable text for every kind', () {
      expect(
        matcher.searchableText(document.nodes[1], isExpanded: true),
        "a : [",
      );
      expect(
        matcher.searchableText(document.nodes[1], isExpanded: false),
        'a : [ 1 item ]',
      );
      expect(
        matcher.searchableText(document.nodes[2], isExpanded: false),
        '[0] : 1',
      );
      expect(
        matcher.searchableText(document.nodes.last, isExpanded: false),
        '}',
      );
    });

    test('fast path and regex matching', () {
      final text = matcher.searchableText(document.nodes[2], isExpanded: false);
      expect(
        matcher.matchesText(text, fastPath: true, lowerQuery: '0'),
        isTrue,
      );
      expect(
        matcher.matchesText(text, fastPath: true, lowerQuery: 'z'),
        isFalse,
      );
      expect(
        matcher.matchesText(text, fastPath: false, regExp: RegExp(r'\d+')),
        isTrue,
      );
      expect(matcher.matchesText(text, fastPath: false), isFalse);
    });

    test('honors formatting options and value equality', () {
      const a = SearchMatcher(
        strings: JsonEditorStrings.defaults,
        showBrackets: true,
        showArrayIndices: false,
        quoteKeys: true,
        keyValueSeparator: ': ',
      );
      const b = SearchMatcher(
        strings: JsonEditorStrings.defaults,
        showBrackets: true,
        showArrayIndices: false,
        quoteKeys: true,
        keyValueSeparator: ': ',
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == matcher, isFalse);

      expect(a.searchableText(document.nodes[1], isExpanded: true), '"a": [');
      expect(a.searchableText(document.nodes[2], isExpanded: true), '1');
    });
  });
}
