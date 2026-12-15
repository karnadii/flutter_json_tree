// ignore_for_file: prefer_const_constructors
import 'dart:convert';

import 'package:flutter_json_tree/flutter_json_tree_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Returns the node at [path] in [document].
JsonNode nodeAt(JsonDocument document, String path) =>
    document.nodes.firstWhere((node) => node.path == path);

JsonNodeId idAt(JsonDocument document, String path) =>
    nodeAt(document, path).id;

/// Asserts that [edited] is indistinguishable from a fresh parse of its JSON.
void expectStructurallyEquivalent(JsonDocument edited) {
  final json = edited.toJson();
  if (edited.isEmpty) {
    expect(json, isNull);
    expect(edited.encode(), '');
    return;
  }
  final parsed = JsonDocument.fromValue(json);

  expect(edited.length, parsed.length, reason: 'node count');
  expect(edited.depth, parsed.depth, reason: 'depth');
  expect(edited.encode(), parsed.encode(), reason: 'encoded JSON');
  expect(edited.encode(), jsonEncode(json), reason: 'encode matches toJson');

  for (var i = 0; i < edited.length; i++) {
    final actual = edited.nodes[i];
    final expected = parsed.nodes[i];
    final reason = 'node $i (${actual.path})';
    expect(actual.flatIndex, i, reason: '$reason flatIndex');
    expect(actual.kind, expected.kind, reason: '$reason kind');
    expect(actual.key, expected.key, reason: '$reason key');
    expect(actual.arrayIndex, expected.arrayIndex, reason: '$reason index');
    expect(actual.depth, expected.depth, reason: '$reason depth');
    expect(actual.path, expected.path, reason: '$reason path');
    expect(actual.childCount, expected.childCount, reason: '$reason children');
    expect(
      actual.subtreeEndIndex,
      expected.subtreeEndIndex,
      reason: '$reason subtree end',
    );
    expect(
      actual.hasNextSibling,
      expected.hasNextSibling,
      reason: '$reason next sibling',
    );
    expect(
      actual.ancestorGuideMask,
      expected.ancestorGuideMask,
      reason: '$reason guide mask',
    );
    expect(actual.closesObject, expected.closesObject, reason: '$reason close');

    expect(edited.nodeById(actual.id), same(actual), reason: '$reason lookup');
    expect(
      edited.formatPath(actual),
      parsed.formatPath(expected),
      reason: '$reason formatted path',
    );
    expect(
      edited.parentOf(actual)?.path,
      parsed.parentOf(expected)?.path,
      reason: '$reason parent',
    );
    expect(
      edited.childrenOf(actual).map((node) => node.path),
      parsed.childrenOf(expected).map((node) => node.path),
      reason: '$reason childrenOf',
    );
    expect(
      edited.subtreeOf(actual).map((node) => node.path),
      parsed.subtreeOf(expected).map((node) => node.path),
      reason: '$reason subtreeOf',
    );
    expect(
      edited.isWithinSubtree(actual, edited.root!),
      true,
      reason: '$reason within root',
    );
  }

  // Every data node's formatted path must select it again.
  for (final node in edited.nodes) {
    if (node.isClosingBracket) continue;
    final matches = edited.queryJsonPath(edited.formatPath(node));
    expect(
      matches.map((match) => match.path),
      contains(node.path),
      reason: 'JSONPath round-trip for ${node.path}',
    );
  }

  // Recursive descent must agree with the fresh parse too.
  for (final expression in [r'$..*', r'$..[0]']) {
    expect(
      edited.queryJsonPath(expression).map((node) => node.path),
      parsed.queryJsonPath(expression).map((node) => node.path),
      reason: 'JSONPath $expression',
    );
  }
}

JsonDocument sample() => JsonDocument.fromValue({
  'user': {
    'name': 'Ada',
    'tags': ['math', 'code'],
    'active': true,
  },
  'count': 2,
  'nothing': null,
});

void main() {
  group('setValue', () {
    test('primitive to primitive keeps every metadata field', () {
      final document = sample();
      final target = nodeAt(document, r"$['user']['name']");
      final result = document.setValue(target.id, 'Grace');

      expect(result.applied, isTrue);
      expect(result.affectedNodeId, target.id);
      final edited = result.document;
      final replacement = edited.nodeById(target.id)!;
      expect(replacement.kind, JsonNodeKind.string);
      expect(replacement.value, 'Grace');
      expect(replacement.flatIndex, target.flatIndex);
      expect(replacement.path, target.path);
      expect(replacement.parentId, target.parentId);
      expect(replacement.arrayIndex, target.arrayIndex);
      expect(replacement.depth, target.depth);
      // A same-size swap on an unedited document needs no id map.
      expect(edited.idToIndex, isNull);
      expectStructurallyEquivalent(edited);
    });

    test('primitive to collection', () {
      final document = sample();
      final target = nodeAt(document, r"$['count']");
      final result = document.setValue(target.id, {
        'a': [1, 2],
      });
      expect(result.applied, isTrue);
      expect(result.document.nodeById(target.id)!.isObject, isTrue);
      expectStructurallyEquivalent(result.document);
    });

    test('collection to primitive removes its subtree', () {
      final document = sample();
      final target = nodeAt(document, r"$['user']['tags']");
      final subtreeIds = document
          .subtreeOf(target)
          .map((node) => node.id)
          .toList();
      final result = document.setValue(target.id, 5);
      expect(result.applied, isTrue);
      final edited = result.document;
      expect(edited.nodeById(target.id)!.kind, JsonNodeKind.number);
      expect(edited.nodeById(target.id)!.value, 5);
      expect(edited.nodeById(target.id)!.childCount, 0);
      for (final id in subtreeIds.skip(1)) {
        expect(edited.nodeById(id), isNull);
      }
      expect(edited.length, document.length - subtreeIds.length + 1);
      expectStructurallyEquivalent(edited);
    });

    test('collection to collection', () {
      final document = sample();
      final target = nodeAt(document, r"$['user']");
      final result = document.setValue(target.id, {
        'other': [true, null],
      });
      expect(result.applied, isTrue);
      expect(result.document.nodeById(target.id)!.path, target.path);
      expectStructurallyEquivalent(result.document);
    });

    test('root can be replaced and keeps its id', () {
      final document = sample();
      final root = document.root!;
      final result = document.setValue(root.id, [1, 2]);
      expect(result.applied, isTrue);
      expect(result.document.root!.id, root.id);
      expect(result.document.root!.isArray, isTrue);
      expectStructurallyEquivalent(result.document);
    });

    test('a String payload is data, even when it looks like JSON', () {
      final document = sample();
      final target = nodeAt(document, r"$['count']");
      final result = document.setValue(target.id, '{"x":1}');
      expect(result.applied, isTrue);
      final node = result.document.nodeById(target.id)!;
      expect(node.kind, JsonNodeKind.string);
      expect(node.value, '{"x":1}');
      expect(result.document.encode(), contains(r'"count":"{\"x\":1}"'));
      expectStructurallyEquivalent(result.document);
    });

    test('non-finite numbers are rejected', () {
      final document = sample();
      final target = nodeAt(document, r"$['count']");
      for (final value in [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final result = document.setValue(target.id, value);
        expect(result.applied, isFalse, reason: '$value');
        expect(
          result.validation.code,
          JsonEditErrorCode.invalidValue,
          reason: '$value',
        );
      }
    });
  });

  group('renameKey', () {
    test('renames a property and repairs descendant paths', () {
      final document = sample();
      final target = nodeAt(document, r"$['user']");
      final descendantIds = document
          .subtreeOf(target)
          .map((node) => node.id)
          .toList();
      final result = document.renameKey(target.id, 'person');

      expect(result.applied, isTrue);
      final edited = result.document;
      expect(edited.length, document.length);
      expect(edited.nodeById(target.id)!.key, 'person');
      expect(edited.nodeById(target.id)!.path, r"$['person']");
      expect(nodeAt(edited, r"$['person']['tags'][0]").value, 'math');
      // No id changed and no index shifted.
      for (var i = 0; i < document.length; i++) {
        expect(edited.nodes[i].id, document.nodes[i].id);
        expect(edited.nodes[i].flatIndex, i);
      }
      for (final id in descendantIds) {
        expect(edited.nodeById(id), isNotNull);
      }
      expect(edited.idToIndex, isNull);
      expectStructurallyEquivalent(edited);
    });

    test('renaming to the current key is a no-op', () {
      final document = sample();
      final target = nodeAt(document, r"$['count']");
      final result = document.renameKey(target.id, 'count');
      expect(result.applied, isTrue);
      expect(result.document.encode(), document.encode());
    });
  });

  group('insert', () {
    test('object property appended at the end', () {
      final document = sample();
      final parent = nodeAt(document, r"$['user']");
      final result = document.insert(
        parent.id,
        'ada@example.com',
        key: 'email',
      );
      expect(result.applied, isTrue);
      expect(result.affectedNodeId, isNotNull);
      final edited = result.document;
      expect(edited.nodeById(result.affectedNodeId!)!.key, 'email');
      expect(edited.childrenOf(edited.nodeById(parent.id)!).map((n) => n.key), [
        'name',
        'tags',
        'active',
        'email',
      ]);
      expectStructurallyEquivalent(edited);
    });

    test('object property at an explicit child index', () {
      final document = sample();
      final parent = nodeAt(document, r"$['user']");

      List<String?> keys(JsonDocument edited) => edited
          .childrenOf(edited.nodeById(parent.id)!)
          .map((node) => node.key)
          .toList();

      final atStart = document.insert(
        parent.id,
        'first',
        key: 'first',
        index: 0,
      );
      expect(atStart.applied, isTrue);
      expect(keys(atStart.document), ['first', 'name', 'tags', 'active']);
      expectStructurallyEquivalent(atStart.document);

      final atMiddle = document.insert(
        parent.id,
        'middle',
        key: 'middle',
        index: 2,
      );
      expect(atMiddle.applied, isTrue);
      expect(keys(atMiddle.document), ['name', 'tags', 'middle', 'active']);
      expectStructurallyEquivalent(atMiddle.document);

      final atEnd = document.insert(parent.id, 'last', key: 'last', index: 3);
      expect(atEnd.applied, isTrue);
      expect(keys(atEnd.document), ['name', 'tags', 'active', 'last']);
      expectStructurallyEquivalent(atEnd.document);
    });

    test('object child index out of range is rejected', () {
      final document = sample();
      final parent = nodeAt(document, r"$['user']");
      for (final index in [-1, 4]) {
        final result = document.insert(parent.id, 1, key: 'x', index: index);
        expect(result.applied, isFalse, reason: '$index');
        expect(result.validation.code, JsonEditErrorCode.indexOutOfRange);
      }
    });

    test('array at start, middle, and end', () {
      final document = sample();
      final array = nodeAt(document, r"$['user']['tags']");

      final atStart = document.insert(array.id, 'first', index: 0);
      expect(atStart.applied, isTrue);
      expect(
        atStart.document
            .childrenOf(atStart.document.nodeById(array.id)!)
            .map((n) => n.value),
        ['first', 'math', 'code'],
      );
      expectStructurallyEquivalent(atStart.document);

      final atMiddle = document.insert(array.id, 'middle', index: 1);
      expect(atMiddle.applied, isTrue);
      expect(
        atMiddle.document
            .childrenOf(atMiddle.document.nodeById(array.id)!)
            .map((n) => n.value),
        ['math', 'middle', 'code'],
      );
      expectStructurallyEquivalent(atMiddle.document);

      final atEnd = document.insert(array.id, 'last');
      expect(atEnd.applied, isTrue);
      expect(
        atEnd.document
            .childrenOf(atEnd.document.nodeById(array.id)!)
            .map((n) => n.value),
        ['math', 'code', 'last'],
      );
      expectStructurallyEquivalent(atEnd.document);
    });

    test('nested collection into an empty array', () {
      final document = JsonDocument.fromValue({'items': <Object?>[]});
      final array = nodeAt(document, r"$['items']");
      final result = document.insert(array.id, {
        'x': [1],
      }, index: 0);
      expect(result.applied, isTrue);
      expectStructurallyEquivalent(result.document);
      expect(result.document.encode(), '{"items":[{"x":[1]}]}');
    });

    test('shifts following siblings and their subtrees', () {
      final document = sample();
      final array = nodeAt(document, r"$['user']['tags']");
      final codeId = idAt(document, r"$['user']['tags'][1]");
      final result = document.insert(array.id, ['deep'], index: 1);
      expect(result.applied, isTrue);
      final edited = result.document;
      expect(edited.nodeById(codeId)!.arrayIndex, 2);
      expect(edited.nodeById(codeId)!.path, r"$['user']['tags'][2]");
      expectStructurallyEquivalent(edited);
    });
  });

  group('remove', () {
    test('removes a primitive and keeps surviving ids', () {
      final document = sample();
      final target = nodeAt(document, r"$['count']");
      final untouched = nodeAt(document, r"$['user']['name']");
      final result = document.remove(target.id);
      expect(result.applied, isTrue);
      final edited = result.document;
      expect(edited.nodeById(target.id), isNull);
      expect(edited.nodeById(untouched.id)!.id, untouched.id);
      expect(edited.nodeById(untouched.id)!.path, untouched.path);
      expect(edited.nodeById(untouched.id)!.value, untouched.value);
      expect(edited.length, document.length - 1);
      expectStructurallyEquivalent(edited);
    });

    test('removes a nested collection with its whole subtree', () {
      final document = sample();
      final target = nodeAt(document, r"$['user']");
      final size = document.subtreeOf(target).length;
      final result = document.remove(target.id);
      expect(result.applied, isTrue);
      expect(result.document.length, document.length - size);
      expectStructurallyEquivalent(result.document);
    });

    test('array element renumbers later siblings', () {
      final document = sample();
      final first = idAt(document, r"$['user']['tags'][0]");
      final second = idAt(document, r"$['user']['tags'][1]");
      final result = document.remove(first);
      expect(result.applied, isTrue);
      expect(result.document.nodeById(second)!.arrayIndex, 0);
      expect(result.document.nodeById(second)!.path, r"$['user']['tags'][0]");
      expectStructurallyEquivalent(result.document);
    });
  });

  group('move', () {
    test('reorders within the same array', () {
      final document = sample();
      final tags = idAt(document, r"$['user']['tags']");
      final math = idAt(document, r"$['user']['tags'][0]");
      final code = idAt(document, r"$['user']['tags'][1]");

      final forward = document.move(math, tags, index: 2);
      expect(forward.applied, isTrue);
      expect(
        forward.document
            .childrenOf(forward.document.nodeById(tags)!)
            .map((n) => n.value),
        ['code', 'math'],
      );
      expect(forward.document.nodeById(math)!.arrayIndex, 1);
      expect(forward.document.nodeById(code)!.arrayIndex, 0);
      expectStructurallyEquivalent(forward.document);

      final backward = document.move(code, tags, index: 0);
      expect(backward.applied, isTrue);
      expectStructurallyEquivalent(backward.document);
    });

    test('moves an array element into an object with a new key', () {
      final document = sample();
      final user = idAt(document, r"$['user']");
      final math = idAt(document, r"$['user']['tags'][0]");
      final result = document.move(math, user, newKey: 'favorite');

      expect(result.applied, isTrue);
      final edited = result.document;
      expect(edited.nodeById(math)!.key, 'favorite');
      expect(edited.nodeById(math)!.arrayIndex, isNull);
      expect(edited.nodeById(math)!.path, r"$['user']['favorite']");
      expect(
        edited
            .childrenOf(edited.nodeById(idAt(document, r"$['user']['tags']"))!)
            .map((n) => n.value),
        ['code'],
      );
      expectStructurallyEquivalent(edited);
    });

    test('moves an object property into an array (key cleared)', () {
      final document = sample();
      final tags = idAt(document, r"$['user']['tags']");
      final count = idAt(document, r"$['count']");
      final result = document.move(count, tags, index: 1);
      expect(result.applied, isTrue);
      final edited = result.document;
      expect(edited.nodeById(count)!.key, isNull);
      expect(edited.nodeById(count)!.arrayIndex, 1);
      expectStructurallyEquivalent(edited);
    });

    test('moving a collection preserves every id in its subtree', () {
      final document = sample();
      final tags = nodeAt(document, r"$['user']['tags']");
      final subtree = document.subtreeOf(tags).toList();
      final subtreeIds = subtree.map((node) => node.id).toList();
      final rootId = idAt(document, r'$');

      final result = document.move(tags.id, rootId, newKey: 'allTags');
      expect(result.applied, isTrue);
      final edited = result.document;
      for (var i = 0; i < subtreeIds.length; i++) {
        final moved = edited.nodeById(subtreeIds[i]);
        expect(moved, isNotNull, reason: 'id $i survives');
        expect(moved!.kind, subtree[i].kind);
        expect(moved.value, subtree[i].value);
      }
      expect(edited.nodeById(tags.id)!.key, 'allTags');
      expectStructurallyEquivalent(edited);
    });

    test('moving within the same object under the same key is allowed', () {
      final document = sample();
      final user = idAt(document, r"$['user']");
      final name = idAt(document, r"$['user']['name']");
      final result = document.move(name, user);
      expect(result.applied, isTrue);
      expect(result.document.nodeById(name)!.key, 'name');
      expect(result.document.length, document.length);
      expectStructurallyEquivalent(result.document);
    });
  });

  group('duplicate', () {
    test('object property auto-generates collision-free keys', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");

      final first = document.duplicate(name);
      expect(first.applied, isTrue);
      final firstName = first.document.nodeById(first.affectedNodeId!)!;
      expect(firstName.key, 'name_copy');

      final second = first.document.duplicate(name);
      expect(second.applied, isTrue);
      final secondName = second.document.nodeById(second.affectedNodeId!)!;
      expect(secondName.key, 'name_copy2');

      final third = second.document.duplicate(name);
      expect(third.applied, isTrue);
      expect(third.document.nodeById(third.affectedNodeId!)!.key, 'name_copy3');
      expectStructurallyEquivalent(third.document);
    });

    test('maxNodes bounds the cloned subtree', () {
      final document = sample();
      final user = idAt(document, r"$['user']");
      final result = document.duplicate(user, maxNodes: document.length + 2);
      expect(result.applied, isFalse);
      expect(result.validation.code, JsonEditErrorCode.maxNodesExceeded);
    });

    test('explicit key and array element', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");
      final named = document.duplicate(name, newKey: 'alias');
      expect(named.applied, isTrue);
      expect(named.document.nodeById(named.affectedNodeId!)!.key, 'alias');
      expectStructurallyEquivalent(named.document);

      final math = idAt(document, r"$['user']['tags'][0]");
      final arrayCopy = document.duplicate(math);
      expect(arrayCopy.applied, isTrue);
      expect(
        arrayCopy.document
            .childrenOf(
              arrayCopy.document.nodeById(
                idAt(document, r"$['user']['tags']"),
              )!,
            )
            .map((n) => n.value),
        ['math', 'math', 'code'],
      );
      expectStructurallyEquivalent(arrayCopy.document);
    });

    test('cloned subtree gets fresh ids in the same shape', () {
      final document = sample();
      final tags = nodeAt(document, r"$['user']['tags']");
      final originalIds = document.subtreeOf(tags).map((n) => n.id).toList();
      final result = document.duplicate(tags.id);
      expect(result.applied, isTrue);
      final edited = result.document;
      final cloneRoot = edited.nodeById(result.affectedNodeId!)!;
      final cloneIds = edited.subtreeOf(cloneRoot).map((n) => n.id).toList();
      expect(cloneIds.length, originalIds.length);
      expect(cloneIds.toSet().intersection(originalIds.toSet()), isEmpty);
      expectStructurallyEquivalent(edited);
    });
  });

  group('changeType', () {
    test('defaults for every other kind', () {
      final document = sample();
      final cases = <JsonNodeKind, Object?>{
        JsonNodeKind.string: '',
        JsonNodeKind.boolean: false,
        JsonNodeKind.nullValue: null,
        JsonNodeKind.object: null,
        JsonNodeKind.array: null,
      };
      for (final entry in cases.entries) {
        final target = nodeAt(document, r"$['count']");
        final result = document.changeType(target.id, entry.key);
        expect(result.applied, isTrue, reason: '${entry.key}');
        final edited = result.document;
        final node = edited.nodeById(target.id)!;
        expect(node.kind, entry.key);
        expect(node.value, entry.value, reason: '${entry.key}');
        expectStructurallyEquivalent(edited);
      }
    });

    test('changing to the same kind keeps the existing value', () {
      final document = sample();
      final count = nodeAt(document, r"$['count']");
      final number = document.changeType(count.id, JsonNodeKind.number);
      expect(number.applied, isTrue);
      expect(number.document.nodeById(count.id)!.value, 2);

      final user = nodeAt(document, r"$['user']");
      final object = document.changeType(user.id, JsonNodeKind.object);
      expect(object.applied, isTrue);
      expect(object.document.encode(), document.encode());
      expect(object.document.nodeById(user.id)!.childCount, user.childCount);
      expectStructurallyEquivalent(object.document);

      // An explicit value still replaces a same-kind node.
      final replaced = document.changeType(
        user.id,
        JsonNodeKind.object,
        initialValue: {'only': 1},
      );
      expect(replaced.applied, isTrue);
      expect(replaced.document.encode(), contains('"user":{"only":1}'));
      expectStructurallyEquivalent(replaced.document);
    });

    test('explicit initial values', () {
      final document = sample();
      final target = nodeAt(document, r"$['nothing']");
      final result = document.changeType(
        target.id,
        JsonNodeKind.array,
        initialValue: [
          1,
          {'a': true},
        ],
      );
      expect(result.applied, isTrue);
      expectStructurallyEquivalent(result.document);
      expect(result.document.encode(), contains('"nothing":[1,{"a":true}]'));
    });

    test('array element can change into an object', () {
      final document = sample();
      final target = nodeAt(document, r"$['user']['tags'][0]");
      final result = document.changeType(
        target.id,
        JsonNodeKind.object,
        initialValue: {'x': 1},
      );
      expect(result.applied, isTrue);
      final edited = result.document;
      final node = edited.nodeById(target.id)!;
      expect(node.isObject, isTrue);
      expect(node.arrayIndex, target.arrayIndex);
      expect(node.key, isNull);
      expect(node.path, r"$['user']['tags'][0]");
      expectStructurallyEquivalent(edited);
    });

    test('root changes kind and keeps its id', () {
      final document = sample();
      final root = document.root!;
      final result = document.changeType(
        root.id,
        JsonNodeKind.array,
        initialValue: [1],
      );
      expect(result.applied, isTrue);
      expect(result.document.root!.id, root.id);
      expect(result.document.root!.isArray, isTrue);
      expectStructurallyEquivalent(result.document);
    });
  });

  group('edit chains', () {
    test('a long chain stays equivalent after every step', () {
      var document = sample();
      final steps = <JsonEdit>[
        JsonInsertEdit(
          parentId: idAt(document, r"$['user']['tags']"),
          value: 'extra',
          index: 1,
        ),
      ];
      // Apply the first edit, then build dependent edits against the result.
      for (final edit in steps) {
        document = document.applyEdit(edit).document;
        expectStructurallyEquivalent(document);
      }

      document = document
          .renameKey(idAt(document, r"$['user']"), 'person')
          .document;
      expectStructurallyEquivalent(document);

      document = document
          .move(
            idAt(document, r"$['count']"),
            idAt(document, r"$['person']"),
            newKey: 'total',
          )
          .document;
      expectStructurallyEquivalent(document);

      document = document
          .duplicate(idAt(document, r"$['person']['total']"))
          .document;
      expectStructurallyEquivalent(document);

      document = document
          .changeType(
            idAt(document, r"$['person']['active']"),
            JsonNodeKind.number,
          )
          .document;
      expectStructurallyEquivalent(document);

      document = document.remove(idAt(document, r"$['nothing']")).document;
      expectStructurallyEquivalent(document);
    });
  });

  group('validation', () {
    JsonEditValidationResult validationOf(
      JsonDocument document,
      JsonEdit edit, {
      JsonEditValidator? validator,
      int maxDepth = kMaxJsonDepth,
      int maxNodes = kMaxJsonNodes,
    }) {
      final result = document.applyEdit(
        edit,
        validator: validator,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
      );
      if (result.applied) return const JsonEditValidationResult.valid();
      return result.validation;
    }

    void expectCode(
      JsonDocument document,
      JsonEdit edit,
      JsonEditErrorCode code, {
      JsonEditValidator? validator,
      int maxDepth = kMaxJsonDepth,
      int maxNodes = kMaxJsonNodes,
    }) {
      final result = validationOf(
        document,
        edit,
        validator: validator,
        maxDepth: maxDepth,
        maxNodes: maxNodes,
      );
      expect(result.isValid, isFalse, reason: '$edit should fail');
      expect(result.code, code, reason: '$edit -> ${result.message}');
    }

    test('nodeNotFound', () {
      final document = sample();
      const missing = JsonNodeId(9999);
      final user = idAt(document, r"$['user']");
      expectCode(
        document,
        JsonSetValueEdit(targetId: missing, value: 1),
        JsonEditErrorCode.nodeNotFound,
      );
      expectCode(
        document,
        JsonRenameKeyEdit(targetId: missing, newKey: 'x'),
        JsonEditErrorCode.nodeNotFound,
      );
      expectCode(
        document,
        JsonInsertEdit(parentId: missing, value: 1, key: 'x'),
        JsonEditErrorCode.nodeNotFound,
      );
      expectCode(
        document,
        JsonRemoveEdit(targetId: missing),
        JsonEditErrorCode.nodeNotFound,
      );
      expectCode(
        document,
        JsonMoveEdit(targetId: missing, newParentId: user),
        JsonEditErrorCode.nodeNotFound,
      );
      expectCode(
        document,
        JsonMoveEdit(targetId: user, newParentId: missing),
        JsonEditErrorCode.nodeNotFound,
      );
      expectCode(
        document,
        JsonDuplicateEdit(targetId: missing),
        JsonEditErrorCode.nodeNotFound,
      );
      expectCode(
        document,
        JsonChangeTypeEdit(targetId: missing, newKind: JsonNodeKind.string),
        JsonEditErrorCode.nodeNotFound,
      );
    });

    test('root restrictions', () {
      final document = sample();
      final root = idAt(document, r'$');
      final user = idAt(document, r"$['user']");
      expectCode(
        document,
        JsonRemoveEdit(targetId: root),
        JsonEditErrorCode.cannotRemoveRoot,
      );
      expectCode(
        document,
        JsonMoveEdit(targetId: root, newParentId: user),
        JsonEditErrorCode.cannotMoveRoot,
      );
      expectCode(
        document,
        JsonDuplicateEdit(targetId: root),
        JsonEditErrorCode.cannotDuplicateRoot,
      );
    });

    test('cannotMoveIntoSelf', () {
      final document = sample();
      final user = idAt(document, r"$['user']");
      final tags = idAt(document, r"$['user']['tags']");
      expectCode(
        document,
        JsonMoveEdit(targetId: user, newParentId: user),
        JsonEditErrorCode.cannotMoveIntoSelf,
      );
      expectCode(
        document,
        JsonMoveEdit(targetId: user, newParentId: tags),
        JsonEditErrorCode.cannotMoveIntoSelf,
      );
    });

    test('invalidParent and invalidTarget', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");
      final user = idAt(document, r"$['user']");
      final closing = document.nodes.last.id;
      expectCode(
        document,
        JsonInsertEdit(parentId: name, value: 1, key: 'x'),
        JsonEditErrorCode.invalidParent,
      );
      expectCode(
        document,
        JsonMoveEdit(targetId: user, newParentId: name),
        JsonEditErrorCode.invalidParent,
      );
      expectCode(
        document,
        JsonSetValueEdit(targetId: closing, value: 1),
        JsonEditErrorCode.invalidTarget,
      );
      expectCode(
        document,
        JsonRenameKeyEdit(targetId: idAt(document, r'$'), newKey: 'x'),
        JsonEditErrorCode.invalidTarget,
      );
      expectCode(
        document,
        JsonRenameKeyEdit(
          targetId: idAt(document, r"$['user']['tags'][0]"),
          newKey: 'x',
        ),
        JsonEditErrorCode.invalidTarget,
      );
    });

    test('missingKey and duplicateKey', () {
      final document = sample();
      final user = idAt(document, r"$['user']");
      final tags = idAt(document, r"$['user']['tags']");
      final name = idAt(document, r"$['user']['name']");
      expectCode(
        document,
        JsonInsertEdit(parentId: user, value: 1),
        JsonEditErrorCode.missingKey,
      );
      expectCode(
        document,
        JsonInsertEdit(parentId: user, value: 1, key: 'name'),
        JsonEditErrorCode.duplicateKey,
      );
      expectCode(
        document,
        JsonRenameKeyEdit(targetId: name, newKey: 'active'),
        JsonEditErrorCode.duplicateKey,
      );
      expectCode(
        document,
        JsonDuplicateEdit(targetId: name, newKey: 'active'),
        JsonEditErrorCode.duplicateKey,
      );
      expectCode(
        document,
        JsonMoveEdit(
          targetId: idAt(document, r"$['user']['tags'][0]"),
          newParentId: user,
          newKey: 'name',
        ),
        JsonEditErrorCode.duplicateKey,
      );
      expectCode(
        document,
        JsonMoveEdit(
          targetId: idAt(document, r"$['user']['tags'][0]"),
          newParentId: user,
        ),
        JsonEditErrorCode.missingKey,
      );
      expectCode(
        document,
        JsonMoveEdit(
          targetId: idAt(document, r"$['count']"),
          newParentId: tags,
          index: -1,
        ),
        JsonEditErrorCode.indexOutOfRange,
      );
    });

    test('invalidArrayIndex', () {
      final document = sample();
      final tags = idAt(document, r"$['user']['tags']");
      expectCode(
        document,
        JsonInsertEdit(parentId: tags, value: 1, index: -1),
        JsonEditErrorCode.indexOutOfRange,
      );
      expectCode(
        document,
        JsonInsertEdit(parentId: tags, value: 1, index: 3),
        JsonEditErrorCode.indexOutOfRange,
      );
      expectCode(
        document,
        JsonMoveEdit(
          targetId: idAt(document, r"$['count']"),
          newParentId: tags,
          index: 99,
        ),
        JsonEditErrorCode.indexOutOfRange,
      );
    });

    test('invalidKind and invalidValue', () {
      final document = sample();
      final count = idAt(document, r"$['count']");
      expectCode(
        document,
        JsonChangeTypeEdit(
          targetId: count,
          newKind: JsonNodeKind.closingBracket,
        ),
        JsonEditErrorCode.invalidKind,
      );
      expectCode(
        document,
        JsonChangeTypeEdit(
          targetId: count,
          newKind: JsonNodeKind.circularReference,
        ),
        JsonEditErrorCode.invalidKind,
      );
      expectCode(
        document,
        JsonChangeTypeEdit(
          targetId: count,
          newKind: JsonNodeKind.string,
          initialValue: 5,
        ),
        JsonEditErrorCode.invalidValue,
      );
      expectCode(
        document,
        JsonChangeTypeEdit(
          targetId: count,
          newKind: JsonNodeKind.nullValue,
          initialValue: 'x',
        ),
        JsonEditErrorCode.invalidValue,
      );
      expectCode(
        document,
        JsonSetValueEdit(targetId: count, value: DateTime(2020)),
        JsonEditErrorCode.invalidValue,
      );
      expectCode(
        document,
        JsonInsertEdit(
          parentId: idAt(document, r"$['user']"),
          value: Object(),
          key: 'x',
        ),
        JsonEditErrorCode.invalidValue,
      );
      // Nested invalid values are rejected iteratively, not by crashing.
      expectCode(
        document,
        JsonSetValueEdit(
          targetId: count,
          value: {'ok': 1, 'bad': DateTime(2020)},
        ),
        JsonEditErrorCode.invalidValue,
      );
      expectCode(
        document,
        JsonSetValueEdit(
          targetId: count,
          value: {
            'a': {'b': 1},
          },
        ),
        JsonEditErrorCode.maxDepthExceeded,
        maxDepth: 2,
      );
    });

    test('maxDepthExceeded and maxNodesExceeded', () {
      final document = JsonDocument.fromValue({
        'a': [1],
      });
      final element = idAt(document, r"$['a'][0]");
      expectCode(
        document,
        JsonSetValueEdit(targetId: element, value: {'x': 1}),
        JsonEditErrorCode.maxDepthExceeded,
        maxDepth: 2,
      );
      // Primitive at the same depth is fine.
      final primitive = document.applyEdit(
        JsonSetValueEdit(targetId: element, value: 2),
        maxDepth: 2,
      );
      expect(primitive.applied, isTrue);

      final array = idAt(document, r"$['a']");
      expectCode(
        document,
        JsonInsertEdit(parentId: array, value: 1),
        JsonEditErrorCode.maxNodesExceeded,
        maxNodes: document.length,
      );
      expectCode(
        document,
        JsonInsertEdit(parentId: array, value: [1, 2, 3]),
        JsonEditErrorCode.maxNodesExceeded,
        maxNodes: document.length + 1,
      );
    });

    test('rejectedByValidator runs after built-in checks', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");
      var calls = 0;
      JsonEditValidationResult reject(JsonDocument doc, JsonEdit edit) {
        calls++;
        expect(identical(doc, document), isTrue);
        return const JsonEditValidationResult.invalid('nope');
      }

      expectCode(
        document,
        JsonSetValueEdit(targetId: name, value: 'x'),
        JsonEditErrorCode.rejectedByValidator,
        validator: reject,
      );
      expect(calls, 1);

      // Built-in failure short-circuits before the custom validator.
      expectCode(
        document,
        JsonSetValueEdit(targetId: const JsonNodeId(9999), value: 'x'),
        JsonEditErrorCode.nodeNotFound,
        validator: reject,
      );
      expect(calls, 1);
    });

    test('a rejected edit leaves the document untouched', () {
      final document = sample();
      final result = document.setValue(const JsonNodeId(9999), 1);
      expect(result.applied, isFalse);
      expect(identical(result.document, document), isTrue);
      expect(result.affectedNodeId, isNull);
    });
  });

  group('frozen payloads', () {
    test(
      'CORE-04 mutating input collections cannot change a constructed edit',
      () {
        final source = <String, Object?>{
          'name': 'a',
          'tags': ['x'],
        };
        final edit = JsonSetValueEdit(
          targetId: const JsonNodeId(1),
          value: source,
        );
        source['name'] = 'changed';
        (source['tags']! as List<Object?>).add('y');

        expect((edit.value! as Map)['name'], 'a');
        expect((edit.value! as Map)['tags'], ['x']);
        expect(
          edit,
          JsonSetValueEdit(
            targetId: const JsonNodeId(1),
            value: {
              'name': 'a',
              'tags': ['x'],
            },
          ),
        );
      },
    );

    test('insert and changeType payloads freeze the same way', () {
      final map = <String, Object?>{
        'k': [1],
      };
      final insert = JsonInsertEdit(
        parentId: const JsonNodeId(1),
        key: 'a',
        value: map,
      );
      final change = JsonChangeTypeEdit(
        targetId: const JsonNodeId(2),
        newKind: JsonNodeKind.object,
        initialValue: map,
      );
      (map['k']! as List<Object?>).add(2);
      expect((insert.value! as Map)['k'], [1]);
      expect((change.initialValue! as Map)['k'], [1]);
    });

    test('CORE-04 equal maps compare independently of key insertion order', () {
      final a = JsonSetValueEdit(
        targetId: const JsonNodeId(1),
        value: {
          'x': 1,
          'y': [1, 2],
        },
      );
      final b = JsonSetValueEdit(
        targetId: const JsonNodeId(1),
        value: {
          'y': [1, 2],
          'x': 1,
        },
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect({a, b}, hasLength(1));

      // Lists stay ordered: the same elements in another order differ.
      final forward = JsonSetValueEdit(
        targetId: const JsonNodeId(1),
        value: [1, 2],
      );
      final reversed = JsonSetValueEdit(
        targetId: const JsonNodeId(1),
        value: [2, 1],
      );
      expect(forward == reversed, isFalse);
    });

    test('shared references are copied once and stay shared', () {
      final shared = <String, Object?>{'x': 1};
      final edit = JsonSetValueEdit(
        targetId: const JsonNodeId(1),
        value: {'a': shared, 'b': shared},
      );
      final frozen = edit.value! as Map;
      expect(identical(frozen['a'], frozen['b']), isTrue);
      expect(identical(frozen['a'], shared), isFalse);
      expect(
        edit,
        JsonSetValueEdit(
          targetId: const JsonNodeId(1),
          value: {
            'a': {'x': 1},
            'b': {'x': 1},
          },
        ),
      );
    });

    test('nullable and scalar payloads are preserved exactly', () {
      for (final value in <Object?>[
        null,
        false,
        0,
        1.5,
        '',
        'text',
        <Object?>[],
        <String, Object?>{},
      ]) {
        final edit = JsonSetValueEdit(
          targetId: const JsonNodeId(1),
          value: value,
        );
        expect(edit.value, value);
        expect(
          edit,
          JsonSetValueEdit(targetId: const JsonNodeId(1), value: value),
        );
      }
    });

    test('CORE-04 deep payloads freeze iteratively without stack overflow', () {
      Object deep = 'leaf';
      for (var i = 0; i < 5000; i++) {
        deep = [deep];
      }
      final edit = JsonSetValueEdit(targetId: const JsonNodeId(1), value: deep);
      Object? cursor = edit.value;
      var depth = 0;
      while (cursor is List) {
        cursor = cursor.first;
        depth++;
      }
      expect(depth, 5000);
      expect(cursor, 'leaf');
    });
  });

  group('payload validation', () {
    test('non-String map keys are rejected', () {
      final document = sample();
      final count = idAt(document, r"$['count']");
      final user = idAt(document, r"$['user']");
      final edits = <JsonEdit>[
        JsonSetValueEdit(targetId: count, value: {1: 'a', '1': 'b'}),
        JsonInsertEdit(
          parentId: user,
          key: 'x',
          value: {
            'ok': {2: 'nested'},
          },
        ),
        JsonChangeTypeEdit(
          targetId: count,
          newKind: JsonNodeKind.object,
          initialValue: {1: 'a'},
        ),
      ];
      for (final edit in edits) {
        final result = document.applyEdit(edit);
        expect(result.applied, isFalse, reason: '$edit');
        expect(
          result.validation.code,
          JsonEditErrorCode.invalidValue,
          reason: '$edit',
        );
      }
    });

    test('non-finite numbers are rejected at any depth', () {
      final document = sample();
      final count = idAt(document, r"$['count']");
      final user = idAt(document, r"$['user']");
      final payloads = <Object?>[
        double.nan,
        double.infinity,
        double.negativeInfinity,
        {
          'nested': [double.nan],
        },
        [
          {'deep': double.infinity},
        ],
      ];
      for (final payload in payloads) {
        final edits = <JsonEdit>[
          JsonSetValueEdit(targetId: count, value: payload),
          JsonInsertEdit(parentId: user, key: 'x', value: payload),
          JsonChangeTypeEdit(
            targetId: count,
            newKind: JsonNodeKind.object,
            initialValue: payload,
          ),
        ];
        for (final edit in edits) {
          final result = document.applyEdit(edit);
          expect(result.applied, isFalse, reason: '$edit -> $payload');
          expect(
            result.validation.code,
            JsonEditErrorCode.invalidValue,
            reason: '$edit -> $payload',
          );
        }
      }
    });

    test('cyclic payloads are rejected but shared references are allowed', () {
      final document = sample();
      final count = idAt(document, r"$['count']");
      final user = idAt(document, r"$['user']");

      final cyclicMap = <String, Object?>{};
      cyclicMap['self'] = cyclicMap;
      final cyclicList = <Object?>[];
      cyclicList.add(cyclicList);
      final indirect = <String, Object?>{'list': <Object?>[]};
      (indirect['list']! as List).add(indirect);

      for (final payload in <Object?>[cyclicMap, cyclicList, indirect]) {
        final edits = <JsonEdit>[
          JsonSetValueEdit(targetId: count, value: payload),
          JsonInsertEdit(parentId: user, key: 'x', value: payload),
          JsonChangeTypeEdit(
            targetId: count,
            newKind: JsonNodeKind.object,
            initialValue: payload,
          ),
        ];
        for (final edit in edits) {
          final result = document.applyEdit(edit);
          expect(result.applied, isFalse, reason: '$edit');
          expect(
            result.validation.code,
            JsonEditErrorCode.invalidValue,
            reason: '$edit',
          );
        }
      }

      // The same acyclic collection twice is a DAG, not a cycle.
      final shared = <String, Object?>{'x': 1};
      final allowed = document.setValue(count, {'a': shared, 'b': shared});
      expect(allowed.applied, isTrue);
      expectStructurallyEquivalent(allowed.document);
    });

    test(
      'rejects deep shared DAG payloads via maxNodes without exponential walk',
      () {
        final document = sample();
        final count = idAt(document, r"$['count']");
        Object dag = <Object?>[1];
        for (var i = 0; i < 40; i++) {
          dag = <Object?>[dag, dag];
        }
        final result = document.setValue(count, dag, maxNodes: 100);
        expect(result.applied, isFalse);
        expect(result.validation.code, JsonEditErrorCode.maxNodesExceeded);
      },
    );
  });

  group('circular reference rows', () {
    test('can be repaired with setValue, changeType, and renameKey', () {
      final document = JsonDocument.fromValue(_circularMap());
      final circularId = document.nodes
          .firstWhere((node) => node.isCircularReference)
          .id;

      final replaced = document.setValue(circularId, 'fixed');
      expect(replaced.applied, isTrue);
      expect(replaced.document.nodeById(circularId)!.value, 'fixed');
      expect(replaced.document.encode(), '{"self":"fixed"}');

      final retyped = document.changeType(
        circularId,
        JsonNodeKind.object,
        initialValue: {'a': 1},
      );
      expect(retyped.applied, isTrue);
      expect(retyped.document.nodeById(circularId)!.isObject, isTrue);
      expect(retyped.document.encode(), '{"self":{"a":1}}');
      expectStructurallyEquivalent(retyped.document);

      final defaulted = document.changeType(circularId, JsonNodeKind.array);
      expect(defaulted.applied, isTrue);
      expect(defaulted.document.nodeById(circularId)!.isArray, isTrue);

      final renamed = document.renameKey(circularId, 'renamed');
      expect(renamed.applied, isTrue);
      expect(renamed.document.nodeById(circularId)!.key, 'renamed');
      expect(renamed.document.nodeById(circularId)!.path, r"$['renamed']");
    });

    test('closing brackets stay uneditable', () {
      final document = sample();
      final closing = document.nodes.last.id;
      for (final edit in <JsonEdit>[
        JsonSetValueEdit(targetId: closing, value: 1),
        JsonRenameKeyEdit(targetId: closing, newKey: 'x'),
        JsonChangeTypeEdit(targetId: closing, newKind: JsonNodeKind.string),
      ]) {
        final result = document.applyEdit(edit);
        expect(result.applied, isFalse);
        expect(result.validation.code, JsonEditErrorCode.invalidTarget);
      }
    });
  });

  group('structural sharing', () {
    test('appending to a large document reuses unchanged nodes', () {
      final document = JsonDocument.fromValue({
        'items': [
          for (var i = 0; i < 250; i++) {'id': i, 'name': 'item $i'},
        ],
      });
      expect(document.length, greaterThan(1000));

      final parent = nodeAt(document, r"$['items']");
      final insertionPoint = parent.subtreeEndIndex;
      final result = document.insert(parent.id, 'tail');
      expect(result.applied, isTrue);
      final edited = result.document;

      var shared = 0;
      for (var i = 0; i < insertionPoint; i++) {
        if (identical(document.nodes[i], edited.nodes[i])) shared++;
      }
      // Only the insert's ancestors and the previous last child (whose
      // hasNextSibling and guide mask flipped) may be rebuilt.
      expect(shared, greaterThan(insertionPoint - 8));
      expect(shared, greaterThan(document.length * 0.9));
      expectStructurallyEquivalent(edited);
    });

    test('editing near the end shares the untouched prefix', () {
      final document = JsonDocument.fromValue({
        'head': [for (var i = 0; i < 300; i++) i],
        'tail': {'a': 1},
      });
      final tail = nodeAt(document, r"$['tail']");
      final result = document.insert(tail.id, 2, key: 'b');
      expect(result.applied, isTrue);
      final edited = result.document;

      // Everything before the edited subtree keeps its identity, except the
      // ancestors whose subtree bounds necessarily grow.
      for (var i = 0; i < tail.flatIndex; i++) {
        final node = document.nodes[i];
        if (document.isWithinSubtree(tail, node)) continue;
        expect(
          identical(node, edited.nodes[i]),
          isTrue,
          reason: 'node $i (${node.path})',
        );
      }

      final editedById = {for (final node in edited.nodes) node.id: node};
      final shared = document.nodes
          .where((node) => identical(editedById[node.id], node))
          .length;
      expect(shared, greaterThan(document.length * 0.9));
      expectStructurallyEquivalent(edited);
    });
  });

  group('deep nesting', () {
    test('edits at depth 200 stay iterative', () {
      Object deep = 0;
      for (var i = 0; i < 200; i++) {
        deep = {'n': deep};
      }
      final document = JsonDocument.fromValue(deep, maxDepth: 400);
      final deepest = document.nodes.lastWhere(
        (node) => !node.isClosingBracket,
      );

      final set = document.setValue(deepest.id, {
        'x': [1, 2],
      });
      expect(set.applied, isTrue);
      expectStructurallyEquivalent(set.document);

      final removed = set.document.remove(deepest.id);
      expect(removed.applied, isTrue);
      expectStructurallyEquivalent(removed.document);

      final inserted = set.document.insert(
        idAt(set.document, r"$['n']['n']['n']"),
        {'deep': true},
        key: 'extra',
      );
      expect(inserted.applied, isTrue);
      expectStructurallyEquivalent(inserted.document);
    });

    test('duplicate of a deep subtree and move to the root', () {
      Object deep = 0;
      for (var i = 0; i < 120; i++) {
        deep = [deep];
      }
      final document = JsonDocument.fromValue(deep, maxDepth: 300);
      final root = document.root!;
      final inner = document.nodes.firstWhere(
        (n) => n.isArray && n.depth == 60,
      );
      final moved = document.move(inner.id, root.id, index: 0);
      expect(moved.applied, isTrue);
      expectStructurallyEquivalent(moved.document);
    });
  });

  group('batch edits', () {
    test('empty batch is an applied no-op', () {
      final document = sample();
      final result = document.applyEdits(const []);
      expect(result.applied, isTrue);
      expect(result.document, same(document));
      expect(result.affectedNodeId, isNull);
      expect(result.validation, const JsonEditValidationResult.valid());
    });

    test('value semantics compare edits element-wise', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");
      final a = JsonBatchEdit([
        JsonSetValueEdit(targetId: name, value: 1),
        JsonRemoveEdit(targetId: name),
      ]);
      final b = JsonBatchEdit([
        JsonSetValueEdit(targetId: name, value: 1),
        JsonRemoveEdit(targetId: name),
      ]);
      final c = JsonBatchEdit([JsonSetValueEdit(targetId: name, value: 2)]);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
      expect(a.toString(), contains('JsonBatchEdit'));
    });

    test('applies sub-edits in order against evolving documents', () {
      final document = sample();
      final user = idAt(document, r"$['user']");
      final name = idAt(document, r"$['user']['name']");
      final result = document.applyEdits([
        JsonSetValueEdit(targetId: name, value: 'Grace'),
        JsonRenameKeyEdit(targetId: user, newKey: 'person'),
        JsonInsertEdit(parentId: user, key: 'email', value: 'g@example.com'),
      ]);
      expect(result.applied, isTrue);
      final edited = result.document;
      expect(edited.encode(), contains('"person"'));
      expect(edited.encode(), contains('"Grace"'));
      expect(edited.encode(), contains('"email":"g@example.com"'));
      expect(result.affectedNodeId, isNotNull);
      expectStructurallyEquivalent(edited);
    });

    test('rolls back every sub-edit when one is rejected', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");
      final result = document.applyEdits([
        JsonSetValueEdit(targetId: name, value: 'Grace'),
        JsonRemoveEdit(targetId: const JsonNodeId(9999)),
        JsonRenameKeyEdit(targetId: name, newKey: 'ignored'),
      ]);
      expect(result.applied, isFalse);
      expect(result.document, same(document));
      expect(result.validation.code, JsonEditErrorCode.nodeNotFound);
      expect(result.validation.source, JsonEditValidationSource.builtIn);
      expect(document.encode(), sample().encode());
    });

    test('sub-edits share one monotonic id counter', () {
      final document = JsonDocument.fromValue({'items': <Object?>[]});
      final items = idAt(document, r"$['items']");
      final result = document.applyEdits([
        JsonInsertEdit(parentId: items, value: 1),
        JsonInsertEdit(parentId: items, value: 2),
        JsonInsertEdit(parentId: items, value: 3),
      ]);
      expect(result.applied, isTrue);
      final ids = result.document
          .childrenOf(result.document.nodeById(items)!)
          .map((node) => node.id)
          .toList();
      expect(ids.toSet(), hasLength(3));
      expect(ids.every((id) => id.index >= document.length), isTrue);
      expect(result.document.encode(), '{"items":[1,2,3]}');
    });

    test('custom validator runs per sub-edit and can roll back', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");
      final seen = <JsonEdit>[];
      final result = document.applyEdits(
        [
          JsonSetValueEdit(targetId: name, value: 'Grace'),
          JsonSetValueEdit(targetId: name, value: 'Hopper'),
        ],
        validator: (doc, edit) {
          seen.add(edit);
          if (seen.length == 2) {
            return const JsonEditValidationResult.invalid('stop');
          }
          return const JsonEditValidationResult.valid();
        },
      );
      expect(result.applied, isFalse);
      expect(result.document, same(document));
      expect(result.validation.code, JsonEditErrorCode.rejectedByValidator);
      expect(result.validation.source, JsonEditValidationSource.validator);
      expect(seen, hasLength(2));
    });
  });

  group('validateEdit', () {
    test('valid edit reports valid without changing the document', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");
      final validation = document.validateEdit(
        JsonSetValueEdit(targetId: name, value: 'Grace'),
      );
      expect(validation.isValid, isTrue);
      expect(validation.source, isNull);
      expect(document.nodeById(name)!.value, 'Ada');
      expect(document.idToIndex, isNull);
    });

    test('built-in rejections carry the builtIn source', () {
      final document = sample();
      final validation = document.validateEdit(
        JsonSetValueEdit(targetId: const JsonNodeId(9999), value: 1),
      );
      expect(validation.isValid, isFalse);
      expect(validation.code, JsonEditErrorCode.nodeNotFound);
      expect(validation.source, JsonEditValidationSource.builtIn);
    });

    test('custom rejections are normalized to the validator source', () {
      final document = sample();
      final name = idAt(document, r"$['user']['name']");
      final validation = document.validateEdit(
        JsonSetValueEdit(targetId: name, value: 'x'),
        validator: (doc, edit) => const JsonEditValidationResult.invalid(
          'no',
          code: JsonEditErrorCode.invalidTarget,
          source: JsonEditValidationSource.builtIn,
        ),
      );
      expect(validation.isValid, isFalse);
      expect(validation.source, JsonEditValidationSource.validator);
    });

    test('batch validation runs against evolving documents', () {
      final document = JsonDocument.fromValue({'a': 1});
      final root = document.root!;
      final validation = document.validateEdit(
        JsonBatchEdit([
          JsonInsertEdit(parentId: root.id, key: 'x', value: 1),
          JsonInsertEdit(parentId: root.id, key: 'x', value: 2),
        ]),
      );
      expect(validation.isValid, isFalse);
      expect(validation.code, JsonEditErrorCode.duplicateKey);
      expect(validation.source, JsonEditValidationSource.builtIn);
    });

    test('validation results include the source in equality and toString', () {
      expect(
        const JsonEditValidationResult.invalid('x'),
        isNot(
          const JsonEditValidationResult.invalid(
            'x',
            source: JsonEditValidationSource.builtIn,
          ),
        ),
      );
      expect(
        const JsonEditValidationResult.invalid('x').source,
        JsonEditValidationSource.validator,
      );
      expect(const JsonEditValidationResult.valid().source, isNull);
      expect(
        const JsonEditValidationResult.invalid(
          'x',
          source: JsonEditValidationSource.builtIn,
        ).toString(),
        contains('builtIn'),
      );
    });
  });

  group('document conversions', () {
    test('toJson and encode for empty documents', () {
      final empty = JsonDocument.empty();
      expect(empty.toJson(), isNull);
      expect(empty.encode(), '');
      expect(
        empty
            .applyEdit(
              JsonSetValueEdit(targetId: const JsonNodeId(0), value: 1),
            )
            .applied,
        isFalse,
      );
    });

    test('toJson matches encodeNode for parsed documents', () {
      final document = sample();
      expect(jsonEncode(document.toJson()), document.encode());
      expect(document.encode(indent: '  '), contains('\n'));
    });

    test('toJson uses the circular-reference sentinel', () {
      final map = <String, Object?>{};
      map['self'] = map;
      final document = JsonDocument.fromValue(map);
      expect(document.toJson(), {'self': '[Circular Reference]'});
      expect(document.encode(), '{"self":"[Circular Reference]"}');
    });

    test('renaming to an empty key keeps paths valid', () {
      final document = sample();
      final target = nodeAt(document, r"$['count']");
      final result = document.renameKey(target.id, '');
      expect(result.applied, isTrue);
      expect(result.document.nodeById(target.id)!.path, r"$['']");
      expectStructurallyEquivalent(result.document);
    });

    test('read-only parse keeps the id map null', () {
      final document = sample();
      expect(document.idToIndex, isNull);
      // O(1) direct indexing stays available.
      for (var i = 0; i < document.length; i++) {
        expect(document.nodeById(JsonNodeId(i)), same(document.nodes[i]));
      }
    });

    test('arbitrary documents with non-identity ids build a lookup map', () {
      final parsed = JsonDocument.fromValue({'a': 1});
      final root = parsed.root!;
      final child = parsed.nodes[1];
      final rebuilt = JsonDocument.fromNodes([
        root.copyWith(id: const JsonNodeId(5)),
        child.copyWith(id: const JsonNodeId(9)),
        parsed.nodes.last.copyWith(id: const JsonNodeId(7)),
      ]);
      expect(rebuilt.idToIndex, isNotNull);
      expect(rebuilt.nodeById(const JsonNodeId(5))!.isObject, isTrue);
      expect(rebuilt.nodeById(const JsonNodeId(9))!.key, 'a');
      expect(rebuilt.nodeById(const JsonNodeId(7))!.isClosingBracket, isTrue);
      expect(rebuilt.nodeById(const JsonNodeId(0)), isNull);
      expect(rebuilt.nextId, 10);
    });
  });
}

Map<String, Object?> _circularMap() {
  final map = <String, Object?>{};
  map['self'] = map;
  return map;
}
