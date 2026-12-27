import 'package:flutter/rendering.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/theme/color_contrast.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_status_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _source = '''
{
  "id": 7,
  "paid": true,
  "placedAt": "2026-12-07T09:30:00Z",
  "color": "#6750A4",
  "wait": "PT1H30M",
  "ref": "#/customer/name",
  "customer": {"name": "Jordan Lee", "tier": null},
  "items": [
    {"sku": "KB-104", "qty": 1, "price": 129.5},
    {"sku": "MS-220", "qty": 2, "price": 39.9}
  ]
}''';

/// Shows [child] on a screen of [size].
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required Size size,
  double textScale = 1,
  TargetPlatform platform = TargetPlatform.android,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: platform),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

(JsonDocumentController, JsonEditorController) _editor(JsonEditorMode mode) {
  final document = JsonDocumentController()..load(_source);
  final editor = JsonEditorController(document: document, initialMode: mode);
  addTearDown(() {
    editor.dispose();
    document.dispose();
  });
  return (document, editor);
}

JsonEditor _view(JsonEditorController editor, {bool readOnly = false}) =>
    JsonEditor.controlled(
      controller: editor,
      readOnly: readOnly,
      initiallySearchVisible: true,
      treeOptions: const JsonTreeOptions(enableSelection: true),
      tableOptions: const JsonTableOptions(enableSelection: true),
      onSave: readOnly ? null : (_) {},
    );

/// Buttons smaller than a finger, by name, apart from ones that reach the
/// edge of the screen, where a part of them can be cut off.
List<String> _smallTargets(WidgetTester tester) {
  final small = <String>[];
  final screen = tester.view.physicalSize;
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    var rect = node.rect;
    for (SemanticsNode? n = node; n != null; n = n.parent) {
      if (n.transform case final transform?) {
        rect = MatrixUtils.transformRect(transform, rect);
      }
    }
    if (data.hasAction(SemanticsAction.tap) &&
        !data.flagsCollection.isTextField &&
        !data.flagsCollection.isHidden &&
        rect.left > 0.5 &&
        rect.right < screen.width - 0.5 &&
        (rect.width < 39.9 || rect.height < 47.9)) {
      small.add('${data.label} ${rect.size}');
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return small;
}

Finder _button(String tooltip) => find.byTooltip(tooltip);

void main() {
  group('On touch', () {
    for (final mode in JsonEditorMode.values) {
      testWidgets('${mode.name} buttons fit a finger and have names', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final (document, editor) = _editor(mode);
        await _pump(tester, _view(editor), size: const Size(412, 915));
        // Rows of Tree are as wide as the screen, and the gutter of Code is as
        // dense as its text.
        bool isChrome(String target) =>
            !target.startsWith(RegExp('depth|object|close|Collapse subtree')) &&
            // Sits in the search field, which is lower.
            !target.startsWith('Clear search');

        expect(_smallTargets(tester).where(isChrome), isEmpty);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        editor.activeSession.search('a');
        document.setValue(document.document.nodeAtPath(['id'])!.id, 8);
        await tester.pumpAndSettle();
        expect(_smallTargets(tester).where(isChrome), isEmpty);

        if (mode == JsonEditorMode.code) return semantics.dispose();
        if (mode == JsonEditorMode.table) editor.tableSession.selectAll();
        if (mode == JsonEditorMode.tree) editor.treeSession.selectAll();
        await tester.pumpAndSettle();
        expect(_smallTargets(tester).where(isChrome), isEmpty);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      });
    }

    testWidgets('the icon of a value has room for a finger', (tester) async {
      final (_, editor) = _editor(JsonEditorMode.tree);
      await _pump(tester, _view(editor), size: const Size(412, 915));
      final icon = tester.getRect(find.byIcon(Icons.timer_outlined));
      await tester.tapAt(icon.center.translate(-14, 16));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jsonDurationPicker')), findsOneWidget);
    });

    testWidgets('a low pane shows rows in place of the status bar', (
      tester,
    ) async {
      for (final mode in JsonEditorMode.values) {
        final (_, editor) = _editor(mode);
        Widget view(double height) => Align(
          alignment: Alignment.topCenter,
          child: SizedBox(height: height, child: _view(editor)),
        );
        await _pump(tester, view(190), size: const Size(844, 390));
        expect(find.byType(JsonEditorStatusBar), findsNothing);
        await _pump(tester, view(390), size: const Size(844, 390));
        expect(find.byType(JsonEditorStatusBar), findsOneWidget);
        // A pointer needs less room.
        await _pump(
          tester,
          view(190),
          size: const Size(844, 390),
          platform: TargetPlatform.linux,
        );
        expect(find.byType(JsonEditorStatusBar), findsOneWidget);
      }
    });
  });

  group('The selection bar', () {
    for (final mode in [JsonEditorMode.tree, JsonEditorMode.table]) {
      for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (360.0, 1.3)]) {
        testWidgets('of ${mode.name} always ends the selection: '
            '$width wide, text x$scale', (tester) async {
          final (document, editor) = _editor(mode);
          await _pump(
            tester,
            _view(editor),
            size: Size(width, 640),
            textScale: scale,
          );
          if (mode == JsonEditorMode.table) {
            editor.tableSession.selectAll();
          } else {
            editor.treeSession.setSelected(
              document.document.nodeAtPath(['paid'])!,
              true,
            );
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final close = tester.getRect(_button('Clear selection'));
          expect(close.right, lessThanOrEqualTo(width));
          expect(_button('Remove'), findsOneWidget);
          await tester.tap(_button('Clear selection'));
          await tester.pumpAndSettle();
          expect(_button('Clear selection'), findsNothing);
        });
      }
    }

    testWidgets('moves actions to a menu when it is narrow', (tester) async {
      final (document, editor) = _editor(JsonEditorMode.tree);
      await _pump(tester, _view(editor), size: const Size(300, 640));
      editor.treeSession.setSelected(
        document.document.nodeAtPath(['paid'])!,
        true,
      );
      await tester.pumpAndSettle();
      expect(_button('Duplicate'), findsNothing);
      final count = document.document.root!.childCount;
      await tester.tap(_button('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Duplicate'));
      await tester.pumpAndSettle();
      expect(document.document.root!.childCount, count + 1);
    });
  });

  group('Large text', () {
    for (final mode in JsonEditorMode.values) {
      testWidgets('fits ${mode.name} on a small phone', (tester) async {
        final (_, editor) = _editor(mode);
        await _pump(
          tester,
          _view(editor),
          size: const Size(320, 568),
          textScale: 2,
        );
        editor.activeSession.search('a');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('scales the icon of a value once', (tester) async {
      final (_, editor) = _editor(JsonEditorMode.tree);
      Future<double> height(double scale) async {
        await _pump(
          tester,
          _view(editor),
          size: const Size(900, 900),
          textScale: scale,
        );
        return tester.getRect(find.byIcon(Icons.timer_outlined)).height;
      }

      final normal = await height(1);
      expect(await height(2), closeTo(normal * 2, 0.5));
    });

    testWidgets('fits the windows that pick a value', (tester) async {
      for (final icon in [
        Icons.timer_outlined,
        Icons.event_rounded,
        Icons.link_rounded,
      ]) {
        final (_, editor) = _editor(JsonEditorMode.tree);
        await _pump(
          tester,
          _view(editor),
          // Wide enough to show the icons; the windows are narrow anyway.
          size: const Size(520, 740),
          textScale: 2,
        );
        await tester.tap(find.byIcon(icon).first);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  test('values stay readable on plain and selected rows', () {
    for (final seed in [
      Colors.indigo,
      Colors.teal,
      Colors.orange,
      Colors.pink,
      Colors.grey,
    ]) {
      for (final brightness in Brightness.values) {
        final scheme = ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
        );
        final palette = JsonEditorPalette.fromColorScheme(scheme);
        final selected = Color.alphaBlend(
          palette.selectionFill,
          scheme.surface,
        );
        for (final color in [
          palette.key,
          palette.string,
          palette.number,
          palette.boolean,
          palette.nullValue,
          palette.bracket,
        ]) {
          for (final on in [scheme.surface, selected]) {
            expect(
              contrastRatio(color, on),
              greaterThanOrEqualTo(4.5),
              reason: '$color on $on, $brightness',
            );
          }
        }
      }
    }
  });
}
