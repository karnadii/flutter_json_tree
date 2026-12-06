// Smoke test for the Flutter-free public API. Only `flutter_json_tree_core.dart`
// is imported from the package; no widget or theme types are pulled in.
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

void main() {
  test('core barrel exposes document, format, and search options', () {
    const options = JsonTreeSearchOptions(
      caseSensitive: true,
      wholeWord: true,
      maxPatternLength: 128,
    );
    expect(options.caseSensitive, isTrue);
    expect(options.wholeWord, isTrue);
    expect(options.copyWith(useRegex: true).useRegex, isTrue);
    expect(options == JsonTreeSearchOptions.defaults, isFalse);

    const format = JsonTreeFormat(quoteKeys: true, rootLabel: 'root');
    expect(format.quoteKeys, isTrue);
    expect(format.rootLabel, 'root');
    expect(format.copyWith(clearRootLabel: true).rootLabel, isNull);

    final document = JsonDocument.parse({
      'a': {'b': 1},
    });
    expect(document.length, 5); // root, a, b, closing a, closing root
    expect(document.root!.isObject, isTrue);
    expect(document.encode(document.root!), '{"a":{"b":1}}');
    expect(document.encodeSelection([document.nodes[2]]), '1');
    expect(document.queryJsonPath(r'$.a.b').single.value, 1);
    expect(kMaxJsonDepth, greaterThan(0));
    expect(kMaxJsonNodes, greaterThan(0));
    expect(JsonTreeStrings.defaults.regexLabel, isNotEmpty);
  });
}
