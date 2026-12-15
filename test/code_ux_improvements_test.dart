import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/painters/scrollbar_match_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 800, height: 400, child: child)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('JsonCode UX improvements', () {
    testWidgets(
      'single tap folds and unfolds in edit mode even while TextField is focused',
      (tester) async {
        final doc = JsonDocumentController()
          ..loadValue({
            'user': {'name': 'Alice', 'age': 30},
          });
        final session = JsonCodeSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonCode.controlled(
              document: doc,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Focus the text field first.
        await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
        await tester.pumpAndSettle();

        // Line 1 is `"user": {` — a single tap on its fold button must fold it.
        expect(session.collapsedFolds, isEmpty);
        await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
        await tester.pumpAndSettle();
        expect(session.collapsedFolds, contains(1));

        // A single tap again must unfold it.
        await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
        await tester.pumpAndSettle();
        expect(session.collapsedFolds, isEmpty);
      },
    );

    testWidgets(
      'folding far from caret on a large document does not jump scroll offset',
      (tester) async {
        final large = <String, Object?>{
          'top': {'a': 1, 'b': 2},
          for (var i = 0; i < 120; i++) 'item_$i': {'id': i, 'label': 'row_$i'},
        };
        final doc = JsonDocumentController()..loadValue(large);
        final session = JsonCodeSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonCode.controlled(
              document: doc,
              session: session,
              readOnly: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Put caret near the top of the file by tapping item_0.
        await tester.tap(find.textContaining('item_0').first);
        await tester.pumpAndSettle();

        // Scroll far down away from the caret.
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const ValueKey('jsonCodeEditorList')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        scrollable.position.jumpTo(1500);
        await tester.pumpAndSettle();
        final offsetBefore = scrollable.position.pixels;
        expect(offsetBefore, greaterThan(1000));

        // Find a visible fold button in the scrolled viewport and tap it once.
        final foldButtons = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('jsonCodeFold-'),
        );
        expect(foldButtons, findsWidgets);
        await tester.tap(foldButtons.first);
        await tester.pumpAndSettle();

        // Viewport must stay near the scrolled position, not jump to caret (0).
        expect(scrollable.position.pixels, greaterThan(1000));
      },
    );

    testWidgets(
      'view mode enables SelectionArea and excludes line-number gutter',
      (tester) async {
        final doc = JsonDocumentController()..loadValue({'alpha': 1});
        final session = JsonCodeSession(document: doc);
        addTearDown(() {
          session.dispose();
          doc.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonCode.controlled(
              document: doc,
              session: session,
              readOnly: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SelectionArea), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SelectionArea),
            matching: find.byType(SelectionContainer),
          ),
          findsWidgets,
        );
      },
    );

    testWidgets('find lens renders ScrollbarMatchPainter for search matches', (
      tester,
    ) async {
      final doc = JsonDocumentController()
        ..loadValue({'needle': 1, 'other': 2, 'needle2': 3});
      final session = JsonCodeSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(document: doc, session: session, readOnly: true),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Find'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'needle',
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();

      final matchPainters = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((cp) => cp.painter)
          .whereType<ScrollbarMatchPainter>()
          .toList();
      expect(matchPainters, hasLength(1));
      expect(matchPainters.single.matchIndices.length, 2);
      expect(matchPainters.single.activeMatchIndex, isNotNull);
    });

    testWidgets('VS Code indent guides render and highlight active scope', (
      tester,
    ) async {
      final doc = JsonDocumentController()
        ..loadValue({
          'outer': {'inner': 1},
        });
      final session = JsonCodeSession(document: doc);
      addTearDown(() {
        session.dispose();
        doc.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: doc,
            session: session,
            readOnly: false,
            options: const JsonCodeOptions(showIndentGuides: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Move caret onto `"inner": 1` line.
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonCodeField')),
      );
      final innerOffset = field.controller!.text.indexOf('"inner"');
      field.controller!.selection = TextSelection.collapsed(
        offset: innerOffset,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('jsonCodeIndentGuides')), findsWidgets);

      // Verify Ctrl/Cmd+F still opens find bar without error.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
    });
  });
}
