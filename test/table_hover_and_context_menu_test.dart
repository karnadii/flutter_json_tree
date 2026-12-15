import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 900, height: 500, child: child)),
);

Future<void> _rightClick(WidgetTester tester, Offset position) async {
  await tester.tapAt(
    position,
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryButton,
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const records = <Map<String, Object?>>[
    {'name': 'Alice', 'score': 10},
    {'name': 'Bob', 'score': 20},
  ];

  group('JsonTable hover & context menus', () {
    testWidgets(
      'index dropdown has horizontal gap from row number and no trailing overlay',
      (tester) async {
        final doc = JsonDocumentController()..loadValue(records);
        final session = JsonTableSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTable.controlled(
              document: doc,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        addTearDown(gesture.removePointer);
        await gesture.addPointer(location: Offset.zero);
        await tester.pump();
        await gesture.moveTo(tester.getCenter(find.text('Alice')));
        await tester.pump();

        // Trailing right-side overlay buttons are gone.
        expect(find.byIcon(Icons.more_vert_rounded), findsNothing);
        // Index dropdown chevron is visible with spacing from the row number.
        final numRect = tester.getRect(find.text('1'));
        final iconRect = tester.getRect(find.byIcon(Icons.expand_more_rounded));
        expect(iconRect.left - numRect.right, greaterThanOrEqualTo(4));
      },
    );

    testWidgets(
      'right-clicking a cell in edit mode opens cell menu and supports Change type / Remove',
      (tester) async {
        final doc = JsonDocumentController()..loadValue(records);
        final session = JsonTableSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTable.controlled(
              document: doc,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await _rightClick(tester, tester.getCenter(find.text('10')));
        expect(find.text('Edit value'), findsOneWidget);
        expect(find.text('Change type'), findsOneWidget);
        expect(find.text('Show full value'), findsOneWidget);
        expect(find.text('Cut'), findsOneWidget);
        expect(find.text('Paste'), findsOneWidget);
        expect(find.text('Insert before'), findsOneWidget);
        expect(find.text('Insert after'), findsOneWidget);

        // Change type of score (10 -> "10")
        await tester.tap(find.text('Change type'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('String'));
        await tester.pumpAndSettle();
        expect(
          doc.document.nodeAtPath([0, 'score'])!.kind,
          JsonNodeKind.string,
        );
        expect(doc.document.nodeAtPath([0, 'score'])!.value, '10');

        // Dismiss / reopen on Alice and remove the cell.
        await _rightClick(tester, tester.getCenter(find.text('Alice')));
        await tester.tap(find.text('Remove').first);
        await tester.pumpAndSettle();
        expect(doc.document.nodeAtPath([0, 'name']), isNull);
        expect(doc.undo(), isTrue);
        await tester.pumpAndSettle();
        expect(doc.document.nodeAtPath([0, 'name'])!.value, 'Alice');
      },
    );

    testWidgets('right-clicking a cell in view mode opens viewer cell menu', (
      tester,
    ) async {
      final doc = JsonDocumentController()..loadValue(records);
      final session = JsonTableSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(document: doc, session: session, readOnly: true),
        ),
      );
      await tester.pumpAndSettle();

      await _rightClick(tester, tester.getCenter(find.text('Alice')));
      expect(find.text('Copy Value'), findsOneWidget);
      expect(find.text('Show full value'), findsOneWidget);
      expect(find.text('Copy JSON Path'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.text('Copy row'),
        ),
        findsOneWidget,
      );
      expect(find.text('Edit value'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });

    testWidgets(
      'right-clicking index cell opens Table row menu and Insert before places row at index 0',
      (tester) async {
        final doc = JsonDocumentController()..loadValue(records);
        final session = JsonTableSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTable.controlled(
              document: doc,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final index0 = find.byKey(const ValueKey('jsonTableRowIndex')).first;
        await _rightClick(tester, tester.getCenter(index0));
        expect(find.text('Insert before'), findsOneWidget);
        expect(find.text('Insert after'), findsOneWidget);
        expect(find.text('Duplicate'), findsOneWidget);
        expect(find.text('Copy JSON'), findsOneWidget);

        await tester.tap(find.text('Insert before'));
        await tester.pumpAndSettle();
        expect(doc.document.root!.childCount, 3);
        expect(doc.document.nodeAtPath([0])!.childCount, 0);
        expect(doc.document.nodeAtPath([1, 'name'])!.value, 'Alice');
      },
    );

    testWidgets(
      'cell-editing toolbar matches JsonEditorToolbar height across sizes',
      (tester) async {
        for (final metrics in [JsonEditorMetrics.xs, JsonEditorMetrics.lg]) {
          final doc = JsonDocumentController()..loadValue(records);
          final session = JsonTableSession(document: doc);
          addTearDown(() {
            session.dispose();
            doc.dispose();
          });

          await tester.pumpWidget(
            _wrap(
              JsonTable.controlled(
                document: doc,
                session: session,
                readOnly: false,
                style: JsonEditorStyle(metrics: metrics),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final toolbarHeight = tester
              .getSize(find.byType(JsonEditorToolbar))
              .height;
          await tester.tap(find.text('Alice'));
          await tester.pumpAndSettle();

          final applyButton = find.widgetWithText(JsonEditorButton, 'Apply');
          expect(applyButton, findsOneWidget);
          final editingBar = find.ancestor(
            of: applyButton,
            matching: find.byType(Container),
          );
          expect(tester.getSize(editingBar.first).height, toolbarHeight);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
        }
      },
    );
  });
}
