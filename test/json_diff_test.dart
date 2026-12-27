import 'dart:math';

import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/core/json_diff.dart'
    show alignJsonDiffItems;
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> diff(
    String left,
    String right, {
    JsonArrayMatching matching = const JsonArrayMatching.byContent(),
  }) => [
    for (final entry in JsonDiff.between(
      JsonDocument.parse(left),
      JsonDocument.parse(right),
      arrayMatching: matching,
    ).entries)
      '$entry'.replaceAll(RegExp(r"\['|'\]"), '.').replaceAll('..', '.'),
  ];

  group('objects', () {
    test('members added, removed, and changed', () {
      expect(diff('{"a": 1, "b": 2, "c": 3}', '{"a": 1, "c": 4, "d": 5}'), [
        r'removed $.b.',
        r'changed $.c.',
        r'added $.d.',
      ]);
    });

    test('key order, whitespace, and number notation do not matter', () {
      expect(
        diff('{"a": 1, "b": [1.0, 2]}', '{ "b" : [1, 2e0],\n"a": 1.00 }'),
        isEmpty,
      );
      expect(
        diff(
          '{"a": 1, "b": {"c": 1, "d": 2}, "e": 1}',
          '{"e": 2, "b": {"d": 2, "c": 3}, "a": 1}',
        ),
        [r'changed $.e.', r'changed $.b.c.'],
      );
    });

    test('every digit counts', () {
      expect(diff('[12345678901234567890]', '[12345678901234567891]'), [
        r'changed $[0]',
      ]);
      expect(diff('[1.50, -0.0, 1e400]', '[1.5, 0, 10e399]'), isEmpty);
      expect(diff('[1e400]', '[1e401]'), [r'changed $[0]']);
    });

    test('another type is one change', () {
      expect(diff('{"a": {"b": 1}}', '{"a": [1]}'), [r'changed $.a.']);
      expect(diff('{"a": "1"}', '{"a": 1}'), [r'changed $.a.']);
      expect(diff('{"a": null}', '{"a": false}'), [r'changed $.a.']);
      expect(diff('{"a": {}}', '{"a": []}'), [r'changed $.a.']);
    });

    test('an added collection is one entry', () {
      expect(diff('{}', '{"a": {"b": [1, 2, 3]}}'), [r'added $.a.']);
    });
  });

  group('arrays', () {
    test('an insertion does not mark what follows', () {
      expect(diff('[1, 2, 3, 4]', '[1, 9, 2, 3, 4]'), [r'added $[1]']);
      expect(diff('[1, 2, 3, 4]', '[1, 3, 4]'), [r'removed $[1]']);
      expect(diff('[1, 2, 3]', '[1, 7, 3]'), [r'changed $[1]']);
    });

    test('an edited record pairs up with its old self', () {
      expect(
        diff(
          '[{"n": "a", "v": 1, "w": 1}, {"n": "b", "v": 2, "w": 2}]',
          '[{"n": "x", "v": 9, "w": 9}, {"n": "a", "v": 1, "w": 5},'
              ' {"n": "b", "v": 2, "w": 2}]',
        ),
        [r'added $[0]', r'changed $[1].w.'],
      );
    });

    test('records with an id pair up by it', () {
      expect(
        diff(
          '[{"id": 1, "v": 1}, {"id": 2, "v": 2}, {"id": 3, "v": 3}]',
          '[{"id": 4, "v": 1}, {"id": 1, "v": 9}, {"id": 3, "v": 3}]',
        ),
        [r'added $[0]', r'changed $[1].v.', r'removed $[1]'],
      );
      // Not unique, so by content.
      expect(
        diff(
          '[{"id": 1, "v": 1}, {"id": 1, "v": 2}]',
          '[{"id": 1, "v": 1}, {"id": 2, "v": 2}]',
        ),
        [r'changed $[1].id.'],
      );
    });

    test('a moved item is a removal and an addition', () {
      expect(
        diff(
          '[{"id": 1}, {"id": 2}, {"id": 3}]',
          '[{"id": 3}, {"id": 1}, {"id": 2}]',
        ),
        [r'added $[0]', r'removed $[2]'],
      );
    });

    test('own id keys', () {
      const left = '[{"sku": "a", "n": 1}, {"sku": "b", "n": 2}]';
      const right = '[{"sku": "b", "n": 1}, {"sku": "c", "n": 2}]';
      expect(
        diff(
          left,
          right,
          matching: const JsonArrayMatching.byContent(idKeys: ['sku']),
        ),
        [r'removed $[0]', r'changed $[0].n.', r'added $[1]'],
      );
    });

    test('by position', () {
      expect(
        diff(
          '[1, 2, 3]',
          '[9, 1, 2, 3]',
          matching: const JsonArrayMatching.byPosition(),
        ),
        [r'changed $[0]', r'changed $[1]', r'changed $[2]', r'added $[3]'],
      );
      expect(
        diff(
          '[1, 2, 3]',
          '[1]',
          matching: const JsonArrayMatching.byPosition(),
        ),
        [r'removed $[1]', r'removed $[2]'],
      );
    });

    test('items with nothing in common do not pair up', () {
      expect(diff('[{"a": 1}, 5]', '[{"b": 1}, {"c": 2}, 6]'), [
        r'removed $[0]',
        r'added $[0]',
        r'added $[1]',
        r'changed $[2]',
      ]);
    });
  });

  test('roots', () {
    expect(diff('1', '2'), [r'changed $']);
    expect(diff('[1]', '{"a": 1}'), [r'changed $']);
    final empty = JsonDocument.empty();
    final some = JsonDocument.parse('[1]');
    expect(JsonDiff.between(empty, empty).isEmpty, isTrue);
    expect('${JsonDiff.between(empty, some).entries}', r'[added $]');
    expect('${JsonDiff.between(some, empty).entries}', r'[removed $]');
    expect(JsonDiff.between(empty, some).entries.single.leftAnchor, isNull);
  });

  test('counts and anchors', () {
    final left = JsonDocument.parse('{"a": 1, "b": [1, 2, 3], "z": 0}');
    final right = JsonDocument.parse('{"a": 2, "b": [1, 3, 4], "c": 1}');
    final diff = JsonDiff.between(left, right);
    expect(
      '${diff.entries}',
      '''[changed \$['a'], removed \$['b'][1], added \$['b'][2], removed \$['z'], added \$['c']]''',
    );
    expect((diff.addedCount, diff.removedCount, diff.changedCount), (2, 2, 1));
    expect(
      [for (final entry in diff.entries) entry.leftAnchor!.path],
      [r"$['a']", r"$['b'][1]", r"$['b'][2]", r"$['z']", r"$['z']"],
    );
    expect(
      [for (final entry in diff.entries) entry.rightAnchor!.path],
      [r"$['a']", r"$['b'][0]", r"$['b'][2]", r"$['b']", r"$['c']"],
    );
  });

  test('nested JSON strings are compared inside', () {
    JsonDocument nested(String source) =>
        JsonDocument.parse(source, parseNestedJsonStrings: true);
    final left = nested(r'{"s": "{\"a\": 1, \"b\": 2}"}');
    final right = nested(r'{"s": "{\"b\":2,\"a\":3}"}');
    expect('${JsonDiff.between(left, right).entries}', contains("['a']"));
    // One of them does not look inside strings.
    final plain = JsonDocument.parse(r'{"s": "{\"a\":1,\"b\":2}"}');
    expect(JsonDiff.between(left, plain).isEmpty, isTrue);
    expect('${JsonDiff.between(right, plain).entries}', r"[changed $['s']]");
  });

  test('edited documents', () {
    final left = JsonDocument.parse('{"a": [1, 2, 3]}');
    final node = left.nodeAtPath(['a', 1])!;
    final right = left.applyEdit(JsonRemoveEdit(targetId: node.id)).document;
    expect('${JsonDiff.between(left, right).entries}', r"[removed $['a'][1]]");
  });

  test('a very deep document', () {
    String deep(int value) => '${'[' * 5000}$value${']' * 5000}';
    JsonDocument parse(int value) =>
        JsonDocument.parse(deep(value), maxDepth: 6000);
    expect(JsonDiff.between(parse(1), parse(2)).changedCount, 1);
  });

  test('aligned items are equal, in order, and as many as possible', () {
    int longest(List<int> a, List<int> b) {
      final table = List.generate(
        a.length + 1,
        (_) => List.filled(b.length + 1, 0),
      );
      for (var i = a.length - 1; i >= 0; i--) {
        for (var j = b.length - 1; j >= 0; j--) {
          table[i][j] = a[i] == b[j]
              ? table[i + 1][j + 1] + 1
              : max(table[i + 1][j], table[i][j + 1]);
        }
      }
      return table[0][0];
    }

    final random = Random(7);
    for (var round = 0; round < 3000; round++) {
      final values = 1 + random.nextInt(4);
      List<int> list() =>
          List.generate(random.nextInt(14) * 2, (_) => random.nextInt(values));
      final a = list();
      final b = list();
      final partners = alignJsonDiffItems(a, b);
      var last = -1;
      var count = 0;
      for (var j = 0; j < b.length; j++) {
        final i = partners[j];
        if (i < 0) continue;
        expect(i, greaterThan(last), reason: '$a $b');
        expect(a[i], b[j], reason: '$a $b');
        last = i;
        count++;
      }
      // Anchors on unique items can cost a few pairs, repeated ones cannot.
      final repeats =
          a.toSet().every((v) => a.where((x) => x == v).length > 1) &&
          b.toSet().every((v) => b.where((x) => x == v).length > 1);
      if (repeats) expect(count, longest(a, b), reason: '$a $b');
    }
  });
}
