// ignore_for_file: prefer_const_constructors, prefer_single_quotes
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

/// Stable, human-readable identity for a result row.
String _describe(JsonNode node) {
  final label =
      node.key ?? (node.arrayIndex != null ? '#${node.arrayIndex}' : r'$');
  if (node.isCollection) return '$label:${node.kind.name}';
  return '$label=${node.value}';
}

class _PathCase {
  const _PathCase(
    this.description,
    this.expression,
    this.expected, {
    this.source,
    this.emptyDocument = false,
    this.throws = false,
  });

  final String description;
  final String expression;
  final List<String> expected;
  final Object? source;
  final bool emptyDocument;
  final bool throws;
}

void main() {
  final sample = JsonDocument.parse({
    'users': [
      {'id': 1, 'name': 'a'},
      {'id': 2, 'name': 'b'},
    ],
    'a.b': 10,
    "a'b": 20,
    'a': {'b': 1},
  });

  // Descriptors for the sample document, in flat pre-order (closing rows
  // omitted): root, users, user0, id=1, name=a, user1, id=2, name=b,
  // a.b=10, a'b=20, a, b=1.
  const users = 'users:array';
  const user0 = '#0:object';
  const user1 = '#1:object';
  const id1 = 'id=1';
  const id2 = 'id=2';
  const nameA = 'name=a';
  const nameB = 'name=b';
  const dottedKey = 'a.b=10';
  const quotedKey = "a'b=20";
  const objectA = 'a:object';
  const childB = 'b=1';
  const allDescendants = <String>[
    users,
    user0,
    id1,
    nameA,
    user1,
    id2,
    nameB,
    dottedKey,
    quotedKey,
    objectA,
    childB,
  ];

  group('evaluateJsonPath conformance', () {
    const cases = <_PathCase>[
      _PathCase('root', r'$', [r'$:object']),
      _PathCase('dot child', r'$.users', [users]),
      _PathCase("bracket single-quoted key", r"$['a.b']", [dottedKey]),
      _PathCase('bracket double-quoted key', r'$["a.b"]', [dottedKey]),
      _PathCase('escaped quote in bracket', r"$['a\'b']", [quotedKey]),
      _PathCase(
        'trailing backslash in key',
        r"$['foo\\']",
        ['foo\\=1'],
        source: {'foo\\': 1},
      ),
      _PathCase('array index', r'$.users[0].id', [id1]),
      _PathCase('out-of-range array index', r'$.users[99]', []),
      _PathCase('negative array index', r'$.users[-1].id', [id2]),
      _PathCase(
        'negative index on array root',
        r'$[-1]',
        ['#2=3'],
        source: [1, 2, 3],
      ),
      _PathCase('dot wildcard', r'$.users.*', [user0, user1]),
      _PathCase('bracket wildcard', r'$.users[*].name', [nameA, nameB]),
      _PathCase('recursive descent key', r'$.users..id', [id1, id2]),
      _PathCase('recursive descent same key is strict', r'$.a..a', []),
      _PathCase('recursive wildcard', r'$..*', allDescendants),
      _PathCase('recursive wildcard scoped to subtree', r'$.a..*', [childB]),
      _PathCase('recursive bracket key', r"$..['a.b']", [dottedKey]),
      _PathCase('recursive bracket wildcard', r'$..[*]', allDescendants),
      _PathCase('recursive bracket index', r'$..[0]', [user0]),
      _PathCase('recursive bracket negative index', r'$..[-1]', [user1]),
      _PathCase('union selector throws', r"$['a.b','a']", [], throws: true),
      _PathCase('two-key union throws', r"$['a','b']", [], throws: true),
      _PathCase(
        'recursive union selector throws',
        r"$..['a.b','a']",
        [],
        throws: true,
      ),
      _PathCase('array slice throws', r'$.users[0:1]', [], throws: true),
      _PathCase(
        'filter expression throws',
        r'$.users[?@.id==1]',
        [],
        throws: true,
      ),
      _PathCase('trailing garbage throws', r"$['a'junk]", [], throws: true),
      _PathCase('malformed dot identifier throws', r'$.a]', [], throws: true),
      _PathCase(
        'malformed on empty document throws',
        'invalid',
        [],
        emptyDocument: true,
        throws: true,
      ),
      _PathCase('missing dollar sign throws', 'users', [], throws: true),
      _PathCase('empty brackets throw', r'$[]', [], throws: true),
      _PathCase('unclosed bracket throws', r"$['a'", [], throws: true),
      _PathCase('unclosed quote throws', r"$['a]", [], throws: true),
    ];

    for (final testCase in cases) {
      test(testCase.description, () {
        final document = testCase.emptyDocument
            ? JsonDocument(const <JsonNode>[])
            : (testCase.source == null
                  ? sample
                  : JsonDocument.parse(testCase.source));

        if (testCase.throws) {
          expect(
            () => document.queryJsonPath(testCase.expression),
            throwsFormatException,
          );
          return;
        }

        final result = document.queryJsonPath(testCase.expression);
        expect(result.map(_describe).toList(), testCase.expected);
        expect(result.every((node) => !node.isClosingBracket), isTrue);
      });
    }
  });

  test('recursive wildcard on a flat document excludes the root', () {
    expect(
      JsonDocument.parse({'a': 1}).queryJsonPath(r'$..*').map((n) => n.key),
      ['a'],
    );
  });

  test('invalid syntax is rejected even on an empty document', () {
    final empty = JsonDocument(const <JsonNode>[]);
    for (final expression in [
      r"$['a','b']",
      r"$['a'junk]",
      r'$.a]',
      'not-jsonpath',
      r'$[]',
      r"$['a'",
    ]) {
      expect(
        () => empty.queryJsonPath(expression),
        throwsFormatException,
        reason: expression,
      );
    }
  });

  test('dotted selectors require a valid name, wildcard or bracket', () {
    // A trailing dot, a quoted token after a dot, or a dangling recursive
    // descent are syntax errors rather than silent no-ops.
    for (final expression in [
      r'$.',
      r"$.'a'",
      r'$.a.',
      r'$.a."b"',
      r'$..',
      r"$..'a'",
      r'$.(a)',
      r"$.['a']",
    ]) {
      expect(
        () => sample.queryJsonPath(expression),
        throwsFormatException,
        reason: expression,
      );
    }
  });

  test('valid dot and bracket forms remain accepted', () {
    expect(sample.queryJsonPath(r'$'), hasLength(1));
    expect(sample.queryJsonPath(r'$.a').map(_describe), [objectA]);
    expect(sample.queryJsonPath(r"$['a']").map(_describe), [objectA]);
    expect(sample.queryJsonPath(r'$.a.b').map(_describe), [childB]);
    expect(sample.queryJsonPath(r'$..a').map(_describe), [objectA]);
  });

  test('a rewound subtreeEndIndex cannot trap child traversal in a loop', () {
    // Hand-built nodes: the child 'a' is a collection whose subtree end is
    // -1. Advancing by subtreeEndIndex + 1 would restart at index 0 forever.
    final malformed = JsonDocument(<JsonNode>[
      JsonNode(
        id: JsonNodeId(0),
        kind: JsonNodeKind.object,
        depth: 0,
        path: r'$',
        childrenCount: 1,
        subtreeEndIndex: 2,
      ),
      JsonNode(
        id: JsonNodeId(1),
        key: 'a',
        kind: JsonNodeKind.object,
        depth: 1,
        path: r"$['a']",
        parentId: JsonNodeId(0),
        subtreeEndIndex: -1,
      ),
      JsonNode(
        id: JsonNodeId(2),
        kind: JsonNodeKind.closingBracket,
        depth: 0,
        path: r'$',
        parentId: JsonNodeId(0),
        closesObject: true,
      ),
    ]);

    expect(malformed.queryJsonPath(r'$.*').map((n) => n.key), ['a']);
    expect(malformed.queryJsonPath(r'$..*').map((n) => n.key), ['a']);
    expect(malformed.queryJsonPath(r"$['a']").map((n) => n.key), ['a']);
    expect(malformed.queryJsonPath(r'$.a..b'), isEmpty);
  }, timeout: const Timeout(Duration(seconds: 5)));
}
