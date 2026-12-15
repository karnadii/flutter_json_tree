// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/json_schema.dart';
import 'package:material_ui/material_ui.dart';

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
    final doc = JsonDocument.fromValue({
      'name': 'Ada',
      'age': 36,
      'role': 'admin',
      'tags': ['a', 'b'],
    });
    expect(validateJsonSchema(doc, userSchema), isEmpty);
  });

  test('type, required, additionalProperties, enum, bounds', () {
    final doc = JsonDocument.fromValue({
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
    final doc = JsonDocument.fromValue({'n': 5});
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
    final doc = JsonDocument.fromValue({'s': 'abc'});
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
    final doc = JsonDocument.fromValue({'v': 1.5});
    // 'integer' is a JSON Schema type name; our nodes report 'number', and
    // the validator accepts any number for 'integer' in v1 only when whole.
    final diags = validateJsonSchema(doc, {
      'properties': {
        'v': {'type': 'integer'},
      },
    });
    expect(_codes(diags), ['type@\$[\'v\']']);

    final whole = JsonDocument.fromValue({'v': 2});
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
    final good = JsonDocument.fromValue({
      'value': 1,
      'next': {'value': 2},
    });
    expect(validateJsonSchema(good, schema), isEmpty);

    final bad = JsonDocument.fromValue({
      'value': 1,
      'next': {'value': 'x'},
    });
    expect(_codes(validateJsonSchema(bad, schema)), [
      'type@\$[\'next\'][\'value\']',
    ]);
  });

  test('unresolvable and remote refs warn once', () {
    final doc = JsonDocument.fromValue([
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

  test('CORE-03 reference cycles warn with a distinct code', () {
    final doc = JsonDocument.fromValue({'v': 1});
    final schema = {
      '\$defs': {
        'a': {'\$ref': '#/\$defs/b'},
        'b': {'\$ref': '#/\$defs/a'},
      },
      'properties': {
        'v': {'\$ref': '#/\$defs/a'},
      },
    };
    final diags = validateJsonSchema(doc, schema);
    expect(diags, hasLength(1));
    expect(diags.single.code, 'refCycle');
    expect(diags.single.severity, JsonSchemaDiagnosticSeverity.warning);
  });

  test(
    'CORE-03 an over-long reference chain reports the hop limit, not a cycle',
    () {
      final definitions = <String, Object?>{
        for (var i = 0; i < 80; i++) 'r$i': {'\$ref': '#/\$defs/r${i + 1}'},
        'r80': {'type': 'string'},
      };
      final document = JsonDocument.fromValue(1);
      final diags = validateJsonSchema(document, {
        '\$defs': definitions,
        '\$ref': '#/\$defs/r0',
      });
      expect(diags.map((d) => d.code), ['refHopLimit']);
    },
  );

  test('legal recursive refs still validate children', () {
    final schema = {
      '\$defs': {
        'node': {
          'type': 'object',
          'properties': {
            'next': {'\$ref': '#/\$defs/node'},
          },
        },
      },
      '\$ref': '#/\$defs/node',
    };
    final document = JsonDocument.fromValue({
      'next': {'next': 7},
    });
    expect(_codes(validateJsonSchema(document, schema)), [
      'type@\$[\'next\'][\'next\']',
    ]);
  });

  test('CORE-03 diagnostics follow current row order after a move', () {
    final document = JsonDocument.fromValue([1, 2, 3]);
    final root = document.root!;
    final third = document.nodeAtPath([2])!;
    final reordered = document
        .applyEdit(
          JsonMoveEdit(targetId: third.id, newParentId: root.id, index: 0),
        )
        .document;

    final diags = validateJsonSchema(reordered, {
      'items': {'type': 'string'},
    });
    expect(diags.map((d) => d.path), ['\$[0]', '\$[1]', '\$[2]']);
    expect(diags.first.nodeId, third.id);
    expect(
      [for (final d in diags) reordered.nodeById(d.nodeId!)!.flatIndex],
      [1, 2, 3],
    );
  });

  test('diagnostics sort by row, then severity, then code', () {
    final document = JsonDocument.fromValue({'a': 1, 'b': 2});
    final schema = {
      'type': 42,
      'minProperties': 5,
      'properties': {
        'b': {'type': 'string'},
        'a': {'type': 'string'},
      },
    };
    final diags = validateJsonSchema(document, schema);
    // Both root problems share the root row; the error sorts first.
    expect(_codes(diags), [
      'minProperties@\$',
      'invalidSchema@\$',
      'type@\$[\'a\']',
      'type@\$[\'b\']',
    ]);
    expect(
      _codes(validateJsonSchema(document, schema)),
      _codes(diags),
      reason: 'repeated validation must order identically',
    );
  });

  test('CORE-03 an empty document returns an unmodifiable empty list', () {
    final diags = validateJsonSchema(JsonDocument.empty(), {'type': 'object'});
    expect(diags, isEmpty);
    const diagnostic = JsonSchemaDiagnostic(
      nodeId: null,
      path: '\$',
      severity: JsonSchemaDiagnosticSeverity.error,
      code: 'type',
      message: 'unused',
    );
    expect(() => diags.add(diagnostic), throwsUnsupportedError);
  });

  test('combinators: allOf, anyOf, oneOf, not, if/then', () {
    final doc = JsonDocument.fromValue({'v': 5});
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
    final doc = JsonDocument.fromValue({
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
    final doc = JsonDocument.fromValue(['a', 2, 'extra']);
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
    final doc = JsonDocument.fromValue({'known': 1, 'other': 'x'});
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
    final doc = JsonDocument.fromValue([
      {'role': 'a'},
    ]);
    final role = doc.nodeAtPath([0, 'role'])!;
    final found = resolveSchemaForNode(doc, role, schema) as Map;
    expect(found['enum'], ['a', 'b']);
    expect(propertySchemaForKey(schema['items'], 'role', schema), isNotNull);
  });

  test('diagnostics carry node ids matching the document', () {
    final doc = JsonDocument.fromValue({'age': -1});
    final diags = validateJsonSchema(doc, {
      'properties': {
        'age': {'minimum': 0},
      },
    });
    expect(diags.single.nodeId, doc.nodeAtPath(['age'])!.id);
  });

  group('JsonTreeSession schema validation', () {
    final schema = {
      'type': 'object',
      'properties': {
        'age': {'minimum': 0},
        'name': {'type': 'string'},
      },
      'required': ['name'],
    };

    test('diagnostics computed on load and cleared by fixes', () {
      final document = JsonDocumentController(schema: schema)
        ..loadValue({'age': -1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      expect(controller.hasDiagnostics, isTrue);
      expect(controller.errorCount, 2); // required name + age minimum
      final age = controller.document.nodeAtPath(['age'])!;
      expect(controller.diagnosticsForNode(age).single.code, 'minimum');

      document.setValue(age.id, 5);
      expect(controller.errorCount, 1);

      expect(document.undo(), isTrue);
      expect(controller.errorCount, 2);
    });

    test('setting and clearing schema revalidates', () {
      final document = JsonDocumentController()..loadValue({'age': -1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      expect(controller.diagnostics, isEmpty);

      document.schema = schema;
      expect(controller.errorCount, 2);

      document.schema = null;
      expect(controller.diagnostics, isEmpty);
      expect(controller.errorCount, 0);
    });

    test('next/previous diagnostic cycles through errors', () {
      final document = JsonDocumentController(schema: schema)
        ..loadValue({'age': -1, 'name': 3});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      // Errors: minimum on age, then type on name (document order).
      expect(controller.errorCount, 2);

      expect(controller.nextDiagnostic(), isTrue);
      var revealed = controller.takeRevealId();
      expect(controller.document.nodeById(revealed!)!.path, contains('age'));
      expect(controller.nextDiagnostic(), isTrue);
      revealed = controller.takeRevealId();
      expect(controller.document.nodeById(revealed!)!.path, contains('name'));
      // Wraps to the first error again.
      expect(controller.nextDiagnostic(), isTrue);
      revealed = controller.takeRevealId();
      expect(controller.document.nodeById(revealed!)!.path, contains('age'));

      expect(controller.previousDiagnostic(), isTrue);
      revealed = controller.takeRevealId();
      expect(controller.document.nodeById(revealed!)!.path, contains('name'));
    });

    test('warnings are skipped unless errorsOnly is false', () {
      final document =
          JsonDocumentController(
            schema: {
              'items': {r'$ref': '#/missing'},
            },
          )..loadValue([
            {'a': 1},
          ]);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      expect(controller.warningCount, 1);
      expect(controller.errorCount, 0);
      expect(controller.nextDiagnostic(), isFalse);
      expect(controller.nextDiagnostic(errorsOnly: false), isTrue);
    });
  });

  group('schema UI', () {
    final schema = {
      'type': 'object',
      'properties': {
        'age': {'minimum': 0},
      },
      'required': ['name'],
    };

    Future<JsonTreeSession> pumpTree(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final document = JsonDocumentController(schema: schema)
        ..loadValue({'age': -1, 'name': 'Ada'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('leaf errors squiggle the value and announce the problem', (
      tester,
    ) async {
      await pumpTree(tester);
      // No badge for a leaf-value problem; the value token is squiggled.
      expect(find.byIcon(Icons.error_rounded), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'age.*at least 0')), findsOneWidget);
      final squiggled = tester.widgetList<RichText>(find.byType(RichText)).any((
        rich,
      ) {
        bool walk(InlineSpan span) {
          if (span is! TextSpan) return false;
          if ((span.text ?? '').contains('-1') &&
              span.style?.decorationStyle == TextDecorationStyle.wavy) {
            return true;
          }
          return span.children?.any(walk) ?? false;
        }

        return walk(rich.text);
      });
      expect(squiggled, isTrue);
    });

    testWidgets('collection problems keep the row badge', (tester) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final document = JsonDocumentController(
        schema: {
          'type': 'object',
          'required': ['email'],
        },
      )..loadValue({'name': 'Ada'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.error_rounded), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'Missing required property')),
        findsOneWidget,
      );
    });

    testWidgets('badge stays clear of row actions on hover', (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final document = JsonDocumentController(
        schema: {
          'type': 'object',
          'required': ['email'],
        },
      )..loadValue({'name': 'Ada'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              readOnly: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rootRow = find.byKey(ValueKey(controller.document.root!.id));
      // Hover the row so the overlay row actions appear at the far edge.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: tester.getCenter(rootRow));
      await gesture.moveTo(tester.getCenter(rootRow));
      await tester.pumpAndSettle();

      final badgeRect = tester.getRect(find.byIcon(Icons.error_rounded));
      final rowRect = tester.getRect(rootRow);
      // The badge hugs the row text and must not reach into the action
      // overlay zone at the trailing edge.
      expect(badgeRect.right, lessThan(rowRect.right - 40));
      await gesture.removePointer();
    });

    testWidgets('badge hover shows exactly one tooltip', (tester) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final document = JsonDocumentController(
        schema: {
          'type': 'object',
          'required': ['email'],
        },
      )..loadValue({'name': 'Ada'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final badgeCenter = tester.getCenter(find.byIcon(Icons.error_rounded));
      final textCenter = tester.getCenter(find.textContaining('Ada'));
      int emailTexts() =>
          find.textContaining('Missing required').evaluate().length;

      // Directly onto the badge: its tooltip owns the message (exactly one).
      await gesture.addPointer(location: badgeCenter);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(emailTexts(), 1);

      // Sliding back to the row text swaps to the row tooltip (no badge
      // problems ride it), without leaving the row.
      await gesture.moveTo(textCenter);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(emailTexts(), 0);

      // Sliding back onto the badge re-arms its tooltip immediately.
      await gesture.moveTo(badgeCenter);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(emailTexts(), 1);

      await gesture.removePointer();
    });

    testWidgets('hover tooltip explains squiggled problems', (tester) async {
      await pumpTree(tester);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final center = tester.getCenter(find.textContaining('-1'));
      await gesture.addPointer(location: center);
      await gesture.moveTo(center);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.textContaining('at least 0'), findsWidgets);
      await gesture.removePointer();
    });

    // Deep-document navigation: the only error sits far below the fold, so
    // reaching it proves reveal/scroll worked.
    Future<JsonTreeSession> pumpDeepTree(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final document =
          JsonDocumentController(
            schema: {
              'type': 'object',
              'properties': {
                'items': {
                  'type': 'array',
                  'items': {
                    'type': 'object',
                    'properties': {
                      'age': {'minimum': 0},
                    },
                  },
                },
              },
            },
          )..loadValue({
            'items': [
              for (var i = 0; i < 100; i++) {'age': i == 90 ? -1 : i},
            ],
          });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.expandAll();
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('Next problem menu item reveals the error row', (tester) async {
      final controller = await pumpDeepTree(tester);
      expect(find.textContaining('-1'), findsNothing);

      final firstRow = find.byKey(
        ValueKey(controller.document.nodeAtPath(['items'])!.id),
      );
      await tester.tapAt(
        tester.getCenter(firstRow),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(find.text('Next problem'), findsOneWidget);

      await tester.tap(find.text('Next problem'));
      await tester.pumpAndSettle();
      expect(find.textContaining('-1'), findsWidgets);
    });

    testWidgets('modal editor offers enum chips for schema enums', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final document = JsonDocumentController(
        schema: {
          'properties': {
            'role': {
              'enum': ['admin', 'user', 'guest'],
            },
          },
        },
      )..loadValue({'role': 'user'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              readOnly: false,
              options: JsonTreeOptions(
                editorPresentation: JsonTreeEditorPresentation.modal,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final role = controller.document.nodeAtPath(['role'])!;
      await tester.tap(find.byKey(ValueKey(role.id)));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.text('Allowed values'), findsOneWidget);
      await tester.tap(find.text('guest'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('jsonTreeNodeEditorSave')));
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath(['role'])!.value, 'guest');
    });

    testWidgets('inline editor offers enum dropdown for schema enums', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final document = JsonDocumentController(
        schema: {
          'properties': {
            'role': {
              'enum': ['admin', 'user', 'guest'],
            },
          },
        },
      )..loadValue({'role': 'user'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              readOnly: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final role = controller.document.nodeAtPath(['role'])!;
      await tester.tap(find.byKey(ValueKey(role.id)));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_drop_down_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_drop_down_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('guest').last);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath(['role'])!.value, 'guest');
    });

    testWidgets('insert editor offers required-property hints', (tester) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final document = JsonDocumentController(
        schema: {
          'type': 'object',
          'required': ['name', 'email'],
          'properties': {
            'name': {'type': 'string'},
            'email': {'type': 'string', 'minLength': 3},
          },
        },
      )..loadValue({'name': 'Ada'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              readOnly: false,
              options: JsonTreeOptions(
                editorPresentation: JsonTreeEditorPresentation.modal,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final root = find.byKey(ValueKey(controller.document.root!.id));
      await tester.tapAt(
        tester.getCenter(root),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insert'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insert inside'));
      await tester.pumpAndSettle();

      expect(find.text('+email'), findsOneWidget);
      await tester.tap(find.text('+email'));
      await tester.pumpAndSettle();
      final keyField = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonTreeNodeEditorKeyField')),
      );
      expect(keyField.controller!.text, 'email');

      await tester.tap(find.byKey(const ValueKey('jsonTreeNodeEditorSave')));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath(['email'])!.value, '');
    });

    testWidgets('F8 jumps to the next problem', (tester) async {
      final controller = await pumpDeepTree(tester);
      expect(find.textContaining('-1'), findsNothing);

      await tester.tap(find.byKey(ValueKey(controller.document.root!.id)));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      expect(find.textContaining('-1'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
