import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/code_perf_counters.dart';
import 'package:flutter_json_tree/src/widgets/json_code.dart'
    show
        debugCodeDisplayRange,
        debugCodeLineCachesMatch,
        debugCompareCodeLineIndex,
        debugCompareCodeLineSequence;

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SizedBox(width: 1200, height: 800, child: child)),
);

List<Map<String, Object?>> _data() => [
  for (var i = 0; i < 400; i++) {'i': i, 'label': 'item $i'},
];

void main() {
  test('typing history retains changed text, not full snapshots', () {
    final document = JsonDocumentController();
    addTearDown(document.dispose);
    final session = JsonCodeSession(document: document);
    addTearDown(session.dispose);
    final big = StringBuffer('[0');
    for (var i = 1; i < 120000; i++) {
      big.write(',$i');
    }
    big.write(']');
    var value = TextEditingValue(
      text: big.toString(),
      selection: const TextSelection.collapsed(offset: 0),
    );
    final expected = <TextEditingValue>[value];
    for (var i = 0; i < 200; i++) {
      final offset = 1 + i * 2;
      final next = TextEditingValue(
        text: value.text.replaceRange(offset, offset, 'x'),
        selection: TextSelection.collapsed(offset: offset + 1),
      );
      session.recordTypingUndo(value, next);
      expected.add(next);
      value = next;
    }
    expect(expected.last.text.length, greaterThan(500000));
    expect(session.typingHistoryRetainedChars, lessThan(5000));
    expect(
      session.typingHistoryRetainedChars,
      lessThan(expected.last.text.length),
    );

    // Replay every step backwards and forwards against the snapshots.
    for (var i = expected.length - 2; i >= 0; i--) {
      final undone = session.undoTypingTo(value)!;
      expect(undone, expected[i]);
      value = undone;
    }
    expect(session.canUndoTyping, isFalse);
    for (var i = 1; i < expected.length; i++) {
      final redone = session.redoTypingTo(value)!;
      expect(redone, expected[i]);
      value = redone;
    }
    expect(session.canRedoTyping, isFalse);
    expect(value, expected.last);

    // A fresh edit clears redo, exactly like full snapshots did.
    session.undoTypingTo(value);
    session.recordTypingUndo(value, value.copyWith(text: '${value.text} '));
    expect(session.canRedoTyping, isFalse);
  });

  testWidgets('caret moves with unchanged folds rebuild no line caches', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = JsonDocumentController()..loadValue(_data());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    expect(field, findsOneWidget);
    final textController = tester.widget<TextField>(field).controller!;

    // Warm every derived cache once.
    textController.selection = const TextSelection.collapsed(offset: 20);
    await tester.pumpAndSettle();
    JsonCodePerfCounters.reset();

    for (var i = 1; i <= 10; i++) {
      textController.selection = TextSelection.collapsed(offset: 20 + i);
      await tester.pump();
    }
    expect(
      JsonCodePerfCounters.syntaxDecodes,
      0,
      reason: 'selection-only moves must not rescan draft syntax',
    );
    expect(JsonCodePerfCounters.visibleLineBuilds, 0);
    expect(JsonCodePerfCounters.longestLineScans, 0);
  });

  testWidgets('replacing a fold with another of equal count refreshes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = JsonDocumentController()
      ..loadValue({
        'first': {
          'nested': {'x': 1, 'y': 2},
          for (var i = 0; i < 100; i++) 'key$i': i,
        },
        'second': {'only': 1},
      });
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(JsonCode.controlled(document: controller, readOnly: true)),
    );
    await tester.pump();

    ScrollPosition position() {
      final scrollable = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      return tester.state<ScrollableState>(scrollable).position;
    }

    List<String> foldKeys() => [
      for (final widget in tester.widgetList<InkWell>(find.byType(InkWell)))
        if (widget.key case final ValueKey<String> key)
          if (key.value.startsWith('jsonCodeFold-')) key.value,
    ];

    // Line 0 folds the whole document; the next rows are the outer object
    // and the small nested one, both built in this viewport.
    final keys = foldKeys().where((k) => k != 'jsonCodeFold-0').toList();
    expect(keys.length, greaterThanOrEqualTo(2));
    final outer = keys[0];
    final nested = keys[1];

    await tester.tap(find.byKey(ValueKey(nested)));
    await tester.pump();
    final nestedFoldExtent = position().maxScrollExtent;

    // Swap: expand the nested fold and collapse the outer one before the
    // next frame. The collapsed count is unchanged, so a cache keyed only
    // by count would show the stale mapping.
    await tester.tap(find.byKey(ValueKey(nested)));
    await tester.tap(find.byKey(ValueKey(outer)));
    await tester.pump();
    expect(position().maxScrollExtent, lessThan(nestedFoldExtent));
  });

  testWidgets('a minified multi-hundred-kB line mounts a bounded field', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = JsonDocumentController()
      ..loadValue({'big': 'x' * 150000});
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    expect(field, findsOneWidget);
    final textController = tester.widget<TextField>(field).controller!;
    expect(textController.text.length, lessThanOrEqualTo(64 * 1024));
    expect(
      textController.text.length,
      lessThan(controller.document.encode(indent: '    ').length),
    );

    // The full draft stays available to headless commands.
    textController.selection = const TextSelection.collapsed(offset: 30);
    await tester.pump();
    expect(session.draft, isNotNull);
    expect(session.draft!.text.length, greaterThan(64 * 1024));
  });

  testWidgets('viewer scrolling rebuilds no line caches', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = JsonDocumentController()..loadValue(_data());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(JsonCode.controlled(document: controller, readOnly: true)),
    );
    await tester.pumpAndSettle();
    final scrollable = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;

    position.jumpTo(position.maxScrollExtent * 0.1);
    await tester.pump();
    JsonCodePerfCounters.reset();
    for (var i = 1; i <= 10; i++) {
      position.jumpTo(position.maxScrollExtent * (i / 20));
      await tester.pump();
    }
    expect(JsonCodePerfCounters.visibleLineBuilds, 0);
    expect(JsonCodePerfCounters.longestLineScans, 0);
  });

  testWidgets('mode restore replays Code state without repeated cache builds', (
    tester,
  ) async {
    _useSurface(tester);
    final controller = JsonDocumentController()..loadValue(_data());
    addTearDown(controller.dispose);
    final editor = JsonEditorController(
      document: controller,
      initialMode: JsonEditorMode.code,
    );
    addTearDown(editor.dispose);
    await tester.pumpWidget(
      _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    expect(field, findsOneWidget);

    // Collapse a fold so the restore has mapping state to replay.
    await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
    await tester.pump();
    expect(editor.codeSession.collapsedFolds, contains(1));

    JsonCodePerfCounters.reset();
    expect(editor.requestMode(JsonEditorMode.tree), isTrue);
    await tester.pumpAndSettle();
    expect(editor.requestMode(JsonEditorMode.code), isTrue);
    await tester.pumpAndSettle();

    // A restore is one fresh text revision: at most one mapping build and
    // one longest-line scan, not one per rebuild of the restored pane.
    expect(JsonCodePerfCounters.visibleLineBuilds, lessThanOrEqualTo(1));
    expect(JsonCodePerfCounters.longestLineScans, lessThanOrEqualTo(1));
    expect(editor.codeSession.collapsedFolds, contains(1));

    // After the restore, caret moves with unchanged folds rebuild nothing.
    final restored = tester.widget<TextField>(
      find.byKey(const ValueKey('jsonCodeField')),
    );
    JsonCodePerfCounters.reset();
    restored.controller!.selection = TextSelection.collapsed(
      offset: restored.controller!.text.length ~/ 2,
    );
    await tester.pump();
    expect(JsonCodePerfCounters.visibleLineBuilds, 0);
    expect(JsonCodePerfCounters.longestLineScans, 0);
  });

  test('incremental line index matches a full scan after seeded edits', () {
    var source =
        '{\n'
        '${[for (var i = 0; i < 50; i++) '  "k$i": [$i, {"n": $i}],'].join('\n')}\n'
        '  "tail": "end"\n}';
    var sawIncremental = false;
    var sawFull = false;
    final random = math.Random(7);
    for (var i = 0; i < 150; i++) {
      final offset = random.nextInt(source.length + 1);
      final after = switch (i % 4) {
        0 => source.replaceRange(offset, offset, 'xy'),
        1 => source.replaceRange(offset, offset, '\n'),
        2 => source.replaceRange(
          offset,
          math.min(offset + 1, source.length),
          '',
        ),
        _ => source.replaceRange(offset, offset, '"'),
      };
      final result = debugCompareCodeLineIndex(source, after);
      expect(result.matches, isTrue, reason: 'edit $i at $offset');
      expect(result.cachesMatch, isTrue, reason: 'caches after $i at $offset');
      sawIncremental |= result.incremental;
      sawFull |= !result.incremental;
      source = after;
    }
    expect(sawIncremental, isTrue);
    expect(sawFull, isTrue);
  });

  test('sequential in-place rebases keep carried caches exact', () {
    final source =
        '{\n'
        '${[for (var i = 0; i < 200; i++) '  "k$i": [$i, {"n": $i}],'].join('\n')}\n'
        '  "tail": "end"\n}';
    final result = debugCompareCodeLineSequence(source, [
      (s) => s.replaceRange(0, 0, 'x'),
      (s) => s.replaceRange(s.length ~/ 2, s.length ~/ 2, 'yz'),
      (s) => s.replaceRange(s.length, s.length, ' '),
      (s) => s.replaceRange(s.indexOf('"k3"'), s.indexOf('"k3"'), 'abc'),
      (s) => s.replaceRange(4, 4, '  '),
    ]);
    expect(result.matches, isTrue);
    expect(result.cachesMatch, isTrue);
  });

  test('cached fold mapping matches a direct recomputation', () {
    const source =
        '{\n'
        '  "a": [\n'
        '    1,\n'
        '    [2, 3],\n'
        '    {"b": 4}\n'
        '  ],\n'
        '  "c": {"d": {"e": 5}}\n'
        '}';
    // Only the root and the array span lines; replacing one fold with another
    // keeps the collapsed count equal while the mapping changes.
    for (final collapsed in [
      <int>[0],
      <int>[0, 1],
      <int>[1],
      <int>[0, 1],
      <int>[],
    ]) {
      expect(
        debugCodeLineCachesMatch(source, collapsed),
        isTrue,
        reason: '$collapsed',
      );
    }
  });

  test('a safe edit rebases only the suffix', () {
    final source = '{\n  "key": "${'x' * 1000}"\n}';
    JsonCodePerfCounters.reset();
    final result = debugCompareCodeLineIndex(
      source,
      source.replaceRange(12, 12, 'abc'),
    );
    expect(result.matches, isTrue);
    expect(result.cachesMatch, isTrue);
    expect(result.incremental, isTrue);
    expect(JsonCodePerfCounters.fullIndexScans, 0);
    expect(JsonCodePerfCounters.suffixOffsetUpdates, greaterThan(0));
  });

  test('display ranges map folded content without materializing the draft', () {
    const source = '[\n1,\n2\n]';
    // The fold opened on line 0 hides source [1, 7); the "]" is at 7.
    expect(source.indexOf(']'), 7);
    const hidden = '\u2060';
    expect(
      debugCodeDisplayRange(source, {0}, 0, source.length),
      '[…${hidden * 5}]',
    );
    // A range starting inside the hidden content keeps mapping one-to-one.
    expect(debugCodeDisplayRange(source, {0}, 2, 5), hidden * 3);
    // A range crossing the ellipsis and the suffix.
    expect(
      debugCodeDisplayRange(source, {0}, 1, source.length),
      '…${hidden * 5}]',
    );
  });

  test('typing undo keeps whole graphemes and composing metadata', () {
    final document = JsonDocumentController();
    addTearDown(document.dispose);
    final session = JsonCodeSession(document: document);
    addTearDown(session.dispose);
    var value = const TextEditingValue(
      text: '{"a": "x"}',
      selection: TextSelection.collapsed(offset: 7),
      composing: TextRange(start: 6, end: 7),
    );
    final expected = <TextEditingValue>[value];
    const steps = [
      '{"a": "😀"}',
      '{"a": "😀e\u0301"}',
      '{"a": "😀e\u0301\\"q\\""}',
      '{\n  "a": [\n    "😀e\u0301\\"q\\"",\n    2\n  ]\n}',
    ];
    for (final text in steps) {
      final next = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      session.recordTypingUndo(value, next);
      expected.add(next);
      value = next;
    }
    for (var i = expected.length - 2; i >= 0; i--) {
      final undone = session.undoTypingTo(value)!;
      expect(undone, expected[i], reason: 'undo to $i');
      value = undone;
    }
    for (var i = 1; i < expected.length; i++) {
      final redone = session.redoTypingTo(value)!;
      expect(redone, expected[i], reason: 'redo to $i');
      value = redone;
    }

    // Replacing an emoji with one sharing its high surrogate is recorded as
    // two whole clusters, never one surrogate half.
    final emoji = JsonCodeSession(document: document);
    addTearDown(emoji.dispose);
    const before = TextEditingValue(
      text: 'a😀b',
      selection: TextSelection.collapsed(offset: 3),
    );
    final after = before.copyWith(
      text: 'a😁b',
      selection: const TextSelection.collapsed(offset: 3),
    );
    emoji.recordTypingUndo(before, after);
    expect(emoji.typingHistoryRetainedChars, 4);
    expect(emoji.undoTypingTo(after), before);
  });

  testWidgets('selection-only moves record no typing history', (tester) async {
    _useSurface(tester);
    final controller = JsonDocumentController()..loadValue(_data());
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('jsonCodeField')),
    );
    JsonCodePerfCounters.reset();
    for (var i = 0; i < 10; i++) {
      field.controller!.selection = TextSelection.collapsed(offset: 20 + i);
      await tester.pump();
    }
    expect(JsonCodePerfCounters.textChanges, 0);
    expect(JsonCodePerfCounters.selectionChanges, greaterThan(0));
    expect(JsonCodePerfCounters.syntaxDecodes, 0);
    expect(
      JsonCodePerfCounters.windowSyncs,
      0,
      reason: 'selection moves inside the window never re-slice it',
    );
    expect(session.canUndoTyping, isFalse);
    expect(session.typingHistoryRetainedChars, 0);
  });

  testWidgets('a single long line reaches and edits its far end', (
    tester,
  ) async {
    _useSurface(tester);
    final source = '${'x' * 200000}TAILMARKER';
    final controller = JsonDocumentController()..loadValue({'big': source});
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    final window = tester.widget<TextField>(field).controller!;
    final draft = controller.document.encode(indent: '  ');
    expect(window.text, isNot(contains('TAILMARKER')));

    // Horizontal scrolling reaches the far end and moves the edit window
    // exactly once, after the settle delay.
    JsonCodePerfCounters.reset();
    final position = _horizontalPosition(
      tester,
      const ValueKey('jsonCodeList'),
    );
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(window.text, contains('TAILMARKER'));
    expect(JsonCodePerfCounters.windowSyncs, 1);
    await tester.pump();
    expect(JsonCodePerfCounters.windowSyncs, 1);
    _expectGraphemeSlice(window.text, draft, 'far-end window');

    // An edit through the mounted field lands at the far end.
    await tester.enterText(field, '${window.text}Z');
    await tester.pump();
    expect(session.draft, isNotNull);
    expect(session.draft!.text, '${draft}Z'.replaceAll('\n', '\n'));
    expect(session.draft!.text.length, draft.length + 1);
    expect(session.draft!.text.endsWith('Z'), isTrue);

    // And undo restores the exact source.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();
    expect(session.draft!.text, draft);
  });

  testWidgets('the edit window never splits a grapheme cluster', (
    tester,
  ) async {
    // An odd budget forces boundaries inside emoji clusters unless they are
    // snapped outward.
    JsonCodePerfCounters.windowMaxCharsOverride = 101;
    addTearDown(() => JsonCodePerfCounters.windowMaxCharsOverride = null);
    _useSurface(tester);
    final controller = JsonDocumentController()
      ..loadValue({'big': '${'😀' * 400}TAIL'});
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    final window = tester.widget<TextField>(field).controller!;
    final draft = controller.document.encode(indent: '  ');

    void check(String reason) {
      expect(_wellFormedUtf16(window.text), isTrue, reason: reason);
      _expectGraphemeSlice(window.text, draft, reason);
    }

    check('initial window');
    for (final caret in [51, 100]) {
      window.selection = TextSelection.collapsed(offset: caret);
      await tester.pump();
      await tester.pump();
      check('caret $caret');
    }

    // A far search reveal moves the window to the end of the draft.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('jsonFindField')), 'TAIL');
    await tester.pump();
    expect(window.text, contains('TAIL'));
    check('revealed window');
  });

  testWidgets('an oversized composition mounts whole, then re-clamps', (
    tester,
  ) async {
    JsonCodePerfCounters.windowMaxCharsOverride = 100;
    addTearDown(() => JsonCodePerfCounters.windowMaxCharsOverride = null);
    _useSurface(tester);
    final controller = JsonDocumentController()..loadValue({'big': 'a' * 2000});
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    final window = tester.widget<TextField>(field).controller!;
    expect(window.text.length, lessThanOrEqualTo(120));

    // An IME composition larger than the budget is mounted whole instead of
    // being truncated or split.
    final composed = 'b' * 180;
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      ).copyWith(
        text: composed,
        selection: const TextSelection.collapsed(offset: 180),
        composing: const TextRange(start: 0, end: 180),
      ),
    );
    await tester.pump();
    expect(window.value.composing, const TextRange(start: 0, end: 180));
    expect(window.text.length, greaterThanOrEqualTo(180));

    // Committing ends the exception: the field is bounded again.
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: composed,
        selection: const TextSelection.collapsed(offset: 180),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(window.text.length, lessThanOrEqualTo(120));
    expect(window.value.composing, TextRange.empty);

    // The whole composition is one undo step, back to the pre-composition text.
    expect(session.canUndoTyping, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();
    expect(session.draft!.text, controller.document.encode(indent: '  '));
  });

  testWidgets('rows outside the window render a slice of a long line', (
    tester,
  ) async {
    JsonCodePerfCounters.renderedLineMaxCharsOverride = 40;
    JsonCodePerfCounters.renderedLineBlockOverride = 40;
    addTearDown(() {
      JsonCodePerfCounters.renderedLineMaxCharsOverride = null;
      JsonCodePerfCounters.renderedLineBlockOverride = null;
    });
    _useSurface(tester);
    final controller = JsonDocumentController()
      ..loadValue({
        'rows': List.generate(400, (i) => i),
        'big': '${'x' * 8000}MIDDLE${'y' * 8000}',
      });
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(JsonCode.controlled(document: controller, readOnly: true)),
    );
    await tester.pump();
    // The window still sits at the top: the last rows are plain text.
    final vertical = tester
        .widget<CustomScrollView>(find.byKey(const ValueKey('jsonCodeList')))
        .controller!;
    vertical.jumpTo(vertical.position.maxScrollExtent);
    await tester.pump();
    final before = _longestRenderedText(tester);
    expect(before.length, lessThanOrEqualTo(40));
    expect(before, startsWith('  "big": "'));

    // The horizontal extent still covers the whole line.
    final position = _horizontalPosition(
      tester,
      const ValueKey('jsonCodeList'),
    );
    expect(position.maxScrollExtent, greaterThan(100000));
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    final after = _longestRenderedText(tester);
    expect(after, isNot(before));
    expect(after.length, lessThanOrEqualTo(40));
    expect(after, 'y' * 40);
    await tester.pumpAndSettle();
  });

  testWidgets('one syntax decode per draft revision', (tester) async {
    _useSurface(tester);
    final controller = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final window = tester
        .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
        .controller!;
    JsonCodePerfCounters.reset();
    final text = window.text.replaceFirst('1', '2');
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
    await tester.pump();
    expect(
      JsonCodePerfCounters.syntaxDecodes,
      1,
      reason: 'validity, status and pristine share one decode',
    );
  });

  testWidgets('typing at start, middle and end undoes exactly', (tester) async {
    _useSurface(tester);
    final controller = JsonDocumentController()
      ..loadValue({
        'a': [1, 2, 3],
      });
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    final window = tester.widget<TextField>(field).controller!;
    window.selection = const TextSelection.collapsed(offset: 0);
    await tester.pump();
    Future<void> undo() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
    }

    for (final offset in [0, 6, null]) {
      final before = session.draft?.text ?? window.text;
      final caret = offset ?? before.length;
      final inserted = before.replaceRange(caret, caret, 'Z');
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: inserted,
          selection: TextSelection.collapsed(offset: caret + 1),
        ),
      );
      await tester.pump();
      expect(session.draft!.text, inserted, reason: 'insert at $caret');
      await undo();
      expect(session.draft!.text, before, reason: 'undo at $caret');
      // Keep the window whole-draft and the caret where the next insert wants
      // it: undo restored the selection recorded before the edit.
      window.selection = TextSelection.collapsed(
        offset: offset ?? before.length,
      );
      await tester.pump();
    }

    // Invalid intermediate text is reported, then a valid edit clears it.
    final invalid = session.draft!.text.replaceFirst('1', 'oops');
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: invalid,
        selection: const TextSelection.collapsed(offset: 0),
      ),
    );
    await tester.pump();
    expect(
      find.textContaining(JsonEditorStrings.defaults.invalidJson),
      findsOneWidget,
    );
    final valid = session.draft!.text.replaceFirst('oops', '1');
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: valid,
        selection: const TextSelection.collapsed(offset: 0),
      ),
    );
    await tester.pump();
    expect(find.text(JsonEditorStrings.defaults.invalidJson), findsNothing);
  });

  testWidgets('draft validity and divergence match a full-scan reference', (
    tester,
  ) async {
    _useSurface(tester);
    final controller = JsonDocumentController()
      ..loadValue({
        'a': [1, 2, 3],
        'b': 'héllo 😀',
        'c': {'nested': true},
      });
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: controller,
          session: session,
          readOnly: false,
          autofocus: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    final window = tester.widget<TextField>(field).controller!;

    Future<void> submit(String text) async {
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
      );
      await tester.pump();
      expect(session.draft!.text, text);
      expect(
        session.isValid,
        _referenceValid(text),
        reason: 'validity of ${jsonEncode(text)}',
      );
      expect(
        session.isDiverged,
        !_referencePristine(
          text,
          session.baselineDocument ?? controller.document,
        ),
        reason: 'divergence of ${jsonEncode(text)}',
      );
    }

    Future<void> undo() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
    }

    final original = window.text;
    // Start, inside a non-ASCII string, after a surrogate pair, and end.
    final offsets = [
      0,
      original.indexOf('héllo') + 2,
      original.indexOf('😀') + 2,
      original.length,
    ];
    for (final offset in offsets) {
      await submit(original.replaceRange(offset, offset, 'Z'));
      await undo();
      expect(session.draft!.text, original, reason: 'undo at $offset');
      expect(session.isDiverged, isFalse, reason: 'undo divergence at $offset');
      expect(session.isValid, isTrue);
    }

    // Formatting-only text (compact instead of pretty) is pristine, and the
    // exact original text is too.
    await submit(controller.document.encode());
    await submit(original);

    // Reordered keys are a change even though the values are equal.
    await submit(
      jsonEncode({
        'b': 'héllo 😀',
        'a': [1, 2, 3],
        'c': {'nested': true},
      }),
    );
    // A different number spelling is a change (`1` vs `1.0`).
    await submit(
      jsonEncode({
        'a': [1.0, 2, 3],
        'b': 'héllo 😀',
        'c': {'nested': true},
      }),
    );

    // Invalid then valid input.
    await submit('{"a": ');
    await submit(original);

    // Stale-state protection: a diverged draft goes stale after an external
    // edit and cannot be applied; after Revert it is pristine again and a
    // further external edit is followed instead of going stale.
    await submit(
      jsonEncode({
        'a': [9],
      }),
    );
    controller.setValue(controller.document.nodeAtPath(['b'])!.id, 'external');
    await tester.pump();
    expect(session.isStale, isTrue);
    expect(session.canApply, isFalse);
    expect(session.isDiverged, isTrue);
    expect(session.revert().succeeded, isTrue);
    await tester.pump();
    expect(session.isStale, isFalse);
    expect(session.isDiverged, isFalse);
    controller.setValue(controller.document.nodeAtPath(['a'])!.id, [7]);
    await tester.pump();
    expect(session.isStale, isFalse);
    expect(session.draft!.text, controller.document.encode(indent: '  '));
  });

  testWidgets('typing undo survives a remount but not apply, revert or load', (
    tester,
  ) async {
    _useSurface(tester);
    final controller = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(controller.dispose);
    final session = JsonCodeSession(document: controller);
    addTearDown(session.dispose);
    Widget pane() => _wrap(
      JsonCode.controlled(
        document: controller,
        session: session,
        readOnly: false,
        autofocus: true,
      ),
    );

    await tester.pumpWidget(pane());
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonCodeField'));
    await tester.enterText(field, '{"a": 2}');
    await tester.pump();
    expect(session.canUndoTyping, isTrue);

    // Remounting the pane keeps the session's typing history.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pumpWidget(pane());
    await tester.pumpAndSettle();
    expect(session.canUndoTyping, isTrue);
    final remote = session.undoTypingTo(session.draft!)!;
    expect(remote.text, contains('"a": 1'));
    expect(session.redoTypingTo(remote)!.text, contains('"a": 2'));

    // Apply clears local typing history.
    expect(session.apply().succeeded, isTrue);
    await tester.pumpAndSettle();
    expect(session.canUndoTyping, isFalse);

    // Revert clears it too.
    await tester.enterText(field, '{"a": 3}');
    await tester.pump();
    expect(session.canUndoTyping, isTrue);
    expect(session.revert().succeeded, isTrue);
    await tester.pumpAndSettle();
    expect(session.canUndoTyping, isFalse);

    // A fresh load discards the draft and its history.
    await tester.enterText(field, '{"a": 4}');
    await tester.pump();
    expect(session.canUndoTyping, isTrue);
    controller.loadValue({'b': 2});
    await tester.pumpAndSettle();
    expect(session.canUndoTyping, isFalse);
    expect(
      tester.widget<TextField>(field).controller!.text,
      contains('"b": 2'),
    );
  });
}

bool _referenceValid(String text) {
  try {
    jsonDecode(text);
    return true;
  } on FormatException {
    return false;
  }
}

bool _referencePristine(String text, JsonDocument document) {
  try {
    return jsonEncode(jsonDecode(text)) == document.encode();
  } on FormatException {
    return false;
  }
}

ScrollPosition _horizontalPosition(WidgetTester tester, Key listKey) {
  final scrollable = find.ancestor(
    of: find.byKey(listKey),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.right,
    ),
  );
  return tester.state<ScrollableState>(scrollable.first).position;
}

Set<int> _graphemeBoundaries(String text) {
  final boundaries = <int>{0};
  var offset = 0;
  for (final character in text.characters) {
    offset += character.length;
    boundaries.add(offset);
  }
  return boundaries;
}

void _expectGraphemeSlice(String slice, String source, String reason) {
  final index = source.indexOf(slice);
  expect(index, greaterThanOrEqualTo(0), reason: '$reason: source range');
  final boundaries = _graphemeBoundaries(source);
  expect(boundaries, contains(index), reason: '$reason: start boundary');
  expect(
    boundaries,
    contains(index + slice.length),
    reason: '$reason: end boundary',
  );
}

bool _wellFormedUtf16(String text) {
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (i + 1 >= text.length) return false;
      final next = text.codeUnitAt(i + 1);
      if (next < 0xDC00 || next > 0xDFFF) return false;
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return false;
    }
  }
  return true;
}

String _longestRenderedText(WidgetTester tester) {
  var longest = '';
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    final value = text.textSpan?.toPlainText() ?? text.data ?? '';
    if (value.length > longest.length) longest = value;
  }
  return longest;
}

void _useSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}
