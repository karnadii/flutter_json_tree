import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';

// Consistency tests for the shared chrome: every pane renders the same
// bars in the same order with the same widgets and feedback. (The spec's
// menu-migration and status-bar items land in later phases.)

Widget _wrap(
  WidgetTester tester,
  Widget child, {
  double width = 1400,
  double height = 600,
}) {
  tester.view.physicalSize = Size(width + 100, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(width: width, height: height, child: child),
    ),
  );
}

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

bool _findToggled(WidgetTester tester) {
  final finder = find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.button == true &&
        w.properties.label == 'Find',
  );
  expect(finder, findsOneWidget);
  return tester
          .getSemantics(finder)
          .getSemanticsData()
          .flagsCollection
          .isToggled
          .name ==
      'isTrue';
}

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..load(data);

void main() {
  group('shared chrome consistency', () {
    testWidgets('(a) Tree order: toolbar < find bar < content < footer', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTree(
            data: {
              'a': {'b': 1},
            },
            options: JsonTreeOptions(showFooter: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();

      final toolbar = _top(tester, find.byType(JsonEditorToolbar));
      final findBar = _top(tester, find.byType(JsonFindBar));
      final viewport = _top(
        tester,
        find.byKey(const ValueKey('jsonTreeViewport')),
      );
      final footer = _top(tester, find.byType(JsonTreeFooter));
      expect(toolbar, lessThan(findBar));
      expect(findBar, lessThan(viewport));
      expect(viewport, lessThan(footer));
      expect(tester.takeException(), isNull);
    });

    testWidgets('(a) Code order: toolbar < find bar < notice < content', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(tester, const JsonCode(data: {'a': 1}, readOnly: false)),
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{broken',
      );
      await tester.pump();
      // Applying the invalid draft surfaces the error notice.
      await tester.tap(find.text('Apply'));
      await tester.pump();

      final toolbar = _top(tester, find.byType(JsonEditorToolbar));
      final findBar = _top(tester, find.byType(JsonFindBar));
      final notice = _top(tester, find.byKey(const ValueKey('jsonCodeError')));
      final content = _top(tester, find.byKey(const ValueKey('jsonCodeField')));
      expect(toolbar, lessThan(findBar));
      expect(findBar, lessThan(notice));
      expect(notice, lessThan(content));
      expect(tester.takeException(), isNull);
    });

    testWidgets('(b)+(c) one find bar and Find toggle semantics in all panes', (
      tester,
    ) async {
      // Tree (the adapter renders the shared JsonFindBar).
      await tester.pumpWidget(_wrap(tester, const JsonTree(data: {'a': 1})));
      await tester.pump();
      expect(_findToggled(tester), isFalse);
      await tester.tap(find.text('Find'));
      await tester.pump();
      expect(find.byType(JsonTreeSearchBar), findsOneWidget);
      expect(find.byType(JsonFindBar), findsOneWidget);
      expect(_findToggled(tester), isTrue);

      // Code.
      await tester.pumpWidget(_wrap(tester, const JsonCode(data: {'a': 1})));
      await tester.pump();
      expect(_findToggled(tester), isFalse);
      await tester.tap(find.text('Find'));
      await tester.pump();
      expect(find.byType(JsonFindBar), findsOneWidget);
      expect(_findToggled(tester), isTrue);

      // Table.
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTable(
            data: [
              {'name': 'Ada'},
            ],
          ),
        ),
      );
      await tester.pump();
      expect(_findToggled(tester), isFalse);
      await tester.tap(find.text('Find'));
      await tester.pump();
      expect(find.byType(JsonFindBar), findsOneWidget);
      expect(_findToggled(tester), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('(d) Table edit rejection shows the notice, not a SnackBar', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada', 'v': 1},
      ]);
      addTearDown(controller.dispose);
      controller.validator = (_, _) =>
          const JsonEditValidationResult.invalid('Blocked by host');
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: false,
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      );
      await tester.pump();
      // Open the find bar first so the notice lands below it.
      await tester.tap(find.text('Find'));
      await tester.pump();
      final firstId = controller.document.nodeAtPath([0])!.id;
      await tester.tap(
        find.byKey(ValueKey('jsonTableRowCheckbox-${firstId.index}')),
      );
      await tester.pump();
      await tester.tap(find.text('Duplicate'));
      await tester.pump();

      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(const ValueKey('jsonTableNotice')), findsOneWidget);
      expect(
        find.text(JsonEditorStrings.defaults.tableBulkRejected),
        findsOneWidget,
      );
      // Live-region semantics announce the rejection.
      expect(
        find.ancestor(
          of: find.text(JsonEditorStrings.defaults.tableBulkRejected),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
        ),
        findsWidgets,
      );
      // Order: toolbar < find bar < notice < content.
      final toolbar = _top(tester, find.byType(JsonEditorToolbar));
      final findBar = _top(tester, find.byType(JsonFindBar));
      final notice = _top(
        tester,
        find.byKey(const ValueKey('jsonTableNotice')),
      );
      final content = _top(tester, find.text('Ada'));
      expect(toolbar, lessThan(findBar));
      expect(findBar, lessThan(notice));
      expect(notice, lessThan(content));
      expect(tester.takeException(), isNull);
    });

    testWidgets('(f) narrow Tree toolbar collapses to icons, then More', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTree(data: {'a': 1}, readOnly: false),
          width: 220,
        ),
      );
      await tester.pump();

      // No ellipsized command label survives at this width.
      final toolbarTexts = find.descendant(
        of: find.byType(JsonEditorToolbar),
        matching: find.byType(Text),
      );
      for (final element in toolbarTexts.evaluate()) {
        final text = element.widget as Text;
        expect(text.overflow, isNot(TextOverflow.ellipsis));
      }
      // Low-priority mode actions overflowed into the trailing More menu.
      expect(find.byTooltip('More'), findsOneWidget);
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Expand all'), findsOneWidget);
      expect(find.text('Collapse all'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('(f) narrow Code toolbar keeps Apply/Revert pinned', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonCode(data: {'a': 1}, readOnly: false),
          width: 220,
        ),
      );
      await tester.pump();

      // Apply and its secondary action stay in the bar, icon-only.
      expect(find.byTooltip('Apply'), findsOneWidget);
      expect(find.byTooltip('Revert'), findsOneWidget);
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      // Mode actions live in More; Apply never does.
      expect(find.text('Format'), findsOneWidget);
      expect(find.text('Minify'), findsOneWidget);
      expect(find.text('Apply'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
