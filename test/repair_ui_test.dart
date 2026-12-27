import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _broken = "{name: 'Ada', tags: ['math',],}";
const _repaired = '{"name": "Ada", "tags": ["math"]}';
const _field = ValueKey('jsonCodeField');

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1000, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await tester.pumpAndSettle();
  }

  String text(WidgetTester tester) =>
      tester.widget<TextField>(find.byKey(_field)).controller!.text;

  Future<void> tapText(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  ({JsonDocumentController document, JsonEditorController editor}) controllers({
    JsonEditorMode mode = JsonEditorMode.code,
  }) {
    final document = JsonDocumentController()..loadValue({'old': true});
    final editor = JsonEditorController(document: document, initialMode: mode);
    addTearDown(() {
      editor.dispose();
      document.dispose();
    });
    return (document: document, editor: editor);
  }

  testWidgets('Code offers to repair a draft that is not JSON', (tester) async {
    final (:document, :editor) = controllers();
    await pump(
      tester,
      JsonEditor.controlled(controller: editor, readOnly: false),
    );
    await tester.enterText(find.byKey(_field), _broken);
    await tester.pumpAndSettle();
    expect(find.text('Repair'), findsNothing);
    expect(editor.codeSession.apply().succeeded, isFalse);
    await tester.pumpAndSettle();
    expect(
      find.text('The key name needs double quotes (Ln 1, Col 2)'),
      findsOneWidget,
    );

    await tapText(tester, 'Repair');
    expect(text(tester), _repaired);
    expect(find.textContaining('Repaired 6 places'), findsOneWidget);
    expect(find.text('Repair'), findsNothing);
    // Nothing reaches the document before Apply.
    expect(document.encode(), '{"old":true}');

    // The repair is one step that can be undone.
    editor.codeSession.undoTyping();
    await tester.pumpAndSettle();
    expect(text(tester), _broken);
    editor.codeSession.redoTyping();
    await tester.pumpAndSettle();
    expect(editor.codeSession.apply().succeeded, isTrue);
    await tester.pumpAndSettle();
    expect(document.encode(), '{"name":"Ada","tags":["math"]}');
    expect(find.textContaining('Repaired'), findsNothing);
  });

  testWidgets('repair says when it cannot help, or has nothing to do', (
    tester,
  ) async {
    final (document: _, :editor) = controllers();
    await pump(
      tester,
      JsonEditor.controlled(controller: editor, readOnly: false),
    );
    final code = editor.codeSession;
    expect(code.repair(), const JsonCodeDraftResult.success());

    await tester.enterText(find.byKey(_field), ':::');
    await tester.pumpAndSettle();
    final result = code.repair();
    expect(result.failure, JsonCodeDraftFailure.invalidJson);
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot be repaired'), findsOneWidget);
    expect(text(tester), ':::');

    // One place is not "1 places".
    await tester.enterText(find.byKey(_field), '[1,]');
    await tester.pumpAndSettle();
    expect(code.repair().count, 1);
    await tester.pumpAndSettle();
    expect(find.textContaining('Repaired 1 place.'), findsOneWidget);

    // Typing on takes the note away.
    await tester.enterText(find.byKey(_field), '[1, 2]');
    await tester.pumpAndSettle();
    expect(find.textContaining('Repaired'), findsNothing);
  });

  test('without a pane there is nothing to repair', () {
    final (document: _, :editor) = controllers();
    expect(
      editor.codeSession.repair().failure,
      JsonCodeDraftFailure.notMounted,
    );
  });

  for (final mode in JsonEditorMode.values) {
    testWidgets('openText shows broken text in Code, from ${mode.name}', (
      tester,
    ) async {
      final (:document, :editor) = controllers(mode: mode);
      await pump(
        tester,
        JsonEditor.controlled(controller: editor, readOnly: false),
      );
      expect(editor.openText(_broken), isFalse);
      await tester.pumpAndSettle();
      expect(editor.mode, JsonEditorMode.code);
      expect(text(tester), _broken);
      expect(
        find.text('The key name needs double quotes (Ln 1, Col 2)'),
        findsOneWidget,
      );
      expect(document.document.isEmpty, isTrue);
      expect(editor.hasPendingCodeDraft, isTrue);

      await tapText(tester, 'Repair');
      expect(editor.commitEdits(), isTrue);
      expect(document.encode(), '{"name":"Ada","tags":["math"]}');

      expect(editor.openText('[1, 2]'), isTrue);
      await tester.pumpAndSettle();
      expect(document.encode(), '[1,2]');
      expect(text(tester), '[\n  1,\n  2\n]');
      expect(find.byKey(const ValueKey('jsonCodeError')), findsNothing);

      expect(editor.openText('  '), isTrue);
      expect(document.document.isEmpty, isTrue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final mode in JsonEditorMode.values) {
    testWidgets('openText starts at the top, in ${mode.name}', (tester) async {
      String source(int count) =>
          '{"rows": [${List.generate(count, (i) => '{"v": $i}').join(', ')}]}';
      final (:document, :editor) = controllers(mode: mode);
      final other = FocusNode();
      addTearDown(other.dispose);
      await pump(
        tester,
        Column(
          children: [
            TextField(focusNode: other),
            Expanded(
              child: JsonEditor.controlled(controller: editor, readOnly: false),
            ),
          ],
        ),
      );
      double position() => find
          .byType(Scrollable)
          .evaluate()
          .map(
            (e) => ((e as StatefulElement).state as ScrollableState).position,
          )
          .where((p) => p.axis == Axis.vertical)
          .fold(0, (sum, p) => sum + p.pixels);
      Future<void> showRow(int row) async {
        document.revealNode(document.document.nodeAtPath(['rows', row])!);
        await tester.pumpAndSettle();
        expect(position(), greaterThan(1000));
      }

      document.load(source(500));
      other.requestFocus();
      await tester.pumpAndSettle();
      await showRow(300);
      // New data for the same view leaves it where it is.
      document.load(source(499));
      await tester.pumpAndSettle();
      expect(position(), greaterThan(1000));

      expect(editor.openText(source(400)), isTrue);
      await tester.pumpAndSettle();
      expect(position(), 0);
      expect(other.hasFocus, isTrue);

      await showRow(300);
      expect(editor.openText('${source(400)} }'), isFalse);
      await tester.pumpAndSettle();
      expect(position(), 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('openText works before the editor is on screen', (tester) async {
    final (document: _, :editor) = controllers(mode: JsonEditorMode.tree);
    expect(editor.openText(_broken), isFalse);
    await pump(
      tester,
      JsonEditor.controlled(controller: editor, readOnly: false),
    );
    expect(text(tester), _broken);
    expect(find.text('Repair'), findsOneWidget);
  });

  test('openText does not hide a limit', () {
    final (document: _, :editor) = controllers();
    final deep = '${'[' * 20000}${']' * 20000}';
    expect(() => editor.openText(deep), throwsFormatException);
  });

  testWidgets('an editable JsonEditor opens broken source in Code', (
    tester,
  ) async {
    final changes = <String>[];
    Widget editor(String source, {bool readOnly = false}) => JsonEditor.source(
      source: source,
      readOnly: readOnly,
      onChanged: (change) => changes.add(change.document.encode()),
    );
    await pump(tester, editor(_broken));
    expect(find.byType(JsonCode), findsOneWidget);
    expect(text(tester), _broken);
    await tapText(tester, 'Repair');
    await tester.tap(find.byTooltip('Apply'));
    await tester.pumpAndSettle();
    expect(changes, ['{"name":"Ada","tags":["math"]}']);

    // New source, broken in another way, while Code is on screen.
    await pump(tester, editor('[1, 2'));
    expect(text(tester), '[1, 2');
    await tapText(tester, 'Repair');
    expect(text(tester), '[1, 2]');

    await pump(tester, editor(_broken, readOnly: true));
    expect(find.text('Unable to display JSON'), findsOneWidget);
    expect(find.textContaining('Ln 1, Col 2'), findsOneWidget);
    expect(find.textContaining('FormatException'), findsNothing);
    expect(find.text('Repair'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an editable JsonCode shows broken source as text', (
    tester,
  ) async {
    await pump(tester, const JsonCode.source(source: _broken, readOnly: false));
    expect(text(tester), _broken);
    expect(find.text('Repair'), findsOneWidget);
    await pump(
      tester,
      const JsonCode.source(source: '{"a" 1}', readOnly: false),
    );
    expect(text(tester), '{"a" 1}');
    await tapText(tester, 'Repair');
    expect(text(tester), '{"a": 1}');
    expect(tester.takeException(), isNull);
  });

  testWidgets('new data reaches an editable JsonCode', (tester) async {
    await pump(tester, const JsonCode(data: [1], readOnly: false));
    await pump(tester, const JsonCode(data: [2], readOnly: false));
    expect(text(tester), '[\n  2\n]');
    expect(tester.takeException(), isNull);
  });

  testWidgets('an isolate load of broken source opens as text too', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: JsonEditor.source(
              source: _broken,
              readOnly: false,
              parseInIsolate: true,
            ),
          ),
        ),
      );
      for (var i = 0; i < 50 && find.byKey(_field).evaluate().isEmpty; i++) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(text(tester), _broken);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tree and Table repair broken source from the error page', (
    tester,
  ) async {
    final changes = <String>[];
    void onChanged(JsonDocumentChange change) =>
        changes.add(change.document.encode());
    await pump(
      tester,
      JsonTree.source(source: _broken, readOnly: false, onChanged: onChanged),
    );
    expect(find.text('Unable to display JSON'), findsOneWidget);
    await tapText(tester, 'Repair');
    expect(find.textContaining('Ada'), findsOneWidget);
    expect(changes, ['{"name":"Ada","tags":["math"]}']);

    await pump(
      tester,
      const JsonTable.source(source: '[{id: 1},{id: 2}', readOnly: false),
    );
    await tapText(tester, 'Repair');
    expect(find.text('id'), findsOneWidget);

    await pump(tester, const JsonTree.source(source: ':', readOnly: false));
    await tapText(tester, 'Repair');
    expect(find.textContaining('cannot be repaired'), findsOneWidget);
    expect(find.text('Repair'), findsNothing);

    await pump(tester, const JsonTree.source(source: _broken));
    expect(find.text('Repair'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('JsonEditor uses its own loading and error builders', (
    tester,
  ) async {
    await pump(
      tester,
      JsonEditor.source(
        source: _broken,
        readOnly: false,
        errorBuilder: (context, error, _) => const Text('mine'),
      ),
    );
    expect(find.text('mine'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: JsonEditor(
          key: UniqueKey(),
          data: const [1],
          parseInIsolate: true,
          loadingBuilder: (context) => const Text('wait'),
        ),
      ),
    );
    expect(find.text('wait'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pasting almost JSON into an empty document offers a repair', (
    tester,
  ) async {
    var clipboard = _broken;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return call.method == 'Clipboard.getData'
          ? <String, Object?>{'text': clipboard}
          : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final (:document, :editor) = controllers(mode: JsonEditorMode.tree);
    document.setDocument(JsonDocument.empty());
    await pump(
      tester,
      JsonEditor.controlled(controller: editor, readOnly: false),
    );
    clipboard = 'just words';
    await tapText(tester, 'Paste JSON');
    expect(find.text('The clipboard has no valid JSON.'), findsOneWidget);
    expect(find.text('Repair'), findsNothing);
    clipboard = _broken;
    await tapText(tester, 'Paste JSON');
    await tapText(tester, 'Repair');
    expect(document.encode(), '{"name":"Ada","tags":["math"]}');
    expect(document.undo(), isTrue);
    expect(document.document.isEmpty, isTrue);
  });
}
