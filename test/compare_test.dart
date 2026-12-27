import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/json_source_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

JsonDocumentController load(String source) {
  final controller = JsonDocumentController()..load(source);
  addTearDown(controller.dispose);
  return controller;
}

JsonCompareController compare(
  JsonDocumentController left,
  JsonDocumentController right,
) {
  final controller = JsonCompareController(left: left, right: right);
  addTearDown(controller.dispose);
  return controller;
}

Future<void> pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(700, 400),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

String many(int count, [int changed = -1]) =>
    '[${[for (var i = 0; i < count; i++) '{"id": $i, "v": ${i == changed ? -1 : i}}'].join(',')}]';

void main() {
  group('controller', () {
    test('marks both documents and follows edits', () async {
      final left = load('{"a": 1, "b": 2}');
      final right = load('{"a": 1, "c": 3}');
      final controller = compare(left, right);
      JsonNodeId id(JsonDocumentController document, String key) =>
          document.document.nodeAtPath([key])!.id;
      expect(left.marks.nodes, {id(left, 'b'): JsonDiffKind.removed});
      expect(right.marks.nodes, {id(right, 'c'): JsonDiffKind.added});

      var notified = 0;
      controller.addListener(() => notified++);
      right.setValue(id(right, 'a'), 5);
      expect(controller.diff.changedCount, 0);
      await null;
      expect(controller.diff.changedCount, 1);
      expect(notified, 1);
      expect(right.marks.nodes[id(right, 'a')], JsonDiffKind.changed);

      right.undo();
      left.load('{"a": 1, "c": 3}');
      await null;
      expect(controller.diff.isEmpty, isTrue);
      expect(left.marks.isEmpty && right.marks.isEmpty, isTrue);
    });

    test('steps through the differences, around both ends', () {
      final left = load('[1, 2, 3, 4]');
      final right = load('[1, 9, 3, 4, 5]');
      final controller = compare(left, right);
      expect(controller.currentIndex, -1);
      expect(controller.next(), isTrue);
      expect(controller.current!.path, r'$[1]');
      expect(left.marks.current, left.document.nodeAtPath([1])!.id);
      expect(right.marks.current, right.document.nodeAtPath([1])!.id);
      controller.next();
      expect(controller.current!.path, r'$[4]');
      expect(left.marks.current, isNull);
      controller.next();
      expect(controller.currentIndex, 0);
      controller.previous();
      expect(controller.currentIndex, 1);
    });

    test('the first step backwards shows the last difference', () {
      final controller = compare(load('[1, 2, 3]'), load('[4, 5, 6]'));
      controller.previous();
      expect(controller.currentIndex, 2);
    });

    test('goes on in place after the current difference is solved', () async {
      final left = load('[1, 2, 3]');
      final right = load('[4, 5, 6]');
      final controller = compare(left, right)
        ..next()
        ..next();
      right.setValue(right.document.nodeAtPath([1])!.id, 2);
      await null;
      expect(controller.current, isNull);
      controller.next();
      expect(controller.current!.path, r'$[2]');
      // An edit elsewhere keeps the current one.
      right.setValue(right.document.nodeAtPath([0])!.id, 1);
      await null;
      expect(controller.current!.path, r'$[2]');
      expect(controller.currentIndex, 0);
    });

    test('nothing to step through', () {
      final controller = compare(load('[1]'), load('[1.0]'));
      expect(controller.next() || controller.previous(), isFalse);
      expect(controller.current, isNull);
    });

    test('next uses edits that were not compared yet', () {
      final right = load('[1]');
      final controller = compare(load('[1]'), right);
      right.setValue(right.document.nodeAtPath([0])!.id, 2);
      expect(controller.next(), isTrue);
    });

    test('large documents wait for a pause', () async {
      final right = load(many(6000));
      final controller = compare(load(many(6000)), right);
      final node = right.document.nodeAtPath([5, 'v'])!;
      right.setValue(node.id, 6);
      await null;
      expect(controller.diff.isEmpty, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(controller.diff.changedCount, 1);
    });

    test('array matching can change', () {
      final controller = compare(load('[1, 2, 3]'), load('[0, 1, 2, 3]'));
      expect(controller.diff.entries, hasLength(1));
      controller.arrayMatching = const JsonArrayMatching.byPosition();
      expect(controller.diff.entries, hasLength(4));
    });

    test('dispose removes the marks', () {
      final left = load('[1]');
      final right = load('[2]');
      JsonCompareController(left: left, right: right).dispose();
      expect(left.marks.isEmpty && right.marks.isEmpty, isTrue);
      right.setValue(right.document.nodeAtPath([0])!.id, 3);
      expect(right.marks.isEmpty, isTrue);
    });
  });

  group('Tree', () {
    testWidgets('names marks for screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      final left = load('{"a": 1, "deep": {"b": 1}, "same": 1}');
      final right = load('{"a": 2, "deep": {"b": 2}, "same": 1}');
      final session = JsonTreeSession(document: right);
      addTearDown(session.dispose);
      compare(left, right);
      await pump(
        tester,
        JsonTree.controlled(document: right, session: session),
      );
      expect(find.semantics.byLabel(RegExp(r'a, 2, Changed$')), findsOne);
      expect(find.semantics.byLabel(RegExp(r'same, 1$')), findsOne);
      expect(find.semantics.byLabel(RegExp('inside')), findsNothing);
      session.collapseAll();
      session.toggleExpanded(right.document.root!);
      await tester.pumpAndSettle();
      expect(
        find.semantics.byLabel(RegExp(r'deep.*Differences inside$')),
        findsOne,
      );
      handle.dispose();
    });

    testWidgets('opens and scrolls to the difference in both, without focus', (
      tester,
    ) async {
      final left = load('{"list": ${many(300)}}');
      final right = load('{"list": ${many(300, 250)}}');
      final controller = compare(left, right);
      final field = FocusNode();
      addTearDown(field.dispose);
      await pump(
        tester,
        Column(
          children: [
            TextField(focusNode: field, autofocus: true),
            Expanded(
              child: Row(
                children: [
                  for (final document in [left, right])
                    Expanded(child: JsonTree.controlled(document: document)),
                ],
              ),
            ),
          ],
        ),
      );
      controller.next();
      await tester.pumpAndSettle();
      expect(find.textContaining('-1', findRichText: true), findsOne);
      expect(find.textContaining('250', findRichText: true), findsWidgets);
      expect(field.hasFocus, isTrue);
    });

    testWidgets('range rows show marks inside them', (tester) async {
      final handle = tester.ensureSemantics();
      final right = load(many(300, 150));
      compare(load(many(300)), right);
      await pump(
        tester,
        JsonTree.controlled(
          document: right,
          options: const JsonTreeOptions(chunkSize: 100),
        ),
      );
      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pumpAndSettle();
      final inside = find.semantics.byLabel(RegExp('Differences inside'));
      expect(inside, findsOne);
      expect(inside.evaluate().single.label, contains('[100 … 199]'));
      handle.dispose();
    });
  });

  group('Code', () {
    int tinted(WidgetTester tester) => tester
        .widgetList<ColoredBox>(
          find.descendant(
            of: find.byKey(const ValueKey('jsonCodeList')),
            matching: find.byType(ColoredBox),
          ),
        )
        .where((box) => box.color.a > 0.1 && box.color.a < 0.4)
        .length;

    testWidgets('tints the lines until the draft changes', (tester) async {
      final right = load('{"a": 2, "b": [1, 2], "c": 1}');
      compare(load('{"a": 1, "c": 1}'), right);
      await pump(
        tester,
        JsonCode.controlled(document: right, readOnly: false),
        size: const Size(1200, 400),
      );
      expect(tinted(tester), 2);
      await tester.enterText(find.byType(EditableText).first, '{"a": 2}');
      await tester.pumpAndSettle();
      expect(tinted(tester), 0);
    });

    testWidgets('scrolls to a node and opens its fold', (tester) async {
      final document = load(many(400));
      final session = JsonCodeSession(document: document);
      addTearDown(session.dispose);
      await pump(
        tester,
        JsonCode.controlled(document: document, session: session),
      );
      session.collapseAll();
      await tester.pumpAndSettle();
      expect(find.textContaining('300', findRichText: true), findsNothing);
      document.revealNode(document.document.nodeAtPath([300, 'v'])!);
      await tester.pumpAndSettle();
      expect(find.textContaining('300', findRichText: true), findsWidgets);
    });
  });

  group('Table', () {
    testWidgets('names marks for screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      final right = load('[{"id": 1, "v": 2, "o": {"x": [2]}}, {"id": 2}]');
      compare(load('[{"id": 1, "v": 1, "o": {"x": [1]}}]'), right);
      await pump(
        tester,
        JsonTable.controlled(
          document: right,
          options: const JsonTableOptions(flattenNested: false),
        ),
        size: const Size(1200, 400),
      );
      final labels = find.semantics
          .byLabel(RegExp('^id, '))
          .evaluate()
          .map((node) => node.label.split('\n'))
          .toList();
      expect(labels[0], contains('v, 2, Changed'));
      expect(labels[0], contains('id, 1'));
      expect(labels[0].last, allOf(startsWith('o, '), endsWith('inside')));
      expect(labels[1], contains('id, 2, Added'));
      handle.dispose();
    });

    testWidgets('shows the array and row of a node', (tester) async {
      final document = load('{"a": ${many(3)}, "b": ${many(300)}, "c": 1}');
      final session = JsonTableSession(document: document);
      addTearDown(session.dispose);
      await pump(
        tester,
        JsonTable.controlled(document: document, session: session),
      );
      expect(session.targetPath, ['a']);
      document.revealNode(document.document.nodeAtPath(['b', 280, 'v'])!);
      await tester.pumpAndSettle();
      expect(session.targetPath, ['b']);
      expect(find.text('280'), findsWidgets);
      // Not in any table.
      document.revealNode(document.document.nodeAtPath(['c'])!);
      await tester.pumpAndSettle();
      expect(session.targetPath, ['b']);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the bar counts and steps', (tester) async {
    final left = load('{"a": 1, "b": 2}');
    final right = load('{"a": 2, "c": 3}');
    final controller = compare(left, right);
    var closed = false;
    await pump(
      tester,
      JsonCompareBar(controller: controller, onClose: () => closed = true),
    );
    expect(find.text('3 differences'), findsOne);
    expect(find.text('+1'), findsOne);
    expect(find.text('−1'), findsOne);
    expect(find.text('~1'), findsOne);
    await tester.tap(find.byTooltip('Next difference'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3 differences'), findsOne);
    await tester.tap(find.byTooltip('Previous difference'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 3 differences'), findsOne);
    left.load('{"c": 3, "a": 2}');
    await tester.pumpAndSettle();
    expect(find.text('No differences'), findsOne);
    await tester.tap(find.byTooltip('Close'));
    expect(closed, isTrue);
  });

  test('nodes are found in text of any layout', () {
    const source =
        '{ "a\\"b" :1,\n"list":[ ],"s": "x, ]}" , "o":{"n":-1.5e3,"t":true}}';
    final document = JsonDocument.parse(source);
    final map = JsonSourceMap.locate(source, document)!;
    String textOf(List<Object> path) {
      final node = document.nodeAtPath(path)!;
      final range = map.rangeOf(node, document)!;
      return source.substring(range.start, range.end);
    }

    expect(textOf(['a"b']), r'"a\"b" :1');
    expect(textOf(['list']), '"list":[ ]');
    expect(textOf(['s']), '"s": "x, ]}"');
    expect(textOf(['o']), '"o":{"n":-1.5e3,"t":true}');
    expect(textOf(['o', 'n']), '"n":-1.5e3');
    expect(textOf(['o', 't']), '"t":true');
    expect(textOf([]), source);
    expect(JsonSourceMap.locate('[1]', document), isNull);
    expect(JsonSourceMap.locate('{"a', document), isNull);
  });
}
