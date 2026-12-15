// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';

void main() {
  JsonDocument doc() => JsonDocument.fromValue({
    'users': [
      {'id': 1, 'name': 'a'},
      {'id': 2, 'name': 'b'},
    ],
    'meta': {'count': 2},
  });

  test('load and setDocument install a document and reset state', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.loadValue({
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
    document.dispose();
  });

  test('initialExpandDepth collapses deep collections', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    controller.collapseToDepth(1);
    expect(controller.areAllExpanded, isFalse);
    expect(controller.isExpanded(controller.document.nodes[1]), isFalse);
    controller.dispose();
    document.dispose();
  });

  test('loadAsync installs parsed data on the controller', () async {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    await document.loadValueAsync({'x': 1});
    expect(controller.document.length, 3);
    expect(controller.visibleMatchCount, 0);
    controller.dispose();
    document.dispose();
  });

  test(
    'load and loadValue distinguish source text from decoded strings',
    () async {
      final document = JsonDocumentController();
      addTearDown(document.dispose);

      document.load('false');
      expect(document.document.root!.value, false);

      document.loadValue('false');
      expect(document.document.root!.kind, JsonNodeKind.string);
      expect(document.document.root!.value, 'false');

      await document.loadAsync('"null"');
      expect(document.document.root!.value, 'null');

      await document.loadValueAsync('null');
      expect(document.document.root!.kind, JsonNodeKind.string);
      expect(document.document.root!.value, 'null');

      expect(() => document.load('{bad json'), throwsFormatException);
      expect(document.document.root!.value, 'null');
    },
  );

  test('expansion APIs update visible rows and granular listenable', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    var expansions = 0;
    controller.expansionListenable.addListener(() => expansions++);

    final root = controller.document.root!;
    final users = controller.document.nodes[1];
    controller.toggleExpanded(users);
    expect(controller.isExpanded(users), isFalse);
    expect(
      controller.visibleNodes.length,
      lessThan(controller.allNodes.length),
    );
    expect(expansions, greaterThan(0));
    expect(controller.visibleIndexOf(users), greaterThanOrEqualTo(0));

    controller.setExpanded(users, true);
    expect(controller.isExpanded(users), isTrue);
    expect(controller.visibleNodes.length, controller.allNodes.length);

    controller.collapseAll();
    expect(controller.areAllCollapsed, isTrue);
    controller.expandAll();
    expect(controller.areAllExpanded, isTrue);
    controller.toggleExpandAll();
    expect(controller.areAllCollapsed, isTrue);
    controller.toggleExpandAll();

    controller.expandSubtree(users);
    controller.collapseSubtree(users);
    controller.collapseToDepth(0);
    expect(controller.isExpanded(root), isFalse);
    controller.dispose();
    document.dispose();
  });

  test('expandAncestors and revealNode expose an internal reveal id', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    controller.collapseAll();
    final idNode = controller.document.nodes.firstWhere(
      (node) => node.key == 'id',
    );
    controller.revealNode(idNode);
    expect(controller.takeRevealId(), idNode.id);
    expect(controller.takeRevealId(), isNull);
    expect(controller.isExpanded(controller.document.nodes[1]), isTrue);
    controller.dispose();
    document.dispose();
  });

  test('selection supports toggle, range, anchor, selectAll and JSON', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    var selections = 0;
    controller.selectionListenable.addListener(() => selections++);

    final a = controller.document.nodes[1];
    final b = controller.document.nodes.firstWhere((n) => n.key == 'meta');
    controller.setSelectionAnchor(a);
    controller.toggleSelected(a);
    expect(controller.hasSelection, isTrue);
    expect(controller.selectionCount, 1);
    expect(controller.isSelected(a), isTrue);
    expect(controller.selectedNodes, [a]);

    controller.selectRangeTo(b);
    expect(controller.selectionCount, greaterThan(1));
    controller.setSelected(a, false);
    controller.clearSelection();
    expect(controller.hasSelection, isFalse);

    controller.selectAll(visibleOnly: false);
    expect(controller.selectionCount, 1);
    expect(controller.selectedNodes, [controller.document.root]);
    for (final node in controller.allNodes) {
      expect(controller.isSelected(node), !node.isClosingBracket);
    }
    expect(controller.encodeSelection().startsWith('{'), isTrue);
    expect(selections, greaterThan(0));
    controller.dispose();
    document.dispose();
  });

  test('selection skips closing brackets', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    final closing = controller.document.nodes.last;
    controller.toggleSelected(closing);
    expect(controller.hasSelection, isFalse);
    controller.dispose();
    document.dispose();
  });

  test('search filters, counts, navigates, and clears', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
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

    controller.filterToMatches = true;
    expect(controller.filterToMatches, isTrue);
    controller.filterToMatches = false;

    controller.setSearchOptions(
      const JsonSearchOptions(
        caseSensitive: true,
        regex: true,
        wholeWord: true,
      ),
    );
    expect(controller.searchOptions.regex, isTrue);
    controller.search('[');
    expect(controller.searchError, isNotNull);
    controller.search('');
    expect(controller.searchError, isNull);
    expect(controller.hasSearchQuery, isFalse);
    expect(controller.visibleMatchCount, 0);
    expect(searches, greaterThan(0));
    controller.dispose();
    document.dispose();
  });

  test('debounced search can be cancelled', () async {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    controller.searchDebounced('id', delay: const Duration(milliseconds: 5));
    expect(controller.hasPendingSearch, isTrue);
    controller.searchDebounced(
      '',
      delay: const Duration(milliseconds: 5),
      options: const JsonSearchOptions(),
    );
    expect(controller.hasPendingSearch, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.hasSearchQuery, isFalse);
    controller.dispose();
    document.dispose();
  });

  test('JSONPath query, find, and reveal', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    expect(controller.queryJsonPath(r'$.meta.count').single.value, 2);
    expect(controller.queryFirstJsonPath(r'$.nope'), isNull);
    expect(controller.revealJsonPath(r'$.meta.count'), isTrue);
    expect(controller.takeRevealId(), isNotNull);
    expect(controller.revealJsonPath(r'$.nope'), isFalse);
    controller.dispose();
    document.dispose();
  });

  test('showBrackets structurally changes visible rows', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    final withBrackets = controller.visibleNodes.length;
    controller.showBrackets = false;
    expect(controller.visibleNodes.length, lessThan(withBrackets));
    controller.updatePresentation(strings: const JsonEditorStrings());
    controller.dispose();
    document.dispose();
  });

  test('showBrackets notifies expansion and controller listeners', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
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
    document.dispose();
  });

  test('clearSearch restores expansion captured before searching', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    controller.collapseAll();
    expect(controller.areAllCollapsed, isTrue);
    controller.search('b');
    expect(controller.areAllCollapsed, isFalse);
    controller.clearSearch();
    expect(controller.areAllCollapsed, isTrue);
    controller.dispose();
    document.dispose();
  });

  test('multi-step search keeps the original expansion snapshot', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    controller.collapseAll();
    controller.search('b');
    controller.search('a');
    expect(controller.areAllCollapsed, isFalse);
    controller.clearSearch();
    expect(controller.areAllCollapsed, isTrue);
    controller.dispose();
    document.dispose();
  });

  test('setDocument while searching keeps matches visible in filter-to-matches mode', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    controller.filterToMatches = true;
    document.setDocument(
      JsonDocument.fromValue({
        'a': {'x': 1},
      }),
    );
    controller.collapseToDepth(0);
    controller.search('x');
    expect(controller.visibleNodes, isNotEmpty);
    expect(controller.visibleMatchCount, 1);
    controller.dispose();
    document.dispose();
  });

  test('reveal channel fires for repeated reveals of the same node', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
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
    document.dispose();
  });

  test('revealNode clears a search that hides the target', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    controller.filterToMatches = true;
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
    document.dispose();
  });

  test('expansion changes invalidate collection search text cache', () {
    final firstDocument = JsonDocumentController();
    final first = JsonTreeSession(document: firstDocument);
    firstDocument.loadValue({
      'a': {'property': 1},
    });
    first.collapseAll();
    first.search('property');
    expect(first.visibleMatchCount, 1);
    first.dispose();
    firstDocument.dispose();

    final secondDocument = JsonDocumentController();
    final second = JsonTreeSession(document: secondDocument);
    secondDocument.loadValue({
      'a': {'property': 1},
    });
    second.search('property');
    second.collapseAll();
    expect(second.visibleMatchCount, 1);
    second.dispose();
    secondDocument.dispose();
  });

  test(
    'updatePresentation persists localized strings across matcher rebuilds',
    () {
      final document = JsonDocumentController();
      final controller = JsonTreeSession(document: document);
      document.setDocument(
        JsonDocument.fromValue({
          'a': {'x': 1, 'y': 2},
        }),
      );
      controller.updatePresentation(
        strings: const JsonEditorStrings(
          property: 'propiedades',
          properties: 'propiedades',
        ),
      );
      document.setDocument(
        JsonDocument.fromValue({
          'a': {'x': 1, 'y': 2},
        }),
      );
      controller.collapseAll();
      controller.search('propiedades');
      expect(controller.visibleMatchCount, 1);

      // A further matcher rebuild must not revert to the English default.
      document.setDocument(
        JsonDocument.fromValue({
          'a': {'x': 1, 'y': 2},
        }),
      );
      controller.collapseAll();
      expect(controller.visibleMatchCount, 1);
      controller.dispose();
      document.dispose();
    },
  );

  test('setDocument clears anchor and reveal and rejects stale nodes', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(
      JsonDocument.fromValue({
        'a': {'b': 1},
        'c': 2,
      }),
    );
    final stale = controller.document.nodes[1];
    controller.setSelectionAnchor(stale);
    controller.toggleSelected(stale);
    controller.revealNode(stale);
    expect(controller.takeRevealId(), stale.id);

    document.setDocument(
      JsonDocument.fromValue({
        'a': {'b': 1},
        'c': 2,
      }),
    );
    expect(controller.takeRevealId(), isNull);
    expect(controller.hasSelection, isFalse);

    final fresh = controller.document.nodes[1];
    expect(fresh.id, stale.id);
    expect(controller.isExpanded(fresh), isTrue);
    controller.toggleExpanded(stale);
    controller.setExpanded(stale, false);
    expect(controller.isExpanded(fresh), isTrue);
    controller.toggleSelected(stale);
    controller.setSelected(stale, true);
    expect(controller.hasSelection, isFalse);

    // The stale anchor must not turn the next range selection into a range.
    controller.setSelectionAnchor(stale);
    final target = controller.document.nodes.lastWhere(
      (node) => node.key == 'c',
    );
    controller.selectRangeTo(target);
    expect(controller.selectedNodes, [target]);
    controller.dispose();
    document.dispose();
  });

  test('selectedNodes is flat-ordered regardless of selection order', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    final nodes = controller.document.nodes;
    final third = nodes.firstWhere((n) => n.key == 'count');
    final second = nodes.firstWhere((n) => n.key == 'name');
    final first = nodes.firstWhere((n) => n.key == 'id');
    controller.toggleSelected(third);
    controller.toggleSelected(second);
    controller.toggleSelected(first);
    expect(controller.selectedNodes, [first, second, third]);
    controller.dispose();
    document.dispose();
  });

  test(
    'regex length and nesting guards surface searchError without throwing',
    () {
      final document = JsonDocumentController();
      final controller = JsonTreeSession(document: document);
      document.setDocument(doc());
      const regex = JsonSearchOptions(regex: true);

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
      document.dispose();
    },
  );

  test('maxPatternLength is configurable', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(doc());
    controller.search(
      'abcde',
      options: const JsonSearchOptions(regex: true, maxPatternLength: 4),
    );
    expect(controller.searchError, contains('maximum length'));
    expect(controller.searchRegExp, isNull);
    controller.dispose();
    document.dispose();
  });

  test('fast-path search reuses lowercased text after a cache fill', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(JsonDocument.fromValue({'Alpha': 1, 'alpha': 2}));
    // The first matching pass fills the text cache and the visible-row pass
    // reads it back; both hold lowercase text on the fast path.
    controller.search('ALPHA');
    expect(controller.searchError, isNull);
    expect(controller.visibleMatchCount, 2);
    // Re-searching with different casing reuses the cached lowercase text.
    controller.search('alpha');
    expect(controller.visibleMatchCount, 2);
    controller.dispose();
    document.dispose();
  });

  test('Turkish I variants match consistently with Dart case folding', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(
      JsonDocument.fromValue({'a': 'İ', 'b': 'ı', 'c': 'i'}),
    );
    const whole = JsonSearchOptions(wholeWord: true);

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
    controller.search('İ', options: JsonSearchOptions.defaults);
    expect(controller.visibleMatchCount, 2);
    controller.dispose();
    document.dispose();
  });

  test('whole-word matching uses Unicode-aware boundaries', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(
      JsonDocument.fromValue({
        'a': 'über',
        'b': 'übers',
        'c': '日本',
        'd': '日本語',
        'e': 'a123b',
        'f': '123',
      }),
    );
    const whole = JsonSearchOptions(wholeWord: true);
    controller.search('über', options: whole);
    expect(controller.visibleMatchCount, 1);
    controller.search('日本', options: whole);
    expect(controller.visibleMatchCount, 1);
    controller.search(
      r'\d+',
      options: const JsonSearchOptions(regex: true, wholeWord: true),
    );
    expect(controller.visibleMatchCount, 1);
    controller.dispose();
    document.dispose();
  });

  test('selectAll(visibleOnly: true) replaces hidden selections', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(
      JsonDocument.fromValue({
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
    controller.setExpanded(parent, false);
    expect(controller.visibleIndexOf(hidden), -1);
    controller.setSelected(hidden, true);
    expect(controller.isSelected(hidden), isTrue);

    controller.selectAll(visibleOnly: true);

    expect(controller.selectedNodes, [controller.document.root]);
    expect(controller.isSelected(visible), isTrue);
    expect(controller.isSelected(hidden), isTrue);

    // Searching/pruning hides unmatched branches: selectAll(visibleOnly: true)
    // still canonicalizes visible selections cleanly.
    controller.setExpanded(controller.document.root!, false);
    controller.selectAll(visibleOnly: true);
    expect(controller.selectedNodes, [controller.document.root]);
    controller.dispose();
    document.dispose();
  });

  test('selectAll(visibleOnly: false) selects whole document subtree once', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(
      JsonDocument.fromValue({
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
    controller.setExpanded(parent, false);
    expect(controller.visibleIndexOf(hidden), -1);

    controller.selectAll(visibleOnly: false);

    expect(controller.isSelected(hidden), isTrue);
    expect(controller.selectedNodes, [controller.document.root]);
    controller.dispose();
    document.dispose();
  });

  test('hierarchical selection absorbs descendants and splits ancestors cleanly', () {
    final document = JsonDocumentController()
      ..loadValue({
        'group': {'x': 1, 'y': 2},
        'other': 3,
      });
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    final root = controller.document.root!;
    final group = controller.document.nodes.firstWhere((n) => n.key == 'group');
    final x = controller.document.nodes.firstWhere((n) => n.key == 'x');
    final y = controller.document.nodes.firstWhere((n) => n.key == 'y');
    final other = controller.document.nodes.firstWhere((n) => n.key == 'other');

    // Selecting x partially selects group & root, without selecting group itself.
    controller.toggleSelected(x);
    expect(controller.isSelected(x), isTrue);
    expect(controller.isSelected(group), isFalse);
    expect(controller.isPartiallySelected(group), isTrue);
    expect(controller.isPartiallySelected(root), isTrue);

    // Selecting parent group absorbs child x and clears partial flag on group.
    controller.toggleSelected(group);
    expect(controller.isSelected(group), isTrue);
    expect(controller.isSelected(x), isTrue);
    expect(controller.isSelected(y), isTrue);
    expect(controller.isPartiallySelected(group), isFalse);
    expect(controller.selectedNodes, [group]);
    expect(controller.encodeSelection(), '{"x":1,"y":2}');

    // Deselecting x inside selected group splits group into remaining child y.
    controller.toggleSelected(x);
    expect(controller.isSelected(x), isFalse);
    expect(controller.isSelected(y), isTrue);
    expect(controller.isSelected(group), isFalse);
    expect(controller.isPartiallySelected(group), isTrue);
    expect(controller.selectedNodes, [y]);

    // Deep ancestor split from root unselects ancestors along the path while
    // keeping unrelated siblings (`other`) and `y` selected.
    controller.setSelected(root, true);
    expect(controller.selectedNodes, [root]);
    controller.setSelected(x, false);
    expect(controller.isSelected(root), isFalse);
    expect(controller.isSelected(group), isFalse);
    expect(controller.isSelected(x), isFalse);
    expect(controller.isSelected(y), isTrue);
    expect(controller.isSelected(other), isTrue);
    expect(controller.isPartiallySelected(group), isTrue);
    expect(controller.isPartiallySelected(root), isTrue);
    expect(controller.selectedNodes, [y, other]);
  });

  test('selectRangeTo supports replace and additive modes', () {
    final document = JsonDocumentController()
      ..loadValue({'a': 1, 'b': 2, 'c': 3, 'd': 4});
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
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

      final syncDocument = JsonDocumentController();
      final sync = JsonTreeSession(document: syncDocument);
      expect(
        () => syncDocument.loadValue(dag, maxNodes: 5),
        throwsFormatException,
      );
      sync.dispose();
      syncDocument.dispose();

      final asynchronousDocument = JsonDocumentController();
      final asynchronous = JsonTreeSession(document: asynchronousDocument);
      await expectLater(
        asynchronousDocument.loadValueAsync(dag, maxNodes: 5),
        throwsFormatException,
      );
      asynchronous.dispose();
      asynchronousDocument.dispose();
    },
  );

  test('a stale loadAsync result cannot overwrite a newer document', () async {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    final stale = document.loadValueAsync({'stale': 1});
    document.loadValue({'fresh': 2});
    await stale;

    final keys = controller.document.nodes
        .map((node) => node.key)
        .whereType<String>()
        .toList();
    expect(keys, contains('fresh'));
    expect(keys, isNot(contains('stale')));
    controller.dispose();
    document.dispose();
  });

  test(
    'a failed loadAsync does not reset expansion or selection on next edit',
    () async {
      final document = JsonDocumentController();
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      document.loadValue({
        'a': {'x': 1},
        'b': 2,
      });
      final a = controller.document.nodeAtPath(['a'])!;
      final b = controller.document.nodeAtPath(['b'])!;
      controller.setExpanded(a, false);
      controller.setSelected(b, true);
      expect(controller.isExpanded(a), isFalse);

      await expectLater(
        document.loadValueAsync([1, 2, 3], maxNodes: 1),
        throwsFormatException,
      );

      expect(document.setValue(b.id, 3).applied, isTrue);
      final currentA = controller.document.nodeAtPath(['a'])!;
      final currentB = controller.document.nodeAtPath(['b'])!;
      expect(controller.isExpanded(currentA), isFalse);
      expect(controller.isSelected(currentB), isTrue);
      expect(controller.selectedNodes.map((node) => node.id), contains(b.id));
    },
  );

  test('CORE-01 a superseded async load is discarded', () async {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    addTearDown(() {
      controller.dispose();
      document.dispose();
    });
    document.loadValue({'initial': 0});
    final stale = document.loadValueAsync({'stale': 1});
    final fresh = document.loadValueAsync({'fresh': 2});
    await Future.wait([stale, fresh]);

    expect(document.toJson(), {'fresh': 2});
    expect(controller.document.toJson(), {'fresh': 2});
  });

  test(
    'an async load after a failed one still installs as a fresh load',
    () async {
      final document = JsonDocumentController();
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      document.loadValue({
        'a': {'x': 1},
      });
      controller.setExpanded(controller.document.nodeAtPath(['a'])!, false);

      await expectLater(
        document.loadValueAsync([1, 2, 3], maxNodes: 1),
        throwsFormatException,
      );
      await document.loadValueAsync({'z': 9});

      expect(document.toJson(), {'z': 9});
      expect(controller.document.toJson(), {'z': 9});
      // The successful install is a fresh load: view state resets.
      expect(controller.areAllExpanded, isTrue);
    },
  );

  test('bounded regex quantifiers do not trip the nesting guard', () {
    final document = JsonDocumentController();
    final controller = JsonTreeSession(document: document);
    document.setDocument(JsonDocument.fromValue({'x': 'aa'}));
    controller.search(
      'a{2}',
      options: const JsonSearchOptions(regex: true, wholeWord: true),
    );
    expect(controller.searchError, isNull);
    expect(controller.visibleMatchCount, 1);
    controller.dispose();
    document.dispose();
  });

  test('circular reference rows are searchable', () {
    final cycle = <String, Object?>{};
    cycle['self'] = cycle;
    final document = JsonDocumentController()
      ..setDocument(JsonDocument.fromValue(cycle));
    final controller = JsonTreeSession(document: document);
    controller.search('Circular Reference');
    expect(controller.visibleMatchCount, greaterThan(0));
    controller.dispose();
    document.dispose();
  });

  test('encodeNode and encodeSelection honor indent parameter', () {
    final document = JsonDocumentController()
      ..loadValue({
        'a': {'x': 1},
        'b': 2,
      });
    final controller = JsonTreeSession(document: document);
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
    controller.toggleSelected(controller.document.nodes[1]);
    controller.toggleSelected(controller.document.nodes[4]);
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
    document.dispose();
  });

  test('updatePresentation updates key formatting in active searches', () {
    final document = JsonDocumentController()
      ..loadValue({
        'alpha': [10, 20],
      });
    final controller = JsonTreeSession(document: document);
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
    document.dispose();
  });
}
