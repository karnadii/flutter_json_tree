import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late JsonDocumentController document;

  Object? api([Object? ref = '#/components/schemas/Pet']) => {
    'paths': {
      '/pets': {r'$ref': ref},
    },
    'components': {
      'schemas': {
        for (var i = 0; i < 60; i++) 'Filler$i': {'type': 'string'},
        'Pet': {'type': 'object'},
        'Pet owner': {'type': 'string'},
      },
    },
  };

  void load(Object? value) {
    document = JsonDocumentController()..loadValue(value);
    addTearDown(document.dispose);
  }

  Object? refOf() =>
      document.document.nodeAtPath(['paths', '/pets', r'$ref'])!.value;

  Future<void> show(WidgetTester tester, Widget pane, {double width = 1000}) {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(MaterialApp(home: Scaffold(body: pane)));
  }

  Future<JsonTreeSession> showTree(
    WidgetTester tester, {
    bool readOnly = false,
    JsonTreeOptions options = const JsonTreeOptions(),
    double width = 1000,
  }) async {
    final session = JsonTreeSession(document: document);
    addTearDown(session.dispose);
    await show(
      tester,
      JsonTree.controlled(
        document: document,
        session: session,
        readOnly: readOnly,
        options: options,
      ),
      width: width,
    );
    await tester.pumpAndSettle();
    return session;
  }

  final icons = find.byIcon(Icons.link_rounded);
  final picker = find.byKey(const ValueKey('jsonReferencePicker'));
  final result = find.byKey(const ValueKey('jsonReferencePickerResult'));
  final apply = find.byKey(const ValueKey('jsonReferencePickerApply'));
  final search = find.descendant(
    of: picker,
    matching: find.byKey(const ValueKey('jsonFindField')),
  );
  String chosen(WidgetTester tester) => tester.widget<Text>(result).data!;

  testWidgets('references have an icon', (tester) async {
    load({
      'a': '#/b',
      'b': {r'$ref': ''},
      'c': '#',
      'd': {r'$ref': '#'},
      'e': {r'$ref': 'other.json#/x'},
      'f': '#fff',
      'g': '/b',
      'h': r'$.b',
    });
    await showTree(tester);
    expect(icons, findsNWidgets(3));
    await showTree(
      tester,
      options: JsonTreeOptions(
        referenceFormat: (node) => switch (node.key) {
          'g' => JsonPathFormat.jsonPointer,
          'h' => JsonPathFormat.jsonPath,
          _ => null,
        },
      ),
    );
    expect(icons, findsNWidgets(2));
    await showTree(
      tester,
      options: JsonTreeOptions(referenceFormat: (_) => null),
    );
    expect(icons, findsNothing);
  });

  testWidgets('picks another node by search', (tester) async {
    load(api());
    await showTree(tester);
    await tester.tap(icons);
    await tester.pumpAndSettle();
    // Starts at the node it names.
    expect(chosen(tester), '#/components/schemas/Pet');
    expect(
      find.descendant(of: picker, matching: find.textContaining('Pet : ')),
      findsOneWidget,
    );

    await tester.enterText(search, 'owner');
    await tester.pumpAndSettle();
    expect(chosen(tester), '#/components/schemas/Pet%20owner');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(picker, findsNothing);
    expect(refOf(), '#/components/schemas/Pet%20owner');
    document.undo();
    expect(refOf(), '#/components/schemas/Pet');
  });

  testWidgets('picks another node by tapping', (tester) async {
    load(api(''));
    await showTree(tester);
    await tester.tap(icons);
    await tester.pumpAndSettle();
    expect(chosen(tester), 'Search or tap to choose');
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(picker, findsOneWidget);
    await tester.tap(
      find.descendant(of: picker, matching: find.textContaining('paths')),
    );
    await tester.pumpAndSettle();
    expect(chosen(tester), '#/paths');
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(refOf(), '#/paths');
  });

  testWidgets('writes the format that the app asks for', (tester) async {
    load({
      'target': r'$.items[1]',
      'items': ['a', 'b'],
    });
    await showTree(
      tester,
      options: JsonTreeOptions(
        referenceFormat: (node) =>
            node.key == 'target' ? JsonPathFormat.jsonPath : null,
      ),
    );
    await tester.tap(icons);
    await tester.pumpAndSettle();
    expect(chosen(tester), r'$.items[1]');
    await tester.enterText(search, 'a"');
    await tester.enterText(search, 'a');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(document.toJson(), {
      'target': r'$.items[1]',
      'items': ['a', 'b'],
    });
  });

  testWidgets('a read-only icon goes to the node', (tester) async {
    load(api());
    final session = await showTree(tester, readOnly: true);
    await tester.tap(icons);
    await tester.pumpAndSettle();
    expect(picker, findsNothing);
    expect(session.focusedNode!.key, 'Pet');
    expect(find.textContaining('Pet : '), findsOneWidget);
  });

  testWidgets('says when nothing is there', (tester) async {
    load(api('#/components/schemas/Cat'));
    await showTree(tester, readOnly: true);
    await tester.tap(icons);
    await tester.pump();
    expect(find.text('Nothing is at this reference'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the menu picks and follows', (tester) async {
    load(api());
    final session = await showTree(tester);
    await tester.tapAt(
      tester.getCenter(icons) + const Offset(20, 0),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Pick reference'), findsOneWidget);
    await tester.tap(find.text('Go to reference'));
    await tester.pumpAndSettle();
    expect(session.focusedNode!.key, 'Pet');
  });

  testWidgets('Table picks and follows too', (tester) async {
    load([
      for (var i = 0; i < 80; i++) {'id': i, 'next': '#/${i + 1}'},
    ]);
    final session = JsonTableSession(document: document);
    addTearDown(session.dispose);
    for (final readOnly in [true, false]) {
      await show(
        tester,
        JsonTable.controlled(
          document: document,
          session: session,
          readOnly: readOnly,
        ),
      );
      await tester.pumpAndSettle();
      expect(icons, findsWidgets);
      await tester.tapAt(
        tester.getCenter(find.textContaining('#/1').first),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(find.text('Go to reference'), findsOneWidget);
      expect(
        find.text('Pick reference'),
        readOnly ? findsNothing : findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }
    await tester.tap(icons.first);
    await tester.pumpAndSettle();
    await tester.enterText(search, '77');
    await tester.pumpAndSettle();
    final reference = chosen(tester);
    expect(reference, startsWith('#/7'));
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(document.document.nodeAtPath([0, 'next'])!.value, reference);
  });

  testWidgets('fits a small screen', (tester) async {
    load(api());
    await showTree(tester, width: 320);
    await tester.tap(icons);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(chosen(tester), '#/components/schemas/Pet');
  });

  testWidgets('copies the path as a pointer', (tester) async {
    load({'a': 1});
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await show(
      tester,
      JsonTree.controlled(
        document: document,
        options: const JsonTreeOptions(
          copyPathFormats: [
            JsonPathFormat.jsonPointer,
            JsonPathFormat.jsonPointerFragment,
          ],
        ),
        onPathCopied: (text) => copied = text,
      ),
    );
    Future<void> openMenu() async {
      await tester.tapAt(
        tester.getCenter(find.textContaining('a : ')),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
    }

    for (final (label, path) in [
      ('Copy path (JSON Pointer)', '/a'),
      ('Copy path (#/ JSON Pointer)', '#/a'),
    ]) {
      await openMenu();
      if (find.text(label).evaluate().isEmpty) {
        await tester.tap(find.text('Copy JSON Path'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(copied, path);
    }
  });
}
