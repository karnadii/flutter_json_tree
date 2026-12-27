import 'dart:convert';
import 'dart:math';

import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectRepair(
    String source,
    String expected, [
    List<JsonRepairKind>? kinds,
  ]) {
    final result = repairJson(source);
    expect(result.text, expected, reason: source);
    expect(() => jsonDecode(result.text), returnsNormally, reason: source);
    if (kinds != null) {
      expect([for (final c in result.changes) c.kind], kinds, reason: source);
    }
  }

  test('valid JSON is returned as it is', () {
    for (final source in [
      '{}',
      ' [1, 2.50 ,"a\\u00e9\\n"] \n',
      '{\n\t"a" : {"b": []}\r\n}',
      'null',
      '"// not a comment, }"',
    ]) {
      final result = repairJson(source);
      expect(result.text, source);
      expect(result.changes, isEmpty);
    }
  });

  test('commas', () {
    expectRepair('[1, 2, 3,]', '[1, 2, 3]', [JsonRepairKind.comma]);
    expectRepair('{"a": 1,}', '{"a": 1}', [JsonRepairKind.comma]);
    expectRepair('{\n  "a": 1,\n}', '{\n  "a": 1\n}');
    expectRepair('[1,, 2]', '[1, 2]');
    expectRepair('[,1]', '[1]');
    expectRepair('{,"a": 1}', '{"a": 1}');
    expectRepair('[1 2 3]', '[1, 2, 3]');
    expectRepair('["a" "b"]', '["a", "b"]');
    expectRepair('{"a": 1 "b": 2}', '{"a": 1, "b": 2}');
    expectRepair('{\n  "a": 1\n  "b": 2\n}', '{\n  "a": 1,\n  "b": 2\n}');
    expectRepair('[{"a": 1}{"a": 2}]', '[{"a": 1}, {"a": 2}]');
    expectRepair('{"a": [1] "b": {} "c": 3}', '{"a": [1], "b": {}, "c": 3}');
    expectRepair('{a: 1; b: 2}', '{"a": 1, "b": 2}');
    expectRepair('[1, 2, 3, ...]', '[1, 2, 3]');
    expectRepair('[1, ..., 9]', '[1, 9]');
    expectRepair('{"a": 1, ...}', '{"a": 1}');
  });

  test('comments', () {
    expectRepair('{"a": 1 /* one */}', '{"a": 1 }', [JsonRepairKind.comment]);
    expectRepair(
      '{\n  // name\n  "a": 1, // one\n  "b": 2\n}',
      '{\n  "a": 1,\n  "b": 2\n}',
      [JsonRepairKind.comment, JsonRepairKind.comment],
    );
    expectRepair('// head\n[1]\n// tail', '\n[1]');
    expectRepair('# note\n{"a": "http://x.y"} # end', '\n{"a": "http://x.y"}');
    expectRepair('/* a */ {"a": "/* b */",}', ' {"a": "/* b */"}');
    expectRepair('[1] /* never closed', '[1]');
  });

  test('quotes', () {
    expectRepair("{'a': 'it\\'s'}", '{"a": "it\'s"}');
    expectRepair("{'a': 'it's fine'}", '{"a": "it\'s fine"}');
    expectRepair("['say \"hi\"']", r'["say \"hi\""]');
    expectRepair('{“a”: ‘b’}', '{"a": "b"}');
    expectRepair('{`a`: `b`}', '{"a": "b"}');
    expectRepair('{a: b}', '{"a": "b"}');
    expectRepair(
      '{first name: John Smith, n: 1}',
      '{"first name": "John Smith", "n": 1}',
    );
    expectRepair(r'{$ref: x, 1: y}', r'{"$ref": "x", "1": "y"}');
    expectRepair(
      '{url: http://a.b/c?d=1, t: 12:30}',
      '{"url": "http://a.b/c?d=1", "t": "12:30"}',
    );
    expectRepair(
      '{a: #fff, b: 2024-01-02}',
      '{"a": "#fff", "b": "2024-01-02"}',
    );
    expectRepair(
      '{"a": "He said "hi" there"}',
      r'{"a": "He said \"hi\" there"}',
    );
    expectRepair('{"a": "b, "c": 1}', '{"a": "b", "c": 1}');
    expectRepair('{\n  "a": "b,\n  "c": 1\n}', '{\n  "a": "b",\n  "c": 1\n}');
    expectRepair('{\n  "a": "b\n}', '{\n  "a": "b"\n}');
    expectRepair('["a", "b]', '["a", "b"]');
    expectRepair("{'a': '''x\ny'''}", r'{"a": "x\ny"}');
    expectRepair('["a" + "b" +\n "c"]', '["abc"]');
    expectRepair("['a' + 'b']", '["ab"]');
  });

  test('escapes', () {
    expectRepair('["a\tb"]', r'["a\tb"]', [JsonRepairKind.escape]);
    expectRepair('["line 1\nline 2"]', r'["line 1\nline 2"]');
    expectRepair(r'["C:\data\new"]', r'["C:\\data\new"]');
    expectRepair(r'["\x41\u00e9\q"]', r'["\u0041\u00e9\\q"]');
    expectRepair('["a\\\nb"]', '["ab"]');
    expectRepair(r'["\u12"]', r'["\\u12"]');
  });

  test('words and numbers', () {
    expectRepair(
      '[True, False, None, undefined, TRUE]',
      '[true, false, null, null, true]',
    );
    expectRepair(
      '[NaN, Infinity, -Infinity]',
      '["NaN", "Infinity", "-Infinity"]',
    );
    expectRepair(
      '[.5, +1, 5., 0xFF, 1_000, -.25e3]',
      '[0.5, 1, 5, 255, 1000, -0.25e3]',
    );
    expectRepair(
      '[007, 1.2.3, 12 Main Street]',
      '["007", "1.2.3", "12 Main Street"]',
    );
    expectRepair(
      '{id: 12345678901234567890, big: 0xFFFFFFFFFFFFFFFFFF, p: 1.10,}',
      '{"id": 12345678901234567890, "big": 4722366482869645213695, "p": 1.10}',
    );
  });

  test('brackets and text that is cut off', () {
    expectRepair('{"a": [1, 2', '{"a": [1, 2]}');
    expectRepair('{"a": {"b": 1}', '{"a": {"b": 1}}');
    expectRepair('[1, 2}', '[1, 2]');
    expectRepair('{"a": [1, 2}, "b": 3}', '{"a": [1, 2], "b": 3}');
    expectRepair('[{"a": 1], {"a": 2}]', '[{"a": 1}, {"a": 2}]');
    expectRepair('{"a": 1]', '{"a": 1}');
    expectRepair('{"a": 1}}', '{"a": 1}');
    expectRepair('[[1, 2], [3, 4]', '[[1, 2], [3, 4]]');
    expectRepair(
      '{\n  "a": [\n    1,\n    2,\n',
      '{\n  "a": [\n    1,\n    2\n  ]\n}\n',
    );
    expectRepair('{\n  "a": [\n    1\n}', '{\n  "a": [\n    1\n  ]\n}');
    expectRepair('{"a": 1, "b', '{"a": 1, "b": null}');
    expectRepair('{"a": 1, "b":', '{"a": 1, "b": null}');
    expectRepair('{"a": "some te', '{"a": "some te"}');
    expectRepair(r'["a\u00', '["a"]');
    expectRepair('[tru', '[true]');
    expectRepair('[1, nul', '[1, null]');
    expectRepair('[1.', '[1]');
    expectRepair('[2e', '[2]');
    expectRepair('{"a": 1,', '{"a": 1}');
    expectRepair('{"a": , "b": 2}', '{"a": null, "b": 2}');
    expectRepair('{"a" 1, "b" => 2, "c" = 3}', '{"a": 1, "b": 2, "c": 3}');
  });

  test('text around the JSON', () {
    expectRepair('```json\n{"a": 1}\n```', '{"a": 1}');
    expectRepair('Here you go:\n```\n[1, 2,]\n```\nHope it helps', '[1, 2]');
    expectRepair('callback({"a": 1});', '{"a": 1}');
    expectRepair('const data = {a: 1};\nexport default data;', '{"a": 1}');
    expectRepair('Here is the JSON: {"a": 1} Enjoy!', '{"a": 1}');
    expectRepair('\u{FEFF}{"a":\u{A0}1}', '{"a": 1}');
    expectRepair(
      '{_id: ObjectId("5f"), n: NumberLong(12), d: new Date(0), e: f()}',
      '{"_id": "5f", "n": 12, "d": 0, "e": null}',
    );
  });

  test('one value per line becomes an array', () {
    expectRepair(
      '{"a": 1}\n{"a": 2}\n{"a": 3}\n',
      '[\n{"a": 1},\n{"a": 2},\n{"a": 3}\n\n]',
      [JsonRepairKind.severalValues],
    );
    expectRepair('1, 2', '[\n1, 2\n]');
  });

  test('changes name their place in the original text', () {
    expect(repairJson("{a: 'b',}").changes, const [
      JsonRepairChange(JsonRepairKind.quotes, 1),
      JsonRepairChange(JsonRepairKind.quotes, 4),
      JsonRepairChange(JsonRepairKind.comma, 7),
    ]);
  });

  test('text that is nothing like JSON is refused', () {
    for (final source in ['', '  \n', ':', '}', '{:}', '["a": 2]']) {
      expect(() => repairJson(source), throwsFormatException, reason: source);
    }
  });

  test('deep nesting does not use the call stack', () {
    final source = '${'[' * 50000}1,';
    expect(repairJson(source).text, '${'[' * 50000}1${']' * 50000}');
  });

  test('a cut or a changed character never gives invalid JSON', () {
    const source =
        '{"name": "Ada \\"L\\"", "n": [1, -2.5e3, true, null], "o": {"x": "é\\n"}}';
    void check(String broken) {
      final String text;
      try {
        text = repairJson(broken).text;
      } on FormatException {
        return;
      }
      expect(() => jsonDecode(text), returnsNormally, reason: broken);
    }

    for (var i = 1; i < source.length; i++) {
      check(source.substring(0, i));
      // Every cut inside the outermost object can be repaired.
      expect(
        () => repairJson(source.substring(0, i)),
        returnsNormally,
        reason: source.substring(0, i),
      );
      check(source.replaceRange(i, i + 1, ''));
    }
    final random = Random(1);
    const marks = '{}[]",:\'\\/#+-.= \n1ae(`;';
    for (var i = 0; i < 4000; i++) {
      final at = random.nextInt(source.length);
      check(
        source.replaceRange(
          at,
          min(source.length, at + random.nextInt(3)),
          marks[random.nextInt(marks.length)],
        ),
      );
      check(
        [for (var j = 0; j < 12; j++) marks[random.nextInt(marks.length)]]
            .join(),
      );
    }
  });
}
