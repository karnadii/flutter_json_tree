import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _users =
    '[{"id": 1, "name": "Cy", "zip": "10", "address": {"city": "Oslo"}},'
    '{"id": 2, "name": "Al", "zip": "20", "address": {"city": "Bern"}},'
    '{"id": 10, "name": "Bo", "zip": "30", "address": {"city": "Oslo"}}]';

void main() {
  Future<JsonDocumentController> pump(
    WidgetTester tester,
    Widget Function(JsonDocumentController document) build, {
    String source = _users,
    Size size = const Size(1600, 900),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final document = JsonDocumentController()..load(source);
    addTearDown(document.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.linux),
        home: Scaffold(body: build(document)),
      ),
    );
    await tester.pumpAndSettle();
    return document;
  }

  Widget table(JsonDocumentController document) =>
      JsonTable.controlled(document: document, readOnly: false);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, Finder menu, String choice) async {
    await tap(tester, menu);
    await tester.tap(find.widgetWithText(MenuItemButton, choice));
    await tester.pumpAndSettle();
  }

  final apply = find.byKey(const ValueKey('jsonTransformApply'));
  final sortBy = find.byKey(const ValueKey('jsonTransformSortBy'));
  final dialog = find.byType(Dialog);
  Finder inDialog(Finder finder) =>
      find.descendant(of: dialog, matching: finder);
  final values = find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.hintText == 'Value',
  );
  String count(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('jsonTransformCount')))
      .data!;

  testWidgets('filters with conditions, showing the result first', (
    tester,
  ) async {
    final document = await pump(tester, table);
    await tap(tester, find.text('Transform'));
    expect(count(tester), '3 of 3 items');
    await tap(tester, find.text('Add condition'));
    await tester.enterText(values.first, '1');
    await tester.pumpAndSettle();
    expect(count(tester), '1 of 3 items');
    await pick(tester, find.text('='), '>');
    expect(count(tester), '2 of 3 items');
    expect(document.canUndo, isFalse);

    // A second condition narrows it further. Text of digits stays text.
    await tap(tester, find.text('Add condition'));
    await pick(tester, find.byTooltip('Filter: name'), 'zip');
    await tester.enterText(values.at(1), '30');
    await tester.pumpAndSettle();
    expect(count(tester), '1 of 3 items');
    await tap(tester, apply);
    expect(document.document.queryJsonPath(r'$[*].id').single.value, 10);
    document.undo();
    expect(document.document.root!.childCount, 3);
    await tester.pumpAndSettle();
  });

  testWidgets('contains, exists, is missing, and removing a condition', (
    tester,
  ) async {
    await pump(tester, table, source: '[{"a": "x.y"}, {"a": "xzy"}, {"b": 1}]');
    await tap(tester, find.text('Transform'));
    await tap(tester, find.text('Add condition'));
    await pick(tester, find.text('='), 'contains');
    await tester.enterText(values, 'x.');
    await tester.pumpAndSettle();
    expect(count(tester), '1 of 3 items');
    await pick(tester, find.text('contains'), 'exists');
    expect(count(tester), '2 of 3 items');
    expect(values, findsNothing);
    await pick(tester, find.text('exists'), 'is missing');
    expect(count(tester), '1 of 3 items');
    await tap(tester, find.byTooltip('Remove condition'));
    expect(count(tester), '3 of 3 items');
  });

  testWidgets('sorts by a nested field and keeps chosen fields', (
    tester,
  ) async {
    final document = await pump(tester, table);
    await tap(tester, find.text('Transform'));
    await pick(tester, sortBy, 'address.city');
    await tap(tester, find.byKey(const ValueKey('jsonTransformDirection')));
    for (final field in ['id', 'zip', 'address']) {
      await tap(tester, inDialog(find.text(field)));
    }
    await tap(tester, inDialog(find.text('city')));
    await tap(tester, apply);
    expect(
      document.encode(),
      '[{"name":"Cy","city":"Oslo"},{"name":"Bo","city":"Oslo"},'
      '{"name":"Al","city":"Bern"}]',
    );
    expect(document.undoCount, 1);
    await tester.pumpAndSettle();
  });

  testWidgets('one field can become a plain list', (tester) async {
    final document = await pump(tester, table);
    await tap(tester, find.text('Transform'));
    await tap(tester, inDialog(find.text('All fields')));
    await tap(tester, inDialog(find.text('name')));
    await tap(tester, find.byKey(const ValueKey('jsonTransformValuesOnly')));
    await tap(tester, apply);
    expect(document.encode(), '["Cy","Al","Bo"]');
    await tester.pumpAndSettle();
  });

  testWidgets('the filter can be written as JSONPath', (tester) async {
    final document = await pump(tester, table);
    await tap(tester, find.text('Transform'));
    await tap(tester, find.text('Add condition'));
    await tester.enterText(values, '2');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Edit as JSONPath'));
    final field = find.byKey(const ValueKey('jsonTransformFilter'));
    expect(tester.widget<TextField>(field).controller!.text, '@.id == 2');

    await tester.enterText(field, '@.id = 2');
    await tester.pumpAndSettle();
    expect(find.textContaining('Use "=="'), findsOne);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(dialog, findsOne, reason: 'a wrong filter is not applied');

    await tester.enterText(field, "@.address.city == 'Oslo' && @.id > 1");
    await tester.pumpAndSettle();
    expect(count(tester), '1 of 3 items');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(document.document.root!.childCount, 1);
  });

  testWidgets('cancel changes nothing', (tester) async {
    final document = await pump(tester, table);
    await tap(tester, find.text('Transform'));
    await pick(tester, sortBy, 'name');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(document.canUndo, isFalse);
  });

  testWidgets('Tree transforms the array around the focused row', (
    tester,
  ) async {
    final document = await pump(
      tester,
      (document) => JsonTree.controlled(document: document, readOnly: false),
      source: '{"title": "x", "list": [3, 1, 2]}',
    );
    await tester.tap(find.textContaining('3', findRichText: true).first);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Transform'));
    // Plain values have no fields to choose from.
    expect(find.text('Fields'), findsNothing);
    await pick(tester, sortBy, 'Item');
    await tap(tester, apply);
    expect(document.encode(), '{"title":"x","list":[1,2,3]}');
    await tester.pumpAndSettle();
  });

  testWidgets('needs permission to change the value', (tester) async {
    for (final denied in [JsonEditAction.transform, JsonEditAction.editValue]) {
      await pump(
        tester,
        (document) => JsonTable.controlled(
          key: ValueKey(denied),
          document: document,
          readOnly: false,
          canEdit: (node, action) => action != denied,
        ),
      );
      await tap(tester, find.text('Transform'));
      expect(dialog, findsNothing);
    }
    await pump(tester, (document) => JsonTable.controlled(document: document));
    expect(find.text('Transform'), findsNothing);
  });

  testWidgets('fits a phone', (tester) async {
    final document = await pump(tester, table, size: const Size(360, 640));
    await tap(tester, find.byTooltip('Transform'));
    expect(tester.takeException(), isNull);
    await pick(tester, sortBy, 'name');
    await tap(tester, apply);
    expect(document.document.nodeAtPath([0, 'name'])!.value, 'Al');
    await tester.pumpAndSettle();
  });

  testWidgets('large arrays show the first items', (tester) async {
    await pump(
      tester,
      table,
      source: '[${[for (var i = 0; i < 3000; i++) '{"i": $i}'].join(',')}]',
    );
    await tap(tester, find.text('Transform'));
    expect(count(tester), '3000 of 3000 items, showing the first 100');
    await tap(tester, find.text('Add condition'));
    await tester.enterText(values, '7');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(count(tester), '1 of 3000 items');
  });
}
