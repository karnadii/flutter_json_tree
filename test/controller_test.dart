// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';

void main() {
  JsonDocument doc() => JsonDocument.parse({
    'users': [
      {'id': 1, 'name': 'a'},
      {'id': 2, 'name': 'b'},
    ],
    'meta': {'count': 2},
  });

  test('load and setDocument install a document and reset state', () {
    final controller = JsonTreeController();
    controller.load({
      'a': [1, 2],
    });
    expect(controller.document.length, 6);
    expect(controller.allNodes, hasLength(6));
    expect(controller.visibleNodes, hasLength(6));
    expect(controller.areAllExpanded, isTrue);
    expect(() => controller.allNodes.add(doc().root!), throwsUnsupportedError);
    expect(() => controller.visibleNodes.clear(), throwsUnsupportedError);
    expect(controller.nodeById(JsonNodeId(0)), same(controller.document.root));
    controller.dispose();
  });

  test('initialExpandDepth collapses deep collections', () {
    final controller = JsonTreeController();
    controller.setDocument(doc(), initialExpandDepth: 1);
    expect(controller.areAllExpanded, isFalse);
    expect(controller.isNodeCollapsed(controller.document.nodes[1]), isTrue);
    controller.dispose();
  });

  test('loadAsync installs parsed data on the controller', () async {
    final controller = JsonTreeController();
    await controller.loadAsync({'x': 1});
    expect(controller.document.length, 3);
    expect(controller.visibleMatchCount, 0);
    controller.dispose();
  });

  test('expansion APIs update visible rows and granular listenable', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    var expansions = 0;
    controller.expansionListenable.addListener(() => expansions++);

    final root = controller.document.root!;
    final users = controller.document.nodes[1];
    controller.toggleExpanded(users);
    expect(controller.isNodeCollapsed(users), isTrue);
    expect(
      controller.visibleNodes.length,
      lessThan(controller.allNodes.length),
    );
    expect(expansions, greaterThan(0));
    expect(controller.visibleIndexOf(users), greaterThanOrEqualTo(0));

    controller.setNodeExpanded(users, true);
    expect(controller.isNodeExpanded(users), isTrue);
    expect(controller.visibleNodes.length, controller.allNodes.length);

    controller.collapseAll();
    expect(controller.areAllCollapsed, isTrue);
    controller.expandAll();
    expect(controller.areAllExpanded, isTrue);
    controller.toggleAll();
    expect(controller.areAllCollapsed, isTrue);
    controller.toggleAll();

    controller.expandSubtree(users);
    controller.collapseSubtree(users);
    controller.collapseToLevel(0);
    expect(controller.isNodeCollapsed(root), isTrue);
    controller.dispose();
  });

  test('expandPathTo and revealNode expose an internal reveal id', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    controller.collapseAll();
    final idNode = controller.document.nodes.firstWhere(
      (node) => node.key == 'id',
    );
    controller.revealNode(idNode);
    expect(controller.takeRevealId(), idNode.id);
    expect(controller.takeRevealId(), isNull);
    expect(controller.isNodeExpanded(controller.document.nodes[1]), isTrue);
    controller.dispose();
  });

  test('selection supports toggle, range, anchor, selectAll and JSON', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    var selections = 0;
    controller.selectionListenable.addListener(() => selections++);

    final a = controller.document.nodes[1];
    final b = controller.document.nodes.firstWhere((n) => n.key == 'meta');
    controller.setSelectionAnchor(a);
    controller.toggleNodeSelection(a);
    expect(controller.hasSelection, isTrue);
    expect(controller.selectionCount, 1);
    expect(controller.isNodeSelected(a), isTrue);
    expect(controller.selectedNodes, [a]);

    controller.selectRangeTo(b);
    expect(controller.selectionCount, greaterThan(1));
    controller.setNodeSelected(a, false);
    controller.clearSelection();
    expect(controller.hasSelection, isFalse);

    controller.selectAll(visibleOnly: false);
    expect(controller.selectionCount, 1);
    expect(controller.selectedNodes, [controller.document.root]);
    for (final node in controller.allNodes) {
      expect(controller.isNodeSelected(node), !node.isClosingBracket);
    }
    expect(controller.encodeSelection().startsWith('{'), isTrue);
    expect(selections, greaterThan(0));
    controller.dispose();
  });

  test('selection skips closing brackets', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    final closing = controller.document.nodes.last;
    controller.toggleNodeSelection(closing);
    expect(controller.hasSelection, isFalse);
    controller.dispose();
  });

  test('search filters, counts, navigates, and clears', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    var searches = 0;
    controller.searchListenable.addListener(() => searches++);

    controller.search('a');
    expect(controller.hasSearchQuery, isTrue);
    expect(controller.visibleMatchCount, greaterThan(0));
    expect(controller.visibleMatchIndices, isNotEmpty);
    expect(() => controller.visibleMatchIndices.add(0), throwsUnsupportedError);
    final before = controller.currentMatchIndex;
    controller.nextMatch();
    expect(controller.currentMatchIndex, isNot(before));
    controller.previousMatch();
    expect(controller.currentMatchIndex, before);

    controller.pruneNonMatches = true;
    expect(controller.pruneNonMatches, isTrue);
    controller.pruneNonMatches = false;

    controller.searchOptions = const JsonTreeSearchOptions(
      caseSensitive: true,
      useRegex: true,
      wholeWord: true,
    );
    expect(controller.searchOptions.useRegex, isTrue);
    controller.search('[');
    expect(controller.searchError, isNotNull);
    controller.search('');
    expect(controller.searchError, isNull);
    expect(controller.hasSearchQuery, isFalse);
    expect(controller.visibleMatchCount, 0);
    expect(searches, greaterThan(0));
    controller.dispose();
  });

  test('debounced search can be cancelled', () async {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    controller.searchDebounced('id', delay: const Duration(milliseconds: 5));
    expect(controller.hasPendingSearch, isTrue);
    controller.searchDebounced(
      '',
      delay: const Duration(milliseconds: 5),
      options: const JsonTreeSearchOptions(),
    );
    expect(controller.hasPendingSearch, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.hasSearchQuery, isFalse);
    controller.dispose();
  });

  test('JSONPath query, find, and reveal', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    expect(controller.queryJsonPath(r'$.meta.count').single.value, 2);
    expect(controller.findJsonPath(r'$.nope'), isNull);
    expect(controller.revealJsonPath(r'$.meta.count'), isTrue);
    expect(controller.takeRevealId(), isNotNull);
    expect(controller.revealJsonPath(r'$.nope'), isFalse);
    controller.dispose();
  });

  test('showBrackets structurally changes visible rows', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    final withBrackets = controller.visibleNodes.length;
    controller.showBrackets = false;
    expect(controller.visibleNodes.length, lessThan(withBrackets));
    controller.updatePresentation(strings: const JsonTreeStrings());
    controller.dispose();
  });

  test('showBrackets notifies expansion and controller listeners', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    var expansions = 0;
    var controllers = 0;
    controller.expansionListenable.addListener(() => expansions++);
    controller.addListener(() => controllers++);
    controller.showBrackets = false;
    expect(expansions, 1);
    expect(controllers, 1);
    // Setting the same value again is a no-op.
    controller.showBrackets = false;
    expect(expansions, 1);
    expect(controllers, 1);
    controller.dispose();
  });

  test('clearSearch restores expansion captured before searching', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    controller.collapseAll();
    expect(controller.areAllCollapsed, isTrue);
    controller.search('b');
    expect(controller.areAllCollapsed, isFalse);
    controller.clearSearch();
    expect(controller.areAllCollapsed, isTrue);
    controller.dispose();
  });

  test('multi-step search keeps the original expansion snapshot', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    controller.collapseAll();
    controller.search('b');
    controller.search('a');
    expect(controller.areAllCollapsed, isFalse);
    controller.clearSearch();
    expect(controller.areAllCollapsed, isTrue);
    controller.dispose();
  });

  test('setDocument while searching keeps matches visible in prune mode', () {
    final controller = JsonTreeController();
    controller.pruneNonMatches = true;
    controller.search('x');
    controller.setDocument(
      JsonDocument.parse({
        'a': {'x': 1},
      }),
      initialExpandDepth: 0,
    );
    expect(controller.visibleNodes, isNotEmpty);
    expect(controller.visibleMatchCount, 1);
    controller.dispose();
  });

  test('reveal channel fires for repeated reveals of the same node', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    final node = controller.document.nodes[1];
    var reveals = 0;
    controller.revealListenable.addListener(() => reveals++);
    controller.revealNode(node);
    expect(reveals, 1);
    expect(controller.takeRevealId(), node.id);
    controller.revealNode(node);
    expect(reveals, 2);
    expect(controller.takeRevealId(), node.id);
    expect(controller.takeRevealId(), isNull);
    controller.dispose();
  });

  test('revealNode clears a search that hides the target', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    controller.pruneNonMatches = true;
    controller.search('meta');
    final target = controller.document.nodes.firstWhere(
      (node) => node.key == 'id',
    );
    expect(controller.visibleIndexOf(target), -1);
    controller.revealNode(target);
    expect(controller.hasSearchQuery, isFalse);
    expect(controller.visibleIndexOf(target), greaterThanOrEqualTo(0));
    expect(controller.takeRevealId(), target.id);
    controller.dispose();
  });

  test('expansion changes invalidate collection search text cache', () {
    final first = JsonTreeController();
    first.load({
      'a': {'property': 1},
    });
    first.collapseAll();
    first.search('property');
    expect(first.visibleMatchCount, 1);
    first.dispose();

    final second = JsonTreeController();
    second.load({
      'a': {'property': 1},
    });
    second.search('property');
    second.collapseAll();
    expect(second.visibleMatchCount, 1);
    second.dispose();
  });

  test(
    'updatePresentation persists localized strings across matcher rebuilds',
    () {
      final controller = JsonTreeController();
      controller.setDocument(
        JsonDocument.parse({
          'a': {'x': 1, 'y': 2},
        }),
      );
      controller.updatePresentation(
        strings: const JsonTreeStrings(
          property: 'propiedades',
          properties: 'propiedades',
        ),
      );
      controller.setDocument(
        JsonDocument.parse({
          'a': {'x': 1, 'y': 2},
        }),
      );
      controller.collapseAll();
      controller.search('propiedades');
      expect(controller.visibleMatchCount, 1);

      // A further matcher rebuild must not revert to the English default.
      controller.setDocument(
        JsonDocument.parse({
          'a': {'x': 1, 'y': 2},
        }),
      );
      controller.collapseAll();
      expect(controller.visibleMatchCount, 1);
      controller.dispose();
    },
  );

  test('setDocument clears anchor and reveal and rejects stale nodes', () {
    final controller = JsonTreeController();
    controller.setDocument(
      JsonDocument.parse({
        'a': {'b': 1},
        'c': 2,
      }),
    );
    final stale = controller.document.nodes[1];
    controller.setSelectionAnchor(stale);
    controller.toggleNodeSelection(stale);
    controller.revealNode(stale);
    expect(controller.takeRevealId(), stale.id);

    controller.setDocument(
      JsonDocument.parse({
        'a': {'b': 1},
        'c': 2,
      }),
    );
    expect(controller.takeRevealId(), isNull);
    expect(controller.hasSelection, isFalse);

    final fresh = controller.document.nodes[1];
    expect(fresh.id, stale.id);
    expect(controller.isNodeExpanded(fresh), isTrue);
    controller.toggleExpanded(stale);
    controller.setNodeExpanded(stale, false);
    expect(controller.isNodeExpanded(fresh), isTrue);
    controller.toggleNodeSelection(stale);
    controller.setNodeSelected(stale, true);
    expect(controller.hasSelection, isFalse);

    // The stale anchor must not turn the next range selection into a range.
    controller.setSelectionAnchor(stale);
    final target = controller.document.nodes.lastWhere(
      (node) => node.key == 'c',
    );
    controller.selectRangeTo(target);
    expect(controller.selectedNodes, [target]);
    controller.dispose();
  });

  test('selectedNodes is flat-ordered regardless of selection order', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    final nodes = controller.document.nodes;
    final third = nodes.firstWhere((n) => n.key == 'count');
    final second = nodes.firstWhere((n) => n.key == 'name');
    final first = nodes.firstWhere((n) => n.key == 'id');
    controller.toggleNodeSelection(third);
    controller.toggleNodeSelection(second);
    controller.toggleNodeSelection(first);
    expect(controller.selectedNodes, [first, second, third]);
    controller.dispose();
  });

  test(
    'regex length and nesting guards surface searchError without throwing',
    () {
      final controller = JsonTreeController();
      controller.setDocument(doc());
      const regex = JsonTreeSearchOptions(useRegex: true);

      final longPattern = 'a' * 600;
      expect(
        () => controller.search(longPattern, options: regex),
        returnsNormally,
      );
      expect(controller.searchError, contains('maximum length'));
      expect(controller.searchRegExp, isNull);

      for (final pattern in ['(a+)+', '(a*)*', '(a+)*']) {
        expect(
          () => controller.search(pattern, options: regex),
          returnsNormally,
        );
        expect(controller.searchError, contains('nested quantifier'));
        expect(controller.searchRegExp, isNull);
      }

      // A benign regex still compiles and clears the error.
      controller.search('a+', options: regex);
      expect(controller.searchError, isNull);
      expect(controller.searchRegExp, isNotNull);
      controller.dispose();
    },
  );

  test('maxPatternLength is configurable', () {
    final controller = JsonTreeController();
    controller.setDocument(doc());
    controller.search(
      'abcde',
      options: const JsonTreeSearchOptions(useRegex: true, maxPatternLength: 4),
    );
    expect(controller.searchError, contains('maximum length'));
    expect(controller.searchRegExp, isNull);
    controller.dispose();
  });

  test('fast-path search reuses lowercased text after a cache fill', () {
    final controller = JsonTreeController();
    controller.setDocument(JsonDocument.parse({'Alpha': 1, 'alpha': 2}));
    // The first matching pass fills the text cache and the visible-row pass
    // reads it back; both hold lowercase text on the fast path.
    controller.search('ALPHA');
    expect(controller.searchError, isNull);
    expect(controller.visibleMatchCount, 2);
    // Re-searching with different casing reuses the cached lowercase text.
    controller.search('alpha');
    expect(controller.visibleMatchCount, 2);
    controller.dispose();
  });

  test('Turkish I variants match consistently with Dart case folding', () {
    final controller = JsonTreeController();
    controller.setDocument(JsonDocument.parse({'a': 'İ', 'b': 'ı', 'c': 'i'}));
    const whole = JsonTreeSearchOptions(wholeWord: true);

    // Whole-word matching uses Unicode RegExp case folding and must not
    // throw for either dotted or dotless I. Each variant matches only itself.
    expect(() => controller.search('İ', options: whole), returnsNormally);
    expect(controller.searchError, isNull);
    expect(controller.visibleMatchCount, 1);
    controller.search('ı', options: whole);
    expect(controller.visibleMatchCount, 1);
    controller.search('i', options: whole);
    expect(controller.visibleMatchCount, 1);

    // The literal fast path uses String.toLowerCase instead. Dart's simple
    // lowercase maps both 'İ' and 'i' to 'i', so 'İ' matches those two rows
    // while 'ı' stays distinct. Documented divergence from the whole-word
    // RegExp path above.
    controller.search('İ', options: JsonTreeSearchOptions.defaults);
    expect(controller.visibleMatchCount, 2);
    controller.dispose();
  });

  test('whole-word matching uses Unicode-aware boundaries', () {
    final controller = JsonTreeController();
    controller.setDocument(
      JsonDocument.parse({
        'a': 'über',
        'b': 'übers',
        'c': '日本',
        'd': '日本語',
        'e': 'a123b',
        'f': '123',
      }),
    );
    const whole = JsonTreeSearchOptions(wholeWord: true);
    controller.search('über', options: whole);
    expect(controller.visibleMatchCount, 1);
    controller.search('日本', options: whole);
    expect(controller.visibleMatchCount, 1);
    controller.search(
      r'\d+',
      options: const JsonTreeSearchOptions(useRegex: true, wholeWord: true),
    );
    expect(controller.visibleMatchCount, 1);
    controller.dispose();
  });

  test('selectAll(visibleOnly: true) replaces hidden selections', () {
    final controller = JsonTreeController();
    controller.setDocument(
      JsonDocument.parse({
        'a': {'b': 1},
        'c': 2,
      }),
    );
    final parent = controller.document.nodes.firstWhere(
      (node) => node.key == 'a',
    );
    final hidden = controller.document.nodes.firstWhere(
      (node) => node.key == 'b',
    );
    final visible = controller.document.nodes.firstWhere(
      (node) => node.key == 'c',
    );
    controller.setNodeExpanded(parent, false);
    expect(controller.visibleIndexOf(hidden), -1);
    controller.setNodeSelected(hidden, true);
    expect(controller.isNodeSelected(hidden), isTrue);

    controller.selectAll(visibleOnly: true);

    expect(controller.selectedNodes, [controller.document.root]);
    expect(controller.isNodeSelected(visible), isTrue);
    expect(controller.isNodeSelected(hidden), isTrue);

    // Searching/pruning hides unmatched branches: selectAll(visibleOnly: true)
    // still canonicalizes visible selections cleanly.
    controller.setNodeExpanded(controller.document.root!, false);
    controller.selectAll(visibleOnly: true);
    expect(controller.selectedNodes, [controller.document.root]);
    controller.dispose();
  });

  test('selectAll(visibleOnly: false) selects whole document subtree once', () {
    final controller = JsonTreeController();
    controller.setDocument(
      JsonDocument.parse({
        'a': {'b': 1},
        'c': 2,
      }),
    );
    final parent = controller.document.nodes.firstWhere(
      (node) => node.key == 'a',
    );
    final hidden = controller.document.nodes.firstWhere(
      (node) => node.key == 'b',
    );
    controller.setNodeExpanded(parent, false);
    expect(controller.visibleIndexOf(hidden), -1);

    controller.selectAll(visibleOnly: false);

    expect(controller.isNodeSelected(hidden), isTrue);
    expect(controller.selectedNodes, [controller.document.root]);
    controller.dispose();
  });

  test('hierarchical selection absorbs descendants and splits ancestors cleanly', () {
    final controller = JsonTreeController()
      ..load({
        'group': {'x': 1, 'y': 2},
        'other': 3,
      });
    addTearDown(controller.dispose);
    final root = controller.document.root!;
    final group = controller.document.nodes.firstWhere((n) => n.key == 'group');
    final x = controller.document.nodes.firstWhere((n) => n.key == 'x');
    final y = controller.document.nodes.firstWhere((n) => n.key == 'y');
    final other = controller.document.nodes.firstWhere((n) => n.key == 'other');

    // Selecting x partially selects group & root, without selecting group itself.
    controller.toggleNodeSelection(x);
    expect(controller.isNodeSelected(x), isTrue);
    expect(controller.isNodeSelected(group), isFalse);
    expect(controller.isNodePartiallySelected(group), isTrue);
    expect(controller.isNodePartiallySelected(root), isTrue);

    // Selecting parent group absorbs child x and clears partial flag on group.
    controller.toggleNodeSelection(group);
    expect(controller.isNodeSelected(group), isTrue);
    expect(controller.isNodeSelected(x), isTrue);
    expect(controller.isNodeSelected(y), isTrue);
    expect(controller.isNodePartiallySelected(group), isFalse);
    expect(controller.selectedNodes, [group]);
    expect(controller.encodeSelection(), '{"x":1,"y":2}');

    // Deselecting x inside selected group splits group into remaining child y.
    controller.toggleNodeSelection(x);
    expect(controller.isNodeSelected(x), isFalse);
    expect(controller.isNodeSelected(y), isTrue);
    expect(controller.isNodeSelected(group), isFalse);
    expect(controller.isNodePartiallySelected(group), isTrue);
    expect(controller.selectedNodes, [y]);

    // Deep ancestor split from root unselects ancestors along the path while
    // keeping unrelated siblings (`other`) and `y` selected.
    controller.setNodeSelected(root, true);
    expect(controller.selectedNodes, [root]);
    controller.setNodeSelected(x, false);
    expect(controller.isNodeSelected(root), isFalse);
    expect(controller.isNodeSelected(group), isFalse);
    expect(controller.isNodeSelected(x), isFalse);
    expect(controller.isNodeSelected(y), isTrue);
    expect(controller.isNodeSelected(other), isTrue);
    expect(controller.isNodePartiallySelected(group), isTrue);
    expect(controller.isNodePartiallySelected(root), isTrue);
    expect(controller.selectedNodes, [y, other]);
  });

  test('selectRangeTo supports replace and additive modes', () {
    final controller = JsonTreeController()
      ..load({'a': 1, 'b': 2, 'c': 3, 'd': 4});
    addTearDown(controller.dispose);
    final nodes = controller.document.nodes;
    final a = nodes.firstWhere((n) => n.key == 'a');
    final b = nodes.firstWhere((n) => n.key == 'b');
    final c = nodes.firstWhere((n) => n.key == 'c');
    final d = nodes.firstWhere((n) => n.key == 'd');

    controller.setSelectionAnchor(a);
    controller.selectRangeTo(c, replace: true);
    expect(controller.selectedNodes, [a, b, c]);

    // Moving range closer to anchor with replace: true shrinks selection.
    controller.selectRangeTo(b, replace: true);
    expect(controller.selectedNodes, [a, b]);

    // Additive range adds another interval while preserving earlier selection.
    controller.setSelectionAnchor(d);
    controller.selectRangeTo(d, replace: false);
    expect(controller.selectedNodes, [a, b, d]);
  });

  test(
    'load and loadAsync forward maxNodes to reject oversized DAGs',
    () async {
      final shared = {'x': 1};
      final dag = {'a': shared, 'b': shared, 'c': shared};

      final sync = JsonTreeController();
      expect(() => sync.load(dag, maxNodes: 5), throwsFormatException);
      sync.dispose();

      final asynchronous = JsonTreeController();
      await expectLater(
        asynchronous.loadAsync(dag, maxNodes: 5),
        throwsFormatException,
      );
      asynchronous.dispose();
    },
  );

  test('a stale loadAsync result cannot overwrite a newer document', () async {
    final controller = JsonTreeController();
    final stale = controller.loadAsync({'stale': 1});
    controller.load({'fresh': 2});
    await stale;

    final keys = controller.document.nodes
        .map((node) => node.key)
        .whereType<String>()
        .toList();
    expect(keys, contains('fresh'));
    expect(keys, isNot(contains('stale')));
    controller.dispose();
  });

  test('bounded regex quantifiers do not trip the nesting guard', () {
    final controller = JsonTreeController();
    controller.setDocument(JsonDocument.parse({'x': 'aa'}));
    controller.search(
      'a{2}',
      options: const JsonTreeSearchOptions(useRegex: true, wholeWord: true),
    );
    expect(controller.searchError, isNull);
    expect(controller.visibleMatchCount, 1);
    controller.dispose();
  });

  test('circular reference rows are searchable', () {
    final cycle = <String, Object?>{};
    cycle['self'] = cycle;
    final controller = JsonTreeController()
      ..setDocument(JsonDocument.parse(cycle));
    controller.search('Circular Reference');
    expect(controller.visibleMatchCount, greaterThan(0));
    controller.dispose();
  });

  test('encodeNode and encodeSelection honor indent parameter', () {
    final controller = JsonTreeController()
      ..load({
        'a': {'x': 1},
        'b': 2,
      });
    final root = controller.document.root!;
    expect(
      controller.encodeNode(root, indent: '  '),
      '{\n'
      '  "a": {\n'
      '    "x": 1\n'
      '  },\n'
      '  "b": 2\n'
      '}',
    );
    controller.toggleNodeSelection(controller.document.nodes[1]);
    controller.toggleNodeSelection(controller.document.nodes[4]);
    expect(
      controller.encodeSelection(indent: '  '),
      '[\n'
      '  {\n'
      '    "x": 1\n'
      '  },\n'
      '  2\n'
      ']',
    );
    controller.dispose();
  });

  test('updatePresentation updates key formatting in active searches', () {
    final controller = JsonTreeController()
      ..load({
        'alpha': [10, 20],
      });
    controller.search('"alpha":');
    expect(controller.visibleMatchCount, 0);

    controller.updatePresentation(
      format: const JsonTreeFormat(quoteKeys: true, keyValueSeparator: ': '),
    );
    expect(controller.visibleMatchCount, 1);

    controller.search('[0]');
    expect(controller.visibleMatchCount, 1);

    controller.updatePresentation(
      format: const JsonTreeFormat(
        quoteKeys: true,
        keyValueSeparator: ': ',
        showArrayIndices: false,
      ),
    );
    expect(controller.visibleMatchCount, 0);
    controller.dispose();
  });
}
