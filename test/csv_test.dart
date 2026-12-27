import 'dart:convert';
import 'dart:math';

import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  JsonDocument load(String source) => JsonDocument.parse(source);
  String write(String source, {JsonCsv csv = const JsonCsv()}) =>
      csv.encode(load(source));
  String read(String csv, {JsonCsv format = const JsonCsv()}) =>
      JsonDocument.fromValue(format.decode(csv)).encode();

  group('encode', () {
    test('objects become rows, nested keys columns', () {
      expect(
        write(
          '[{"id": 1, "name": "Ada", "address": {"city": "Oslo", "zip": null}},'
          '{"id": 2, "tags": ["a", "b"], "address": {"zip": "007"}},'
          '{"id": 3, "name": "Bo", "address": {}}]',
        ),
        'id,tags,name,address,address.city,address.zip\n'
        '1,,Ada,,Oslo,\n'
        '2,"[""a"",""b""]",,,,007\n'
        '3,,Bo,{},,\n',
      );
    });

    test('a key only later rows have is where they have it', () {
      expect(
        write('[{"a": 1, "c": 3}, {"a": 1, "b": 2, "c": 3}, {"z": 0, "a": 1}]'),
        startsWith('z,a,b,c\n'),
      );
    });

    test('quotes what needs it', () {
      expect(
        write(
          r'[{"a": "x,y"}, {"a": "say \"hi\""}, {"a": "two\nlines"},'
          r' {"a": " space"}, {"a": "plain; text"}]',
        ),
        'a\n"x,y"\n"say ""hi"""\n"two\nlines"\n" space"\nplain; text\n',
      );
      // Text that looks like another value.
      expect(
        write('[{"a": "12", "b": "true", "c": "", "d": "null", "e": "1.2.3"}]'),
        'a,b,c,d,e\n"12","true","","null",1.2.3\n',
      );
    });

    test('keeps numbers exact', () {
      expect(
        write('[{"a": 1.50, "b": 12345678901234567890, "c": 1e400}]'),
        'a,b,c\n1.50,12345678901234567890,1e400\n',
      );
    });

    test('other values', () {
      expect(write('[1, "two", null]'), 'value\n1\ntwo\nnull\n');
      expect(write('[[1, 2], ["a", null, 3]]'), '1,2,\na,,3\n');
      expect(write('{"a": 1, "b": {"c": 2}}'), 'a,b.c\n1,2\n');
      expect(write('[]'), '');
      expect(const JsonCsv().encode(JsonDocument.empty()), '');
      expect(write('[{"a": 1}, 5]'), 'value,a\n,1\n5,\n');
      expect(write('7'), 'value\n7\n');
    });

    test('options', () {
      const source = '[{"a": 1, "b": {"c": "x;y"}}, {"a": 2}]';
      expect(
        write(
          source,
          csv: const JsonCsv(
            delimiter: ';',
            hasHeader: false,
            lineBreak: '\r\n',
          ),
        ),
        '1;"x;y"\r\n2;\r\n',
      );
      expect(
        write(source, csv: const JsonCsv(nestedKeys: false)),
        'a,b\n1,"{""c"":""x;y""}"\n2,\n',
      );
      final document = load(source);
      expect(const JsonCsv().encode(document, maxRows: 1), 'a,b.c\n1,x;y\n');
      expect(
        const JsonCsv().encode(document, node: document.nodeAtPath([0, 'b'])),
        'c\nx;y\n',
      );
    });

    test('names with dots survive', () {
      const source = r'[{"a.b": 1, "a": {"x.y": {"z": 2}}, "": 3, "q\"": 4}]';
      final csv = write(source);
      expect(csv, startsWith(r'"[""a.b""]","a[""x.y""].z","[""""]","q"""'));
      expect(read(csv), load(source).encode());
    });

    test('very deep objects', () {
      final deep = '[${'{"a":' * 5000}1${'}' * 5000}]';
      final document = JsonDocument.parse(deep, maxDepth: 20000);
      final csv = const JsonCsv().encode(document);
      expect(csv.split('\n')[1], '1');
      expect(const JsonCsv().decode(csv), hasLength(1));
    });
  });

  group('decode', () {
    test('reads rows with their types', () {
      expect(
        read(
          'id,name,active,score,zip,none\r\n'
          '1,Ada,true,1.50,007,\r\n'
          '2,"Bo ""B"", Jr.",FALSE,-3e2,"12",""\r\n',
        ),
        r'[{"id":1,"name":"Ada","active":true,"score":1.50,"zip":"007",'
        r'"none":null},{"id":2,"name":"Bo \"B\", Jr.","active":false,'
        r'"score":-3e2,"zip":"12","none":""}]',
      );
      expect(
        read('id,none\n1,\n', format: const JsonCsv(convertValues: false)),
        '[{"id":"1","none":""}]',
      );
    });

    test('quotes around everything mean nothing', () {
      expect(read('"id","ok"\n"1","true"\n'), '[{"id":1,"ok":true}]');
      expect(read('id,ok\n"1","true"\n'), '[{"id":"1","ok":"true"}]');
    });

    test('nested names and JSON cells', () {
      expect(
        read('a.b,a.c.d,e\n1,2,"[1,{""x"":2}]"\n'),
        '[{"a":{"b":1,"c":{"d":2}},"e":[1,{"x":2}]}]',
      );
      expect(
        read('a.b,Mr. X,v.\n1,2,3', format: const JsonCsv(nestedKeys: false)),
        '[{"a.b":1,"Mr. X":2,"v.":3}]',
      );
      expect(read('a..b,.c,d.\n1,2,3'), '[{"a..b":1,".c":2,"d.":3}]');
      // Both an object and a value under one name.
      expect(
        read('a,a.b\n1,\n,2\n1,2\n'),
        '[{"a":1},{"a":{"b":2}},{"a":1,"a.b_2":2}]',
      );
    });

    test('uneven lines and odd headers', () {
      expect(
        read('a,,a\n1\n1,2,3,4\n\n   \n5,6,7'),
        '[{"a":1},{"a":1,"column2":2,"a_2":3,"column4":4},'
        '{"a":5,"column2":6,"a_2":7}]',
      );
      expect(read(''), '[]');
      expect(read('a,b\n'), '[]');
      expect(
        read('1,2,\nx', format: const JsonCsv(hasHeader: false)),
        '[[1,2,null],["x"]]',
      );
    });

    test('line breaks, a byte order mark, and loose quotes', () {
      expect(read('\uFEFFa,b\r1,2\r'), '[{"a":1,"b":2}]');
      expect(read('a\n"1\r\n2"\n'), r'[{"a":"1\r\n2"}]');
      expect(read('a,b\n5" pipe, "x" y\n'), r'[{"a":"5\" pipe","b":"x y"}]');
      expect(
        () => read('a,b\n1,"two\n3,4\n'),
        throwsA(isA<FormatException>().having((e) => e.offset, 'offset', 6)),
      );
    });

    test('finds the delimiter', () {
      expect(JsonCsv.detectDelimiter('a;b\n1,5;2,5\n'), ';');
      expect(JsonCsv.detectDelimiter('a\tb\nx, y\tz\n'), '\t');
      expect(JsonCsv.detectDelimiter('a|b|c\n1|2|3'), '|');
      expect(JsonCsv.detectDelimiter('a,b\n"x;y;z",2'), ',');
      expect(JsonCsv.detectDelimiter('just text'), ',');
      expect(JsonCsv.detectDelimiter('a;b\n1;"x\n2;3'), ';');
      expect(JsonCsv.detectDelimiter('sep=;\na;b'), ';');
      expect(read('sep=;\r\na;b\r\n1;2'), '[{"a":1,"b":2}]');
      expect(read('a;b\n1;2'), '[{"a":1,"b":2}]');
      expect(
        read('a;b\n1;2', format: const JsonCsv(delimiter: ',')),
        '[{"a;b":"1;2"}]',
      );
    });

    test('knows a table when it sees one', () {
      expect(JsonCsv.looksLikeTable('a\tb\n1\t2'), isTrue);
      expect(JsonCsv.looksLikeTable('a,b\n1,2\n'), isTrue);
      expect(JsonCsv.looksLikeTable('Hello, you'), isFalse);
      expect(JsonCsv.looksLikeTable('Hello, you\nfine, and, you'), isFalse);
      expect(JsonCsv.looksLikeTable('one\ntwo'), isFalse);
      expect(JsonCsv.looksLikeTable('a,"b\n1,2'), isFalse);
    });
  });

  test('what it writes, it reads back', () {
    final random = Random(7);
    const texts = [
      'x',
      '',
      '12',
      '-0',
      'true',
      'null',
      '007',
      ' a ',
      'a,b',
      'a;b\tc',
      '"',
      'l1\nl2',
      '\r',
      '[x',
      '{"a"',
      'é😀',
      '=1+1',
      "it's",
      '1e5',
      '|',
    ];
    const keys = ['id', 'name', 'a.b', '', '["x"]', 'x y', 'q"', r'\', ','];
    Object scalar() => switch (random.nextInt(4)) {
      0 => random.nextInt(1000) - 500,
      1 => random.nextDouble(),
      2 => random.nextBool(),
      _ => texts[random.nextInt(texts.length)],
    };
    Object value(int depth) => switch (random.nextInt(depth > 2 ? 1 : 6)) {
      0 || 1 || 2 || 3 => scalar(),
      4 => [for (var i = random.nextInt(3); i > 0; i--) scalar()],
      _ => {
        for (final key in keys)
          if (random.nextInt(3) == 0) key: value(depth + 1),
      },
    };
    for (var round = 0; round < 400; round++) {
      final shape = {for (final key in keys) key: random.nextBool()};
      final rows = [
        for (var i = 0; i < 4; i++)
          {
            for (final key in keys)
              if (shape[key]!) key: value(0),
          },
      ];
      final format = JsonCsv(
        delimiter: [',', ';', '\t', '|'][random.nextInt(4)],
        nestedKeys: random.nextBool(),
        lineBreak: random.nextBool() ? '\n' : '\r\n',
      );
      if (!format.nestedKeys && shape['']!) continue;
      final csv = format.encode(JsonDocument.fromValue(rows));
      // Nulls stand for what a row does not have.
      Object? clean(Object? value) => value is Map
          ? {
              for (final MapEntry(:key, :value) in value.entries)
                if (clean(value) case final kept?)
                  if (kept is! Map || kept.isNotEmpty) key: kept,
            }
          : value;
      Object? sorted(Object? value) => value is Map
          ? {
              for (final key in value.keys.toList()..sort())
                key: sorted(value[key]),
            }
          : value;
      expect(
        jsonEncode(
          sorted(
            clean({
              'rows': [
                for (final row in format.decode(csv)) sorted(clean(row)),
              ],
            }),
          ),
        ),
        jsonEncode(
          sorted(
            clean({
              'rows': [for (final row in rows) sorted(clean(row))],
            }),
          ),
        ),
        reason: '$format\n$csv',
      );
    }
  });

  test('equality', () {
    expect(const JsonCsv(), const JsonCsv().copyWith());
    expect(const JsonCsv(delimiter: ';'), isNot(const JsonCsv()));
    expect(
      const JsonCsv(delimiter: ';').copyWith(delimiter: () => null),
      const JsonCsv(),
    );
    expect(const JsonCsv().hashCode, const JsonCsv().copyWith().hashCode);
    expect('${const JsonCsv()}', contains('hasHeader: true'));
  });
}
