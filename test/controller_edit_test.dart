// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

JsonNode nodeWithKey(JsonTreeController controller, String key) =>
    controller.document.nodes.firstWhere((node) => node.key == key);

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('edit API', () {
    test('every convenience method funnels through applyEdit', () {
      final controller = JsonTreeController()
        ..load({
          'group': {'x': 1},
          'b': 2,
        });
      addTearDown(controller.dispose);

      final x = nodeWithKey(controller, 'x');
      final set = controller.setValue(x.id, 10);
      expect(set.applied, isTrue);
      expect(set.affectedNodeId, x.id);
      expect(controller.document.nodeById(x.id)!.value, 10);
      expect(controller.toJson(), {
        'group': {'x': 10},
        'b': 2,
      });
      expect(controller.encode(), '{"group":{"x":10},"b":2}');
      expect(controller.allNodes, isNotEmpty);
      expect(controller.visibleNodes, isNotEmpty);

      final group = nodeWithKey(controller, 'group');
      expect(controller.renameKey(group.id, 'renamed').applied, isTrue);
      expect(controller.toJson(), {
        'renamed': {'x': 10},
        'b': 2,
      });

      final inserted = controller.insert(
        controller.document.root!.id,
        3,
        key: 'c',
      );
      expect(inserted.applied, isTrue);
      expect(inserted.affectedNodeId, isNotNull);
      expect(controller.document.nodeById(inserted.affectedNodeId!)!.value, 3);
      expect(controller.toJson(), {
        'renamed': {'x': 10},
        'b': 2,
        'c': 3,
      });

      final b = nodeWithKey(controller, 'b');
      final moved = controller.move(
        b.id,
        nodeWithKey(controller, 'renamed').id,
        newKey: 'y',
      );
      expect(moved.applied, isTrue);
      expect(controller.document.nodeById(b.id), isNotNull);
      expect(controller.toJson(), {
        'renamed': {'x': 10, 'y': 2},
        'c': 3,
      });

      final duplicated = controller.duplicate(
        nodeWithKey(controller, 'c').id,
        newKey: 'd',
      );
      expect(duplicated.applied, isTrue);
      expect(controller.toJson(), {
        'renamed': {'x': 10, 'y': 2},
        'c': 3,
        'd': 3,
      });

      final c = nodeWithKey(controller, 'c');
      final changed = controller.changeType(
        c.id,
        JsonNodeKind.array,
        initialValue: [1, 2],
      );
      expect(changed.applied, isTrue);
      expect(controller.document.nodeById(c.id)!.isArray, isTrue);
      expect(controller.toJson(), {
        'renamed': {'x': 10, 'y': 2},
        'c': [1, 2],
        'd': 3,
      });

      final d = nodeWithKey(controller, 'd');
      final removed = controller.remove(d.id);
      expect(removed.applied, isTrue);
      expect(removed.affectedNodeId, d.id);
      expect(controller.toJson(), {
        'renamed': {'x': 10, 'y': 2},
        'c': [1, 2],
      });

      final direct = controller.applyEdit(
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'y').id, value: 7),
      );
      expect(direct.applied, isTrue);
      expect(controller.toJson(), {
        'renamed': {'x': 10, 'y': 7},
        'c': [1, 2],
      });
      expect(controller.undoCount, 8);
    });

    test('toJson and encode reflect the edited document', () {
      final controller = JsonTreeController()
        ..load({
          'a': [1],
        });
      addTearDown(controller.dispose);

      controller.insert(nodeWithKey(controller, 'a').id, 2);
      expect(controller.toJson(), {
        'a': [1, 2],
      });
      expect(controller.encode(), '{"a":[1,2]}');
      expect(
        controller.encode(indent: '  '),
        '{\n'
        '  "a": [\n'
        '    1,\n'
        '    2\n'
        '  ]\n'
        '}',
      );
    });

    test('rejected edits leave the controller untouched', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      var documentNotifications = 0;
      var changes = 0;
      controller.documentListenable.addListener(() => documentNotifications++);
      controller.onChanged = (_) => changes++;

      final before = controller.document;
      final rejected = controller.setValue(const JsonNodeId(999), 1);

      expect(rejected.applied, isFalse);
      expect(rejected.validation.code, JsonEditErrorCode.nodeNotFound);
      expect(rejected.document, same(before));
      expect(controller.document, same(before));
      expect(controller.canUndo, isFalse);
      expect(controller.undoCount, 0);
      expect(documentNotifications, 0);
      expect(changes, 0);
    });

    test('load remembers parse limits as edit defaults', () {
      final depthBound = JsonTreeController()..load(1, maxDepth: 0);
      addTearDown(depthBound.dispose);
      final depthRejected = depthBound.setValue(depthBound.document.root!.id, {
        'a': 1,
      });
      expect(depthRejected.applied, isFalse);
      expect(depthRejected.validation.code, JsonEditErrorCode.maxDepthExceeded);
      final depthOverride = depthBound.applyEdit(
        JsonSetValueEdit(
          targetId: depthBound.document.root!.id,
          value: {'a': 1},
        ),
        maxDepth: 10,
      );
      expect(depthOverride.applied, isTrue);

      final nodeBound = JsonTreeController()..load({'a': 1}, maxNodes: 3);
      addTearDown(nodeBound.dispose);
      final nodeRejected = nodeBound.insert(nodeBound.document.root!.id, [
        1,
        2,
        3,
      ], key: 'b');
      expect(nodeRejected.applied, isFalse);
      expect(nodeRejected.validation.code, JsonEditErrorCode.maxNodesExceeded);
      final nodeOverride = nodeBound.applyEdit(
        JsonInsertEdit(
          parentId: nodeBound.document.root!.id,
          value: [1, 2, 3],
          key: 'b',
        ),
        maxNodes: 100,
      );
      expect(nodeOverride.applied, isTrue);
    });
  });

  group('history', () {
    test('undo, redo, counts, dirty state, and bounded history', () {
      final controller = JsonTreeController(maxHistoryEntries: 2)
        ..load({'a': 1});
      addTearDown(controller.dispose);

      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isFalse);
      expect(controller.isDirty, isFalse);

      for (final value in [2, 3, 4]) {
        controller.setValue(nodeWithKey(controller, 'a').id, value);
      }
      expect(controller.undoCount, 2);
      expect(controller.canUndo, isTrue);
      expect(controller.isDirty, isTrue);
      expect(controller.toJson(), {'a': 4});

      expect(controller.undo(), isTrue);
      expect(controller.toJson(), {'a': 3});
      expect(controller.redoCount, 1);
      expect(controller.canRedo, isTrue);

      expect(controller.redo(), isTrue);
      expect(controller.toJson(), {'a': 4});
      expect(controller.undo(), isTrue);

      // A new edit discards the redo branch.
      controller.setValue(nodeWithKey(controller, 'a').id, 9);
      expect(controller.redoCount, 0);
      expect(controller.redo(), isFalse);

      controller.markClean();
      expect(controller.isDirty, isFalse);
      controller.setValue(nodeWithKey(controller, 'a').id, 10);
      expect(controller.isDirty, isTrue);

      controller.clearHistory();
      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isFalse);
      expect(controller.isDirty, isFalse);
      expect(controller.undo(), isFalse);
      expect(controller.redo(), isFalse);
    });

    test('maxHistoryEntries zero keeps no undo steps but tracks dirtiness', () {
      final controller = JsonTreeController(maxHistoryEntries: 0)
        ..load({'a': 1});
      addTearDown(controller.dispose);
      controller.setValue(nodeWithKey(controller, 'a').id, 2);
      expect(controller.canUndo, isFalse);
      expect(controller.undoCount, 0);
      expect(controller.isDirty, isTrue);
      expect(controller.undo(), isFalse);
    });

    test('negative maxHistoryEntries is rejected', () {
      expect(
        () => JsonTreeController(maxHistoryEntries: -1),
        throwsAssertionError,
      );
    });

    test('setDocument and load reset history', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);

      controller.setValue(nodeWithKey(controller, 'a').id, 2);
      expect(controller.canUndo, isTrue);

      controller.load({'b': 2});
      expect(controller.canUndo, isFalse);
      expect(controller.canRedo, isFalse);
      expect(controller.isDirty, isFalse);

      controller.setValue(nodeWithKey(controller, 'b').id, 3);
      expect(controller.canUndo, isTrue);
      controller.setDocument(JsonDocument.parse({'c': 3}));
      expect(controller.canUndo, isFalse);
      expect(controller.isDirty, isFalse);
    });

    test('clearHistory is a no-op without history to discard', () {
      final controller = JsonTreeController();
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.documentListenable.addListener(() => notifications++);
      controller.clearHistory();
      expect(notifications, 0);
    });
  });

  group('change notifications', () {
    test('onChanged reports edits, undo, and redo accurately', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final changes = <JsonDocumentChange>[];
      controller.onChanged = changes.add;

      final before = controller.document;
      final edit = JsonSetValueEdit(
        targetId: nodeWithKey(controller, 'a').id,
        value: 2,
      );
      final result = controller.applyEdit(edit);
      expect(changes, hasLength(1));
      var change = changes.single;
      expect(change.previousDocument, same(before));
      expect(change.document, same(result.document));
      expect(change.document, same(controller.document));
      expect(change.edit, edit);
      expect(change.source, JsonChangeSource.edit);
      expect(change.affectedNodeId, result.affectedNodeId);

      final edited = controller.document;
      expect(controller.undo(), isTrue);
      expect(changes, hasLength(2));
      change = changes.last;
      expect(change.previousDocument, same(edited));
      expect(change.document, same(before));
      expect(change.edit, edit);
      expect(change.source, JsonChangeSource.undo);
      expect(change.affectedNodeId, edit.targetId);

      expect(controller.redo(), isTrue);
      expect(changes, hasLength(3));
      expect(changes.last.previousDocument, same(before));
      expect(changes.last.document, same(edited));
      expect(changes.last.source, JsonChangeSource.redo);
      expect(changes.last.affectedNodeId, result.affectedNodeId);

      final rejected = controller.setValue(const JsonNodeId(999), 1);
      expect(rejected.applied, isFalse);
      expect(changes, hasLength(3));
    });

    test('documentListenable fires for every document transition', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.documentListenable.addListener(() => notifications++);

      controller.setValue(nodeWithKey(controller, 'a').id, 2);
      expect(notifications, 1);
      controller.undo();
      expect(notifications, 2);
      controller.redo();
      expect(notifications, 3);

      controller.setDocument(JsonDocument.parse({'b': 2}));
      expect(notifications, 4);

      controller.setValue(nodeWithKey(controller, 'b').id, 3);
      expect(notifications, 5);
      controller.clearHistory();
      expect(notifications, 6);

      controller.setValue(const JsonNodeId(999), 1);
      expect(notifications, 6);
    });

    test('undo and redo report meaningful affected node ids', () {
      final controller = JsonTreeController()
        ..load({
          'obj': {'a': 1, 'b': 2},
          'list': [1, 2],
          'num': 3,
        });
      addTearDown(controller.dispose);
      final changes = <JsonDocumentChange>[];
      controller.onChanged = changes.add;
      JsonDocumentChange last() => changes.last;

      final a = nodeWithKey(controller, 'a');
      controller.setValue(a.id, 10);
      expect(last().affectedNodeId, a.id);
      controller.undo();
      expect(last().affectedNodeId, a.id);
      controller.redo();
      expect(last().affectedNodeId, a.id);

      final obj = nodeWithKey(controller, 'obj');
      controller.renameKey(obj.id, 'renamed');
      expect(last().affectedNodeId, obj.id);
      controller.undo();
      expect(last().affectedNodeId, obj.id);
      controller.redo();
      expect(last().affectedNodeId, obj.id);

      final number = nodeWithKey(controller, 'num');
      controller.changeType(number.id, JsonNodeKind.string);
      expect(last().affectedNodeId, number.id);
      controller.undo();
      expect(last().affectedNodeId, number.id);
      controller.redo();
      expect(last().affectedNodeId, number.id);

      final list = nodeWithKey(controller, 'list');
      final first = controller.document.childrenOf(list).first;
      controller.move(
        first.id,
        nodeWithKey(controller, 'renamed').id,
        newKey: 'moved',
      );
      expect(last().affectedNodeId, first.id);
      controller.undo();
      expect(last().affectedNodeId, first.id);
      controller.redo();
      expect(last().affectedNodeId, first.id);

      final moved = nodeWithKey(controller, 'moved');
      controller.remove(moved.id);
      expect(last().affectedNodeId, moved.id);
      controller.undo();
      expect(last().affectedNodeId, moved.id);
      controller.redo();
      expect(last().affectedNodeId, moved.id);

      // Inserts disappear on undo, so the parent is the restored target.
      final root = controller.document.root!;
      final inserted = controller.insert(root.id, 5, key: 'five');
      final insertedId = inserted.affectedNodeId!;
      expect(last().affectedNodeId, insertedId);
      controller.undo();
      expect(last().affectedNodeId, root.id);
      controller.redo();
      expect(last().affectedNodeId, insertedId);

      // Duplicates restore the original on undo, the clone on redo.
      final five = nodeWithKey(controller, 'five');
      final duplicated = controller.duplicate(five.id, newKey: 'six');
      final cloneId = duplicated.affectedNodeId!;
      expect(last().affectedNodeId, cloneId);
      controller.undo();
      expect(last().affectedNodeId, five.id);
      controller.redo();
      expect(last().affectedNodeId, cloneId);
    });

    test('node ids stay monotonic across undo and redo', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final root = controller.document.root!;

      final first = controller.insert(root.id, 2, key: 'b');
      final firstId = first.affectedNodeId!;

      expect(controller.undo(), isTrue);
      final second = controller.insert(root.id, 3, key: 'c');
      final secondId = second.affectedNodeId!;
      expect(secondId.index, greaterThan(firstId.index));

      expect(controller.undo(), isTrue);
      expect(controller.redo(), isTrue);
      final third = controller.insert(root.id, 4, key: 'd');
      expect(third.affectedNodeId!.index, greaterThan(secondId.index));
    });
  });

  group('validators', () {
    test('controller and per-call validators both gate edits in order', () {
      final calls = <String>[];
      final controller = JsonTreeController(
        validator: (document, edit) {
          calls.add('controller');
          return JsonEditValidationResult.valid();
        },
      )..load({'a': 1});
      addTearDown(controller.dispose);

      final rejected = controller.setValue(
        nodeWithKey(controller, 'a').id,
        2,
        validator: (document, edit) {
          calls.add('call');
          return const JsonEditValidationResult.invalid('nope');
        },
      );
      expect(rejected.applied, isFalse);
      expect(rejected.validation.code, JsonEditErrorCode.rejectedByValidator);
      expect(calls, ['controller', 'call']);
      expect(controller.toJson(), {'a': 1});
      expect(controller.canUndo, isFalse);

      calls.clear();
      controller.validator = (document, edit) {
        calls.add('second');
        return const JsonEditValidationResult.invalid('blocked');
      };
      final blocked = controller.setValue(
        nodeWithKey(controller, 'a').id,
        3,
        validator: (document, edit) {
          calls.add('never');
          return JsonEditValidationResult.valid();
        },
      );
      expect(blocked.applied, isFalse);
      expect(calls, ['second']);

      controller.validator = null;
      final applied = controller.setValue(nodeWithKey(controller, 'a').id, 4);
      expect(applied.applied, isTrue);
      expect(controller.toJson(), {'a': 4});
    });

    test('validators inspect the pre-edit document', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final current = controller.document;
      JsonDocument? seen;
      final result = controller.setValue(
        nodeWithKey(controller, 'a').id,
        2,
        validator: (document, edit) {
          seen = document;
          return JsonEditValidationResult.valid();
        },
      );
      expect(result.applied, isTrue);
      expect(seen, same(current));
    });
  });

  group('state preservation across edits', () {
    test('collapsed collections survive edits and are pruned when retyped', () {
      final controller = JsonTreeController()
        ..load({
          'a': {'b': 1},
          'c': {'d': 2},
        });
      addTearDown(controller.dispose);

      controller.setExpanded(nodeWithKey(controller, 'a'), false);
      expect(controller.isExpanded(nodeWithKey(controller, 'a')), isFalse);

      controller.setValue(nodeWithKey(controller, 'd').id, 5);
      expect(controller.isExpanded(nodeWithKey(controller, 'a')), isFalse);

      controller.insert(controller.document.root!.id, 3, key: 'e');
      expect(controller.isExpanded(nodeWithKey(controller, 'a')), isFalse);

      controller.renameKey(nodeWithKey(controller, 'c').id, 'renamed');
      expect(controller.isExpanded(nodeWithKey(controller, 'a')), isFalse);

      controller.changeType(
        nodeWithKey(controller, 'a').id,
        JsonNodeKind.string,
      );
      // The collapsed id now points at a primitive, so it was pruned.
      expect(controller.areAllExpanded, isTrue);
    });

    test('removing a collapsed collection prunes it from expansion state', () {
      final controller = JsonTreeController()
        ..load({
          'a': {'b': 1},
          'c': {'d': 2},
        });
      addTearDown(controller.dispose);

      final c = nodeWithKey(controller, 'c');
      controller.setExpanded(c, false);
      expect(controller.areAllExpanded, isFalse);

      controller.remove(c.id);
      expect(controller.areAllExpanded, isTrue);
    });

    test('selection survives edits and re-canonicalizes after moves', () {
      final controller = JsonTreeController()
        ..load({
          'a': {'x': 1},
          'b': {'y': 2},
        });
      addTearDown(controller.dispose);

      controller.setSelected(nodeWithKey(controller, 'a'), true);
      controller.setSelected(nodeWithKey(controller, 'b'), true);
      expect(controller.selectionCount, 2);

      controller.setValue(nodeWithKey(controller, 'x').id, 10);
      expect(controller.selectionCount, 2);
      expect(controller.isSelected(nodeWithKey(controller, 'a')), isTrue);
      expect(controller.isSelected(nodeWithKey(controller, 'b')), isTrue);

      final moved = controller.move(
        nodeWithKey(controller, 'b').id,
        nodeWithKey(controller, 'a').id,
        newKey: 'b',
      );
      expect(moved.applied, isTrue);
      // b now lives inside selected a, so its own id is absorbed.
      expect(controller.selectionCount, 1);
      expect(controller.selectedNodes.single.key, 'a');
      expect(controller.isSelected(nodeWithKey(controller, 'b')), isTrue);
    });

    test('removing a selected node prunes it and clears its anchor', () {
      final controller = JsonTreeController()..load({'a': 1, 'b': 2});
      addTearDown(controller.dispose);

      final b = nodeWithKey(controller, 'b');
      controller.setSelected(b, true);
      controller.setSelectionAnchor(b);
      expect(controller.selectionCount, 1);
      expect(controller.selectionAnchor, b.id);

      controller.remove(b.id);
      expect(controller.hasSelection, isFalse);
      expect(controller.selectionCount, 0);
      expect(controller.selectionAnchor, isNull);
    });

    test('selectionListenable fires when a selected node is edited', () {
      final controller = JsonTreeController()..load({'a': 1, 'b': 2});
      addTearDown(controller.dispose);
      final a = nodeWithKey(controller, 'a');
      controller.setSelected(a, true);
      var notifications = 0;
      controller.selectionListenable.addListener(() => notifications++);

      controller.setValue(a.id, 3);
      expect(notifications, 1);
      expect(controller.selectionCount, 1);
      expect(controller.selectedNodes.single.value, 3);

      controller.renameKey(a.id, 'renamed');
      expect(notifications, 2);
      expect(controller.selectedNodes.single.key, 'renamed');

      controller.clearSelection();
      expect(notifications, 3);
    });

    test('active search re-evaluates matches after edit, undo, and redo', () {
      final controller = JsonTreeController()..load({'a': 1, 'b': 2});
      addTearDown(controller.dispose);

      controller.search('1');
      expect(controller.hasSearchQuery, isTrue);
      final matchesBefore = controller.visibleMatchCount;
      expect(matchesBefore, greaterThan(0));

      controller.setValue(nodeWithKey(controller, 'a').id, 3);
      expect(controller.searchQuery, '1');
      expect(controller.visibleMatchCount, 0);

      controller.undo();
      expect(controller.visibleMatchCount, matchesBefore);

      controller.redo();
      expect(controller.visibleMatchCount, 0);
    });

    test('filter-to-matches search keeps working across edits', () {
      final controller = JsonTreeController()..load({'a': 1, 'b': 2});
      addTearDown(controller.dispose);
      controller.filterToMatches = true;
      controller.search('2');
      expect(controller.visibleMatchCount, 1);

      controller.setValue(nodeWithKey(controller, 'b').id, 5);
      expect(controller.visibleMatchCount, 0);

      controller.undo();
      expect(controller.visibleMatchCount, 1);
    });
  });

  group('batch edits', () {
    test('applyEdits records one undo step and one change notification', () {
      final controller = JsonTreeController()..load({'a': 1, 'b': 2});
      addTearDown(controller.dispose);
      final changes = <JsonDocumentChange>[];
      controller.onChanged = changes.add;
      final before = controller.document;

      final result = controller.applyEdits([
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'a').id, value: 10),
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'b').id, value: 20),
      ]);

      expect(result.applied, isTrue);
      expect(controller.toJson(), {'a': 10, 'b': 20});
      expect(controller.undoCount, 1);
      expect(controller.isDirty, isTrue);
      expect(changes, hasLength(1));
      expect(changes.single.edit, isA<JsonBatchEdit>());
      expect(changes.single.previousDocument, same(before));

      expect(controller.undo(), isTrue);
      expect(controller.toJson(), {'a': 1, 'b': 2});
      expect(controller.redo(), isTrue);
      expect(controller.toJson(), {'a': 10, 'b': 20});
      expect(changes, hasLength(3));
    });

    test('a rejected batch leaves history and listeners untouched', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      var changes = 0;
      var documentNotifications = 0;
      controller.onChanged = (_) => changes++;
      controller.documentListenable.addListener(() => documentNotifications++);
      final before = controller.document;

      final result = controller.applyEdits([
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'a').id, value: 2),
        JsonRemoveEdit(targetId: const JsonNodeId(9999)),
      ]);

      expect(result.applied, isFalse);
      expect(result.validation.code, JsonEditErrorCode.nodeNotFound);
      expect(controller.document, same(before));
      expect(controller.toJson(), {'a': 1});
      expect(controller.canUndo, isFalse);
      expect(changes, 0);
      expect(documentNotifications, 0);
    });

    test('undo of a batch reports a restored sub-edit target', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final changes = <JsonDocumentChange>[];
      controller.onChanged = changes.add;
      final root = controller.document.root!;
      final insertedId = JsonNodeId(controller.document.length);

      final result = controller.applyEdits([
        JsonInsertEdit(parentId: root.id, key: 'b', value: 1),
        JsonSetValueEdit(targetId: insertedId, value: 5),
      ]);
      expect(result.applied, isTrue);
      expect(controller.document.nodeById(insertedId)!.value, 5);

      expect(controller.undo(), isTrue);
      expect(controller.document.nodeById(insertedId), isNull);
      expect(changes.last.affectedNodeId, root.id);
      expect(changes.last.edit, isA<JsonBatchEdit>());
    });
  });

  group('validateEdit', () {
    test('is a dry run using controller limits and validators', () {
      final calls = <String>[];
      final controller = JsonTreeController(
        validator: (document, edit) {
          calls.add('controller');
          return const JsonEditValidationResult.valid();
        },
      )..load({'a': 1}, maxDepth: 3);
      addTearDown(controller.dispose);
      var changes = 0;
      var documentNotifications = 0;
      controller.onChanged = (_) => changes++;
      controller.documentListenable.addListener(() => documentNotifications++);
      final before = controller.document;
      final a = nodeWithKey(controller, 'a');

      final valid = controller.validateEdit(
        JsonSetValueEdit(targetId: a.id, value: 2),
      );
      expect(valid.isValid, isTrue);
      expect(calls, ['controller']);
      expect(controller.document, same(before));
      expect(controller.canUndo, isFalse);
      expect(controller.undoCount, 0);
      expect(documentNotifications, 0);
      expect(changes, 0);
      expect(controller.toJson(), {'a': 1});

      calls.clear();
      final tooDeep = controller.validateEdit(
        JsonSetValueEdit(
          targetId: a.id,
          value: {
            'x': {
              'y': {'z': 1},
            },
          },
        ),
      );
      expect(tooDeep.isValid, isFalse);
      expect(tooDeep.code, JsonEditErrorCode.maxDepthExceeded);
      expect(calls, isEmpty);

      final perCall = controller.validateEdit(
        JsonSetValueEdit(targetId: a.id, value: 3),
        validator: (document, edit) {
          calls.add('call');
          return const JsonEditValidationResult.invalid('nope');
        },
      );
      expect(perCall.isValid, isFalse);
      expect(perCall.source, JsonEditValidationSource.validator);
      expect(calls, ['controller', 'call']);
      expect(controller.document, same(before));
      expect(changes, 0);
    });
  });

  group('editing target', () {
    test('begin, cancel, and listenable notifications', () {
      final controller = JsonTreeController()
        ..load({
          'a': 1,
          'b': {'c': 2},
        });
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.editingListenable.addListener(() => notifications++);
      expect(controller.isEditing, isFalse);
      expect(controller.editingTarget, isNull);

      final a = nodeWithKey(controller, 'a');
      controller.beginEdit(a.id);
      expect(controller.isEditing, isTrue);
      expect(
        controller.editingTarget,
        JsonTreeEditingTarget(nodeId: a.id, field: JsonTreeEditField.value),
      );
      expect(notifications, 1);

      controller.beginEdit(a.id, field: JsonTreeEditField.key);
      expect(controller.editingTarget!.field, JsonTreeEditField.key);
      expect(notifications, 2);

      controller.cancelEdit();
      expect(controller.editingTarget, isNull);
      expect(controller.isEditing, isFalse);
      expect(notifications, 3);
      controller.cancelEdit();
      expect(notifications, 3);
    });

    test('missing ids and closing brackets are ignored', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      controller.beginEdit(const JsonNodeId(9999));
      expect(controller.editingTarget, isNull);
      controller.beginEdit(controller.document.nodes.last.id);
      expect(controller.editingTarget, isNull);
    });

    test('clears when the target is removed or the document is replaced', () {
      final controller = JsonTreeController()..load({'a': 1, 'b': 2});
      addTearDown(controller.dispose);

      final b = nodeWithKey(controller, 'b');
      controller.beginEdit(b.id);
      controller.remove(b.id);
      expect(controller.editingTarget, isNull);

      final a = nodeWithKey(controller, 'a');
      controller.beginEdit(a.id);
      controller.setValue(a.id, 10);
      expect(controller.editingTarget, isNotNull);

      controller.setDocument(JsonDocument.parse({'x': 1}));
      expect(controller.editingTarget, isNull);
    });

    test('undo that removes the target clears the editing target', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final root = controller.document.root!;
      final inserted = controller.insert(root.id, 2, key: 'b');
      final id = inserted.affectedNodeId!;
      controller.beginEdit(id);
      expect(controller.editingTarget, isNotNull);

      expect(controller.undo(), isTrue);
      expect(controller.editingTarget, isNull);
    });
  });

  group('provisional inserts', () {
    test(
      'begin and discard leave history, dirty state, and onChanged clean',
      () {
        final controller = JsonTreeController()..load({'a': 1});
        addTearDown(controller.dispose);
        var changes = 0;
        controller.onChanged = (_) => changes++;
        final root = controller.document.root!;

        final result = controller.beginProvisionalInsert(
          JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
        );
        expect(result.applied, isTrue);
        expect(controller.toJson(), {'a': 1, 'b': 2});
        expect(controller.canUndo, isFalse);
        expect(controller.isDirty, isFalse);
        expect(changes, 0);
        expect(controller.visibleNodes.any((node) => node.key == 'b'), isTrue);

        controller.discardProvisionalInsert();
        expect(controller.toJson(), {'a': 1});
        expect(controller.canUndo, isFalse);
        expect(controller.isDirty, isFalse);
        expect(changes, 0);

        // Discarding again is a no-op.
        controller.discardProvisionalInsert();
        expect(controller.toJson(), {'a': 1});
      },
    );

    test('commit records one undo step and one change notification', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      var changes = 0;
      controller.onChanged = (_) => changes++;
      final root = controller.document.root!;

      final inserted = controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      final id = inserted.affectedNodeId!;
      final committed = controller.commitProvisionalInsert([
        JsonSetValueEdit(targetId: id, value: 3),
      ]);

      expect(committed.applied, isTrue);
      expect(controller.toJson(), {'a': 1, 'b': 3});
      expect(controller.undoCount, 1);
      expect(controller.isDirty, isTrue);
      expect(changes, 1);

      expect(controller.undo(), isTrue);
      expect(controller.toJson(), {'a': 1});
      expect(changes, 2);
    });

    test('commit without follow-up edits records the insert alone', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final root = controller.document.root!;
      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      final committed = controller.commitProvisionalInsert(const []);
      expect(committed.applied, isTrue);
      expect(committed.edit, isA<JsonInsertEdit>());
      expect(controller.undoCount, 1);

      expect(controller.undo(), isTrue);
      expect(controller.toJson(), {'a': 1});
    });

    test('a failed follow-up keeps the provisional row open', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      var changes = 0;
      controller.onChanged = (_) => changes++;
      final root = controller.document.root!;

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      final committed = controller.commitProvisionalInsert([
        JsonSetValueEdit(targetId: const JsonNodeId(9999), value: 3),
      ]);

      expect(committed.applied, isFalse);
      expect(committed.validation.code, JsonEditErrorCode.nodeNotFound);
      expect(controller.toJson(), {'a': 1, 'b': 2});
      expect(controller.canUndo, isFalse);
      expect(changes, 0);

      controller.discardProvisionalInsert();
      expect(controller.toJson(), {'a': 1});
      expect(changes, 0);
    });

    test('external operations discard the provisional row first', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final root = controller.document.root!;

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      controller.applyEdit(
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'a').id, value: 9),
      );
      expect(controller.toJson(), {'a': 9});

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'c', value: 3),
      );
      expect(controller.undo(), isTrue);
      expect(controller.toJson(), {'a': 1});

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'd', value: 4),
      );
      expect(controller.redo(), isTrue);
      expect(controller.toJson(), {'a': 9});

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'e', value: 5),
      );
      controller.setDocument(JsonDocument.parse({'x': 1}));
      expect(controller.toJson(), {'x': 1});
    });

    test('cancelEdit discards an active provisional insert', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      final root = controller.document.root!;
      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      controller.beginEdit(root.id);
      controller.cancelEdit();
      expect(controller.toJson(), {'a': 1});
      expect(controller.editingTarget, isNull);
      expect(controller.canUndo, isFalse);
    });

    test('committing without an active provisional insert throws', () {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      expect(
        () => controller.commitProvisionalInsert(const []),
        throwsStateError,
      );
    });
  });

  group('live widget integration', () {
    testWidgets('edits, undo, and redo rebuild a sticky scrolling tree', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = JsonTreeController()
        ..load({
          'users': [
            {'name': 'a', 'active': true},
            {'name': 'b', 'active': false},
          ],
          'meta': {'count': 2},
        });
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            controller: controller,
            showStickyParents: true,
            valueOverflow: JsonTreeValueOverflow.scroll,
            enableSelection: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.setValue(nodeWithKey(controller, 'count').id, 99);
      await tester.pumpAndSettle();
      expect(find.textContaining('99'), findsWidgets);

      controller.renameKey(nodeWithKey(controller, 'meta').id, 'summary');
      await tester.pumpAndSettle();
      expect(find.textContaining('summary'), findsWidgets);

      controller.insert(controller.document.root!.id, 'extra', key: 'extra');
      await tester.pumpAndSettle();

      controller.duplicate(
        nodeWithKey(controller, 'users').id,
        newKey: 'copied',
      );
      await tester.pumpAndSettle();

      controller.changeType(
        nodeWithKey(controller, 'extra').id,
        JsonNodeKind.object,
        initialValue: {'n': 1},
      );
      await tester.pumpAndSettle();

      controller.move(
        nodeWithKey(controller, 'copied').id,
        controller.document.root!.id,
        newKey: 'moved',
      );
      await tester.pumpAndSettle();

      controller.remove(nodeWithKey(controller, 'moved').id);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(controller.undo(), isTrue);
      await tester.pumpAndSettle();
      expect(find.textContaining('moved'), findsWidgets);
      expect(tester.takeException(), isNull);

      expect(controller.redo(), isTrue);
      await tester.pumpAndSettle();
      expect(find.textContaining('moved'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removing the focused node falls back cleanly', (tester) async {
      final controller = JsonTreeController()
        ..load({'first': 1, 'target': 2, 'last': 3});
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(controller: controller, showStickyParents: true),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('target :'));
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        contains('JsonTreeRow'),
      );

      controller.remove(nodeWithKey(controller, 'target').id);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('target :'), findsNothing);
      expect(find.textContaining('first :'), findsOneWidget);
      // Focus fell back to a surviving row instead of leaving the tree.
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        contains('JsonTreeRow'),
      );

      // The tree remains interactive after the focused row disappears.
      await tester.tap(find.textContaining('last :'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('in-place edits, undo, and redo keep keyboard focus', (
      tester,
    ) async {
      final controller = JsonTreeController()..load({'a': 1, 'b': 2});
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrap(JsonTree.controlled(controller: controller)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus;
      expect(focused?.debugLabel, contains('JsonTreeRow'));

      final a = nodeWithKey(controller, 'a');
      controller.setValue(a.id, 10);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));

      controller.renameKey(a.id, 'renamed');
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));

      controller.insert(controller.document.root!.id, 3, key: 'c');
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));

      controller.undo();
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));

      controller.redo();
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));
    });

    testWidgets('editing while search is active keeps the scroll offset', (
      tester,
    ) async {
      final controller = JsonTreeController()
        ..load({for (var i = 0; i < 100; i++) 'key$i': i, 'needle': 'found'});
      addTearDown(controller.dispose);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(controller: controller, scrollController: scroll),
        ),
      );
      await tester.pumpAndSettle();

      controller.search('needle');
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 1);
      expect(scroll.offset, greaterThan(0));

      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(scroll.offset, 0);

      controller.setValue(nodeWithKey(controller, 'key0').id, 999);
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 1);
      expect(scroll.offset, 0);
    });

    testWidgets('editing while a search is active keeps rows consistent', (
      tester,
    ) async {
      final controller = JsonTreeController()..load({'alpha': 1, 'beta': 2});
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrap(JsonTree.controlled(controller: controller)),
      );
      await tester.pumpAndSettle();

      controller.search('alpha');
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 1);

      controller.renameKey(nodeWithKey(controller, 'alpha').id, 'gamma');
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 0);
      expect(tester.takeException(), isNull);

      controller.undo();
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
