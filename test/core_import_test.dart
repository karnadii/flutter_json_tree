// Smoke test for the Flutter-free public API. Only `flutter_json_tree_core.dart`
// is imported from the package; no widget or theme types are pulled in.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

void main() {
  test('core barrel exposes document, format, and search options', () {
    const options = JsonSearchOptions(
      caseSensitive: true,
      wholeWord: true,
      maxPatternLength: 128,
    );
    expect(options.caseSensitive, isTrue);
    expect(options.wholeWord, isTrue);
    expect(options.copyWith(regex: true).regex, isTrue);
    expect(options == JsonSearchOptions.defaults, isFalse);

    const format = JsonTreeFormat(quoteKeys: true, rootLabel: 'root');
    expect(format.quoteKeys, isTrue);
    expect(format.rootLabel, 'root');
    expect(format.copyWith(rootLabel: () => null).rootLabel, isNull);

    final document = JsonDocument.fromValue({
      'a': {'b': 1},
    });
    expect(document.length, 5); // root, a, b, closing a, closing root
    expect(document.root!.isObject, isTrue);
    expect(document.encodeNode(document.root!), '{"a":{"b":1}}');
    expect(document.encodeSelection([document.nodes[2]]), '1');
    expect(document.queryJsonPath(r'$.a.b').single.value, 1);
    expect(kMaxJsonDepth, greaterThan(0));
    expect(kMaxJsonNodes, greaterThan(0));
    expect(JsonEditorStrings.defaults.regex, isNotEmpty);
  });

  test('core barrel exposes JsonTextMatch with UTF-16 offsets', () {
    const match = JsonTextMatch(2, 3);
    expect(match.start, 2);
    expect(match.end, 3);
    expect(match, const JsonTextMatch(2, 3));
    expect(match.hashCode, const JsonTextMatch(2, 3).hashCode);
    expect(match == const JsonTextMatch(2, 4), isFalse);
    expect(match.toString(), 'JsonTextMatch(2, 3)');
    // Zero-width matches have equal start/end.
    expect(const JsonTextMatch(5, 5).start, const JsonTextMatch(5, 5).end);
    expect(JsonEditorStrings.defaults.revert, 'Revert');
    expect(JsonEditorStrings.defaults.copyRow, 'Copy row');
  });

  test('core barrel exposes editing, validation, and history', () {
    final document = JsonDocument.fromValue({'a': 1});
    final target = document.queryJsonPath(r'$.a').single;

    final edit = JsonSetValueEdit(targetId: const JsonNodeId(1), value: 2);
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
    final previous = JsonDocument.fromValue({'a': 1});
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

  test('core barrel exposes batch editing and validation sources', () {
    final document = JsonDocument.fromValue({'a': 1});
    final root = document.root!;
    final batch = JsonBatchEdit([
      JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      JsonSetValueEdit(targetId: const JsonNodeId(3), value: 3),
    ]);

    final validation = document.validateEdit(batch);
    expect(validation.isValid, isTrue);
    expect(validation.source, isNull);

    final result = document.applyEdits(batch.edits);
    expect(result.applied, isTrue);
    expect(result.document.encode(), '{"a":1,"b":3}');
    expect(result.edit, isA<JsonBatchEdit>());

    expect(JsonEditValidationSource.values, [
      JsonEditValidationSource.builtIn,
      JsonEditValidationSource.validator,
    ]);
    expect(
      const JsonEditValidationResult.invalid('x').source,
      JsonEditValidationSource.validator,
    );
    expect(
      const JsonEditValidationResult.invalid(
        'x',
        source: JsonEditValidationSource.builtIn,
      ).source,
      JsonEditValidationSource.builtIn,
    );

    final strings = JsonEditorStrings.defaults.edit;
    expect(strings.typeName(JsonNodeKind.object), strings.typeObject);
    expect(strings.errorMessage(JsonEditErrorCode.nodeNotFound), isNotEmpty);
    expect(strings.valuePlaceholderHint, 'value, {} or []');
  });

  test('core barrel exposes replace models and labels', () {
    expect(JsonTreeReplaceScope.values, [
      JsonTreeReplaceScope.all,
      JsonTreeReplaceScope.keys,
      JsonTreeReplaceScope.valuesOnly,
    ]);
    const result = JsonTreeReplaceResult(
      replacedCount: 2,
      affectedNodeCount: 1,
      skippedCount: 1,
    );
    expect(result.hasReplacements, isTrue);
    expect(result.isEmpty, isFalse);
    expect(
      result,
      const JsonTreeReplaceResult(
        replacedCount: 2,
        affectedNodeCount: 1,
        skippedCount: 1,
      ),
    );
    expect(result.toString(), contains('skippedCount: 1'));
    expect(const JsonTreeReplaceResult().isEmpty, isTrue);

    final strings = JsonEditorStrings.defaults.edit;
    expect(strings.replacedAnnouncement(3), 'Replaced 3');
    expect(
      strings.replacedWithSkippedAnnouncement(replaced: 3, skipped: 1),
      'Replaced 3, skipped 1',
    );
    expect(strings.replaceScopeKeys, 'Keys');
  });

  test('API-03 core barrel runs under plain Dart with no Flutter imports', () {
    final directory = Directory(
      '${Directory.current.path}/.dart_tool/json_tree_core_consumer_$pid',
    );
    try {
      directory.createSync(recursive: true);
      final file = File('${directory.path}/main.dart')
        ..writeAsStringSync(r"""
import 'package:flutter_json_tree/flutter_json_tree_core.dart';

void main() {
  final document = JsonDocument.parse('{"a":[1,2]}');
  if (document.root == null) throw StateError('missing root');
  if (document.nodeAtPath(['a', 0])!.value != 1) {
    throw StateError('wrong value');
  }
  final edit = document.applyEdit(
    JsonSetValueEdit(targetId: JsonNodeId(2), value: 9),
  );
  if (!edit.applied || edit.document.encode() != '{"a":[9,2]}') {
    throw StateError('edit failed');
  }
  final inserted = edit.document.insert(
    edit.document.root!.id,
    3,
    key: 'b',
  );
  if (!inserted.applied) throw StateError('insert failed');
  final diagnostics = validateJsonSchema(inserted.document, {
    'type': 'object',
    'properties': {
      'b': {'type': 'string'},
    },
  });
  if (diagnostics.length != 1 || diagnostics.single.code != 'type') {
    throw StateError('unexpected diagnostics: $diagnostics');
  }
  final history = JsonEditHistory(maxEntries: 2)
    ..record(previous: document, edit: JsonBatchEdit.empty());
  if (!history.canUndo) throw StateError('missing history');
  stdout.writeln('core-consumer-ok');
}
""");
      // Add the import needed only for stdout.
      file.writeAsStringSync("import 'dart:io';\n${file.readAsStringSync()}");
      final result = Process.runSync(Platform.environment['DART'] ?? 'dart', [
        'run',
        file.path,
      ], workingDirectory: Directory.current.path);
      expect(
        result.exitCode,
        0,
        reason: 'stdout: ${result.stdout}\nstderr: ${result.stderr}',
      );
      expect('${result.stdout}', contains('core-consumer-ok'));
    } finally {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    }
  });

  test('CORE-05 invalid configuration is rejected with assertions off', () {
    final directory = Directory(
      '${Directory.current.path}/.dart_tool/json_tree_release_mode_$pid',
    );
    try {
      directory.createSync(recursive: true);
      final file = File('${directory.path}/main.dart')
        ..writeAsStringSync(r"""
import 'dart:io';

import 'package:flutter_json_tree/flutter_json_tree_core.dart';

void main() {
  var assertionsEnabled = false;
  assert(assertionsEnabled = true);
  if (assertionsEnabled) throw StateError('assertions must be disabled');
  try {
    JsonEditHistory(maxEntries: -1);
    throw StateError('negative maxEntries was accepted');
  } on RangeError {
    // Expected: a real check, not an assert.
  }
  final history = JsonEditHistory(maxEntries: 0);
  final document = JsonDocument.parse('{"a":1}');
  history.record(previous: document, edit: JsonBatchEdit.empty());
  if (history.canUndo) throw StateError('zero history retained an entry');
  stdout.writeln('release-mode-ok');
}
""");
      final result = Process.runSync(Platform.environment['DART'] ?? 'dart', [
        'run',
        file.path,
      ], workingDirectory: Directory.current.path);
      expect(
        result.exitCode,
        0,
        reason: 'stdout: ${result.stdout}\nstderr: ${result.stderr}',
      );
      expect('${result.stdout}', contains('release-mode-ok'));
    } finally {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    }
  });
}
