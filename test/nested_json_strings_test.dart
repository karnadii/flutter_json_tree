// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('parseNestedJsonStrings', () {
    test('expands JSON object strings into children', () {
      final document = JsonDocument.fromValue({
        'cfg': '{"a": 1, "b": [2, 3]}',
      }, parseNestedJsonStrings: true);
      final cfg = document.nodeAtPath(['cfg'])!;
      expect(cfg.hasNestedJson, isTrue);
      expect(cfg.isCollection, isTrue);
      expect(cfg.childCount, 2);
      expect(document.nodeAtPath(['cfg', 'a'])?.value, 1);
      expect(document.nodeAtPath(['cfg', 'b', 1])?.value, 3);
      // Round-trips compactly.
      expect(document.encode(), '{"cfg":"{\\"a\\":1,\\"b\\":[2,3]}"}');
    });

    test('expands JSON array strings and roots', () {
      final document = JsonDocument.fromValue({
        'arr': '[3, 1]',
      }, parseNestedJsonStrings: true);
      expect(document.nodeAtPath(['arr', 0])?.value, 3);
      expect(document.encode(), '{"arr":"[3,1]"}');

      final root = JsonDocument.parse(
        '"{\\"x\\": true}"',
        parseNestedJsonStrings: true,
      );
      expect(root.root!.hasNestedJson, isTrue);
      expect(root.nodeAtPath(['x'])?.value, isTrue);
    });

    test('disabled by default', () {
      final document = JsonDocument.fromValue({'cfg': '{"a": 1}'});
      final cfg = document.nodeAtPath(['cfg'])!;
      expect(cfg.hasNestedJson, isFalse);
      expect(cfg.isCollection, isFalse);
      expect(document.parseNestedJsonStrings, isFalse);
    });

    test('invalid JSON and scalars stay plain', () {
      final document = JsonDocument.fromValue({
        'bad': '{"a":}',
        'scalar': '42',
        'quoted': '"hi"',
        'plain': 'hello',
      }, parseNestedJsonStrings: true);
      for (final key in ['bad', 'scalar', 'quoted', 'plain']) {
        expect(document.nodeAtPath([key])!.hasNestedJson, isFalse, reason: key);
      }
    });

    test('respects the length cap', () {
      final document = JsonDocument.fromValue(
        {'cfg': '{"a": 1}'},
        parseNestedJsonStrings: true,
        nestedJsonStringMaxLength: 4,
      );
      expect(document.nodeAtPath(['cfg'])!.hasNestedJson, isFalse);
    });

    test('nested strings inside nested strings expand recursively', () {
      final document = JsonDocument.fromValue({
        's': '{"x": "[1, 2]"}',
      }, parseNestedJsonStrings: true);
      expect(document.nodeAtPath(['s', 'x'])!.hasNestedJson, isTrue);
      expect(document.nodeAtPath(['s', 'x', 1])?.value, 2);
      expect(document.encode(), '{"s":"{\\"x\\":\\"[1,2]\\"}"}');
    });

    test('nested expansion shares depth and node budgets', () {
      expect(
        () => JsonDocument.fromValue(
          {'s': '{"a": {"b": 1}}'},
          maxDepth: 2,
          parseNestedJsonStrings: true,
        ),
        throwsFormatException,
      );
      expect(
        () => JsonDocument.fromValue(
          {'s': '[1,2,3,4,5]'},
          maxNodes: 4,
          parseNestedJsonStrings: true,
        ),
        throwsFormatException,
      );
    });

    test('toJson returns the string, not the decoded value', () {
      final document = JsonDocument.fromValue({
        'cfg': '{"a": 1}',
      }, parseNestedJsonStrings: true);
      expect(document.toJson(), {'cfg': '{"a":1}'});
    });
  });

  group('editing inside nested JSON', () {
    test('setValue inside a nested string re-encodes the string', () {
      final document = JsonDocument.fromValue({
        'cfg': '{"a": 1}',
      }, parseNestedJsonStrings: true);
      final a = document.nodeAtPath(['cfg', 'a'])!;
      final result = document.setValue(a.id, 42);
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"cfg":"{\\"a\\":42}"}');
      expect(result.document.parseNestedJsonStrings, isTrue);
    });

    test('rename and insert use the nested origin kind', () {
      final document = JsonDocument.fromValue({
        'cfg': '{"a": 1}',
      }, parseNestedJsonStrings: true);
      final cfg = document.nodeAtPath(['cfg'])!;
      final a = document.nodeAtPath(['cfg', 'a'])!;

      final renamed = document.renameKey(a.id, 'b');
      expect(renamed.applied, isTrue);

      // Object-origin nested strings require a key for inserts.
      expect(document.insert(cfg.id, 5).applied, isFalse);
      final inserted = document.insert(cfg.id, 5, key: 'z');
      expect(inserted.applied, isTrue);
      expect(inserted.document.encode(), '{"cfg":"{\\"a\\":1,\\"z\\":5}"}');

      // Array-origin nested strings insert positionally.
      final arrayDoc = JsonDocument.fromValue({
        'arr': '[1, 2]',
      }, parseNestedJsonStrings: true);
      final arr = arrayDoc.nodeAtPath(['arr'])!;
      final appended = arrayDoc.insert(arr.id, 3);
      expect(appended.applied, isTrue);
      expect(appended.document.encode(), '{"arr":"[1,2,3]"}');
      expect(appended.document.nodeAtPath(['arr', 2])!.arrayIndex, 2);
    });

    test('inserted JSON strings expand when the option is on', () {
      final document = JsonDocument.fromValue({
        'cfg': '{"a": 1}',
      }, parseNestedJsonStrings: true);
      final cfg = document.nodeAtPath(['cfg'])!;
      final result = document.insert(cfg.id, '[7]', key: 'list');
      expect(result.applied, isTrue);
      expect(result.document.nodeAtPath(['cfg', 'list', 0])?.value, 7);
    });

    test('controller undo restores the nested string', () {
      final document = JsonDocumentController()
        ..loadValue({'cfg': '{"a": 1}'}, parseNestedJsonStrings: true);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final a = controller.document.nodeAtPath(['cfg', 'a'])!;
      document.setValue(a.id, 9);
      expect(document.encode(), '{"cfg":"{\\"a\\":9}"}');
      expect(document.undo(), isTrue);
      expect(document.encode(), '{"cfg":"{\\"a\\":1}"}');
    });
  });

  group('visibility toggling', () {
    List<int> visibleIds(JsonTreeSession session) => [
      for (final node in session.visibleNodes) node.id.index,
    ];

    /// Expands everything (a full visibility recomputation) and returns the
    /// reference order. Toggling [node] off and on again must reproduce it
    /// exactly: the eligible splice path must never add or drop rows.
    List<int> expectStableToggle(JsonTreeSession session, JsonNode node) {
      session.expandAll();
      final reference = visibleIds(session);
      session.setExpanded(node, false);
      session.setExpanded(node, true);
      expect(visibleIds(session), reference, reason: 'toggle ${node.key}');
      // Repeated toggles never accumulate blank rows either.
      for (var i = 0; i < 3; i++) {
        session.setExpanded(node, false);
        session.setExpanded(node, true);
      }
      expect(visibleIds(session), reference, reason: 'repeated toggle');
      return reference;
    }

    ({JsonTreeSession session, JsonDocumentController controller}) build(
      Object json, {
      bool nested = true,
      int? chunkSize,
    }) {
      final controller = JsonDocumentController()
        ..loadValue(json, parseNestedJsonStrings: nested);
      final session = JsonTreeSession(
        document: controller,
        chunkSize: chunkSize,
      );
      addTearDown(() {
        session.dispose();
        controller.dispose();
      });
      return (session: session, controller: controller);
    }

    for (final brackets in [true, false]) {
      test('nested string and parent stay stable (brackets=$brackets)', () {
        final built = build({'a': '{"x":1}'});
        final session = built.session..showBrackets = brackets;
        final a = session.document.nodeAtPath(['a'])!;
        final root = session.document.root!;
        final reference = expectStableToggle(session, a);
        expectStableToggle(session, root);
        expect(visibleIds(session), reference);
        if (!brackets) {
          expect(
            session.visibleNodes.where((n) => n.isClosingBracket),
            isEmpty,
          );
        }
      });
    }

    test('nested arrays keep one opener and no synthetic closer', () {
      final built = build({'a': '[{"x":1},2]'});
      final session = built.session;
      final a = session.document.nodeAtPath(['a'])!;
      final reference = expectStableToggle(session, a);
      // The nested string has no visible closing row of its own; closers of
      // ordinary collections inside it are still shown.
      expect(
        session.visibleNodes.where(
          (n) => n.isClosingBracket && session.document.parentOf(n)?.id == a.id,
        ),
        isEmpty,
      );
      expect(reference, contains(a.id.index));
    });

    test('filtered and chunked paths agree with full recomputation', () {
      final filtered = build({'a': '{"x":1}', 'b': 2}).session;
      filtered.search('x');
      filtered.filterToMatches = true;
      final a = filtered.document.nodeAtPath(['a'])!;
      expectStableToggle(filtered, a);
      for (final index in filtered.visibleMatchIndices) {
        expect(filtered.visibleNodes[index].id, isNotNull);
      }

      final chunked = build({'a': '{"x":1}'}, chunkSize: 1).session;
      final chunkedA = chunked.document.nodeAtPath(['a'])!;
      expectStableToggle(chunked, chunkedA);
    });

    test('selection, reveal and match indices survive toggles', () {
      final built = build({'a': '{"x":1}', 'y': 2});
      final session = built.session;
      final x = session.document.nodeAtPath(['a', 'x'])!;
      session.setSelected(x, true);
      session.revealNode(x);
      session.search('x');
      final a = session.document.nodeAtPath(['a'])!;
      expectStableToggle(session, a);
      expect(session.isSelected(x), isTrue);
      expect(session.visibleIndexOf(x), greaterThanOrEqualTo(0));
      for (final index in session.visibleMatchIndices) {
        expect(index, inInclusiveRange(0, session.visibleNodes.length - 1));
      }
    });
  });

  testWidgets('nested strings render a JSON badge and expand', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final document = JsonDocumentController()
      ..loadValue({'cfg': '{"a": 1}'}, parseNestedJsonStrings: true);
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonTree.controlled(
            document: controller.documentController,
            session: controller,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('JSON'), findsWidgets);
    final cfg = controller.document.nodeAtPath(['cfg'])!;
    expect(controller.isExpanded(cfg), isTrue);
    await tester.tap(find.textContaining('cfg'));
    await tester.pumpAndSettle();
    // Tapping the row collapses the nested string.
    expect(controller.isExpanded(cfg), isFalse);
  });
}
