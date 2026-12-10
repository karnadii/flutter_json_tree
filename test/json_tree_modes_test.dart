// ignore_for_file: prefer_const_constructors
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
    }) async {
      await _useTallSurface(tester);
      final controller = JsonTreeController()..load(data);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTreeTableView(controller: controller, readOnly: readOnly)),
      );
      await tester.pumpAndSettle();
      return controller;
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
      expect(find.text('meta'), findsOneWidget);
      expect(find.textContaining('1 property'), findsWidgets);
      expect(find.text('b'), findsOneWidget);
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
      await tester.tap(find.text('2'));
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
      await tester.tap(find.text('2'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsNothing,
      );
    });
  });
}
