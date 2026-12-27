import 'dart:convert';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_button.dart';

Widget _wrap(WidgetTester tester, Widget child) {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return MaterialApp(
    theme: ThemeData(
      extensions: const [
        JsonEditorTheme(
          style: JsonEditorStyle(
            metrics: JsonEditorMetrics.defaults,
            selectionIndicator: JsonEditorSelectionIndicator.checkbox,
          ),
        ),
      ],
    ),
    home: Scaffold(body: SizedBox(width: 900, height: 600, child: child)),
  );
}

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..loadValue(data);

Finder _rowCheckbox(int rowIndex) =>
    find.byKey(ValueKey('jsonTableRowCheckbox-$rowIndex'));

Future<void> _pressSelectAll(
  WidgetTester tester,
  LogicalKeyboardKey modifier,
) async {
  await tester.sendKeyDownEvent(modifier);
  try {
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
  } finally {
    await tester.sendKeyUpEvent(modifier);
  }
  await tester.pumpAndSettle();
}

void _mockClipboard(List<String> writes) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      writes.add((call.arguments as Map)['text'] as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

void main() {
  group('Phase 7: Table row selection', () {
    for (final modifier in [
      LogicalKeyboardKey.control,
      LogicalKeyboardKey.meta,
    ]) {
      testWidgets(
        '${modifier.keyLabel}+A selects only sorted filtered grid rows with chrome hidden',
        (tester) async {
          final controller = _controller([
            {'name': 'keep-b'},
            {'name': 'skip'},
            {'name': 'keep-a'},
          ]);
          final session = JsonTableSession(document: controller);
          addTearDown(() {
            session.dispose();
            controller.dispose();
          });
          await tester.pumpWidget(
            _wrap(
              tester,
              JsonTable.controlled(
                document: controller,
                session: session,
                readOnly: true,
                showToolbar: false,
                showSelectionBar: false,
                enableSearchShortcut: false,
                options: const JsonTableOptions(enableSelection: true),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('name'));
          await tester.pumpAndSettle();
          session.search('keep');
          session.setFilterToMatches(true);
          await tester.pumpAndSettle();
          expect(find.text('skip'), findsNothing);
          final first = controller.document.nodeAtPath([0])!.id;
          final second = controller.document.nodeAtPath([2])!.id;
          final element = tester.element(
            find
                .descendant(
                  of: _rowCheckbox(first.index),
                  matching: find.byType(CustomPaint),
                )
                .first,
          );
          Focus.of(element).requestFocus();
          await tester.pump();
          await _pressSelectAll(tester, modifier);
          expect(session.selectedRowIds, {first, second});
          // Repeated select-all is idempotent, never a toggle or document edit.
          await _pressSelectAll(tester, modifier);
          expect(session.selectedRowIds, {first, second});
          expect(controller.undoCount, 0);
        },
      );
    }

    testWidgets(
      'clicking a selectable read-only highlight row focuses the grid for Ctrl+A',
      (tester) async {
        final controller = _controller([
          {'name': 'Ada'},
          {'name': 'Bob'},
        ]);
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: true,
              style: const JsonEditorStyle(
                selectionIndicator: JsonEditorSelectionIndicator.highlight,
              ),
              options: const JsonTableOptions(
                enableSelection: true,
                selectOnRowTap: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        expect(session.selectionCount, 1);
        await _pressSelectAll(tester, LogicalKeyboardKey.control);
        expect(session.selectionCount, 2);
      },
    );

    testWidgets(
      'disabled row selection ignores the shortcut on a focused grid cell',
      (tester) async {
        final controller = _controller([
          {'name': 'Ada'},
          {'name': 'Bob'},
        ]);
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final focus = Focus.of(tester.element(find.text('Ada')));
        focus.requestFocus();
        await tester.pump();
        expect(focus.hasFocus, isTrue);
        await _pressSelectAll(tester, LogicalKeyboardKey.control);
        expect(session.selectedRowIds, isEmpty);
        expect(find.byKey(const ValueKey('jsonTableCellField')), findsNothing);
      },
    );

    testWidgets(
      'search, replace and active cell text keep their own Cmd+A selection',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final controller = _controller([
          {'name': 'Ada'},
          {'name': 'Bob'},
        ]);
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: false,
              options: const JsonTableOptions(enableSelection: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> assertTextSelect(Finder field, String value) async {
          await tester.enterText(field, value);
          await tester.pumpAndSettle();
          final editable = tester.widget<EditableText>(
            find
                .descendant(of: field, matching: find.byType(EditableText))
                .first,
          );
          editable.controller.selection = TextSelection.collapsed(
            offset: value.length,
          );
          await tester.pump();
          await _pressSelectAll(tester, LogicalKeyboardKey.meta);
          expect(
            editable.controller.selection,
            TextSelection(baseOffset: 0, extentOffset: value.length),
          );
          expect(session.selectedRowIds, isEmpty);
        }

        await tester.tap(find.text('Find'));
        await tester.pumpAndSettle();
        await assertTextSelect(
          find.byKey(const ValueKey('jsonFindField')),
          'Ada',
        );
        await tester.tap(find.byTooltip('Toggle replace'));
        await tester.pumpAndSettle();
        await assertTextSelect(
          find.byKey(const ValueKey('jsonFindReplaceField')),
          'Eve',
        );
        await tester.tap(find.text('Bob'));
        await tester.pumpAndSettle();
        await assertTextSelect(
          find.byKey(const ValueKey('jsonTableCellField')),
          'No change',
        );
        expect(controller.document.nodeAtPath([1, 'name'])!.value, 'Bob');
      },
    );

    testWidgets('selection is disabled by default', (tester) async {
      final controller = _controller([
        {'name': 'Ada'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('0 selected'), findsNothing);
    });

    testWidgets('checkboxes, tri-state header, and the selection bar', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
        {'name': 'Cid'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      // Header checkbox + one per row.
      expect(find.byType(Checkbox), findsNWidgets(4));
      Checkbox header() =>
          tester.widget(find.byKey(const ValueKey('jsonTableSelectAll')));
      expect(header().value, false);
      final firstId = controller.document.nodeAtPath([0])!.id;
      await tester.tap(_rowCheckbox(firstId.index));
      await tester.pump();
      expect(session.selectionCount, 1);
      expect(find.text('1 selected'), findsOneWidget);
      expect(header().value, isNull); // indeterminate
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(session.selectionCount, 3);
      expect(header().value, true);
      expect(find.text('3 selected'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(session.selectionCount, 0);
      expect(find.text('3 selected'), findsNothing);
    });

    testWidgets('shift-click selects displayed range from the anchor', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'b'},
        {'name': 'c'},
        {'name': 'd'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      final ids = [
        for (var i = 0; i < 4; i++) controller.document.nodeAtPath([i])!.id,
      ];
      await tester.tap(_rowCheckbox(ids[1].index));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.tap(_rowCheckbox(ids[3].index));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pump();
      expect(session.selectedRowIds, {ids[1], ids[2], ids[3]});
      // Anchor stayed at the first clicked row.
      expect(session.selectionAnchorId, ids[1]);
    });

    testWidgets('anchor survives deselect for the next shift-click', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'b'},
        {'name': 'c'},
        {'name': 'd'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      final ids = [
        for (var i = 0; i < 4; i++) controller.document.nodeAtPath([i])!.id,
      ];
      // Select row 1 (anchor), then deselect it: the anchor must survive.
      await tester.tap(_rowCheckbox(ids[1].index));
      await tester.pump();
      expect(session.selectionAnchorId, ids[1]);
      await tester.tap(_rowCheckbox(ids[1].index));
      await tester.pump();
      expect(session.selectedRowIds, isEmpty);
      expect(session.selectionAnchorId, ids[1]);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.tap(_rowCheckbox(ids[3].index));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pump();
      expect(session.selectedRowIds, {ids[1], ids[2], ids[3]});
    });

    testWidgets('keyboard space toggles the focused checkbox', (tester) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'b'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      final firstId = controller.document.nodeAtPath([0])!.id;
      await tester.tap(_rowCheckbox(firstId.index));
      await tester.pump();
      expect(session.selectionCount, 1);
      // Focus the checkbox's own focus node and press Space.
      final innerElement = tester.element(
        find
            .descendant(
              of: _rowCheckbox(firstId.index),
              matching: find.byType(CustomPaint),
            )
            .first,
      );
      Focus.of(innerElement).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(session.selectionCount, 0);
    });

    testWidgets('selection survives sorting by node id', (tester) async {
      final controller = _controller([
        {'name': 'b'},
        {'name': 'a'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      final bId = controller.document.nodeAtPath([0])!.id;
      await tester.tap(_rowCheckbox(bId.index));
      await tester.pump();
      await tester.tap(find.text('name'));
      await tester.pump();
      expect(session.selectedRowIds, {bId});
      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('filter changes intersect the selection', (tester) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(session.selectionCount, 2);
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'Ada',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Show only matches'));
      await tester.pump();
      expect(session.selectionCount, 1);
      // Clearing the filter does not restore hidden selections.
      await tester.enterText(find.byKey(const ValueKey('jsonFindField')), '');
      await tester.pump();
      expect(session.selectionCount, 1);
    });

    testWidgets('switching the target array clears selection', (tester) async {
      final controller = _controller({
        'people': [
          {'name': 'Ada'},
        ],
        'pets': [
          {'name': 'Rex'},
          {'name': 'Tom'},
        ],
      });
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(session.selectionCount, 1);
      // Switch target through the picker.
      await tester.tap(find.byKey(const ValueKey('jsonTableTargetPicker')));
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsWidgets);
      await tester.tap(find.textContaining('pets').last);
      await tester.pumpAndSettle();
      expect(session.selectionCount, 0);
      expect(find.text('Rex'), findsOneWidget);
    });

    testWidgets('copy writes a JSON array of full rows in display order', (
      tester,
    ) async {
      final writes = <String>[];
      _mockClipboard(writes);
      String? copied;
      final controller = _controller([
        {'name': 'b', 'v': 2},
        {'name': 'a', 'v': 1},
        {'name': 'c', 'v': 3},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            options: const JsonTableOptions(enableSelection: true),
            onJsonCopied: (text) => copied = text,
          ),
        ),
      );
      await tester.pump();
      // Sort by name ascending so display order is a, b, c.
      await tester.tap(find.text('name'));
      await tester.pump();
      final ids = [
        for (var i = 0; i < 3; i++) controller.document.nodeAtPath([i])!.id,
      ];
      // Select document rows 0 (b) and 2 (c); display order is b before c.
      await tester.tap(_rowCheckbox(ids[0].index));
      await tester.pump();
      await tester.tap(_rowCheckbox(ids[2].index));
      await tester.pump();
      await tester.tap(find.text('Copy selected'));
      await tester.pumpAndSettle();
      expect(writes, hasLength(1));
      expect(copied, writes.single);
      expect(jsonDecode(copied!), [
        {'name': 'b', 'v': 2},
        {'name': 'c', 'v': 3},
      ]);
    });

    testWidgets('duplicate and remove are one atomic undo step each', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'b'},
        {'name': 'c'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: false,
            options: const JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pump();
      expect(controller.document.root!.childCount, 6);
      expect(controller.undoCount, 1);
      controller.undo();
      await tester.pump();
      expect(controller.document.root!.childCount, 3);
      // The original rows are still selected after undo; clear via the
      // header, then select first two rows and remove them in one step.
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      final ids = [
        for (var i = 0; i < 2; i++) controller.document.nodeAtPath([i])!.id,
      ];
      for (final id in ids) {
        await tester.tap(_rowCheckbox(id.index));
        await tester.pump();
      }
      await tester.tap(find.byTooltip('Remove'));
      await tester.pump();
      expect(controller.toJson(), [
        {'name': 'c'},
      ]);
      expect(controller.undoCount, 1);
      controller.undo();
      await tester.pump();
      expect(controller.document.root!.childCount, 3);
    });

    testWidgets('denied bulk mutation changes nothing', (tester) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'locked'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: false,
            canEdit: (node, action) =>
                !(action == JsonEditAction.remove && node.arrayIndex == 1),
            options: const JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      await tester.tap(find.byTooltip('Remove'));
      await tester.pump();
      expect(controller.document.root!.childCount, 2);
      expect(find.textContaining('every selected row'), findsOneWidget);
      expect(controller.undoCount, 0);
    });

    testWidgets('read-only selection bar hides mutation buttons', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'a'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            options: const JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Copy selected'), findsOneWidget);
      expect(find.text('Duplicate'), findsNothing);
      expect(find.text('Remove'), findsNothing);
    });

    testWidgets('hidden rows are never mutated by bulk actions', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'keep-a'},
        {'name': 'hidden'},
        {'name': 'keep-b'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: false,
            options: const JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'keep',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Show only matches'));
      await tester.pump();
      // Select all filtered rows (the two visible ones).
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      await tester.tap(find.byTooltip('Duplicate'));
      await tester.pump();
      final names = [
        for (final row
            in controller.document.root!.childCount == 5
                ? controller.document.childrenOf(controller.document.root!)
                : <JsonNode>[])
          controller.document.nodeAtPath([row.arrayIndex!, 'name'])!.value,
      ];
      expect(names, ['keep-a', 'keep-a', 'hidden', 'keep-b', 'keep-b']);
      expect(controller.undoCount, 1);
    });

    testWidgets('row menu and cell editing still work with selection', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'Ada'},
        {'name': 'Bob'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: false,
            options: const JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      // Cell tap-to-edit still opens the editor.
      await tester.tap(find.text('Ada'));
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonTableCellField')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      // The interrupted edit made Ada's row active, so the toolbar Copy
      // names that target.
      expect(find.text('Copy row'), findsOneWidget);
      // The row More menu still opens (hover reveals the row actions).
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: tester.getCenter(find.text('Ada')));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.expand_more_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('Copy JSON'), findsOneWidget);
    });

    testWidgets('last cell stays reachable with checkboxes shown', (
      tester,
    ) async {
      final controller = _controller([
        for (var i = 0; i < 8; i++)
          {for (var c = 0; c < 8; c++) 'col$c': 'v${i}_$c'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            options: const JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      // Scroll the horizontal viewport to the end.
      final scroller = find.byType(SingleChildScrollView).first;
      await tester.drag(scroller, const Offset(-1600, 0));
      await tester.pump();
      expect(find.text('v0_7'), findsOneWidget);
      final center = tester.getCenter(find.text('v0_7'));
      expect(center.dx, lessThan(900));
      expect(center.dx, greaterThan(0));
    });

    testWidgets('selection bar works under RTL', (tester) async {
      final controller = _controller([
        {'name': 'a'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SizedBox(
                width: 900,
                height: 600,
                child: JsonTable.controlled(
                  document: controller,
                  readOnly: false,
                  style: const JsonEditorStyle(
                    selectionIndicator: JsonEditorSelectionIndicator.checkbox,
                  ),
                  options: const JsonTableOptions(enableSelection: true),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('selected row identity survives undo of an unrelated edit', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'b'},
        {'name': 'c'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: false,
            options: const JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      final aId = controller.document.nodeAtPath([0])!.id;
      await tester.tap(_rowCheckbox(aId.index));
      await tester.pump();
      expect(session.selectedRowIds, {aId});
      // Edit an unrelated row's cell, then undo that edit: the selected
      // row's node id is untouched by both operations.
      final cName = controller.document.nodeAtPath([2, 'name'])!.id;
      expect(controller.setValue(cName, 'changed').applied, isTrue);
      await tester.pump();
      expect(controller.toJson(), [
        {'name': 'a'},
        {'name': 'b'},
        {'name': 'changed'},
      ]);
      expect(session.selectedRowIds, {aId});
      expect(controller.undo(), isTrue);
      await tester.pump();
      expect(controller.toJson(), [
        {'name': 'a'},
        {'name': 'b'},
        {'name': 'c'},
      ]);
      expect(session.selectedRowIds, {aId});
      expect(find.text('1 selected'), findsOneWidget);
    });

    testWidgets('fresh load clears the row selection', (tester) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'b'},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(session.selectionCount, 2);
      // A fresh load is a new document identity: no row selection (or
      // anchor) may carry across it, even for coincidentally equal ids.
      controller.loadValue([
        {'name': 'a'},
        {'name': 'b'},
      ]);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(session.selectedRowIds, isEmpty);
      expect(session.selectionAnchorId, isNull);
      expect(find.text('2 selected'), findsNothing);
    });

    testWidgets('floating placement overlays the selection bar', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'b'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.floating,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(find.text('1 selected'), findsNothing);
      expect(find.text('2 selected'), findsOneWidget);
      // The floating pill sits in the lower part of the 600px-tall pane,
      // over the grid, instead of in a docked strip above it.
      final top = tester.getTopLeft(find.text('2 selected')).dy;
      expect(top, greaterThan(400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('selectionBarBuilder wraps the default bar with details', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'a'},
        {'name': 'b'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            selectionBarBuilder: (context, details, defaultBar) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'custom-${details.selectionCount}-${details.placement.name}',
                ),
                defaultBar,
              ],
            ),
            options: const JsonTableOptions(
              enableSelection: true,
              selectionBarPlacement: JsonEditorSelectionBarPlacement.floating,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      expect(find.text('custom-2-floating'), findsOneWidget);
      // The wrapped default bar still works.
      expect(find.text('2 selected'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('selection copy honors copyIndent', (tester) async {
      final writes = <String>[];
      _mockClipboard(writes);
      final controller = _controller([
        {'name': 'b', 'v': 2},
        {'name': 'a', 'v': 1},
      ]);
      addTearDown(controller.dispose);
      // Default (null): compact single-line JSON, like Tree.
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            options: const JsonTableOptions(enableSelection: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonTableSelectAll')));
      await tester.pump();
      await tester.tap(find.text('Copy selected'));
      await tester.pumpAndSettle();
      // Let the 1.5s copied feedback expire so the label returns.
      await tester.pump(const Duration(milliseconds: 1600));
      expect(writes, hasLength(1));
      expect(writes.single, isNot(contains('\n')));
      expect(jsonDecode(writes.single), [
        {'name': 'b', 'v': 2},
        {'name': 'a', 'v': 1},
      ]);

      // With copyIndent set: pretty-printed with that indentation.
      writes.clear();
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              copyIndent: '  ',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Copy selected'));
      await tester.pumpAndSettle();
      expect(writes, hasLength(1));
      expect(writes.single, contains('\n  {\n    "name": "b"'));
      expect(jsonDecode(writes.single), [
        {'name': 'b', 'v': 2},
        {'name': 'a', 'v': 1},
      ]);
    });

    testWidgets('toolbar copy matches selection-bar copy for sorted, filtered, '
        'nonadjacent selection', (tester) async {
      final writes = <String>[];
      _mockClipboard(writes);
      final controller = _controller([
        {'name': 'keep-b', 'v': 2},
        {'name': 'skip', 'v': 9},
        {'name': 'keep-a', 'v': 1},
        {'name': 'keep-c', 'v': 3},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            showSelectionBar: false,
            options: const JsonTableOptions(
              enableSelection: true,
              copyIndent: '  ',
            ),
          ),
        ),
      );
      await tester.pump();
      // Sort by name ascending, then filter to the keep-* rows:
      // displayed order is keep-a, keep-b, keep-c.
      await tester.tap(find.text('name'));
      await tester.pump();
      session.search('keep');
      session.setFilterToMatches(true);
      await tester.pump();
      expect(find.text('skip'), findsNothing);

      final keepA = controller.document.nodeAtPath([2])!.id;
      final keepC = controller.document.nodeAtPath([3])!.id;
      await tester.tap(_rowCheckbox(keepA.index));
      await tester.pump();
      await tester.tap(_rowCheckbox(keepC.index));
      await tester.pump();
      expect(session.selectionCount, 2);

      // When showSelectionBar is false, toolbar Copy names its target and
      // copies the selected rows as a JSON array in displayed order.
      expect(find.text('Copy selected (2)'), findsOneWidget);
      await tester.tap(find.text('Copy selected (2)'));
      await tester.pumpAndSettle();
      expect(writes, hasLength(1));
      expect(jsonDecode(writes.single), [
        {'name': 'keep-a', 'v': 1},
        {'name': 'keep-c', 'v': 3},
      ]);
      expect(writes.single, contains('\n  {\n    "name": "keep-a"'));

      // Re-mount with docked selection bar: toolbar deduplicates Copy selected
      // and the selection bar produces byte-identical output.
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            options: const JsonTableOptions(
              enableSelection: true,
              copyIndent: '  ',
              selectionBarPlacement: JsonEditorSelectionBarPlacement.docked,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Copy selected (2)'), findsNothing);
      await tester.tap(find.text('Copy selected'));
      await tester.pumpAndSettle();
      expect(writes, hasLength(2));
      expect(writes[1], writes[0]);
    });

    testWidgets(
      'toolbar copy targets the active row, or is disabled without one',
      (tester) async {
        final writes = <String>[];
        _mockClipboard(writes);
        final controller = _controller([
          {'name': 'Ada', 'v': 1},
          {'name': 'Bob', 'v': 2},
        ]);
        addTearDown(controller.dispose);
        final session = JsonTableSession(document: controller);
        addTearDown(session.dispose);
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pump();

        // No selection and no active row: Copy is disabled and never
        // falls back to the first row.
        expect(find.text('Copy row'), findsOneWidget);
        expect(
          tester
              .widget<JsonEditorButton>(
                find.widgetWithText(JsonEditorButton, 'Copy row'),
              )
              .onPressed,
          isNull,
        );

        // Editing a cell makes its row active; cancelling the edit
        // returns to the toolbar with that row as the Copy target.
        await tester.tap(find.text('Bob'));
        await tester.pump();
        await tester.tap(find.text('Cancel'));
        await tester.pump();
        expect(find.text('Copy row'), findsOneWidget);
        await tester.tap(find.text('Copy row'));
        await tester.pumpAndSettle();
        // Let the 1.5s copied feedback expire so the label returns.
        await tester.pump(const Duration(milliseconds: 1600));
        expect(writes, hasLength(1));
        expect(jsonDecode(writes.single), {'name': 'Bob', 'v': 2});

        // Filtering the active row out disables Copy again.
        session.search('Ada');
        session.setFilterToMatches(true);
        await tester.pump();
        expect(find.text('Bob'), findsNothing);
        expect(
          tester
              .widget<JsonEditorButton>(
                find.widgetWithText(JsonEditorButton, 'Copy row'),
              )
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets('copyPathFormats controls the copied row path', (tester) async {
      final writes = <String>[];
      _mockClipboard(writes);
      final controller = _controller([
        {'name': 'a'},
      ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            readOnly: true,
            options: const JsonTableOptions(
              copyPathFormats: [JsonPathFormat.javaScript],
            ),
          ),
        ),
      );
      await tester.pump();
      // Open the row-number menu and copy the row's path.
      await tester.tap(find.byKey(const ValueKey('jsonTableRowIndex')).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy JSON Path'));
      await tester.pumpAndSettle();
      expect(writes, contains('data[0]'));
    });
  });

  group('selection snapshots', () {
    test('selectedRowIds is one immutable snapshot per mutation', () {
      final document = JsonDocumentController();
      addTearDown(document.dispose);
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      const a = JsonNodeId(1);
      const b = JsonNodeId(2);
      const c = JsonNodeId(3);

      session.selectRows([a, b]);
      final before = session.selectedRowIds;
      expect(before, {a, b});
      // Repeated reads share the cached snapshot.
      expect(identical(before, session.selectedRowIds), isTrue);

      session.toggleRowSelection(c);
      // The earlier snapshot never changes.
      expect(before, {a, b});
      final after = session.selectedRowIds;
      expect(after, {a, b, c});
      expect(identical(before, after), isFalse);

      session.deselectRow(a);
      expect(after, {a, b, c});
      expect(session.selectedRowIds, {b, c});

      session.clearSelection();
      expect(session.selectedRowIds, isEmpty);
    });

    test('silent intersection and target reset invalidate the snapshot', () {
      final document = JsonDocumentController();
      addTearDown(document.dispose);
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      const a = JsonNodeId(1);
      const b = JsonNodeId(2);
      session.selectRows([a, b]);
      final before = session.selectedRowIds;
      session.intersectSelectionSilently({b});
      expect(before, {a, b});
      expect(session.selectedRowIds, {b});

      final intersected = session.selectedRowIds;
      session.resetForNewLoadSilently();
      expect(intersected, {b});
      expect(session.selectedRowIds, isEmpty);
    });
  });

  group('G6 Table copy and encoding contract', () {
    testWidgets('VIEW-04 compact, zero-indent and spaced encoding bytes', (
      tester,
    ) async {
      final controller = _controller([
        {'name': 'b', 'v': 2},
        {'name': 'a', 'v': 1},
      ]);
      addTearDown(controller.dispose);
      final session = JsonTableSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonTable.controlled(
            document: controller,
            session: session,
            readOnly: true,
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
            showSelectionBar: false,
            options: const JsonTableOptions(
              enableSelection: true,
              copyIndent: '  ',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(session.copyTargetText(), isNull);
      final first = controller.document.nodeAtPath([0])!;
      session
        ..selectAll()
        ..setActiveRow(first.id);
      expect(
        session.encodeSelection(),
        '[{"name":"b","v":2},{"name":"a","v":1}]',
      );
      expect(
        session.encodeSelection(indent: ''),
        '[\n{\n"name": "b",\n"v": 2\n},\n{\n"name": "a",\n"v": 1\n}\n]',
      );
      expect(
        session.encodeSelection(indent: '  '),
        '[\n  {\n    "name": "b",\n    "v": 2\n  },\n  {\n    "name": "a",\n    "v": 1\n  }\n]',
      );
      expect(session.copyTargetText(), session.encodeSelection(indent: '  '));
      session.clearSelection();
      expect(session.encodeActiveRow(), '{"name":"b","v":2}');
      expect(session.encodeActiveRow(indent: ''), '{\n"name": "b",\n"v": 2\n}');
      expect(session.copyTargetText(), session.encodeActiveRow(indent: '  '));
    });

    testWidgets(
      'highlight indicator hides checkboxes and supports Ctrl/Shift click',
      (tester) async {
        final controller = _controller([
          {'name': 'Ada'},
          {'name': 'Bob'},
          {'name': 'Cid'},
        ]);
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: false,
              style: const JsonEditorStyle(
                selectionIndicator: JsonEditorSelectionIndicator.highlight,
              ),
              options: const JsonTableOptions(enableSelection: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(Checkbox), findsNothing);

        // Ctrl+click selects Ada without opening cell editor.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
        await tester.tap(find.text('Ada'));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsNothing);
        expect(session.selectedRowIds.length, 1);

        // Shift+click on Cid selects Ada..Cid (3 rows).
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await tester.tap(find.text('Cid'));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsNothing);
        expect(session.selectedRowIds.length, 3);
        expect(find.text('3 selected'), findsOneWidget);
      },
    );

    testWidgets(
      'selectOnRowTap toggles selection on plain tap without editing',
      (tester) async {
        final controller = _controller([
          {'name': 'Ada'},
          {'name': 'Bob'},
        ]);
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: false,
              style: const JsonEditorStyle(
                selectionIndicator: JsonEditorSelectionIndicator.highlight,
              ),
              options: const JsonTableOptions(
                enableSelection: true,
                selectOnRowTap: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(session.selectedRowIds.length, 1);

        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        expect(session.selectedRowIds, isEmpty);
      },
    );

    testWidgets(
      'default toolbar placement replaces toolbar without bottom bar and '
      'falls back to docked when showToolbar is false',
      (tester) async {
        final controller = _controller([
          {'name': 'Ada'},
          {'name': 'Bob'},
        ]);
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });
        JsonEditorSelectionBarPlacement? reportedPlacement;

        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: true,
              selectionBarBuilder: (context, details, defaultBar) {
                reportedPlacement = details.placement;
                return defaultBar;
              },
              options: const JsonTableOptions(
                enableSelection: true,
                selectOnRowTap: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(JsonEditorToolbar), findsOneWidget);

        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();

        // Top toolbar is replaced by the selection bar at the top, with no
        // duplicate Copy selected button.
        expect(reportedPlacement, JsonEditorSelectionBarPlacement.toolbar);
        expect(find.byType(JsonEditorToolbar), findsNothing);
        expect(find.text('1 selected'), findsOneWidget);
        expect(find.text('Copy selected'), findsOneWidget);
        expect(find.text('Copy selected (1)'), findsNothing);
        final barY = tester.getTopLeft(find.text('1 selected')).dy;
        final tableTopY = tester.getTopLeft(find.text('Ada')).dy;
        expect(barY, lessThan(tableTopY));

        // When showToolbar is false, toolbar placement falls back to docked.
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: true,
              showToolbar: false,
              selectionBarBuilder: (context, details, defaultBar) {
                reportedPlacement = details.placement;
                return defaultBar;
              },
              options: const JsonTableOptions(
                enableSelection: true,
                selectOnRowTap: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(reportedPlacement, JsonEditorSelectionBarPlacement.docked);
        final dockedY = tester.getTopLeft(find.text('1 selected')).dy;
        expect(dockedY, greaterThan(tester.getTopLeft(find.text('Ada')).dy));
      },
    );
  });
}
