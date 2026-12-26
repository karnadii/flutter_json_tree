import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/text_search.dart'
    show AsciiCaseInsensitivePattern, findTextMatches;
import 'package:flutter_json_tree/src/widgets/code_perf_counters.dart';

import 'support/button_finders.dart';

import 'package:flutter_json_tree/src/widgets/json_code.dart'
    show debugCodeDisplayRange;

Widget _wrap(
  Widget child, {
  Key? key,
  double width = 800,
  double height = 600,
  TextDirection textDirection = TextDirection.ltr,
}) => MaterialApp(
  key: key,
  home: Directionality(
    textDirection: textDirection,
    child: Scaffold(
      body: SizedBox(width: width, height: height, child: child),
    ),
  ),
);

ScrollPosition _horizontalTablePosition(WidgetTester tester) {
  final scrollables = tester.stateList<ScrollableState>(
    find.descendant(
      of: find.byType(JsonTable),
      matching: find.byType(Scrollable),
    ),
  );
  return scrollables
      .firstWhere(
        (s) =>
            s.axisDirection == AxisDirection.right ||
            s.axisDirection == AxisDirection.left,
      )
      .position;
}

void main() {
  group('Core performance regressions', () {
    test('move edit preserves sibling order and node ids', () {
      final doc = JsonDocument.fromValue({
        'list': [
          {'id': 0},
          {'id': 1},
          {'id': 2},
          {'id': 3},
        ],
        'target': <String, Object?>{},
      });
      final list = doc.nodeAtPath(['list'])!;
      final item1 = doc.nodeAtPath(['list', 1])!;
      final item2 = doc.nodeAtPath(['list', 2])!;
      final target = doc.nodeAtPath(['target'])!;

      final movedSameParent = doc.move(item2.id, list.id, index: 0);
      expect(movedSameParent.applied, isTrue);
      final afterSame = movedSameParent.document;
      expect(
        [
          for (final child in afterSame.childrenOf(
            afterSame.nodeById(list.id)!,
          ))
            afterSame.subtreeJsonValue(child),
        ],
        [
          {'id': 2},
          {'id': 0},
          {'id': 1},
          {'id': 3},
        ],
      );
      expect(afterSame.nodeById(item2.id)!.arrayIndex, 0);
      expect(afterSame.nodeById(item1.id)!.arrayIndex, 2);

      final movedCross = afterSame.move(item1.id, target.id, newKey: 'picked');
      expect(movedCross.applied, isTrue);
      final afterCross = movedCross.document;
      expect(afterCross.nodeAtPath(['target', 'picked', 'id'])!.value, 1);
      expect(afterCross.nodeById(item1.id)!.key, 'picked');
      expect(afterCross.toJson(), {
        'list': [
          {'id': 2},
          {'id': 0},
          {'id': 3},
        ],
        'target': {
          'picked': {'id': 1},
        },
      });
    });

    test('batch renameKey edits rename multiple siblings accurately', () {
      final doc = JsonDocument.fromValue({
        'first': 1,
        'second': {'nested': 2},
        'third': [3, 4],
      });
      final first = doc.nodeAtPath(['first'])!;
      final nested = doc.nodeAtPath(['second', 'nested'])!;
      final third = doc.nodeAtPath(['third'])!;

      final result = doc.applyEdits([
        JsonRenameKeyEdit(targetId: first.id, newKey: 'alpha'),
        JsonRenameKeyEdit(targetId: nested.id, newKey: 'beta'),
        JsonRenameKeyEdit(targetId: third.id, newKey: 'gamma'),
      ]);
      expect(result.applied, isTrue);
      final updated = result.document;
      expect(updated.nodeById(first.id)!.key, 'alpha');
      expect(updated.nodeById(nested.id)!.key, 'beta');
      expect(updated.nodeById(third.id)!.key, 'gamma');
      expect(updated.toJson(), {
        'alpha': 1,
        'second': {'beta': 2},
        'gamma': [3, 4],
      });
    });

    test('deep nested JSON strings parse, edit, and encode iteratively without overflow', () {
      Object? payload = {'leaf': 'ok'};
      for (var i = 0; i < 10; i++) {
        payload = {'layer_$i': jsonEncode(payload)};
      }
      final doc = JsonDocument.fromValue(
        payload,
        parseNestedJsonStrings: true,
        nestedJsonStringMaxLength: 100000,
      );
      expect(doc.root, isNotNull);
      final path = <Object>[for (var i = 9; i >= 0; i--) 'layer_$i', 'leaf'];
      final leaf = doc.nodeAtPath(path);
      expect(leaf, isNotNull);
      expect(leaf!.value, 'ok');

      final edited = doc.setValue(leaf.id, 'updated');
      expect(edited.applied, isTrue);
      expect(edited.document.nodeAtPath(path)!.value, 'updated');

      final encoded = edited.document.encodeNode(edited.document.root!);
      final reparsed = JsonDocument.fromValue(
        encoded,
        parseNestedJsonStrings: true,
        nestedJsonStringMaxLength: 100000,
      );
      expect(reparsed.nodeAtPath(path)!.value, 'updated');

      // Also verify iterative parse/encode at 300 nesting levels.
      Object deepObj = 'bottom';
      for (var i = 0; i < 300; i++) {
        deepObj = {'n': deepObj};
      }
      final deepDoc = JsonDocument.fromValue(deepObj);
      final deepEncoded = deepDoc.encodeNode(deepDoc.root!);
      final deepReparsed = JsonDocument.parse(deepEncoded);
      expect(deepReparsed.depth, deepDoc.depth);
    });

    test('extractSubtree handles child extraction and rejects root', () {
      final controller = JsonDocumentController()
        ..loadValue({
          'keep': {
            'items': [10, 20],
          },
          'drop': 'x',
        });
      addTearDown(controller.dispose);
      final rootId = controller.document.root!.id;
      final rejected = controller.extractSubtree(rootId);
      expect(rejected.applied, isFalse);
      expect(rejected.validation.code, JsonEditErrorCode.cannotExtractRoot);

      final keep = controller.document.nodeAtPath(['keep'])!;
      final extracted = controller.extractSubtree(keep.id);
      expect(extracted.applied, isTrue);
      expect(controller.document.toJson(), {
        'items': [10, 20],
      });
    });
  });

  group('Tree performance regressions', () {
    test('chunked expandAll expands synthetic chunks across large array', () {
      final controller = JsonDocumentController()
        ..loadValue({
          'items': [
            for (var i = 0; i < 350; i++) {'id': i},
          ],
        });
      final session = JsonTreeSession(document: controller, chunkSize: 100);
      addTearDown(() {
        session.dispose();
        controller.dispose();
      });

      session.expandAll();
      final visible = session.visibleNodes;
      expect(
        visible.where((n) => !n.isRangeChunk && n.key == 'id').length,
        350,
      );
      expect(visible.where((n) => n.isRangeChunk), isNotEmpty);
    });

    test(
      'collapsing and expanding outer node preserves inner collapsed children',
      () {
        final controller = JsonDocumentController()
          ..loadValue({
            'outer': {
              'inner': {'secret': 1, 'more': 2},
              'sibling': 'visible',
            },
          });
        final session = JsonTreeSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });

        final outer = controller.document.nodeAtPath(['outer'])!;
        final inner = controller.document.nodeAtPath(['outer', 'inner'])!;
        session.expandAll();
        expect(session.isExpanded(outer), isTrue);
        expect(session.isExpanded(inner), isTrue);

        session.setExpanded(inner, false);
        expect(session.visibleNodes.any((n) => n.key == 'secret'), isFalse);

        session.setExpanded(outer, false);
        expect(session.visibleNodes.any((n) => n.key == 'sibling'), isFalse);

        session.setExpanded(outer, true);
        expect(session.isExpanded(inner), isFalse);
        expect(session.visibleNodes.any((n) => n.key == 'sibling'), isTrue);
        expect(session.visibleNodes.any((n) => n.key == 'secret'), isFalse);
      },
    );

    test('selectRangeTo spans collections and respects collapsed subtrees', () {
      final controller = JsonDocumentController()
        ..loadValue({
          'a': {'x': 1, 'y': 2},
          'b': [10, 20],
          'c': 'end',
        });
      final session = JsonTreeSession(document: controller);
      addTearDown(() {
        session.dispose();
        controller.dispose();
      });

      final a = controller.document.nodeAtPath(['a'])!;
      final b = controller.document.nodeAtPath(['b'])!;
      final c = controller.document.nodeAtPath(['c'])!;
      session.setExpanded(controller.document.root!, true);
      session.setExpanded(a, true);
      session.setExpanded(b, false);

      final aX = controller.document.nodeAtPath(['a', 'x'])!;
      session.selectRangeTo(aX);
      session.selectRangeTo(c);

      expect(session.isSelected(aX), isTrue);
      expect(
        session.isSelected(controller.document.nodeAtPath(['a', 'y'])!),
        isTrue,
      );
      expect(session.isSelected(b), isTrue);
      expect(session.isSelected(c), isTrue);
    });
  });

  group('Code performance regressions', () {
    test('nested fold displayRange handles outer fold over inner fold', () {
      const source =
          '{\n'
          '  "outer": {\n'
          '    "inner": [\n'
          '      1,\n'
          '      2\n'
          '    ]\n'
          '  }\n'
          '}';
      final outerLine = 1;
      final innerLine = 2;
      final outerStart = source.indexOf('"outer"');
      final outerBrace = source.indexOf('{', outerStart);
      final outerClose = source.lastIndexOf('}', source.length - 2);
      final expectedFull =
          '  "outer": {…${'\u2060' * (outerClose - outerBrace - 2)}}';
      expect(
        debugCodeDisplayRange(
          source,
          {outerLine, innerLine},
          source.indexOf('\n') + 1,
          outerClose + 1,
        ),
        expectedFull,
      );
      expect(
        debugCodeDisplayRange(
          source,
          {outerLine, innerLine},
          outerBrace + 1,
          outerClose,
        ),
        '…${'\u2060' * (outerClose - outerBrace - 2)}',
      );
    });

    testWidgets('followViewport reaches and edits end of long single line', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final longValue = List.filled(400, 'segment_').join();
      final controller = JsonDocumentController()
        ..loadValue({'text': longValue});
      final session = JsonCodeSession(document: controller);
      addTearDown(() {
        session.dispose();
        controller.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: controller,
            session: session,
            readOnly: false,
            autofocus: true,
          ),
          width: 900,
          height: 500,
        ),
      );
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonCodeField')),
      );
      final tc = field.controller!;
      final endOffset = tc.text.lastIndexOf('"');
      tc.selection = TextSelection.collapsed(offset: endOffset);
      await tester.pumpAndSettle();

      final nextText = tc.text.replaceRange(endOffset, endOffset, '_TAIL');
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        nextText,
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();

      expect(
        controller.document.nodeAtPath(['text'])!.value as String,
        endsWith('_TAIL'),
      );
    });

    testWidgets(
      'string-value fast path avoids syntax decodes, tracks revert, and respects escapes/keys',
      (tester) async {
        tester.view.physicalSize = const Size(900, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final controller = JsonDocumentController()
          ..loadValue({'greeting': 'hello', 'other': 'world'});
        final session = JsonCodeSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonCode.controlled(
              document: controller,
              session: session,
              readOnly: false,
              autofocus: true,
            ),
            width: 900,
            height: 500,
          ),
        );
        await tester.pumpAndSettle();

        final tc = tester
            .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
            .controller!;
        final initial = tc.text;

        JsonCodePerfCounters.reset();
        final edited = initial.replaceFirst('hello', 'hello!');
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: edited,
            selection: TextSelection.collapsed(
              offset: edited.indexOf('hello!') + 6,
            ),
          ),
        );
        await tester.pump();

        expect(JsonCodePerfCounters.syntaxDecodes, 0);
        expect(session.isValid, isTrue);
        expect(session.isDiverged, isTrue);

        // Reverting back to the original string restores non-diverged state
        // without running a full decode.
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: initial,
            selection: TextSelection.collapsed(
              offset: initial.indexOf('hello') + 5,
            ),
          ),
        );
        await tester.pump();

        expect(JsonCodePerfCounters.syntaxDecodes, 0);
        expect(session.isValid, isTrue);
        expect(session.isDiverged, isFalse);

        // Typing a structural backslash falls back to validation.
        final escaped = initial.replaceFirst('hello', r'he\llo');
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: escaped,
            selection: TextSelection.collapsed(
              offset: escaped.indexOf(r'he\llo') + 3,
            ),
          ),
        );
        await tester.pump();
        expect(JsonCodePerfCounters.syntaxDecodes, greaterThan(0));
        expect(session.isValid, isFalse);
      },
    );

    testWidgets(
      'duplicate keys after Apply stay diverged when edited back and forth',
      (tester) async {
        tester.view.physicalSize = const Size(900, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final controller = JsonDocumentController()..loadValue({'a': '2'});
        final session = JsonCodeSession(document: controller);
        final editor = JsonEditorController(document: controller);
        addTearDown(() {
          editor.dispose();
          controller.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonCode.controlled(
              document: controller,
              session: session,
              readOnly: false,
              autofocus: true,
            ),
            width: 900,
            height: 500,
          ),
        );
        await tester.pumpAndSettle();

        const dupText = '{\n    "a": "1",\n    "a": "2"\n}';
        await tester.enterText(
          find.byKey(const ValueKey('jsonCodeField')),
          dupText,
        );
        await tester.pump();
        session.apply();
        await tester.pumpAndSettle();

        final modifiedFirstDup = dupText.replaceFirst('"1"', '"9"');
        final tc = tester
            .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
            .controller!;
        final start = dupText.indexOf('1');
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: modifiedFirstDup,
            selection: TextSelection.collapsed(offset: start + 1),
          ),
        );
        await tester.pump();

        // Still matches baseline {'a': '2'} semantically, so isDiverged is false;
        // verify it did not falsely take an unguarded canonical fast path if a
        // structural difference exists vs canonical pretty text.
        expect(session.isValid, isTrue);
        expect(tc.text, modifiedFirstDup);
        expect(
          session.isDiverged,
          isFalse,
          reason: 'semantic equality with baseline remains accurate',
        );

        final modifiedSecond = modifiedFirstDup.replaceFirst('"2"', '"7"');
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: modifiedSecond,
            selection: TextSelection.collapsed(
              offset: modifiedSecond.indexOf('"7"') + 2,
            ),
          ),
        );
        await tester.pump();
        expect(session.isValid, isTrue);
        expect(session.isDiverged, isTrue);
      },
    );
  });

  group('Table performance regressions', () {
    List<Map<String, Object?>> wideRows() => [
      for (var r = 0; r < 6; r++)
        {for (var c = 0; c < 40; c++) 'c$c': 'r${r}_v$c'},
    ];

    testWidgets(
      'horizontal virtualization bounds mounted columns and scrolls to far end in LTR and RTL',
      (tester) async {
        for (final direction in [TextDirection.ltr, TextDirection.rtl]) {
          tester.view.physicalSize = const Size(800, 500);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final controller = JsonDocumentController()..loadValue(wideRows());
          final session = JsonTableSession(document: controller);
          addTearDown(() {
            session.dispose();
            controller.dispose();
          });

          await tester.pumpWidget(
            _wrap(
              JsonTable.controlled(
                document: controller,
                session: session,
                options: const JsonTableOptions(
                  maxColumns: 40,
                  columnWidth: 160,
                ),
              ),
              key: ValueKey(direction),
              width: 800,
              height: 500,
              textDirection: direction,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('c0'), findsOneWidget);
          expect(find.text('r0_v0'), findsOneWidget);
          expect(find.text('c39'), findsNothing);
          expect(find.text('r0_v39'), findsNothing);

          final hPos = _horizontalTablePosition(tester);
          hPos.jumpTo(hPos.maxScrollExtent);
          await tester.pumpAndSettle();

          expect(find.text('c39'), findsOneWidget);
          expect(find.text('r0_v39'), findsOneWidget);
          expect(find.text('r0_v0'), findsNothing);
        }
      },
    );

    testWidgets(
      'pinned table cell editor survives horizontal scroll away and commits edit',
      (tester) async {
        tester.view.physicalSize = const Size(800, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final controller = JsonDocumentController()..loadValue(wideRows());
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTable.controlled(
              document: controller,
              session: session,
              readOnly: false,
              options: const JsonTableOptions(maxColumns: 40, columnWidth: 160),
            ),
            width: 800,
            height: 500,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('r0_v0'));
        await tester.pumpAndSettle();
        final cellField = find.byKey(const ValueKey('jsonTableCellField'));
        expect(cellField, findsOneWidget);

        await tester.enterText(cellField, 'edited_c0');
        await tester.pump();

        // Scroll horizontally past c0 so c0 falls before the visible column window.
        final hPos = _horizontalTablePosition(tester);
        hPos.jumpTo(hPos.maxScrollExtent);
        await tester.pumpAndSettle();

        // Pinned editor remains mounted and preserves its text.
        expect(cellField, findsOneWidget);
        expect(
          tester.widget<TextField>(cellField).controller!.text,
          'edited_c0',
        );
        expect(find.text('c39'), findsOneWidget);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(controller.document.nodeAtPath([0, 'c0'])!.value, 'edited_c0');
      },
    );

    testWidgets('iterative deep JSON compare sorts nested structures cleanly', (
      tester,
    ) async {
      Object? deep(int leafValue) {
        Object? current = leafValue;
        for (var i = 0; i < 30; i++) {
          current = i.isEven ? {'k': current} : [current];
        }
        return current;
      }

      final controller = JsonDocumentController()
        ..loadValue([
          {'id': 'id_1', 'payload': deep(30)},
          {'id': 'id_2', 'payload': deep(10)},
          {'id': 'id_3', 'payload': deep(20)},
        ]);
      final session = JsonTableSession(document: controller);
      addTearDown(() {
        session.dispose();
        controller.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: controller,
            session: session,
            options: const JsonTableOptions(flattenNested: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('payload'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('id_2')).dy,
        lessThan(tester.getTopLeft(find.text('id_3')).dy),
      );
      expect(
        tester.getTopLeft(find.text('id_3')).dy,
        lessThan(tester.getTopLeft(find.text('id_1')).dy),
      );

      await tester.tap(find.text('payload'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('id_1')).dy,
        lessThan(tester.getTopLeft(find.text('id_3')).dy),
      );
      expect(
        tester.getTopLeft(find.text('id_3')).dy,
        lessThan(tester.getTopLeft(find.text('id_2')).dy),
      );
    });

    testWidgets(
      'encodeSelectedRows formats compact and indented JSON arrays consistently',
      (tester) async {
        final controller = JsonDocumentController()
          ..loadValue([
            {'id': 1, 'name': 'alpha'},
            {'id': 2, 'name': 'beta'},
          ]);
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            JsonTable.controlled(
              document: controller,
              session: session,
              options: const JsonTableOptions(enableRowSelection: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final row0 = controller.document.nodeAtPath([0])!;
        session.selectRows([row0.id]);
        await tester.pump();

        expect(
          session.encodeSelectedRows(indent: ''),
          '[\n{\n"id": 1,\n"name": "alpha"\n}\n]',
        );
        expect(
          session.encodeSelectedRows(indent: '  '),
          '[\n  {\n    "id": 1,\n    "name": "alpha"\n  }\n]',
        );
      },
    );
  });

  group('Review audit regressions', () {
    test('P1: switching searchOptions to case-insensitive does not crash', () {
      final controller = JsonDocumentController()
        ..loadValue({
          'Hello': 'WORLD',
          'nested': {'Key': 'hello'},
        });
      final session = JsonTreeSession(document: controller);
      addTearDown(() {
        session.dispose();
        controller.dispose();
      });

      session.expandAll();
      session.search(
        'hello',
        options: const JsonSearchOptions(caseSensitive: true),
      );
      expect(session.visibleMatchCount, 1);

      session.setSearchOptions(const JsonSearchOptions(caseSensitive: false));
      expect(session.visibleMatchCount, 2);

      session.setSearchOptions(const JsonSearchOptions(caseSensitive: true));
      expect(session.visibleMatchCount, 1);

      session.clearSearch();
      session.setSearchOptions(const JsonSearchOptions(caseSensitive: false));
      session.search('world');
      expect(session.visibleMatchCount, 1);
    });

    test(
      'P1: scalar replacement clears hasNestedJson and keeps encoding valid',
      () {
        final doc = JsonDocument.fromValue({
          'obj': '{"a":1}',
          'arr': '[10,20]',
          'emptyObj': '{}',
          'emptyArr': '[]',
        }, parseNestedJsonStrings: true);

        final obj = doc.nodeAtPath(['obj'])!;
        expect(obj.hasNestedJson, isTrue);
        expect(obj.isCollection, isTrue);

        final afterObj = doc.setValue(obj.id, 'hello').document;
        final replacedObj = afterObj.nodeById(obj.id)!;
        expect(replacedObj.hasNestedJson, isFalse);
        expect(replacedObj.isCollection, isFalse);
        expect(replacedObj.childCount, 0);
        expect(afterObj.toJson(), {
          'obj': 'hello',
          'arr': '[10,20]',
          'emptyObj': '{}',
          'emptyArr': '[]',
        });
        expect(jsonDecode(afterObj.encode()), {
          'obj': 'hello',
          'arr': '[10,20]',
          'emptyObj': '{}',
          'emptyArr': '[]',
        });

        final arr = afterObj.nodeAtPath(['arr'])!;
        final afterArr = afterObj.setValue(arr.id, 42).document;
        final replacedArr = afterArr.nodeById(arr.id)!;
        expect(replacedArr.hasNestedJson, isFalse);
        expect(replacedArr.isCollection, isFalse);
        expect(replacedArr.kind, JsonNodeKind.number);

        final emptyObj = afterArr.nodeAtPath(['emptyObj'])!;
        final afterEmpty = afterArr
            .applyEdit(
              JsonChangeTypeEdit(
                targetId: emptyObj.id,
                newKind: JsonNodeKind.string,
                initialValue: 'done',
              ),
            )
            .document;
        final replacedEmpty = afterEmpty.nodeById(emptyObj.id)!;
        expect(replacedEmpty.hasNestedJson, isFalse);
        expect(replacedEmpty.isCollection, isFalse);
        expect(replacedEmpty.value, 'done');

        // Exercise _runBatchLeafUpdates as well.
        final emptyArr = afterEmpty.nodeAtPath(['emptyArr'])!;
        final batched = afterEmpty.applyEdits([
          JsonSetValueEdit(targetId: emptyArr.id, value: 'plain'),
        ]).document;
        final replacedBatch = batched.nodeById(emptyArr.id)!;
        expect(replacedBatch.hasNestedJson, isFalse);
        expect(replacedBatch.isCollection, isFalse);
        expect(jsonDecode(batched.encode()), {
          'obj': 'hello',
          'arr': 42,
          'emptyObj': 'done',
          'emptyArr': 'plain',
        });
      },
    );

    test('P2: encoder escapes unpaired UTF-16 surrogates identically to dart:convert', () {
      final payload = <String, Object?>{
        'loneHigh': '\uD800',
        'loneLow': '\uDC00',
        'reversed': '\uDC00\uD800',
        'validPair': '\uD83D\uDE00',
        'loneThenPair': '\uD800\uD83D\uDE00',
        'pairThenLone': '\uD83D\uDE00\uDC00',
        'mixedAscii': '\uD800a\uDC00',
        'key_\uD800': 'val_\uDC00',
      };
      final doc = JsonDocument.fromValue(payload);

      final compact = doc.encode();
      expect(compact, jsonEncode(payload));
      expect(
        doc.encode(indent: '  '),
        const JsonEncoder.withIndent('  ').convert(payload),
      );

      final utf8RoundTrip = jsonDecode(utf8.decode(utf8.encode(compact)));
      expect(utf8RoundTrip, payload);
    });

    testWidgets(
      'P2: Code fold control uses InkWell and activates via Enter and Space',
      (tester) async {
        tester.view.physicalSize = const Size(900, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrap(
            const JsonCode(
              data: {
                'outer': {'inner': 'secret_value'},
              },
            ),
            width: 900,
            height: 500,
          ),
        );
        await tester.pumpAndSettle();

        String shownCode() {
          final field = find.byKey(const ValueKey('jsonCodeField'));
          return tester
              .widget<TextField>(field)
              .controller!
              .buildTextSpan(
                context: tester.element(field),
                withComposing: false,
              )
              .toPlainText();
        }

        final foldInkWell = find.byWidgetPredicate(
          (w) => w is InkWell && w.key == const ValueKey('jsonCodeFold-0'),
        );
        expect(foldInkWell, findsOneWidget);
        expect(shownCode(), contains('secret_value'));

        final innerRow = find.descendant(
          of: foldInkWell,
          matching: find.byType(Row),
        );
        final focusNode = Focus.of(tester.element(innerRow.first));
        expect(focusNode.canRequestFocus, isTrue);
        focusNode.requestFocus();
        await tester.pump();
        expect(focusNode.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(shownCode(), isNot(contains('secret_value')));

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(shownCode(), contains('secret_value'));
      },
    );

    testWidgets(
      'P2: literal ASCII case-insensitive search runs in linear time and falls back on non-ASCII',
      (tester) async {
        final haystackMiss = 'a' * 100000;
        final haystackHit = '${'a' * 90000}A${'a' * 9999}B';
        final needleMiss = '${'a' * 10000}b';
        final needleHit = '${'a' * 10000}A';

        final patMiss = AsciiCaseInsensitivePattern.tryCompile(needleMiss)!;
        expect(patMiss.hasMatch(haystackMiss), isFalse);
        expect(patMiss.findAll(haystackMiss), isEmpty);

        final patHit = AsciiCaseInsensitivePattern.tryCompile(needleHit)!;
        expect(patHit.hasMatch(haystackMiss), isTrue);
        expect(patHit.findAll(haystackMiss)!.length, 9);

        final hitAtEnd = patMiss.findAll(haystackHit);
        expect(hitAtEnd, [const JsonTextMatch(90000, 100001)]);

        // Non-ASCII fallback: Kelvin sign U+212A matches 'k' via RegExp.
        final unicodeResult = findTextMatches(
          'a\u212Ab',
          'akb',
          const JsonSearchOptions(caseSensitive: false),
        );
        expect(unicodeResult.error, isNull);
        expect(unicodeResult.matches, [const JsonTextMatch(0, 3)]);
        expect(
          AsciiCaseInsensitivePattern.tryCompile('k')!.hasMatch('a\u212Ab'),
          isNull,
        );

        // Table search on repetitive cells uses the same linear matcher.
        final controller = JsonDocumentController()
          ..loadValue([
            {'id': 'miss', 'text': 'a' * 50000},
            {'id': 'hit', 'text': '${'a' * 50000}B'},
          ]);
        final session = JsonTableSession(document: controller);
        addTearDown(() {
          session.dispose();
          controller.dispose();
        });

        await tester.pumpWidget(
          _wrap(JsonTable.controlled(document: controller, session: session)),
        );
        await tester.pumpAndSettle();

        session.search('${'a' * 5000}b');
        await tester.pump();

        expect(session.searchMatchCount, 1);
        expect(
          session.searchMatches.single.rowId,
          controller.document.nodeAtPath([1])!.id,
        );
      },
    );
  });
}
