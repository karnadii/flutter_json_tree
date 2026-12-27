import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late JsonDocumentController document;

  JsonDocumentController load(Object? value) {
    document = JsonDocumentController()..loadValue(value);
    addTearDown(document.dispose);
    return document;
  }

  Future<void> show(WidgetTester tester, Widget pane, {double width = 1000}) {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(MaterialApp(home: Scaffold(body: pane)));
  }

  JsonDurationFormat? byKey(JsonNode node) =>
      JsonDurationFormat.ofKey(node.key);

  Future<void> showTree(
    WidgetTester tester, {
    bool readOnly = false,
    JsonTreeOptions? options,
    double width = 1000,
  }) => show(
    tester,
    JsonTree.controlled(
      document: document,
      readOnly: readOnly,
      options: options ?? JsonTreeOptions(durationFormat: byKey),
    ),
    width: width,
  );

  Finder field(String unit) => find.byKey(ValueKey('jsonDurationPicker-$unit'));
  final result = find.byKey(const ValueKey('jsonDurationPickerResult'));
  final apply = find.byKey(const ValueKey('jsonDurationPickerApply'));
  final icons = find.byIcon(Icons.timer_outlined);
  String text(WidgetTester tester, Finder finder) =>
      tester.widget<Text>(finder).data!;
  String value(WidgetTester tester, String unit) =>
      tester.widget<TextField>(field(unit)).controller!.text;

  testWidgets('durations have an icon, other values do not', (tester) async {
    load({
      'text': 'PT1H30M',
      'timeoutMs': 1500,
      'count': 1500,
      'name': 'Paris',
      'retryMs': 'x',
      'color': '#ff0000',
      'date': '2026-01-01',
    });
    await showTree(tester);
    expect(icons, findsNWidgets(2));
    await showTree(tester, options: const JsonTreeOptions());
    expect(icons, findsOneWidget);
    await showTree(
      tester,
      options: JsonTreeOptions(durationFormat: byKey, showDateTimeIcons: false),
    );
    expect(icons, findsNothing);
  });

  testWidgets('read-only icons say how long it is', (tester) async {
    load({'timeoutMs': 5400000});
    await showTree(tester, readOnly: true);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(icons));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('1h 30m'), findsOneWidget);
    await tester.tap(icons, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(result, findsNothing);
  });

  testWidgets('writes numbers in the same unit', (tester) async {
    load({'timeoutMs': 5400000});
    await showTree(tester);
    await tester.tap(icons);
    await tester.pumpAndSettle();
    expect(value(tester, 'days'), '0');
    expect(value(tester, 'hours'), '1');
    expect(value(tester, 'minutes'), '30');
    expect(field('years'), findsNothing);
    expect(find.textContaining('Stored as: Milliseconds'), findsOneWidget);

    await tester.enterText(field('seconds'), '1.5');
    await tester.pump();
    expect(text(tester, result), '5401500');
    await tester.tap(find.byTooltip('Increase Days'));
    await tester.tap(find.byTooltip('Decrease Hours'));
    await tester.tap(find.byTooltip('Decrease Hours'));
    await tester.pump();
    expect(value(tester, 'hours'), '0');
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(document.toJson(), {'timeoutMs': 88201500});
    document.undo();
    expect(document.toJson(), {'timeoutMs': 5400000});
  });

  testWidgets('writes text as ISO 8601', (tester) async {
    load({'every': 'P1M', 'wait': '-PT90M'});
    await showTree(tester);
    await tester.tap(icons.first);
    await tester.pumpAndSettle();
    expect(value(tester, 'months'), '1');
    await tester.enterText(field('days'), '2');
    await tester.enterText(field('seconds'), '0,250');
    await tester.pump();
    expect(text(tester, result), 'P1M2DT0.25S');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(document.toJson(), {'every': 'P1M2DT0.25S', 'wait': '-PT90M'});

    await tester.tap(icons.last);
    await tester.pumpAndSettle();
    await tester.tap(field('minutes'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(text(tester, result), '-PT91M');
    await tester.enterText(field('minutes'), '');
    await tester.pump();
    expect(text(tester, result), 'PT0S');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(result, findsNothing);
  });

  testWidgets('keeps the text when nothing changes', (tester) async {
    load(['P1W', 'PT060S']);
    await showTree(tester);
    for (final icon in [icons.first, icons.last]) {
      await tester.tap(icon);
      await tester.pumpAndSettle();
      await tester.tap(apply);
      await tester.pumpAndSettle();
    }
    expect(document.toJson(), ['P1W', 'PT060S']);
    expect(document.canUndo, isFalse);
  });

  testWidgets('says when a number would be too long', (tester) async {
    load({'days': 1});
    await showTree(tester);
    await tester.tap(icons);
    await tester.pumpAndSettle();
    await tester.enterText(field('days'), '999999999');
    await tester.pump();
    expect(text(tester, result), 'Too long for a number');
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(result, findsOneWidget);
    // Letters and a second point are refused.
    await tester.enterText(field('days'), 'x');
    await tester.enterText(field('seconds'), '1.2.3');
    await tester.pump();
    expect(value(tester, 'seconds'), isNot(contains('1.2.3')));
  });

  Future<void> rightClick(WidgetTester tester, Offset position) async {
    await tester.tapAt(
      position,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
  }

  for (final presentation in JsonTreeEditorPresentation.values) {
    testWidgets('the menu and the ${presentation.name} editor have it', (
      tester,
    ) async {
      load({'ttlSeconds': 90, 'text': 'PT5M'});
      await showTree(
        tester,
        options: JsonTreeOptions(
          durationFormat: byKey,
          editorPresentation: presentation,
        ),
      );
      await rightClick(
        tester,
        tester.getCenter(icons.first) + const Offset(16, 0),
      );
      await tester.tap(find.text('Pick duration'));
      await tester.pumpAndSettle();
      expect(value(tester, 'minutes'), '1');
      await tester.enterText(field('minutes'), '2');
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(document.toJson(), {'ttlSeconds': 150, 'text': 'PT5M'});

      final node = document.document.nodeAtPath(['ttlSeconds'])!;
      await tester.tap(find.byKey(ValueKey(node.id)));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final inline = find.byKey(const ValueKey('jsonTreeEditDurationPicker'));
      final modal = find.byKey(
        const ValueKey('jsonTreeNodeEditorDurationButton'),
      );
      final isInline = tester.any(inline);
      await tester.tap(isInline ? inline : modal);
      await tester.pumpAndSettle();
      expect(value(tester, 'seconds'), '30');
      await tester.enterText(field('seconds'), '0');
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(find.text('120'), findsOneWidget);
      if (isInline) {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      } else {
        await tester.tap(find.text('Save'));
      }
      await tester.pumpAndSettle();
      expect(document.toJson(), {'ttlSeconds': 120, 'text': 'PT5M'});
    });
  }

  testWidgets('Table has it in cells, the editor, and the menu', (
    tester,
  ) async {
    load([
      {'delayMs': 1000, 'wait': 'PT1M'},
    ]);
    await show(
      tester,
      JsonTable.controlled(
        document: document,
        readOnly: false,
        options: JsonTableOptions(durationFormat: byKey),
      ),
    );
    expect(icons, findsNWidgets(2));
    await tester.tap(icons.first);
    await tester.pumpAndSettle();
    await tester.enterText(field('seconds'), '2');
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(document.toJson(), [
      {'delayMs': 2000, 'wait': 'PT1M'},
    ]);

    await rightClick(tester, tester.getCenter(find.textContaining('PT1M')));
    await tester.tap(find.text('Pick duration'));
    await tester.pumpAndSettle();
    await tester.enterText(field('hours'), '1');
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(document.toJson(), [
      {'delayMs': 2000, 'wait': 'PT1H1M'},
    ]);

    await rightClick(tester, tester.getCenter(find.textContaining('2000')));
    await tester.tap(find.text('Edit value'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('jsonTableEditDurationPicker')));
    await tester.pumpAndSettle();
    await tester.enterText(field('seconds'), '3');
    await tester.tap(apply);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(document.toJson(), [
      {'delayMs': 3000, 'wait': 'PT1H1M'},
    ]);
  });

  testWidgets('fits a small screen', (tester) async {
    load(['P1Y2M3DT4H5M6.789S']);
    await showTree(tester, width: 320);
    await tester.tap(icons);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(value(tester, 'seconds'), '6.789');
  });
}
