import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_editor_date_time_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('round-trips supported date and time string shapes', () {
    for (final value in [
      '2024-02-29',
      '08:15',
      '08:15:30Z',
      '2024-02-29T08:15:30.001000+07:00',
      '2024-02-29 08:15-0500',
    ]) {
      final parsed = JsonEditorDateTime.tryParse(value)!;
      expect(parsed.format(parsed.date, parsed.time), value);
    }
  });

  test('rejects invalid and partial values', () {
    for (final value in [
      '2023-02-29',
      '2024-13-01',
      '24:00',
      '12:60',
      '12:00+24:00',
      '2024-12-01T',
      '2024-12-0108:00',
      '2024-12-01\n',
      'T08:00',
      '',
    ]) {
      expect(JsonEditorDateTime.tryParse(value), isNull, reason: value);
    }
  });

  testWidgets(
    'Tree picker cancels or stages a date change with offset intact',
    (tester) async {
      const initial = '2024-02-14T08:15:30.001000+07:00';
      const updated = '2024-02-15T08:15:30.001000+07:00';
      final document = JsonDocumentController()
        ..loadValue({'scheduled': initial});
      addTearDown(document.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: document,
              readOnly: false,
              options: const JsonTreeOptions(
                editorPresentation: JsonTreeEditorPresentation.inline,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final node = document.document.nodes.firstWhere((n) => n.key != null);
      await tester.tap(find.byKey(ValueKey(node.id)));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('jsonTreeEditDateTimePicker'));
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(document.nodeById(node.id)?.value, initial);

      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('jsonEditorDateTimePickerCalendar')),
          matching: find.text('15'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(updated), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('jsonEditorDateTimePickerApply')),
      );
      await tester.pumpAndSettle();
      expect(document.nodeById(node.id)?.value, initial);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(document.nodeById(node.id)?.value, updated);
      document.undo();
      expect(document.nodeById(node.id)?.value, initial);
    },
  );
  testWidgets('Table context menu edits time and keeps its seconds and UTC', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue([
        {'start': '08:15:30Z'},
      ]);
    addTearDown(document.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonTable.controlled(document: document, readOnly: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tapAt(
      tester.getCenter(find.textContaining('08:15:30Z')),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pick date or time'));
    await tester.pumpAndSettle();
    final hour = find.byKey(const ValueKey('jsonEditorDateTimePickerHour'));
    final minute = find.byKey(const ValueKey('jsonEditorDateTimePickerMinute'));
    final increaseHour = find.byTooltip('Increase hour');
    final decreaseHour = find.byTooltip('Decrease hour');
    final increaseMinute = find.byTooltip('Increase minute');
    final decreaseMinute = find.byTooltip('Decrease minute');

    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    for (final (field, up, down) in [
      (hour, increaseHour, decreaseHour),
      (minute, increaseMinute, decreaseMinute),
    ]) {
      final fieldRect = tester.getRect(field);
      final upRect = tester.getRect(up);
      final downRect = tester.getRect(down);
      expect(upRect.top, greaterThan(fieldRect.top));
      expect(upRect.left, greaterThan(fieldRect.center.dx));
      expect(upRect.right, lessThan(fieldRect.right));
      expect(downRect.left, upRect.left);
      expect(downRect.right, upRect.right);
      expect(upRect.bottom, closeTo(fieldRect.center.dy, 0.01));
      expect(downRect.top, upRect.bottom);
      expect(downRect.bottom, lessThan(fieldRect.bottom));
      expect(upRect.height, closeTo(downRect.height, 0.01));
    }

    await tester.enterText(hour, '23');
    await tester.enterText(minute, '59');
    await tester.pumpAndSettle();
    await tester.tap(increaseHour);
    await tester.pumpAndSettle();
    await tester.tap(increaseMinute);
    await tester.pumpAndSettle();
    expect(find.text('00:00:30Z'), findsOneWidget);
    await tester.tap(decreaseHour);
    await tester.pumpAndSettle();
    await tester.tap(decreaseMinute);
    await tester.pumpAndSettle();
    expect(find.text('23:59:30Z'), findsOneWidget);

    await tester.enterText(hour, '08');
    await tester.enterText(minute, '44');
    await tester.pumpAndSettle();
    await tester.tap(increaseMinute);
    await tester.pumpAndSettle();
    expect(find.text('08:45:30Z'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('jsonEditorDateTimePickerApply')),
    );
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath([0, 'start'])?.value, '08:45:30Z');
  });

  testWidgets('Tree shows a calendar icon for date strings and opens picker', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue({'at': '2024-02-14', 'name': 'plain'});
    addTearDown(document.dispose);
    Future<void> pump({bool icons = true}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JsonTree.controlled(
              document: document,
              readOnly: false,
              options: JsonTreeOptions(showDateTimeIcons: icons),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump();
    final icon = find.byIcon(Icons.event_rounded);
    expect(icon, findsOneWidget);
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('jsonEditorDateTimePicker')), findsOne);

    await tester.tap(
      find.byKey(const ValueKey('jsonEditorDateTimePickerCancel')),
    );
    await tester.pumpAndSettle();
    await pump(icons: false);
    expect(find.byIcon(Icons.event_rounded), findsNothing);
  });

  testWidgets('time steppers sit in the fields and wrap around', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'at': '23:59'});
    addTearDown(document.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonTree.controlled(document: document, readOnly: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.event_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Increase hour'));
    await tester.tap(find.byTooltip('Increase minute'));
    await tester.pumpAndSettle();
    expect(find.text('00:00'), findsWidgets);
    await tester.tap(find.byTooltip('Decrease minute'));
    await tester.pumpAndSettle();
    expect(find.text('00:59'), findsWidgets);
  });
}
