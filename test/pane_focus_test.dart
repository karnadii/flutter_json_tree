import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> findKey(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  for (final mode in JsonEditorMode.values) {
    for (final readOnly in [true, false]) {
      testWidgets('a click beside the content focuses that pane: ${mode.name}, '
          '${readOnly ? 'read-only' : 'editable'}', (tester) async {
        tester.view.physicalSize = const Size(2000, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final document = JsonDocumentController()
          ..loadValue([
            {'a': 1},
            {'a': 2},
          ]);
        final left = JsonEditorController(
          document: document,
          initialMode: mode,
        );
        final right = JsonEditorController(
          document: document,
          initialMode: mode,
        );
        addTearDown(() {
          left.dispose();
          right.dispose();
          document.dispose();
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: TargetPlatform.linux),
            home: Scaffold(
              body: Row(
                children: [
                  for (final editor in [left, right])
                    Expanded(
                      child: JsonEditor.controlled(
                        controller: editor,
                        readOnly: readOnly,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Below the last line of each pane.
        await tester.tapAt(const Offset(900, 420));
        await tester.pumpAndSettle();
        await findKey(tester);
        expect(left.activeSession.searchVisible, isTrue);
        expect(right.activeSession.searchVisible, isFalse);

        await tester.tapAt(const Offset(1900, 420));
        await tester.pumpAndSettle();
        await findKey(tester);
        expect(right.activeSession.searchVisible, isTrue);
        expect(left.activeSession.searchVisible, isTrue);

        // The Find button closes what it opened, in every mode.
        await tester.tap(find.text('Find').last);
        await tester.pumpAndSettle();
        expect(right.activeSession.searchVisible, isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a click below the last line of Code goes to its end', (
    tester,
  ) async {
    final document = JsonDocumentController()..loadValue({'a': 1});
    final code = JsonCodeSession(document: document);
    addTearDown(() {
      code.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.linux),
        home: Scaffold(
          body: JsonCode.controlled(
            document: document,
            session: code,
            readOnly: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(400, 500), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('jsonCodeField')),
    );
    expect(field.focusNode!.hasFocus, isTrue);
    expect(
      field.controller!.selection,
      TextSelection.collapsed(offset: field.controller!.text.length),
    );
    expect(code.caretLine, 3);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.linux]) {
    testWidgets('a tap beside the rows does not discard an open edit on '
        '${platform.name}', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      final tree = JsonTreeSession(document: document);
      addTearDown(() {
        tree.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: Scaffold(
            body: JsonTree.controlled(
              document: document,
              session: tree,
              readOnly: false,
              options: const JsonTreeOptions(
                editorPresentation: JsonTreeEditorPresentation.inline,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tree.beginEdit(document.nodeAtPath(['a'])!.id);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '5');
      await tester.tapAt(const Offset(400, 500));
      await tester.pumpAndSettle();
      if (tree.isEditing) expect(tree.commitEdits(), isTrue);
      await tester.pumpAndSettle();
      expect(document.encode(), '{"a":5}');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('commands that need rows are off in an empty document', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final document = JsonDocumentController();
    final editor = JsonEditorController(document: document);
    addTearDown(() {
      editor.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonEditor.controlled(controller: editor, readOnly: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    bool enabled(String label) => tester
        .getSemantics(find.text(label))
        .flagsCollection
        .isEnabled
        .toBoolOrNull()!;
    expect(enabled('Expand all'), isFalse);
    expect(enabled('Collapse all'), isFalse);
    expect(enabled('Find'), isFalse);

    await tester.tap(find.text('New object'));
    await tester.pumpAndSettle();
    expect(enabled('Expand all'), isTrue);
    expect(enabled('Find'), isTrue);
  });
}
