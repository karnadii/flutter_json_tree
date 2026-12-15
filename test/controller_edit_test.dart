// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

JsonNode nodeWithKey(JsonTreeSession controller, String key) =>
    controller.document.nodes.firstWhere((node) => node.key == key);

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('edit API', () {
    test('every convenience method funnels through applyEdit', () {
      final document = JsonDocumentController()
        ..loadValue({
          'group': {'x': 1},
          'b': 2,
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      final x = nodeWithKey(controller, 'x');
      final set = document.setValue(x.id, 10);
      expect(set.applied, isTrue);
      expect(set.affectedNodeId, x.id);
      expect(controller.document.nodeById(x.id)!.value, 10);
      expect(document.toJson(), {
        'group': {'x': 10},
        'b': 2,
      });
      expect(document.encode(), '{"group":{"x":10},"b":2}');
      expect(controller.allNodes, isNotEmpty);
      expect(controller.visibleNodes, isNotEmpty);

      final group = nodeWithKey(controller, 'group');
      expect(document.renameKey(group.id, 'renamed').applied, isTrue);
      expect(document.toJson(), {
        'renamed': {'x': 10},
        'b': 2,
      });

      final inserted = document.insert(
        controller.document.root!.id,
        3,
        key: 'c',
      );
      expect(inserted.applied, isTrue);
      expect(inserted.affectedNodeId, isNotNull);
      expect(controller.document.nodeById(inserted.affectedNodeId!)!.value, 3);
      expect(document.toJson(), {
        'renamed': {'x': 10},
        'b': 2,
        'c': 3,
      });

      final b = nodeWithKey(controller, 'b');
      final moved = document.move(
        b.id,
        nodeWithKey(controller, 'renamed').id,
        newKey: 'y',
      );
      expect(moved.applied, isTrue);
      expect(controller.document.nodeById(b.id), isNotNull);
      expect(document.toJson(), {
        'renamed': {'x': 10, 'y': 2},
        'c': 3,
      });

      final duplicated = document.duplicate(
        nodeWithKey(controller, 'c').id,
        newKey: 'd',
      );
      expect(duplicated.applied, isTrue);
      expect(document.toJson(), {
        'renamed': {'x': 10, 'y': 2},
        'c': 3,
        'd': 3,
      });

      final c = nodeWithKey(controller, 'c');
      final changed = document.changeType(
        c.id,
        JsonNodeKind.array,
        initialValue: [1, 2],
      );
      expect(changed.applied, isTrue);
      expect(controller.document.nodeById(c.id)!.isArray, isTrue);
      expect(document.toJson(), {
        'renamed': {'x': 10, 'y': 2},
        'c': [1, 2],
        'd': 3,
      });

      final d = nodeWithKey(controller, 'd');
      final removed = document.remove(d.id);
      expect(removed.applied, isTrue);
      expect(removed.affectedNodeId, d.id);
      expect(document.toJson(), {
        'renamed': {'x': 10, 'y': 2},
        'c': [1, 2],
      });

      final direct = document.applyEdit(
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'y').id, value: 7),
      );
      expect(direct.applied, isTrue);
      expect(document.toJson(), {
        'renamed': {'x': 10, 'y': 7},
        'c': [1, 2],
      });
      expect(document.undoCount, 8);
    });

    test('toJson and encode reflect the edited document', () {
      final document = JsonDocumentController()
        ..loadValue({
          'a': [1],
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      document.insert(nodeWithKey(controller, 'a').id, 2);
      expect(document.toJson(), {
        'a': [1, 2],
      });
      expect(document.encode(), '{"a":[1,2]}');
      expect(
        document.encode(indent: '  '),
        '{\n'
        '  "a": [\n'
        '    1,\n'
        '    2\n'
        '  ]\n'
        '}',
      );
    });

    test('rejected edits leave the controller untouched', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var documentNotifications = 0;
      var changes = 0;
      controller.documentListenable.addListener(() => documentNotifications++);
      document.onChanged = (_) => changes++;

      final before = controller.document;
      final rejected = document.setValue(const JsonNodeId(999), 1);

      expect(rejected.applied, isFalse);
      expect(rejected.validation.code, JsonEditErrorCode.nodeNotFound);
      expect(rejected.document, same(before));
      expect(controller.document, same(before));
      expect(document.canUndo, isFalse);
      expect(document.undoCount, 0);
      expect(documentNotifications, 0);
      expect(changes, 0);
    });

    test('load remembers parse limits as edit defaults', () {
      final depthBoundDocument = JsonDocumentController()
        ..loadValue(1, maxDepth: 0);
      final depthBound = JsonTreeSession(document: depthBoundDocument);
      addTearDown(() {
        depthBound.dispose();
        depthBoundDocument.dispose();
      });
      final depthRejected = depthBoundDocument.setValue(
        depthBound.document.root!.id,
        {'a': 1},
      );
      expect(depthRejected.applied, isFalse);
      expect(depthRejected.validation.code, JsonEditErrorCode.maxDepthExceeded);
      final depthOverride = depthBoundDocument.applyEdit(
        JsonSetValueEdit(
          targetId: depthBound.document.root!.id,
          value: {'a': 1},
        ),
        maxDepth: 10,
      );
      expect(depthOverride.applied, isTrue);

      final nodeBoundDocument = JsonDocumentController()
        ..loadValue({'a': 1}, maxNodes: 3);
      final nodeBound = JsonTreeSession(document: nodeBoundDocument);
      addTearDown(() {
        nodeBound.dispose();
        nodeBoundDocument.dispose();
      });
      final nodeRejected = nodeBoundDocument.insert(
        nodeBound.document.root!.id,
        [1, 2, 3],
        key: 'b',
      );
      expect(nodeRejected.applied, isFalse);
      expect(nodeRejected.validation.code, JsonEditErrorCode.maxNodesExceeded);
      final nodeOverride = nodeBoundDocument.applyEdit(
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
      final document = JsonDocumentController(maxHistoryEntries: 2)
        ..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      expect(document.canUndo, isFalse);
      expect(document.canRedo, isFalse);
      expect(document.isDirty, isFalse);

      for (final value in [2, 3, 4]) {
        document.setValue(nodeWithKey(controller, 'a').id, value);
      }
      expect(document.undoCount, 2);
      expect(document.canUndo, isTrue);
      expect(document.isDirty, isTrue);
      expect(document.toJson(), {'a': 4});

      expect(document.undo(), isTrue);
      expect(document.toJson(), {'a': 3});
      expect(document.redoCount, 1);
      expect(document.canRedo, isTrue);

      expect(document.redo(), isTrue);
      expect(document.toJson(), {'a': 4});
      expect(document.undo(), isTrue);

      // A new edit discards the redo branch.
      document.setValue(nodeWithKey(controller, 'a').id, 9);
      expect(document.redoCount, 0);
      expect(document.redo(), isFalse);

      document.markClean();
      expect(document.isDirty, isFalse);
      document.setValue(nodeWithKey(controller, 'a').id, 10);
      expect(document.isDirty, isTrue);

      document.clearHistory();
      expect(document.canUndo, isFalse);
      expect(document.canRedo, isFalse);
      expect(document.isDirty, isFalse);
      expect(document.undo(), isFalse);
      expect(document.redo(), isFalse);
    });

    test(
      'CORE-05 maxHistoryEntries zero keeps no undo steps but tracks dirtiness',
      () {
        final document = JsonDocumentController(maxHistoryEntries: 0)
          ..loadValue({'a': 1});
        final controller = JsonTreeSession(document: document);
        addTearDown(() {
          controller.dispose();
          document.dispose();
        });
        var changes = 0;
        var notifications = 0;
        document.onChanged = (_) => changes++;
        document.addListener(() => notifications++);
        document.setValue(nodeWithKey(controller, 'a').id, 2);
        expect(changes, 1);
        expect(notifications, 1);
        expect(document.canUndo, isFalse);
        expect(document.undoCount, 0);
        expect(document.isDirty, isTrue);
        expect(document.undo(), isFalse);
      },
    );

    test(
      'CORE-05 negative maxHistoryEntries is rejected in every build mode',
      () {
        expect(
          () => JsonDocumentController(maxHistoryEntries: -1),
          throwsRangeError,
        );
      },
    );

    test('setDocument and load reset history', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      document.setValue(nodeWithKey(controller, 'a').id, 2);
      expect(document.canUndo, isTrue);

      document.loadValue({'b': 2});
      expect(document.canUndo, isFalse);
      expect(document.canRedo, isFalse);
      expect(document.isDirty, isFalse);

      document.setValue(nodeWithKey(controller, 'b').id, 3);
      expect(document.canUndo, isTrue);
      document.setDocument(JsonDocument.fromValue({'c': 3}));
      expect(document.canUndo, isFalse);
      expect(document.isDirty, isFalse);
    });

    test('clearHistory is a no-op without history to discard', () {
      final document = JsonDocumentController();
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var notifications = 0;
      controller.documentListenable.addListener(() => notifications++);
      document.clearHistory();
      expect(notifications, 0);
    });
  });

  group('change notifications', () {
    test('onChanged reports edits, undo, and redo accurately', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final changes = <JsonDocumentChange>[];
      document.onChanged = changes.add;

      final before = controller.document;
      final edit = JsonSetValueEdit(
        targetId: nodeWithKey(controller, 'a').id,
        value: 2,
      );
      final result = document.applyEdit(edit);
      expect(changes, hasLength(1));
      var change = changes.single;
      expect(change.previousDocument, same(before));
      expect(change.document, same(result.document));
      expect(change.document, same(controller.document));
      expect(change.edit, edit);
      expect(change.source, JsonChangeSource.edit);
      expect(change.affectedNodeId, result.affectedNodeId);

      final edited = controller.document;
      expect(document.undo(), isTrue);
      expect(changes, hasLength(2));
      change = changes.last;
      expect(change.previousDocument, same(edited));
      expect(change.document, same(before));
      expect(change.edit, edit);
      expect(change.source, JsonChangeSource.undo);
      expect(change.affectedNodeId, edit.targetId);

      expect(document.redo(), isTrue);
      expect(changes, hasLength(3));
      expect(changes.last.previousDocument, same(before));
      expect(changes.last.document, same(edited));
      expect(changes.last.source, JsonChangeSource.redo);
      expect(changes.last.affectedNodeId, result.affectedNodeId);

      final rejected = document.setValue(const JsonNodeId(999), 1);
      expect(rejected.applied, isFalse);
      expect(changes, hasLength(3));
    });

    test('documentListenable fires for every document transition', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var notifications = 0;
      controller.documentListenable.addListener(() => notifications++);

      document.setValue(nodeWithKey(controller, 'a').id, 2);
      expect(notifications, 1);
      document.undo();
      expect(notifications, 2);
      document.redo();
      expect(notifications, 3);

      document.setDocument(JsonDocument.fromValue({'b': 2}));
      expect(notifications, 4);

      document.setValue(nodeWithKey(controller, 'b').id, 3);
      expect(notifications, 5);
      document.clearHistory();
      expect(notifications, 6);

      document.setValue(const JsonNodeId(999), 1);
      expect(notifications, 6);
    });

    test('undo and redo report meaningful affected node ids', () {
      final document = JsonDocumentController()
        ..loadValue({
          'obj': {'a': 1, 'b': 2},
          'list': [1, 2],
          'num': 3,
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final changes = <JsonDocumentChange>[];
      document.onChanged = changes.add;
      JsonDocumentChange last() => changes.last;

      final a = nodeWithKey(controller, 'a');
      document.setValue(a.id, 10);
      expect(last().affectedNodeId, a.id);
      document.undo();
      expect(last().affectedNodeId, a.id);
      document.redo();
      expect(last().affectedNodeId, a.id);

      final obj = nodeWithKey(controller, 'obj');
      document.renameKey(obj.id, 'renamed');
      expect(last().affectedNodeId, obj.id);
      document.undo();
      expect(last().affectedNodeId, obj.id);
      document.redo();
      expect(last().affectedNodeId, obj.id);

      final number = nodeWithKey(controller, 'num');
      document.changeType(number.id, JsonNodeKind.string);
      expect(last().affectedNodeId, number.id);
      document.undo();
      expect(last().affectedNodeId, number.id);
      document.redo();
      expect(last().affectedNodeId, number.id);

      final list = nodeWithKey(controller, 'list');
      final first = controller.document.childrenOf(list).first;
      document.move(
        first.id,
        nodeWithKey(controller, 'renamed').id,
        newKey: 'moved',
      );
      expect(last().affectedNodeId, first.id);
      document.undo();
      expect(last().affectedNodeId, first.id);
      document.redo();
      expect(last().affectedNodeId, first.id);

      final moved = nodeWithKey(controller, 'moved');
      document.remove(moved.id);
      expect(last().affectedNodeId, moved.id);
      document.undo();
      expect(last().affectedNodeId, moved.id);
      document.redo();
      expect(last().affectedNodeId, moved.id);

      // Inserts disappear on undo, so the parent is the restored target.
      final root = controller.document.root!;
      final inserted = document.insert(root.id, 5, key: 'five');
      final insertedId = inserted.affectedNodeId!;
      expect(last().affectedNodeId, insertedId);
      document.undo();
      expect(last().affectedNodeId, root.id);
      document.redo();
      expect(last().affectedNodeId, insertedId);

      // Duplicates restore the original on undo, the clone on redo.
      final five = nodeWithKey(controller, 'five');
      final duplicated = document.duplicate(five.id, newKey: 'six');
      final cloneId = duplicated.affectedNodeId!;
      expect(last().affectedNodeId, cloneId);
      document.undo();
      expect(last().affectedNodeId, five.id);
      document.redo();
      expect(last().affectedNodeId, cloneId);
    });

    test('node ids stay monotonic across undo and redo', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final root = controller.document.root!;

      final first = document.insert(root.id, 2, key: 'b');
      final firstId = first.affectedNodeId!;

      expect(document.undo(), isTrue);
      final second = document.insert(root.id, 3, key: 'c');
      final secondId = second.affectedNodeId!;
      expect(secondId.index, greaterThan(firstId.index));

      expect(document.undo(), isTrue);
      expect(document.redo(), isTrue);
      final third = document.insert(root.id, 4, key: 'd');
      expect(third.affectedNodeId!.index, greaterThan(secondId.index));
    });
  });

  group('validators', () {
    test('controller and per-call validators both gate edits in order', () {
      final calls = <String>[];
      final document = JsonDocumentController(
        validator: (document, edit) {
          calls.add('controller');
          return JsonEditValidationResult.valid();
        },
      )..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      final rejected = document.setValue(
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
      expect(document.toJson(), {'a': 1});
      expect(document.canUndo, isFalse);

      calls.clear();
      document.validator = (document, edit) {
        calls.add('second');
        return const JsonEditValidationResult.invalid('blocked');
      };
      final blocked = document.setValue(
        nodeWithKey(controller, 'a').id,
        3,
        validator: (document, edit) {
          calls.add('never');
          return JsonEditValidationResult.valid();
        },
      );
      expect(blocked.applied, isFalse);
      expect(calls, ['second']);

      document.validator = null;
      final applied = document.setValue(nodeWithKey(controller, 'a').id, 4);
      expect(applied.applied, isTrue);
      expect(document.toJson(), {'a': 4});
    });

    test('validators inspect the pre-edit document', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final current = controller.document;
      JsonDocument? seen;
      final result = document.setValue(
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
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'b': 1},
          'c': {'d': 2},
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      controller.setExpanded(nodeWithKey(controller, 'a'), false);
      expect(controller.isExpanded(nodeWithKey(controller, 'a')), isFalse);

      document.setValue(nodeWithKey(controller, 'd').id, 5);
      expect(controller.isExpanded(nodeWithKey(controller, 'a')), isFalse);

      document.insert(controller.document.root!.id, 3, key: 'e');
      expect(controller.isExpanded(nodeWithKey(controller, 'a')), isFalse);

      document.renameKey(nodeWithKey(controller, 'c').id, 'renamed');
      expect(controller.isExpanded(nodeWithKey(controller, 'a')), isFalse);

      document.changeType(nodeWithKey(controller, 'a').id, JsonNodeKind.string);
      // The collapsed id now points at a primitive, so it was pruned.
      expect(controller.areAllExpanded, isTrue);
    });

    test('removing a collapsed collection prunes it from expansion state', () {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'b': 1},
          'c': {'d': 2},
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      final c = nodeWithKey(controller, 'c');
      controller.setExpanded(c, false);
      expect(controller.areAllExpanded, isFalse);

      document.remove(c.id);
      expect(controller.areAllExpanded, isTrue);
    });

    test('selection survives edits and re-canonicalizes after moves', () {
      final document = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1},
          'b': {'y': 2},
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      controller.setSelected(nodeWithKey(controller, 'a'), true);
      controller.setSelected(nodeWithKey(controller, 'b'), true);
      expect(controller.selectionCount, 2);

      document.setValue(nodeWithKey(controller, 'x').id, 10);
      expect(controller.selectionCount, 2);
      expect(controller.isSelected(nodeWithKey(controller, 'a')), isTrue);
      expect(controller.isSelected(nodeWithKey(controller, 'b')), isTrue);

      final moved = document.move(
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
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      final b = nodeWithKey(controller, 'b');
      controller.setSelected(b, true);
      controller.setSelectionAnchor(b);
      expect(controller.selectionCount, 1);
      expect(controller.selectionAnchor, b.id);

      document.remove(b.id);
      expect(controller.hasSelection, isFalse);
      expect(controller.selectionCount, 0);
      expect(controller.selectionAnchor, isNull);
    });

    test('selectionListenable fires when a selected node is edited', () {
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final a = nodeWithKey(controller, 'a');
      controller.setSelected(a, true);
      var notifications = 0;
      controller.selectionListenable.addListener(() => notifications++);

      document.setValue(a.id, 3);
      expect(notifications, 1);
      expect(controller.selectionCount, 1);
      expect(controller.selectedNodes.single.value, 3);

      document.renameKey(a.id, 'renamed');
      expect(notifications, 2);
      expect(controller.selectedNodes.single.key, 'renamed');

      controller.clearSelection();
      expect(notifications, 3);
    });

    test('active search re-evaluates matches after edit, undo, and redo', () {
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      controller.search('1');
      expect(controller.hasSearchQuery, isTrue);
      final matchesBefore = controller.visibleMatchCount;
      expect(matchesBefore, greaterThan(0));

      document.setValue(nodeWithKey(controller, 'a').id, 3);
      expect(controller.searchQuery, '1');
      expect(controller.visibleMatchCount, 0);

      document.undo();
      expect(controller.visibleMatchCount, matchesBefore);

      document.redo();
      expect(controller.visibleMatchCount, 0);
    });

    test('filter-to-matches search keeps working across edits', () {
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      controller.filterToMatches = true;
      controller.search('2');
      expect(controller.visibleMatchCount, 1);

      document.setValue(nodeWithKey(controller, 'b').id, 5);
      expect(controller.visibleMatchCount, 0);

      document.undo();
      expect(controller.visibleMatchCount, 1);
    });
  });

  group('batch edits', () {
    test('applyEdits records one undo step and one change notification', () {
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final changes = <JsonDocumentChange>[];
      document.onChanged = changes.add;
      final before = controller.document;

      final result = document.applyEdits([
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'a').id, value: 10),
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'b').id, value: 20),
      ]);

      expect(result.applied, isTrue);
      expect(document.toJson(), {'a': 10, 'b': 20});
      expect(document.undoCount, 1);
      expect(document.isDirty, isTrue);
      expect(changes, hasLength(1));
      expect(changes.single.edit, isA<JsonBatchEdit>());
      expect(changes.single.previousDocument, same(before));

      expect(document.undo(), isTrue);
      expect(document.toJson(), {'a': 1, 'b': 2});
      expect(document.redo(), isTrue);
      expect(document.toJson(), {'a': 10, 'b': 20});
      expect(changes, hasLength(3));
    });

    test('a rejected batch leaves history and listeners untouched', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var changes = 0;
      var documentNotifications = 0;
      document.onChanged = (_) => changes++;
      controller.documentListenable.addListener(() => documentNotifications++);
      final before = controller.document;

      final result = document.applyEdits([
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'a').id, value: 2),
        JsonRemoveEdit(targetId: const JsonNodeId(9999)),
      ]);

      expect(result.applied, isFalse);
      expect(result.validation.code, JsonEditErrorCode.nodeNotFound);
      expect(controller.document, same(before));
      expect(document.toJson(), {'a': 1});
      expect(document.canUndo, isFalse);
      expect(changes, 0);
      expect(documentNotifications, 0);
    });

    test('undo of a batch reports a restored sub-edit target', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final changes = <JsonDocumentChange>[];
      document.onChanged = changes.add;
      final root = controller.document.root!;
      final insertedId = JsonNodeId(controller.document.length);

      final result = document.applyEdits([
        JsonInsertEdit(parentId: root.id, key: 'b', value: 1),
        JsonSetValueEdit(targetId: insertedId, value: 5),
      ]);
      expect(result.applied, isTrue);
      expect(controller.document.nodeById(insertedId)!.value, 5);

      expect(document.undo(), isTrue);
      expect(controller.document.nodeById(insertedId), isNull);
      expect(changes.last.affectedNodeId, root.id);
      expect(changes.last.edit, isA<JsonBatchEdit>());
    });
  });

  group('validateEdit', () {
    test('is a dry run using controller limits and validators', () {
      final calls = <String>[];
      final document = JsonDocumentController(
        validator: (document, edit) {
          calls.add('controller');
          return const JsonEditValidationResult.valid();
        },
      )..loadValue({'a': 1}, maxDepth: 3);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var changes = 0;
      var documentNotifications = 0;
      document.onChanged = (_) => changes++;
      controller.documentListenable.addListener(() => documentNotifications++);
      final before = controller.document;
      final a = nodeWithKey(controller, 'a');

      final valid = document.validateEdit(
        JsonSetValueEdit(targetId: a.id, value: 2),
      );
      expect(valid.isValid, isTrue);
      expect(calls, ['controller']);
      expect(controller.document, same(before));
      expect(document.canUndo, isFalse);
      expect(document.undoCount, 0);
      expect(documentNotifications, 0);
      expect(changes, 0);
      expect(document.toJson(), {'a': 1});

      calls.clear();
      final tooDeep = document.validateEdit(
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

      final perCall = document.validateEdit(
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
      final document = JsonDocumentController()
        ..loadValue({
          'a': 1,
          'b': {'c': 2},
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var notifications = 0;
      controller.editingListenable.addListener(() => notifications++);
      expect(controller.isEditing, isFalse);
      expect(controller.editingTarget, isNull);

      final a = nodeWithKey(controller, 'a');
      controller.engine.beginEdit(a.id);
      expect(controller.isEditing, isTrue);
      expect(
        controller.editingTarget,
        JsonTreeEditingTarget(nodeId: a.id, field: JsonTreeEditField.value),
      );
      expect(notifications, 1);

      controller.engine.beginEdit(a.id, field: JsonTreeEditField.key);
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
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      controller.engine.beginEdit(const JsonNodeId(9999));
      expect(controller.editingTarget, isNull);
      controller.engine.beginEdit(controller.document.nodes.last.id);
      expect(controller.editingTarget, isNull);
    });

    test('clears when the target is removed or the document is replaced', () {
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      final b = nodeWithKey(controller, 'b');
      controller.engine.beginEdit(b.id);
      document.remove(b.id);
      expect(controller.editingTarget, isNull);

      final a = nodeWithKey(controller, 'a');
      controller.engine.beginEdit(a.id);
      document.setValue(a.id, 10);
      expect(controller.editingTarget, isNotNull);

      document.setDocument(JsonDocument.fromValue({'x': 1}));
      expect(controller.editingTarget, isNull);
    });

    test('undo that removes the target clears the editing target', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final root = controller.document.root!;
      final inserted = document.insert(root.id, 2, key: 'b');
      final id = inserted.affectedNodeId!;
      controller.engine.beginEdit(id);
      expect(controller.editingTarget, isNotNull);

      expect(document.undo(), isTrue);
      expect(controller.editingTarget, isNull);
    });
  });

  group('provisional inserts', () {
    test(
      'begin and discard leave history, dirty state, and onChanged clean',
      () {
        final document = JsonDocumentController()..loadValue({'a': 1});
        final controller = JsonTreeSession(document: document);
        addTearDown(() {
          controller.dispose();
          document.dispose();
        });
        var changes = 0;
        document.onChanged = (_) => changes++;
        final root = controller.document.root!;

        final result = controller.beginProvisionalInsert(
          JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
        );
        expect(result.applied, isTrue);
        expect(controller.document.toJson(), {'a': 1, 'b': 2});
        expect(document.canUndo, isFalse);
        expect(document.isDirty, isFalse);
        expect(changes, 0);
        expect(controller.visibleNodes.any((node) => node.key == 'b'), isTrue);

        controller.discardProvisionalInsert();
        expect(document.toJson(), {'a': 1});
        expect(document.canUndo, isFalse);
        expect(document.isDirty, isFalse);
        expect(changes, 0);

        // Discarding again is a no-op.
        controller.discardProvisionalInsert();
        expect(document.toJson(), {'a': 1});
      },
    );

    test('commit records one undo step and one change notification', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var changes = 0;
      document.onChanged = (_) => changes++;
      final root = controller.document.root!;

      final inserted = controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      final id = inserted.affectedNodeId!;
      final committed = controller.commitProvisionalInsert([
        JsonSetValueEdit(targetId: id, value: 3),
      ]);

      expect(committed.applied, isTrue);
      expect(document.toJson(), {'a': 1, 'b': 3});
      expect(document.undoCount, 1);
      expect(document.isDirty, isTrue);
      expect(changes, 1);

      expect(document.undo(), isTrue);
      expect(document.toJson(), {'a': 1});
      expect(changes, 2);
    });

    test('commit without follow-up edits records the insert alone', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final root = controller.document.root!;
      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      final committed = controller.commitProvisionalInsert(const []);
      expect(committed.applied, isTrue);
      expect(committed.edit, isA<JsonInsertEdit>());
      expect(document.undoCount, 1);

      expect(document.undo(), isTrue);
      expect(document.toJson(), {'a': 1});
    });

    test('a failed follow-up keeps the provisional row open', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      var changes = 0;
      document.onChanged = (_) => changes++;
      final root = controller.document.root!;

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      final committed = controller.commitProvisionalInsert([
        JsonSetValueEdit(targetId: const JsonNodeId(9999), value: 3),
      ]);

      expect(committed.applied, isFalse);
      expect(committed.validation.code, JsonEditErrorCode.nodeNotFound);
      expect(controller.document.toJson(), {'a': 1, 'b': 2});
      expect(document.canUndo, isFalse);
      expect(changes, 0);

      controller.discardProvisionalInsert();
      expect(document.toJson(), {'a': 1});
      expect(changes, 0);
    });

    test('external operations discard the provisional row first', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final root = controller.document.root!;

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      document.applyEdit(
        JsonSetValueEdit(targetId: nodeWithKey(controller, 'a').id, value: 9),
      );
      expect(document.toJson(), {'a': 9});

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'c', value: 3),
      );
      expect(document.undo(), isTrue);
      expect(document.toJson(), {'a': 1});

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'd', value: 4),
      );
      expect(document.redo(), isTrue);
      expect(document.toJson(), {'a': 9});

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'e', value: 5),
      );
      document.setDocument(JsonDocument.fromValue({'x': 1}));
      expect(document.toJson(), {'x': 1});
    });

    test('cancelEdit discards an active provisional insert', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final root = controller.document.root!;
      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: root.id, key: 'b', value: 2),
      );
      controller.engine.beginEdit(root.id);
      controller.cancelEdit();
      expect(document.toJson(), {'a': 1});
      expect(controller.editingTarget, isNull);
      expect(document.canUndo, isFalse);
    });

    test('repro A: setValue during a pending insert survives cancelEdit', () {
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'list': <Object?>[]});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final aId = nodeWithKey(controller, 'a').id;
      final listId = nodeWithKey(controller, 'list').id;

      controller.beginProvisionalInsert(
        JsonInsertEdit(parentId: listId, value: 0, index: 0),
      );
      expect(document.setValue(aId, 2).applied, isTrue);
      controller.cancelEdit();

      expect(document.toJson(), {'a': 2, 'list': <Object?>[]});
      expect(controller.document.toJson(), document.toJson());
      expect(document.undoCount, 1);
    });

    test(
      'repro B: committing a pending insert after another edit is rejected',
      () {
        final document = JsonDocumentController()
          ..loadValue({'a': 1, 'list': <Object?>[]});
        final first = JsonTreeSession(document: document);
        final second = JsonTreeSession(document: document);
        addTearDown(() {
          first.dispose();
          second.dispose();
          document.dispose();
        });
        final aId = nodeWithKey(first, 'a').id;
        final listId = nodeWithKey(first, 'list').id;

        first.beginProvisionalInsert(
          JsonInsertEdit(parentId: listId, value: 0, index: 0),
        );
        expect(document.setValue(aId, 5).applied, isTrue);

        expect(() => first.commitProvisionalInsert(const []), throwsStateError);
        expect(document.toJson(), {'a': 5, 'list': <Object?>[]});
        expect(first.document.toJson(), document.toJson());
        expect(document.undoCount, 1);
      },
    );

    test('a session-originated engine edit discards other provisionals', () {
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'list': <Object?>[]});
      final first = JsonTreeSession(document: document);
      final second = JsonTreeSession(document: document);
      addTearDown(() {
        first.dispose();
        second.dispose();
        document.dispose();
      });
      final aId = nodeWithKey(first, 'a').id;
      final listId = nodeWithKey(first, 'list').id;

      first.beginProvisionalInsert(
        JsonInsertEdit(parentId: listId, value: 0, index: 0),
      );
      final result = second.engine.applyEdit(
        JsonSetValueEdit(targetId: aId, value: 5),
      );
      expect(result.applied, isTrue);
      expect(() => first.commitProvisionalInsert(const []), throwsStateError);

      expect(document.toJson(), {'a': 5, 'list': <Object?>[]});
      expect(first.document.toJson(), document.toJson());
    });

    testWidgets('a session replace discards other sessions pending inserts', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({'a': 1, 'list': <Object?>[]});
      final first = JsonTreeSession(document: document);
      final second = JsonTreeSession(document: document);
      addTearDown(() {
        first.dispose();
        second.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: document,
            session: second,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      final listId = nodeWithKey(first, 'list').id;

      first.beginProvisionalInsert(
        JsonInsertEdit(parentId: listId, value: 0, index: 0),
      );
      second.search('1');
      final replaced = second.replaceAll('5');
      expect(replaced.succeeded, isTrue);
      expect(replaced.count, greaterThanOrEqualTo(1));
      first.cancelEdit();

      expect(document.toJson(), {'a': 5, 'list': <Object?>[]});
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test(
      'every document convenience method discards pending inserts first',
      () {
        final cases =
            <
              ({
                String name,
                Object? Function(
                  JsonDocumentController document,
                  JsonTreeSession session,
                )
                run,
                Object? expected,
              })
            >[
              (
                name: 'setValue',
                run: (doc, session) =>
                    doc.setValue(nodeWithKey(session, 'a').id, 2),
                expected: {
                  'a': 2,
                  'list': <Object?>[],
                  'obj': {'y': 2, 'x': 1},
                },
              ),
              (
                name: 'renameKey',
                run: (doc, session) =>
                    doc.renameKey(nodeWithKey(session, 'obj').id, 'renamed'),
                expected: {
                  'a': 1,
                  'list': <Object?>[],
                  'renamed': {'y': 2, 'x': 1},
                },
              ),
              (
                name: 'insert',
                run: (doc, session) =>
                    doc.insert(session.document.root!.id, 9, key: 'z'),
                expected: {
                  'a': 1,
                  'list': <Object?>[],
                  'obj': {'y': 2, 'x': 1},
                  'z': 9,
                },
              ),
              (
                name: 'remove',
                run: (doc, session) => doc.remove(nodeWithKey(session, 'a').id),
                expected: {
                  'list': <Object?>[],
                  'obj': {'y': 2, 'x': 1},
                },
              ),
              (
                name: 'move',
                run: (doc, session) => doc.move(
                  nodeWithKey(session, 'a').id,
                  nodeWithKey(session, 'obj').id,
                  newKey: 'a2',
                ),
                expected: {
                  'list': <Object?>[],
                  'obj': {'y': 2, 'x': 1, 'a2': 1},
                },
              ),
              (
                name: 'duplicate',
                run: (doc, session) =>
                    doc.duplicate(nodeWithKey(session, 'x').id, newKey: 'x2'),
                expected: {
                  'a': 1,
                  'list': <Object?>[],
                  'obj': {'y': 2, 'x': 1, 'x2': 1},
                },
              ),
              (
                name: 'changeType',
                run: (doc, session) => doc.changeType(
                  nodeWithKey(session, 'a').id,
                  JsonNodeKind.string,
                  initialValue: 's',
                ),
                expected: {
                  'a': 's',
                  'list': <Object?>[],
                  'obj': {'y': 2, 'x': 1},
                },
              ),
              (
                name: 'sortChildren',
                run: (doc, session) =>
                    doc.sortChildren(nodeWithKey(session, 'obj').id),
                expected: {
                  'a': 1,
                  'list': <Object?>[],
                  'obj': {'x': 1, 'y': 2},
                },
              ),
              (
                name: 'extractSubtree',
                run: (doc, session) =>
                    doc.extractSubtree(nodeWithKey(session, 'obj').id),
                expected: {'y': 2, 'x': 1},
              ),
              (
                name: 'transformJsonPath',
                run: (doc, session) => doc.transformJsonPath(
                  r'$.a',
                  (value) => (value as int) + 10,
                ),
                expected: {
                  'a': 11,
                  'list': <Object?>[],
                  'obj': {'y': 2, 'x': 1},
                },
              ),
              (
                name: 'filterJsonPath',
                run: (doc, session) => doc.filterJsonPath(r'$.a'),
                expected: {'a': 1},
              ),
            ];

        for (final c in cases) {
          final document = JsonDocumentController()
            ..loadValue({
              'a': 1,
              'list': <Object?>[],
              'obj': {'y': 2, 'x': 1},
            });
          final session = JsonTreeSession(document: document);
          final listId = nodeWithKey(session, 'list').id;
          session.beginProvisionalInsert(
            JsonInsertEdit(parentId: listId, value: 0, index: 0),
          );

          final result = c.run(document, session) as JsonEditResult;
          expect(result.applied, isTrue, reason: c.name);
          session.cancelEdit();
          expect(document.toJson(), c.expected, reason: c.name);
          expect(session.document.toJson(), document.toJson(), reason: c.name);
          session.dispose();
          document.dispose();
        }
      },
    );

    test('committing without an active provisional insert throws', () {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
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

      final document = JsonDocumentController()
        ..loadValue({
          'users': [
            {'name': 'a', 'active': true},
            {'name': 'b', 'active': false},
          ],
          'meta': {'count': 2},
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: JsonTreeOptions(
              showStickyParents: true,
              valueOverflow: JsonTreeValueOverflow.scroll,
              enableSelection: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      document.setValue(nodeWithKey(controller, 'count').id, 99);
      await tester.pumpAndSettle();
      expect(find.textContaining('99'), findsWidgets);

      document.renameKey(nodeWithKey(controller, 'meta').id, 'summary');
      await tester.pumpAndSettle();
      expect(find.textContaining('summary'), findsWidgets);

      document.insert(controller.document.root!.id, 'extra', key: 'extra');
      await tester.pumpAndSettle();

      document.duplicate(nodeWithKey(controller, 'users').id, newKey: 'copied');
      await tester.pumpAndSettle();

      document.changeType(
        nodeWithKey(controller, 'extra').id,
        JsonNodeKind.object,
        initialValue: {'n': 1},
      );
      await tester.pumpAndSettle();

      document.move(
        nodeWithKey(controller, 'copied').id,
        controller.document.root!.id,
        newKey: 'moved',
      );
      await tester.pumpAndSettle();

      document.remove(nodeWithKey(controller, 'moved').id);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(document.undo(), isTrue);
      await tester.pumpAndSettle();
      expect(find.textContaining('moved'), findsWidgets);
      expect(tester.takeException(), isNull);

      expect(document.redo(), isTrue);
      await tester.pumpAndSettle();
      expect(find.textContaining('moved'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removing the focused node falls back cleanly', (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'first': 1, 'target': 2, 'last': 3});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: JsonTreeOptions(showStickyParents: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('target :'));
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        contains('JsonTreeRow'),
      );

      document.remove(nodeWithKey(controller, 'target').id);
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
      final document = JsonDocumentController()..loadValue({'a': 1, 'b': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus;
      expect(focused?.debugLabel, contains('JsonTreeRow'));

      final a = nodeWithKey(controller, 'a');
      document.setValue(a.id, 10);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));

      document.renameKey(a.id, 'renamed');
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));

      document.insert(controller.document.root!.id, 3, key: 'c');
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));

      document.undo();
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));

      document.redo();
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));
    });

    testWidgets('editing while search is active keeps the scroll offset', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          for (var i = 0; i < 100; i++) 'key$i': i,
          'needle': 'found',
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final scroll = ScrollController();
      addTearDown(scroll.dispose);

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            options: JsonTreeOptions(scrollController: scroll),
          ),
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

      document.setValue(nodeWithKey(controller, 'key0').id, 999);
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 1);
      expect(scroll.offset, 0);
    });

    testWidgets('editing while a search is active keeps rows consistent', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({'alpha': 1, 'beta': 2});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.search('alpha');
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 1);

      document.renameKey(nodeWithKey(controller, 'alpha').id, 'gamma');
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 0);
      expect(tester.takeException(), isNull);

      document.undo();
      await tester.pumpAndSettle();
      expect(controller.visibleMatchCount, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
