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
    JsonDocumentController()..load(data);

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
            options: const JsonCodeOptions(indentSpaces: 4),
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
            options: const JsonCodeOptions(
              indentSpaces: 4,
              showIndentGuides: true,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonCodeIndentGuides')), findsWidgets);
    });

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
      expect(_fieldText(tester), '{\n    \n    "a": 1\n}');
      // Caret at the start of the indented line's content: the full
      // indentation is preserved.
      final offset = _fieldText(tester).indexOf('"a"');
      await _setCaret(tester, offset);
      await _sendEnter(tester);
      expect(_fieldText(tester), '{\n    \n    \n    "a": 1\n}');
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

    testWidgets('Tab keeps focus traversal by default', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: controller, readOnly: false)),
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
      final session = JsonCodeSession();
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
      expect(_fieldText(tester), '{\n    "a": 1\n}');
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
  });
}
