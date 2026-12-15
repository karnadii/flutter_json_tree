import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/json_tree_replace.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(
  Widget child, {
  double width = 900,
  double height = 700,
  TextDirection direction = TextDirection.ltr,
  TargetPlatform platform = TargetPlatform.linux,
}) => MaterialApp(
  theme: ThemeData(platform: platform),
  home: Directionality(
    textDirection: direction,
    child: Scaffold(
      body: Center(
        child: SizedBox(width: width, height: height, child: child),
      ),
    ),
  ),
);

Future<void> _mountTreeSession(
  WidgetTester tester,
  JsonDocumentController document,
  JsonTreeSession session,
) async {
  await tester.pumpWidget(
    _wrap(
      JsonTree.controlled(
        document: document,
        session: session,
        readOnly: false,
        showToolbar: false,
        showSearchBar: false,
        showSelectionBar: false,
        showStatusBar: false,
      ),
    ),
  );
  await tester.pump();
}

Finder get _searchField => find.byKey(const ValueKey('jsonFindField'));
Finder get _replaceField => find.byKey(const ValueKey('jsonFindReplaceField'));

Future<void> _openReplace(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Toggle replace'));
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(_searchField, query);
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pumpAndSettle();
}

Future<void> _sendCtrl(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
  bool alt = false,
  bool meta = false,
}) async {
  final modifiers = [
    if (meta) LogicalKeyboardKey.meta,
    if (!meta) LogicalKeyboardKey.control,
    if (alt) LogicalKeyboardKey.alt,
    if (shift) LogicalKeyboardKey.shift,
  ];
  for (final modifier in modifiers) {
    await tester.sendKeyDownEvent(modifier);
  }
  await tester.sendKeyEvent(key);
  for (final modifier in modifiers.reversed) {
    await tester.sendKeyUpEvent(modifier);
  }
  await tester.pumpAndSettle();
}

JsonSetValueEdit _singleValueEdit(JsonTreeReplacementPlan plan) =>
    plan.edits.single as JsonSetValueEdit;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('core matching', () {
    test('literal replacement is case-insensitive by default', () {
      final document = JsonDocument.fromValue({'greeting': 'Hello hello'});
      final plan = planFor(
        document,
        query: 'hello',
        replacement: 'hi',
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(plan.replacedCount, 2);
      expect(plan.affectedNodeCount, 1);
      expect(plan.skippedCount, 0);
      expect(_singleValueEdit(plan).value, 'hi hi');
    });

    test('case-sensitive matching distinguishes case', () {
      final document = JsonDocument.fromValue({'greeting': 'Hello hello'});
      final plan = planFor(
        document,
        query: 'hello',
        replacement: 'hi',
        options: const JsonSearchOptions(caseSensitive: true),
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(plan.replacedCount, 1);
      expect(_singleValueEdit(plan).value, 'Hello hi');
    });

    test('whole-word matching uses Unicode-aware boundaries', () {
      final document = JsonDocument.fromValue({
        'v': 'cat concatenate cat',
        'u': 'über übers',
        'j': '日本 日本語',
      });
      final plan = planFor(
        document,
        query: 'cat',
        replacement: 'dog',
        options: const JsonSearchOptions(wholeWord: true),
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(plan.replacedCount, 2);
      expect(_singleValueEdit(plan).value, 'dog concatenate dog');

      final umlaut = planFor(
        document,
        query: 'über',
        replacement: 'x',
        options: const JsonSearchOptions(wholeWord: true),
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(umlaut.replacedCount, 1);
      expect(_singleValueEdit(umlaut).value, 'x übers');

      final cjk = planFor(
        document,
        query: '日本',
        replacement: 'x',
        options: const JsonSearchOptions(wholeWord: true),
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(cjk.replacedCount, 1);
      expect(_singleValueEdit(cjk).value, 'x 日本語');
    });

    test('regex replacement expands capture references', () {
      final document = JsonDocument.fromValue({
        'email': 'john@example.com',
        'digits': 'a1b22',
      });
      final named = planFor(
        document,
        query: r'(\w+)@(\w+)',
        replacement: r'$2 at $1',
        options: const JsonSearchOptions(regex: true),
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(_singleValueEdit(named).value, 'example at john.com');

      final whole = planFor(
        document,
        query: r'\d+',
        replacement: r'[$&]',
        options: const JsonSearchOptions(regex: true),
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(_singleValueEdit(whole).value, 'a[1]b[22]');

      final dollar = planFor(
        document,
        query: r'\d+',
        replacement: r'$$',
        options: const JsonSearchOptions(regex: true),
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(_singleValueEdit(dollar).value, r'a$b$');
    });

    test('literal mode treats replacement text literally', () {
      final document = JsonDocument.fromValue({'v': 'x'});
      final plan = planFor(
        document,
        query: 'x',
        replacement: r'$&$$',
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(_singleValueEdit(plan).value, r'$&$$');
    });

    test('scopes select keys, values, or both', () {
      final document = JsonDocument.fromValue({'foo': 'foo'});
      final keys = planFor(
        document,
        query: 'foo',
        replacement: 'bar',
        scope: JsonTreeReplaceScope.keys,
      );
      expect(keys.edits, hasLength(1));
      expect(keys.edits.single, isA<JsonRenameKeyEdit>());
      expect((keys.edits.single as JsonRenameKeyEdit).newKey, 'bar');

      final values = planFor(
        document,
        query: 'foo',
        replacement: 'bar',
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(values.edits, hasLength(1));
      expect(values.edits.single, isA<JsonSetValueEdit>());

      final all = planFor(document, query: 'foo', replacement: 'bar');
      expect(all.edits, hasLength(2));
      expect(all.replacedCount, 2);
      expect(all.affectedNodeCount, 1);

      final applied = document.applyEdits(all.edits);
      expect(applied.applied, isTrue);
      expect(applied.document.encode(), '{"bar":"bar"}');
    });

    test('non-string primitives coerce only to the same JSON kind', () {
      final document = JsonDocument.fromValue({'n': 100, 'b': true, 'z': null});
      final number = planFor(
        document,
        query: '1',
        replacement: '2',
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(_singleValueEdit(number).value, 200);

      final boolean = planFor(
        document,
        query: 'true',
        replacement: 'false',
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(_singleValueEdit(boolean).value, false);

      final nullNoOp = planFor(
        document,
        query: 'null',
        replacement: 'null',
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(nullNoOp.edits, isEmpty);
      expect(nullNoOp.skippedCount, 0);

      final invalidNumber = planFor(
        JsonDocument.fromValue({'n': 123}),
        query: '1',
        replacement: 'abc',
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(invalidNumber.edits, isEmpty);
      expect(invalidNumber.skippedCount, 1);

      final invalidBoolean = planFor(
        JsonDocument.fromValue({'b': true}),
        query: 'true',
        replacement: 'yes',
        scope: JsonTreeReplaceScope.valuesOnly,
      );
      expect(invalidBoolean.edits, isEmpty);
      expect(invalidBoolean.skippedCount, 1);
    });

    test('never rewrites collections, array indices, brackets, or circular '
        'references', () {
      final document = JsonDocument.fromValue({
        'list': [1, 2],
      });
      expect(
        planFor(
          document,
          query: 'list',
          replacement: 'x',
          scope: JsonTreeReplaceScope.valuesOnly,
        ).edits,
        isEmpty,
      );
      expect(
        planFor(
          document,
          query: '0',
          replacement: '9',
          scope: JsonTreeReplaceScope.valuesOnly,
        ).edits,
        isEmpty,
      );
      expect(planFor(document, query: ']', replacement: 'x').edits, isEmpty);

      final cyclic = <Object?>[];
      cyclic.add(cyclic);
      final circular = JsonDocument.fromValue(cyclic);
      expect(
        planFor(
          circular,
          query: 'Circular',
          replacement: 'x',
          scope: JsonTreeReplaceScope.valuesOnly,
        ).edits,
        isEmpty,
      );
    });

    test('empty or invalid patterns produce no edits', () {
      final document = JsonDocument.fromValue({'a': 1});
      expect(planFor(document, query: '', replacement: 'x').edits, isEmpty);
      final invalid = planFor(
        document,
        query: '[',
        replacement: 'x',
        options: const JsonSearchOptions(regex: true),
      );
      expect(invalid.edits, isEmpty);
    });

    test('maximum regex pattern length is enforced', () {
      final document = JsonDocument.fromValue({'a': 'abc'});
      final plan = planFor(
        document,
        query: 'a' * 20,
        replacement: 'x',
        options: const JsonSearchOptions(regex: true, maxPatternLength: 10),
      );
      expect(plan.edits, isEmpty);
    });
  });

  group('core key conflicts', () {
    test('CMD-04 a rename colliding with an existing sibling is skipped', () {
      final document = JsonDocument.fromValue({'ab': 1, 'a': 2});
      final plan = planFor(
        document,
        query: 'b',
        replacement: '',
        scope: JsonTreeReplaceScope.keys,
      );
      expect(plan.edits, isEmpty);
      expect(plan.skippedCount, 1);
    });

    test('two renames producing the same key keep the first only', () {
      final document = JsonDocument.fromValue({'a1': 1, 'a2': 2});
      final plan = planFor(
        document,
        query: r'a\d',
        replacement: 'x',
        options: const JsonSearchOptions(regex: true),
        scope: JsonTreeReplaceScope.keys,
      );
      expect(plan.edits, hasLength(1));
      expect(plan.edits.single, isA<JsonRenameKeyEdit>());
      expect((plan.edits.single as JsonRenameKeyEdit).newKey, 'x');
      expect(plan.skippedCount, 1);
    });

    test('empty resulting keys are rejected', () {
      final document = JsonDocument.fromValue({'a': 1});
      final plan = planFor(
        document,
        query: 'a',
        replacement: '',
        scope: JsonTreeReplaceScope.keys,
      );
      expect(plan.edits, isEmpty);
      expect(plan.skippedCount, 1);
    });

    test('canReplace vetoes candidates and reports permission denials', () {
      final document = JsonDocument.fromValue({'a': 'a'});
      final plan = buildReplacementEdits(
        document: document,
        query: 'a',
        replacement: 'b',
        options: JsonSearchOptions.defaults,
        canReplace: (node, isKey) => !isKey,
      );
      expect(plan.edits, hasLength(1));
      expect(plan.edits.single, isA<JsonSetValueEdit>());
      expect(plan.deniedCount, 1);
      expect(plan.skippedCount, 0);
    });
  });

  group('controller replace', () {
    testWidgets('CMD-04 replaceAll is one undo step and preserves the query', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({'a': 'foo', 'b': 'foo'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await _mountTreeSession(tester, document, controller);
      controller.search('foo');

      final result = controller.replaceAll('bar');
      expect(result.succeeded, isTrue);
      expect(result.failure, isNull);
      expect(result.count, 2);
      expect(result.replaceResult?.replacedCount, 2);
      expect(result.replaceResult?.affectedNodeCount, 2);
      expect(result.replaceResult?.skippedCount, 0);
      expect(result.editResult?.applied, isTrue);
      expect(document.encode(), '{"a":"bar","b":"bar"}');
      expect(controller.searchQuery, 'foo');
      expect(controller.visibleMatchCount, 0);
      expect(document.undoCount, 1);

      expect(document.undo(), isTrue);
      expect(document.encode(), '{"a":"foo","b":"foo"}');
      expect(controller.searchQuery, 'foo');
      expect(controller.visibleMatchCount, 2);

      expect(document.redo(), isTrue);
      expect(document.encode(), '{"a":"bar","b":"bar"}');
    });

    testWidgets('replaceCurrent advances to the next remaining match', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue(['aaa', 'aaa', 'aaa']);
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await _mountTreeSession(tester, document, controller);
      controller.search('aaa');
      expect(controller.visibleMatchCount, 3);
      expect(controller.currentMatchIndex, 0);

      final first = controller.replaceCurrent('bbb');
      expect(first.succeeded, isTrue);
      expect(first.count, 1);
      expect(controller.visibleMatchCount, 2);
      expect(controller.currentMatchIndex, 0);
      expect(document.undoCount, 1);

      expect(controller.replaceCurrent('bbb').count, 1);
      expect(controller.replaceCurrent('bbb').count, 1);
      expect(controller.visibleMatchCount, 0);
      expect(document.encode(), '["bbb","bbb","bbb"]');
    });

    testWidgets('replaceCurrent batches a matching key and value on one node', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'foo': 'foo'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await _mountTreeSession(tester, document, controller);
      controller.search('foo');

      final result = controller.replaceCurrent('bar');
      expect(result.succeeded, isTrue);
      expect(result.count, 2);
      expect(result.replaceResult?.affectedNodeCount, 1);
      expect(document.encode(), '{"bar":"bar"}');
      expect(document.undoCount, 1);
    });

    test('canReplaceCurrent and hasReplaceableMatches track the query', () {
      final document = JsonDocumentController()..loadValue({'x': 'y'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      expect(controller.hasReplaceableMatches(), isFalse);

      controller.search('x');
      expect(controller.canReplaceCurrent(replacement: 'z'), isTrue);
      expect(controller.hasReplaceableMatches(replacement: 'z'), isTrue);
      // Renaming a key to the empty string is invalid.
      expect(controller.canReplaceCurrent(replacement: ''), isFalse);
      expect(controller.hasReplaceableMatches(replacement: ''), isFalse);

      controller.clearSearch();
      expect(controller.hasReplaceableMatches(), isFalse);
    });

    testWidgets('validator rejection applies nothing and preserves edit', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await _mountTreeSession(tester, document, controller);
      controller.search('x');

      final rejected = controller.replaceAll(
        'y',
        validator: (document, edit) =>
            const JsonEditValidationResult.invalid('Blocked'),
      );
      expect(rejected.succeeded, isFalse);
      expect(rejected.failure, JsonTreeEditFailure.rejected);
      expect(rejected.count, 0);
      expect(rejected.editResult?.applied, isFalse);
      expect(rejected.editResult?.validation.message, 'Blocked');
      expect(rejected.replaceResult?.replacedCount, 0);
      expect(rejected.replaceResult?.skippedCount, 1);
      expect(document.encode(), '{"a":"x"}');
      expect(document.undoCount, 0);
    });

    testWidgets('canReplace veto rejects the batch atomically', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await _mountTreeSession(tester, document, controller);
      controller.search('x');

      final result = controller.replaceAll(
        'y',
        canReplace: (node, isKey) => false,
      );
      expect(result.succeeded, isFalse);
      expect(result.failure, JsonTreeEditFailure.permissionRestricted);
      expect(result.replaceResult?.deniedCount, 1);
      expect(document.encode(), '{"a":"x"}');
      expect(document.undoCount, 0);
    });

    testWidgets('replace commands fail notMounted and readOnly', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final unmounted = JsonTreeSession(document: document);
      addTearDown(() {
        unmounted.dispose();
        document.dispose();
      });
      unmounted.search('x');
      expect(
        unmounted.replaceCurrent('y').failure,
        JsonTreeEditFailure.notMounted,
      );
      expect(unmounted.replaceAll('y').failure, JsonTreeEditFailure.notMounted);
      expect(document.encode(), '{"a":"x"}');

      final readOnly = JsonTreeSession(document: document);
      addTearDown(readOnly.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: document,
            session: readOnly,
            readOnly: true,
            showToolbar: false,
            showSearchBar: false,
            showSelectionBar: false,
            showStatusBar: false,
          ),
        ),
      );
      await tester.pump();
      readOnly.search('x');
      expect(readOnly.replaceAll('y').failure, JsonTreeEditFailure.readOnly);
      expect(document.encode(), '{"a":"x"}');
      expect(tester.takeException(), isNull);
    });
  });

  group('search bar widget', () {
    testWidgets('chevron reveals and hides the replace row', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showSearchBar: true,
            initiallySearchVisible: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Toggle replace'), findsOneWidget);
      expect(_replaceField, findsNothing);

      await _openReplace(tester);
      expect(_replaceField, findsOneWidget);

      await tester.tap(find.byTooltip('Toggle replace'));
      await tester.pumpAndSettle();
      expect(_replaceField, findsNothing);
    });

    testWidgets('readOnly hides replace controls and ignores the shortcut', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            showSearchBar: true,
            initiallySearchVisible: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Toggle replace'), findsNothing);
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();
      await _sendCtrl(tester, LogicalKeyboardKey.keyH);
      expect(_replaceField, findsNothing);
    });

    testWidgets('Ctrl+H opens replace expanded and focuses the field', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
          platform: TargetPlatform.linux,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      await _sendCtrl(tester, LogicalKeyboardKey.keyH);
      expect(_replaceField, findsOneWidget);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: _replaceField,
                matching: find.byType(EditableText),
              ),
            )
            .focusNode
            .hasFocus,
        isTrue,
      );
    });

    testWidgets('Ctrl+H from the search field opens replace without clearing '
        'the query', (tester) async {
      final document = JsonDocumentController()..loadValue({'needle': 1});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showSearchBar: true,
            initiallySearchVisible: true,
          ),
          platform: TargetPlatform.linux,
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(_searchField, 'needle');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();

      await _sendCtrl(tester, LogicalKeyboardKey.keyH);
      expect(_replaceField, findsOneWidget);
      expect(tester.widget<TextField>(_searchField).controller!.text, 'needle');
    });

    testWidgets('Cmd+Option+F opens replace expanded on Apple platforms', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
          ),
          platform: TargetPlatform.macOS,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      await _sendCtrl(tester, LogicalKeyboardKey.keyF, meta: true, alt: true);
      expect(_replaceField, findsOneWidget);
    });

    testWidgets('the shortcut is ignored when enableSearchShortcut is false', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            enableSearchShortcut: false,
          ),
          platform: TargetPlatform.linux,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a :'));
      await tester.pumpAndSettle();

      await _sendCtrl(tester, LogicalKeyboardKey.keyH);
      expect(find.byType(JsonTreeSearchBar), findsNothing);
    });

    testWidgets('Replace and Replace All apply edits and announce counts', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({'a': 'x', 'b': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showSearchBar: true,
            initiallySearchVisible: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _search(tester, 'x');
      await _openReplace(tester);

      await tester.enterText(_replaceField, 'y');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Replace'));
      await tester.pumpAndSettle();
      expect(find.text('Replaced 1'), findsOneWidget);
      expect(document.encode(), contains('"y"'));

      await tester.tap(find.text('Replace all'));
      await tester.pumpAndSettle();
      expect(find.text('Replaced 1'), findsOneWidget);
      expect(document.encode(), '{"a":"y","b":"y"}');
    });

    testWidgets('scope toggle limits Replace All to keys', (tester) async {
      final document = JsonDocumentController()..loadValue({'x': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showSearchBar: true,
            initiallySearchVisible: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _search(tester, 'x');
      await _openReplace(tester);

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keys'));
      await tester.pumpAndSettle();
      await tester.enterText(_replaceField, 'y');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace all'));
      await tester.pumpAndSettle();

      final child = controller.document
          .childrenOf(controller.document.root!)
          .single;
      expect(child.key, 'y');
      expect(child.value, 'x');
    });

    testWidgets('canEdit disables the replace actions', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showSearchBar: true,
            initiallySearchVisible: true,
            canEdit: (node, action) =>
                action != JsonEditAction.editKey &&
                action != JsonEditAction.editValue,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _search(tester, 'x');
      await _openReplace(tester);
      await tester.enterText(_replaceField, 'y');
      await tester.pumpAndSettle();

      final replace = tester.widget<TextButton>(
        find.ancestor(
          of: find.text('Replace'),
          matching: find.byType(TextButton),
        ),
      );
      final replaceAll = tester.widget<TextButton>(
        find.ancestor(
          of: find.text('Replace all'),
          matching: find.byType(TextButton),
        ),
      );
      expect(replace.onPressed, isNull);
      expect(replaceAll.onPressed, isNull);
    });

    testWidgets('Enter replaces only the current match', (tester) async {
      final document = JsonDocumentController()
        ..loadValue({'a': 'x', 'b': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showSearchBar: true,
            initiallySearchVisible: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _search(tester, 'x');
      await _openReplace(tester);
      await tester.enterText(_replaceField, 'y');
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final values = controller.document.nodes
          .where((node) => node.kind == JsonNodeKind.string)
          .map((node) => node.value)
          .toList();
      expect(values, ['y', 'x']);
      expect(document.undoCount, 1);
    });

    testWidgets('Enter replaces and Escape clears then collapses', (
      tester,
    ) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showSearchBar: true,
            initiallySearchVisible: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _search(tester, 'x');
      await _openReplace(tester);
      await tester.enterText(_replaceField, 'y');
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(document.encode(), '{"a":"y"}');

      await tester.enterText(_replaceField, 'z');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_replaceField, findsOneWidget);
      expect(tester.widget<TextField>(_replaceField).controller!.text, '');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_replaceField, findsNothing);
    });

    testWidgets('renders without overflow on wide, narrow, and RTL layouts', (
      tester,
    ) async {
      final document = JsonDocumentController()
        ..loadValue({
          'a': 'x',
          'b': [1, 2],
        });
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      for (final direction in TextDirection.values) {
        for (final width in [320.0, 500.0, 900.0]) {
          await tester.pumpWidget(
            _wrap(
              JsonTree.controlled(
                key: ValueKey('tree-$direction-$width'),
                document: controller.documentController,
                session: controller,
                readOnly: false,
                showSearchBar: true,
                initiallySearchVisible: true,
              ),
              direction: direction,
              width: width,
            ),
          );
          await tester.pumpAndSettle();
          await _search(tester, 'x');
          await _openReplace(tester);
          expect(_replaceField, findsOneWidget);
          expect(find.text('All'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('replace status is exposed as a live region', (tester) async {
      final document = JsonDocumentController()..loadValue({'a': 'x'});
      final controller = JsonTreeSession(document: document);
      addTearDown(() {
        controller.dispose();
        document.dispose();
      });
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            document: controller.documentController,
            session: controller,
            readOnly: false,
            showSearchBar: true,
            initiallySearchVisible: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _search(tester, 'x');
      await _openReplace(tester);
      await tester.enterText(_replaceField, 'y');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Replace'));
      await tester.pumpAndSettle();

      final liveRegions = tester
          .widgetList<Semantics>(find.byType(Semantics))
          .where((widget) => widget.properties.liveRegion == true)
          .toList();
      expect(liveRegions, isNotEmpty);
      expect(find.text('Replaced 1'), findsOneWidget);
      semantics.dispose();
    });
  });
}

/// Builds a replacement plan for [document] with the default options.
JsonTreeReplacementPlan planFor(
  JsonDocument document, {
  required String query,
  required String replacement,
  JsonSearchOptions options = JsonSearchOptions.defaults,
  JsonTreeReplaceScope scope = JsonTreeReplaceScope.all,
  bool Function(JsonNode node, bool isKey)? canReplace,
}) => buildReplacementEdits(
  document: document,
  query: query,
  replacement: replacement,
  options: options,
  scope: scope,
  canReplace: canReplace,
);
