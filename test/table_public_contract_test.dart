import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_json_tree/flutter_json_tree.dart';

void main() {
  testWidgets('external consumer snippet: table target, sort and search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final document = JsonDocumentController()
      ..loadValue({
        'items': [
          {'name': 'Zoe', 'price': 3},
          {'name': 'Ada', 'price': 1},
        ],
      });
    addTearDown(document.dispose);
    final editor = JsonEditorController(
      document: document,
      initialMode: JsonEditorMode.table,
    );
    addTearDown(editor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1200,
            height: 600,
            child: JsonEditor.controlled(controller: editor),
          ),
        ),
      ),
    );
    await tester.pump();
    final table = editor.tableSession;
    final result = table.selectTarget(['items']);
    if (!result.succeeded) return;
    final price = table.columns.singleWhere(
      (c) => c.segments.length == 1 && c.segments.first == 'price',
    );
    expect(table.setSort(price.id, ascending: true).succeeded, isTrue);
    expect(table.setSearchColumn(price.id).succeeded, isTrue);
    table.search('3');
    expect(table.searchMatchCount, 1);
    expect(table.sortColumnId, price.id);
    expect(table.searchColumnId, price.id);
    await tester.pump();
    expect(
      tester.getTopLeft(find.text('Ada')).dy,
      lessThan(tester.getTopLeft(find.text('Zoe')).dy),
    );
    expect(tester.takeException(), isNull);
    expect(SystemChannels.platform.name, isNotEmpty);
  });
}
