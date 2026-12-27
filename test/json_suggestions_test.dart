import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/core/json_suggestions.dart';

const _schema = {
  'type': 'object',
  'required': ['status'],
  'properties': {
    'name': {'type': 'string', 'title': 'Full name'},
    'status': {
      'enum': ['open', 'closed', null],
    },
    'done': {'type': 'boolean'},
    'address': {r'$ref': '#/definitions/address'},
    'tags': {
      'type': 'array',
      'items': {
        'enum': ['red', 'green'],
      },
    },
  },
  'definitions': {
    'address': {
      'type': 'object',
      'properties': {
        'city': {'type': 'string'},
        'zip': {'type': 'integer'},
      },
    },
  },
};

final _people = JsonDocument.fromValue(const {
  'users': [
    {'name': 'Ada', 'age': 36},
    {'name': 'Bob', 'age': 40, 'email': 'b@example.com'},
    {
      'name': 'Eve',
      'address': {'city': 'Bandung'},
    },
  ],
  'byId': {
    'a': {'title': 'One', 'done': true},
  },
});

JsonSuggestions? _at(
  String marked, {
  Object? schema,
  JsonDocument? document,
  bool always = false,
  bool closePairs = true,
}) => jsonSuggestionsAt(
  marked.replaceFirst('|', ''),
  marked.indexOf('|'),
  schema: schema,
  document: document,
  always: always,
  closePairs: closePairs,
);

List<String>? _labels(
  String marked, {
  Object? schema,
  JsonDocument? document,
  bool always = false,
}) => _at(
  marked,
  schema: schema,
  document: document,
  always: always,
)?.items.map((item) => item.label).toList();

/// The text after picking the first suggestion, with the caret.
String _pickFirst(String marked, {Object? schema, JsonDocument? document}) {
  final suggestions = _at(marked, schema: schema, document: document)!;
  final item = suggestions.items.first;
  final text = item.insertion.replaceRange(item.caret, item.caret, '|');
  return marked
      .replaceFirst('|', '')
      .replaceRange(suggestions.start, suggestions.end, text);
}

void main() {
  group('keys', () {
    test('come from the schema, required ones first', () {
      expect(_labels('{"|"}', schema: _schema), [
        'status',
        'name',
        'done',
        'address',
        'tags',
      ]);
      expect(_labels('{"address": {"|"}}', schema: _schema), ['city', 'zip']);
    });

    test('leave out the ones that the object has, also behind the caret', () {
      expect(
        _labels(
          '{"name": "a", "|", "status": "open", "tags": [{"done": 1}]}',
          schema: _schema,
        ),
        ['done', 'address'],
      );
      // Before the comma of the new entry is typed.
      expect(
        _labels(
          '{"name": "a",\n"|"\n"status": "open", "tags": []}',
          schema: _schema,
        ),
        ['done', 'address'],
      );
      expect(
        _labels('{"done": true, "a|" "address": {"zip": 1}}', schema: _schema),
        ['status', 'name', 'tags'],
      );
    });

    test('match what is typed, from the start first', () {
      expect(_labels('{"s|"}', schema: _schema), ['status', 'address', 'tags']);
      expect(_labels('{"NA|"}', schema: _schema), ['name']);
      expect(_labels('{"x|"}', schema: _schema), isNull);
      expect(_labels('{na|}', schema: _schema), ['name']);
    });

    test('come from objects at the same place, most used first', () {
      expect(_labels('{"users": [{"|"}]}', document: _people), [
        'name',
        'age',
        'email',
        'address',
      ]);
      expect(
        _labels(
          '{"users": [{"name": "Zoe", "address": {"|"}}]}',
          document: _people,
        ),
        ['city'],
      );
      expect(_labels('{"byId": {"new": {"|"}}}', document: _people), [
        'title',
        'done',
      ]);
      expect(_labels('{"other": [{"|"}]}', document: _people), isNull);
    });

    test('bring the colon and the start of the value', () {
      expect(_pickFirst('{"na|"}', schema: _schema), '{"name": "|"}');
      expect(_pickFirst('{"ta|"}', schema: _schema), '{"tags": [|]}');
      expect(_pickFirst('{do|}', schema: _schema), '{"done": |}');
      // The allowed values bring their own quotes.
      expect(_pickFirst('{"st|"}', schema: _schema), '{"status": |}');
      expect(_pickFirst('{"na|": 1}', schema: _schema), '{"name"|: 1}');
    });

    test('stop once the key is complete', () {
      expect(_labels('{"name|": 1}', schema: _schema), isNull);
      expect(_labels('{"name|"}', schema: _schema), ['name']);
    });

    test('work while the text around is broken', () {
      expect(_labels('{"name": "a"\n  "tag|"\n}', schema: _schema), ['tags']);
      expect(_labels('{"address": {"c|', schema: _schema), ['city']);
      // A quote that stands alone on its line.
      expect(_labels('{"\n  , "tag|"\n}', schema: _schema), ['tags']);
      expect(_labels('{"tag|"\n  , "', schema: _schema), ['tags']);
      expect(_pickFirst('{"na|\n}', schema: _schema), '{"name": "|"\n}');
    });
  });

  group('values', () {
    test('come from the schema', () {
      expect(_labels('{"status": |}', schema: _schema), [
        '"open"',
        '"closed"',
        'null',
      ]);
      expect(_labels('{"status": "c|"}', schema: _schema), ['"closed"']);
      expect(_labels('{"done": |}', schema: _schema), ['true', 'false']);
      expect(_labels('{"tags": ["red", |]}', schema: _schema), [
        '"red"',
        '"green"',
      ]);
      expect(
        _pickFirst('{"status": "c|"}', schema: _schema),
        '{"status": "closed"|}',
      );
      expect(_labels('{"status": "open|"}', schema: _schema), isNull);
    });

    test('complete true, false, and null', () {
      expect(_labels('[t|]'), ['true']);
      expect(_labels('[true|]'), isNull);
      expect(_labels('{"a": n|}'), ['null']);
      expect(_labels('[1|]'), isNull);
    });

    test('text and empty places have none without a schema', () {
      expect(_labels('["t|"]'), isNull);
      expect(_labels('[|]'), isNull);
      expect(_labels('[|]', always: true), ['true', 'false', 'null']);
    });
  });

  test('nothing after a value, before a word, or outside', () {
    expect(_labels('{"a" |}', schema: _schema, always: true), isNull);
    expect(_labels('[1 |]', always: true), isNull);
    expect(_labels('[|1]', always: true), isNull);
    expect(_labels('{} |', always: true), isNull);
    expect(_labels('{"a": 1|', schema: _schema), isNull);
  });

  test('keys with quotes and strings with brackets do not confuse it', () {
    expect(_labels(r'{"a \" { [": "}]", "address": {"|"}}', schema: _schema), [
      'city',
      'zip',
    ]);
  });

  test('without closePairs a key brings no value', () {
    expect(
      _at(
        '{"na|"}',
        schema: _schema,
        closePairs: false,
      )!.items.single.insertion,
      '"name": ',
    );
  });
}
