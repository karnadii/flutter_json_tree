import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';

Widget _wrap(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Directionality(
        textDirection: direction,
        child: Scaffold(body: SizedBox(height: 400, child: child)),
      ),
    );

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..loadValue(data);

String _fieldText(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
    .controller!
    .text;

Future<void> _setCaret(WidgetTester tester, int offset) async {
  final field = tester.widget<TextField>(
    find.byKey(const ValueKey('jsonCodeField')),
  );
  field.controller!.selection = TextSelection.collapsed(offset: offset);
  await tester.pump();
}

Future<void> _sendEnter(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pump();
}

/// The code as displayed, with folded content left out.
String _shownText(WidgetTester tester) {
  final field = find.byKey(const ValueKey('jsonCodeField'));
  return tester
      .widget<TextField>(field)
      .controller!
      .buildTextSpan(context: tester.element(field), withComposing: false)
      .toPlainText();
}

double _lineHeight(WidgetTester tester) => tester
    .state<EditableTextState>(find.byType(EditableText))
    .renderEditable
    .preferredLineHeight;

void main() {
  group('Phase 4: Code guides and indentation', () {
    testWidgets('viewer paints indent guides only when enabled', (
      tester,
    ) async {
      final controller = _controller({
        'a': {
          'b': [1, 2],
        },
      });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: true,
            options: const JsonCodeOptions(
              indentSpaces: 4,
              showIndentGuides: false,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonCodeIndentGuides')), findsNothing);

      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: true,
            options: const JsonCodeOptions(indentSpaces: 4),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonCodeIndentGuides')), findsWidgets);
    });

    testWidgets(
      'viewer reindents text and search offsets when options change',
      (tester) async {
        final controller = _controller({
          'outer': {'inner': 1},
          'target': 2,
        });
        addTearDown(controller.dispose);
        final session = JsonCodeSession(document: controller);
        addTearDown(session.dispose);

        Widget viewer(int indentSpaces) => _wrap(
          JsonCode.controlled(
            document: controller,
            session: session,
            options: JsonCodeOptions(indentSpaces: indentSpaces),
          ),
        );

        await tester.pumpWidget(viewer(2));
        session.search('target');
        await tester.pumpAndSettle();
        final oldOffset = session.searchMatches.single.start;
        expect(_shownText(tester), contains('\n  "target": 2'));
        await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
        await tester.pump();
        expect(_shownText(tester), isNot(contains('inner')));

        await tester.pumpWidget(viewer(4));
        await tester.pumpAndSettle();
        expect(_shownText(tester), contains('\n    "target": 2'));
        expect(_shownText(tester), isNot(contains('inner')));
        final newOffset = session.searchMatches.single.start;
        expect(newOffset, greaterThan(oldOffset));
        expect(newOffset, session.copyTargetText()!.indexOf('target'));
      },
    );

    testWidgets('editor paints guides and tolerates incomplete drafts', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            options: const JsonCodeOptions(showIndentGuides: true),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('jsonCodeIndentGuides')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n  "a": ',
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonCodeIndentGuides')), findsWidgets);
    });

    testWidgets('Enter preserves indentation and adds a level after {', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: controller, readOnly: false)),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n    "a": 1\n}',
      );
      await tester.pump();
      // Caret just after the opening brace.
      await _setCaret(tester, 1);
      await _sendEnter(tester);
      expect(_fieldText(tester), '{\n  \n    "a": 1\n}');
      // Caret at the start of the indented line's content: the full
      // indentation is preserved.
      final offset = _fieldText(tester).indexOf('"a"');
      await _setCaret(tester, offset);
      await _sendEnter(tester);
      expect(_fieldText(tester), '{\n  \n    \n    "a": 1\n}');
    });

    testWidgets('Enter inside a string adds no level', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: controller, readOnly: false)),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '["{"]',
      );
      await tester.pump();
      await _setCaret(tester, 3); // just after { inside the string
      await _sendEnter(tester);
      expect(_fieldText(tester), '["{\n"]');
    });

    testWidgets('autoIndent false leaves Enter to the platform', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            options: const JsonCodeOptions(autoIndent: false),
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n    "a": 1\n}',
      );
      await tester.pump();
      await _setCaret(tester, 1);
      await _sendEnter(tester);
      expect(_fieldText(tester), '{\n\n    "a": 1\n}');
    });

    testWidgets('Tab indents and Shift+Tab outdents multi-line selections', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            options: const JsonCodeOptions(tabIndents: true, indentSpaces: 2),
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n  "a": 1,\n  "b": 2\n}',
      );
      await tester.pump();
      // Signal [enterText] may record undo history; clear by reverting via
      // selecting all draft lines directly.
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonCodeField')),
      );
      final text = field.controller!.text;
      field.controller!.selection = TextSelection(
        baseOffset: text.indexOf('"a"'),
        extentOffset: text.indexOf('"b"') + 1,
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_fieldText(tester), '{\n    "a": 1,\n    "b": 2\n}');

      // One local typing-undo step undoes the whole indent command.
      await tester.tap(find.byTooltip('Undo typing'));
      await tester.pump();
      expect(_fieldText(tester), '{\n  "a": 1,\n  "b": 2\n}');

      // Indent again, then Shift+Tab outdents both lines in one step.
      field.controller!.selection = TextSelection(
        baseOffset: text.indexOf('"a"'),
        extentOffset: text.indexOf('"b"') + 1,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_fieldText(tester), contains('    "a"'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pump();
      expect(_fieldText(tester), '{\n  "a": 1,\n  "b": 2\n}');
    });

    testWidgets('Tab with collapsed caret inserts one level', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            options: const JsonCodeOptions(tabIndents: true, indentSpaces: 2),
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n"a": 1\n}',
      );
      await tester.pump();
      await _setCaret(tester, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_fieldText(tester), '{\n  "a": 1\n}');
    });

    testWidgets('tabIndents false keeps focus traversal', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            options: const JsonCodeOptions(tabIndents: false),
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n"a": 1\n}',
      );
      await tester.pump();
      await _setCaret(tester, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      // Text unchanged: Tab was not captured as indentation.
      expect(_fieldText(tester), '{\n"a": 1\n}');
    });

    testWidgets('guides paint under RTL directionality', (tester) async {
      final controller = _controller({
        'a': {'b': 1},
      });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            options: const JsonCodeOptions(showIndentGuides: true),
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('jsonCodeIndentGuides')),
        findsOneWidget,
      );
      // JSON source stays left-to-right inside the RTL layout.
      expect(
        Directionality.of(
          tester.element(find.byKey(const ValueKey('jsonCodeField'))),
        ),
        TextDirection.ltr,
      );
    });

    testWidgets('tree indent width has zero effect on Code output', (
      tester,
    ) async {
      Future<String> codeText(double treeIndent) async {
        final controller = _controller({
          'a': {'b': 1},
        });
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(
            JsonEditor.controlled(
              controller: JsonEditorController(
                document: controller,
                initialMode: JsonEditorMode.code,
              ),
              readOnly: false,
              treeOptions: JsonTreeOptions(indentWidth: treeIndent),
              codeOptions: const JsonCodeOptions(indentSpaces: 2),
            ),
          ),
        );
        await tester.pump();
        final text = _fieldText(tester);
        return text;
      }

      final narrow = await codeText(8);
      final wide = await codeText(40);
      expect(narrow, wide);
      expect(narrow, contains('\n  "a"'));
    });

    testWidgets('Enter as the first edit refreshes the typing-undo control', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: controller, readOnly: false)),
      );
      await tester.pump();
      expect(find.byTooltip('Undo typing'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
      await tester.pump();
      await _sendEnter(tester);
      expect(find.byTooltip('Undo typing'), findsOneWidget);
    });

    Future<void> sendCtrlZ(
      WidgetTester tester, {
      LogicalKeyboardKey key = LogicalKeyboardKey.keyZ,
      bool shift = false,
    }) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
    }

    testWidgets(
      'Ctrl+Z falls back to document history when draft is pristine',
      (tester) async {
        final controller = _controller({'a': 1});
        addTearDown(controller.dispose);
        final aId = controller.document.nodeAtPath(['a'])!.id;
        expect(controller.setValue(aId, 2).applied, isTrue);
        await tester.pumpWidget(
          _wrap(JsonCode.controlled(document: controller, readOnly: false)),
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
        await tester.pump();

        await sendCtrlZ(tester);
        await tester.pumpAndSettle();
        expect(controller.toJson(), {'a': 1});
      },
    );

    testWidgets('Ctrl+Z undoes typing once, Ctrl+Y redoes it', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: false,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 7}',
      );
      await tester.pump();
      expect(find.byTooltip('Undo typing'), findsOneWidget);

      await sendCtrlZ(tester);
      await tester.pumpAndSettle();
      expect(_fieldText(tester), '{\n  "a": 1\n}');
      expect(controller.toJson(), {'a': 1});
      // The single typing step is consumed (no stale native-undo step).
      expect(session.canUndoTyping, isFalse);
      expect(session.canRedoTyping, isTrue);
      expect(find.byTooltip('Undo typing'), findsNothing);

      await sendCtrlZ(tester, key: LogicalKeyboardKey.keyY);
      await tester.pumpAndSettle();
      expect(_fieldText(tester), '{"a": 7}');
      expect(controller.toJson(), {'a': 1});
    });

    testWidgets('viewer guides paint only visible lines with folded regions', (
      tester,
    ) async {
      final controller = _controller({
        'outer': {
          'inner': {'deep': 1},
        },
        'other': 2,
      });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: true,
            options: const JsonCodeOptions(showIndentGuides: true),
          ),
        ),
      );
      await tester.pump();
      final guides = find.byKey(const ValueKey('jsonCodeIndentGuides'));
      int guideLines() {
        final canvas = TestRecordingCanvas();
        tester
            .widget<CustomPaint>(guides)
            .painter!
            .paint(canvas, tester.getSize(guides));
        return canvas.invocations
            .where((call) => call.invocation.memberName == #drawLine)
            .length;
      }

      final unfolded = guideLines();
      expect(unfolded, greaterThan(0));
      expect(
        tester.getSize(guides).height,
        closeTo(8 * _lineHeight(tester), 1),
      );
      expect(_shownText(tester), contains('deep'));
      // Fold the "outer" collection (line 1): its inner lines leave the
      // visible set, so their guides go with them.
      await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
      await tester.pump();
      expect(guideLines(), lessThan(unfolded));
      expect(
        tester.getSize(guides).height,
        closeTo(4 * _lineHeight(tester), 1),
      );
      expect(_shownText(tester), isNot(contains('deep')));
      expect(_shownText(tester), isNot(contains('inner')));
      expect(_shownText(tester), contains('outer'));
      // Unfolding restores the rows and their guides.
      await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
      await tester.pump();
      expect(guideLines(), unfolded);
    });

    testWidgets('editor guides survive folding a region', (tester) async {
      final controller = _controller({
        'outer': {'inner': 'target'},
      });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            options: const JsonCodeOptions(showIndentGuides: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('jsonCodeIndentGuides')),
        findsOneWidget,
      );
      // The draft source keeps the folded text; only display hides it.
      expect(_fieldText(tester), contains('target'));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'guides and Enter/Tab work at text scale 2.0 with a custom monospace font',
      (tester) async {
        final controller = _controller({
          'a': {'b': 1},
        });
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 900,
                height: 700,
                child: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(2.0),
                  ),
                  child: JsonCode.controlled(
                    document: controller,
                    readOnly: false,
                    style: const JsonEditorStyle(
                      metrics: JsonEditorMetrics(fontFamily: 'CustomMonoXYZ'),
                    ),
                    options: const JsonCodeOptions(
                      indentSpaces: 2,
                      showIndentGuides: true,
                      tabIndents: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('jsonCodeIndentGuides')),
          findsWidgets,
        );
        expect(_fieldText(tester), contains('\n  "a"'));
        await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
        await tester.pump();
        // Enter after the opening brace adds one 2-space level.
        await _setCaret(tester, 1);
        await _sendEnter(tester);
        expect(_fieldText(tester), '{\n  \n  "a": {\n    "b": 1\n  }\n}');
        // Tab at the collapsed caret inserts one level before "b".
        await _setCaret(tester, _fieldText(tester).indexOf('"b"'));
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(_fieldText(tester), contains('      "b"'));
        expect(tester.takeException(), isNull);
      },
    );

    for (final readOnly in [true, false]) {
      testWidgets('guides align with rendered spaces (readOnly: $readOnly)', (
        tester,
      ) async {
        final controller = _controller({
          'a': {
            'b': {
              'c': {'deep': 1},
            },
          },
        });
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(
            JsonCode.controlled(
              document: controller,
              readOnly: readOnly,
              options: const JsonCodeOptions(
                indentSpaces: 2,
                indentGuideStyle: JsonEditorGuideStyle(
                  pattern: JsonEditorGuidePattern.solid,
                ),
              ),
            ),
          ),
        );

        final text = tester
            .state<EditableTextState>(find.byType(EditableText))
            .renderEditable;
        final start = _fieldText(tester).indexOf('        "deep"');
        final boxes = text.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + 6),
        );
        final guides = tester.widget<CustomPaint>(
          find.byKey(const ValueKey('jsonCodeIndentGuides')),
        );

        final guideBox = tester.renderObject<RenderBox>(find.byWidget(guides));
        final canvas = TestRecordingCanvas();
        guides.painter!.paint(canvas, guideBox.size);
        final guideXs = canvas.invocations
            .where((call) => call.invocation.memberName == #drawLine)
            .map((call) => call.invocation.positionalArguments.first as Offset)
            .map((point) => guideBox.localToGlobal(point).dx);
        final textX = text.localToGlobal(Offset(boxes.last.right, 0)).dx;
        expect(
          guideXs.reduce((a, b) => a > b ? a : b),
          closeTo(textX + 0.5, 0.1),
        );
      });
    }

    testWidgets('editor guides stay aligned after horizontal scrolling', (
      tester,
    ) async {
      final controller = _controller({
        'a': {'b': 'x' * 100},
      });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            options: const JsonCodeOptions(showIndentGuides: true),
          ),
        ),
      );
      await tester.pump();
      final guides = find.byKey(const ValueKey('jsonCodeIndentGuides'));
      final field = find.byKey(const ValueKey('jsonCodeField'));
      expect(guides, findsOneWidget);
      final fieldLeftBefore = tester.getRect(field).left;
      final relativeBefore = tester.getRect(guides).left - fieldLeftBefore;
      // Scroll the horizontal editor viewport toward the long line.
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(-400, 0),
      );
      await tester.pump();
      final fieldLeftAfter = tester.getRect(field).left;
      expect(fieldLeftAfter, lessThan(fieldLeftBefore - 50));
      final relativeAfter = tester.getRect(guides).left - fieldLeftAfter;
      // Guides are painted in content coordinates inside the same scroll
      // view, so their offset from the text must not drift when scrolled.
      expect(relativeAfter, closeTo(relativeBefore, 2.0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Enter replaces a multi-line selection', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: controller, readOnly: false)),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n    "a": 1,\n    "b": 2\n}',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonCodeField')),
      );
      final text = field.controller!.text;
      final start = text.indexOf('1,');
      final end = text.indexOf('2');
      field.controller!.selection = TextSelection(
        baseOffset: start,
        extentOffset: end,
      );
      await tester.pump();
      await _sendEnter(tester);
      // The span from the "1" up to (not including) the "2" is replaced
      // by a newline carrying line 1's indentation; the caret lands
      // right after the inserted newline and indentation.
      expect(_fieldText(tester), '{\n    "a": \n    2\n}');
      expect(field.controller!.selection.extentOffset, start + 5);
      expect(field.controller!.selection.isCollapsed, isTrue);
    });

    testWidgets(
      'Tab and Shift+Tab ignore the last line when selection ends at column 0',
      (tester) async {
        final controller = _controller({'a': 1});
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(
            JsonCode.controlled(
              document: controller,
              readOnly: false,
              options: const JsonCodeOptions(tabIndents: true, indentSpaces: 2),
            ),
          ),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('jsonCodeField')),
          '{\n  "a": 1,\n  "b": 2\n}',
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
        await tester.pump();
        final field = tester.widget<TextField>(
          find.byKey(const ValueKey('jsonCodeField')),
        );

        void selectEndingAtColumnZero() {
          final text = field.controller!.text;
          field.controller!.selection = TextSelection(
            baseOffset: text.indexOf('"a"'),
            // Column 0 of the "b" line (its first leading space).
            extentOffset: text.indexOf('"b"') - 2,
          );
        }

        selectEndingAtColumnZero();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        // Only the "a" line is indented; the "b" line ends the selection
        // at its column 0 and is not touched.
        expect(_fieldText(tester), '{\n    "a": 1,\n  "b": 2\n}');

        selectEndingAtColumnZero();
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
        await tester.pump();
        expect(_fieldText(tester), '{\n  "a": 1,\n  "b": 2\n}');
      },
    );

    testWidgets(
      'IME composing text is not corrupted or committed by Enter or Tab',
      (tester) async {
        final controller = _controller({'a': 1});
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(
            JsonCode.controlled(
              document: controller,
              readOnly: false,
              options: const JsonCodeOptions(tabIndents: true),
            ),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
        await tester.pump();
        final field = tester.widget<TextField>(
          find.byKey(const ValueKey('jsonCodeField')),
        );
        // Simulate an IME composition: "x" being composed after the 1.
        final composedText = _fieldText(tester).replaceFirst('1', '1x');
        final xOffset = composedText.indexOf('x');
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: composedText,
            selection: TextSelection.collapsed(offset: xOffset + 1),
            composing: TextRange(start: xOffset, end: xOffset + 1),
          ),
        );
        await tester.pump();
        expect(field.controller!.text, composedText);
        expect(field.controller!.value.composing.isValid, isTrue);
        expect(field.controller!.value.composing.isCollapsed, isFalse);

        // Enter must leave the composition untouched (no auto-indent, no
        // newline commit).
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(field.controller!.text, composedText);
        expect(
          field.controller!.value.composing,
          TextRange(start: xOffset, end: xOffset + 1),
        );

        // Tab must neither indent nor move focus away mid-composition.
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(field.controller!.text, composedText);
        expect(
          field.controller!.value.composing,
          TextRange(start: xOffset, end: xOffset + 1),
        );
        expect(field.focusNode!.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
