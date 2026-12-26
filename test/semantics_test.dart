import 'package:flutter/rendering.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What assistive technologies read, in traversal order: `label [flags]`.
List<String> _read(WidgetTester tester) {
  final nodes = <String>[];
  bool visit(SemanticsNode node) {
    if (node.isMergedIntoParent) return true;
    final data = node.getSemanticsData();
    final flags = data.flagsCollection;
    final text = [
      if (data.label.isNotEmpty) data.label.replaceAll('\n', ' | '),
      if (data.tooltip.isNotEmpty) 'tooltip ${data.tooltip}',
      if (data.value.isNotEmpty) 'value ${data.value.split('\n').first}',
    ].join(', ');
    if (text.isNotEmpty) {
      nodes.add(
        '$text'
        '${flags.isButton ? ' [button]' : ''}'
        '${flags.isSelected.toBoolOrNull() ?? false ? ' [selected]' : ''}',
      );
    }
    node.visitChildren(visit);
    return true;
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return nodes;
}

Future<JsonEditorController> _pump(
  WidgetTester tester, {
  bool search = false,
}) async {
  final document = JsonDocumentController()
    ..load('[{"name":"Ada","ok":true},{"name":"Bo"}]');
  final controller = JsonEditorController(document: document);
  addTearDown(document.dispose);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: 'App Font'),
      home: Scaffold(
        body: JsonEditor.controlled(
          controller: controller,
          initiallySearchVisible: search,
          readOnly: false,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('Tree reads each row, button, and mode once', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, search: true);
    final read = _read(tester);
    expect(read.take(3), [
      'Tree [button] [selected]',
      'Code [button]',
      'Table [button]',
    ]);
    expect(
      read,
      containsAllInOrder([
        'Undo [button]',
        'Find [button]',
        'Case sensitive [button]',
        'array, expanded, 2 items [button]',
        'depth 1, [0], object, expanded, 2 properties [button]',
        'depth 2, name, "Ada"',
        'depth 2, ok, true',
        'depth 1, close }',
      ]),
    );
    expect(read.where((text) => text.contains('tooltip')), isEmpty);
    handle.dispose();
  });

  testWidgets('Code names its text, fold buttons, and status bar', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final controller = await _pump(tester);
    controller.requestMode(JsonEditorMode.code);
    await tester.pumpAndSettle();
    expect(
      _read(tester),
      containsAllInOrder([
        'Collapse subtree · 1 [button]',
        'Collapse subtree · 2 [button]',
        'Code, value [',
        'Ln 1, Col 1 | Valid JSON | 9 lines',
      ]),
    );
    handle.dispose();
  });

  testWidgets('Table cells name their column', (tester) async {
    final handle = tester.ensureSemantics();
    final controller = await _pump(tester);
    controller.requestMode(JsonEditorMode.table);
    await tester.pumpAndSettle();
    expect(
      _read(tester),
      containsAllInOrder([
        'name, value Sort [button]',
        'ok, value Sort [button]',
        'name, Ada [button]',
        'ok, true [button]',
        'name, Bo [button]',
        'ok, Insert [button]',
      ]),
    );
    handle.dispose();
  });

  testWidgets('a Tree row reads its displayed value and offers its link', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JsonTree(
            data: const {'site': 'https://example.com', 'at': 0},
            options: JsonTreeOptions(
              onLinkTap: (url) => opened = url,
              valueBuilder: (context, details) => details.node.key == 'at'
                  ? const JsonEditorValueDisplay(text: '1 Jan 1970')
                  : null,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      _read(tester),
      containsAllInOrder([
        'depth 1, site, "https://example.com"',
        'depth 1, at, 1 Jan 1970',
      ]),
    );
    tester.semantics.customAction(
      find.semantics.byLabel('depth 1, site, "https://example.com"'),
      const CustomSemanticsAction(label: 'Open link'),
    );
    expect(opened, 'https://example.com');
    handle.dispose();
  });

  testWidgets('the mode toggle uses the app font', (tester) async {
    await _pump(tester);
    final label = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(JsonModeToggle),
        matching: find.text('Table'),
      ),
    );
    expect(label.text.style!.fontFamily, 'App Font');
  });
}
