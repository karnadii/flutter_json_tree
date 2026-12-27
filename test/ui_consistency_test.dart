import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_status_bar.dart';

import 'support/button_finders.dart';

// Consistency tests for the shared chrome: every pane renders the same
// bars in the same order with the same widgets and feedback.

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
    JsonDocumentController()..loadValue(data);

const _sharedMenuLabels = {
  'Copy JSON',
  'Copy JSON Path',
  'Insert',
  'Duplicate',
  'Remove',
};

/// Labels of the shared copy/insert/duplicate/remove actions in the order
/// they appear in the currently open shared menu.
List<String> _sharedMenuOrder(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(
      of: find.byWidgetPredicate(
        (w) => w is MenuItemButton || w is SubmenuButton,
      ),
      matching: find.byType(Text),
    ),
  ))
    if (_sharedMenuLabels.contains(text.data)) text.data!,
];

Future<void> _hoverRow(WidgetTester tester, Finder finder) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(gesture.removePointer);
  await gesture.addPointer(location: Offset.zero);
  await gesture.moveTo(tester.getCenter(finder));
  await tester.pump();
}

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
      final footer = _top(tester, find.byType(JsonTreeStatusBar));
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
      await tester.tap(buttonLabeled('Apply'));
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
            style: const JsonEditorStyle(
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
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
          width: 150,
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
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a":2}',
      );
      await tester.pumpAndSettle();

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

    testWidgets('(e) context submenu opens beside its parent, not over it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTree(
            data: {
              'a': {'b': 1},
              'c': 2,
            },
            readOnly: false,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.textContaining('a :'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      final parent = find.widgetWithText(SubmenuButton, 'Insert');
      expect(parent, findsOneWidget);
      final parentRect = tester.getRect(parent);
      await tester.tap(parent);
      await tester.pumpAndSettle();
      final child = find.widgetWithText(MenuItemButton, 'Insert before');
      expect(child, findsOneWidget);
      final childRect = tester.getRect(child);
      expect(
        childRect.left,
        greaterThanOrEqualTo(parentRect.right - 1),
        reason: 'the submenu must start at the parent menu right edge',
      );
    });

    testWidgets('(e) Table row index menu opens, and hides while editing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTable(
            data: [
              {'name': 'Ada', 'v': 1},
            ],
            readOnly: false,
          ),
        ),
      );
      await tester.pump();
      await _hoverRow(tester, find.text('Ada'));
      final icon = find.byIcon(Icons.expand_more_rounded);
      expect(icon, findsOneWidget);
      await tester.tap(icon, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsWidgets);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // While a cell is being edited the row actions are disabled, so the
      // affordance must not be offered either.
      await tester.tap(find.text('Ada'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsWidgets);
      expect(find.byIcon(Icons.expand_more_rounded), findsNothing);
    });

    testWidgets('(e) Tree context menu and Table row menu share one menu', (
      tester,
    ) async {
      // Tree context menu (editable collection row).
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTree(
            data: {
              'a': {'b': 1},
              'c': 2,
            },
            readOnly: false,
          ),
        ),
      );
      await tester.pump();
      // Focus the row and open its menu with the keyboard (a touch
      // long-press on an editable tree opens the action sheet instead).
      await tester.tap(find.textContaining('a :'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsWidgets);
      expect(find.byType(SubmenuButton), findsWidgets);
      expect(find.byType(PopupMenuItem), findsNothing);
      final treeOrder = _sharedMenuOrder(tester);
      // Shared actions keep their relative order in the Tree menu:
      // Insert … < Duplicate < Remove < Copy JSON < Copy path.
      int at(String label) => treeOrder.indexOf(label);
      expect(at('Insert'), greaterThanOrEqualTo(0));
      expect(at('Insert'), lessThan(at('Duplicate')));
      expect(at('Duplicate'), lessThan(at('Remove')));
      expect(at('Remove'), lessThan(at('Copy JSON')));
      expect(at('Copy JSON'), lessThan(at('Copy JSON Path')));

      // Table row menu mirrors the shared actions' naming and order:
      // Insert, Duplicate, Remove, ─, Copy JSON, Copy path.
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTable(
            data: [
              {'name': 'Ada', 'v': 1},
            ],
            readOnly: false,
          ),
        ),
      );
      await tester.pump();
      await _hoverRow(tester, find.text('Ada'));
      await tester.tapAt(
        tester.getCenter(find.byIcon(Icons.expand_more_rounded).first),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsWidgets);
      expect(find.byType(PopupMenuItem), findsNothing);
      expect(_sharedMenuOrder(tester), [
        'Duplicate',
        'Remove',
        'Copy JSON',
        'Copy JSON Path',
      ]);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Insert before'), findsOneWidget);
      expect(find.text('Insert after'), findsOneWidget);
      expect(find.byType(Divider), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('(g) status bar present in all panes with expected content', (
      tester,
    ) async {
      // Tree: focused-node breadcrumb.
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTree(
            data: {
              'a': {'b': 1},
            },
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(JsonTreeStatusBar), findsOneWidget);
      await tester.tap(find.textContaining('a :'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(JsonTreeStatusBar),
          matching: find.text('a'),
        ),
        findsOneWidget,
      );
      final treeHeight = tester.getSize(find.byType(JsonTreeStatusBar)).height;

      // Table: target breadcrumb + item count (+ shown when filtered);
      // no status text remains in the toolbar.
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTable(
            data: [
              {'name': 'Ada'},
              {'name': 'Bob'},
            ],
          ),
        ),
      );
      await tester.pump();
      final tableStatus = find.byKey(const ValueKey('jsonTableStatusBar'));
      expect(tableStatus, findsOneWidget);
      expect(
        find.descendant(of: tableStatus, matching: find.text(r'$')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tableStatus, matching: find.text('2 items')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(JsonEditorToolbar),
          matching: find.textContaining('items'),
        ),
        findsNothing,
      );
      expect(tester.getSize(tableStatus).height, closeTo(treeHeight, 0.5));
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'Ada',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Show only matches'));
      await tester.pump();
      expect(
        find.descendant(of: tableStatus, matching: find.text('1 shown')),
        findsOneWidget,
      );

      // Code: caret position, validity, line count.
      await tester.pumpWidget(
        _wrap(tester, const JsonCode(data: {'a': 1}, readOnly: false)),
      );
      await tester.pump();
      final codeStatus = find.byKey(const ValueKey('jsonCodeStatusBar'));
      expect(codeStatus, findsOneWidget);
      expect(tester.getSize(codeStatus).height, closeTo(treeHeight, 0.5));
      expect(find.text('Ln 1, Col 1'), findsOneWidget);
      expect(find.text('Valid JSON'), findsOneWidget);
      expect(find.text('3 lines'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{broken',
      );
      await tester.pump();
      expect(
        find.text('The key broken needs double quotes (Ln 1, Col 2)'),
        findsOneWidget,
      );
      expect(find.text('Ln 1, Col 8'), findsOneWidget);
      expect(find.text('1 line'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('every show* false hides the built-in bars (all widgets)', (
      tester,
    ) async {
      // Tree.
      final treeDocument = _controller({'a': 1, 'b': 2});
      addTearDown(treeDocument.dispose);
      final treeSession = JsonTreeSession(document: treeDocument);
      addTearDown(treeSession.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree.controlled(
            document: treeDocument,
            session: treeSession,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            options: const JsonTreeOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      treeSession.toggleSelected(treeDocument.document.nodes[1]);
      await tester.pump();
      expect(find.byType(JsonEditorToolbar), findsNothing);
      expect(find.byType(JsonTreeStatusBar), findsNothing);
      expect(find.byType(JsonFindBar), findsNothing);
      expect(find.byType(JsonTreeSelectionBar), findsNothing);
      // Hiding the search slot never disables shortcuts: Ctrl+F updates the
      // session visibility state and callbacks without building the slot.
      await tester.tap(find.textContaining('a :'));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
      expect(treeSession.searchVisible, isTrue);
      expect(find.byType(JsonFindBar), findsNothing);

      // Code (view mode, so no commit strip replaces the hidden toolbar).
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonCode(
            data: {'a': 1},
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(JsonEditorToolbar), findsNothing);
      expect(find.byKey(const ValueKey('jsonCodeStatusBar')), findsNothing);
      expect(find.text('Valid JSON'), findsNothing);
      expect(find.byType(JsonFindBar), findsNothing);

      // Table.
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonTable(
            data: [
              {'name': 'Ada'},
            ],
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
            style: JsonEditorStyle(
              selectionIndicator: JsonEditorSelectionIndicator.checkbox,
            ),
            options: JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(find.byType(JsonEditorToolbar), findsNothing);
      expect(find.byKey(const ValueKey('jsonTableStatusBar')), findsNothing);
      expect(find.byType(JsonTreeSelectionBar), findsNothing);
      expect(find.byType(JsonFindBar), findsNothing);

      // JsonEditor host (Tree and Code modes).
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonEditor(
            data: {'a': 1},
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(JsonEditorToolbar), findsNothing);
      expect(find.byType(JsonTreeStatusBar), findsNothing);
      expect(find.byType(JsonFindBar), findsNothing);
      await tester.pumpWidget(
        _wrap(
          tester,
          const JsonEditor(
            key: ValueKey('editor-code-mode'),
            data: {'a': 1},
            initialMode: JsonEditorMode.code,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(JsonEditorToolbar), findsNothing);
      expect(find.byKey(const ValueKey('jsonCodeStatusBar')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('builder slots receive the default widget in every pane', (
      tester,
    ) async {
      // Tree status bar.
      Widget? treeDefault;
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTree(
            data: const {'a': 1},
            statusBarBuilder: (context, details, defaultStatusBar) {
              treeDefault = defaultStatusBar;
              return defaultStatusBar;
            },
          ),
        ),
      );
      await tester.pump();
      expect(treeDefault, isA<JsonTreeStatusBar>());
      expect(find.byType(JsonTreeStatusBar), findsOneWidget);

      // Code status + search bars.
      Widget? codeStatusDefault;
      Widget? codeSearchDefault;
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode(
            data: const {'a': 1},
            statusBarBuilder: (context, details, defaultStatusBar) {
              codeStatusDefault = defaultStatusBar;
              return defaultStatusBar;
            },
            searchBarBuilder: (context, details, defaultSearchBar) {
              codeSearchDefault = defaultSearchBar;
              return defaultSearchBar;
            },
          ),
        ),
      );
      await tester.pump();
      expect(codeStatusDefault, isA<JsonEditorStatusBar>());
      await tester.tap(find.text('Find'));
      await tester.pump();
      expect(codeSearchDefault, isA<JsonFindBar>());

      // Table status + search bars.
      Widget? tableStatusDefault;
      Widget? tableSearchDefault;
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable(
            data: const [
              {'name': 'Ada'},
            ],
            statusBarBuilder: (context, details, defaultStatusBar) {
              tableStatusDefault = defaultStatusBar;
              return defaultStatusBar;
            },
            searchBarBuilder: (context, details, defaultSearchBar) {
              tableSearchDefault = defaultSearchBar;
              return defaultSearchBar;
            },
          ),
        ),
      );
      await tester.pump();
      expect(tableStatusDefault, isA<JsonEditorStatusBar>());
      await tester.tap(find.text('Find'));
      await tester.pump();
      expect(tableSearchDefault, isA<JsonFindBar>());

      // JsonEditor forwards its per-pane slots to the active pane.
      Widget? editorTreeDefault;
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonEditor(
            data: const {'a': 1},
            treeStatusBarBuilder: (context, details, defaultStatusBar) {
              editorTreeDefault = defaultStatusBar;
              return defaultStatusBar;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(editorTreeDefault, isA<JsonTreeStatusBar>());
      Widget? editorCodeDefault;
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonEditor(
            // A fresh key remounts the host so initialMode takes effect
            // (pumpWidget otherwise reuses the previous editor state).
            key: const ValueKey('editor-code-mode'),
            data: const {'a': 1},
            initialMode: JsonEditorMode.code,
            codeStatusBarBuilder: (context, details, defaultStatusBar) {
              editorCodeDefault = defaultStatusBar;
              return defaultStatusBar;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(editorCodeDefault, isA<JsonEditorStatusBar>());
      expect(tester.takeException(), isNull);
    });
  });
}
