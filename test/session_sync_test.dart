import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 900, height: 600, child: child)),
);

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..load(data);

void main() {
  group('external session changes rebuild JsonTable', () {
    testWidgets('programmatic row selection shows checkboxes', (tester) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      final firstId = controller.document.nodeAtPath([0])!.id;
      Checkbox box() => tester.widget(
        find.byKey(ValueKey('jsonTableRowCheckbox-${firstId.index}')),
      );

      session.setSelectedRows([firstId]);
      await tester.pump();
      expect(box().value, isTrue);
      expect(find.text('1 selected'), findsOneWidget);

      session.clearRowSelection();
      await tester.pump();
      expect(box().value, isFalse);
      expect(find.text('1 selected'), findsNothing);
    });

    testWidgets('programmatic sort reorders rows', (tester) async {
      final controller = _controller([
        {'name': 'b'},
        {'name': 'a'},
        {'name': 'c'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      double yOf(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(yOf('b'), lessThan(yOf('a')));

      session.setSort(identity: '["name"]', ascending: true);
      await tester.pump();
      expect(yOf('a'), lessThan(yOf('b')));
      expect(yOf('b'), lessThan(yOf('c')));
    });

    testWidgets('programmatic target selection switches arrays', (
      tester,
    ) async {
      final controller = _controller({
        'x': [
          {'v': 1},
        ],
        'y': [
          {'v': 2},
          {'v': 3},
        ],
      });
      addTearDown(controller.dispose);
      final session = JsonTableSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('1'), findsWidgets);

      final yId = controller.document.nodeAtPath(['y'])!.id;
      session.selectTarget(
        id: yId,
        path: const ['y'],
        loadGeneration: controller.loadGeneration,
      );
      await tester.pump();
      expect(find.text('2'), findsWidgets);
      expect(find.text('3'), findsWidgets);
    });

    testWidgets('programmatic search visibility and query update UI', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);

      session.setSearchVisible(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);

      session.setSearchQuery('Ada');
      await tester.pump();
      expect(find.text('1 of 1'), findsOneWidget);
      expect(session.searchMatchCount, 1);
    });

    testWidgets('session listeners notified when matches change after edit', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession()..setSearchQuery('Ada');
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      expect(session.searchMatchCount, 1);

      var notifications = 0;
      session.addListener(() => notifications++);
      final nameId = controller.document.nodeAtPath([0, 'name'])!.id;
      expect(controller.setValue(nameId, 'Zed').applied, isTrue);
      await tester.pump();
      await tester.pump();

      expect(session.searchMatchCount, 0);
      expect(notifications, greaterThan(0));
    });

    testWidgets('swapping the session rebinds external updates', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(controller.dispose);
      final first = JsonTableSession();
      addTearDown(first.dispose);
      final second = JsonTableSession();
      addTearDown(second.dispose);

      Widget table(JsonTableSession session) => _wrap(
        JsonTable.controlled(
          document: controller,
          session: session,
          readOnly: true,
        ),
      );

      await tester.pumpWidget(table(first));
      await tester.pump();
      await tester.pumpWidget(table(second));
      await tester.pump();

      first.setSearchVisible(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);

      second.setSearchVisible(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);
    });
  });

  group('read-only toolbar history is unavailable', () {
    testWidgets('JsonCode details expose no undo in read-only mode', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      final aId = controller.document.nodeAtPath(['a'])!.id;
      expect(controller.setValue(aId, 2).applied, isTrue);
      JsonEditorToolbarDetails? captured;
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: true,
            toolbarBuilder: (context, details, defaultToolbar) {
              captured = details;
              return defaultToolbar;
            },
          ),
        ),
      );
      await tester.pump();
      expect(captured, isNotNull);
      expect(captured!.canUndo, isFalse);
      expect(captured!.canRedo, isFalse);
      captured!.undo();
      captured!.redo();
      await tester.pump();
      expect(controller.toJson(), {'a': 2});
    });

    testWidgets('JsonTable details expose no undo in read-only mode', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(controller.dispose);
      final nameId = controller.document.nodeAtPath([0, 'name'])!.id;
      expect(controller.setValue(nameId, 'Anna').applied, isTrue);
      JsonEditorToolbarDetails? captured;
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            toolbarBuilder: (context, details, defaultToolbar) {
              captured = details;
              return defaultToolbar;
            },
          ),
        ),
      );
      await tester.pump();
      expect(captured, isNotNull);
      expect(captured!.canUndo, isFalse);
      expect(captured!.canRedo, isFalse);
      captured!.undo();
      captured!.redo();
      await tester.pump();
      expect(controller.toJson(), [
        {'name': 'Anna'},
      ]);
    });

    testWidgets('Table undo while a cell editor is open cancels the draft', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(controller.dispose);
      final nameId = controller.document.nodeAtPath([0, 'name'])!.id;
      expect(controller.setValue(nameId, 'Anna').applied, isTrue);
      JsonEditorToolbarDetails? captured;
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            readOnly: false,
            toolbarBuilder: (context, details, defaultToolbar) {
              captured = details;
              return defaultToolbar;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Anna'));
      await tester.pump();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Changed');
      await tester.pump();

      captured!.undo();
      await tester.pump();

      // The cell draft was cancelled; document history was not touched.
      expect(find.byType(TextField), findsNothing);
      expect(controller.toJson(), [
        {'name': 'Anna'},
      ]);
      expect(controller.canUndo, isTrue);
    });
  });

  group('external session changes rebuild JsonCode', () {
    testWidgets('programmatic search visibility and matches update UI', (
      tester,
    ) async {
      final controller = _controller({'a': 'Ada', 'b': 'Ada Lovelace'});
      addTearDown(controller.dispose);
      final session = JsonCodeSession();
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);

      session.setSearchVisible(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);

      session.updateSearch(
        query: 'Ada',
        options: JsonTreeSearchOptions.defaults,
        source: controller.encode(indent: '    '),
        resetCurrent: true,
      );
      await tester.pump();
      expect(find.text('1 of 2'), findsOneWidget);

      session.nextSearchMatch();
      await tester.pump();
      expect(find.text('2 of 2'), findsOneWidget);
    });
  });
}
