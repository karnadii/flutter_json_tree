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
  final sample = JsonDocument.fromValue({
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
      _PathCase('union of keys', r"$['a.b','a']", [dottedKey, objectA]),
      _PathCase('union keeps the order asked for', r"$['a','a.b']", [
        objectA,
        dottedKey,
      ]),
      _PathCase('recursive union', r"$..['id','a.b']", [id1, id2, dottedKey]),
      _PathCase('array slice', r'$.users[0:1]', [user0]),
      _PathCase('filter', r'$.users[?@.id==1]', [user0]),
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
            ? JsonDocument.empty()
            : (testCase.source == null
                  ? sample
                  : JsonDocument.fromValue(testCase.source));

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
      JsonDocument.fromValue({'a': 1}).queryJsonPath(r'$..*').map((n) => n.key),
      ['a'],
    );
  });

  test('invalid syntax is rejected even on an empty document', () {
    final empty = JsonDocument.empty();
    for (final expression in [
      r"$['a',]",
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
    final malformed = JsonDocument.fromNodes(<JsonNode>[
      JsonNode(
        id: JsonNodeId(0),
        kind: JsonNodeKind.object,
        depth: 0,
        path: r'$',
        childCount: 1,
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

  group('selectors of RFC 9535', () {
    final numbers = JsonDocument.parse('[0, 1, 2, 3, 4, 5, 6]');
    String slice(String expression) => numbers
        .queryJsonPath('\$[$expression]')
        .map((node) => node.value)
        .join();

    test('slices', () {
      expect(slice('1:3'), '12');
      expect(slice(':2'), '01');
      expect(slice('5:'), '56');
      expect(slice('-2:'), '56');
      expect(slice(':-5'), '01');
      expect(slice('::3'), '036');
      expect(slice('1 : 6 : 2'), '135');
      expect(slice('::-1'), '6543210');
      expect(slice('5:1:-2'), '53');
      expect(slice(':3:-1'), '654');
      expect(slice('::0'), '');
      expect(slice('9:'), '');
      expect(slice('-99:99'), '0123456');
      expect(slice('::'), '0123456');
    });

    test('several selectors, without repeats', () {
      expect(slice('6, 0, 0'), '60');
      expect(slice('0:2, 1:4'), '0123');
      expect(slice('-1, ::3'), '603');
      expect(sample.queryJsonPath(r'$.users[1, 0].id').map(_describe), [
        id2,
        id1,
      ]);
    });
  });

  group('filters', () {
    final books = JsonDocument.parse('''
{
  "limit": 10,
  "books": [
    {"title": "A", "price": 8.95, "tags": ["new", "x"], "stock": null},
    {"title": "Be", "price": 12, "isbn": "0-553"},
    {"title": "🙂", "price": 10.0, "tags": [], "author": {"name": "Al"}},
    "loose"
  ]
}''');
    Iterable<Object?> titles(String filter) => books
        .queryJsonPath('\$.books[?$filter]')
        .map(
          (node) => node.isObject
              ? books.nodes[node.flatIndex + 1].value
              : node.value,
        );

    test('comparisons', () {
      expect(titles('@.price < 10'), ['A']);
      expect(titles('@.price <= 10'), ['A', '🙂']);
      expect(titles('@.price > 10'), ['Be']);
      expect(titles('@.price >= 10'), ['Be', '🙂']);
      expect(titles("@.title == 'Be'"), ['Be']);
      expect(titles('@.title != "Be"'), ['A', '🙂', 'loose']);
      expect(titles("@ == 'loose'"), ['loose']);
      expect(titles("@.title > 'A' && @.title < 'C'"), ['Be']);
      expect(titles("'A' == @.title"), ['A']);
    });

    test('an empty value is not a missing one', () {
      expect(titles('@.stock'), ['A']);
      expect(titles('@.stock == null'), ['A']);
      expect(titles('!@.stock'), ['Be', '🙂', 'loose']);
      // Both sides are missing, so they are equal.
      expect(titles('@.isbn == @.nothing'), ['A', '🙂', 'loose']);
      expect(titles('@.price < "a"'), isEmpty);
    });

    test('and, or, not, and parentheses', () {
      expect(titles("@.title=='A'||@.isbn&&@.price>100"), ['A']);
      expect(titles("(@.title=='A'||@.isbn)&&@.price>10"), ['Be']);
      expect(titles('!(@.price > 9)'), ['A', 'loose']);
      expect(titles('(@.price < 10)'), ['A'], reason: 'old notation');
    });

    test('paths from the root and into the node', () {
      expect(titles(r'@.price > $.limit'), ['Be']);
      expect(titles("@.author.name == 'Al'"), ['🙂']);
      expect(titles("@.tags[?@ == 'x']"), ['A']);
      expect(titles("@..name"), ['🙂']);
      expect(titles("@.tags[0] == 'new'"), ['A']);
    });

    test('whole objects and arrays', () {
      final document = JsonDocument.parse(
        '{"like": {"a": 1, "b": [1, 2]}, "items": '
        '[{"v": {"b": [1.0, 2], "a": 1}}, {"v": {"a": 1, "b": [2, 1]}}]}',
      );
      expect(
        document.queryJsonPath(r'$.items[?@.v == $.like]').map((n) => n.path),
        [r"$['items'][0]"],
      );
    });

    test('functions', () {
      expect(titles('length(@.title) == 2'), ['Be']);
      expect(titles("length(@.title) == 1 && @.title != 'A'"), ['🙂']);
      expect(titles('length(@.tags) == 0'), ['🙂']);
      expect(titles('count(@.tags[*]) >= 2'), ['A']);
      expect(titles('count(@.tags[*]) == 0'), ['Be', '🙂', 'loose']);
      expect(titles("match(@.isbn, '[0-9]-.*')"), ['Be']);
      expect(titles("match(@.isbn, '[0-9]')"), isEmpty);
      expect(titles("search(@.isbn, '55')"), ['Be']);
      expect(titles("!search(@.title, 'A|B')"), ['🙂', 'loose']);
      expect(titles("search(@.title, '(')"), isEmpty, reason: 'bad pattern');
      expect(titles("value(@..name) == 'Al'"), ['🙂']);
    });

    test('members of an object, and every level', () {
      expect(books.queryJsonPath(r'$[?@ == 10]').map((node) => node.key), [
        'limit',
      ]);
      expect(
        books.queryJsonPath(r'$..[?@.price > 9].price').map((n) => n.value),
        [12, 10.0],
      );
    });

    test('exact digits', () {
      final document = JsonDocument.parse(
        '[12345678901234567890, 12345678901234567891]',
      );
      expect(
        document.queryJsonPath(r'$[?@ == 12345678901234567891]').single.path,
        r'$[1]',
      );
    });

    test('mistakes are explained, with the place', () {
      String message(String expression) {
        try {
          sample.queryJsonPath(expression);
        } on FormatException catch (error) {
          expect(error.offset, isNotNull, reason: expression);
          return error.message;
        }
        fail('$expression was accepted');
      }

      expect(message(r'$[?@.a = 1]'), contains('"=="'));
      expect(message(r'$[?@.a =~ /x/]'), contains('search('));
      expect(message(r'$[?@.a == name]'), contains('quotes'));
      expect(message(r'$[?@.* == 1]'), contains('several values'));
      expect(message(r'$[?!@.a == 1]'), contains('parentheses'));
      expect(message(r'$[?length(@.a)]'), contains('Compare'));
      expect(message(r'$[?1]'), contains('Compare'));
      expect(message(r'$[?size(@.a) == 1]'), contains('Unknown function'));
      expect(message(r'$[?count(1) == 1]'), contains('takes one path'));
      expect(message(r"$[?match(@.a)]"), contains('pattern'));
      expect(message(r'$.first-name'), contains("['first-name']"));
      expect(message(r'$[name]'), contains('quotes'));
      expect(message('\$[?${'(' * 200}'), contains('parentheses'));
      for (final expression in [
        r'$[?]',
        r'$[?(@.a]',
        r'$[?@.a==]',
        r'$[?@.a && ]',
        r"$[?@.a=='x]",
        r'$[1:2:3:4]',
        r'$[?true == match(@.a, "x")]',
        r"$['\x']",
        r"$['\u12']",
        r'$[99999999999999999999]',
      ]) {
        message(expression);
      }
    });

    test('text of nested JSON strings', () {
      final document = JsonDocument.parse(
        r'[{"s": "{\"a\": 1}"}]',
        parseNestedJsonStrings: true,
      );
      expect(document.queryJsonPath(r"$[?search(@.s, 'a')]"), hasLength(1));
      expect(document.queryJsonPath(r'$[?@.s.a == 1]'), hasLength(1));
    });
  });

  test('escapes in keys', () {
    final document = JsonDocument.fromValue({'a\nb': 1, 'é': 2});
    expect(document.queryJsonPath(r"$['a\nb']").single.value, 1);
    expect(document.queryJsonPath(r"$['\u00e9']").single.value, 2);
  });
}
