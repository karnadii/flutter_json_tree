import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _source = '{\n  "a": 1,\n  "b": [{"id": 1, "id": 2}],\n  "a": 3\n}';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SizedBox(width: 900, height: 600, child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _warning => find.textContaining('repeated keys, the first is "id"');

void main() {
  group('JsonDocument.duplicateKeys', () {
    test('lists repeats in source order with their position', () {
      final document = JsonDocument.parse(_source);
      expect(document.encode(), '{"a":3,"b":[{"id":2}]}');
      expect(document.duplicateKeys, const [
        JsonDuplicateKey(path: ['b', 0, 'id'], offset: 30, line: 3, column: 19),
        JsonDuplicateKey(path: ['a'], offset: 43, line: 4, column: 3),
      ]);
      expect(document.duplicateKeys.first.key, 'id');
      expect(_source.substring(43), startsWith('"a"'));
    });

    test('compares keys after decoding escapes', () {
      final document = JsonDocument.parse(r'{"a":1,"\u0061":2}');
      expect(document.duplicateKeys.single.path, ['a']);
    });

    test('is empty without repeats and for wrapped values', () {
      expect(JsonDocument.parse('{"a":{"a":1}}').duplicateKeys, isEmpty);
      expect(JsonDocument.fromValue(const {'a': 1}).duplicateKeys, isEmpty);
      expect(JsonDocument.empty().duplicateKeys, isEmpty);
    });

    test('is capped for sources with many repeats', () {
      final source = '{${List.filled(5000, '"k":1').join(',')}}';
      expect(JsonDocument.parse(source).duplicateKeys, hasLength(100));
    });
  });

  test('the warning names the first key and its position', () {
    const strings = JsonEditorStrings.defaults;
    JsonDuplicateKey at(String key) =>
        JsonDuplicateKey(path: [key], offset: 9, line: 2, column: 5);
    expect(
      strings.duplicateKeysWarning([at('id')]),
      '"id" appears more than once (Ln 2, Col 5). Only its last value is kept.',
    );
    expect(
      strings.duplicateKeysWarning([at('{count}'), at('b')]),
      '2 repeated keys, the first is "{count}" (Ln 2, Col 5). '
      'Only the last value of each is kept.',
    );
    expect(
      strings.duplicateKeysWarning([at('x' * 90)]),
      startsWith('"${'x' * 40}…"'),
    );
  });

  for (final (name, pane) in <(String, Widget)>[
    ('Tree', const JsonTree.source(source: _source)),
    ('Code', const JsonCode.source(source: _source)),
    ('Table', const JsonTable.source(source: _source)),
  ]) {
    testWidgets('$name warns until dismissed', (tester) async {
      await _pump(tester, pane);
      expect(_warning, findsOneWidget);
      await tester.tap(find.byTooltip(JsonEditorStrings.defaults.close));
      await tester.pumpAndSettle();
      expect(_warning, findsNothing);
    });
  }

  testWidgets('a dismissal holds across modes and ends with a new load', (
    tester,
  ) async {
    final document = JsonDocumentController()..load(_source);
    final controller = JsonEditorController(document: document);
    addTearDown(document.dispose);
    addTearDown(controller.dispose);
    await _pump(tester, JsonEditor.controlled(controller: controller));
    expect(_warning, findsOneWidget);
    controller.requestMode(JsonEditorMode.table);
    await tester.pumpAndSettle();
    expect(_warning, findsOneWidget);
    await tester.tap(find.byTooltip(JsonEditorStrings.defaults.close));
    controller.requestMode(JsonEditorMode.tree);
    await tester.pumpAndSettle();
    expect(_warning, findsNothing);
    document.load(_source);
    await tester.pumpAndSettle();
    expect(_warning, findsOneWidget);
  });

  testWidgets('the Code status bar points at a key repeated in the draft', (
    tester,
  ) async {
    await _pump(
      tester,
      const JsonCode.source(source: '{"a": 1}', readOnly: false),
    );
    final field = find.byType(EditableText).last;
    EditableText editor() => tester.widget<EditableText>(field);
    expect(find.text('Valid JSON'), findsOneWidget);

    await tester.enterText(field, '{"a": 1,\n "a": 2}');
    await tester.pumpAndSettle();
    expect(find.text('Duplicate key'), findsOneWidget);
    expect(find.text(' (Ln 2, Col 2)'), findsOneWidget);
    await tester.tap(find.text('Duplicate key'));
    await tester.pumpAndSettle();
    expect(editor().controller.selection.extentOffset, 10);

    await tester.enterText(field, '{"a": 1,\n "b": 2}');
    await tester.pumpAndSettle();
    expect(find.text('Duplicate key'), findsNothing);
    expect(find.text('Valid JSON'), findsOneWidget);
  });
}
