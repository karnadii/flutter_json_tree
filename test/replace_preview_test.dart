import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late JsonDocumentController document;

  tearDown(() => document.dispose());

  JsonDocumentController load(Object? value) =>
      document = JsonDocumentController()..loadValue(value);

  Future<void> show(WidgetTester tester, Widget pane, {double width = 1000}) {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(MaterialApp(home: Scaffold(body: pane)));
  }

  Future<JsonTreeSession> showTree(
    WidgetTester tester, {
    JsonEditorCanEdit? canEdit,
    bool readOnly = false,
    double width = 1000,
  }) async {
    final session = JsonTreeSession(document: document);
    addTearDown(session.dispose);
    await show(
      tester,
      JsonTree.controlled(
        document: document,
        session: session,
        readOnly: readOnly,
        canEdit: canEdit,
      ),
      width: width,
    );
    return session;
  }

  Future<JsonTableSession> showTable(
    WidgetTester tester, {
    JsonEditorCanEdit? canEdit,
  }) async {
    final session = JsonTableSession(document: document);
    addTearDown(session.dispose);
    await show(
      tester,
      JsonTable.controlled(
        document: document,
        session: session,
        readOnly: false,
        canEdit: canEdit,
      ),
    );
    return session;
  }

  Future<JsonCodeSession> showCode(WidgetTester tester) async {
    final session = JsonCodeSession(document: document);
    addTearDown(session.dispose);
    await show(
      tester,
      JsonCode.controlled(
        document: document,
        session: session,
        readOnly: false,
      ),
    );
    await tester.pumpAndSettle();
    return session;
  }

  group('Tree', () {
    testWidgets('lists keys and values with what stops them', (tester) async {
      load({
        'cost': 10,
        'currency': 'USD, USD',
        'USD': 1,
        'EUR': 2,
        'codes': ['USD', 'GBP'],
        'locked': 'USD',
      });
      final session = await showTree(
        tester,
        canEdit: (node, action) => node.key != 'locked',
      );
      session.search('USD');
      final preview = session.previewReplaceAll('EUR');
      expect(preview.changes.map((change) => '$change'), [
        r'JsonReplaceChange($.currency: USD, USD -> EUR, EUR)',
        r'JsonReplaceChange($.USD key: USD -> EUR, duplicateKey)',
        r'JsonReplaceChange($.codes[0]: USD -> EUR)',
        r'JsonReplaceChange($.locked: USD -> EUR, notAllowed)',
      ]);
      expect(preview.changes.first.parts, const [
        JsonReplacedPart(0, 3, 'EUR'),
        JsonReplacedPart(5, 8, 'EUR'),
      ]);
      expect(document.toJson(), containsPair('currency', 'USD, USD'));

      final result = preview.apply();
      expect(result.succeeded, isTrue);
      expect(result.count, 3);
      expect(document.toJson(), {
        'cost': 10,
        'currency': 'EUR, EUR',
        'USD': 1,
        'EUR': 2,
        'codes': ['EUR', 'GBP'],
        'locked': 'USD',
      });
      document.undo();
      expect(document.toJson(), containsPair('currency', 'USD, USD'));
    });

    testWidgets('values that would not fit their kind and empty keys', (
      tester,
    ) async {
      load({'a': 12, 'b': true, '1': null});
      final session = await showTree(tester);
      session.search('1|true', options: const JsonSearchOptions(regex: true));
      expect(session.previewReplaceAll('').changes.map((c) => c.problem), [
        null,
        JsonReplaceProblem.invalidValue,
        JsonReplaceProblem.emptyKey,
      ]);
      expect(session.previewReplaceAll('x').changes.map((c) => c.problem), [
        JsonReplaceProblem.invalidValue,
        JsonReplaceProblem.invalidValue,
        null,
      ]);
      expect(
        session
            .previewReplaceAll('9', scope: JsonTreeReplaceScope.valuesOnly)
            .changes
            .map((c) => c.after),
        ['92', '9'],
      );
    });

    testWidgets('applies only what is kept', (tester) async {
      load(['a', 'a', 'a']);
      final session = await showTree(tester);
      session.search('a');
      final result = session
          .previewReplaceAll('b')
          .apply(where: (change) => change.path != r'$[1]');
      expect(result.count, 2);
      expect(document.toJson(), ['b', 'a', 'b']);
    });

    testWidgets('fails after the document changed', (tester) async {
      load(['a', 'b']);
      final session = await showTree(tester);
      session.search('a');
      final preview = session.previewReplaceAll('c');
      expect(preview.isCurrent, isTrue);
      document.setValue(document.document.nodeAtPath([1])!.id, 'x');
      expect(preview.isCurrent, isFalse);
      expect(preview.apply().succeeded, isFalse);
      expect(document.toJson(), ['a', 'x']);
    });

    testWidgets('has no changes when it is read-only or not on screen', (
      tester,
    ) async {
      load(['a']);
      final session = await showTree(tester, readOnly: true);
      session.search('a');
      expect(session.previewReplaceAll('b').changes, isEmpty);
      final result = session.previewReplaceAll('b').apply();
      expect(
        (result as JsonTreeEditResult).failure,
        JsonTreeEditFailure.readOnly,
      );
      await tester.pumpWidget(const SizedBox());
      expect(
        (session.previewReplaceAll('b').apply() as JsonTreeEditResult).failure,
        JsonTreeEditFailure.notMounted,
      );
    });
  });

  testWidgets('Table leaves out cells it cannot replace', (tester) async {
    load([
      {'price': 10, 'note': '10 left'},
      {'price': 20, 'note': 'x'},
      {'price': 100, 'note': '10'},
    ]);
    final session = await showTable(
      tester,
      canEdit: (node, action) => node.key != 'note' || node.value != '10',
    );
    session.search('10');
    await tester.pump();
    final preview = session.previewReplaceAll('ten');
    expect(preview.changes.map((c) => (c.path, c.problem)), [
      (r'$[0].price', JsonReplaceProblem.invalidValue),
      (r'$[0].note', null),
      (r'$[2].price', JsonReplaceProblem.invalidValue),
      (r'$[2].note', JsonReplaceProblem.notAllowed),
    ]);
    final result = preview.apply();
    expect(result.succeeded, isTrue);
    expect(result.count, 1);
    expect(document.toJson(), [
      {'price': 10, 'note': 'ten left'},
      {'price': 20, 'note': 'x'},
      {'price': 100, 'note': '10'},
    ]);
    expect(preview.apply().succeeded, isFalse);
  });

  testWidgets('Code previews each match with its line', (tester) async {
    load({'a': 'one', 'b': 'one ${'long ' * 40}one'});
    final session = await showCode(tester);
    session.search('one');
    await tester.pump();
    final preview = session.previewReplaceAll('two');
    expect(preview.changes, hasLength(3));
    final [first, second, third] = preview.changes;
    expect(first.line, 2);
    expect(first.before, '"a": "one",');
    expect(first.after, '"a": "two",');
    expect(second.line, 3);
    expect(second.before, startsWith('"b": "one long'));
    expect(second.before.length, lessThan(80));
    expect(third.after, endsWith('long two"'));

    expect(preview.apply(where: (change) => change != second).count, 2);
    await tester.pump();
    expect(session.draft!.text, contains('"a": "two"'));
    expect(session.draft!.text, contains('"b": "one long'));
    expect(session.draft!.text, contains('long two"'));
    expect(preview.isCurrent, isFalse);
    session.undo();
    await tester.pump();
    expect(preview.isCurrent, isTrue);
  });

  testWidgets('Code keeps emoji whole at the ends of the text it shows', (
    tester,
  ) async {
    load(['${'😀' * 50}x${'😀' * 50}', 'a${'😀' * 50}x${'😀' * 50}']);
    final session = await showCode(tester);
    session.search('x');
    await tester.pump();
    for (final change in session.previewReplaceAll('y').changes) {
      expect(change.before.runes.where((r) => r >= 0xD800 && r < 0xE000), []);
    }
  });

  group('window', () {
    final confirm = find.byKey(const ValueKey('jsonReplacePreviewConfirm'));
    final count = find.byKey(const ValueKey('jsonReplacePreviewCount'));
    Finder row(int index) =>
        find.byKey(ValueKey('jsonReplacePreviewRow-$index'));

    Future<void> open(WidgetTester tester, String query, String text) async {
      final session = await showTree(tester);
      session
        ..setSearchVisible(true)
        ..search(query);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonFindReplaceField')),
        text,
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('jsonFindPreviewReplace')));
      await tester.pumpAndSettle();
    }

    testWidgets('replaces what stays checked', (tester) async {
      load({
        'a': 'red',
        'b': 'red red',
        'c': 'red',
        'red': true,
        'blue': false,
      });
      await open(tester, 'red', 'blue');
      expect(find.text('Preview changes'), findsOneWidget);
      expect(tester.widget<Text>(count).data, '4 of 4 replacements');
      expect(find.text('A sibling already uses that key.'), findsOneWidget);
      expect(find.text(r'$.red  key', findRichText: true), findsOneWidget);
      // The old and the new text of one place.
      expect(find.text('redblue redblue', findRichText: true), findsOneWidget);

      await tester.tap(row(1));
      await tester.pump();
      expect(tester.widget<Text>(count).data, '2 of 4 replacements');
      expect(find.text('Replace 2'), findsOneWidget);
      // A change that is not possible stays off.
      await tester.tap(row(3));
      await tester.pump();
      expect(find.text('Replace 2'), findsOneWidget);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing);
      expect(document.toJson(), {
        'a': 'blue',
        'b': 'red red',
        'c': 'blue',
        'red': true,
        'blue': false,
      });
    });

    testWidgets('checks and unchecks everything', (tester) async {
      load(['x', 'x']);
      await open(tester, 'x', 'y');
      final all = find.byKey(const ValueKey('jsonReplacePreviewAll'));
      await tester.tap(row(0));
      await tester.pump();
      expect(tester.widget<Checkbox>(all).value, isNull);
      await tester.tap(all);
      await tester.pump();
      expect(find.text('Replace 2'), findsOneWidget);
      await tester.tap(all);
      await tester.pump();
      expect(tester.widget<Text>(count).data, '0 of 2 replacements');
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(confirm, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing);
      expect(document.toJson(), ['x', 'x']);
    });

    testWidgets('follows changes of the document', (tester) async {
      load(['x', 'x']);
      await open(tester, 'x', 'y');
      document.insert(document.document.root!.id, 'xx');
      await tester.pumpAndSettle();
      expect(find.text('Replace 4'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(document.toJson(), ['y', 'y', 'yy']);
    });

    testWidgets('says when there is nothing to replace', (tester) async {
      load(['x']);
      await open(tester, 'x', 'x');
      expect(find.text('Nothing to replace'), findsOneWidget);
    });

    testWidgets('shows many long changes on a small screen', (tester) async {
      load([
        // Every length around the limits where the text is cut.
        for (var i = 0; i < 200; i++) '${'😀' * i}x1${'ab' * i}x1${'a' * i}',
        for (var i = 0; i < 4800; i++) '${'text ' * 200}x$i ${'text ' * 200}',
      ]);
      final session = await showTree(tester, width: 340);
      session.search('x[0-9]', options: const JsonSearchOptions(regex: true));
      final context = tester.element(find.byType(JsonTree));
      final result = showJsonReplacePreviewDialog(
        context,
        session: session,
        preview: () => session.previewReplaceAll('new\nline'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(row(0), findsOneWidget);
      expect(row(60), findsNothing);
      await tester.drag(find.byType(ListView).last, const Offset(0, -9000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(row(0), findsNothing);
      expect(find.textContaining('…', findRichText: true), findsWidgets);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect((await result)!.count, 5200);
    });

    testWidgets('Table and Code have the button too', (tester) async {
      load([
        {'a': 'x'},
      ]);
      for (final code in [false, true]) {
        document.loadValue([
          {'a': 'x'},
        ]);
        final JsonPaneSession session = code
            ? await showCode(tester)
            : await showTable(tester);
        session
          ..setSearchVisible(true)
          ..search('x');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Toggle replace'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('jsonFindPreviewReplace')));
        await tester.pumpAndSettle();
        expect(find.text(code ? 'Line 3' : r'$[0].a'), findsOneWidget);
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(session.searchMatchCount, 0);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
