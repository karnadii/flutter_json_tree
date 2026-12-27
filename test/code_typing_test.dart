import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_code_typing.dart';

/// Reads `|` as the caret and `‹…›` as the selection.
TextEditingValue _value(String marked) {
  final caret = marked.indexOf('|');
  if (caret != -1) {
    return TextEditingValue(
      text: marked.replaceFirst('|', ''),
      selection: TextSelection.collapsed(offset: caret),
    );
  }
  final start = marked.indexOf('‹');
  final end = marked.indexOf('›') - 1;
  return TextEditingValue(
    text: marked.replaceAll(RegExp('[‹›]'), ''),
    selection: TextSelection(baseOffset: start, extentOffset: end),
  );
}

String _marked(TextEditingValue value) {
  final selection = value.selection;
  final text = value.text;
  if (selection.isCollapsed) {
    return text.replaceRange(selection.start, selection.start, '|');
  }
  return '${text.substring(0, selection.start)}‹'
      '${text.substring(selection.start, selection.end)}›'
      '${text.substring(selection.end)}';
}

JsonTypingFormatter _formatter({
  bool autoIndent = true,
  bool closePairs = true,
}) => JsonTypingFormatter(
  indent: '  ',
  autoIndent: autoIndent,
  closePairs: closePairs,
);

/// What a keyboard sends for each character of [keys]; `<` is Backspace.
String _type(String before, String keys, {JsonTypingFormatter? formatter}) {
  final typing = formatter ?? _formatter();
  var value = _value(before);
  for (final key in keys.split('')) {
    final TextSelection(:start, :end) = value.selection;
    final erases = key == '<';
    final from = erases && start == end ? start - 1 : start;
    final inserted = erases ? '' : key;
    value = typing.formatEditUpdate(
      value,
      TextEditingValue(
        text: value.text.replaceRange(from, end, inserted),
        selection: TextSelection.collapsed(offset: from + inserted.length),
      ),
    );
  }
  return _marked(value);
}

void main() {
  group('pairs', () {
    test('an opening bracket or quote brings the closing one', () {
      expect(_type('|', '{'), '{|}');
      expect(_type('|', '['), '[|]');
      expect(_type('{|}', '"'), '{"|"}');
      expect(_type('[1, |, 2]', '{'), '[1, {|}, 2]');
      expect(_type('{"a": |\n}', '['), '{"a": [|]\n}');
    });

    test('a whole object can be typed without the closing keys', () {
      expect(_type('|', '{"a": [1, "b'), '{"a": [1, "b|"]}');
    });

    test('and with them, without anything twice', () {
      expect(
        _type('|', '{"a": [1, "b"], "c": {}}'),
        '{"a": [1, "b"], "c": {}}|',
      );
    });

    test('nothing is added in front of a value or a word', () {
      expect(_type('[|1]', '['), '[[|1]');
      expect(_type('{|"a": 1}', '{'), '{{|"a": 1}');
      expect(_type('[|abc]', '"'), '["|abc]');
      expect(_type('[abc|]', '"'), '[abc"|]');
    });

    test('brackets inside a string are text', () {
      expect(_type('["|"]', '{['), '["{[|"]');
      expect(_type('["a {|}"]', '}'), '["a {}|}"]');
      expect(_type(r'["a\|"]', '"'), r'["a\"|"]');
    });

    test('the closing key moves past the one that is there', () {
      expect(_type('{|}', '}'), '{}|');
      expect(_type('["a|"]', '"]'), '["a"]|');
      expect(_type('{|]', '}'), '{}|]');
    });

    test('Backspace takes an empty pair away as a whole', () {
      expect(_type('[{|}]', '<'), '[|]');
      expect(_type('["|"]', '<'), '[|]');
      expect(_type('["a"|"b"]', '<'), '["a|"b"]');
      expect(_type('["{|}"]', '<'), '["|}"]');
      expect(_type('[1|]', '<'), '[|]');
    });

    test('a pair goes around the selected text', () {
      expect(_type('[‹abc›]', '"'), '["‹abc›"]');
      expect(_type('‹1, 2›', '['), '[‹1, 2›]');
      expect(_type('‹"a": 1›', '{'), '{‹"a": 1›}');
      // Quotes around a string would break it, so they replace it.
      expect(_type('[‹"a"›]', '"'), '["|]');
    });

    test('single quotes become double quotes', () {
      expect(_type('{|}', "'a'"), '{"a\'|"}');
      expect(_type('["it|"]', "'"), '["it\'|"]');
      expect(
        _type('[|]', "'", formatter: _formatter(closePairs: false)),
        '["|]',
      );
    });

    test('closePairs false leaves the keys alone', () {
      final formatter = _formatter(closePairs: false);
      expect(_type('|', '{"', formatter: formatter), '{"|');
      expect(_type('{|}', '}<', formatter: formatter), '{|}');
      expect(_type('{|}', '<', formatter: formatter), '|}');
    });
  });

  group('lines', () {
    test('a new line starts below the one before it', () {
      expect(_type('  "a": 1,|', '\n'), '  "a": 1,\n  |');
      expect(_type('  "a": {|', '\n'), '  "a": {\n    |');
      expect(_type('  "a": {  |', '\n'), '  "a": {  \n    |');
      expect(_type('  "a {|"', '\n'), '  "a {\n  |"');
    });

    test('a pair opens on two lines', () {
      expect(_type('  "a": [|]', '\n'), '  "a": [\n    |\n  ]');
      expect(_type('|', '{\n"a": [\n1'), '{\n  "a": [\n    1|\n  ]\n}');
    });

    test('a closing bracket lines up with its opening one', () {
      expect(_type('{\n  "a": 1\n  |', '}'), '{\n  "a": 1\n}|');
      expect(
        _type('{\n  "a": [\n    1\n\n    |', ']'),
        '{\n  "a": [\n    1\n\n  ]|',
      );
      expect(_type('{\n  "a": {\n    |', '}'), '{\n  "a": {\n  }|');
      expect(_type('{\n|', '}'), '{\n}|');
    });

    test('Backspace goes back one level in the indentation', () {
      expect(_type('{\n    |"a"', '<'), '{\n  |"a"');
      expect(_type('{\n   |"a"', '<'), '{\n  |"a"');
      expect(_type('{\n  "a": |', '<'), '{\n  "a":|');
      expect(_type('["  |"]', '<'), '[" |"]');
    });

    test('autoIndent false leaves lines alone', () {
      final formatter = _formatter(autoIndent: false);
      expect(_type('  {|}', '\n', formatter: formatter), '  {\n|}');
      expect(_type('{\n  |', '}<', formatter: formatter), '{\n  |');
      expect(_type('    |', '<', formatter: formatter), '   |');
    });
  });

  test('pasted and composing text stays as it is', () {
    final formatter = _formatter();
    final before = _value('[|]');
    final pasted = _value('[{"a": "|]');
    expect(formatter.formatEditUpdate(before, pasted), pasted);
    final composing = _value('["|]')
        .copyWith(composing: const TextRange(start: 1, end: 2));
    expect(formatter.formatEditUpdate(before, composing), composing);
  });

  group('jsonBracketsAt', () {
    ({int open, int close})? brackets(String marked) {
      final value = _value(marked);
      return jsonBracketsAt(value.text, value.selection.start);
    }

    test('finds the other bracket from both sides', () {
      const pair = (open: 5, close: 10);
      expect(brackets('{"a":|[1, 2]}'), pair);
      expect(brackets('{"a":[|1, 2]}'), pair);
      expect(brackets('{"a":[1, 2|]}'), pair);
      expect(brackets('{"a":[1, 2]|,"b":1}'), pair);
      expect(brackets('|{"a":[1, 2]}'), (open: 0, close: 11));
    });

    test('takes the one after the caret first', () {
      expect(brackets('[[]|]'), (open: 0, close: 3));
      expect(brackets('[|[]]'), (open: 1, close: 2));
    });

    test('ignores strings and finds nothing for a mistake', () {
      expect(brackets('["]"|]'), (open: 0, close: 4));
      expect(brackets(r'["\"]"|]'), (open: 0, close: 6));
      expect(brackets('["|["]'), isNull);
      expect(brackets('[1|, 2]'), isNull);
      expect(brackets('|[1, 2'), isNull);
      expect(brackets('|[1}'), isNull);
      expect(brackets('1|]'), isNull);
    });
  });

  group('in the editor', () {
    Future<JsonCodeSession> pump(
      WidgetTester tester, {
      JsonCodeOptions options = const JsonCodeOptions(),
      Object? schema,
      Object? data = const <String, Object?>{},
    }) async {
      final document = JsonDocumentController(schema: schema)..loadValue(data);
      final session = JsonCodeSession(document: document);
      addTearDown(document.dispose);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonCode.controlled(
              document: document,
              session: session,
              readOnly: false,
              options: options,
            ),
          ),
        ),
      );
      await tester.showKeyboard(find.byKey(const ValueKey('jsonCodeField')));
      session.setDraft('');
      await tester.pump();
      return session;
    }

    TextEditingController field(WidgetTester tester) => tester
        .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
        .controller!;

    /// One key of a phone keyboard, which only sends the new text.
    Future<void> touchType(WidgetTester tester, String key) async {
      final value = field(tester).value;
      final TextSelection(:start, :end) = value.selection;
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: value.text.replaceRange(start, end, key),
          selection: TextSelection.collapsed(offset: start + key.length),
        ),
      );
      await tester.pump();
    }

    testWidgets('typing on a touch keyboard builds a document', (tester) async {
      final session = await pump(tester);
      for (final key in '{\n"tags": [\n"a'.split('')) {
        await touchType(tester, key);
      }
      expect(field(tester).text, '{\n  "tags": [\n    "a"\n  ]\n}');
      expect(session.apply().succeeded, isTrue);
    });

    testWidgets('one undo takes a pair back', (tester) async {
      final session = await pump(tester);
      await touchType(tester, '[');
      expect(field(tester).text, '[]');
      session.undo();
      await tester.pump();
      expect(field(tester).text, '');
    });

    testWidgets('Backspace on a keyboard removes the pair', (tester) async {
      await pump(tester);
      await touchType(tester, '[');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(field(tester).text, '');
    });

    TextStyle? styleAt(WidgetTester tester, int offset) {
      final span = field(tester).buildTextSpan(
        context: tester.element(find.byType(EditableText)),
        withComposing: false,
      );
      return (span.getSpanForPosition(TextPosition(offset: offset))!
              as TextSpan)
          .style;
    }

    testWidgets('marks both brackets of the pair at the caret', (tester) async {
      final session = await pump(tester);
      session.setDraft('{"a": [1, 2]}');
      await tester.pump();
      field(tester).selection = const TextSelection.collapsed(offset: 6);
      await tester.pump();
      expect(styleAt(tester, 6)?.backgroundColor, isNotNull);
      expect(styleAt(tester, 11)?.backgroundColor, isNotNull);
      expect(styleAt(tester, 0)?.backgroundColor, isNull);

      field(tester).selection = const TextSelection.collapsed(offset: 8);
      await tester.pump();
      expect(styleAt(tester, 6)?.backgroundColor, isNull);
    });

    testWidgets('underlines a mistake and says what it is', (tester) async {
      final session = await pump(tester);
      session.setDraft('[1, 2,]');
      await tester.pump();
      expect(find.text('Extra comma before ] (Ln 1, Col 6)'), findsWidgets);
      expect(styleAt(tester, 5)?.decoration, TextDecoration.underline);
      expect(styleAt(tester, 4)?.decoration, isNull);
      expect(session.syntaxError?.code, JsonSyntaxErrorCode.extraComma);

      // What is missing is marked on the character before it.
      session.setDraft('[1 2]');
      await tester.pump();
      expect(find.text('Missing comma before 2 (Ln 1, Col 3)'), findsWidgets);
      expect(styleAt(tester, 1)?.decoration, TextDecoration.underline);

      session.setDraft('[1, 2]');
      await tester.pump();
      expect(find.textContaining('Missing comma'), findsNothing);
      expect(session.syntaxError, isNull);
    });

    group('suggestions', () {
      const schema = {
        'properties': {
          'name': {'type': 'string'},
          'status': {
            'enum': ['open', 'closed'],
          },
        },
      };
      final list = find.byKey(const ValueKey('jsonCodeSuggestions'));

      Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }

      testWidgets('are picked with the keyboard', (tester) async {
        final session = await pump(tester, schema: schema);
        await touchType(tester, '{');
        expect(list, findsNothing);
        await touchType(tester, '"');
        expect(
          find.descendant(of: list, matching: find.text('name')),
          findsOne,
        );
        expect(find.text('String'), findsOne);

        await key(tester, LogicalKeyboardKey.arrowDown);
        await key(tester, LogicalKeyboardKey.enter);
        expect(session.draft!.text, '{"status": }');
        // Its allowed values follow at once.
        expect(find.text('"closed"'), findsOne);
        await touchType(tester, 'c');
        expect(find.text('"open"'), findsNothing);
        await key(tester, LogicalKeyboardKey.tab);
        expect(session.draft!.text, '{"status": "closed"}');
        expect(list, findsNothing);

        // Each pick is one step back.
        session.undoTyping();
        await tester.pump();
        expect(session.draft!.text, '{"status": c}');
      });

      testWidgets('are picked by touch, and the keyboard stays', (
        tester,
      ) async {
        final session = await pump(tester, schema: schema);
        await touchType(tester, '{');
        await touchType(tester, '"');
        await tester.tap(find.text('name'));
        await tester.pump();
        expect(session.draft!.text, '{"name": ""}');
        expect(session.draft!.selection.baseOffset, 10);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(tester.takeException(), isNull);
      });

      testWidgets('close with Escape, a moved caret, and without focus', (
        tester,
      ) async {
        final session = await pump(tester, schema: schema);
        Future<void> open() async {
          session.setDraft('{}');
          await tester.pump();
          field(tester).selection = const TextSelection.collapsed(offset: 1);
          await tester.pump();
          await touchType(tester, '"');
          expect(list, findsOne);
        }

        await open();
        await key(tester, LogicalKeyboardKey.escape);
        expect(list, findsNothing);
        expect(session.draft!.text, '{""}');

        await open();
        await key(tester, LogicalKeyboardKey.arrowRight);
        expect(list, findsNothing);

        await open();
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pump();
        expect(list, findsNothing);
      });

      testWidgets('close when the pane becomes read-only', (tester) async {
        final document = JsonDocumentController(schema: schema)
          ..loadValue(<String, Object?>{});
        addTearDown(document.dispose);
        Widget app({required bool readOnly}) => MaterialApp(
          home: Scaffold(
            body: JsonCode.controlled(document: document, readOnly: readOnly),
          ),
        );
        await tester.pumpWidget(app(readOnly: false));
        await tester.showKeyboard(find.byKey(const ValueKey('jsonCodeField')));
        field(tester).selection = const TextSelection.collapsed(offset: 1);
        await tester.pump();
        await touchType(tester, '"');
        expect(list, findsOne);
        await tester.pumpWidget(app(readOnly: true));
        await tester.pump();
        expect(list, findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('open with Ctrl+Space', (tester) async {
        await pump(tester, schema: schema);
        await touchType(tester, '{');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
        await key(tester, LogicalKeyboardKey.space);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
        expect(list, findsOne);
        await key(tester, LogicalKeyboardKey.enter);
        expect(field(tester).text, '{"name": ""}');
      });

      testWidgets('come from the document without a schema', (tester) async {
        await pump(
          tester,
          data: const [
            {'title': 'One', 'done': true},
          ],
        );
        for (final key in '[{"d'.split('')) {
          await touchType(tester, key);
        }
        expect(
          find.descendant(of: list, matching: find.text('done')),
          findsOne,
        );
        expect(find.text('title'), findsNothing);
      });

      testWidgets('stay on the screen above a keyboard', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(360, 640)
          ..viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.reset);
        final session = await pump(tester, schema: schema);
        session.setDraft('{\n${'\n' * 30}}');
        await tester.pump();
        field(tester).selection = TextSelection.collapsed(
          offset: field(tester).text.length - 2,
        );
        await tester.pumpAndSettle();
        await touchType(tester, '"');
        await tester.pumpAndSettle();
        expect(list, findsOne);
        final rect = tester.getRect(list);
        expect(rect.bottom, lessThanOrEqualTo(340));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      });

      testWidgets('showSuggestions false turns them off', (tester) async {
        await pump(
          tester,
          schema: schema,
          options: const JsonCodeOptions(showSuggestions: false),
        );
        await touchType(tester, '{');
        await touchType(tester, '"');
        expect(list, findsNothing);
      });
    });

    testWidgets('Enter keeps the caret on the screen', (tester) async {
      final session = await pump(tester);
      session.setDraft('[]');
      await tester.pump();
      field(tester).selection = const TextSelection.collapsed(offset: 1);
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }
      await tester.pump();
      final caret = tester.state<EditableTextState>(find.byType(EditableText));
      final box = caret.renderEditable;
      final rect = box.getLocalRectForCaret(
        caret.textEditingValue.selection.extent,
      );
      final y = box.localToGlobal(rect.center).dy;
      expect(
        y,
        inInclusiveRange(
          0,
          tester.view.physicalSize.height / tester.view.devicePixelRatio - 40,
        ),
      );
    });

    testWidgets('autoClosePairs false types one character', (tester) async {
      await pump(tester, options: const JsonCodeOptions(autoClosePairs: false));
      await touchType(tester, '[');
      expect(field(tester).text, '[');
    });
  });
}
