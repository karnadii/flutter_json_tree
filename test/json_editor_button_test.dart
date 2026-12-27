import 'package:flutter/services.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart'
    show JsonEditorMetrics, JsonEditorStyle;
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_button.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_glyphs.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_menu.dart';
import 'package:flutter_json_tree/src/widgets/chrome/json_editor_menu_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(
  Widget child, {
  double width = 800,
  TextDirection direction = TextDirection.ltr,
  TargetPlatform platform = TargetPlatform.macOS,
  double textScale = 1,
}) {
  return MaterialApp(
    theme: ThemeData(platform: platform),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        size: Size(width, 600),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Directionality(textDirection: direction, child: app!),
    ),
    home: Scaffold(
      body: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: child,
        ),
      ),
    ),
  );
}

Finder get _semanticsButton => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.button == true,
);

void main() {
  group('JsonEditorButtonSize', () {
    test('heights step xxs through xl', () {
      expect(
        [for (final s in JsonEditorButtonSize.values) s.metrics.height],
        [20, 24, 28, 32, 36, 40],
      );
    });

    testWidgets('forBar picks lg on touch, sm when narrow, else md', (
      tester,
    ) async {
      late JsonEditorButtonSize touch;
      late JsonEditorButtonSize narrow;
      late JsonEditorButtonSize wide;
      Widget probe(void Function(BuildContext) read) => Builder(
        builder: (context) {
          read(context);
          return const SizedBox();
        },
      );
      await tester.pumpWidget(
        _host(
          probe((c) => touch = JsonEditorButtonSize.forBar(c)),
          platform: TargetPlatform.android,
        ),
      );
      await tester.pumpWidget(
        _host(
          probe((c) => narrow = JsonEditorButtonSize.forBar(c)),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _host(probe((c) => wide = JsonEditorButtonSize.forBar(c))),
      );
      await tester.pumpAndSettle();
      expect(touch, JsonEditorButtonSize.lg);
      expect(narrow, JsonEditorButtonSize.sm);
      expect(wide, JsonEditorButtonSize.md);
    });
  });

  group('JsonEditorButtonSize presets', () {
    test('fromMetrics follows the JsonEditorSize presets', () {
      expect(
        JsonEditorButtonSize.fromMetrics(JsonEditorMetrics.xs),
        JsonEditorButtonSize.xs,
      );
      expect(
        JsonEditorButtonSize.fromMetrics(JsonEditorMetrics.sm),
        JsonEditorButtonSize.sm,
      );
      expect(
        JsonEditorButtonSize.fromMetrics(JsonEditorMetrics.md),
        JsonEditorButtonSize.md,
      );
      expect(
        JsonEditorButtonSize.fromMetrics(JsonEditorMetrics.lg),
        JsonEditorButtonSize.lg,
      );
      expect(
        JsonEditorButtonSize.fromMetrics(
          const JsonEditorMetrics(actionExtent: 48),
        ),
        JsonEditorButtonSize.xl,
      );
    });

    test('stepDown stops at xxs', () {
      expect(JsonEditorButtonSize.lg.stepDown(2), JsonEditorButtonSize.sm);
      expect(JsonEditorButtonSize.xs.stepDown(5), JsonEditorButtonSize.xxs);
    });

    testWidgets('an explicit style size drives the button height', (
      tester,
    ) async {
      for (final (metrics, size) in [
        (JsonEditorMetrics.xs, JsonEditorButtonSize.xs),
        (JsonEditorMetrics.sm, JsonEditorButtonSize.sm),
        (JsonEditorMetrics.md, JsonEditorButtonSize.md),
        (JsonEditorMetrics.lg, JsonEditorButtonSize.lg),
      ]) {
        await tester.pumpWidget(
          _host(
            JsonEditorIconButton(
              icon: Icons.add,
              tooltip: 'Add',
              style: JsonEditorStyle(metrics: metrics),
              onPressed: () {},
            ),
          ),
        );
        expect(
          tester.getSize(find.byType(JsonEditorButton)).height,
          size.metrics.tapExtent,
        );
      }
    });

    testWidgets('a glyph paints in place of an icon', (tester) async {
      await tester.pumpWidget(
        _host(
          JsonEditorButton(
            glyph: jsonEditorReplaceGlyph,
            label: 'Replace',
            labelMode: JsonEditorButtonLabelMode.always,
            onPressed: () {},
          ),
        ),
      );
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.text('Replace'), findsOneWidget);
    });
  });

  group('JsonEditorButton', () {
    testWidgets('labeled button has the size height and fires onPressed', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          JsonEditorButton(
            label: 'Format',
            icon: Icons.add,
            size: JsonEditorButtonSize.md,
            labelMode: JsonEditorButtonLabelMode.always,
            onPressed: () => taps++,
          ),
        ),
      );
      expect(find.text('Format'), findsOneWidget);
      expect(
        tester.getSize(find.byType(JsonEditorButton)).height,
        JsonEditorButtonSize.md.metrics.height,
      );
      await tester.tap(find.text('Format'));
      expect(taps, 1);
    });

    testWidgets('icon button is square with its tooltip as semantic name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          JsonEditorIconButton(
            icon: Icons.undo,
            tooltip: 'Undo',
            size: JsonEditorButtonSize.lg,
            onPressed: () {},
          ),
        ),
      );
      final size = tester.getSize(find.byType(JsonEditorButton));
      expect(size.width, size.height);
      // The touch size keeps its looks inside an area that fits a finger.
      expect(size.height, 48);
      expect(
        tester
            .getSize(
              find.descendant(
                of: find.byType(JsonEditorButton),
                matching: find.byType(DecoratedBox),
              ),
            )
            .height,
        36,
      );
      expect(find.bySemanticsLabel('Undo'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('auto mode collapses to an icon below collapseBelow', (
      tester,
    ) async {
      Widget button() => const JsonEditorButton(
        label: 'Copy JSON',
        icon: Icons.copy,
        size: JsonEditorButtonSize.md,
        collapseBelow: 400,
      );
      await tester.pumpWidget(_host(button(), width: 500));
      expect(find.text('Copy JSON'), findsOneWidget);
      await tester.pumpWidget(_host(button(), width: 300));
      expect(find.text('Copy JSON'), findsNothing);
      expect(find.byIcon(Icons.copy), findsOneWidget);
    });

    testWidgets('auto mode collapses when the label does not fit', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Align(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 60),
              child: const JsonEditorButton(
                label: 'A rather long label',
                icon: Icons.copy,
                size: JsonEditorButtonSize.md,
                collapseBelow: 0,
              ),
            ),
          ),
        ),
      );
      expect(find.text('A rather long label'), findsNothing);
      expect(find.byIcon(Icons.copy), findsOneWidget);
    });

    testWidgets('disabled button is dimmed', (tester) async {
      await tester.pumpWidget(
        _host(
          const JsonEditorButton(
            label: 'Go',
            icon: Icons.add,
            labelMode: JsonEditorButtonLabelMode.always,
          ),
        ),
      );
      final opacity = tester.widget<Opacity>(
        find
            .descendant(
              of: find.byType(JsonEditorButton),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(opacity.opacity, 0.5);
    });

    testWidgets('Enter and Space activate and focus shows a ring', (
      tester,
    ) async {
      var taps = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        _host(
          JsonEditorButton(
            label: 'Go',
            icon: Icons.add,
            focusNode: focus,
            labelMode: JsonEditorButtonLabelMode.always,
            onPressed: () => taps++,
          ),
        ),
      );
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(taps, 2);
      final ring = find.descendant(
        of: find.byType(JsonEditorButton),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).border != null &&
              (w.decoration as BoxDecoration).color == null,
        ),
      );
      expect(ring, findsOneWidget);
    });

    testWidgets('selected exposes toggled semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          JsonEditorButton(
            label: 'Aa',
            tooltip: 'Match case',
            selected: true,
            size: JsonEditorButtonSize.xs,
            labelMode: JsonEditorButtonLabelMode.always,
            onPressed: () {},
          ),
        ),
      );
      final data = tester.getSemantics(_semanticsButton.first);
      expect(data.label, 'Match case');
      expect(data.flagsCollection.isToggled, isNotNull);
      handle.dispose();
    });

    testWidgets('selected toggle is tinted unlike an unselected one', (
      tester,
    ) async {
      Color? fillOf(WidgetTester t) {
        final box = t.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(JsonEditorButton),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        return (box.decoration as BoxDecoration).color;
      }

      Widget button(bool selected) => JsonEditorButton(
        label: 'Aa',
        selected: selected,
        labelMode: JsonEditorButtonLabelMode.always,
        onPressed: () {},
      );
      await tester.pumpWidget(_host(button(false)));
      final off = fillOf(tester);
      await tester.pumpWidget(_host(button(true)));
      final on = fillOf(tester);
      expect(on, isNot(off));
      expect(on, isNotNull);
    });

    testWidgets('reserveLabels keep the width when the label changes', (
      tester,
    ) async {
      Widget button(String label) => JsonEditorButton(
        label: label,
        icon: Icons.copy,
        labelMode: JsonEditorButtonLabelMode.always,
        reserveLabels: const ['Copy JSON', 'Copied'],
        onPressed: () {},
      );
      await tester.pumpWidget(_host(button('Copy JSON')));
      final before = tester.getSize(find.byType(JsonEditorButton)).width;
      await tester.pumpWidget(_host(button('Copied')));
      expect(tester.getSize(find.byType(JsonEditorButton)).width, before);
    });

    testWidgets('minWidth gives glyph toggles one shared width', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Row(
            children: [
              for (final label in ['Aa', '.*'])
                JsonEditorButton(
                  label: label,
                  tooltip: label,
                  minWidth: 28,
                  size: JsonEditorButtonSize.xs,
                  labelMode: JsonEditorButtonLabelMode.always,
                  onPressed: () {},
                ),
            ],
          ),
        ),
      );
      final widths = [
        for (final e in find.byType(JsonEditorButton).evaluate())
          tester.getSize(find.byWidget(e.widget)).width,
      ];
      expect(widths[0], widths[1]);
      expect(widths[0], greaterThanOrEqualTo(28));
    });

    testWidgets('lays out in RTL and at large text scale', (tester) async {
      await tester.pumpWidget(
        _host(
          const JsonEditorButton(
            label: 'Format',
            icon: Icons.add,
            labelMode: JsonEditorButtonLabelMode.always,
          ),
          direction: TextDirection.rtl,
          textScale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Format'), findsOneWidget);
    });
  });

  group('JsonEditorMenuButton', () {
    testWidgets('opens its items and closes after choosing one', (
      tester,
    ) async {
      var chosen = '';
      await tester.pumpWidget(
        _host(
          JsonEditorMenuButton(
            label: 'Scope',
            labelMode: JsonEditorButtonLabelMode.always,
            items: [
              JsonEditorMenuItem(
                label: 'Keys',
                onInvoke: () => chosen = 'Keys',
              ),
              const JsonEditorMenuItem(label: 'Values', onInvoke: null),
            ],
          ),
        ),
      );
      expect(find.byIcon(Icons.expand_more), findsOneWidget);
      await tester.tap(find.text('Scope'));
      await tester.pumpAndSettle();
      expect(find.text('Keys'), findsOneWidget);
      await tester.tap(find.text('Keys'));
      await tester.pumpAndSettle();
      expect(chosen, 'Keys');
      expect(find.text('Keys'), findsNothing);
    });

    testWidgets('icon-only menu button has no chevron and a tooltip name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const JsonEditorMenuButton(
            icon: Icons.more_vert,
            tooltip: 'More',
            labelMode: JsonEditorButtonLabelMode.never,
            items: [JsonEditorMenuItem(label: 'One', onInvoke: null)],
          ),
        ),
      );
      expect(find.byIcon(Icons.expand_more), findsNothing);
      expect(find.bySemanticsLabel('More'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('disabled menu button does not open', (tester) async {
      await tester.pumpWidget(
        _host(
          const JsonEditorMenuButton(
            label: 'Target',
            labelMode: JsonEditorButtonLabelMode.always,
            enabled: false,
            items: [JsonEditorMenuItem(label: 'One', onInvoke: null)],
          ),
        ),
      );
      await tester.tap(find.text('Target'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('One'), findsNothing);
    });

    testWidgets('ellipsize truncates a long label to the bound', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Align(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: const JsonEditorMenuButton(
                label: r'$.some.very.long.path  ·  120 items',
                labelMode: JsonEditorButtonLabelMode.always,
                ellipsize: true,
                items: [JsonEditorMenuItem(label: 'One', onInvoke: null)],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(JsonEditorButton)).width,
        lessThanOrEqualTo(140),
      );
    });
  });
}
