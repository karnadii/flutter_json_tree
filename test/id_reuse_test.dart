import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

JsonDocumentController _controller(String source, {bool nested = false}) {
  final controller = JsonDocumentController()
    ..load(source, parseNestedJsonStrings: nested);
  addTearDown(controller.dispose);
  return controller;
}

/// Looks up ids by path, after checking that every id is unique and resolves.
JsonNodeId Function(List<Object> path) _ids(JsonDocumentController controller) {
  final document = controller.document;
  expect(
    document.nodes.map((node) => node.id).toSet(),
    hasLength(document.length),
  );
  for (final node in document.nodes) {
    expect(identical(document.nodeById(node.id), node), isTrue);
  }
  return (path) => document.nodeAtPath(path)!.id;
}

void main() {
  group('replacing a collection keeps the ids of its entries', () {
    void replaceRoot(JsonDocumentController controller, String source) {
      final result = controller.setValue(
        controller.document.root!.id,
        JsonDocument.parse(source).toJson(exactNumbers: true),
      );
      expect(result.applied, isTrue);
      expect(controller.document.encode(), JsonDocument.parse(source).encode());
    }

    test('by key in objects', () {
      final controller = _controller('{"a":{"x":1,"y":2},"b":[1],"c":3}');
      final before = _ids(controller);
      final old = controller.document.nodes.map((node) => node.id).toSet();
      replaceRoot(controller, '{"c":4,"a":{"y":2,"z":0},"d":{},"b":"text"}');
      final after = _ids(controller);
      // The value or its type may change; the entry is still the same one.
      for (final path in <List<Object>>[
        [],
        ['a'],
        ['a', 'y'],
        ['b'],
        ['c'],
      ]) {
        expect(after(path), before(path), reason: '$path');
      }
      expect(old, isNot(contains(after(['d']))));
      expect(old, isNot(contains(after(['a', 'z']))));
    });

    test('by position in arrays, from both ends', () {
      final controller = _controller('[{"id":1},{"id":2},{"id":3},{"id":4}]');
      final before = _ids(controller);
      replaceRoot(controller, '[{"id":1},{"id":9},{"id":2},{"id":3},{"id":4}]');
      final inserted = _ids(controller);
      expect(inserted([0]), before([0]));
      for (final (now, then) in [(2, 1), (3, 2), (4, 3)]) {
        expect(inserted([now, 'id']), before([then, 'id']));
      }
      replaceRoot(controller, '[{"id":1},{"id":2},{"id":3},{"id":4}]');
      expect(_ids(controller)([3]), before([3]));
      replaceRoot(controller, '[{"id":1},{"id":2,"n":0},{"id":3},{"id":4}]');
      expect(_ids(controller)([1, 'id']), before([1, 'id']));
    });

    test('inside expanded JSON strings', () {
      final controller = _controller(
        r'{"s":"{\"a\":[1,2],\"b\":3}","t":1}',
        nested: true,
      );
      final before = _ids(controller);
      replaceRoot(controller, r'{"s":"{\"a\":[1,5],\"b\":3}","t":2}');
      final after = _ids(controller);
      expect(after(['s', 'a', 1]), before(['s', 'a', 1]));
      expect(after(['s', 'b']), before(['s', 'b']));
    });

    test('when a subtree becomes the document', () {
      final controller = _controller('{"a":{"x":{"y":1}},"b":2}');
      final before = _ids(controller);
      controller.extractSubtree(before(['a']));
      final after = _ids(controller);
      expect(after([]), before([]));
      expect(after(['x']), before(['a', 'x']));
      expect(after(['x', 'y']), before(['a', 'x', 'y']));
    });
  });

  testWidgets('applying Code keeps the Tree expansion and selection', (
    tester,
  ) async {
    final document = _controller('{"a":{"x":1,"y":[1,2]},"b":{"z":1}}');
    final controller = JsonEditorController(document: document);
    addTearDown(controller.dispose);
    final tree = controller.treeSession;
    JsonNode at(List<Object> path) => document.document.nodeAtPath(path)!;
    tree
      ..setExpanded(at(['a']), false)
      ..setSelected(at(['b', 'z']), true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonEditor.controlled(controller: controller, readOnly: false),
        ),
      ),
    );
    controller.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('jsonCodeField')),
      '{"a":{"x":5,"y":[1,2]},"new":0,"b":{"z":1}}',
    );
    expect(controller.codeSession.apply().succeeded, isTrue);
    controller.requestMode(JsonEditorMode.tree);
    await tester.pumpAndSettle();
    expect(tree.isExpanded(at(['a'])), isFalse);
    expect(tree.isExpanded(at(['b'])), isTrue);
    expect(tree.selectedNodes.single, at(['b', 'z']));
  });
}
