// The names of 0.7 keep working until 1.0.0.
// ignore_for_file: deprecated_member_use_from_same_package, deprecated_member_use
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('options accept and report the old names', () {
    const table = JsonTableOptions(enableRowSelection: true);
    expect(table.enableSelection, isTrue);
    expect(table.enableRowSelection, isTrue);
    expect(table, const JsonTableOptions(enableSelection: true));
    expect(table.copyWith(enableRowSelection: false).enableSelection, isFalse);
    expect(table.copyWith().enableSelection, isTrue);

    const tree = JsonTreeOptions(showDefaultRowActions: false);
    expect(tree.showRowActions, isFalse);
    expect(tree.showDefaultRowActions, isFalse);
    expect(tree, const JsonTreeOptions(showRowActions: false));
    expect(tree.copyWith(showDefaultRowActions: true).showRowActions, isTrue);
    expect(tree.copyWith().showRowActions, isFalse);
  });

  testWidgets('the mode toggle takes the old name of its mode', (tester) async {
    JsonEditorMode? next;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: JsonModeToggle(
            viewMode: JsonEditorMode.code,
            onChanged: (mode) => next = mode,
          ),
        ),
      ),
    );
    final toggle = tester.widget<JsonModeToggle>(find.byType(JsonModeToggle));
    expect(toggle.mode, JsonEditorMode.code);
    expect(toggle.viewMode, JsonEditorMode.code);
    await tester.tap(find.text('Tree'));
    expect(next, JsonEditorMode.tree);
    expect(() => JsonModeToggle(onChanged: (_) {}), throwsAssertionError);
  });

  testWidgets('sessions answer to their old names', (tester) async {
    final document = JsonDocumentController()
      ..loadValue(const [
        {'name': 'Ada'},
        {'name': 'Grace'},
      ]);
    final table = JsonTableSession(document: document);
    final tree = JsonTreeSession(document: document);
    addTearDown(() {
      table.dispose();
      tree.dispose();
      document.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: JsonTable.controlled(
            document: document,
            session: table,
            readOnly: false,
            options: const JsonTableOptions(enableRowSelection: true),
          ),
        ),
      ),
    );
    await tester.pump();

    table.selectAllDisplayedRows();
    expect(table.hasRowSelection, isTrue);
    expect(table.selectedRowCount, 2);
    expect(table.encodeSelectedRows(), table.encodeSelection());
    expect(table.duplicateSelectedRows().count, 2);
    await tester.pump();
    table.selectAllDisplayedRows();
    expect(table.removeSelectedRows().count, 4);
    await tester.pump();
    table.clearRowSelection();
    expect(table.selectedRowCount, 0);
    document.undo();

    tree.search('a');
    expect(tree.visibleMatchCount, greaterThan(0));
    expect(tree.visibleMatchCount, tree.searchMatchCount);
    expect(tree.nextMatch(), isTrue);
    expect(tree.currentMatchIndex, tree.currentSearchMatchIndex);
    tree.filterToMatches = true;
    expect(tree.filterToMatches, isTrue);
  });
}
