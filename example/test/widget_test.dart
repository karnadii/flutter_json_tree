import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree_example/controls_panel.dart';
import 'package:flutter_json_tree_example/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  uiCustomChromeTests();
  testWidgets('showcase modes have usable data and hide tree-only actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const JsonTreeExampleApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Table'));
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsOneWidget);
    expect(find.byTooltip('Hide Search (Ctrl+F)'), findsNothing);
    await tester.tap(find.text('Code'));
    await tester.pumpAndSettle();
    expect(find.byType(JsonCode), findsOneWidget);
    await tester.tap(find.text('Tree'));
    await tester.pumpAndSettle();
    expect(find.byType(JsonTreeSearchBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'wide viewport renders inspector sidebar and tree without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const JsonTreeExampleApp());
      await tester.pumpAndSettle();

      expect(find.byType(JsonTree), findsOneWidget);
      expect(find.byType(ControlsPanel), findsOneWidget);
      expect(find.textContaining('metadata'), findsWidgets);

      // Edit custom JSON via modal dialog.
      await tester.tap(find.byTooltip('Edit Custom JSON'));
      await tester.pumpAndSettle();
      expect(find.text('Edit JSON Payload'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField).last,
        '{"customKey":"customValue"}',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.textContaining('customKey'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('narrow viewport hides sidebar and opens controls bottom sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const JsonTreeExampleApp());
    await tester.pumpAndSettle();

    expect(find.byType(JsonTree), findsOneWidget);
    expect(find.byType(ControlsPanel), findsNothing);

    await tester.tap(find.byTooltip('Customize'));
    await tester.pumpAndSettle();
    expect(find.byType(ControlsPanel), findsOneWidget);

    await tester.tap(find.text('Reveal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Matched'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search highlights color swatch rows in palette', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const JsonTreeExampleApp());
    await tester.pumpAndSettle();

    List<String> highlightedInRowContaining(String needle) {
      final hits = <String>[];
      for (final richText in tester.widgetList<RichText>(
        find.byType(RichText),
      )) {
        final plain = richText.text.toPlainText();
        if (!plain.contains('#4F46E5')) continue;
        richText.text.visitChildren((span) {
          if (span is TextSpan &&
              span.text != null &&
              span.style?.backgroundColor != null) {
            hits.add(span.text!);
          }
          return true;
        });
      }
      return hits;
    }

    final searchField = find.descendant(
      of: find.byType(JsonTreeSearchBar),
      matching: find.byType(TextField),
    );

    await tester.enterText(searchField, 'primary');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(highlightedInRowContaining('#4F46E5'), ['primary']);

    await tester.enterText(searchField, '#4F46E5');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(highlightedInRowContaining('#4F46E5'), ['#4F46E5']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Editable toggle exposes editing controls in showcase', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const JsonTreeExampleApp());
    await tester.pumpAndSettle();

    JsonTree tree() => tester.widget<JsonTree>(find.byType(JsonTree));

    expect(tree().readOnly, isTrue);
    // The shared toolbar is present in read-only mode (history hidden).
    expect(find.byType(JsonEditorToolbar), findsOneWidget);
    expect(find.byTooltip('Undo'), findsNothing);

    final panelScrollable = find
        .descendant(
          of: find.byType(ControlsPanel),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Editable'),
      400,
      scrollable: panelScrollable,
    );
    final editableRow = find
        .ancestor(of: find.text('Editable'), matching: find.byType(Row))
        .first;
    await tester.tap(
      find.descendant(of: editableRow, matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();

    expect(tree().readOnly, isFalse);
    expect(find.byType(JsonEditorToolbar), findsOneWidget);

    await tester.scrollUntilVisible(
      find.textContaining('Infer'),
      200,
      scrollable: panelScrollable,
    );
    await tester.tap(find.textContaining('Infer'));
    await tester.pumpAndSettle();
    expect(tree().options.valueTyping, JsonValueTyping.infer);

    await tester.tap(find.text('Inline'));
    await tester.pumpAndSettle();
    expect(
      tree().options.editorPresentation,
      JsonTreeEditorPresentation.inline,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('XS size and checkbox options work in showcase', (tester) async {
    tester.view.physicalSize = const Size(1280, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const JsonTreeExampleApp());
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'XS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkbox'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Select'), findsWidgets);
    expect(
      tester.widget<ListView>(find.byType(ListView).first).itemExtent,
      lessThanOrEqualTo(20),
    );
    expect(tester.takeException(), isNull);
  });
}

// UI-04: custom chrome drives the editor through the public session API.
void _tallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _toggleSwitch(WidgetTester tester, Finder rowText) async {
  final panel = find
      .descendant(
        of: find.byType(ControlsPanel),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(rowText, 400, scrollable: panel);
  final row = find.ancestor(of: rowText, matching: find.byType(Row));
  await tester.tap(
    find.descendant(of: row.first, matching: find.byType(Switch)),
  );
  await tester.pumpAndSettle();
}

void uiCustomChromeTests() {
  testWidgets('UI-04 custom chrome Undo uses Code typing history, not the '
      'document', (tester) async {
    _tallView(tester);
    await tester.pumpWidget(const JsonTreeExampleApp());
    await tester.pumpAndSettle();
    await _toggleSwitch(tester, find.text('Editable'));
    await _toggleSwitch(tester, find.textContaining('Hide every built-in bar'));
    expect(find.byType(JsonEditorToolbar), findsNothing);

    final editor = tester.widget<JsonEditor>(find.byType(JsonEditor));
    final controller = editor.controller!;
    final document = controller.document;
    controller.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();

    final code = controller.codeSession;
    expect(code.canUndo, isFalse);
    expect(document.canUndo, isFalse);
    await tester.enterText(
      find.byKey(const ValueKey('jsonCodeField')),
      '{"typed":1}',
    );
    await tester.pumpAndSettle();
    expect(code.canUndo, isTrue);
    expect(document.canUndo, isFalse);

    await tester.tap(find.widgetWithText(TextButton, 'Undo'));
    await tester.pumpAndSettle();
    expect(document.canUndo, isFalse);
    expect(code.isDiverged, isFalse);
    expect(tester.takeException(), isNull);
  });
}
