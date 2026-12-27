import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/json_transform.dart'
    show jsonItemFields, jsonItemPath;
import 'package:flutter_test/flutter_test.dart';

void main() {
  const users =
      '['
      '{"id": 1, "name": "Cy", "age": 30, "address": {"city": "Oslo"}},'
      '{"id": 2, "name": "Al", "age": 41, "address": {"city": "Bern"}},'
      '{"id": 3, "name": "Bo", "address": {"city": "Oslo", "name": "x"}}'
      ']';

  String run(JsonTransform transform, [String source = users]) {
    final document = JsonDocument.parse(source);
    final result = transform.applyTo(document, document.root!);
    return JsonDocument.fromValue(result.value).encode();
  }

  test('filters', () {
    expect(
      run(
        const JsonTransform(
          filter: '@.age > 35',
          fields: [
            ['id'],
          ],
        ),
      ),
      '[{"id":2}]',
    );
    expect(run(const JsonTransform(filter: ' ')), run(const JsonTransform()));
    expect(
      () => run(const JsonTransform(filter: '@.age >')),
      throwsFormatException,
    );
    expect(
      () => run(const JsonTransform(filter: "@.age], ['a'")),
      throwsFormatException,
    );
  });

  test('sorts by a nested field, keeping equal items in order', () {
    const ids = [
      ['id'],
    ];
    String order(JsonTransform transform) =>
        run(transform).replaceAll(RegExp('[^0-9]'), '');
    expect(
      order(const JsonTransform(sortBy: ['address', 'city'], fields: ids)),
      '213',
    );
    expect(
      order(
        const JsonTransform(
          sortBy: ['address', 'city'],
          descending: true,
          fields: ids,
        ),
      ),
      '132',
    );
    // Items without the value come last both ways.
    expect(order(const JsonTransform(sortBy: ['age'], fields: ids)), '123');
    expect(
      order(
        const JsonTransform(sortBy: ['age'], descending: true, fields: ids),
      ),
      '213',
    );
    expect(run(const JsonTransform(sortBy: []), '[3, 1, 2]'), '[1,2,3]');
  });

  test('picks fields', () {
    expect(
      run(
        const JsonTransform(
          filter: '@.id == 3',
          fields: [
            ['name'],
            ['age'],
            ['address', 'city'],
          ],
        ),
      ),
      '[{"name":"Bo","city":"Oslo"}]',
    );
    expect(
      run(
        const JsonTransform(
          filter: '@.id == 3',
          fields: [
            ['name'],
            ['address', 'name'],
          ],
        ),
      ),
      '[{"name":"Bo","address.name":"x"}]',
    );
    expect(
      run(
        const JsonTransform(
          fields: [
            ['age'],
          ],
          valuesOnly: true,
        ),
      ),
      '[30,41]',
    );
    expect(
      run(
        const JsonTransform(
          fields: [
            ['a'],
          ],
        ),
        '[1, {"a": 2, "b": 3}]',
      ),
      '[1,{"a":2}]',
    );
  });

  test('works on the values of an object', () {
    expect(
      run(
        const JsonTransform(filter: '@.n > 1', sortBy: ['n'], descending: true),
        '{"a": {"n": 2}, "b": {"n": 1}, "c": {"n": 3}}',
      ),
      '{"c":{"n":3},"a":{"n":2}}',
    );
  });

  test('keeps every digit, counts, and stops for a preview', () {
    final document = JsonDocument.parse('[12345678901234567890, 1.50, 2, 0]');
    final result = const JsonTransform(filter: '@ > 1')
        .applyTo(document, document.root!, maxItems: 2);
    expect(
      JsonDocument.fromValue(result.value).encode(),
      '[12345678901234567890,1.50]',
    );
    expect((result.count, result.total), (3, 4));
  });

  test('is one step to undo on the controller', () {
    final controller = JsonDocumentController()..load('{"list": [3, 1, 2]}');
    addTearDown(controller.dispose);
    final list = controller.document.nodeAtPath(['list'])!;
    final result = controller.transform(
      list.id,
      const JsonTransform(filter: '@ > 1', sortBy: []),
    );
    expect(result.applied, isTrue);
    expect(controller.encode(), '{"list":[2,3]}');
    expect(controller.undoCount, 1);
    controller.undo();
    expect(controller.encode(), '{"list":[3,1,2]}');
    controller.transform(list.id, const JsonTransform());
    expect(controller.canUndo, isFalse);
  });

  test('equality', () {
    JsonTransform make(String city) => JsonTransform(
      sortBy: ['address', city],
      fields: [
        [city],
      ],
    );
    expect(make('a'), make('a'));
    expect(make('a').hashCode, make('a').hashCode);
    expect(make('a'), isNot(make('b')));
    expect(const JsonTransform().isEmpty, isTrue);
    expect(make('a').isEmpty, isFalse);
  });

  test('finds the fields of items, nested ones after their object', () {
    final document = JsonDocument.parse(
      '[1, {"a": 1, "o": {"x": 1}, "b": "t"}, {"o": {"y": [1]}, "a": null}]',
    );
    final fields = jsonItemFields(document, document.root!);
    expect(
      [for (final field in fields) field.label],
      ['', 'a', 'o', 'o.x', 'o.y', 'b'],
    );
    expect(fields[1].kinds, {JsonNodeKind.number, JsonNodeKind.nullValue});
    expect(fields[2].isCollection, isTrue);
  });

  test('writes the path of a field', () {
    expect(jsonItemPath(const []), '@');
    expect(jsonItemPath(const ['a', 'b-c', 0]), '@.a["b-c"][0]');
    final document = JsonDocument.fromValue([
      {'q"\\\n': 1},
      {'x': 1},
    ]);
    final path = jsonItemPath(const ['q"\\\n']);
    expect(
      JsonTransform(filter: '$path == 1')
          .applyTo(document, document.root!)
          .count,
      1,
    );
  });
}
