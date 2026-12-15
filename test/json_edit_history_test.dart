// ignore_for_file: prefer_const_constructors
import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_test/flutter_test.dart';

JsonDocument documentWith(Object? value) => JsonDocument.fromValue(value);

JsonEdit editFor(int value) =>
    JsonSetValueEdit(targetId: const JsonNodeId(0), value: value);

void main() {
  group('JsonEditHistory', () {
    test('starts empty and clean', () {
      final history = JsonEditHistory();
      expect(history.maxEntries, 100);
      expect(history.canUndo, isFalse);
      expect(history.canRedo, isFalse);
      expect(history.undoCount, 0);
      expect(history.redoCount, 0);
      expect(history.isDirty, isFalse);
      expect(history.undo(documentWith(1)), isNull);
      expect(history.redo(documentWith(1)), isNull);
    });

    test('records entries and bounds them by maxEntries', () {
      final history = JsonEditHistory(maxEntries: 3);
      for (var i = 1; i <= 5; i++) {
        history.record(previous: documentWith(i), edit: editFor(i));
      }
      expect(history.undoCount, 3);
      expect(history.canUndo, isTrue);
      expect(history.redoCount, 0);
    });

    test('undo and redo walk the recorded documents', () {
      final history = JsonEditHistory();
      final d1 = documentWith(1);
      final d2 = documentWith(2);
      final d3 = documentWith(3);
      history.record(previous: d1, edit: editFor(2));
      history.record(previous: d2, edit: editFor(3));

      final undo1 = history.undo(d3);
      expect(undo1, isNotNull);
      expect(identical(undo1!.document, d2), isTrue);
      expect(undo1.edit, editFor(3));
      expect(history.redoCount, 1);
      expect(history.undoCount, 1);

      final undo2 = history.undo(d2);
      expect(identical(undo2!.document, d1), isTrue);
      expect(history.canUndo, isFalse);
      expect(history.redoCount, 2);

      final redo1 = history.redo(d1);
      expect(identical(redo1!.document, d2), isTrue);
      expect(redo1.edit, editFor(2));
      expect(history.undoCount, 1);

      final redo2 = history.redo(d2);
      expect(identical(redo2!.document, d3), isTrue);
      expect(history.canRedo, isFalse);
      expect(history.undoCount, 2);
    });

    test('recording a new edit clears the redo stack', () {
      final history = JsonEditHistory();
      history.record(previous: documentWith(1), edit: editFor(2));
      history.undo(documentWith(2));
      expect(history.canRedo, isTrue);
      history.record(previous: documentWith(1), edit: editFor(9));
      expect(history.canRedo, isFalse);
      expect(history.undoCount, 1);
    });

    test('isDirty follows the clean baseline', () {
      final history = JsonEditHistory();
      final d0 = documentWith(0);
      final d1 = documentWith(1);
      final d2 = documentWith(2);
      expect(history.isDirty, isFalse);

      history.record(previous: d0, edit: editFor(1));
      expect(history.isDirty, isTrue);
      history.record(previous: d1, edit: editFor(2));
      expect(history.isDirty, isTrue);

      history.undo(d2);
      expect(history.isDirty, isTrue);
      history.undo(d1);
      // Back at the initial baseline.
      expect(history.isDirty, isFalse);

      history.redo(d0);
      expect(history.isDirty, isTrue);
      history.redo(d1);
      expect(history.isDirty, isTrue);
      history.undo(d2);
      history.undo(d1);
      expect(history.isDirty, isFalse);
    });

    test('markClean moves the baseline', () {
      final history = JsonEditHistory();
      final d0 = documentWith(0);
      final d1 = documentWith(1);
      final d2 = documentWith(2);
      history.record(previous: d0, edit: editFor(1));
      history.record(previous: d1, edit: editFor(2));
      history.markClean();
      expect(history.isDirty, isFalse);

      history.undo(d2);
      expect(history.isDirty, isTrue);
      history.redo(d1);
      expect(history.isDirty, isFalse);
    });

    test('a branch at the same depth is not mistaken for the clean state', () {
      final history = JsonEditHistory();
      final d0 = documentWith(0);
      final d1 = documentWith(1);
      history.record(previous: d0, edit: editFor(1));
      history.markClean();
      expect(history.isDirty, isFalse);

      history.undo(d1);
      history.record(previous: d0, edit: editFor(7));
      expect(history.undoCount, 1);
      expect(history.isDirty, isTrue);
    });

    test('evicting the clean baseline keeps isDirty true', () {
      final history = JsonEditHistory(maxEntries: 1);
      history.markClean();
      history.record(previous: documentWith(0), edit: editFor(1));
      expect(history.isDirty, isTrue);
      history.record(previous: documentWith(1), edit: editFor(2));
      expect(history.undoCount, 1);
      // The baseline is no longer reachable.
      expect(history.isDirty, isTrue);
      history.undo(documentWith(2));
      expect(history.isDirty, isTrue);
      history.markClean();
      expect(history.isDirty, isFalse);
    });

    test('clear resets stacks and dirtiness', () {
      final history = JsonEditHistory();
      history.record(previous: documentWith(0), edit: editFor(1));
      history.undo(documentWith(1));
      // Undoing the only edit returns to the initial clean baseline.
      expect(history.isDirty, isFalse);
      history.redo(documentWith(0));
      expect(history.isDirty, isTrue);
      history.clear();
      expect(history.canUndo, isFalse);
      expect(history.canRedo, isFalse);
      expect(history.isDirty, isFalse);
    });

    test('CORE-05 maxEntries zero keeps no undo steps', () {
      final history = JsonEditHistory(maxEntries: 0);
      history.record(previous: documentWith(0), edit: editFor(1));
      expect(history.undoCount, 0);
      expect(history.canUndo, isFalse);
      expect(history.isDirty, isTrue);
    });

    test('CORE-05 negative maxEntries is rejected', () {
      expect(() => JsonEditHistory(maxEntries: -1), throwsRangeError);
    });
  });

  group('JsonEdit value objects', () {
    test('edits implement equality, hashCode, and toString', () {
      final edits = <JsonEdit>[
        JsonSetValueEdit(targetId: const JsonNodeId(1), value: {'a': 1}),
        JsonRenameKeyEdit(targetId: const JsonNodeId(1), newKey: 'x'),
        JsonInsertEdit(
          parentId: const JsonNodeId(1),
          value: 2,
          key: 'x',
          index: 0,
        ),
        JsonRemoveEdit(targetId: const JsonNodeId(1)),
        JsonMoveEdit(
          targetId: const JsonNodeId(1),
          newParentId: const JsonNodeId(2),
          index: 0,
          newKey: 'x',
        ),
        JsonDuplicateEdit(targetId: const JsonNodeId(1), newKey: 'x'),
        JsonChangeTypeEdit(
          targetId: const JsonNodeId(1),
          newKind: JsonNodeKind.string,
          initialValue: 'v',
        ),
      ];
      for (final edit in edits) {
        expect(edit.toString(), contains(edit.runtimeType.toString()));
      }

      expect(
        JsonRenameKeyEdit(targetId: const JsonNodeId(1), newKey: 'x'),
        JsonRenameKeyEdit(targetId: const JsonNodeId(1), newKey: 'x'),
      );
      expect(
        JsonRenameKeyEdit(targetId: const JsonNodeId(1), newKey: 'x'),
        isNot(JsonRenameKeyEdit(targetId: const JsonNodeId(1), newKey: 'y')),
      );
      expect(
        JsonRenameKeyEdit(targetId: const JsonNodeId(1), newKey: 'x').hashCode,
        JsonRenameKeyEdit(targetId: const JsonNodeId(1), newKey: 'x').hashCode,
      );
      expect(
        JsonRemoveEdit(targetId: const JsonNodeId(1)),
        isNot(JsonRemoveEdit(targetId: const JsonNodeId(2))),
      );
      expect(
        JsonSetValueEdit(targetId: const JsonNodeId(1), value: 1),
        isNot(JsonSetValueEdit(targetId: const JsonNodeId(2), value: 1)),
      );
      expect(
        JsonInsertEdit(parentId: const JsonNodeId(1), value: 1),
        isNot(JsonInsertEdit(parentId: const JsonNodeId(1), value: 2)),
      );
      expect(
        JsonMoveEdit(
          targetId: const JsonNodeId(1),
          newParentId: const JsonNodeId(2),
        ),
        isNot(
          JsonMoveEdit(
            targetId: const JsonNodeId(1),
            newParentId: const JsonNodeId(3),
          ),
        ),
      );
      expect(
        JsonDuplicateEdit(targetId: const JsonNodeId(1)),
        isNot(JsonDuplicateEdit(targetId: const JsonNodeId(1), newKey: 'x')),
      );
      expect(
        JsonChangeTypeEdit(
          targetId: const JsonNodeId(1),
          newKind: JsonNodeKind.array,
        ),
        isNot(
          JsonChangeTypeEdit(
            targetId: const JsonNodeId(1),
            newKind: JsonNodeKind.object,
          ),
        ),
      );
    });

    test('validation results implement equality and toString', () {
      const valid = JsonEditValidationResult.valid();
      expect(valid.isValid, isTrue);
      expect(valid.message, isNull);
      expect(valid.code, isNull);
      expect(valid, const JsonEditValidationResult.valid());
      expect(valid.toString(), contains('valid'));

      const invalid = JsonEditValidationResult.invalid(
        'bad',
        code: JsonEditErrorCode.duplicateKey,
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.message, 'bad');
      expect(invalid.code, JsonEditErrorCode.duplicateKey);
      expect(
        invalid,
        const JsonEditValidationResult.invalid(
          'bad',
          code: JsonEditErrorCode.duplicateKey,
        ),
      );
      expect(invalid, isNot(const JsonEditValidationResult.invalid('other')));
      expect(invalid.toString(), contains('duplicateKey'));
    });
  });
}
