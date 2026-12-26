import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/text_search.dart';
import 'package:flutter_json_tree/src/widgets/code_perf_counters.dart';

import 'support/button_finders.dart';

// Wide surface: the toolbar now measures its labeled buttons (the test
// font is much wider than production fonts), so the labeled layout needs
// more room than the default 800px surface provides.
Widget _wrap(
  WidgetTester tester,
  Widget child, {
  TextDirection direction = TextDirection.ltr,
}) {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: Scaffold(body: SizedBox(width: 1400, height: 500, child: child)),
    ),
  );
}

JsonDocumentController _controller(Object? data) =>
    JsonDocumentController()..loadValue(data);

String _fieldText(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
    .controller!
    .text;

TextEditingController _findController(WidgetTester tester) => tester
    .widget<TextField>(find.byKey(const ValueKey('jsonFindField')))
    .controller!;

/// The code as displayed, with folded content left out.
String _shownText(WidgetTester tester) {
  final field = find.byKey(const ValueKey('jsonCodeField'));
  return tester
      .widget<TextField>(field)
      .controller!
      .buildTextSpan(context: tester.element(field), withComposing: false)
      .toPlainText();
}

void main() {
  group('text_search core', () {
    test('offsets are UTF-16 units across astral characters', () {
      final result = findTextMatches('😀x😀x', 'x', JsonSearchOptions.defaults);
      expect(result.matches, [
        const JsonTextMatch(2, 3),
        const JsonTextMatch(5, 6),
      ]);
    });

    test('regex dot matches across lines', () {
      final result = findTextMatches(
        'a\nb',
        'a.b',
        const JsonSearchOptions(regex: true),
      );
      expect(result.matches, [const JsonTextMatch(0, 3)]);
    });

    test('case sensitivity and whole word', () {
      const source = 'Foo foo FOOD';
      expect(
        findTextMatches(source, 'foo', JsonSearchOptions.defaults).matches,
        hasLength(3),
      );
      expect(
        findTextMatches(
          source,
          'foo',
          const JsonSearchOptions(caseSensitive: true),
        ).matches,
        hasLength(1),
      );
      expect(
        findTextMatches(
          source,
          'foo',
          const JsonSearchOptions(wholeWord: true),
        ).matches,
        hasLength(2),
      );
    });

    test('invalid and over-long regex patterns report errors', () {
      final invalid = findTextMatches(
        'x',
        '[',
        const JsonSearchOptions(regex: true),
      );
      expect(invalid.matches, isEmpty);
      expect(invalid.error, isNotNull);
      final long = findTextMatches(
        'x',
        'a' * 600,
        const JsonSearchOptions(regex: true),
      );
      expect(long.error, contains('512'));
    });

    test('replace all expands captures from one snapshot', () {
      final result = replaceAllTextMatches(
        'a12 b3',
        r'([a-z])([0-9]+)',
        r'$2$1',
        const JsonSearchOptions(regex: true),
      );
      expect(result.text, '12a 3b');
      expect(result.count, 2);
    });

    test('replace all handles zero-width matches safely', () {
      final result = replaceAllTextMatches(
        'abxd',
        'x*',
        '-',
        const JsonSearchOptions(regex: true),
      );
      expect(result.count, 5);
      expect(result.text, '-a-b--d-');
    });

    test('replace at index substitutes only that snapshot match', () {
      final result = replaceTextMatchAt(
        'a1 a2 a3',
        r'a(\d)',
        r'[$1]',
        const JsonSearchOptions(regex: true),
        1,
      );
      expect(result?.text, 'a1 [2] a3');
      expect(result?.start, 3);
      expect(result?.end, 6);
    });

    test('out-of-range capture reference stays literal', () {
      final result = replaceAllTextMatches(
        'a12 b3',
        r'(\d+)',
        r'<$9>',
        const JsonSearchOptions(regex: true),
      );
      expect(result.text, r'a<$9> b<$9>');
      expect(result.count, 2);
    });

    test('offsets map through replacements', () {
      final result = replaceAllTextMatches(
        'x x x',
        'x',
        'yy',
        JsonSearchOptions.defaults,
      );
      expect(result.text, 'yy yy yy');
      // Before the first match, at replacement boundaries, and at the end.
      expect(mapOffsetThroughReplacements(0, result.replacements), 0);
      expect(mapOffsetThroughReplacements(1, result.replacements), 2);
      expect(mapOffsetThroughReplacements(2, result.replacements), 3);
      expect(mapOffsetThroughReplacements(5, result.replacements), 8);
      // Inside a replaced range scales into the replacement.
      final wider = replaceAllTextMatches(
        'abcd',
        'bc',
        'XYZW',
        JsonSearchOptions.defaults,
      );
      expect(mapOffsetThroughReplacements(2, wider.replacements), 3);
    });

    test('empty query matches nothing', () {
      expect(
        findTextMatches('abc', '', JsonSearchOptions.defaults).matches,
        isEmpty,
      );
    });
  });

  group('JsonCode search', () {
    testWidgets('toolbar Find opens panel, counts and navigates', (
      tester,
    ) async {
      final controller = _controller({'name': 'Ada', 'note': 'Ada Lovelace'});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);
      await tester.tap(find.text('Find'));
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'Ada',
      );
      await tester.pump();
      expect(find.text('1 of 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Next match'));
      await tester.pump();
      expect(find.text('2 of 2'), findsOneWidget);
      final selection = tester
          .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
          .controller!
          .selection;
      expect(
        _fieldText(tester).substring(selection.start, selection.end),
        'Ada',
      );
    });

    testWidgets('Ctrl+F toggles the Find panel', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonCodeField')));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);
    });

    testWidgets('revealing a folded match opens only enclosing folds', (
      tester,
    ) async {
      final controller = _controller({
        'outer': {'inner': 'target'},
        'other': 1,
      });
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(
            document: controller,
            readOnly: false,
            session: session,
          ),
        ),
      );
      await tester.pump();
      // Collapse line 1 ("outer": {) so the match is folded away.
      await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'target',
      );
      await tester.pump();
      expect(find.text('1 of 1'), findsOneWidget);
      // The fold opened: the inner line is visible in the draft text again
      // (it always was in the controller) and the caret sits on the match.
      final selection = tester
          .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
          .controller!
          .selection;
      expect(
        _fieldText(tester).substring(selection.start, selection.end),
        'target',
      );
      expect(session.collapsedFolds, isNot(contains(1)));
    });

    testWidgets('invalid drafts stay searchable and editable', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n  "broken": ',
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'broken',
      );
      await tester.pump();
      expect(find.text('1 of 1'), findsOneWidget);
    });

    testWidgets('search never touches fold placeholders', (tester) async {
      final controller = _controller({
        'outer': {'inner': 'target'},
      });
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: true),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('jsonFindField')), '…');
      await tester.pump();
      expect(find.text('No matches'), findsOneWidget);
      // The real folded value still matches the source text.
      _findController(tester).clear();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'target',
      );
      await tester.pump();
      expect(find.text('1 of 1'), findsOneWidget);
    });

    testWidgets('Replace and Replace All edit the draft only, one undo each', (
      tester,
    ) async {
      final controller = _controller({'a': 'cat cat'});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{\n  "a": "cat cat cat"\n}',
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'cat',
      );
      await tester.pump();
      // Open the replace row via its toggle.
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        'dog',
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Replace all'));
      await tester.pump();
      expect(_fieldText(tester), '{\n  "a": "dog dog dog"\n}');
      // Document unchanged until Apply.
      expect(controller.document.root!.childCount, 1);
      expect(controller.toJson(), {'a': 'cat cat'});
      // One local typing-undo step restores the pre-replace draft.
      await tester.tap(find.byTooltip('Undo typing'));
      await tester.pump();
      expect(_fieldText(tester), '{\n  "a": "cat cat cat"\n}');
      // Replace current replaces a single occurrence.
      await tester.tap(buttonLabeled('Replace'));
      await tester.pump();
      expect(_fieldText(tester), '{\n  "a": "dog cat cat"\n}');
      expect(controller.toJson(), {'a': 'cat cat'});
    });

    testWidgets('Replace All maps the caret through replacements', (
      tester,
    ) async {
      final controller = _controller({'a': 'x'});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": "x x x"}',
      );
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonCodeField')),
      );
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('jsonFindField')), 'x');
      await tester.pump();
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        'yy',
      );
      await tester.pump();
      // Caret at the very end of the draft (set after the query reveal).
      field.controller!.selection = TextSelection.collapsed(
        offset: field.controller!.text.length,
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Replace all'));
      await tester.pump();

      expect(_fieldText(tester), '{"a": "yy yy yy"}');
      expect(
        field.controller!.selection.extentOffset,
        _fieldText(tester).length,
      );
    });

    testWidgets('toolbar does not re-encode on rebuilds with unchanged draft', (
      tester,
    ) async {
      final controller = JsonDocumentController()..loadValue({'a': 'x'});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": "y"}',
      );
      await tester.pumpAndSettle();

      JsonCodePerfCounters.reset();
      for (var i = 0; i < 3; i++) {
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonCode.controlled(document: controller, readOnly: false),
          ),
        );
        await tester.pump();
      }
      expect(JsonCodePerfCounters.documentEncodes, 0);
    });

    testWidgets('Replace All keeps out-of-range capture references literal', (
      tester,
    ) async {
      final controller = _controller({'a': 'x12 y3'});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        r'(\d+)',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Regex'));
      await tester.pump();
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        r'<$9>',
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Replace all'));
      await tester.pump();
      expect(_fieldText(tester), contains(r'"a": "x<$9> y<$9>"'));
    });

    testWidgets('read-only viewer gets Find without replace', (tester) async {
      final controller = _controller({'a': 'needle', 'b': 'needle'});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: true),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonCodeList')), findsOneWidget);
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'needle',
      );
      await tester.pump();
      expect(find.text('1 of 2'), findsOneWidget);
      expect(find.byTooltip('Toggle replace'), findsNothing);
      expect(find.byKey(const ValueKey('jsonCodeList')), findsOneWidget);
    });

    testWidgets('stale draft stays searchable after external change', (
      tester,
    ) async {
      final controller = _controller({'a': 'draft'});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": "draftword"}',
      );
      await tester.pump();
      final node = controller.document.nodeAtPath(['a'])!;
      controller.setValue(node.id, 'changed');
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'draftword',
      );
      await tester.pump();
      expect(find.text('1 of 1'), findsOneWidget);
      expect(_fieldText(tester), contains('draftword'));
    });

    testWidgets('Escape closes Find first and keeps the draft', (tester) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 9}',
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byKey(const ValueKey('jsonFindField')), findsNothing);
      expect(_fieldText(tester), '{"a": 9}');
    });

    testWidgets('code search state is independent of tree search', (
      tester,
    ) async {
      final controller = _controller({
        'items': [
          {'name': 'alpha'},
        ],
      });
      addTearDown(controller.dispose);
      final editor = JsonEditorController(
        document: controller,
        initialMode: JsonEditorMode.tree,
      );
      addTearDown(editor.dispose);
      editor.treeSession.search('alpha');
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonEditor.controlled(controller: editor, readOnly: false),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Code'));
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'zzz-no-match',
      );
      await tester.pump();
      expect(find.text('No matches'), findsOneWidget);
      expect(editor.treeSession.searchQuery, 'alpha');
      expect(editor.codeSession.searchQuery, 'zzz-no-match');
      await tester.tap(find.text('Tree'));
      await tester.pump();
      expect(editor.treeSession.searchQuery, 'alpha');
      expect(editor.codeSession.searchQuery, 'zzz-no-match');
    });

    testWidgets('Find panel works under RTL without overflow', (tester) async {
      final controller = _controller({'a': 'abc'});
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(document: controller, readOnly: false),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Find'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindField')),
        'abc',
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('1 of 1'), findsWidgets);
    });

    test('session navigation wraps and preserves by start offset', () {
      final document = JsonDocumentController();
      addTearDown(document.dispose);
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      session.updateSearch(
        query: 'x',
        options: JsonSearchOptions.defaults,
        source: 'x x x',
      );
      expect(session.searchMatchCount, 3);
      session.previousMatch();
      expect(session.currentSearchMatchIndex, 2);
      session.nextMatch();
      expect(session.currentSearchMatchIndex, 0);
      session.selectSearchMatch(1);
      expect(session.currentSearchMatchIndex, 1);
      expect(session.currentSearchMatch?.start, 2);
    });

    testWidgets(
      'Apply after Replace All records exactly one document undo step',
      (tester) async {
        final controller = _controller({'a': 'cat cat'});
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonCode.controlled(document: controller, readOnly: false),
          ),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('jsonCodeField')),
          '{\n  "a": "cat cat cat"\n}',
        );
        await tester.pump();
        await tester.tap(find.text('Find'));
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('jsonFindField')),
          'cat',
        );
        await tester.pump();
        await tester.tap(find.byTooltip('Toggle replace'));
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('jsonFindReplaceField')),
          'dog',
        );
        await tester.pump();
        await tester.tap(buttonLabeled('Replace all'));
        await tester.pump();
        expect(_fieldText(tester), '{\n  "a": "dog dog dog"\n}');
        // Replace All changed the draft only: no document history yet.
        expect(controller.toJson(), {'a': 'cat cat'});
        expect(controller.undoCount, 0);
        await tester.tap(buttonLabeled('Apply'));
        await tester.pump();
        expect(controller.toJson(), {'a': 'dog dog dog'});
        // The whole Replace-All + Apply is one document undo step.
        expect(controller.undoCount, 1);
        expect(controller.undo(), isTrue);
        await tester.pump();
        expect(controller.toJson(), {'a': 'cat cat'});
        expect(controller.undoCount, 0);
      },
    );

    testWidgets(
      'revealing a match spanning fold boundaries opens only needed folds',
      (tester) async {
        final controller = _controller({
          'a': {'b': 'needle', 'c': 1},
          'x': 'tail',
          'd': {'e': 'other'},
        });
        addTearDown(controller.dispose);
        final session = JsonCodeSession(document: controller);
        addTearDown(session.dispose);
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonCode.controlled(
              document: controller,
              readOnly: false,
              session: session,
            ),
          ),
        );
        await tester.pump();
        // Fold the "a" collection (line 1) and the unrelated "d"
        // collection (line 6).
        await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('jsonCodeFold-6')));
        await tester.pump();
        expect(session.collapsedFolds, containsAll(<int>[1, 6]));
        await tester.tap(find.text('Find'));
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('jsonFindField')),
          r'needle[\s\S]*?tail',
        );
        await tester.pump();
        await tester.tap(find.byTooltip('Regex'));
        await tester.pump();
        expect(find.text('1 of 1'), findsOneWidget);
        // The match starts inside the folded "a" region and ends outside
        // it (on the "x" line): only the "a" fold opens.
        expect(session.collapsedFolds, isNot(contains(1)));
        expect(session.collapsedFolds, contains(6));
        final selection = tester
            .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
            .controller!
            .selection;
        final selected = _fieldText(tester)
            .substring(selection.start, selection.end);
        expect(selected, startsWith('needle'));
        expect(selected, endsWith('tail'));
      },
    );

    testWidgets(
      'viewer reveal of a spanning match opens only the needed fold',
      (tester) async {
        final controller = _controller({
          'a': {'b': 'needle', 'c': 1},
          'x': 'tail',
          'd': {'e': 'other'},
        });
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(
            tester,
            JsonCode.controlled(document: controller, readOnly: true),
          ),
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('jsonCodeFold-6')));
        await tester.pump();
        expect(_shownText(tester), isNot(contains('needle')));
        expect(_shownText(tester), isNot(contains('other')));
        await tester.tap(find.text('Find'));
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('jsonFindField')),
          r'needle[\s\S]*?tail',
        );
        await tester.pump();
        await tester.tap(find.byTooltip('Regex'));
        await tester.pump();
        expect(find.text('1 of 1'), findsOneWidget);
        // The spanning match's fold opened; the unrelated fold stayed shut.
        expect(_shownText(tester), contains('needle'));
        expect(_shownText(tester), isNot(contains('other')));
      },
    );
  });

  group('match snapshots', () {
    test('searchMatches is one immutable snapshot per scan', () {
      final document = JsonDocumentController();
      addTearDown(document.dispose);
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      session.updateSearch(
        query: 'x',
        options: JsonSearchOptions.defaults,
        source: 'x x',
        notify: false,
      );
      final before = session.searchMatches;
      expect(before, hasLength(2));
      expect(identical(before, session.searchMatches), isTrue);

      session.updateSearch(
        query: 'x',
        options: JsonSearchOptions.defaults,
        source: 'x',
        notify: false,
      );
      expect(before, hasLength(2));
      expect(session.searchMatches, hasLength(1));
    });
  });

  group('G6 public Code search contract', () {
    testWidgets('VIEW-03 immediate headless search, UTF-16 offsets and wrap', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      expect(session.nextMatch(), isFalse);
      expect(session.previousMatch(), isFalse);
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"text":"😀 alpha alpha"}',
      );
      await tester.pump();
      session.search('😀');
      expect(session.searchMatchCount, 1);
      expect(session.searchMatches.single.start, 9);
      expect(session.searchMatches.single.end, 11);
      session.search('alpha');
      expect(session.searchMatchCount, 2);
      expect(session.currentSearchMatchIndex, 0);
      expect(session.nextMatch(), isTrue);
      expect(session.currentSearchMatchIndex, 1);
      expect(session.nextMatch(), isTrue);
      expect(session.currentSearchMatchIndex, 0);
      expect(session.previousMatch(), isTrue);
      expect(session.currentSearchMatchIndex, 1);
      session.setSearchOptions(const JsonSearchOptions(regex: true));
      session.search('(?=a)');
      expect(session.searchMatchCount, greaterThan(1));
      expect(session.currentSearchMatchIndex, 0);
      expect(session.nextMatch(), isTrue);
      expect(session.nextMatch(), isTrue);
      session.clearSearch();
      expect(session.searchQuery, isEmpty);
      expect(session.searchMatchCount, 0);
      expect(session.currentSearchMatchIndex, -1);
      expect(session.searchOptions.regex, isTrue);
      expect(session.nextMatch(), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('VIEW-04 raw draft copy is exact and never reformatted', (
      tester,
    ) async {
      final controller = _controller({'a': 1});
      addTearDown(controller.dispose);
      final session = JsonCodeSession(document: controller);
      addTearDown(session.dispose);
      await tester.pumpWidget(
        _wrap(
          tester,
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: false,
            showToolbar: false,
            showSearchBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      const raw = '{"b":2,   "a":1}';
      await tester.enterText(find.byKey(const ValueKey('jsonCodeField')), raw);
      await tester.pump();
      expect(session.copyTargetText(), raw);
    });
  });
}
