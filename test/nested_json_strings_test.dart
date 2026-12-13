// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('parseNestedJsonStrings', () {
    test('expands JSON object strings into children', () {
      final document = JsonDocument.parse({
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
      final document = JsonDocument.parse({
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
      final document = JsonDocument.parse({'cfg': '{"a": 1}'});
      final cfg = document.nodeAtPath(['cfg'])!;
      expect(cfg.hasNestedJson, isFalse);
      expect(cfg.isCollection, isFalse);
      expect(document.parseNestedJsonStrings, isFalse);
    });

    test('invalid JSON and scalars stay plain', () {
      final document = JsonDocument.parse({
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
      final document = JsonDocument.parse(
        {'cfg': '{"a": 1}'},
        parseNestedJsonStrings: true,
        nestedJsonStringMaxLength: 4,
      );
      expect(document.nodeAtPath(['cfg'])!.hasNestedJson, isFalse);
    });

    test('nested strings inside nested strings expand recursively', () {
      final document = JsonDocument.parse({
        's': '{"x": "[1, 2]"}',
      }, parseNestedJsonStrings: true);
      expect(document.nodeAtPath(['s', 'x'])!.hasNestedJson, isTrue);
      expect(document.nodeAtPath(['s', 'x', 1])?.value, 2);
      expect(document.encode(), '{"s":"{\\"x\\":\\"[1,2]\\"}"}');
    });

    test('nested expansion shares depth and node budgets', () {
      expect(
        () => JsonDocument.parse(
          {'s': '{"a": {"b": 1}}'},
          maxDepth: 2,
          parseNestedJsonStrings: true,
        ),
        throwsFormatException,
      );
      expect(
        () => JsonDocument.parse(
          {'s': '[1,2,3,4,5]'},
          maxNodes: 4,
          parseNestedJsonStrings: true,
        ),
        throwsFormatException,
      );
    });

    test('toJson returns the string, not the decoded value', () {
      final document = JsonDocument.parse({
        'cfg': '{"a": 1}',
      }, parseNestedJsonStrings: true);
      expect(document.toJson(), {'cfg': '{"a":1}'});
    });
  });

  group('editing inside nested JSON', () {
    test('setValue inside a nested string re-encodes the string', () {
      final document = JsonDocument.parse({
        'cfg': '{"a": 1}',
      }, parseNestedJsonStrings: true);
      final a = document.nodeAtPath(['cfg', 'a'])!;
      final result = document.setValue(a.id, 42);
      expect(result.applied, isTrue);
      expect(result.document.encode(), '{"cfg":"{\\"a\\":42}"}');
      expect(result.document.parseNestedJsonStrings, isTrue);
    });

    test('rename and insert use the nested origin kind', () {
      final document = JsonDocument.parse({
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
      final arrayDoc = JsonDocument.parse({
        'arr': '[1, 2]',
      }, parseNestedJsonStrings: true);
      final arr = arrayDoc.nodeAtPath(['arr'])!;
      final appended = arrayDoc.insert(arr.id, 3);
      expect(appended.applied, isTrue);
      expect(appended.document.encode(), '{"arr":"[1,2,3]"}');
      expect(appended.document.nodeAtPath(['arr', 2])!.arrayIndex, 2);
    });

    test('inserted JSON strings expand when the option is on', () {
      final document = JsonDocument.parse({
        'cfg': '{"a": 1}',
      }, parseNestedJsonStrings: true);
      final cfg = document.nodeAtPath(['cfg'])!;
      final result = document.insert(cfg.id, '[7]', key: 'list');
      expect(result.applied, isTrue);
      expect(result.document.nodeAtPath(['cfg', 'list', 0])?.value, 7);
    });

    test('controller undo restores the nested string', () {
      final document = JsonDocumentController()
        ..load({'cfg': '{"a": 1}'}, parseNestedJsonStrings: true);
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

  testWidgets('nested strings render a JSON badge and expand', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final document = JsonDocumentController()
      ..load({'cfg': '{"a": 1}'}, parseNestedJsonStrings: true);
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
