import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/json_decoder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Numbers a Dart `num` would rewrite, overflow, or round.
const _numbers = [
  '12345678901234567890',
  '-98765432109876543210.10',
  '0.1000000000000000055511151231257827',
  '1.0',
  '1.10',
  '1.00',
  '1e2',
  '1E+2',
  '-0',
  '-0.0',
  '1e400',
  '-1e-400',
  '9007199254740993',
  '0',
  '42',
  '2.5',
];

String get _source => '[${_numbers.join(',')}]';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SizedBox(width: 900, height: 700, child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

JsonDocumentController _controller(String source) {
  final controller = JsonDocumentController()..load(source);
  addTearDown(controller.dispose);
  return controller;
}

JsonNode _at(JsonDocument document, Object segment) => document.nodes
    .firstWhere((node) => node.key == segment || node.arrayIndex == segment);

void main() {
  group('JsonNumber', () {
    test('keeps the source and exposes the nearest num', () {
      final number = JsonNumber('12345678901234567890');
      expect(number.source, '12345678901234567890');
      expect('$number', '12345678901234567890');
      expect(number.value, 12345678901234567890.0);
      expect(jsonEncode({'n': JsonNumber('1.50')}), '{"n":1.5}');
      expect(jsonEncode(JsonNumber('1e400')), 'null');
    });

    test('is compared by its source', () {
      expect(JsonNumber('1.0'), JsonNumber('1.0'));
      expect(JsonNumber('1.0').hashCode, JsonNumber('1.0').hashCode);
      expect(JsonNumber('1.0'), isNot(JsonNumber('1.00')));
    });

    test('rejects text that is not a JSON number', () {
      for (final text in ['', '01', '+1', '.5', '1.', '0x1F', 'NaN', ' 1']) {
        expect(() => JsonNumber(text), throwsFormatException, reason: text);
      }
    });
  });

  group('decoder', () {
    test('agrees with jsonDecode on valid and invalid input', () {
      final random = math.Random(7);
      const seeds = [
        '{"a":[1,2.5,-3e2,true,null,"x\\n\\u00e9\\ud83d"],"b":{"c":{}}}',
        '[[[]],{"k":"v"},0,-0.5,1E+3]',
        '  {"a" : 1 , "a" : 2}  ',
        '"abc"',
        '[1,2',
      ];
      const inserts = '{}[]:,"\\ue01-.E+tn \n\u0001a';
      for (var i = 0; i < 20000; i++) {
        var text = seeds[random.nextInt(seeds.length)];
        for (var k = random.nextInt(3); k > 0; k--) {
          final at = random.nextInt(text.length);
          final insert = inserts[random.nextInt(inserts.length)];
          text = switch (random.nextInt(3)) {
            0 => text.replaceRange(at, at, insert),
            1 when text.length > 1 => text.replaceRange(at, at + 1, ''),
            _ => text.replaceRange(at, at + 1, insert),
          };
        }
        Object? expected;
        var valid = true;
        try {
          expected = jsonDecode(text);
        } on FormatException {
          valid = false;
        }
        if (valid) {
          expect(
            jsonEncode(decodeJson(text)),
            jsonEncode(expected),
            reason: text,
          );
        } else {
          expect(() => decodeJson(text), throwsFormatException, reason: text);
        }
      }
    });

    test('reports where the source is invalid', () {
      Matcher failsAt(int offset) => throwsA(
        isA<FormatException>().having((e) => e.offset, 'offset', offset),
      );
      expect(() => decodeJson('{"a":1,}'), failsAt(7));
      expect(() => decodeJson('[1,2'), failsAt(4));
      expect(() => decodeJson('[tru]'), failsAt(1));
      expect(() => decodeJson('{"a":01}'), failsAt(6));
    });
  });

  group('documents', () {
    test('write every number back as it was read', () {
      final document = JsonDocument.parse(_source);
      expect(document.encode(), _source);
      expect(
        document.encode(indent: '  '),
        '[\n${_numbers.map((n) => '  $n').join(',\n')}\n]',
      );
      for (var i = 0; i < _numbers.length; i++) {
        final node = _at(document, i);
        expect(node.kind, JsonNodeKind.number);
        expect(node.numberText, _numbers[i]);
        expect(node.value, num.parse(_numbers[i]));
        expect(document.encodeNode(node), _numbers[i]);
      }
    });

    test('hand out plain nums unless exact numbers are requested', () {
      final document = JsonDocument.parse('{"id":12345678901234567890,"n":1}');
      expect(document.toJson(), {'id': 12345678901234567890.0, 'n': 1});
      expect((document.toJson()! as Map)['id'], isA<num>());
      expect(document.toJson(exactNumbers: true), {
        'id': JsonNumber('12345678901234567890'),
        'n': 1,
      });
      expect(document.root!.numberText, isNull);
      expect(_at(document, 'n').numberText, '1');
    });

    test('round trip exact values through fromValue', () {
      final document = JsonDocument.parse(_source);
      final copy = JsonDocument.fromValue(document.toJson(exactNumbers: true));
      expect(copy.encode(), _source);
    });

    test('keep numbers inside expanded JSON strings', () {
      final document = JsonDocument.parse(
        r'{"payload":"{\"id\":12345678901234567890,\"v\":1.10}"}',
        parseNestedJsonStrings: true,
      );
      expect(_at(document, 'id').numberText, '12345678901234567890');
      expect(
        document.encode(),
        r'{"payload":"{\"id\":12345678901234567890,\"v\":1.10}"}',
      );
    });
  });

  group('edits', () {
    test('leave every other number alone', () {
      final controller = _controller('{"id":12345678901234567890,"name":"a"}');
      controller.setValue(_at(controller.document, 'name').id, 'b');
      expect(
        controller.document.encode(),
        '{"id":12345678901234567890,"name":"b"}',
      );
      controller.undo();
      expect(
        controller.document.encode(),
        '{"id":12345678901234567890,"name":"a"}',
      );
    });

    test('accept a JsonNumber and report the nearest num', () {
      final controller = _controller('{"id":1}');
      final edit = JsonSetValueEdit(
        targetId: _at(controller.document, 'id').id,
        value: {
          'big': [JsonNumber('12345678901234567890')],
        },
      );
      expect(edit.value, {
        'big': [12345678901234567890.0],
      });
      expect(controller.applyEdit(edit).applied, isTrue);
      expect(
        controller.document.encode(),
        '{"id":{"big":[12345678901234567890]}}',
      );
    });

    test('copy, move, and extract exact numbers', () {
      final controller = _controller(
        '{"a":{"id":12345678901234567890},"b":1.10}',
      );
      controller.duplicate(_at(controller.document, 'a').id);
      expect(
        '12345678901234567890'.allMatches(controller.document.encode()),
        hasLength(2),
      );
      controller.undo();
      controller.extractSubtree(_at(controller.document, 'a').id);
      expect(controller.document.encode(), '{"id":12345678901234567890}');
    });

    test('sort by value, telling neighbouring large integers apart', () {
      final controller = _controller(
        '[12345678901234567891,1e2,12345678901234567890,2.50,-0.0]',
      );
      controller.sortChildren(
        controller.document.root!.id,
        mode: JsonSortMode.byValues,
      );
      expect(
        controller.document.encode(),
        '[-0.0,2.50,1e2,12345678901234567890,12345678901234567891]',
      );
    });
  });

  group('panes', () {
    const source =
        '{"rows":[{"id":12345678901234567890,"v":1.10},{"id":2,"v":1e2}]}';

    testWidgets('Tree shows, finds, and copies the exact text', (tester) async {
      final document = _controller(source);
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      session.expandAll();
      await _pump(
        tester,
        JsonTree.controlled(
          document: document,
          session: session,
          readOnly: false,
        ),
      );
      expect(
        find.textContaining('12345678901234567890', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('1.10', findRichText: true), findsOneWidget);
      session.search('4567890');
      await tester.pumpAndSettle();
      expect(session.visibleMatchCount, 1);
      session.search('1e2');
      await tester.pumpAndSettle();
      expect(session.visibleMatchCount, 1);
    });

    testWidgets('Tree inline editing keeps every typed digit', (tester) async {
      final document = _controller('{"id":12345678901234567890}');
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonTree.controlled(
          document: document,
          session: session,
          readOnly: false,
        ),
      );
      session.beginEdit(_at(document.document, 'id').id);
      await tester.pumpAndSettle();
      final field = find.byType(EditableText).last;
      expect(
        tester.widget<EditableText>(field).controller.text,
        '12345678901234567890',
      );
      await tester.enterText(field, '12345678901234567899.50');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(document.document.encode(), '{"id":12345678901234567899.50}');
    });

    testWidgets('Tree replace rewrites the exact text', (tester) async {
      final document = _controller('{"id":12345678901234567890}');
      final session = JsonTreeSession(document: document);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonTree.controlled(
          document: document,
          session: session,
          readOnly: false,
        ),
      );
      session.search('7890');
      await tester.pumpAndSettle();
      session.replaceAll('7891');
      await tester.pumpAndSettle();
      expect(document.document.encode(), '{"id":12345678911234567891}');
    });

    testWidgets('Code formats and applies without changing a number', (
      tester,
    ) async {
      final document = _controller(source);
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonCode.controlled(
          document: document,
          session: session,
          readOnly: false,
        ),
      );
      final field = find.byType(EditableText).last;
      final text = tester.widget<EditableText>(field).controller.text;
      expect(text, document.document.encode(indent: '  '));

      expect(session.minify().succeeded, isTrue);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(field).controller.text, source);
      expect(session.format().succeeded, isTrue);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(field).controller.text, text);

      const edited = '{"id":1e400,"v":[12345678901234567899,1.0]}';
      await tester.enterText(field, edited);
      await tester.pumpAndSettle();
      expect(session.apply().succeeded, isTrue);
      await tester.pumpAndSettle();
      expect(document.document.encode(), edited);
    });

    testWidgets('Code applies a change that only a num would hide', (
      tester,
    ) async {
      final document = _controller('[12345678901234567890]');
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonCode.controlled(
          document: document,
          session: session,
          readOnly: false,
        ),
      );
      await tester.enterText(
        find.byType(EditableText).last,
        '[12345678901234567891]',
      );
      await tester.pumpAndSettle();
      expect(session.apply().succeeded, isTrue);
      expect(document.document.encode(), '[12345678901234567891]');
    });

    testWidgets('Table shows and sorts exact numbers', (tester) async {
      final document = _controller(
        '[{"id":12345678901234567891},{"id":3.50},{"id":12345678901234567890}]',
      );
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonTable.controlled(document: document, session: session),
      );
      expect(find.text('3.50', findRichText: true), findsOneWidget);
      session.setSort(session.columns.single.id, ascending: true);
      await tester.pumpAndSettle();
      double top(String text) =>
          tester.getTopLeft(find.text(text, findRichText: true)).dy;
      expect(top('3.50'), lessThan(top('12345678901234567890')));
      expect(
        top('12345678901234567890'),
        lessThan(top('12345678901234567891')),
      );
    });
  });
}
