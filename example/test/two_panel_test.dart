import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree_example/main.dart';
import 'package:flutter_json_tree_example/two_panel_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _json =
    '{"name": "Ada", "big": 12345678901234567890, "tags": ["a", "b"]}';

void main() {
  Future<void> pump(WidgetTester tester, {double width = 1200}) async {
    tester.view.physicalSize = Size(width, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.linux),
        home: const TwoPanelPage(initialJson: _json),
      ),
    );
    await tester.pumpAndSettle();
  }

  JsonEditorController editorOf(WidgetTester tester, int index) => tester
      .widgetList<JsonEditor>(find.byType(JsonEditor, skipOffstage: false))
      .elementAt(index)
      .controller!;

  Future<void> tapTip(WidgetTester tester, String tooltip) async {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
  }

  Future<void> control(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('copies a document across, exactly and undoably', (tester) async {
    await pump(tester);
    final left = editorOf(tester, 0);
    final right = editorOf(tester, 1);
    expect(find.text('New object'), findsOneWidget);

    await tapTip(tester, 'Copy left to right');
    expect(right.document.encode(), left.document.encode());
    expect(right.document.encode(), contains('12345678901234567890'));

    // The panels are independent: an edit on the right stays there.
    right.document.setValue(right.document.nodeAtPath(['name'])!.id, 'Bob');
    await tester.pumpAndSettle();
    expect(left.document.encode(), contains('Ada'));
    expect(left.document.canUndo, isFalse);
    expect(right.document.undo(), isTrue);
    expect(right.document.undo(), isTrue);
    expect(right.document.document.isEmpty, isTrue);
  });

  testWidgets('text still being typed in Code is copied too', (tester) async {
    await pump(tester);
    final field = find.byKey(const ValueKey('jsonCodeField'));
    await tester.enterText(field, '{"typed": true}');
    await tester.pumpAndSettle();
    await tapTip(tester, 'Copy left to right');
    expect(editorOf(tester, 1).document.encode(), '{"typed":true}');

    await tester.enterText(field, '{"typed": ');
    await tester.pumpAndSettle();
    await tapTip(tester, 'Copy left to right');
    expect(find.textContaining('Finish or revert the text'), findsOneWidget);
    expect(editorOf(tester, 1).document.encode(), '{"typed":true}');
  });

  testWidgets('broken JSON from the clipboard opens as text', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, Object?>{'text': '{a: 1'}
          : null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await pump(tester);
    await tapTip(tester, 'Right document');
    await tester.tap(find.text('Paste document'));
    await tester.pumpAndSettle();
    expect(find.byType(JsonCode), findsNWidgets(2));
    await tester.tap(find.text('Repair'));
    await tester.pumpAndSettle();
    expect(editorOf(tester, 1).commitEdits(), isTrue);
    expect(editorOf(tester, 1).document.encode(), '{"a":1}');
  });

  testWidgets('compares the panels and steps through differences', (
    tester,
  ) async {
    await pump(tester);
    await tapTip(tester, 'Copy left to right');
    await tester.tap(find.text('Compare'));
    await tester.pumpAndSettle();
    expect(find.text('No differences'), findsOneWidget);
    final right = editorOf(tester, 1).document;
    right.setValue(right.document.nodeAtPath(['name'])!.id, 'Bob');
    await tester.pumpAndSettle();
    expect(find.text('1 difference'), findsOneWidget);
    await tapTip(tester, 'Next difference');
    expect(find.text('1 of 1 differences'), findsOneWidget);
    expect(right.marks.current, isNotNull);
    // Both panels on one document have nothing to compare.
    await tester.tap(find.text('Same document'));
    await tester.pumpAndSettle();
    expect(find.byType(JsonCompareBar), findsNothing);
    expect(right.marks.isEmpty, isTrue);
  });

  testWidgets('a phone switches to the panel that has the difference', (
    tester,
  ) async {
    await pump(tester, width: 400);
    await tapTip(tester, 'Copy left to right');
    await tester.tap(find.text('Compare'));
    await tester.pumpAndSettle();
    final left = editorOf(tester, 0).document;
    left.remove(left.document.nodeAtPath(['big'])!.id);
    await tester.pumpAndSettle();
    IndexedStack stack() => tester.widget(find.byType(IndexedStack));
    await tester.tap(find.text('Left'));
    await tester.pumpAndSettle();
    expect(stack().index, 0);
    await tapTip(tester, 'Next difference');
    expect(stack().index, 1);
  });

  testWidgets('one document in both panels stays in step', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Same document'));
    await tester.pumpAndSettle();
    final left = editorOf(tester, 0);
    final right = editorOf(tester, 1);
    expect(right.document, same(left.document));
    expect(right.mode, JsonEditorMode.tree);
    expect(left.mode, JsonEditorMode.code);

    right.document.setValue(right.document.nodeAtPath(['name'])!.id, 'Bob');
    await tester.pumpAndSettle();
    expect(left.codeSession.copyTargetText(), contains('"Bob"'));
    expect(left.hasPendingCodeDraft, isFalse);

    // Each panel keeps its own search.
    right.treeSession.search('Bob');
    await tester.pumpAndSettle();
    expect(right.activeSession.searchMatchCount, 1);
    expect(left.activeSession.searchMatchCount, 0);

    await tester.tap(find.text('Same document'));
    await tester.pumpAndSettle();
    expect(editorOf(tester, 1).document.document.isEmpty, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shortcuts act on the focused panel only', (tester) async {
    await pump(tester);
    await tapTip(tester, 'Copy left to right');
    final left = editorOf(tester, 0);
    final right = editorOf(tester, 1);
    await tester.tap(find.byType(JsonTree));
    await tester.pumpAndSettle();
    await control(tester, LogicalKeyboardKey.keyF);
    expect(right.activeSession.searchVisible, isTrue);
    expect(left.activeSession.searchVisible, isFalse);

    await control(tester, LogicalKeyboardKey.keyS);
    expect(find.text('Right saved'), findsOneWidget);
    expect(right.document.isDirty, isFalse);
  });

  testWidgets('the divider resizes the panels', (tester) async {
    await pump(tester);
    final before = tester.getSize(find.byType(JsonEditor).first).width;
    await tester.dragFrom(const Offset(600, 200), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(JsonEditor).first).width,
      greaterThan(before + 80),
    );
    await tester.dragFrom(const Offset(700, 200), const Offset(900, 0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone shows one panel at a time', (tester) async {
    await pump(tester, width: 390);
    expect(find.byType(JsonCode), findsOneWidget);
    expect(find.byType(JsonTree), findsNothing);
    await tapTip(tester, 'Copy left to right');
    expect(find.byType(JsonTree), findsOneWidget);
    expect(find.byType(JsonCode), findsNothing);
    await tester.tap(find.text('Left'));
    await tester.pumpAndSettle();
    expect(find.byType(JsonCode), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens from the showcase with its document', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const JsonTreeExampleApp());
    await tester.pumpAndSettle();
    await tapTip(tester, 'Two panels');
    expect(find.byType(TwoPanelPage), findsOneWidget);
    expect(editorOf(tester, 0).document.encode(), contains('metadata'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TwoPanelPage), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
