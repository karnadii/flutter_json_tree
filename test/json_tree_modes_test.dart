// ignore_for_file: prefer_const_constructors
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 900, height: 700, child: child)),
  ),
);

Future<void> _useTallSurface(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'table applies custom value display and double-click toggles booleans',
    (tester) async {
      final controller = JsonTreeController()
        ..load([
          {'color': '#ff0000', 'active': false},
        ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            controller: controller,
            viewMode: JsonTreeViewMode.table,
            readOnly: false,
            valueBuilder: (context, details) => JsonTreeValueDisplay(
              leading: WidgetSpan(
                child: Icon(
                  details.node.kind == JsonNodeKind.boolean
                      ? Icons.check_box_outline_blank
                      : Icons.circle,
                  key: ValueKey('custom-${details.node.key}'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('custom-color')), findsOneWidget);
      expect(find.byKey(const ValueKey('custom-active')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('custom-active')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const ValueKey('custom-active')));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath([0, 'active'])!.value, true);
      expect(controller.undoCount, 1);
      expect(controller.undo(), isTrue);
      expect(controller.document.nodeAtPath([0, 'active'])!.value, false);
    },
  );
  testWidgets(
    'mode controls use the tree palette inside a different app theme',
    (tester) async {
      const background = Color(0xFF101820);
      const foreground = Color(0xFFEAF2FA);
      const accent = Color(0xFF35D6A0);
      final style = JsonTreeStyle.defaults.copyWith(
        palette: JsonTreePalette.defaults.copyWith(
          background: background,
          foreground: foreground,
          focusRing: accent,
        ),
      );
      final controller = JsonTreeController()
        ..load([
          {'name': 'Ada'},
        ]);
      addTearDown(controller.dispose);
      for (final mode in [
        JsonTreeViewMode.code,
        JsonTreeViewMode.table,
        JsonTreeViewMode.tree,
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: JsonTree.controlled(
                controller: controller,
                style: style,
                readOnly: false,
                viewMode: mode,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final descendant = mode == JsonTreeViewMode.code
            ? find.byKey(const ValueKey('jsonTreeCodeViewField'))
            : mode == JsonTreeViewMode.table
            ? find.text('Ada')
            : find.byType(RichText).first;
        final theme = Theme.of(tester.element(descendant));
        expect(theme.colorScheme.surface, background);
        expect(theme.colorScheme.onSurface, foreground);
        expect(theme.colorScheme.primary, accent);
        expect(theme.textSelectionTheme.cursorColor, accent);
      }
    },
  );
  group('JsonTreeModeToggle', () {
    testWidgets('reports tapped mode', (tester) async {
      JsonTreeViewMode? changed;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) => JsonTreeModeToggle(
              viewMode: JsonTreeViewMode.tree,
              onChanged: (mode) => changed = mode,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Code'));
      expect(changed, JsonTreeViewMode.code);
      await tester.tap(find.text('Table'));
      expect(changed, JsonTreeViewMode.table);
    });
  });

  group('JsonTree viewMode integration', () {
    testWidgets('code mode swaps the tree for the code view', (tester) async {
      await _useTallSurface(tester);
      await tester.pumpWidget(
        _wrap(JsonTree(data: {'name': 'Ada'}, viewMode: JsonTreeViewMode.code)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeCodeView), findsOneWidget);
      expect(find.byType(JsonTreeTableView), findsNothing);
    });

    testWidgets('table mode swaps in the table view', (tester) async {
      await _useTallSurface(tester);
      await tester.pumpWidget(
        _wrap(
          JsonTree(
            data: [
              {'id': 1},
            ],
            viewMode: JsonTreeViewMode.table,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(JsonTreeTableView), findsOneWidget);
      expect(find.text('id'), findsWidgets);
    });
  });

  testWidgets('compact controls fit narrow RTL panes with large text', (
    tester,
  ) async {
    final controller = JsonTreeController()
      ..load([
        {'count': 27},
      ]);
    addTearDown(controller.dispose);
    var mode = JsonTreeViewMode.code;
    await tester.pumpWidget(
      _wrap(
        Center(
          child: SizedBox(
            width: 240,
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: StatefulBuilder(
                  builder: (context, update) => Column(
                    children: [
                      JsonTreeModeToggle(
                        viewMode: mode,
                        onChanged: (next) => update(() => mode = next),
                      ),
                      Expanded(
                        child: JsonTree.controlled(
                          controller: controller,
                          viewMode: mode,
                          readOnly: false,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Code mode opens straight into its editor in the narrow RTL pane.
    expect(find.byKey(const ValueKey('jsonTreeCodeViewField')), findsOneWidget);
    await tester.enterText(find.byType(TextField), '[{"count":28}]');
    await tester.tap(find.byTooltip('Apply'));
    await tester.pumpAndSettle();
    expect(controller.document.nodeAtPath([0, 'count'])!.value, 28);
    await tester.tap(find.byIcon(Icons.table_chart_outlined));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('#')).dx,
      greaterThan(tester.getCenter(find.text('count')).dx),
    );
    expect(
      tester.widget<ListView>(find.byType(ListView)).itemExtent,
      greaterThan(36),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'per-node permissions and row action settings propagate to modes',
    (tester) async {
      final controller = JsonTreeController()
        ..load([
          {'locked': 'private', 'open': 'editable'},
        ]);
      addTearDown(controller.dispose);
      Widget tree(JsonTreeViewMode mode) => _wrap(
        JsonTree.controlled(
          controller: controller,
          viewMode: mode,
          readOnly: false,
          showDefaultRowActions: false,
          canEdit: (node, action) => node.key == 'open',
        ),
      );
      await tester.pumpWidget(tree(JsonTreeViewMode.code));
      await tester.pumpAndSettle();
      // A per-node canEdit callback keeps code mode read-only.
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Apply'), findsNothing);
      await tester.pumpWidget(tree(JsonTreeViewMode.table));
      await tester.pumpAndSettle();
      await tester.tap(find.text('private'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byKey(const ValueKey('jsonTreeTableRowIndex')));
      await tester.pumpAndSettle();
      expect(find.text('Copy JSON'), findsNothing);
      await tester.tap(find.text('editable'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    },
  );

  testWidgets('unapplied code survives mode changes until cancelled', (
    tester,
  ) async {
    final controller = JsonTreeController()
      ..load([
        {'a': 1},
      ]);
    addTearDown(controller.dispose);
    Future<void> show(JsonTreeViewMode mode) async {
      await tester.pumpWidget(
        _wrap(
          JsonTree.controlled(
            controller: controller,
            viewMode: mode,
            readOnly: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(JsonTreeViewMode.code);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '[{"a":42}]');
    await show(JsonTreeViewMode.table);
    expect(controller.undoCount, 0);
    await show(JsonTreeViewMode.code);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '[{"a":42}]',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    // Cancel reverts the draft and stays in the editor.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '[\n    {\n        "a": 1\n    }\n]',
    );
    await show(JsonTreeViewMode.tree);
    await show(JsonTreeViewMode.code);
    // Re-entering code mode opens the editor on the reverted draft.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '[\n    {\n        "a": 1\n    }\n]',
    );
    expect(controller.document.nodeAtPath([0, 'a'])!.value, 1);
    expect(controller.undoCount, 0);
  });

  group('JsonTreeCodeView', () {
    Future<JsonTreeController> pumpCode(
      WidgetTester tester,
      Object? data, {
      bool readOnly = false,
    }) async {
      await _useTallSurface(tester);
      final controller = JsonTreeController()..load(data);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(JsonTreeCodeView(controller: controller, readOnly: readOnly)),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('renders highlighted pretty JSON', (tester) async {
      await pumpCode(tester, {
        'name': 'Ada',
        'age': 36,
        'admin': true,
        'tags': ['x'],
      }, readOnly: true);
      final text = tester
          .widgetList<Text>(find.byType(Text))
          .where((w) => w.textSpan != null)
          .map((w) => w.textSpan!.toPlainText())
          .join('\n');
      expect(text, contains('"name": "Ada"'));
      expect(text, contains('"age": 36'));
      expect(text, contains('"tags": [\n        "x"\n    ]'));
    });

    TextSpan draftSpans(WidgetTester tester) {
      final field = find.byKey(const ValueKey('jsonTreeCodeViewField'));
      final widget = tester.widget<TextField>(field);
      return widget.controller!.buildTextSpan(
        context: tester.element(field),
        style: widget.style,
        withComposing: true,
      );
    }

    testWidgets(
      'syntax colors update as the draft changes, including incomplete JSON',
      (tester) async {
        await pumpCode(tester, {'name': 'Ada'});
        await tester.pumpAndSettle();
        const source = r'{"id":-2.1e3,"ok":true,"items":[null,"a\"b"],"next":';
        await tester.enterText(find.byType(TextField), source);
        await tester.pump();
        final span = draftSpans(tester);
        expect(span.toPlainText(), source);
        final colors = {
          for (final token in span.children!.whereType<TextSpan>())
            token.text: token.style?.color,
        };
        expect(colors['"id"'], isNotNull);
        expect(colors['"id"'], isNot(colors['-2.1e3']));
        expect(colors['true'], isNotNull);
        expect(colors['null'], isNotNull);
        expect(colors['"next"'], colors['"id"']);
      },
    );

    testWidgets(
      'folds nest and leave hidden strings intact through editing and Apply',
      (tester) async {
        final controller = await pumpCode(tester, {
          'group': {
            'items': [r'"}][', 'hidden'],
          },
          'age': 12,
        });
        final group = find.byKey(const ValueKey('jsonTreeCodeFold-1'));
        final items = find.byKey(const ValueKey('jsonTreeCodeFold-2'));
        await tester.tap(items);
        await tester.pumpAndSettle();
        // The editor's folded display hides the string; the draft keeps it.
        expect(draftSpans(tester).toPlainText(), isNot(contains('hidden')));
        final editor = tester
            .widget<TextField>(find.byType(TextField))
            .controller!;
        final original = editor.text;
        expect(original, contains('hidden'));
        expect(draftSpans(tester).toPlainText(), isNot(contains('hidden')));
        await tester.tap(group);
        await tester.pumpAndSettle();
        expect(items, findsNothing);
        expect(editor.text, original);
        await tester.tap(group);
        await tester.pumpAndSettle();
        expect(items, findsOneWidget);
        expect(draftSpans(tester).toPlainText(), isNot(contains('hidden')));
        await tester.enterText(
          find.byType(TextField),
          original.replaceFirst('12', '13'),
        );
        await tester.pumpAndSettle();
        expect(draftSpans(tester).toPlainText(), isNot(contains('hidden')));
        expect(draftSpans(tester).toPlainText().length, editor.text.length);
        await tester.tap(find.text('Apply'));
        await tester.pumpAndSettle();
        expect(
          controller.document.nodeAtPath(['group', 'items', 1])!.value,
          'hidden',
        );
        expect(controller.document.nodeAtPath(['age'])!.value, 13);
        expect(controller.undoCount, 1);
      },
    );

    testWidgets('invalid JSON inside a fold expands it and reveals the error', (
      tester,
    ) async {
      await pumpCode(tester, {'a': 1});
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '[\n  oops\n]');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('jsonTreeCodeFold-0')));
      await tester.pumpAndSettle();
      expect(draftSpans(tester).toPlainText(), isNot(contains('oops')));
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(draftSpans(tester).toPlainText(), contains('oops'));
      expect(find.text('Invalid JSON (2:3)'), findsOneWidget);
    });

    testWidgets(
      'large editors color the scrolled region and keep source offsets',
      (tester) async {
        await pumpCode(tester, List.generate(1200, (i) => 'record $i'));
        await tester.pumpAndSettle();
        final field = tester.widget<TextField>(find.byType(TextField));
        final scroll = field.scrollController!;
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
        final span = draftSpans(tester);
        expect(span.toPlainText(), field.controller!.text);
        expect(
          span.children!.whereType<TextSpan>().any(
            (s) => s.text == '"record 1199"' && s.style?.color != null,
          ),
          isTrue,
        );
        expect(span.children!.length, lessThan(1200));
        expect(find.text('1202'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('applying edited text is one undoable step', (tester) async {
      final controller = await pumpCode(tester, {'name': 'Ada'});

      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeCodeViewField')),
        '{"name": "Bob", "age": 37}',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath(['name'])!.value, 'Bob');
      expect(controller.document.nodeAtPath(['age'])!.value, 37);
      expect(controller.undoCount, 1);

      expect(controller.undo(), isTrue);
      expect(controller.document.nodeAtPath(['name'])!.value, 'Ada');
    });

    testWidgets('invalid JSON reports an error and changes nothing', (
      tester,
    ) async {
      final controller = await pumpCode(tester, {'name': 'Ada'});
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeCodeViewField')),
        '{oops',
      );
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('jsonTreeCodeViewError')),
        findsOneWidget,
      );
      expect(controller.document.nodeAtPath(['name'])!.value, 'Ada');
      expect(controller.undoCount, 0);
    });

    testWidgets('format and minify reformat the draft', (tester) async {
      await pumpCode(tester, {'a': 1});
      await tester.pumpAndSettle();
      final fieldFinder = find.byKey(const ValueKey('jsonTreeCodeViewField'));

      await tester.enterText(fieldFinder, '{"a":1,"b":[1,2]}');
      await tester.tap(find.text('Format'));
      await tester.pumpAndSettle();
      var field = tester.widget<TextField>(fieldFinder);
      // Format uses code mode's default four-space indent.
      expect(
        field.controller!.text,
        '{\n    "a": 1,\n    "b": [\n        1,\n        2\n    ]\n}',
      );

      await tester.tap(find.text('Minify'));
      await tester.pumpAndSettle();
      field = tester.widget<TextField>(fieldFinder);
      expect(field.controller!.text.contains('\n'), isFalse);
    });

    testWidgets('large documents render code view without hanging', (
      tester,
    ) async {
      // Regression: one giant highlighted paragraph never finished layout.
      final controller = JsonTreeController()
        ..load([
          for (var i = 0; i < 2500; i++)
            {
              'id': i,
              'label': 'Item #$i',
              'data': {'value': i * 100, 'flag': i.isEven},
            },
        ]);
      addTearDown(controller.dispose);
      expect(controller.document.length, greaterThan(20000));
      final watch = Stopwatch()..start();
      await tester.pumpWidget(
        _wrap(JsonTreeCodeView(controller: controller, readOnly: true)),
      );
      await tester.pump();
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      expect(
        find.byKey(const ValueKey('jsonTreeCodeViewList')),
        findsOneWidget,
      );
      expect(find.textContaining('Item #0'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'invalid input selects the error and stale drafts cannot overwrite data',
      (tester) async {
        final controller = await pumpCode(tester, {'a': 1});
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        await tester.enterText(field, '{\n  bad}');
        await tester.tap(find.text('Apply'));
        await tester.pumpAndSettle();
        expect(find.text('Invalid JSON (2:3)'), findsOneWidget);
        expect(
          tester.widget<TextField>(field).controller!.selection.baseOffset,
          4,
        );
        await tester.enterText(field, '{"a":2}');
        controller.load({'a': 3});
        await tester.pumpAndSettle();
        expect(
          find.text(JsonTreeStrings.defaults.draftOutdated),
          findsOneWidget,
        );
        await tester.tap(find.text('Apply'));
        await tester.pumpAndSettle();
        expect(controller.document.nodeAtPath(['a'])!.value, 3);
      },
    );

    testWidgets('switching to read-only cancels a code edit', (tester) async {
      final controller = await pumpCode(tester, {'a': 1});
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '{"a": 9}');
      await tester.pumpWidget(
        _wrap(JsonTreeCodeView(controller: controller, readOnly: true)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Apply'), findsNothing);
      await tester.pumpWidget(
        _wrap(JsonTreeCodeView(controller: controller, readOnly: false)),
      );
      await tester.pumpAndSettle();
      // Editable again: a fresh editor on the document, draft discarded.
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 1\n}',
      );
      expect(controller.undoCount, 0);
    });

    testWidgets('read-only code view hides editing', (tester) async {
      await pumpCode(tester, {'a': 1}, readOnly: true);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Apply'), findsNothing);
      expect(find.text('Copy JSON'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('jsonTreeCodeViewList')),
        findsOneWidget,
      );
    });

    testWidgets('editable code view opens directly in the editor', (
      tester,
    ) async {
      await pumpCode(tester, {'a': 1});
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('jsonTreeCodeViewField')),
      );
      expect(field.controller!.text, '{\n    "a": 1\n}');
      expect(field.focusNode!.hasFocus, isTrue);
      expect(find.text('Format'), findsOneWidget);
      expect(find.text('Minify'), findsOneWidget);
      expect(find.text('Copy JSON'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Apply'), findsOneWidget);
      expect(find.byKey(const ValueKey('jsonTreeCodeViewList')), findsNothing);
    });

    testWidgets('cancel reverts the draft and stays in the editor', (
      tester,
    ) async {
      final controller = await pumpCode(tester, {'a': 1});
      await tester.enterText(find.byType(TextField), '{"a": 9}');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath(['a'])!.value, 1);
      expect(controller.undoCount, 0);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 1\n}',
      );
      expect(find.text('Apply'), findsOneWidget);
    });

    testWidgets('apply keeps editing the applied document', (tester) async {
      final controller = await pumpCode(tester, {'a': 1});
      await tester.enterText(find.byType(TextField), '{"a": 2}');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath(['a'])!.value, 2);
      expect(controller.undoCount, 1);
      // The draft stays open, text as typed, ready for the next edit.
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{"a": 2}',
      );
      await tester.enterText(find.byType(TextField), '{"a": 3}');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath(['a'])!.value, 3);
      expect(controller.undoCount, 2);
      // Undoing the applied edit is followed silently: the draft held no
      // unsaved changes relative to the applied document.
      expect(controller.undo(), isTrue);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 2\n}',
      );
      expect(find.text(JsonTreeStrings.defaults.draftOutdated), findsNothing);
    });

    testWidgets('untouched draft follows external document changes', (
      tester,
    ) async {
      final controller = await pumpCode(tester, {'a': 1});
      controller.load({'a': 9});
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{\n    "a": 9\n}',
      );
      expect(find.text(JsonTreeStrings.defaults.draftOutdated), findsNothing);
      expect(controller.undoCount, 0);
    });

    testWidgets('copy while editing copies the draft', (tester) async {
      String? copied;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await pumpCode(tester, {'a': 1});
      await tester.enterText(find.byType(TextField), '{"a": 2}');
      await tester.tap(find.text('Copy JSON'));
      await tester.pumpAndSettle();
      expect(copied, '{"a": 2}');
      expect(find.text('Copied'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '{"a": 2}',
      );
    });
  });

  group('JsonTreeTableView', () {
    Future<JsonTreeController> pumpTable(
      WidgetTester tester,
      Object? data, {
      bool readOnly = false,
      bool flattenNested = true,
    }) async {
      await _useTallSurface(tester);
      final controller = JsonTreeController()..load(data);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          JsonTreeTableView(
            controller: controller,
            readOnly: readOnly,
            flattenNested: flattenNested,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return controller;
    }

    Future<TestGesture> hoverRow(WidgetTester tester, Finder finder) async {
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(finder));
      await tester.pump();
      return gesture;
    }

    final records = [
      {'id': 2, 'name': 'b'},
      {'id': 1, 'name': 'a', 'extra': true},
    ];

    testWidgets('shows union columns and collection summaries', (tester) async {
      await pumpTable(tester, [
        ...records,
        {
          'id': 3,
          'meta': {'x': 1},
        },
      ]);
      expect(find.text('id'), findsOneWidget);
      expect(find.text('name'), findsOneWidget);
      expect(find.text('extra'), findsOneWidget);
      // Nested objects flatten into dotted leaf columns.
      expect(find.text('meta.x'), findsOneWidget);
      expect(find.text('meta'), findsNothing);
      expect(find.textContaining('1 property'), findsNothing);
      expect(find.text('b'), findsOneWidget);
      expect(find.text('#'), findsOneWidget);
    });

    testWidgets('flattenNested false keeps collection summaries', (
      tester,
    ) async {
      await pumpTable(tester, [
        {
          'id': 3,
          'meta': {'x': 1},
        },
      ], flattenNested: false);
      expect(find.text('meta'), findsOneWidget);
      expect(find.text('meta.x'), findsNothing);
      expect(find.textContaining('1 property'), findsOneWidget);
    });

    testWidgets('deep objects and arrays flatten into leaf columns', (
      tester,
    ) async {
      await pumpTable(tester, [
        {
          'id': 1,
          'address': {
            'city': 'X',
            'geo': {'lat': 1.5},
          },
          'tags': ['a', 'b'],
        },
      ]);
      expect(find.text('address.city'), findsOneWidget);
      expect(find.text('address.geo.lat'), findsOneWidget);
      expect(find.text('tags[0]'), findsOneWidget);
      expect(find.text('tags[1]'), findsOneWidget);
      expect(find.text('X'), findsOneWidget);
      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
    });

    testWidgets('editing a flattened leaf edits the nested node', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {
          'id': 1,
          'address': {'city': 'X'},
        },
      ]);
      await tester.tap(find.text('X'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        'Y',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        controller.document.nodeAtPath([0, 'address', 'city'])!.value,
        'Y',
      );
      expect(controller.undoCount, 1);
    });

    testWidgets('inserting a missing flattened cell creates intermediates', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {'id': 1},
        {
          'id': 2,
          'address': {'city': 'X'},
        },
      ]);
      final header = tester.getRect(find.text('address.city'));
      final insertPoint = Offset(header.center.dx, header.bottom + 18);
      await tester.tapAt(insertPoint);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        'Paris',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        controller.document.nodeAtPath([0, 'address', 'city'])!.value,
        'Paris',
      );
      expect(controller.undoCount, 1);
    });

    testWidgets('header tap sorts rows, second tap reverses', (tester) async {
      await pumpTable(tester, records);
      // Ascending by id: row with id 1 (name a) first.
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final firstNameY = tester.getCenter(find.text('a')).dy;
      final secondNameY = tester.getCenter(find.text('b')).dy;
      expect(firstNameY, lessThan(secondNameY));

      // Descending: b first.
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('b')).dy,
        lessThan(tester.getCenter(find.text('a')).dy),
      );
    });

    testWidgets('cell tap edits existing primitive values', (tester) async {
      final controller = await pumpTable(tester, records);
      // First '2' in tree order is the first row's id cell (its index cell
      // shows '1'); the second row's index cell also reads '2'.
      await tester.tap(find.text('2').first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        '42',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath([0, 'id'])!.value, 42);
      expect(controller.undoCount, 1);
    });

    testWidgets('tapping a missing cell inserts the key', (tester) async {
      final controller = await pumpTable(tester, records);
      // Extra column header x, first data row y (id=2 row has no extra).
      final extraHeader = tester.getRect(find.text('extra'));
      final insertPoint = Offset(
        extraHeader.center.dx,
        extraHeader.bottom + 18,
      );
      await tester.tapAt(insertPoint);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        'true',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(controller.document.nodeAtPath([0, 'extra'])!.value, isTrue);
    });

    testWidgets('sorting does not shift the header text', (tester) async {
      await pumpTable(tester, records);
      final before = tester.getRect(find.text('id'));
      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final afterAsc = tester.getRect(find.text('id'));
      expect(afterAsc.left, before.left);
      expect(afterAsc.width, before.width);

      await tester.tap(find.text('id'));
      await tester.pumpAndSettle();
      final afterDesc = tester.getRect(find.text('id'));
      expect(afterDesc.left, before.left);
      expect(afterDesc.width, before.width);
    });

    testWidgets('hover row actions overlay without shifting cells', (
      tester,
    ) async {
      await pumpTable(tester, records, readOnly: true);
      expect(find.byIcon(Icons.copy_rounded), findsNothing);
      final before = tester.getCenter(find.text('b'));
      await hoverRow(tester, find.text('b'));
      // Read-only rows show the tree copy bar on hover.
      expect(find.byIcon(Icons.copy_rounded), findsWidgets);
      expect(find.byIcon(Icons.link_rounded), findsWidgets);
      // The overlay never moves the underlying cell.
      expect(tester.getCenter(find.text('b')), before);
    });

    testWidgets('row more menu duplicates and removes the row', (tester) async {
      final controller = await pumpTable(tester, records);
      final gesture = await hoverRow(tester, find.text('b'));
      await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('Copy JSON'), findsOneWidget);
      expect(find.text('Duplicate'), findsOneWidget);
      await tester.tap(find.text('Duplicate'));
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 3);
      expect(controller.document.nodeAtPath([1, 'name'])!.value, 'b');

      // Re-hover the (new) second row and remove it via the menu.
      await gesture.moveTo(Offset.zero);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.text('b').first));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 2);
      expect(controller.undoCount, 2);
    });

    testWidgets('row insert action adds a row after the hovered row', (
      tester,
    ) async {
      final controller = await pumpTable(tester, records);
      await hoverRow(tester, find.text('b'));
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();

      expect(controller.document.root!.childCount, 3);
      expect(controller.document.nodeAtPath([1])!.isObject, isTrue);
      expect(controller.document.nodeAtPath([1])!.childCount, 0);
    });

    testWidgets(
      'nested table picker edits only the chosen array and supports undo',
      (tester) async {
        final controller = await pumpTable(tester, {
          'a': [
            {'key': 'first'},
          ],
          'b': [
            {'key': 'second'},
          ],
        });
        expect(find.text('first'), findsOneWidget);
        await tester.tap(find.textContaining(r'$.a'));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining(r'$.b').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('second'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '001');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(controller.document.nodeAtPath(['b', 0, 'key'])!.value, '001');
        expect(controller.document.nodeAtPath(['a', 0, 'key'])!.value, 'first');
        expect(controller.undo(), isTrue);
        await tester.pumpAndSettle();
        expect(find.text('second'), findsOneWidget);
      },
    );

    testWidgets(
      'invalid numbers and validator rejections keep the draft open',
      (tester) async {
        final controller = await pumpTable(tester, [
          {'id': 17},
        ]);
        controller.validator = (document, edit) =>
            const JsonEditValidationResult.invalid('Blocked');
        await tester.tap(find.text('17'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'NaN');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(
          find.text(JsonTreeStrings.defaults.edit.invalidNumber),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextField), '19');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.text('Blocked'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(controller.undoCount, 0);
        expect(controller.document.nodeAtPath([0, 'id'])!.value, 17);
      },
    );

    testWidgets(
      'the index opens row actions on touch and literal dots stay distinct',
      (tester) async {
        await pumpTable(tester, [
          {
            'a.b': 'flat',
            'a': {'b': 'nested'},
          },
        ]);
        expect(find.text('["a.b"]'), findsOneWidget);
        expect(find.text('a.b'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('jsonTreeTableRowIndex')));
        await tester.pumpAndSettle();
        expect(find.text('Insert after'), findsOneWidget);
        expect(find.text('Duplicate'), findsOneWidget);
      },
    );

    testWidgets('hover actions leave the entire last cell tappable', (
      tester,
    ) async {
      await pumpTable(tester, [
        {'name': 'Ada'},
      ]);
      await hoverRow(tester, find.text('Ada'));
      final start = tester.getTopLeft(find.text('Ada'));
      await tester.tapAt(start + const Offset(135, 4));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('touch users can apply or cancel without the keyboard', (
      tester,
    ) async {
      final controller = JsonTreeController()
        ..load([
          {'name': 'Ada'},
        ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          Center(
            child: SizedBox(
              width: 280,
              child: JsonTreeTableView(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final action in ['Cancel', 'Apply']) {
        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Grace');
        await tester.tap(find.byTooltip(action));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(
          controller.document.nodeAtPath([0, 'name'])!.value,
          action == 'Cancel' ? 'Ada' : 'Grace',
        );
      }
      expect(controller.undoCount, 1);
    });

    testWidgets('Tab and Shift+Tab save changes and select adjacent fields', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {'name': 'Ada', 'age': 30},
      ]);
      await tester.tap(find.text('Ada'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      expect(
        tester.widget<TextField>(field).controller!.selection.textInside('Ada'),
        'Ada',
      );
      await tester.enterText(field, 'Bob');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath([0, 'name'])!.value, 'Bob');
      expect(tester.widget<TextField>(field).controller!.text, '30');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'Bob');
      expect(controller.undoCount, 1);
    });

    testWidgets(
      'moving to another cell validates first and never discards invalid text',
      (tester) async {
        final controller = await pumpTable(tester, [
          {'name': 'Ada', 'age': 30},
        ]);
        await tester.tap(find.text('30'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'bad');
        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        expect(
          find.text(JsonTreeStrings.defaults.edit.invalidNumber),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'bad',
        );
        await tester.enterText(find.byType(TextField), '31');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ada'));
        await tester.pumpAndSettle();
        expect(controller.document.nodeAtPath([0, 'age'])!.value, 31);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Ada',
        );
      },
    );

    testWidgets('boolean choices commit one typed edit', (tester) async {
      final controller = await pumpTable(tester, [
        {'active': false},
      ]);
      await tester.tap(find.text('false'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('true'));
      await tester.pumpAndSettle();
      expect(controller.document.nodeAtPath([0, 'active'])!.value, isTrue);
      expect(controller.undoCount, 1);
    });

    testWidgets('expanding a cell retains its draft and accepts newlines', (
      tester,
    ) async {
      final controller = await pumpTable(tester, [
        {'name': 'Ada'},
      ]);
      await tester.tap(find.text('Ada'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, 'first');
      await tester.tap(find.byTooltip('Expand editor'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'first');
      expect(tester.widget<TextField>(field).maxLines, greaterThan(1));
      await tester.enterText(field, 'first\nsecond');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(
        controller.document.nodeAtPath([0, 'name'])!.value,
        'first\nsecond',
      );
    });

    testWidgets('multiline values stay editable above a mobile keyboard', (
      tester,
    ) async {
      final controller = JsonTreeController()
        ..load([
          {'notes': 'one\ntwo\nthree\nfour\nfive'},
        ]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          Center(
            child: SizedBox(
              width: 260,
              height: 158,
              child: JsonTreeTableView(controller: controller),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('one'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(controller.undoCount, 0);
    });

    testWidgets('non-array-of-objects shows unavailable message', (
      tester,
    ) async {
      await pumpTable(tester, {'a': 1});
      expect(
        find.byKey(const ValueKey('jsonTreeTableUnavailable')),
        findsOneWidget,
      );
      expect(
        find.text('Table view needs an array of objects.'),
        findsOneWidget,
      );
    });

    testWidgets('read-only table cells are not editable', (tester) async {
      await pumpTable(tester, records, readOnly: true);
      await tester.tap(find.text('2').first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('jsonTreeTableCellField')),
        findsNothing,
      );
    });
  });
}
