import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';

const _data = {
  'user': {
    'name': 'Ada',
    'tags': ['math', 'code'],
  },
  'active': true,
};

final _field = find.byKey(const ValueKey('jsonCodeField'));
final _anyFold = find.byWidgetPredicate((widget) {
  final key = widget.key;
  return key is ValueKey<String> && key.value.startsWith('jsonCodeFold-');
});

TextEditingController _text(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!;

/// The code as displayed, with folded content left out.
String _shown(WidgetTester tester) =>
    _text(tester)
        .buildTextSpan(context: tester.element(_field), withComposing: false)
        .toPlainText()
        .replaceAll('\u2060', '');

void main() {
  late JsonDocumentController document;
  late JsonCodeSession session;

  setUp(() {
    document = JsonDocumentController()..loadValue(_data);
    session = JsonCodeSession(document: document);
    addTearDown(() {
      session.dispose();
      document.dispose();
    });
  });

  Future<void> pump(
    WidgetTester tester, {
    JsonCodeOptions options = const JsonCodeOptions(),
    bool readOnly = false,
    double width = 900,
  }) async {
    tester.view.physicalSize = Size(width, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonCode.controlled(
            document: document,
            session: session,
            readOnly: readOnly,
            options: options,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final readOnly in [true, false]) {
    final kind = readOnly ? 'viewer' : 'editor';

    testWidgets('the $kind can leave out line numbers and folding', (
      tester,
    ) async {
      await pump(tester, readOnly: readOnly);
      expect(find.text('3'), findsOneWidget);
      expect(_anyFold, findsNWidgets(3));
      final both = tester.getTopLeft(_field).dx;

      await pump(
        tester,
        readOnly: readOnly,
        options: const JsonCodeOptions(showLineNumbers: false),
      );
      expect(find.text('3'), findsNothing);
      expect(_anyFold, findsNWidgets(3));
      final foldsOnly = tester.getTopLeft(_field).dx;
      expect(foldsOnly, lessThan(both));

      await pump(
        tester,
        readOnly: readOnly,
        options: const JsonCodeOptions(enableFolding: false),
      );
      expect(find.text('3'), findsOneWidget);
      expect(_anyFold, findsNothing);
      expect(find.byTooltip('Collapse all'), findsNothing);
      expect(tester.getTopLeft(_field).dx, lessThan(both));

      await pump(
        tester,
        readOnly: readOnly,
        options: const JsonCodeOptions(
          showLineNumbers: false,
          enableFolding: false,
        ),
      );
      expect(find.text('3'), findsNothing);
      expect(_anyFold, findsNothing);
      expect(tester.getTopLeft(_field).dx, 10);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the $kind folds and unfolds everything', (tester) async {
      await pump(tester, readOnly: readOnly);
      final whole = _shown(tester);

      await tester.tap(find.byTooltip('Collapse all'));
      await tester.pumpAndSettle();
      expect(_shown(tester), '{\n  "user": {…},\n  "active": true\n}');
      expect(session.collapsedFolds, {1, 3});

      // The nested array is folded too, as Expand on its parent shows.
      await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
      await tester.pumpAndSettle();
      expect(_shown(tester), contains('"tags": […]'));

      await tester.tap(find.byTooltip('Expand all'));
      await tester.pumpAndSettle();
      expect(_shown(tester), whole);
      expect(session.collapsedFolds, isEmpty);
    });
  }

  testWidgets('folding everything moves the caret out of a fold', (
    tester,
  ) async {
    await pump(tester);
    final inside = _text(tester).text.indexOf('math');
    _text(tester).selection = TextSelection.collapsed(offset: inside);
    await tester.pump();

    session.collapseAll();
    await tester.pumpAndSettle();
    expect(
      _text(tester).selection,
      TextSelection.collapsed(offset: _text(tester).text.indexOf('{', 2) + 1),
    );
    // Copying still gives the whole text.
    expect(session.copyTargetText(), contains('"math"'));
  });

  testWidgets('turning folding off opens every fold', (tester) async {
    await pump(tester);
    session.collapseAll();
    await tester.pumpAndSettle();
    expect(_shown(tester), contains('{…}'));

    const off = JsonCodeOptions(enableFolding: false);
    await pump(tester, options: off);
    expect(_shown(tester), isNot(contains('…')));
    session.collapseAll();
    await tester.pumpAndSettle();
    expect(_shown(tester), isNot(contains('…')));
  });

  testWidgets('folds of a remount are dropped when folding is off', (
    tester,
  ) async {
    await pump(tester);
    session.collapseAll();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await pump(tester, options: const JsonCodeOptions(enableFolding: false));
    expect(_shown(tester), isNot(contains('…')));
  });

  testWidgets(
    'read-only folds and scroll survive a remount and an edit switch',
    (tester) async {
      document.loadValue({
        for (var i = 0; i < 60; i++) 'item$i': [i, i + 1],
      });
      await pump(tester, readOnly: true);
      await tester.tap(find.byKey(const ValueKey('jsonCodeFold-1')));
      await tester.pumpAndSettle();
      expect(session.collapsedFolds, {1});
      final scrollable = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      );
      double offset() =>
          tester.state<ScrollableState>(scrollable.first).position.pixels;
      tester.state<ScrollableState>(scrollable.first).position.jumpTo(300);
      await tester.pumpAndSettle();
      expect(offset(), 300);

      await tester.pumpWidget(const SizedBox());
      await pump(tester, readOnly: true);
      expect(offset(), 300);
      expect(session.collapsedFolds, {1});

      // Making the pane editable, and back, keeps the fold.
      await pump(tester);
      expect(_shown(tester), startsWith('{\n  "item0": […],\n  "item1": [\n'));
      await pump(tester, readOnly: true);
      expect(_shown(tester), startsWith('{\n  "item0": […],\n  "item1": [\n'));

      // Another document starts unfolded.
      document.loadValue({
        'other': [1, 2],
      });
      await tester.pumpAndSettle();
      expect(_shown(tester), isNot(contains('…')));
      expect(session.collapsedFolds, isEmpty);
    },
  );

  testWidgets('session commands do nothing without a pane', (tester) async {
    session
      ..collapseAll()
      ..expandAll();
    expect(session.collapsedFolds, isEmpty);
  });

  testWidgets('tapping and typing land right without a gutter', (tester) async {
    await pump(
      tester,
      options: const JsonCodeOptions(
        showLineNumbers: false,
        enableFolding: false,
      ),
    );
    await tester.tapAt(tester.getTopLeft(_field) + const Offset(2, 4));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_text(tester).selection, const TextSelection.collapsed(offset: 0));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(_text(tester).selection.extentOffset, 2);
  });

  testWidgets('fold commands stay icons beside labeled commands', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Format'), findsOneWidget);
    expect(find.text('Collapse all'), findsNothing);
    expect(find.byTooltip('Collapse all'), findsOneWidget);
  });
}
