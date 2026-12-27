import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/text_boundaries.dart';
import 'package:flutter_json_tree/src/widgets/json_editor_viewport.dart';

/// Half of a character, which JSON may hold but Flutter cannot draw.
const _half = '\ud83d';
const _shown = '\ufffd';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(800, 600),
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

void main() {
  test('drawableText keeps the length and whole characters', () {
    expect(drawableText('a$_half'), 'a$_shown');
    expect(drawableText('\udc00b'), '${_shown}b');
    expect(drawableText('$_half$_half\ude00'), '$_shown😀');
    const text = 'plain 😀 text';
    expect(identical(drawableText(text), text), isTrue);
    expect(textStart('ab😀cd', 3), 'ab');
    expect(textStart('ab😀cd', 4), 'ab😀');
  });

  group('half of a character', () {
    for (final mode in JsonEditorMode.values) {
      testWidgets('is drawn in ${mode.name}, also with a search', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final document = JsonDocumentController()
          ..loadValue([
            {'k$_half': 'v$_half', 'n': 1},
            {'k$_half': '😀', 'n': 2},
          ]);
        final editor = JsonEditorController(
          document: document,
          initialMode: mode,
        );
        addTearDown(document.dispose);
        addTearDown(editor.dispose);
        await _pump(
          tester,
          JsonEditor.controlled(controller: editor, readOnly: false),
        );
        expect(tester.takeException(), isNull);
        editor.activeSession.search('v');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }

    testWidgets('stays in the value when nothing was typed', (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'k$_half': 'v$_half'});
      final session = JsonTreeSession(document: document);
      addTearDown(document.dispose);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonTree.controlled(
          document: document,
          session: session,
          readOnly: false,
        ),
      );
      final node = document.document.nodeAtPath(['k$_half'])!;
      for (final field in [JsonTreeEditField.value, JsonTreeEditField.key]) {
        session.beginEdit(node.id, field: field);
        await tester.pumpAndSettle();
        expect(find.byType(EditableText), findsOneWidget);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(document.document.toJson(), {'k$_half': 'v$_half'});
      expect(document.canUndo, isFalse);
    });

    testWidgets('is drawn in the windows too', (tester) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'k$_half': 'v$_half'},
          {'k$_half': 'w'},
        ]);
      addTearDown(document.dispose);
      late BuildContext context;
      await _pump(
        tester,
        Builder(
          builder: (inner) {
            context = inner;
            return const SizedBox();
          },
        ),
        size: const Size(1000, 800),
      );
      final list = document.document.nodes.first;
      for (final open in [
        () => showJsonCsvExportDialog(
          context,
          document: document.document,
          node: list,
        ),
        () => showJsonTransformDialog(
          context,
          document: document.document,
          node: list,
        ),
      ]) {
        unawaited(open());
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(tester.takeException(), isNull);
        Navigator.of(context).pop();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('is drawn in a draft that holds it as it is', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final session = JsonCodeSession(document: document);
      addTearDown(document.dispose);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonCode.controlled(
          document: document,
          session: session,
          readOnly: false,
        ),
      );
      session.setDraft('{"a": "$_half"}');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(session.draft!.text, '{"a": "$_half"}');
    });

    test('never ends up in a message', () {
      const strings = JsonEditorStrings();
      String message(String source) {
        try {
          JsonDocument.parse(source);
        } on JsonSyntaxError catch (error) {
          return strings.syntaxError(error);
        }
        return '';
      }

      expect(message('[1, 😀]'), contains('😀'));
      expect(message('$_half"'), contains(_shown));
      expect(message('{"${'😀' * 20}" 1}'), isNot(contains(_shown)));
      for (final source in ['[1,😀', '{😀:1}', '["a" "${'😀' * 20}"]']) {
        final text = message(source);
        expect(drawableText(text), text, reason: source);
      }
    });
  });

  testWidgets('a sheet whose view is gone only closes', (tester) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    final editor = JsonEditorController(document: document);
    addTearDown(document.dispose);
    addTearDown(editor.dispose);
    await _pump(
      tester,
      JsonEditor.controlled(controller: editor, readOnly: false),
      size: const Size(400, 800),
    );
    await tester.longPress(find.textContaining('a : 1', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('jsonTreeActionSheet')), findsOneWidget);
    editor.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();
    // Turning the phone builds the sheet again.
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duplicate'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('jsonTreeActionSheet')), findsNothing);
    expect(document.document.toJson(), {'a': 1});
  });

  testWidgets('a cell menu whose table is gone does nothing', (tester) async {
    final document = JsonDocumentController()
      ..loadValue([
        {'a': 'one'},
        {'a': 'two'},
      ]);
    final editor = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.table,
    );
    addTearDown(document.dispose);
    addTearDown(editor.dispose);
    await _pump(
      tester,
      JsonEditor.controlled(controller: editor, readOnly: false),
      size: const Size(1200, 800),
    );
    await tester.tap(
      find.textContaining('two', findRichText: true),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('Duplicate'), findsOneWidget);
    editor.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();
    if (find.text('Duplicate').evaluate().isNotEmpty) {
      await tester.tap(find.text('Duplicate'));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    expect(document.document.toJson(), hasLength(2));
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('an editor whose view is gone keeps the text and says why', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'a': 'one'});
    final editor = JsonEditorController(document: document);
    addTearDown(document.dispose);
    addTearDown(editor.dispose);
    await _pump(
      tester,
      JsonEditor.controlled(controller: editor, readOnly: false),
      size: const Size(400, 800),
    );
    await tester.longPress(find.textContaining('one', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'two');
    editor.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('two'), findsOneWidget);
    expect(find.text(const JsonEditorStrings().draftOutdated), findsWidgets);
    expect(document.document.toJson(), {'a': 'one'});
  });

  for (final mode in [JsonEditorMode.code, JsonEditorMode.table]) {
    testWidgets('the replace preview can outlive ${mode.name}', (tester) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'a': 'one'},
        ]);
      final editor = JsonEditorController(
        document: document,
        initialMode: mode,
      );
      addTearDown(document.dispose);
      addTearDown(editor.dispose);
      await _pump(
        tester,
        JsonEditor.controlled(controller: editor, readOnly: false),
      );
      editor.activeSession
        ..setSearchVisible(true)
        ..search('one');
      await tester.pumpAndSettle();
      if (find
          .byKey(const ValueKey('jsonFindReplaceField'))
          .evaluate()
          .isEmpty) {
        await tester.tap(find.byTooltip('Toggle replace'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Preview changes'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      editor.requestMode(JsonEditorMode.tree);
      await tester.pumpAndSettle();
      document.loadValue([
        {'a': 'one more'},
      ]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final mode in JsonEditorMode.values) {
    testWidgets('find and replace leave room for ${mode.name} above a '
        'keyboard', (tester) async {
      final document = JsonDocumentController()
        ..loadValue([
          for (var i = 0; i < 20; i++) {'name': 'item $i'},
        ]);
      final editor = JsonEditorController(
        document: document,
        initialMode: mode,
      );
      addTearDown(document.dispose);
      addTearDown(editor.dispose);
      await _pump(
        tester,
        JsonEditor.controlled(controller: editor, readOnly: false),
        size: const Size(500, 600),
      );
      editor.activeSession.setSearchVisible(true);
      await tester.pumpAndSettle();
      if (find
          .byKey(const ValueKey('jsonFindReplaceField'))
          .evaluate()
          .isEmpty) {
        await tester.tap(find.byTooltip('Toggle replace'));
        await tester.pumpAndSettle();
      }
      final field = find.byKey(const ValueKey('jsonFindReplaceField'));
      await tester.showKeyboard(field);
      await tester.pumpAndSettle();
      final focus = FocusManager.instance.primaryFocus;
      // 48 for the mode toggle, and 190 for the pane.
      tester.view.physicalSize = const Size(500, 240);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(FocusManager.instance.primaryFocus, focus);
      final content = mode == JsonEditorMode.tree
          ? find.byKey(const ValueKey('jsonTreeViewport'))
          : find.byType(JsonEditorViewport);
      expect(tester.getSize(content.first).height, greaterThan(40));
    });
  }

  testWidgets('a message with a button fits beside large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final document = JsonDocumentController()..loadValue({'a': 1});
    final session = JsonCodeSession(document: document);
    addTearDown(document.dispose);
    addTearDown(session.dispose);
    await _pump(
      tester,
      JsonCode.controlled(
        document: document,
        session: session,
        readOnly: false,
      ),
      size: const Size(360, 640),
    );
    session.setDraft('{"a": 2}');
    await tester.pumpAndSettle();
    document.setValue(document.document.nodeAtPath(['a'])!.id, 3);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final button = tester.getRect(find.text('Replace document with draft'));
    final message = tester.getRect(find.byKey(const ValueKey('jsonCodeError')));
    expect(button.right, lessThanOrEqualTo(360));
    expect(button.top, greaterThan(message.bottom - 1));
    expect(message.width, greaterThan(200));
  });

  testWidgets('an empty table fits in a very low pane', (tester) async {
    final document = JsonDocumentController()..loadValue(<Object?>[]);
    addTearDown(document.dispose);
    for (var height = 60.0; height < 260; height += 10) {
      await _pump(
        tester,
        JsonTable.controlled(document: document, readOnly: false),
        size: Size(400, height),
      );
      expect(tester.takeException(), isNull, reason: '$height');
    }
  });

  testWidgets('a letter typed while searching stays after a mode switch', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    final editor = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.code,
    );
    addTearDown(document.dispose);
    addTearDown(editor.dispose);
    await _pump(
      tester,
      JsonEditor.controlled(controller: editor, readOnly: false),
    );
    final field = find.byKey(const ValueKey('jsonCodeField'));
    TextEditingController text() => tester.widget<TextField>(field).controller!;
    Future<void> typeAtEnd(String letter) async {
      final before = text().text;
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: '$before$letter',
          selection: TextSelection.collapsed(offset: before.length + 1),
        ),
      );
      await tester.pumpAndSettle();
    }

    editor.codeSession.search('a');
    await tester.pumpAndSettle();
    await tester.showKeyboard(field);
    await typeAtEnd(' ');
    editor.requestMode(JsonEditorMode.tree);
    await tester.pumpAndSettle();
    editor.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();
    await tester.showKeyboard(field);
    final before = text().text;
    // This one gives the search another match.
    await typeAtEnd('a');
    expect(text().text, '${before}a');
    expect(editor.codeSession.draft!.text, endsWith('a'));
    expect(editor.codeSession.searchMatchCount, 2);
  });

  group('the toolbar fits', () {
    testWidgets('with the name of a deep list on a phone', (tester) async {
      final document = JsonDocumentController()
        ..loadValue({
          'organization': {
            'departments': {
              'employees': [
                {'name': 'Ada'},
              ],
            },
          },
          'other': [
            {'name': 'Bob'},
          ],
        });
      final session = JsonTableSession(document: document);
      addTearDown(document.dispose);
      addTearDown(session.dispose);
      await _pump(
        tester,
        JsonTable.controlled(
          document: document,
          session: session,
          readOnly: false,
          onSave: (_) {},
        ),
        size: const Size(360, 640),
      );
      final row = document.document.nodeAtPath([
        'organization',
        'departments',
        'employees',
        0,
        'name',
      ])!;
      document.setValue(row.id, 'Eve');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final save = tester.getRect(find.byTooltip('Save'));
      expect(save.right, lessThanOrEqualTo(360));
      final picker = tester.getRect(
        find.byKey(const ValueKey('jsonTableTargetPicker')),
      );
      expect(picker.width, greaterThan(150));
      expect(picker.right, lessThanOrEqualTo(save.left));
    });

    testWidgets(
      'at every width where labels appear',
      (tester) async {
        final document = JsonDocumentController()..loadValue({'a': 1});
        addTearDown(document.dispose);
        for (var width = 480.0; width < 800; width += 2) {
          await _pump(
            tester,
            JsonTree.controlled(document: document, readOnly: false),
            size: Size(width, 500),
          );
          expect(tester.takeException(), isNull, reason: '$width');
        }
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.linux,
      }),
    );
  });
}
