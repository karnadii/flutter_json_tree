import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/row_actions.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

double _rowWidth(WidgetTester tester) {
  final scroll = tester.widget<SingleChildScrollView>(
    find.descendant(
      of: find.byType(JsonTree),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal &&
            widget.child is SizedBox,
      ),
    ),
  );
  return (scroll.child as SizedBox).width!;
}

RichText _rowRichText(WidgetTester tester, String needle) {
  return tester
      .widgetList<RichText>(find.byType(RichText))
      .firstWhere((rich) => rich.text.toPlainText().contains(needle));
}

void main() {
  const longValue =
      'abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz0123456789'
      'abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz0123456789'
      'abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz0123456789'
      'abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz0123456789';

  group('JsonTreeValueOverflow', () {
    testWidgets('ellipsis is the default and keeps the viewport width', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrap(const JsonTree(data: {'long': longValue})));
      await tester.pumpAndSettle();

      expect(_rowWidth(tester), 400);
      final rich = _rowRichText(tester, 'abcdef');
      expect(rich.maxLines, 1);
      expect(rich.overflow, TextOverflow.ellipsis);
    });

    testWidgets('scroll widens rows to fit the longest value', (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrap(
          const JsonTree(
            data: {'long': longValue},
            options: JsonTreeOptions(
              valueOverflow: JsonTreeValueOverflow.scroll,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_rowWidth(tester), greaterThan(400));
    });

    testWidgets('scroll respects maxRowWidth', (tester) async {
      tester.view.physicalSize = const Size(200, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrap(
          const JsonTree(
            data: {'long': longValue},
            options: JsonTreeOptions(
              valueOverflow: JsonTreeValueOverflow.scroll,
              maxRowWidth: 300,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_rowWidth(tester), 300);
      // Text beyond the cap still ellipsizes inside the row.
      final rich = _rowRichText(tester, 'abcdef');
      expect(rich.overflow, TextOverflow.ellipsis);
    });

    testWidgets(
      'scroll width covers hidden rows and survives expand/collapse',
      (tester) async {
        tester.view.physicalSize = const Size(400, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final document = JsonDocumentController()
          ..loadValue({
            'outer': {'inner': longValue},
          });
        final controller = JsonTreeSession(document: document);
        controller.collapseAll();
        addTearDown(() {
          controller.dispose();
          document.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTree.controlled(
              document: controller.documentController,
              session: controller,
              options: const JsonTreeOptions(
                valueOverflow: JsonTreeValueOverflow.scroll,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final collapsedWidth = _rowWidth(tester);
        expect(collapsedWidth, greaterThan(400));

        controller.expandAll();
        await tester.pumpAndSettle();
        expect(_rowWidth(tester), collapsedWidth);

        controller.collapseAll();
        await tester.pumpAndSettle();
        expect(_rowWidth(tester), collapsedWidth);
      },
    );

    testWidgets('scroll works in RTL', (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrap(
          const Directionality(
            textDirection: TextDirection.rtl,
            child: JsonTree(
              data: {'long': longValue},
              options: JsonTreeOptions(
                valueOverflow: JsonTreeValueOverflow.scroll,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_rowWidth(tester), greaterThan(400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('row actions stay inside the viewport in RTL scroll mode', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(300, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Object deep = 'leaf';
      for (var i = 0; i < 16; i++) {
        deep = {'level$i': deep};
      }
      final horizontal = ScrollController();
      addTearDown(horizontal.dispose);

      await tester.pumpWidget(
        _wrap(
          Directionality(
            textDirection: TextDirection.rtl,
            child: JsonTree(
              data: deep,
              options: JsonTreeOptions(
                valueOverflow: JsonTreeValueOverflow.scroll,
                horizontalScrollController: horizontal,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('level12'));
      await tester.pumpAndSettle();

      final actions = find.byType(JsonTreeRowActions);
      expect(actions, findsOneWidget);
      final initialRect = tester.getRect(actions);
      expect(initialRect.left, greaterThanOrEqualTo(-0.5));
      expect(initialRect.right, lessThanOrEqualTo(300.5));

      horizontal.jumpTo(40);
      await tester.pumpAndSettle();
      final scrolledRect = tester.getRect(actions);
      expect(scrolledRect.left, greaterThanOrEqualTo(-0.5));
      expect(scrolledRect.right, lessThanOrEqualTo(300.5));
    });
  });
}
