import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {TextDirection textDirection = TextDirection.ltr}) =>
    MaterialApp(
      home: Directionality(
        textDirection: textDirection,
        child: Scaffold(body: child),
      ),
    );

void _mockClipboard(List<String> writes) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      writes.add(call.arguments['text'] as String);
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('copy path formats', () {
    testWidgets('context menu lists every format and copies the chosen one', (
      tester,
    ) async {
      final writes = <String>[];
      final paths = <String>[];
      _mockClipboard(writes);
      final controller = JsonTreeController()
        ..load({
          'a': {'b': 1},
        });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            controller: controller,
            copyPathFormats: const [
              JsonTreePathFormat.jsonPath,
              JsonTreePathFormat.javaScript,
              JsonTreePathFormat.jq,
            ],
            onPathCopied: paths.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.textContaining('b :'));
      await tester.pumpAndSettle();
      expect(find.text('Copy JSON Path'), findsOneWidget);
      expect(find.text('Copy path (JSONPath)'), findsNothing);
      await tester.tap(find.text('Copy JSON Path'));
      await tester.pumpAndSettle();
      expect(find.text('Copy path (JSONPath)'), findsOneWidget);
      expect(find.text('Copy path (JavaScript)'), findsOneWidget);
      expect(find.text('Copy path (jq)'), findsOneWidget);

      await tester.tap(find.text('Copy path (JavaScript)'));
      await tester.pumpAndSettle();
      expect(writes, ['data.a.b']);
      expect(paths, ['data.a.b']);

      await tester.longPress(find.textContaining('b :'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy JSON Path'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy path (jq)'));
      await tester.pumpAndSettle();
      expect(writes, ['data.a.b', '.a.b']);
      expect(paths, ['data.a.b', '.a.b']);
    });

    testWidgets('a single format keeps the plain Copy JSON Path item', (
      tester,
    ) async {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTree.controlled(controller: controller)),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();
      expect(find.text('Copy JSON Path'), findsOneWidget);
      expect(find.text('Copy path (JSONPath)'), findsNothing);
    });

    testWidgets('row action and footer copy the first format', (tester) async {
      final writes = <String>[];
      final paths = <String>[];
      _mockClipboard(writes);
      final controller = JsonTreeController()
        ..load({
          'a': {'b': 1},
        });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            controller: controller,
            showFooter: true,
            copyPathFormats: const [
              JsonTreePathFormat.jq,
              JsonTreePathFormat.jsonPath,
            ],
            onPathCopied: paths.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('b :'));
      await tester.pumpAndSettle();

      // The row action is rendered before the footer in the widget tree.
      await tester.tap(find.byTooltip('Copy JSON Path').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copy JSON Path').last);
      await tester.pumpAndSettle();
      // Let the footer's copy confirmation timer expire.
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pumpAndSettle();

      expect(writes, ['.a.b', '.a.b']);
      expect(paths, ['.a.b', '.a.b']);
    });

    testWidgets('multiple formats and depth actions still render in RTL', (
      tester,
    ) async {
      final writes = <String>[];
      _mockClipboard(writes);
      final controller = JsonTreeController()
        ..load({
          'مفتاح': {'b': 1},
        });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            controller: controller,
            showFooter: true,
            copyPathFormats: const [
              JsonTreePathFormat.javaScript,
              JsonTreePathFormat.jq,
            ],
          ),
          textDirection: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.longPress(find.textContaining('b :'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy JSON Path'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy path (JavaScript)'));
      await tester.pumpAndSettle();
      expect(writes, ['data["مفتاح"].b']);
      expect(tester.takeException(), isNull);
    });
  });

  group('expand and collapse to depth', () {
    testWidgets('expand all and collapse all work and hide when not '
        'applicable', (tester) async {
      final controller = JsonTreeController()
        ..load({
          'a': {
            'b': {'c': 1},
          },
        });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTree.controlled(controller: controller)),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.textContaining('a :'));
      await tester.pumpAndSettle();
      expect(find.text('Expand all'), findsNothing);
      expect(find.text('Collapse all'), findsOneWidget);

      await tester.tap(find.text('Collapse all'));
      await tester.pumpAndSettle();
      expect(controller.areAllCollapsed, isTrue);

      // The root collapsed into a summary row, so target that summary.
      await tester.longPress(find.textContaining('1 property').first);
      await tester.pumpAndSettle();
      expect(find.text('Expand all'), findsOneWidget);
      expect(find.text('Collapse all'), findsNothing);

      await tester.tap(find.text('Expand all'));
      await tester.pumpAndSettle();
      expect(controller.areAllExpanded, isTrue);
      expect(find.textContaining('c :'), findsOneWidget);
    });

    testWidgets('collapse to this level keeps the row visible', (tester) async {
      final controller = JsonTreeController()
        ..load({
          'a': {
            'b': {'c': 1},
          },
        });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTree.controlled(controller: controller)),
      );
      await tester.pumpAndSettle();

      final b = controller.document.nodes.firstWhere((node) => node.key == 'b');
      await tester.longPress(find.textContaining('b :'));
      await tester.pumpAndSettle();
      expect(find.text('Collapse to this level'), findsOneWidget);

      await tester.tap(find.text('Collapse to this level'));
      await tester.pumpAndSettle();
      expect(controller.isExpanded(b), isFalse);
      expect(controller.visibleIndexOf(b), greaterThanOrEqualTo(0));
      expect(find.textContaining('c :'), findsNothing);

      // The root row has no depth to collapse to.
      await tester.longPress(find.text('{').first);
      await tester.pumpAndSettle();
      expect(find.text('Collapse to this level'), findsNothing);
    });

    testWidgets('closing-bracket rows omit the depth actions', (tester) async {
      final controller = JsonTreeController()..load({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTree.controlled(controller: controller)),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.text('}').first);
      await tester.pumpAndSettle();
      expect(find.text('Expand all'), findsNothing);
      expect(find.text('Collapse all'), findsNothing);
      expect(find.text('Collapse to this level'), findsNothing);
    });

    testWidgets('asterisk expands the focused collection subtree', (
      tester,
    ) async {
      final controller = JsonTreeController()
        ..load({
          'a': {
            'b': {'c': 1},
          },
        });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTree.controlled(controller: controller)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      final a = controller.document.nodes.firstWhere((node) => node.key == 'a');
      final b = controller.document.nodes.firstWhere((node) => node.key == 'b');
      // Collapse the whole subtree; the tapped row keeps keyboard focus.
      controller.collapseSubtree(a);
      await tester.pumpAndSettle();
      expect(controller.isExpanded(a), isFalse);
      expect(controller.isExpanded(b), isFalse);

      await tester.sendKeyEvent(
        LogicalKeyboardKey.asterisk,
        physicalKey: PhysicalKeyboardKey.digit8,
      );
      await tester.pumpAndSettle();

      expect(controller.isExpanded(a), isTrue);
      expect(controller.isExpanded(b), isTrue);
      expect(find.textContaining('c :'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
