import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_row.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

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

Future<TestGesture> _hover(WidgetTester tester, Finder finder) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: Offset.zero);
  addTearDown(gesture.removePointer);
  await tester.pump();
  await gesture.moveTo(tester.getCenter(finder));
  return gesture;
}

Future<void> _openFullValueDialog(WidgetTester tester, Finder row) async {
  await tester.longPress(row);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Show full value'));
  await tester.pumpAndSettle();
}

JsonTreeRow _rowFor(WidgetTester tester, int nodeIndex) {
  return tester
      .widgetList<JsonTreeRow>(find.byType(JsonTreeRow))
      .firstWhere((row) => !row.isSticky && row.node.id.index == nodeIndex);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'tooltip appears only for truncated values after the hover delay',
    (tester) async {
      tester.view.physicalSize = const Size(500, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final longValue = 'abcdefghij' * 20;
      final capped = 'z' * 2500;
      await tester.pumpWidget(
        _wrap(
          JsonTree(data: {'long': longValue, 'short': 'ok', 'capped': capped}),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await _hover(tester, find.textContaining('long').first);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text(longValue), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text(longValue), findsOneWidget);

      await gesture.moveTo(tester.getCenter(find.textContaining('short')));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.text('ok'), findsNothing);

      await gesture.moveTo(tester.getCenter(find.textContaining('capped')));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.text('${capped.substring(0, 2000)}…'), findsOneWidget);
    },
  );

  testWidgets('scroll mode only shows the tooltip when capped by maxRowWidth', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final longValue = 'abcdefghij' * 20;

    Widget build(double maxRowWidth) => _wrap(
      JsonTree(
        data: {'long': longValue},
        options: JsonTreeOptions(
          valueOverflow: JsonTreeValueOverflow.scroll,
          maxRowWidth: maxRowWidth,
        ),
      ),
    );

    await tester.pumpWidget(build(20000));
    await tester.pumpAndSettle();
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.textContaining('long').first));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text(longValue), findsNothing);

    await gesture.moveTo(Offset.zero);
    await tester.pumpWidget(build(200));
    await tester.pumpAndSettle();
    await gesture.moveTo(tester.getCenter(find.textContaining('long').first));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.text(longValue), findsOneWidget);
  });

  testWidgets('show full value menu item only appears for primitive rows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(
        const JsonTree(
          data: {
            'collection': {'a': 1},
            'primitive': 'x',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('collection'));
    await tester.pumpAndSettle();
    expect(find.text('Show full value'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('primitive'));
    await tester.pumpAndSettle();
    expect(find.text('Show full value'), findsOneWidget);
  });

  testWidgets('dialog shows the value, copies it, closes and restores focus', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final writes = <String>[];
    _mockClipboard(writes);
    final value = 'v' * 300;
    await tester.pumpWidget(_wrap(JsonTree(data: {'key': value})));
    await tester.pumpAndSettle();

    await _openFullValueDialog(tester, find.textContaining('key'));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text(value), findsOneWidget);

    await tester.tap(find.text('Copy Value'));
    await tester.pumpAndSettle();
    expect(writes, [value]);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(_rowFor(tester, 1).focusNode!.hasFocus, isTrue);
  });

  testWidgets('Escape closes the dialog', (tester) async {
    tester.view.physicalSize = const Size(500, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(const JsonTree(data: {'key': 'value'})));
    await tester.pumpAndSettle();

    await _openFullValueDialog(tester, find.textContaining('key'));
    expect(find.byType(Dialog), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('fullValueBuilder replaces the dialog content', (tester) async {
    tester.view.physicalSize = const Size(500, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(
        JsonTree(
          data: {'key': 'custom'},
          options: JsonTreeOptions(
            fullValueBuilder: (context, details) => Column(
              children: [
                Text('CUSTOM ${details.valueText}'),
                TextButton(onPressed: details.close, child: const Text('DONE')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _openFullValueDialog(tester, find.textContaining('key'));
    expect(find.text('CUSTOM custom'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    await tester.tap(find.text('DONE'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('huge values preview a prefix but copy everything', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final writes = <String>[];
    _mockClipboard(writes);
    final huge = 'x' * 120000;
    await tester.pumpWidget(_wrap(JsonTree(data: {'huge': huge})));
    await tester.pumpAndSettle();

    await _openFullValueDialog(tester, find.textContaining('huge'));
    final preview = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(preview.data!.length, kMaxFullValuePreviewChars);
    expect(find.textContaining('Showing the first'), findsOneWidget);

    await tester.tap(find.text('Copy Value'));
    await tester.pumpAndSettle();
    expect(writes.single.length, huge.length);
  });
}
