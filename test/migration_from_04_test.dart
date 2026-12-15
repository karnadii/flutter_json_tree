// UI-05: the flutter_json_tree 0.4.0 consumer in
// docs/fixtures/consumer_04 migrated using only MIGRATION.md and public
// imports. It must reproduce the 0.4 behavior checks with no shims.
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _source = '{"users":[{"name":"Ada","age":36},{"name":"Zoe","age":41}]}';

class _Consumer07 extends StatefulWidget {
  const _Consumer07({super.key});

  @override
  State<_Consumer07> createState() => _Consumer07State();
}

class _Consumer07State extends State<_Consumer07> {
  final document = JsonDocumentController();
  late final session = JsonTreeSession(document: document);
  final copied = <String>[];

  @override
  void initState() {
    super.initState();
    document.load(_source);
  }

  @override
  void dispose() {
    session.dispose();
    document.dispose();
    super.dispose();
  }

  List<String> searchNames(String query) {
    session.search(query, options: const JsonSearchOptions());
    session.setFilterToMatches(true);
    return [
      for (final node in document.queryJsonPath(r'$..name')) '${node.value}',
    ];
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: JsonTree.controlled(
        document: document,
        session: session,
        style: const JsonEditorStyle(),
        readOnly: false,
        showToolbar: true,
        showStatusBar: true,
        showSearchBar: true,
        options: const JsonTreeOptions(
          enableSelection: true,
          initialExpandDepth: 2,
        ),
        onJsonCopied: copied.add,
        statusBarBuilder: (context, details, defaultStatusBar) =>
            defaultStatusBar,
      ),
    ),
  );
}

void main() {
  testWidgets('UI-05 migrated 0.4 consumer: load, search, filter, query, '
      'edit, undo', (tester) async {
    final key = GlobalKey<_Consumer07State>();
    await tester.pumpWidget(_Consumer07(key: key));
    final state = key.currentState!;

    expect(state.searchNames('Zoe'), ['Ada', 'Zoe']);
    expect(state.session.visibleMatchCount, greaterThan(0));
    expect(state.session.filterToMatches, isTrue);

    final age = state.document.queryFirstJsonPath(r'$.users[0].age')!;
    expect(state.document.encodeNode(age), '36');
    expect(state.document.canUndo, isFalse);

    final result = state.document.setValue(age.id, 37);
    expect(result.applied, isTrue);
    expect(state.document.canUndo, isTrue);
    expect(state.document.encodeNode(state.document.nodeById(age.id)!), '37');
    expect(state.session.undo().succeeded, isTrue);
    expect(state.document.encodeNode(state.document.nodeById(age.id)!), '36');
    await tester.pumpAndSettle();
  });
}
