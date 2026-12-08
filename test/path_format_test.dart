import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final document = JsonDocument.parse({
    'users': [
      {'name': 'Ada', 'first name': 'Ada Lovelace'},
      {'name': 'Grace'},
    ],
    'a.b': 1,
    "quote'key": 2,
    r'back\slash': 3,
    'é': 4,
    '': 5,
    '1abc': 6,
    r'$weird': 7,
  });

  JsonNode nodeFor(String bracketPath) =>
      document.nodes.firstWhere((node) => node.path == bracketPath);

  String jsonPath(JsonNode node) => document.formatPath(node);

  String javaScript(JsonNode node, {String root = 'data'}) =>
      document.formatPath(
        node,
        format: JsonTreePathFormat.javaScript,
        javaScriptRoot: root,
      );

  String jq(JsonNode node) =>
      document.formatPath(node, format: JsonTreePathFormat.jq);

  group('JsonTreePathFormat', () {
    test(r'root formats as $, data and .', () {
      final root = document.root!;
      expect(jsonPath(root), r'$');
      expect(javaScript(root), 'data');
      expect(javaScript(root, root: 'window'), 'window');
      expect(jq(root), '.');
    });

    test('nested objects and arrays use dot and index access', () {
      final name = nodeFor(r"$['users'][0]['name']");
      expect(name.path, r"$['users'][0]['name']");
      expect(jsonPath(name), r'$.users[0].name');
      expect(javaScript(name), 'data.users[0].name');
      expect(jq(name), '.users[0].name');

      final second = nodeFor(r"$['users'][1]");
      expect(jsonPath(second), r'$.users[1]');
      expect(javaScript(second), 'data.users[1]');
      expect(jq(second), '.users[1]');

      final array = JsonDocument.parse([1, 2]);
      final firstItem = array.nodes[1];
      expect(array.formatPath(firstItem), r'$[0]');
      expect(
        array.formatPath(firstItem, format: JsonTreePathFormat.javaScript),
        'data[0]',
      );
      expect(
        array.formatPath(firstItem, format: JsonTreePathFormat.jq),
        '.[0]',
      );
    });

    test('keys with spaces, dots, quotes, backslashes, unicode, empty '
        'and digits are bracketed', () {
      final first = nodeFor(r"$['users'][0]['first name']");
      expect(jsonPath(first), r"$.users[0]['first name']");
      expect(javaScript(first), 'data.users[0]["first name"]');
      expect(jq(first), '.users[0]."first name"');

      final dot = nodeFor(r"$['a.b']");
      expect(jsonPath(dot), r"$['a.b']");
      expect(javaScript(dot), 'data["a.b"]');
      expect(jq(dot), '."a.b"');

      final quote = nodeFor(r"$['quote\'key']");
      expect(jsonPath(quote), r"$['quote\'key']");
      expect(javaScript(quote), 'data["quote\'key"]');
      expect(jq(quote), '."quote\'key"');

      final slash = nodeFor(r"$['back\\slash']");
      expect(jsonPath(slash), r"$['back\\slash']");
      expect(javaScript(slash), r'data["back\\slash"]');
      expect(jq(slash), r'."back\\slash"');

      final unicode = nodeFor(r"$['é']");
      expect(jsonPath(unicode), r"$['é']");
      expect(javaScript(unicode), 'data["é"]');
      expect(jq(unicode), '."é"');

      final empty = nodeFor(r"$['']");
      expect(empty.key, isEmpty);
      expect(jsonPath(empty), r"$['']");
      expect(javaScript(empty), 'data[""]');
      expect(jq(empty), '.""');

      final digits = nodeFor(r"$['1abc']");
      expect(jsonPath(digits), r"$['1abc']");
      expect(javaScript(digits), 'data["1abc"]');
      expect(jq(digits), '."1abc"');

      final dollar = nodeFor(r"$['$weird']");
      expect(jsonPath(dollar), r'$.$weird');
      expect(javaScript(dollar), r'data.$weird');
      expect(jq(dollar), r'."$weird"');
    });

    test('javascript escapes quotes, backslashes, controls and line '
        'separators', () {
      final tricky = JsonDocument.parse({'a\n"b\\c\u2028d': 1});
      final node = tricky.nodes[1];
      expect(
        tricky.formatPath(node, format: JsonTreePathFormat.javaScript),
        'data["a\\n\\"b\\\\c\\u2028d"]',
      );
      expect(
        tricky.formatPath(node, format: JsonTreePathFormat.jq),
        '."a\\n\\"b\\\\c\u2028d"',
      );
    });

    test('closing brackets format like the collection they close', () {
      final closingObject = document.nodes.firstWhere(
        (node) => node.isClosingBracket && node.path == r"$['users'][0]",
      );
      expect(jsonPath(closingObject), r'$.users[0]');
      expect(javaScript(closingObject), 'data.users[0]');
      expect(jq(closingObject), '.users[0]');

      final closingRoot = document.nodes.last;
      expect(closingRoot.isClosingBracket, isTrue);
      expect(jsonPath(closingRoot), r'$');
      expect(javaScript(closingRoot), 'data');
      expect(jq(closingRoot), '.');
    });

    test('deep documents do not overflow the stack', () {
      Object? data = {'leaf': 1};
      const depth = 5000;
      for (var i = 0; i < depth; i++) {
        data = {'n': data};
      }
      final deep = JsonDocument.parse(data, maxDepth: depth + 10);
      final leaf = deep.nodes.lastWhere((node) => node.key == 'leaf');

      final js = deep.formatPath(leaf, format: JsonTreePathFormat.javaScript);
      expect(js, startsWith('data.n.n'));
      expect('n.'.allMatches(js).length, depth);
      expect(js, endsWith('.leaf'));

      final path = deep.formatPath(leaf);
      expect(path, startsWith(r'$.n.n'));
      expect(path, endsWith('.leaf'));

      final filter = deep.formatPath(leaf, format: JsonTreePathFormat.jq);
      expect(filter, startsWith('.n.n'));
      expect(filter, endsWith('.leaf'));
    });
  });
}
