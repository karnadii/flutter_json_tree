// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_button.dart';

import 'support/button_finders.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    // 1100 wide: the toolbar measures labeled buttons (test-font widths
    // are inflated), so the Code toolbar needs extra room to stay labeled.
    body: Center(child: SizedBox(width: 1100, height: 700, child: child)),
  ),
);

Future<void> _useTallSurface(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'table applies custom value display and double-click toggles booleans',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'color': '#ff0000', 'active': false},
        ]);
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: document,
            readOnly: false,
            options: JsonTableOptions(
              valueBuilder: (context, details) => JsonEditorValueDisplay(
                leading: WidgetSpan(
                  child: Icon(
                    details.node.kind == JsonNodeKind.boolean
                        ? Icons.check_box_outline_blank
                        : Icons.circle,
                    key: ValueKey('custom-${details.node.key}'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('custom-color')), findsOneWidget);
      expect(find.byKey(const ValueKey('custom-active')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('custom-active')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const ValueKey('custom-active')));
      await tester.pumpAndSettle();
      expect(document.document.nodeAtPath([0, 'active'])!.value, true);
      expect(document.undoCount, 1);
      expect(document.undo(), isTrue);
      expect(document.document.nodeAtPath([0, 'active'])!.value, false);
    },
  );
  testWidgets(
    'mode controls use the tree palette inside a different app theme',
    (tester) async {
      const background = Color(0xFF101820);
      const foreground = Color(0xFFEAF2FA);
      const accent = Color(0xFF35D6A0);
      final style = JsonEditorStyle.defaults.copyWith(
        palette: JsonEditorPalette.defaults.copyWith(
          background: () => background,
          foreground: () => foreground,
          focusRing: accent,
        ),
      );
      final document = JsonDocumentController()
        ..loadValue([
          {'name': 'Ada'},
        ]);
      addTearDown(document.dispose);
      final editor = JsonEditorController(document: document);
      addTearDown(editor.dispose);
      for (final mode in [
        JsonEditorMode.code,
        JsonEditorMode.table,
        JsonEditorMode.tree,
      ]) {
        editor.requestMode(mode);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: JsonEditor.controlled(
                controller: editor,
                style: style,
                readOnly: false,
                showModeToggle: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final descendant = mode == JsonEditorMode.code
            ? find.byKey(const ValueKey('jsonCodeField'))
            : mode == JsonEditorMode.table
            ? find.text('Ada')
            : find.byType(RichText).first;
        final theme = Theme.of(tester.element(descendant));
        expect(theme.colorScheme.surface, background);
        expect(theme.colorScheme.onSurface, foreground);
        expect(theme.colorScheme.primary, accent);
        expect(theme.textSelectionTheme.cursorColor, accent);
        // Every pane paints the style background behind its content, not
        // the (light) app theme's surface.
        expect(
          find.ancestor(
            of: descendant,
            matching: find.byWidgetPredicate(
              (w) => w is ColoredBox && w.color == background,
            ),
          ),
          findsWidgets,
          reason: 'mode $mode',
        );
      }
    },
  );
  group('JsonModeToggle', () {
    testWidgets('reports tapped mode', (tester) async {
      JsonEditorMode? changed;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) => JsonModeToggle(
              viewMode: JsonEditorMode.tree,
              onChanged: (mode) => changed = mode,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Code'));
      expect(changed, JsonEditorMode.code);
      await tester.tap(find.text('Table'));
      expect(changed, JsonEditorMode.table);
    });

    testWidgets('controlled form drives the editor controller', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(document: document);
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              JsonModeToggle.controlled(controller: editor),
              Expanded(
                child: JsonEditor.controlled(
                  controller: editor,
                  showModeToggle: false,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(editor.mode, JsonEditorMode.tree);
      await tester.tap(find.text('Code'));
      await tester.pumpAndSettle();
      expect(editor.mode, JsonEditorMode.code);
      expect(find.byType(JsonCode), findsOneWidget);
    });

    testWidgets('value form shows the indicator only when flagged', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          JsonModeToggle(
            viewMode: JsonEditorMode.tree,
            onChanged: (_) {},
            hasPendingCodeDraft: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonModeTogglePendingDraftDot')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(JsonEditorStrings.defaults.codePendingDraft),
        findsWidgets,
      );
      await tester.pumpWidget(
        _wrap(JsonModeToggle(viewMode: JsonEditorMode.tree, onChanged: (_) {})),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonModeTogglePendingDraftDot')),
        findsNothing,
      );
    });

    testWidgets('built-in toggle indicator tracks the code draft lifecycle', (
      tester,
    ) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(document: document);
      addTearDown(editor.dispose);
      final dot = find.byKey(const ValueKey('jsonModeTogglePendingDraftDot'));
      await tester.pumpWidget(
        _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
      );
      await tester.pumpAndSettle();
      // No code session yet, and a pristine draft shows no indicator.
      expect(dot, findsNothing);
      await tester.tap(find.text('Code'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonCodeField')), findsOneWidget);
      expect(dot, findsNothing);
      // Typing a divergent draft raises the indicator...
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 7}',
      );
      await tester.pump();
      expect(dot, findsOneWidget);
      // ...and it stays (with tooltip + semantics) after switching away.
      await tester.tap(find.text('Tree'));
      await tester.pumpAndSettle();
      expect(dot, findsOneWidget);
      expect(
        find.byTooltip(JsonEditorStrings.defaults.codePendingDraft),
        findsWidgets,
      );
      expect(
        find.bySemanticsLabel(RegExp('^.*Code has an unapplied draft.*\$')),
        findsWidgets,
      );
      // Apply clears it.
      await tester.tap(find.text('Code'));
      await tester.pumpAndSettle();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(document.toJson(), {'a': 7});
      expect(dot, findsNothing);
      // A new divergent edit raises it again; Revert clears it.
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 9}',
      );
      await tester.pump();
      expect(dot, findsOneWidget);
      await tester.tap(buttonLabeled('Revert'));
      await tester.pumpAndSettle();
      expect(document.toJson(), {'a': 7});
      expect(dot, findsNothing);
    });

    testWidgets('detached controlled toggle shows the pending-draft dot', (
      tester,
    ) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(document: document);
      addTearDown(editor.dispose);
      final dot = find.byKey(const ValueKey('jsonModeTogglePendingDraftDot'));
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              JsonModeToggle.controlled(controller: editor),
              Expanded(
                child: JsonEditor.controlled(
                  controller: editor,
                  readOnly: false,
                  showModeToggle: false,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(dot, findsNothing);
      await tester.tap(find.text('Code'));
      await tester.pumpAndSettle();
      expect(dot, findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 3}',
      );
      await tester.pump();
      await tester.tap(find.text('Tree'));
      await tester.pumpAndSettle();
      expect(dot, findsOneWidget);
      await tester.tap(find.text('Code'));
      await tester.pumpAndSettle();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(document.toJson(), {'a': 3});
      expect(dot, findsNothing);
    });

    testWidgets('read-only with a pending draft clears it after build', (
      tester,
    ) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(
        document: document,
        initialMode: JsonEditorMode.code,
      );
      addTearDown(editor.dispose);
      final dot = find.byKey(const ValueKey('jsonModeTogglePendingDraftDot'));
      var readOnly = false;
      late StateSetter updateHost;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) {
              updateHost = setState;
              return Column(
                children: [
                  JsonModeToggle.controlled(controller: editor),
                  Expanded(
                    child: JsonEditor.controlled(
                      controller: editor,
                      readOnly: readOnly,
                      showModeToggle: false,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 2}',
      );
      await tester.pump();
      expect(dot, findsOneWidget);
      expect(editor.codeSession.isDiverged, isTrue);

      updateHost(() => readOnly = true);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(editor.codeSession.hasDraft, isFalse);
      expect(editor.codeSession.isDiverged, isFalse);
      await tester.pump();
      expect(dot, findsNothing);
    });

    testWidgets('JsonEditor forwards onEditRejected to the active pane', (
      tester,
    ) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      document.validator = (_, _) =>
          const JsonEditValidationResult.invalid('Blocked by host');
      final editor = JsonEditorController(
        document: document,
        initialMode: JsonEditorMode.code,
      );
      addTearDown(editor.dispose);
      final rejected = <JsonEditResult>[];
      await tester.pumpWidget(
        _wrap(
          JsonEditor.controlled(
            controller: editor,
            readOnly: false,
            onEditRejected: rejected.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 9}',
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(rejected, hasLength(1));
      expect(rejected.single.applied, isFalse);
      expect(document.toJson(), {'a': 1});
    });
  });

  group('JsonEditor integration', () {
    testWidgets('code initial mode swaps in the code pane', (tester) async {
      await _useTallSurface(tester);
      await tester.pumpWidget(
        _wrap(
          JsonEditor(
            data: {'name': 'Ada'},
            initialMode: JsonEditorMode.code,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonCode), findsOneWidget);
      expect(find.byType(JsonTable), findsNothing);
      expect(find.byKey(const ValueKey('jsonCodeField')), findsOneWidget);
    });

    testWidgets('table initial mode swaps in the table pane', (tester) async {
      await _useTallSurface(tester);
      await tester.pumpWidget(
        _wrap(
          JsonEditor(
            data: [
              {'id': 1},
            ],
            initialMode: JsonEditorMode.table,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTable), findsOneWidget);
      expect(find.text('id'), findsWidgets);
    });

    testWidgets('switching retains one document and one history', (
      tester,
    ) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(
        document: document,
        initialMode: JsonEditorMode.code,
      );
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '{"a": 2}');
      expect(editor.requestMode(JsonEditorMode.tree), isTrue);
      await tester.pumpAndSettle();
      // The draft survived the switch; applying it is one undo step.
      expect(document.undoCount, 0);
      expect(editor.requestMode(JsonEditorMode.code), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(document.document.nodeAtPath(['a'])!.value, 2);
      expect(document.undoCount, 1);
      expect(document.undo(), isTrue);
      expect(document.document.nodeAtPath(['a'])!.value, 1);
    });

    testWidgets('standalone panes render owned and read-only by default', (
      tester,
    ) async {
      await _useTallSurface(tester);
      await tester.pumpWidget(_wrap(JsonCode(data: {'a': 1})));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(buttonLabeled('Apply'), findsNothing);

      await tester.pumpWidget(
        _wrap(
          JsonTable(
            data: [
              {'id': 1},
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('1').first);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });
  });

  testWidgets('compact controls fit narrow RTL panes with large text', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue([
        {'count': 27},
      ]);
    addTearDown(document.dispose);
    final editor = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.code,
    );
    addTearDown(editor.dispose);
    await tester.pumpWidget(
      _wrap(
        Center(
          child: SizedBox(
            width: 240,
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: JsonEditor.controlled(
                  controller: editor,
                  readOnly: false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Code mode opens straight into its editor in the narrow RTL pane.
    expect(find.byKey(const ValueKey('jsonCodeField')), findsOneWidget);
    await tester.enterText(find.byType(TextField), '[{"count":28}]');
    await tester.pump();
    await tester.tap(find.byTooltip('Apply'));
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath([0, 'count'])!.value, 28);
    await tester.tap(find.byIcon(Icons.table_chart_outlined));
    await tester.pumpAndSettle();
    expect(editor.mode, JsonEditorMode.table);
    expect(
      tester.getCenter(find.text('#')).dx,
      greaterThan(tester.getCenter(find.text('count')).dx),
    );
    expect(
      tester.widget<ListView>(find.byType(ListView)).itemExtent,
      greaterThan(36),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'per-node permissions and row action settings propagate to modes',
    (tester) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'locked': 'private', 'open': 'editable'},
        ]);
      addTearDown(document.dispose);
      final editor = JsonEditorController(document: document);
      addTearDown(editor.dispose);
      bool gate(JsonNode node, JsonEditAction action) => node.key == 'open';
      Widget host() => _wrap(
        JsonEditor.controlled(
          controller: editor,
          readOnly: false,
          canEdit: gate,
          treeOptions: const JsonTreeOptions(showDefaultRowActions: false),
          tableOptions: const JsonTableOptions(showRowActions: false),
        ),
      );
      editor.requestMode(JsonEditorMode.code);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      // A permission gate keeps whole-document code mode locked with a
      // localized, announced reason.
      expect(find.byType(TextField), findsNothing);
      expect(buttonLabeled('Apply'), findsNothing);
      expect(
        find.byKey(const ValueKey('jsonCodePermissionRestricted')),
        findsOneWidget,
      );
      final result = editor.codeSession.apply();
      expect(result.succeeded, isFalse);
      expect(result.failure, JsonCodeDraftFailure.permissionRestricted);
      expect(result.message, isNotNull);
      editor.requestMode(JsonEditorMode.table);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.tap(find.text('private'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('editable'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    },
  );

  testWidgets('standalone Tree and Table accept direct canEdit gates', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue([
        {'locked': 'private', 'open': 'editable'},
      ]);
    addTearDown(document.dispose);
    bool gate(JsonNode node, JsonEditAction action) => node.key == 'open';
    await tester.pumpWidget(
      _wrap(
        JsonTable.controlled(
          document: document,
          readOnly: false,
          canEdit: gate,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('private'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('editable'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      _wrap(
        JsonTree.controlled(
          document: document,
          readOnly: false,
          canEdit: (node, action) => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('private'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unapplied code survives mode changes until cancelled', (
    tester,
  ) async {
    await _useTallSurface(tester);
    final document = JsonDocumentController()
      ..loadValue([
        {'a': 1},
      ]);
    addTearDown(document.dispose);
    final editor = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.code,
    );
    addTearDown(editor.dispose);
    Future<void> show(JsonEditorMode mode) async {
      editor.requestMode(mode);
      await tester.pumpWidget(
        _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
      );
      await tester.pumpAndSettle();
    }

    await show(JsonEditorMode.code);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '[{"a":42}]');
    await show(JsonEditorMode.table);
    expect(document.undoCount, 0);
    await show(JsonEditorMode.code);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '[{"a":42}]',
    );
    await tester.tap(buttonLabeled('Revert'));
    await tester.pumpAndSettle();
    // Revert restores the draft and stays in the editor.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '[\n    {\n        "a": 1\n    }\n]',
    );
    await show(JsonEditorMode.tree);
    await show(JsonEditorMode.code);
    // Re-entering code mode opens the editor on the reverted draft.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '[\n    {\n        "a": 1\n    }\n]',
    );
    expect(document.document.nodeAtPath([0, 'a'])!.value, 1);
    expect(document.undoCount, 0);
  });

  testWidgets('guarded switch refuses an invalid table cell draft', (
    tester,
  ) async {
    await _useTallSurface(tester);
    final document = JsonDocumentController()
      ..loadValue([
        {'id': 17},
      ]);
    addTearDown(document.dispose);
    final editor = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.table,
    );
    addTearDown(editor.dispose);
    await tester.pumpWidget(
      _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('17'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'NaN');
    await tester.pumpAndSettle();
    expect(editor.requestMode(JsonEditorMode.tree), isFalse);
    await tester.pumpAndSettle();
    expect(editor.mode, JsonEditorMode.table);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'NaN',
    );
    expect(document.document.nodeAtPath([0, 'id'])!.value, 17);
  });

  testWidgets('markClean during a table cell edit keeps the draft', (
    tester,
  ) async {
    await _useTallSurface(tester);
    final document = JsonDocumentController()
      ..loadValue([
        {'name': 'Ada'},
      ]);
    addTearDown(document.dispose);
    final editor = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.table,
    );
    addTearDown(editor.dispose);
    await tester.pumpWidget(
      _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ada'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Grace');
    document.markClean();
    document.clearHistory();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Grace',
    );
    await tester.tap(buttonLabeled('Apply'));
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath([0, 'name'])!.value, 'Grace');
  });

  testWidgets('table cell keeps its draft when permission is revoked', (
    tester,
  ) async {
    await _useTallSurface(tester);
    final document = JsonDocumentController()
      ..loadValue([
        {'name': 'Ada'},
      ]);
    addTearDown(document.dispose);
    var allowEditValue = true;
    await tester.pumpWidget(
      _wrap(
        JsonTable.controlled(
          document: document,
          readOnly: false,
          canEdit: (node, action) =>
              action != JsonEditAction.editValue || allowEditValue,
          options: const JsonTableOptions(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ada'));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonTableCellField'));
    await tester.enterText(field, 'Grace');
    await tester.pump();

    allowEditValue = false;
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(document.document.nodeAtPath([0, 'name'])!.value, 'Ada');
    expect(document.undoCount, 0);
    expect(field, findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, 'Grace');
    expect(
      find.text(JsonEditorStrings.defaults.edit.permissionRestricted),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('table rekey keeps the draft baseline for stale detection', (
    tester,
  ) async {
    await _useTallSurface(tester);
    final document = JsonDocumentController()
      ..loadValue([
        {'name': 'Ada'},
      ]);
    addTearDown(document.dispose);
    final session = JsonTableSession(document: document);
    addTearDown(session.dispose);
    Widget table(Key key) => _wrap(
      JsonTable.controlled(
        key: key,
        document: document,
        session: session,
        readOnly: false,
        showToolbar: false,
        showSearchBar: false,
        showSelectionBar: false,
        showStatusBar: false,
      ),
    );
    await tester.pumpWidget(table(const ValueKey('table-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ada'));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('jsonTableCellField'));
    await tester.enterText(field, 'Grace');
    await tester.pump();

    final cell = document.document.nodeAtPath([0, 'name'])!;
    document.setValue(cell.id, 'Marie');
    await tester.pumpAndSettle();
    await tester.pumpWidget(table(const ValueKey('table-b')));
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pump();

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(document.document.nodeAtPath([0, 'name'])!.value, 'Marie');
    expect(document.undoCount, 1);
    expect(field, findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, 'Grace');
    expect(find.text(JsonEditorStrings.defaults.draftOutdated), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale code draft offers confirmed overwrite as one undo step', (
    tester,
  ) async {
    await _useTallSurface(tester);
    final document = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(document.dispose);
    final editor = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.code,
    );
    addTearDown(editor.dispose);
    await tester.pumpWidget(
      _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '{"a": 2}');
    // Another edit path changes the document while the draft diverges.
    final rootId = document.document.root!.id;
    document.setValue(rootId, {'a': 3});
    await tester.pumpAndSettle();
    expect(find.text(JsonEditorStrings.defaults.draftOutdated), findsOneWidget);
    expect(
      find.text(JsonEditorStrings.defaults.replaceWithDraft),
      findsOneWidget,
    );
    await tester.tap(find.text(JsonEditorStrings.defaults.replaceWithDraft));
    await tester.pumpAndSettle();
    await tester.tap(buttonLabeled('Apply').last);
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath(['a'])!.value, 2);
    expect(document.undo(), isTrue);
    expect(document.document.nodeAtPath(['a'])!.value, 3);
  });

  testWidgets('overwrite confirmation is bound to the original session', (
    tester,
  ) async {
    await _useTallSurface(tester);
    final documentA = JsonDocumentController()..loadValue({'a': 1});
    final documentB = JsonDocumentController()..loadValue({'a': 1});
    addTearDown(documentA.dispose);
    addTearDown(documentB.dispose);
    final sessionA = JsonCodeSession(document: documentA);
    final sessionB = JsonCodeSession(document: documentB);
    addTearDown(sessionA.dispose);
    addTearDown(sessionB.dispose);

    // Give B a stale but valid draft at the same content revision as A.
    await tester.pumpWidget(
      _wrap(
        JsonCode.controlled(
          document: documentB,
          session: sessionB,
          readOnly: false,
          showToolbar: false,
          showSearchBar: false,
          showStatusBar: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('jsonCodeField')),
      '{"a": 2}',
    );
    documentB.setValue(documentB.document.root!.id, {'a': 3});
    await tester.pumpAndSettle();
    expect(sessionB.isStale, isTrue);
    await tester.pumpWidget(_wrap(const SizedBox.shrink()));
    await tester.pumpAndSettle();

    // Mount A in a host that can swap to B without replacing the Navigator,
    // so the overwrite dialog stays open across the rebind.
    final host = ValueNotifier<(JsonDocumentController, JsonCodeSession)>((
      documentA,
      sessionA,
    ));
    addTearDown(host.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body:
              ValueListenableBuilder<(JsonDocumentController, JsonCodeSession)>(
                valueListenable: host,
                builder: (context, value, _) => JsonCode.controlled(
                  document: value.$1,
                  session: value.$2,
                  readOnly: false,
                ),
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('jsonCodeField')),
      '{"a": 2}',
    );
    documentA.setValue(documentA.document.root!.id, {'a': 3});
    await tester.pumpAndSettle();
    expect(
      find.text(JsonEditorStrings.defaults.replaceWithDraft),
      findsOneWidget,
    );

    await tester.tap(find.text(JsonEditorStrings.defaults.replaceWithDraft));
    await tester.pumpAndSettle();
    host.value = (documentB, sessionB);
    await tester.pumpAndSettle();
    await tester.tap(buttonLabeled('Apply').last);
    await tester.pumpAndSettle();

    // The dialog must not overwrite B just because the pane now shows it.
    expect(documentB.document.toJson(), {'a': 3});
    expect(sessionB.isDiverged, isTrue);
    expect(documentA.document.toJson(), {'a': 3});
    expect(tester.takeException(), isNull);
  });

  testWidgets('two tree sessions over one document stay isolated', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue({
        'a': {'x': 1},
        'b': 2,
      });
    addTearDown(document.dispose);
    final first = JsonTreeSession(document: document);
    final second = JsonTreeSession(document: document);
    addTearDown(() {
      first.dispose();
      second.dispose();
    });
    first.collapseAll();
    expect(first.areAllCollapsed, isTrue);
    expect(second.areAllExpanded, isTrue);
    first.search('x');
    expect(first.hasSearchQuery, isTrue);
    expect(second.hasSearchQuery, isFalse);
    first.clearSearch();
    second.expandAll();
    expect(second.areAllExpanded, isTrue);
  });

  group('JsonCode', () {
    Future<JsonDocumentController> pumpCode(
      WidgetTester tester,
      Object? data, {
      bool readOnly = false,
      int indentSpaces = 4,
    }) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue(data);
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: document,
            readOnly: readOnly,
            autofocus: true,
            options: JsonCodeOptions(indentSpaces: indentSpaces),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return document;
    }

    testWidgets('renders highlighted pretty JSON', (tester) async {
      await pumpCode(tester, {
        'name': 'Ada',
        'age': 36,
        'admin': true,
        'tags': ['x'],
      }, readOnly: true);
      final text = tester
          .widgetList<Text>(find.byType(Text))
          .where((w) => w.textSpan != null)
          .map((w) => w.textSpan!.toPlainText())
          .join('\n');
      expect(text, contains('"name": "Ada"'));
      expect(text, contains('"age": 36'));
      expect(text, contains('"tags": [\n        "x"\n    ]'));
    });

    TextSpan draftSpans(WidgetTester tester) {
      final field = find.byKey(const ValueKey('jsonCodeField'));
      final widget = tester.widget<TextField>(field);
      return widget.controller!.buildTextSpan(
        context: tester.element(field),
        style: widget.style,
        withComposing: true,
      );
    }

    testWidgets(
      'syntax colors update as the draft changes, including incomplete JSON',
      (tester) async {
        await pumpCode(tester, {'name': 'Ada'});
        await tester.pumpAndSettle();
        const source = r'{"id":-2.1e3,"ok":true,"items":[null,"a\"b"],"next":';
        await tester.enterText(find.byType(TextField), source);
        await tester.pump();
        final span = draftSpans(tester);
        expect(span.toPlainText(), source);
        final colors = {
          for (final token in span.children!.whereType<TextSpan>())
            token.text: token.style?.color,
        };
        expect(colors['"id"'], isNotNull);
        expect(colors['"id"'], isNot(colors['-2.1e3']));
        expect(colors['true'], isNotNull);
        expect(colors['null'], isNotNull);
        expect(colors['"next"'], colors['"id"']);
      },
    );

    testWidgets(
      'folds nest and leave hidden strings intact through editing and Apply',
      (tester) async {
        final controller = await pumpCode(tester, {
          'group': {
            'items': [r'"}][', 'hidden'],
          },
          'age': 12,
        });
        final group = find.byKey(const ValueKey('jsonCodeFold-1'));
        final items = find.byKey(const ValueKey('jsonCodeFold-2'));
        await tester.tap(items);
        await tester.pumpAndSettle();
        // The editor's folded display hides the string; the draft keeps it.
        expect(draftSpans(tester).toPlainText(), isNot(contains('hidden')));
        final editor = tester
            .widget<TextField>(find.byType(TextField))
            .controller!;
        final original = editor.text;
        expect(original, contains('hidden'));
        expect(draftSpans(tester).toPlainText(), isNot(contains('hidden')));
        await tester.tap(group);
        await tester.pumpAndSettle();
        expect(items, findsNothing);
        expect(editor.text, original);
        await tester.tap(group);
        await tester.pumpAndSettle();
        expect(items, findsOneWidget);
        expect(draftSpans(tester).toPlainText(), isNot(contains('hidden')));
        await tester.enterText(
          find.byType(TextField),
          original.replaceFirst('12', '13'),
        );
        await tester.pumpAndSettle();
        expect(draftSpans(tester).toPlainText(), isNot(contains('hidden')));
        expect(draftSpans(tester).toPlainText().length, editor.text.length);
        await tester.tap(buttonLabeled('Apply'));
        await tester.pumpAndSettle();
        expect(
          controller.document.nodeAtPath(['group', 'items', 1])!.value,
          'hidden',
        );
        expect(controller.document.nodeAtPath(['age'])!.value, 13);
        expect(controller.undoCount, 1);
      },
    );

    testWidgets('invalid JSON inside a fold expands it and reveals the error', (
      tester,
    ) async {
      await pumpCode(tester, {'a': 1});
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '[\n  oops\n]');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('jsonCodeFold-0')));
      await tester.pumpAndSettle();
      expect(draftSpans(tester).toPlainText(), isNot(contains('oops')));
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(draftSpans(tester).toPlainText(), contains('oops'));
      expect(find.text('Invalid JSON (2:3)'), findsOneWidget);
    });

    testWidgets('large drafts mount a bounded edit window at the caret', (
      tester,
    ) async {
      final controller = await pumpCode(
        tester,
        List.generate(1200, (i) => 'record $i'),
      );
      TextField field() =>
          tester.widget<TextField>(find.byKey(const ValueKey('jsonCodeField')));
      // Only a window of the 1,202-line draft is laid out in the field.
      expect(field().controller!.text.split('\n').length, lessThan(700));
      expect(field().controller!.text, startsWith('['));

      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('jsonCodeEditorList')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      // Rows outside the window render colored text and line numbers.
      expect(find.text('1202'), findsOneWidget);
      final last = find.textContaining('"record 1199"', findRichText: true);
      expect(last, findsOneWidget);

      // Tapping a far row moves the window there with source offsets.
      await tester.tapAt(tester.getTopLeft(last) + const Offset(1, 4));
      await tester.pumpAndSettle();
      final moved = field().controller!;
      expect(moved.text, contains('"record 1199"'));
      expect(moved.text, isNot(contains('"record 0"')));

      moved.value = moved.value.copyWith(
        text: moved.text.replaceFirst('"record 1199"', '"edited"'),
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath([1199])!.value, 'edited');
      expect(controller.document.nodeAtPath([0])!.value, 'record 0');
      expect(controller.document.root!.childCount, 1200);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the edit window follows the viewport after scrolling', (
      tester,
    ) async {
      final controller = await pumpCode(
        tester,
        List.generate(1200, (i) => 'record $i'),
      );
      TextField field() => tester.widget<TextField>(
        find.byKey(const ValueKey('jsonCodeField'), skipOffstage: false),
      );
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('jsonCodeEditorList')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      // Not while scrolling: the window stays put until scrolling settles.
      expect(field().controller!.text, isNot(contains('"record 1199"')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      final window = field().controller!;
      expect(window.text, contains('"record 1199"'));
      expect(window.text, isNot(contains('"record 0"')));
      expect(window.text.split('\n').length, lessThan(300));

      // A tap now lands on the real field, and edits map to the draft.
      window.value = window.value.copyWith(
        text: window.text.replaceFirst('"record 1199"', '"edited"'),
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath([1199])!.value, 'edited');
      expect(controller.document.nodeAtPath([0])!.value, 'record 0');
      expect(controller.document.root!.childCount, 1200);
      expect(tester.takeException(), isNull);
    });

    testWidgets('select all on a large draft edits the whole draft', (
      tester,
    ) async {
      final controller = await pumpCode(
        tester,
        List.generate(1200, (i) => 'record $i'),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      // The whole draft is gone, so the window is the (empty) draft.
      final field = find.byKey(const ValueKey('jsonCodeField'));
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await tester.enterText(field, '[]');
      await tester.pumpAndSettle();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(controller.document.root!.childCount, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('applying edited text is one undoable step', (tester) async {
      final controller = await pumpCode(tester, {'name': 'Ada'});

      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"name": "Bob", "age": 37}',
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath(['name'])!.value, 'Bob');
      expect(controller.document.nodeAtPath(['age'])!.value, 37);
      expect(controller.undoCount, 1);

      expect(controller.undo(), isTrue);
      expect(controller.document.nodeAtPath(['name'])!.value, 'Ada');
    });

    testWidgets('invalid JSON reports an error and changes nothing', (
      tester,
    ) async {
      final controller = await pumpCode(tester, {'name': 'Ada'});
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{oops',
      );
      await tester.pump();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('jsonCodeError')), findsOneWidget);
      expect(controller.document.nodeAtPath(['name'])!.value, 'Ada');
      expect(controller.undoCount, 0);
    });

    testWidgets('format and minify reformat the draft', (tester) async {
      await pumpCode(tester, {'a': 1});
      await tester.pumpAndSettle();
      final fieldFinder = find.byKey(const ValueKey('jsonCodeField'));

      await tester.enterText(fieldFinder, '{"a":1,"b":[1,2]}');
      await tester.tap(find.text('Format'));
      await tester.pumpAndSettle();
      var field = tester.widget<TextField>(fieldFinder);
      // Format uses code mode's default four-space indent.
      expect(
        field.controller!.text,
        '{\n    "a": 1,\n    "b": [\n        1,\n        2\n    ]\n}',
      );

      await tester.tap(find.text('Minify'));
      await tester.pumpAndSettle();
      field = tester.widget<TextField>(fieldFinder);
      expect(field.controller!.text.contains('\n'), isFalse);
    });

    testWidgets('large documents render code view without hanging', (
      tester,
    ) async {
      // Regression: one giant highlighted paragraph never finished layout.
      final document = JsonDocumentController()
        ..loadValue([
          for (var i = 0; i < 2500; i++)
            {
              'id': i,
              'label': 'Item #$i',
              'data': {'value': i * 100, 'flag': i.isEven},
            },
        ]);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      expect(document.document.length, greaterThan(20000));
      final watch = Stopwatch()..start();
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: document, readOnly: true)),
      );
      await tester.pump();
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      expect(find.byKey(const ValueKey('jsonCodeList')), findsOneWidget);
      expect(find.textContaining('Item #0'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'invalid input selects the error and stale drafts cannot overwrite data',
      (tester) async {
        final controller = await pumpCode(tester, {'a': 1});
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        await tester.enterText(field, '{\n  bad}');
        await tester.pump();
        await tester.tap(buttonLabeled('Apply'));
        await tester.pumpAndSettle();
        expect(find.text('Invalid JSON (2:3)'), findsOneWidget);
        expect(
          tester.widget<TextField>(field).controller!.selection.baseOffset,
          4,
        );
        await tester.enterText(field, '{"a":2}');
        controller.loadValue({'a': 3});
        await tester.pumpAndSettle();
        // A fresh load is a new document identity: the prior draft is
        // cleared (never an overwrite candidate) and the editor follows
        // the new document.
        expect(
          find.text(JsonEditorStrings.defaults.draftOutdated),
          findsNothing,
        );
        expect(
          tester.widget<TextField>(field).controller!.text,
          '{\n    "a": 3\n}',
        );
        expect(buttonLabeled('Apply'), findsNothing);
        expect(controller.document.nodeAtPath(['a'])!.value, 3);
      },
    );

    testWidgets('switching to read-only cancels a code edit', (tester) async {
      final controller = await pumpCode(tester, {'a': 1});
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '{"a": 9}');
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: controller, readOnly: true)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(buttonLabeled('Apply'), findsNothing);
      await tester.pumpWidget(
        _wrap(JsonCode.controlled(document: controller, readOnly: false)),
      );
      await tester.pumpAndSettle();
      // Editable again: a fresh editor on the document, draft discarded.
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 1\n}',
      );
      expect(controller.undoCount, 0);
    });

    testWidgets('read-only code view hides editing', (tester) async {
      await pumpCode(tester, {'a': 1}, readOnly: true);
      expect(find.byType(TextField), findsNothing);
      expect(buttonLabeled('Apply'), findsNothing);
      expect(find.text('Copy JSON'), findsOneWidget);
      expect(find.byKey(const ValueKey('jsonCodeList')), findsOneWidget);
    });

    testWidgets('editable code view opens directly in the editor', (
      tester,
    ) async {
      await pumpCode(tester, {'a': 1});
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonCodeField')),
      );
      expect(field.controller!.text, '{\n    "a": 1\n}');
      expect(field.focusNode!.hasFocus, isTrue);
      expect(find.text('Format'), findsOneWidget);
      expect(find.text('Minify'), findsOneWidget);
      expect(find.text('Copy JSON'), findsOneWidget);
      expect(buttonLabeled('Revert'), findsNothing);
      expect(find.text('Cancel'), findsNothing);
      expect(buttonLabeled('Apply'), findsNothing);
      expect(find.byKey(const ValueKey('jsonCodeList')), findsNothing);
    });

    testWidgets('revert restores the draft and stays in the editor', (
      tester,
    ) async {
      final controller = await pumpCode(tester, {'a': 1});
      await tester.enterText(find.byType(TextField), '{"a": 9}');
      await tester.pumpAndSettle();
      expect(buttonLabeled('Apply'), findsOneWidget);
      await tester.tap(buttonLabeled('Revert'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath(['a'])!.value, 1);
      expect(controller.undoCount, 0);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 1\n}',
      );
      expect(buttonLabeled('Apply'), findsNothing);
    });

    testWidgets('hidden toolbar shows a commit strip for diverged drafts', (
      tester,
    ) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonCode.controlled(
            document: document,
            readOnly: false,
            autofocus: true,
            showToolbar: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final strip = find.byKey(const ValueKey('jsonCodeCommitStrip'));
      // No diverged draft yet: no strip and no toolbar commands at all.
      expect(strip, findsNothing);
      expect(buttonLabeled('Apply'), findsNothing);
      expect(buttonLabeled('Revert'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 9}',
      );
      await tester.pumpAndSettle();
      // The strip carries only commit/discard: no Format/Copy/Find.
      expect(strip, findsOneWidget);
      expect(buttonLabeled('Revert'), findsOneWidget);
      expect(buttonLabeled('Apply'), findsOneWidget);
      expect(find.text('Format'), findsNothing);
      expect(find.text('Copy JSON'), findsNothing);
      expect(find.text('Find'), findsNothing);

      // A stale draft keeps the strip, disables Apply, and offers the
      // confirmed overwrite.
      final rootId = document.document.root!.id;
      document.setValue(rootId, {'a': 3});
      await tester.pumpAndSettle();
      expect(strip, findsOneWidget);
      expect(
        find.text(JsonEditorStrings.defaults.replaceWithDraft),
        findsOneWidget,
      );
      final apply = tester.widget<JsonEditorButton>(buttonLabeled('Apply'));
      expect(apply.onPressed, isNull);

      // Revert discards back to the current document and hides the strip.
      await tester.tap(buttonLabeled('Revert'));
      await tester.pumpAndSettle();
      expect(document.document.nodeAtPath(['a'])!.value, 3);
      expect(strip, findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
            .controller!
            .text,
        '{\n    "a": 3\n}',
      );

      // A fresh diverged draft can be applied from the strip.
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 4}',
      );
      await tester.pumpAndSettle();
      expect(strip, findsOneWidget);
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(document.document.nodeAtPath(['a'])!.value, 4);
      expect(strip, findsNothing);
    });

    testWidgets('Ctrl/Cmd+Enter applies the draft in the editor', (
      tester,
    ) async {
      await _useTallSurface(tester);
      for (final (platform, modifier) in [
        (TargetPlatform.android, LogicalKeyboardKey.controlLeft),
        (TargetPlatform.macOS, LogicalKeyboardKey.metaLeft),
      ]) {
        final document = JsonDocumentController()..loadValue({'a': 1});
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 900,
                  height: 700,
                  child: JsonCode.controlled(
                    document: document,
                    readOnly: false,
                    autofocus: true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('jsonCodeField')),
          '{"a": 5}',
        );
        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(modifier);
        await tester.pumpAndSettle();
        expect(
          document.document.nodeAtPath(['a'])!.value,
          5,
          reason: 'platform $platform',
        );
        expect(document.undoCount, 1);
        // No newline was inserted by the shortcut.
        expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
              .controller!
              .text,
          '{"a": 5}',
        );

        // Stale drafts are not applied (and get no newline either).
        await tester.enterText(
          find.byKey(const ValueKey('jsonCodeField')),
          '{"a": 6}',
        );
        final rootId = document.document.root!.id;
        document.setValue(rootId, {'a': 7});
        await tester.pumpAndSettle();
        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(modifier);
        await tester.pumpAndSettle();
        expect(
          document.document.nodeAtPath(['a'])!.value,
          7,
          reason: 'platform $platform',
        );
        expect(
          tester
              .widget<TextField>(find.byKey(const ValueKey('jsonCodeField')))
              .controller!
              .text,
          '{"a": 6}',
        );
        document.dispose();
      }
    });

    testWidgets('apply keeps editing the applied document', (tester) async {
      final controller = await pumpCode(tester, {'a': 1});
      await tester.enterText(find.byType(TextField), '{"a": 2}');
      await tester.pump();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath(['a'])!.value, 2);
      expect(controller.undoCount, 1);
      // The draft stays open, text as typed, ready for the next edit.
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{"a": 2}',
      );
      await tester.enterText(find.byType(TextField), '{"a": 3}');
      await tester.pump();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath(['a'])!.value, 3);
      expect(controller.undoCount, 2);
      // Undoing the applied edit is followed silently: the draft held no
      // unsaved changes relative to the applied controller.
      expect(controller.undo(), isTrue);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 2\n}',
      );
      expect(find.text(JsonEditorStrings.defaults.draftOutdated), findsNothing);
    });

    testWidgets('untouched draft follows document after a mode round-trip', (
      tester,
    ) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(
        document: document,
        initialMode: JsonEditorMode.code,
      );
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 1\n}',
      );

      expect(editor.requestMode(JsonEditorMode.tree), isTrue);
      await tester.pumpAndSettle();
      final rootId = document.document.root!.id;
      expect(document.setValue(rootId, {'a': 2}).applied, isTrue);

      expect(editor.requestMode(JsonEditorMode.code), isTrue);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 2\n}',
      );
      expect(find.text(JsonEditorStrings.defaults.draftOutdated), findsNothing);
    });

    testWidgets('diverged draft still conflicts after a mode round-trip', (
      tester,
    ) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue({'a': 1});
      addTearDown(document.dispose);
      final editor = JsonEditorController(
        document: document,
        initialMode: JsonEditorMode.code,
      );
      addTearDown(editor.dispose);
      await tester.pumpWidget(
        _wrap(JsonEditor.controlled(controller: editor, readOnly: false)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '{"a": 9}');
      await tester.pumpAndSettle();

      expect(editor.requestMode(JsonEditorMode.tree), isTrue);
      await tester.pumpAndSettle();
      final rootId = document.document.root!.id;
      expect(document.setValue(rootId, {'a': 2}).applied, isTrue);

      expect(editor.requestMode(JsonEditorMode.code), isTrue);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{"a": 9}',
      );
      expect(
        find.text(JsonEditorStrings.defaults.draftOutdated),
        findsOneWidget,
      );
    });

    testWidgets('failed loadAsync leaves Code Apply working', (tester) async {
      final controller = await pumpCode(tester, {'a': 1});
      await tester.runAsync(() async {
        await expectLater(
          controller.loadValueAsync([1, 2, 3], maxNodes: 1),
          throwsFormatException,
        );
      });
      await tester.pump();
      await tester.enterText(find.byType(TextField), '{"a": 2}');
      await tester.pumpAndSettle();
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath(['a'])!.value, 2);
    });

    testWidgets('untouched draft follows external document changes', (
      tester,
    ) async {
      final controller = await pumpCode(tester, {'a': 1});
      controller.loadValue({'a': 9});
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 9\n}',
      );
      expect(find.text(JsonEditorStrings.defaults.draftOutdated), findsNothing);
      expect(controller.undoCount, 0);
    });

    testWidgets('copy while editing copies the draft', (tester) async {
      String? copied;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await pumpCode(tester, {'a': 1});
      await tester.enterText(find.byType(TextField), '{"a": 2}');
      await tester.tap(find.text('Copy JSON'));
      await tester.pumpAndSettle();
      expect(copied, '{"a": 2}');
      expect(find.text('Copied'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{"a": 2}',
      );
    });
  });

  group('JsonTable', () {
    Future<JsonDocumentController> pumpTable(
      WidgetTester tester,
      Object? data, {
      bool readOnly = false,
      bool flattenNested = true,
      JsonEditorCanEdit? canEdit,
    }) async {
      await _useTallSurface(tester);
      final document = JsonDocumentController()..loadValue(data);
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: document,
            readOnly: readOnly,
            canEdit: canEdit,
            options: JsonTableOptions(flattenNested: flattenNested),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return document;
    }

    Future<TestGesture> hoverRow(WidgetTester tester, Finder finder) async {
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(finder));
      await tester.pump();
      return gesture;
    }

    final records = [
      {'id': 2, 'name': 'b'},
      {'id': 1, 'name': 'a', 'extra': true},
    ];

    testWidgets('shows union columns and collection summaries', (tester) async {
      await pumpTable(tester, [
        ...records,
        {
          'id': 3,
          'meta': {'x': 1},
        },
      ]);
      expect(find.text('id'), findsOneWidget);
      expect(find.text('name'), findsOneWidget);
      expect(find.text('extra'), findsOneWidget);
      // Nested objects flatten into dotted leaf columns.
      expect(find.text('meta.x'), findsOneWidget);
      expect(find.text('meta'), findsNothing);
      expect(find.textContaining('1 property'), findsNothing);
      expect(find.text('b'), findsOneWidget);
      expect(find.text('#'), findsOneWidget);
    });

    testWidgets('flattenNested false keeps collection summaries', (
      tester,
    ) async {
      await pumpTable(tester, [
        {
          'id': 3,
          'meta': {'x': 1},
        },
      ], flattenNested: false);
      expect(find.text('meta'), findsOneWidget);
      expect(find.text('meta.x'), findsNothing);
      expect(find.textContaining('1 property'), findsOneWidget);
    });

    testWidgets('deep objects and arrays flatten into leaf columns', (
      tester,
    ) async {
      await pumpTable(tester, [
        {
          'id': 1,
          'address': {
            'city': 'X',
            'geo': {'lat': 1.5},
          },
          'tags': ['a', 'b'],
        },
      ]);
      expect(find.text('address.city'), findsOneWidget);
      expect(find.text('address.geo.lat'), findsOneWidget);
      expect(find.text('tags[0]'), findsOneWidget);
      expect(find.text('tags[1]'), findsOneWidget);
      expect(find.text('X'), findsOneWidget);
      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
    });

    testWidgets('editing a flattened leaf edits the nested node', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {
          'id': 1,
          'address': {'city': 'X'},
        },
      ]);
      await tester.tap(find.text('X'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonTableCellField')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('jsonTableCellField')),
        'Y',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        controller.document.nodeAtPath([0, 'address', 'city'])!.value,
        'Y',
      );
      expect(controller.undoCount, 1);
    });

    testWidgets('inserting a missing flattened cell creates intermediates', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {'id': 1},
        {
          'id': 2,
          'address': {'city': 'X'},
        },
      ]);
      final header = tester.getRect(find.text('address.city'));
      final insertPoint = Offset(header.center.dx, header.bottom + 18);
      await tester.tapAt(insertPoint);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonTableCellField')), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('jsonTableCellField')),
        'Paris',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        controller.document.nodeAtPath([0, 'address', 'city'])!.value,
        'Paris',
      );
      expect(controller.undoCount, 1);
    });

    testWidgets('header tap sorts rows, second tap reverses', (tester) async {
      await pumpTable(tester, records);
      // Ascending by id: row with id 1 (name a) first.
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final firstNameY = tester.getCenter(find.text('a')).dy;
      final secondNameY = tester.getCenter(find.text('b')).dy;
      expect(firstNameY, lessThan(secondNameY));

      // Descending: b first.
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('b')).dy,
        lessThan(tester.getCenter(find.text('a')).dy),
      );
    });

    testWidgets('cell tap edits existing primitive values', (tester) async {
      final controller = await pumpTable(tester, records);
      // First '2' in tree order is the first row's id cell (its index cell
      // shows '1'); the second row's index cell also reads '2'.
      await tester.tap(find.text('2').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonTableCellField')), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('jsonTableCellField')),
        '42',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath([0, 'id'])!.value, 42);
      expect(controller.undoCount, 1);
    });

    testWidgets('tapping a missing cell inserts the key', (tester) async {
      final controller = await pumpTable(tester, records);
      // Extra column header x, first data row y (id=2 row has no extra).
      final extraHeader = tester.getRect(find.text('extra'));
      final insertPoint = Offset(
        extraHeader.center.dx,
        extraHeader.bottom + 18,
      );
      await tester.tapAt(insertPoint);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonTableCellField')), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('jsonTableCellField')),
        'true',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath([0, 'extra'])!.value, isTrue);
    });

    testWidgets('revoking insert permission keeps a missing-cell draft', (
      tester,
    ) async {
      var allowInsert = true;
      final controller = await pumpTable(
        tester,
        records,
        canEdit: (node, action) =>
            action != JsonEditAction.insertInside || allowInsert,
      );
      final extraHeader = tester.getRect(find.text('extra'));
      final insertPoint = Offset(
        extraHeader.center.dx,
        extraHeader.bottom + 18,
      );
      await tester.tapAt(insertPoint);
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('jsonTableCellField'));
      await tester.enterText(field, 'true');
      await tester.pump();

      allowInsert = false;
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath([0, 'extra']), isNull);
      expect(controller.undoCount, 0);
      expect(field, findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, 'true');
      expect(
        find.text(JsonEditorStrings.defaults.edit.permissionRestricted),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('sorting does not shift the header text', (tester) async {
      await pumpTable(tester, records);
      final before = tester.getRect(find.text('id'));
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final afterAsc = tester.getRect(find.text('id'));
      expect(afterAsc.left, before.left);
      expect(afterAsc.width, before.width);

      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final afterDesc = tester.getRect(find.text('id'));
      expect(afterDesc.left, before.left);
      expect(afterDesc.width, before.width);
    });

    testWidgets('hover row actions overlay without shifting cells', (
      tester,
    ) async {
      await pumpTable(tester, records, readOnly: true);
      // The shared toolbar owns a Copy action; row copy actions appear on
      // hover only.
      expect(find.byTooltip('Copy Value'), findsNothing);
      final before = tester.getCenter(find.text('b'));
      await hoverRow(tester, find.text('b'));
      // Read-only rows show the tree copy bar on hover.
      expect(find.byIcon(Icons.copy_rounded), findsWidgets);
      expect(find.byIcon(Icons.link_rounded), findsWidgets);
      // The overlay never moves the underlying cell.
      expect(tester.getCenter(find.text('b')), before);
    });

    testWidgets('row more menu duplicates and removes the row', (tester) async {
      final controller = await pumpTable(tester, records);
      final gesture = await hoverRow(tester, find.text('b'));
      await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
      await tester.pumpAndSettle();
      // The row menu's Copy JSON (the toolbar Copy names its own target
      // and is disabled here: nothing is selected or active).
      expect(find.text('Copy JSON'), findsOneWidget);
      expect(find.text('Copy row'), findsOneWidget);
      expect(find.text('Duplicate'), findsOneWidget);
      await tester.tap(find.text('Duplicate'));
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 3);
      expect(controller.document.nodeAtPath([1, 'name'])!.value, 'b');

      // Re-hover the (new) second row and remove it via the menu.
      await gesture.moveTo(Offset.zero);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.text('b').first));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 2);
      expect(controller.undoCount, 2);
    });

    testWidgets('row insert action adds a row after the hovered row', (
      tester,
    ) async {
      final controller = await pumpTable(tester, records);
      await hoverRow(tester, find.text('b'));
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 3);
      expect(controller.document.nodeAtPath([1])!.isObject, isTrue);
      expect(controller.document.nodeAtPath([1])!.childCount, 0);
    });

    testWidgets(
      'nested table picker edits only the chosen array and supports undo',
      (tester) async {
        final controller = await pumpTable(tester, {
          'a': [
            {'key': 'first'},
          ],
          'b': [
            {'key': 'second'},
          ],
        });
        expect(find.text('first'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('jsonTableTargetPicker')));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining(r'$.b').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('second'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '001');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(controller.document.nodeAtPath(['b', 0, 'key'])!.value, '001');
        expect(controller.document.nodeAtPath(['a', 0, 'key'])!.value, 'first');
        expect(controller.undo(), isTrue);
        await tester.pumpAndSettle();
        expect(find.text('second'), findsOneWidget);
      },
    );

    testWidgets(
      'invalid numbers and validator rejections keep the draft open',
      (tester) async {
        final controller = await pumpTable(tester, [
          {'id': 17},
        ]);
        controller.validator = (document, edit) =>
            const JsonEditValidationResult.invalid('Blocked');
        await tester.tap(find.text('17'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'NaN');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(
          find.text(JsonEditorStrings.defaults.edit.invalidNumber),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextField), '19');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.text('Blocked'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(controller.undoCount, 0);
        expect(controller.document.nodeAtPath([0, 'id'])!.value, 17);
      },
    );

    testWidgets(
      'the index opens row actions on touch and literal dots stay distinct',
      (tester) async {
        await pumpTable(tester, [
          {
            'a.b': 'flat',
            'a': {'b': 'nested'},
          },
        ]);
        expect(find.text('["a.b"]'), findsOneWidget);
        expect(find.text('a.b'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('jsonTableRowIndex')));
        await tester.pumpAndSettle();
        expect(find.text('Insert after'), findsOneWidget);
        expect(find.text('Duplicate'), findsOneWidget);
      },
    );

    testWidgets('hover actions leave the entire last cell tappable', (
      tester,
    ) async {
      await pumpTable(tester, [
        {'name': 'Ada'},
      ]);
      await hoverRow(tester, find.text('Ada'));
      final start = tester.getTopLeft(find.text('Ada'));
      await tester.tapAt(start + const Offset(135, 4));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('cell editor keeps Apply/Cancel without the toolbar', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'name': 'Ada'},
        ]);
      addTearDown(document.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTable.controlled(
            document: document,
            readOnly: false,
            showToolbar: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonEditorToolbar), findsNothing);

      // The cell editor row (not the toolbar) owns Apply/Cancel.
      await tester.tap(find.text('Ada'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Grace');
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(document.nodeAtPath([0, 'name'])!.value, 'Grace');

      await tester.tap(find.text('Grace'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hopper');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(document.nodeAtPath([0, 'name'])!.value, 'Grace');
      expect(document.undoCount, 1);
    });

    testWidgets('touch users can apply or cancel without the keyboard', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'name': 'Ada'},
        ]);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          Center(
            child: SizedBox(
              width: 280,
              child: JsonTable.controlled(document: document, readOnly: false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final action in ['Cancel', 'Apply']) {
        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Grace');
        await tester.tap(find.byTooltip(action));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(
          document.nodeAtPath([0, 'name'])!.value,
          action == 'Cancel' ? 'Ada' : 'Grace',
        );
      }
      expect(document.undoCount, 1);
    });

    testWidgets('Tab and Shift+Tab save changes and select adjacent fields', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {'name': 'Ada', 'age': 30},
      ]);
      await tester.tap(find.text('Ada'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      expect(
        tester.widget<TextField>(field).controller!.selection.textInside('Ada'),
        'Ada',
      );
      await tester.enterText(field, 'Bob');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath([0, 'name'])!.value, 'Bob');
      expect(tester.widget<TextField>(field).controller!.text, '30');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'Bob');
      expect(controller.undoCount, 1);
    });

    testWidgets(
      'moving to another cell validates first and never discards invalid text',
      (tester) async {
        final controller = await pumpTable(tester, [
          {'name': 'Ada', 'age': 30},
        ]);
        await tester.tap(find.text('30'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'bad');
        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        expect(
          find.text(JsonEditorStrings.defaults.edit.invalidNumber),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'bad',
        );
        await tester.enterText(find.byType(TextField), '31');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        expect(controller.document.nodeAtPath([0, 'age'])!.value, 31);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Ada',
        );
      },
    );

    testWidgets('boolean choices commit one typed edit', (tester) async {
      final controller = await pumpTable(tester, [
        {'active': false},
      ]);
      await tester.tap(find.text('false'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('true'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath([0, 'active'])!.value, isTrue);
      expect(controller.undoCount, 1);
    });

    testWidgets('expanding a cell retains its draft and accepts newlines', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {'name': 'Ada'},
      ]);
      await tester.tap(find.text('Ada'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, 'first');
      await tester.tap(find.byTooltip('Expand editor'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'first');
      expect(tester.widget<TextField>(field).maxLines, greaterThan(1));
      await tester.enterText(field, 'first\nsecond');
      await tester.tap(buttonLabeled('Apply'));
      await tester.pumpAndSettle();
      expect(
        controller.document.nodeAtPath([0, 'name'])!.value,
        'first\nsecond',
      );
    });

    testWidgets('multiline values stay editable above a mobile keyboard', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue([
          {'notes': 'one\ntwo\nthree\nfour\nfive'},
        ]);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          Center(
            child: SizedBox(
              width: 260,
              height: 158,
              child: JsonTable.controlled(document: document, readOnly: false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('one'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(document.undoCount, 0);
    });

    testWidgets('non-array-of-objects shows unavailable message', (
      tester,
    ) async {
      await pumpTable(tester, {'a': 1});
      expect(
        find.byKey(const ValueKey('jsonTableUnavailable')),
        findsOneWidget,
      );
      expect(
        find.text('Table view needs an array of objects.'),
        findsOneWidget,
      );
    });

    testWidgets('read-only table cells are not editable', (tester) async {
      await pumpTable(tester, records, readOnly: true);
      await tester.tap(find.text('2').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonTableCellField')), findsNothing);
    });
  });
}
