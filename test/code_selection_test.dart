import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Pretty text of 1,000 one-line items: far more than the mounted window.
final _large = JsonDocument.fromValue({
  'items': [for (var i = 0; i < 1000; i++) 'row $i'],
}).encode(indent: '  ');

const _field = ValueKey('jsonCodeField');
const _list = ValueKey('jsonCodeList');

late String? _copied;

Future<JsonCodeSession> _pump(
  WidgetTester tester,
  String source, {
  required bool readOnly,
  TargetPlatform platform = TargetPlatform.linux,
}) async {
  _copied = null;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        _copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    },
  );
  final document = JsonDocumentController()..load(source);
  final session = JsonCodeSession(document: document);
  addTearDown(document.dispose);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: platform),
      home: Scaffold(
        body: SizedBox(
          width: 700,
          height: 500,
          child: JsonCode.controlled(
            document: document,
            session: session,
            readOnly: readOnly,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return session;
}

RenderEditable _editable(WidgetTester tester) => tester
    .state<EditableTextState>(find.byType(EditableText).last)
    .renderEditable;

/// Global position of the character at [column] of the one-based [line], in
/// a document whose lines are all visible rows.
Offset _at(WidgetTester tester, int line, int column) {
  final editable = _editable(tester);
  final list = tester.getTopLeft(find.byKey(_list));
  final scroll = tester
      .widget<CustomScrollView>(find.byKey(_list))
      .controller!
      .offset;
  final advance = editable
      .getLocalRectForCaret(const TextPosition(offset: 1))
      .left;
  return Offset(
    editable.localToGlobal(Offset.zero).dx + advance * column + 1,
    list.dy - scroll + (line - 0.5) * editable.preferredLineHeight,
  );
}

Future<void> _chord(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Future<void> _drag(WidgetTester tester, Offset from, Offset to) async {
  final gesture = await tester.startGesture(
    from,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump(kDoubleTapTimeout);
  for (var step = 1; step <= 4; step++) {
    await gesture.moveTo(Offset.lerp(from, to, step / 4)!);
    await tester.pump();
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

Future<void> _click(WidgetTester tester, Offset position) async {
  await tester.tapAt(position, kind: PointerDeviceKind.mouse);
  await tester.pump(const Duration(milliseconds: 40));
}

void main() {
  for (final readOnly in [true, false]) {
    group(readOnly ? 'read-only' : 'editable', () {
      for (final (name, source) in [
        ('small', '{\n  "a": 1,\n  "b": [\n    2,\n    3\n  ]\n}'),
        ('large', _large),
      ]) {
        testWidgets('Select all copies the whole $name document', (
          tester,
        ) async {
          await _pump(tester, source, readOnly: readOnly);
          await _click(tester, _at(tester, 2, 4));
          await tester.pumpAndSettle();
          await _chord(tester, LogicalKeyboardKey.keyA);
          await _chord(tester, LogicalKeyboardKey.keyC);
          expect(_copied, source);
        });

        testWidgets('the first drag selects lines of a $name document', (
          tester,
        ) async {
          await _pump(tester, source, readOnly: readOnly);
          await _drag(tester, _at(tester, 2, 2), _at(tester, 4, 5));
          await _chord(tester, LogicalKeyboardKey.keyC);
          final lines = source.split('\n');
          expect(
            _copied,
            '${lines[1].substring(2)}\n${lines[2]}\n'
            '${lines[3].substring(0, 5)}',
          );
        });
      }

      testWidgets('a drag held below the pane keeps scrolling and selecting', (
        tester,
      ) async {
        await _pump(tester, _large, readOnly: readOnly);
        final start = _at(tester, 2, 2);
        final gesture = await tester.startGesture(
          start,
          kind: PointerDeviceKind.mouse,
        );
        final list = tester.getRect(find.byKey(_list));
        await gesture.moveTo(Offset(start.dx, list.bottom + 150));
        // Far past the 240 lines mounted at once.
        for (var i = 0; i < 200; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await tester.pumpAndSettle();
        await _chord(tester, LogicalKeyboardKey.keyC);
        expect(_copied!.split('\n').length, greaterThan(300));
        expect(_copied, startsWith('"items": ['));
        expect(_large, contains(_copied!));

        // Shift+click after scrolling back shrinks the selection.
        final scroll = tester
            .widget<CustomScrollView>(find.byKey(_list))
            .controller!;
        scroll.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await _click(tester, _at(tester, 3, 6));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        await _chord(tester, LogicalKeyboardKey.keyC);
        expect(_copied, '"items": [\n    "r');
      });

      testWidgets('double and triple click select a word and a line', (
        tester,
      ) async {
        await _pump(tester, _large, readOnly: readOnly);
        await tester.pump(kDoubleTapTimeout);
        final word = _at(tester, 2, 5);
        await _click(tester, word);
        await _click(tester, word);
        await _chord(tester, LogicalKeyboardKey.keyC);
        expect(_copied, 'items');
        await tester.pump(kDoubleTapTimeout);
        for (var i = 0; i < 3; i++) {
          await _click(tester, word);
        }
        await _chord(tester, LogicalKeyboardKey.keyC);
        expect(_copied, '  "items": [\n');
      });

      testWidgets('a selection over a folded region copies the hidden lines', (
        tester,
      ) async {
        await _pump(tester, _large, readOnly: readOnly);
        await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
        await tester.pumpAndSettle();
        await _chord(tester, LogicalKeyboardKey.keyA);
        await tester.tapAt(_at(tester, 1, 0), kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        await _drag(tester, _at(tester, 1, 0), _at(tester, 3, 1));
        await _chord(tester, LogicalKeyboardKey.keyC);
        expect(_copied, _large);
      });
    });
  }

  testWidgets('read-only text ignores cutting, pasting, and typing', (
    tester,
  ) async {
    final session = await _pump(tester, _large, readOnly: true);
    await _click(tester, _at(tester, 2, 4));
    await _chord(tester, LogicalKeyboardKey.keyA);
    await _chord(tester, LogicalKeyboardKey.keyX);
    await _chord(tester, LogicalKeyboardKey.keyV);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1, character: '1');
    await tester.pumpAndSettle();
    expect(session.copyTargetText(), _large);
    expect(session.hasDraft, isFalse);
    expect(
      _large,
      startsWith(tester.widget<TextField>(find.byKey(_field)).controller!.text),
    );
  });

  testWidgets('the touch menu selects and copies past the mounted window', (
    tester,
  ) async {
    await _pump(
      tester,
      _large,
      readOnly: true,
      platform: TargetPlatform.android,
    );
    await tester.longPressAt(_at(tester, 3, 6));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(_copied, 'row');

    await tester.longPressAt(_at(tester, 3, 6));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    await _chord(tester, LogicalKeyboardKey.keyC);
    expect(_copied, _large);
  });

  testWidgets('Tree text selection copies one row per line', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: JsonTree(
            data: {'a': 1, 'b': 'two', 'c': true},
            options: JsonTreeOptions(enableTextSelection: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Finder row(String text) => find.textContaining(text, findRichText: true);
    await _drag(
      tester,
      tester.getTopLeft(row('a : 1')) + const Offset(1, 8),
      tester.getBottomRight(row('c : true')) + const Offset(-1, -4),
    );
    await _chord(tester, LogicalKeyboardKey.keyC);
    expect(copied, 'a : 1\nb : "two"\nc : true');
  });
}
