import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_json_tree/src/core/json_decoder.dart';

/// The message for [source] and the part of it that is wrong; `|` stands for
/// something missing.
(String, String) _explain(String source) {
  final error = findJsonError(source);
  if (error == null) return ('valid', '');
  final end = error.offset + error.length;
  final before = source.substring(0, error.offset);
  return (
    error.message,
    error.length == 0 ? '$before|' : source.substring(error.offset, end),
  );
}

void main() {
  const cases = <String, (String, String)>{
    // Commas.
    '[1, 2,]': ('Extra comma before ]', ','),
    '{"a": 1,\n}': ('Extra comma before }', ','),
    '[1,, 2]': ('Extra comma before 2', ','),
    '[, "a"]': ('Extra comma before "a"', ','),
    '{,"a": 1}': ('Extra comma before "a"', ','),
    '[1 2]': ('Missing comma before 2', '[1|'),
    '{"a": 1\n  "b": 2}': ('Missing comma before "b"', '{"a": 1|'),
    '[{} {}]': ('Missing comma before {', '[{}|'),
    // Keys and values.
    '{"a" 1}': ('Missing : after "a"', '{"a"|'),
    '{"a"}': ('Missing : after "a"', '{"a"|'),
    '{"a": }': ('Missing value for "a"', '{"a":|'),
    '{"a":, "b": 1}': ('Missing value for "a"', '{"a":|'),
    '{"a": ': ('Missing value for "a"', '{"a":|'),
    '{: 1}': ('Missing key before :', '{|'),
    '{{}}': ('Missing key before {', '{|'),
    '{name: 1}': ('The key name needs double quotes', 'name'),
    '{1: 1}': ('The key 1 needs double quotes', '1'),
    // Words and numbers.
    '[hello]': ('hello needs double quotes', 'hello'),
    '[tru]': ('tru needs double quotes', 'tru'),
    '[trueish]': ('trueish needs double quotes', 'trueish'),
    '[True]': ('Use true instead', 'True'),
    '[undefined]': ('Use null instead', 'undefined'),
    '[01]': ('01 is not a JSON number', '01'),
    '[.5]': ('.5 is not a JSON number', '.5'),
    '[+1]': ('+1 is not a JSON number', '+1'),
    '[1.]': ('1. is not a JSON number', '1.'),
    '[-]': ('- is not a JSON number', '-'),
    '[0xFF]': ('0xFF is not a JSON number', '0xFF'),
    '[1_000]': ('1_000 is not a JSON number', '1_000'),
    '[NaN]': ('NaN is not a JSON number', 'NaN'),
    // Quotes, comments, and text.
    "['a']": ('Use double quotes', "'a'"),
    '{“a”: 1}': ('Use double quotes', '“a”'),
    '[1, // one\n 2]': ('JSON has no comments', '// one'),
    '[1 /* one */]': ('JSON has no comments', '/* one */'),
    '# one\n1': ('JSON has no comments', '# one'),
    '["a]': ('Missing closing quote', '"a]'),
    '["a\n"]': ('Missing closing quote', '"a'),
    '["say "hi" now"]': (r'Write \" for a quote inside text', '"'),
    '["a\tb"]': (r'Write \t for this character', '\t'),
    '["a\u0001b"]': (r'Write \u0001 for this character', '\u0001'),
    r'["C:\dir"]': (r'Unknown escape \d, write \\ for a backslash', r'\d'),
    r'["\u12"]': (r'Unknown escape \u12, write \\ for a backslash', r'\u12'),
    // Brackets.
    '[1': ('Missing closing ]', '[1|'),
    '{"a": [1, 2}': ('Missing closing ]', '{"a": [1, 2|'),
    '{"a": 1,': ('Missing closing }', '{"a": 1,|'),
    '{': ('Missing closing }', '{|'),
    '[1]]': ('Extra closing ]', ']'),
    '}': ('Unexpected }', '}'),
    // The rest.
    '': ('The text is empty', '|'),
    '{"a": 1}\n{"a": 2}': ('Text after the end of the JSON', '{"a": 2}'),
    '1,': ('Unexpected ,', ','),
    '[1; 2]': ('Unexpected ;', ';'),
    '[😀]': ('Unexpected 😀', '😀'),
  };
  for (final MapEntry(key: source, value: expected) in cases.entries) {
    test(jsonEncode(source), () => expect(_explain(source), expected));
  }

  test('a long token is cut', () {
    final (message, _) = _explain('[1 "${'long ' * 20}"]');
    expect(message, 'Missing comma before "long long long long lo…');
  });

  test('fails exactly where jsonDecode fails, on cut and changed text', () {
    const source =
        '{"a": [1, -2.5e3, "x\\n\\u00e9", true, null], "b": {"c": {}}}';
    for (var i = 0; i < source.length; i++) {
      for (final changed in [
        source.substring(0, i),
        source.replaceRange(i, i + 1, ''),
        for (final other in r'''{}[],:"'\/ 0a.#'''.split(''))
          source.replaceRange(i, i + 1, other),
      ]) {
        bool valid;
        try {
          jsonDecode(changed);
          valid = true;
        } on FormatException {
          valid = false;
        }
        final error = findJsonError(changed);
        expect(error == null, valid, reason: changed);
        if (error == null) continue;
        expect(error.message, isNot(contains('{token}')), reason: changed);
        expect(error.offset, inInclusiveRange(0, changed.length));
        expect(
          error.offset + error.length,
          inInclusiveRange(0, changed.length),
          reason: changed,
        );
      }
    }
  });

  test('documents throw it, and it says where', () {
    expect(
      () => JsonDocument.parse('[1,\n 2,]'),
      throwsA(
        isA<JsonSyntaxError>()
            .having((e) => e.code, 'code', JsonSyntaxErrorCode.extraComma)
            .having(
              (e) => '$e',
              'toString',
              'JsonSyntaxError: Extra comma before ] '
                  '(at line 2, character 3)',
            ),
      ),
    );
  });

  test('messages can be translated', () {
    const strings = JsonEditorStrings(
      syntaxErrorTemplates: {
        JsonSyntaxErrorCode.extraComma: 'Koma berlebih sebelum {token}',
      },
    );
    expect(
      strings.syntaxError(findJsonError('[1,]')!),
      'Koma berlebih sebelum ]',
    );
    expect(strings.syntaxError(findJsonError('[1')!), 'Missing closing ]');
    expect(strings, isNot(JsonEditorStrings.defaults));
    expect(
      strings.copyWith(syntaxErrorTemplates: {}),
      const JsonEditorStrings(),
    );
  });
}
