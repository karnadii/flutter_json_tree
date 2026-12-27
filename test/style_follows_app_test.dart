import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/theme/color_contrast.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  ThemeData? theme,
  double width = 900,
}) async {
  tester.view.physicalSize = Size(width, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

JsonEditorStyle _resolved(WidgetTester tester, [JsonEditorStyle? style]) =>
    JsonEditorTheme.resolve(
      tester.element(find.byType(Scaffold)),
      style: style,
    );

void main() {
  const mono = JsonEditorMetrics(fontFamily: 'Mono');

  testWidgets('a style with only metrics keeps the colors of the app', (
    tester,
  ) async {
    final dark = ThemeData.dark();
    await _pump(
      tester,
      const JsonTree(
        data: {'name': 'Ada'},
        style: JsonEditorStyle(metrics: mono),
      ),
      theme: dark,
    );
    final expected = JsonEditorPalette.fromColorScheme(dark.colorScheme);
    final style = _resolved(tester, const JsonEditorStyle(metrics: mono));
    expect(style.palette, expected);
    expect(style.metrics, mono);
    expect(style.isComplete, isTrue);

    var keyColor = Colors.transparent;
    tester
        .widget<RichText>(find.textContaining('name', findRichText: true).first)
        .text
        .visitChildren((span) {
          if (span is TextSpan && (span.text ?? '').contains('name')) {
            keyColor = span.style!.color!;
          }
          return true;
        });
    expect(keyColor, expected.key);
  });

  testWidgets('a style with only colors keeps the sizes for touch', (
    tester,
  ) async {
    await _pump(tester, const SizedBox(), width: 400);
    final style = _resolved(
      tester,
      const JsonEditorStyle(palette: JsonEditorPalette.defaults),
    );
    expect(style.palette, JsonEditorPalette.defaults);
    expect(
      style.metrics,
      JsonEditorMetrics.adaptive(tester.element(find.byType(Scaffold))),
    );
    expect(style.metrics.actionExtent, 36);
  });

  testWidgets('missing parts come from the registered theme first', (
    tester,
  ) async {
    final registered = JsonEditorStyle(
      palette: JsonEditorPalette.defaults.copyWith(
        string: const Color(0xFF123456),
      ),
      selectionIndicator: JsonEditorSelectionIndicator.checkbox,
    );
    await _pump(
      tester,
      const SizedBox(),
      theme: ThemeData(extensions: [JsonEditorTheme(style: registered)]),
    );
    final style = _resolved(tester, const JsonEditorStyle(metrics: mono));
    expect(style.metrics, mono);
    expect(style.palette.string, const Color(0xFF123456));
    expect(style.selectionIndicator, JsonEditorSelectionIndicator.checkbox);
    expect(style.guides, JsonEditorGuideStyle.defaults);
    // The pane's own style wins over the registered one, part by part.
    expect(
      _resolved(
        tester,
        const JsonEditorStyle(
          selectionIndicator: JsonEditorSelectionIndicator.highlight,
        ),
      ).selectionIndicator,
      JsonEditorSelectionIndicator.highlight,
    );
  });

  test('a missing part stays missing in copies, lerp, and equality', () {
    const empty = JsonEditorStyle();
    const explicit = JsonEditorStyle(palette: JsonEditorPalette.defaults);
    expect(empty.palette, explicit.palette);
    expect(empty, isNot(explicit));
    expect(empty.copyWith(metrics: mono), const JsonEditorStyle(metrics: mono));
    expect(empty.copyWith().isComplete, isFalse);
    expect(JsonEditorStyle.lerp(empty, empty.copyWith(), 0.5), empty);
    expect(
      JsonEditorStyle.lerp(empty, explicit, 0.5),
      explicit,
      reason: 'a part set on one side is blended from the standalone default',
    );
  });

  testWidgets('Tree applies format and indent changes on their own', (
    tester,
  ) async {
    Widget tree(JsonTreeOptions options) => JsonTree(
      data: const {
        'a': [1],
      },
      options: options,
    );
    await _pump(tester, tree(const JsonTreeOptions(indentWidth: 10)));
    double left() => tester.getTopLeft(find.text(']')).dx;
    final before = left();

    await _pump(tester, tree(const JsonTreeOptions(indentWidth: 40)));
    expect(left() - before, greaterThan(20));

    await _pump(
      tester,
      tree(const JsonTreeOptions(format: JsonTreeFormat(showBrackets: false))),
    );
    expect(find.text(']'), findsNothing);
  });

  test('scheme colors tell value types apart and stay readable', () {
    for (final scheme in [
      const ColorScheme.light(),
      const ColorScheme.dark(),
      for (final brightness in Brightness.values)
        for (final seed in [Colors.indigo, Colors.teal, Colors.yellow])
          ColorScheme.fromSeed(seedColor: seed, brightness: brightness),
      // A brightness that does not match the surface.
      const ColorScheme.light().copyWith(surface: const Color(0xFF222222)),
    ]) {
      final palette = JsonEditorPalette.fromColorScheme(scheme);
      final values = [
        palette.string,
        palette.number,
        palette.boolean,
        palette.nullValue,
      ];
      expect(values.toSet(), hasLength(values.length), reason: '$scheme');
      expect(values, isNot(contains(scheme.error)));
      // Without a readable foreground, scheme colors have nowhere to go.
      final readable = contrastRatio(scheme.onSurface, scheme.surface) >= 4.5;
      for (final color in [
        palette.string,
        palette.number,
        palette.boolean,
        if (readable) ...[palette.key, palette.nullValue, palette.bracket],
      ]) {
        expect(
          contrastRatio(color, scheme.surface),
          greaterThanOrEqualTo(4.5),
          reason: '$scheme',
        );
      }
    }
    expect(
      JsonEditorPalette.fromColorScheme(
        const ColorScheme.light(),
        string: const Color(0xFFEEEEEE),
      ).string,
      const Color(0xFFEEEEEE),
      reason: 'an explicit color is kept as it is',
    );
  });

  testWidgets('the find field shows a search started from code', (
    tester,
  ) async {
    final document = JsonDocumentController()
      ..loadValue(const [
        {'name': 'Ada'},
        {'name': 'Grace'},
      ]);
    final table = JsonTableSession(document: document);
    final code = JsonCodeSession(document: document);
    addTearDown(() {
      table.dispose();
      code.dispose();
      document.dispose();
    });
    String field() => tester
        .widget<EditableText>(find.byType(EditableText).first)
        .controller
        .text;
    for (final (pane, session) in [
      (JsonTable.controlled(document: document, session: table), table),
      (JsonCode.controlled(document: document, session: code), code),
    ]) {
      await _pump(tester, pane);
      if (session is JsonTableSession) {
        session
          ..search('Grace')
          ..setSearchVisible(true);
      } else if (session is JsonCodeSession) {
        session
          ..search('Grace')
          ..setSearchVisible(true);
      }
      await tester.pumpAndSettle();
      expect(field(), 'Grace');

      // Also while the field has the focus.
      await tester.tap(find.byType(EditableText).first);
      await tester.enterText(find.byType(EditableText).first, 'A');
      await tester.pumpAndSettle();
      if (session is JsonTableSession) session.search('Ada');
      if (session is JsonCodeSession) session.search('Ada');
      await tester.pumpAndSettle();
      expect(field(), 'Ada');
    }
  });

  group('Code status bar', () {
    const code = JsonCode.source(source: '{}', readOnly: false);
    Future<void> repeatKey(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const ValueKey('jsonCodeField')),
        '{"a": 1, "a": 2}',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Duplicate key'), findsOneWidget);
    }

    testWidgets('shows every item whole while there is room', (tester) async {
      await _pump(tester, code, width: 1000);
      await repeatKey(tester);
      final status = find.byKey(const ValueKey('jsonCodeStatusBar'));
      final texts = find.descendant(of: status, matching: find.byType(Text));
      for (final element in texts.evaluate()) {
        final paragraph = tester.renderObject<RenderBox>(
          find.descendant(
            of: find.byWidget(element.widget),
            matching: find.byType(RichText),
          ),
        );
        expect(
          paragraph.size.width,
          moreOrLessEquals(paragraph.getMaxIntrinsicWidth(double.infinity)),
          reason: (element.widget as Text).data,
        );
      }
    });

    testWidgets('cuts only the longest item, in both directions', (
      tester,
    ) async {
      for (final direction in TextDirection.values) {
        await _pump(
          tester,
          Directionality(textDirection: direction, child: code),
          width: 700,
        );
        await repeatKey(tester);
        final status = find.byKey(const ValueKey('jsonCodeStatusBar'));
        double width(String text) => tester
            .getSize(find.descendant(of: status, matching: find.text(text)))
            .width;
        double natural(String text) => tester
            .renderObject<RenderBox>(
              find.descendant(
                of: find.descendant(of: status, matching: find.text(text)),
                matching: find.byType(RichText),
              ),
            )
            .getMaxIntrinsicWidth(double.infinity);
        expect(width('1 line'), natural('1 line'));
        expect(
          width('Duplicate key (Ln 1, Col 10)'),
          lessThan(natural('Duplicate key (Ln 1, Col 10)')),
        );
        final lines = tester.getCenter(find.text('1 line')).dx;
        final caret = tester.getCenter(
          find.textContaining('Ln 1, Col 1').first,
        );
        expect(
          direction == TextDirection.ltr ? caret.dx < lines : caret.dx > lines,
          isTrue,
        );
        expect(tester.takeException(), isNull);
      }
    });
  });
}
