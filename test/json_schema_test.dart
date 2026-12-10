// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/core/json_schema.dart';

List<String> _codes(List<JsonSchemaDiagnostic> diags) => [
  for (final d in diags) '${d.code}@${d.path}',
];

void main() {
  final userSchema = <String, Object?>{
    'type': 'object',
    'required': ['name', 'age'],
    'additionalProperties': false,
    'properties': {
      'name': {'type': 'string', 'minLength': 1},
      'age': {'type': 'integer', 'minimum': 0, 'maximum': 150},
      'role': {
        'enum': ['admin', 'user'],
      },
      'tags': {
        'type': 'array',
        'items': {'type': 'string'},
        'uniqueItems': true,
      },
    },
  };

  test('valid document produces no diagnostics', () {
    final doc = JsonDocument.parse({
      'name': 'Ada',
      'age': 36,
      'role': 'admin',
      'tags': ['a', 'b'],
    });
    expect(validateJsonSchema(doc, userSchema), isEmpty);
  });

  test('type, required, additionalProperties, enum, bounds', () {
    final doc = JsonDocument.parse({
      'name': 7,
      'extra': true,
      'role': 'guest',
      'tags': ['a', 'a'],
    });
    final diags = validateJsonSchema(doc, userSchema);
    expect(_codes(diags), [
      'required@\$',
      'type@\$[\'name\']',
      'additionalProperties@\$[\'extra\']',
      'enum@\$[\'role\']',
      'uniqueItems@\$[\'tags\']',
    ]);
    expect(diags.first.message, contains('"age"'));
  });

  test('number bounds and multipleOf', () {
    final doc = JsonDocument.parse({'n': 5});
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            'n': {'minimum': 10},
          },
        }),
      ),
      ['minimum@\$[\'n\']'],
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            'n': {'exclusiveMinimum': 5},
          },
        }),
      ),
      ['exclusiveMinimum@\$[\'n\']'],
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            'n': {'multipleOf': 2},
          },
        }),
      ),
      ['multipleOf@\$[\'n\']'],
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            'n': {'maximum': 4},
          },
        }),
      ),
      ['maximum@\$[\'n\']'],
    );
  });

  test('string length and pattern', () {
    final doc = JsonDocument.parse({'s': 'abc'});
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            's': {'minLength': 5},
          },
        }),
      ),
      ['minLength@\$[\'s\']'],
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            's': {'maxLength': 2},
          },
        }),
      ),
      ['maxLength@\$[\'s\']'],
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            's': {'pattern': '^z'},
          },
        }),
      ),
      ['pattern@\$[\'s\']'],
    );
    expect(
      validateJsonSchema(doc, {
        'properties': {
          's': {'pattern': 'b'},
        },
      }),
      isEmpty,
    );
  });

  test('type arrays and integer type names', () {
    final doc = JsonDocument.parse({'v': 1.5});
    // 'integer' is a JSON Schema type name; our nodes report 'number', and
    // the validator accepts any number for 'integer' in v1 only when whole.
    final diags = validateJsonSchema(doc, {
      'properties': {
        'v': {'type': 'integer'},
      },
    });
    expect(_codes(diags), ['type@\$[\'v\']']);

    final whole = JsonDocument.parse({'v': 2});
    expect(
      validateJsonSchema(whole, {
        'properties': {
          'v': {'type': 'integer'},
        },
      }),
      isEmpty,
    );
  });

  test('local \$ref, \$defs, recursive schemas', () {
    final schema = {
      '\$defs': {
        'node': {
          'type': 'object',
          'properties': {
            'value': {'type': 'number'},
            'next': {'\$ref': '#/\$defs/node'},
          },
        },
      },
      '\$ref': '#/\$defs/node',
    };
    final good = JsonDocument.parse({
      'value': 1,
      'next': {'value': 2},
    });
    expect(validateJsonSchema(good, schema), isEmpty);

    final bad = JsonDocument.parse({
      'value': 1,
      'next': {'value': 'x'},
    });
    expect(_codes(validateJsonSchema(bad, schema)), [
      'type@\$[\'next\'][\'value\']',
    ]);
  });

  test('unresolvable and remote refs warn once', () {
    final doc = JsonDocument.parse([
      {'a': 1},
      {'a': 2},
    ]);
    final schema = {
      'items': {'\$ref': '#/missing'},
    };
    final diags = validateJsonSchema(doc, schema);
    expect(diags.length, 1);
    expect(diags.single.code, 'invalidRef');
    expect(diags.single.severity, JsonSchemaDiagnosticSeverity.warning);
  });

  test('combinators: allOf, anyOf, oneOf, not, if/then', () {
    final doc = JsonDocument.parse({'v': 5});
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            'v': {
              'anyOf': [
                {'type': 'string'},
                {'minimum': 10},
              ],
            },
          },
        }),
      ),
      ['anyOf@\$[\'v\']'],
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            'v': {
              'oneOf': [
                {'type': 'number'},
                {'minimum': 0},
              ],
            },
          },
        }),
      ),
      ['oneOf@\$[\'v\']'],
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            'v': {
              'not': {'type': 'number'},
            },
          },
        }),
      ),
      ['not@\$[\'v\']'],
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {
            'v': {
              'if': {'minimum': 0},
              'then': {'maximum': 3},
            },
          },
        }),
      ),
      ['maximum@\$[\'v\']'],
    );
  });

  test('const deep equality and false schema', () {
    final doc = JsonDocument.parse({
      'v': [1, 2],
    });
    expect(
      validateJsonSchema(doc, {
        'properties': {
          'v': {
            'const': [1, 2],
          },
        },
      }),
      isEmpty,
    );
    expect(
      _codes(
        validateJsonSchema(doc, {
          'properties': {'v': false},
        }),
      ),
      ['falseSchema@\$[\'v\']'],
    );
  });

  test('array prefixItems and items:false', () {
    final doc = JsonDocument.parse(['a', 2, 'extra']);
    final diags = validateJsonSchema(doc, {
      'prefixItems': [
        {'type': 'string'},
        {'type': 'number'},
      ],
      'items': false,
    });
    expect(_codes(diags), ['items@\$[2]']);
  });

  test('additionalProperties as schema', () {
    final doc = JsonDocument.parse({'known': 1, 'other': 'x'});
    final diags = validateJsonSchema(doc, {
      'properties': {'known': {}},
      'additionalProperties': {'type': 'number'},
    });
    expect(_codes(diags), ['type@\$[\'other\']']);
  });

  test('schemaForNode follows properties, items, and refs', () {
    final schema = {
      'type': 'array',
      'items': {r'$ref': r'#/$defs/item'},
      r'$defs': {
        'item': {
          'type': 'object',
          'properties': {
            'role': {
              'enum': ['a', 'b'],
            },
          },
        },
      },
    };
    final doc = JsonDocument.parse([
      {'role': 'a'},
    ]);
    final role = doc.nodeAtPath([0, 'role'])!;
    final found = resolveSchemaForNode(doc, role, schema) as Map;
    expect(found['enum'], ['a', 'b']);
    expect(propertySchemaForKey(schema['items'], 'role', schema), isNotNull);
  });

  test('diagnostics carry node ids matching the document', () {
    final doc = JsonDocument.parse({'age': -1});
    final diags = validateJsonSchema(doc, {
      'properties': {
        'age': {'minimum': 0},
      },
    });
    expect(diags.single.nodeId, doc.nodeAtPath(['age'])!.id);
  });
}
