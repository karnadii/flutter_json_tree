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
    expect(options.copyWith(regex: true).regex, isTrue);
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
    expect(document.encodeNode(document.root!), '{"a":{"b":1}}');
    expect(document.encodeSelection([document.nodes[2]]), '1');
    expect(document.queryJsonPath(r'$.a.b').single.value, 1);
    expect(kMaxJsonDepth, greaterThan(0));
    expect(kMaxJsonNodes, greaterThan(0));
    expect(JsonTreeStrings.defaults.regex, isNotEmpty);
  });

  test('core barrel exposes editing, validation, and history', () {
    final document = JsonDocument.parse({'a': 1});
    final target = document.queryJsonPath(r'$.a').single;

    const edit = JsonSetValueEdit(targetId: JsonNodeId(1), value: 2);
    expect(edit, isA<JsonEdit>());

    final result = document.applyEdit(
      JsonSetValueEdit(targetId: target.id, value: 2),
    );
    expect(result.applied, isTrue);
    expect(result.validation.isValid, isTrue);
    expect(result.affectedNodeId, target.id);
    expect(result.document.encode(), '{"a":2}');

    final renamed = result.document.renameKey(target.id, 'b');
    expect(renamed.applied, isTrue);
    expect(renamed.document.encode(), '{"b":2}');

    final inserted = renamed.document.insert(
      renamed.document.root!.id,
      3,
      key: 'c',
    );
    expect(inserted.applied, isTrue);
    expect(inserted.document.encode(), '{"b":2,"c":3}');

    final moved = inserted.document.move(
      inserted.affectedNodeId!,
      inserted.document.root!.id,
      newKey: 'd',
    );
    expect(moved.applied, isTrue);

    final duplicated = moved.document.duplicate(
      moved.document.nodes.firstWhere((n) => n.key == 'd').id,
    );
    expect(duplicated.applied, isTrue);

    final changed = duplicated.document.changeType(
      duplicated.affectedNodeId!,
      JsonNodeKind.array,
      initialValue: [1],
    );
    expect(changed.applied, isTrue);

    final removed = changed.document.remove(
      changed.document.nodes.firstWhere((n) => n.key == 'd').id,
    );
    expect(removed.applied, isTrue);

    final rejected = removed.document.setValue(const JsonNodeId(999), 1);
    expect(rejected.applied, isFalse);
    expect(rejected.validation.code, JsonEditErrorCode.nodeNotFound);
    expect(
      const JsonEditValidationResult.invalid(
        'no',
        code: JsonEditErrorCode.rejectedByValidator,
      ).isValid,
      isFalse,
    );

    final history = JsonEditHistory(maxEntries: 2)
      ..record(previous: document, edit: edit);
    expect(history.canUndo, isTrue);
    expect(history.undo(result.document)?.document, same(document));
    expect(history.canRedo, isTrue);
    expect(history.redo(document)?.document, same(result.document));
    history.markClean();
    expect(history.isDirty, isFalse);
    history.clear();
    expect(history.canUndo, isFalse);
  });

  test('core barrel exposes document change notifications', () {
    final previous = JsonDocument.parse({'a': 1});
    final edit = JsonSetValueEdit(targetId: previous.root!.id, value: 2);
    final result = previous.applyEdit(edit);
    final change = JsonDocumentChange(
      previousDocument: previous,
      document: result.document,
      edit: edit,
      source: JsonChangeSource.edit,
      affectedNodeId: result.affectedNodeId,
    );

    expect(change.previousDocument, same(previous));
    expect(change.document, same(result.document));
    expect(change.edit, edit);
    expect(change.source, JsonChangeSource.edit);
    expect(change.affectedNodeId, previous.root!.id);
    expect(change.toString(), contains('JsonChangeSource.edit'));
    expect(change.toString(), contains('affectedNodeId'));
    expect(JsonChangeSource.values, [
      JsonChangeSource.edit,
      JsonChangeSource.undo,
      JsonChangeSource.redo,
    ]);
  });
}
