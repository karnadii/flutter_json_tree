import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/widgets/json_tree_clipboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  String? clipboard;

  setUp(() {
    clipboard = null;
    resetClipboardMemo();
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return call.method == 'Clipboard.getData' && clipboard != null
            ? <String, Object?>{'text': clipboard}
            : null;
      },
    );
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
  });

  late BuildContext context;

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1600, 900),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.linux),
        home: Scaffold(
          body: Builder(
            builder: (inner) {
              context = inner;
              return child;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  JsonDocumentController load(String source) {
    final document = JsonDocumentController()..load(source);
    addTearDown(document.dispose);
    return document;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final import = find.byKey(const ValueKey('jsonCsvImport'));
  final export = find.byKey(const ValueKey('jsonCsvExport'));
  final header = find.byKey(const ValueKey('jsonCsvHeader'));
  final nested = find.byKey(const ValueKey('jsonCsvNested'));
  final convert = find.byKey(const ValueKey('jsonCsvConvert'));
  final delimiter = find.byKey(const ValueKey('jsonCsvDelimiter'));
  final field = find.byKey(const ValueKey('jsonCsvText'));
  String count(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('jsonCsvCount'))).data!;
  Future<void> choose(WidgetTester tester, String name) async {
    await tap(tester, delimiter);
    await tester.tap(find.widgetWithText(MenuItemButton, name));
    await tester.pumpAndSettle();
  }

  group('import', () {
    testWidgets('reads what is typed with the chosen options', (tester) async {
      await pump(tester, const SizedBox());
      final result = showJsonCsvImportDialog(context);
      await tester.pumpAndSettle();
      await tester.tap(import, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(field, findsOne, reason: 'nothing to import yet');

      await tester.enterText(field, 'id;a.b\n1;007\n2;true\n');
      await tester.pumpAndSettle();
      expect(count(tester), '2 items');
      expect(find.text('Automatic (Semicolon)'), findsOne);
      await tap(tester, nested);
      await tap(tester, convert);
      await tap(tester, import);
      expect(await result, [
        {'id': '1', 'a.b': '007'},
        {'id': '2', 'a.b': 'true'},
      ]);
    });

    testWidgets('another separator and no header', (tester) async {
      await pump(tester, const SizedBox());
      final result = showJsonCsvImportDialog(context, csv: 'a,b|1\nc,d|2');
      await tester.pumpAndSettle();
      expect(count(tester), '1 item');
      await choose(tester, 'Vertical bar');
      await tap(tester, header);
      // Names only matter with a header.
      expect(
        tester
            .widget<Checkbox>(
              find.descendant(of: nested, matching: find.byType(Checkbox)),
            )
            .onChanged,
        isNull,
      );
      await tap(tester, import);
      expect(await result, [
        ['a,b', 1],
        ['c,d', 2],
      ]);
    });

    testWidgets('says where a quote is missing', (tester) async {
      await pump(tester, const SizedBox());
      final result = showJsonCsvImportDialog(context, csv: 'a;b\n1;"x\n2;y');
      await tester.pumpAndSettle();
      expect(find.text('A quote is not closed (Ln 2, Col 3)'), findsOne);
      await tester.tap(import, warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'a;b\n1;"x"\n2;y');
      await tester.pumpAndSettle();
      expect(find.textContaining('not closed'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await result, isNull);
    });

    testWidgets('shows the start of a large file', (tester) async {
      final csv = StringBuffer('id,name\n');
      for (var i = 0; i < 20000; i++) {
        csv.write('$i,"User $i"\n');
      }
      await pump(tester, const SizedBox(), size: const Size(360, 640));
      final result = showJsonCsvImportDialog(context, csv: '$csv');
      await tester.pumpAndSettle();
      expect(count(tester), '20000 items, showing the first 100');
      final shown = tester.widget<TextField>(field);
      expect(shown.readOnly, isTrue);
      expect(shown.controller!.text.length, lessThan(6000));
      await tap(tester, import);
      expect((await result)!.last, {'id': 19999, 'name': 'User 19999'});
      expect(tester.takeException(), isNull);
    });
  });

  group('export', () {
    testWidgets('Table copies its array', (tester) async {
      final document = load('{"rows": [{"a": 1, "b": {"c": "x"}}, {"a": 2}]}');
      await pump(tester, JsonTable.controlled(document: document));
      await tap(tester, find.byTooltip('Export CSV'));
      final preview = find.byKey(const ValueKey('jsonCsvPreview'));
      expect(tester.widget<SelectableText>(preview).data, 'a,b.c\n1,x\n2,\n');
      expect(count(tester), '2 items');
      await choose(tester, 'Tab');
      await tap(tester, nested);
      await tap(tester, header);
      await tap(tester, export);
      expect(clipboard, '1\t"{""c"":""x""}"\n2\t\n');
      await tester.pumpAndSettle(const Duration(seconds: 2));
    });

    testWidgets('Tree offers it for arrays', (tester) async {
      final document = load('{"rows": [{"a": 1}], "none": [], "o": {}}');
      await pump(tester, JsonTree.controlled(document: document));
      Future<void> menu(String key) async {
        await tester.tap(
          find.textContaining(key, findRichText: true).first,
          buttons: kSecondaryButton,
        );
        await tester.pumpAndSettle();
      }

      await menu('none');
      expect(find.text('Copy JSON'), findsWidgets);
      expect(find.text('Export CSV'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await menu('rows');
      await tester.tap(find.text('Export CSV'));
      await tester.pumpAndSettle();
      await tap(tester, export);
      expect(clipboard, 'a\n1\n');
      await tester.pumpAndSettle(const Duration(seconds: 2));
    });

    testWidgets('returns the text under your own label', (tester) async {
      await pump(tester, const SizedBox());
      final document = JsonDocument.parse(
        '[${[for (var i = 0; i < 200; i++) '{"i": $i}'].join(',')}]',
      );
      final result = showJsonCsvExportDialog(
        context,
        document: document,
        confirmLabel: 'Save',
        format: const JsonCsv(delimiter: ';', lineBreak: '\r\n'),
      );
      await tester.pumpAndSettle();
      expect(count(tester), '200 items, showing the first 100');
      await tap(tester, find.text('Save'));
      expect((await result)!.split('\r\n'), hasLength(202));
      expect(clipboard, isNull);
    });
  });

  group('paste', () {
    testWidgets('CSV starts an empty document', (tester) async {
      final document = JsonDocumentController()
        ..setDocument(JsonDocument.empty());
      addTearDown(document.dispose);
      clipboard = 'id,name\n1,Ada\n2,Bo';
      await pump(
        tester,
        JsonTable.controlled(document: document, readOnly: false),
      );
      await tap(tester, find.text('Paste JSON'));
      await tap(tester, import);
      expect(document.encode(), '[{"id":1,"name":"Ada"},{"id":2,"name":"Bo"}]');
      await tester.pumpAndSettle();
    });

    testWidgets('spreadsheet cells become items in Tree', (tester) async {
      final document = load('[{"id": 1}]');
      clipboard = 'id\tname\n2\tBo\n3\tCy';
      await pump(
        tester,
        JsonTree.controlled(document: document, readOnly: false),
      );
      Future<void> paste() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.textContaining('id', findRichText: true).first);
      await tester.pumpAndSettle();
      await paste();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(document.canUndo, isFalse);
      // Beside `id`, in an object, it is one array.
      await paste();
      await tap(tester, import);
      expect(document.undoCount, 1);
      expect(
        document.encode(),
        contains('[{"id":2,"name":"Bo"},{"id":3,"name":"Cy"}]'),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      document.undo();
      await tester.pumpAndSettle();
      // Beside an item, each line is an item.
      final session = find.textContaining('{', findRichText: true).first;
      await tester.tap(session);
      await tester.pumpAndSettle();
      await paste();
      await tap(tester, import);
      expect(
        document.encode(),
        '[{"id":1},{"id":2,"name":"Bo"},{"id":3,"name":"Cy"}]',
      );
      // Text without tabs stays text.
      clipboard = 'Hello, you\nand, you';
      await paste();
      expect(import, findsNothing);
      expect(document.encode(), contains(r'"Hello, you\nand, you"'));
      await tester.pumpAndSettle();
    });
  });
}
