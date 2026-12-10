// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 900, height: 700, child: child)),
  ),
);

Future<void> _useTallSurface(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('JsonTreeModeToggle', () {
    testWidgets('reports tapped mode', (tester) async {
      JsonTreeViewMode? changed;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) => JsonTreeModeToggle(
              viewMode: JsonTreeViewMode.tree,
              onChanged: (mode) => changed = mode,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Code'));
      expect(changed, JsonTreeViewMode.code);
      await tester.tap(find.text('Table'));
      expect(changed, JsonTreeViewMode.table);
    });
  });

  group('JsonTree viewMode integration', () {
    testWidgets('code mode swaps the tree for the code view', (tester) async {
      await _useTallSurface(tester);
      await tester.pumpWidget(
        _wrap(JsonTree(data: {'name': 'Ada'}, viewMode: JsonTreeViewMode.code)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeCodeView), findsOneWidget);
      expect(find.byType(JsonTreeTableView), findsNothing);
    });

    testWidgets('table mode swaps in the table view', (tester) async {
      await _useTallSurface(tester);
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: [
              {'id': 1},
            ],
            viewMode: JsonTreeViewMode.table,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeTableView), findsOneWidget);
      expect(find.text('id'), findsWidgets);
    });
  });

  group('JsonTreeCodeView', () {
    Future<JsonTreeController> pumpCode(
      WidgetTester tester,
      Object? data, {
      bool readOnly = false,
    }) async {
      await _useTallSurface(tester);
      final controller = JsonTreeController()..load(data);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTreeCodeView(controller: controller, readOnly: readOnly)),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('renders highlighted pretty JSON', (tester) async {
      await pumpCode(tester, {
        'name': 'Ada',
        'age': 36,
        'admin': true,
        'tags': ['x'],
      });
      final text = tester
          .widgetList<Text>(find.byType(Text))
          .where((w) => w.textSpan != null)
          .map((w) => w.textSpan!.toPlainText())
          .join('\n');
      expect(text, contains('"name": "Ada"'));
      expect(text, contains('"age": 36'));
      expect(text, contains('"tags": [\n    "x"\n  ]'));
    });

    testWidgets('applying edited text is one undoable step', (tester) async {
      final controller = await pumpCode(tester, {'name': 'Ada'});

      await tester.tap(find.text('Edit text'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeCodeViewField')),
        '{"name": "Bob", "age": 37}',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath(['name'])!.value, 'Bob');
      expect(controller.document.nodeAtPath(['age'])!.value, 37);
      expect(controller.undoCount, 1);

      expect(controller.undo(), isTrue);
      expect(controller.document.nodeAtPath(['name'])!.value, 'Ada');
    });

    testWidgets('invalid JSON reports an error and changes nothing', (
      tester,
    ) async {
      final controller = await pumpCode(tester, {'name': 'Ada'});
      await tester.tap(find.text('Edit text'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeCodeViewField')),
        '{oops',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('jsonTreeCodeViewError')),
        findsOneWidget,
      );
      expect(controller.document.nodeAtPath(['name'])!.value, 'Ada');
      expect(controller.undoCount, 0);
    });

    testWidgets('format and minify reformat the draft', (tester) async {
      await pumpCode(tester, {'a': 1});
      await tester.tap(find.text('Edit text'));
      await tester.pumpAndSettle();
      final fieldFinder = find.byKey(const ValueKey('jsonTreeCodeViewField'));

      await tester.enterText(fieldFinder, '{"a":1,"b":[1,2]}');
      await tester.tap(find.text('Format'));
      await tester.pumpAndSettle();
      var field = tester.widget<TextField>(fieldFinder);
      expect(field.controller!.text, contains('\n'));

      await tester.tap(find.text('Minify'));
      await tester.pumpAndSettle();
      field = tester.widget<TextField>(fieldFinder);
      expect(field.controller!.text.contains('\n'), isFalse);
    });

    testWidgets('large documents render code view without hanging', (
      tester,
    ) async {
      // Regression: one giant highlighted paragraph never finished layout.
      final controller = JsonTreeController()
        ..load([
          for (var i = 0; i < 2500; i++)
            {
              'id': i,
              'label': 'Item #$i',
              'data': {'value': i * 100, 'flag': i.isEven},
            },
        ]);
      addTearDown(controller.dispose);
      expect(controller.document.length, greaterThan(20000));
      final watch = Stopwatch()..start();
      await tester.pumpWidget(_wrap(JsonTreeCodeView(controller: controller)));
      await tester.pump();
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      expect(
        find.byKey(const ValueKey('jsonTreeCodeViewList')),
        findsOneWidget,
      );
      expect(find.textContaining('Item #0'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('read-only code view hides editing', (tester) async {
      await pumpCode(tester, {'a': 1}, readOnly: true);
      expect(find.text('Edit text'), findsNothing);
      expect(
        find.byKey(const ValueKey('jsonTreeCodeViewList')),
        findsOneWidget,
      );
    });
  });

  group('JsonTreeTableView', () {
    Future<JsonTreeController> pumpTable(
      WidgetTester tester,
      Object? data, {
      bool readOnly = false,
      bool flattenNested = true,
    }) async {
      await _useTallSurface(tester);
      final controller = JsonTreeController()..load(data);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTreeTableView(
            controller: controller,
            readOnly: readOnly,
            flattenNested: flattenNested,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    Future<TestGesture> hoverRow(WidgetTester tester, Finder finder) async {
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(finder));
      await tester.pump();
      return gesture;
    }

    final records = [
      {'id': 2, 'name': 'b'},
      {'id': 1, 'name': 'a', 'extra': true},
    ];

    testWidgets('shows union columns and collection summaries', (tester) async {
      await pumpTable(tester, [
        ...records,
        {
          'id': 3,
          'meta': {'x': 1},
        },
      ]);
      expect(find.text('id'), findsOneWidget);
      expect(find.text('name'), findsOneWidget);
      expect(find.text('extra'), findsOneWidget);
      // Nested objects flatten into dotted leaf columns.
      expect(find.text('meta.x'), findsOneWidget);
      expect(find.text('meta'), findsNothing);
      expect(find.textContaining('1 property'), findsNothing);
      expect(find.text('b'), findsOneWidget);
      expect(find.text('#'), findsOneWidget);
    });

    testWidgets('flattenNested false keeps collection summaries', (
      tester,
    ) async {
      await pumpTable(tester, [
        {
          'id': 3,
          'meta': {'x': 1},
        },
      ], flattenNested: false);
      expect(find.text('meta'), findsOneWidget);
      expect(find.text('meta.x'), findsNothing);
      expect(find.textContaining('1 property'), findsOneWidget);
    });

    testWidgets('deep objects and arrays flatten into leaf columns', (
      tester,
    ) async {
      await pumpTable(tester, [
        {
          'id': 1,
          'address': {
            'city': 'X',
            'geo': {'lat': 1.5},
          },
          'tags': ['a', 'b'],
        },
      ]);
      expect(find.text('address.city'), findsOneWidget);
      expect(find.text('address.geo.lat'), findsOneWidget);
      expect(find.text('tags[0]'), findsOneWidget);
      expect(find.text('tags[1]'), findsOneWidget);
      expect(find.text('X'), findsOneWidget);
      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
    });

    testWidgets('editing a flattened leaf edits the nested node', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {
          'id': 1,
          'address': {'city': 'X'},
        },
      ]);
      await tester.tap(find.text('X'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        'Y',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        controller.document.nodeAtPath([0, 'address', 'city'])!.value,
        'Y',
      );
      expect(controller.undoCount, 1);
    });

    testWidgets('inserting a missing flattened cell creates intermediates', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {'id': 1},
        {
          'id': 2,
          'address': {'city': 'X'},
        },
      ]);
      final header = tester.getRect(find.text('address.city'));
      final insertPoint = Offset(header.center.dx, header.bottom + 18);
      await tester.tapAt(insertPoint);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        'Paris',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        controller.document.nodeAtPath([0, 'address', 'city'])!.value,
        'Paris',
      );
      expect(controller.undoCount, 1);
    });

    testWidgets('header tap sorts rows, second tap reverses', (tester) async {
      await pumpTable(tester, records);
      // Ascending by id: row with id 1 (name a) first.
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final firstNameY = tester.getCenter(find.text('a')).dy;
      final secondNameY = tester.getCenter(find.text('b')).dy;
      expect(firstNameY, lessThan(secondNameY));

      // Descending: b first.
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('b')).dy,
        lessThan(tester.getCenter(find.text('a')).dy),
      );
    });

    testWidgets('cell tap edits existing primitive values', (tester) async {
      final controller = await pumpTable(tester, records);
      // First '2' in tree order is the first row's id cell (its index cell
      // shows '1'); the second row's index cell also reads '2'.
      await tester.tap(find.text('2').first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        '42',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath([0, 'id'])!.value, 42);
      expect(controller.undoCount, 1);
    });

    testWidgets('tapping a missing cell inserts the key', (tester) async {
      final controller = await pumpTable(tester, records);
      // Extra column header x, first data row y (id=2 row has no extra).
      final extraHeader = tester.getRect(find.text('extra'));
      final insertPoint = Offset(
        extraHeader.center.dx,
        extraHeader.bottom + 18,
      );
      await tester.tapAt(insertPoint);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        'true',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath([0, 'extra'])!.value, isTrue);
    });

    testWidgets('sorting does not shift the header text', (tester) async {
      await pumpTable(tester, records);
      final before = tester.getRect(find.text('id'));
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final afterAsc = tester.getRect(find.text('id'));
      expect(afterAsc.left, before.left);
      expect(afterAsc.width, before.width);

      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final afterDesc = tester.getRect(find.text('id'));
      expect(afterDesc.left, before.left);
      expect(afterDesc.width, before.width);
    });

    testWidgets('hover row actions overlay without shifting cells', (
      tester,
    ) async {
      await pumpTable(tester, records, readOnly: true);
      expect(find.byIcon(Icons.copy_rounded), findsNothing);
      final before = tester.getCenter(find.text('b'));
      await hoverRow(tester, find.text('b'));
      // Read-only rows show the tree copy bar on hover.
      expect(find.byIcon(Icons.copy_rounded), findsWidgets);
      expect(find.byIcon(Icons.link_rounded), findsWidgets);
      // The overlay never moves the underlying cell.
      expect(tester.getCenter(find.text('b')), before);
    });

    testWidgets('row more menu duplicates and removes the row', (tester) async {
      final controller = await pumpTable(tester, records);
      final gesture = await hoverRow(tester, find.text('b'));
      await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('Copy JSON'), findsOneWidget);
      expect(find.text('Duplicate'), findsOneWidget);
      await tester.tap(find.text('Duplicate'));
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 3);
      expect(controller.document.nodeAtPath([1, 'name'])!.value, 'b');

      // Re-hover the (new) second row and remove it via the menu.
      await gesture.moveTo(Offset.zero);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.text('b').first));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 2);
      expect(controller.undoCount, 2);
    });

    testWidgets('row insert action adds a row after the hovered row', (
      tester,
    ) async {
      final controller = await pumpTable(tester, records);
      await hoverRow(tester, find.text('b'));
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 3);
      expect(controller.document.nodeAtPath([1])!.isObject, isTrue);
      expect(controller.document.nodeAtPath([1])!.childCount, 0);
    });

    testWidgets('non-array-of-objects shows unavailable message', (
      tester,
    ) async {
      await pumpTable(tester, {'a': 1});
      expect(
        find.byKey(const ValueKey('jsonTreeTableUnavailable')),
        findsOneWidget,
      );
      expect(
        find.text('Table view needs an array of objects.'),
        findsOneWidget,
      );
    });

    testWidgets('read-only table cells are not editable', (tester) async {
      await pumpTable(tester, records, readOnly: true);
      await tester.tap(find.text('2').first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsNothing,
      );
    });
  });
}
