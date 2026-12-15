import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('jsonPath format round-trips through queryJsonPath', () {
    final doc = JsonDocument.fromValue({
      'users': [
        {
          'name': 'a',
          'first name': 'b',
          "it's": 1,
          r'back\slash': 2,
          '': 3,
          '1abc': 4,
          '名前': 5,
          r'$dollar': 6,
          'a.b': 7,
          'x]y': 8,
        },
      ],
      'nl\nkey': 9,
    });
    final failures = <String>[];
    for (final node in doc.nodes) {
      if (node.isClosingBracket) continue;
      final path = doc.formatPath(node);
      try {
        final matches = doc.queryJsonPath(path);
        if (matches.length != 1 || matches.single.id != node.id) {
          failures.add('$path -> ${matches.map((match) => match.path)}');
        }
      } catch (e) {
        failures.add('$path threw $e');
      }
    }
    expect(failures, isEmpty);
  });
}
