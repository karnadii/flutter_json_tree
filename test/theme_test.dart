import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/theme/color_contrast.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('palette factories, overrides, lerp and equality', () {
    const scheme = ColorScheme.light();
    final fromScheme = JsonEditorPalette.fromColorScheme(
      scheme,
      key: const Color(0xFF123456),
    );
    expect(fromScheme.key, const Color(0xFF123456));
    expect(fromScheme.focusRing, scheme.primary);
    expect(fromScheme.selectionFill, isNotNull);

    final fromTheme = JsonEditorPalette.fromHighlightTheme({
      'string': const TextStyle(color: Color(0xFF00FF00)),
      'root': const TextStyle(backgroundColor: Color(0xFF111111)),
      'comment': const TextStyle(color: Color(0xFF888888)),
      'addition': const TextStyle(
        color: Color(0xFFFFFFFF),
        backgroundColor: Color(0xFF333333),
      ),
    });
    expect(fromTheme.string, const Color(0xFF00FF00));
    expect(fromTheme.background, const Color(0xFF111111));
    expect(fromTheme.matchFill, const Color(0xFF333333));
    expect(fromTheme.matchText, const Color(0xFFFFFFFF));

    final copy = fromScheme.copyWith(string: const Color(0xFF222222));
    expect(copy.string, const Color(0xFF222222));
    expect(copy == fromScheme, isFalse);
    expect(copy.hashCode, isNot(fromScheme.hashCode));
    expect(JsonEditorPalette.lerp(null, fromScheme, 0.5), same(fromScheme));
    expect(JsonEditorPalette.lerp(fromScheme, null, 0.5), same(fromScheme));
    expect(JsonEditorPalette.lerp(fromScheme, fromTheme, 0), fromScheme);
    expect(JsonEditorPalette.lerp(fromScheme, fromTheme, 1), fromTheme);
    final mixed = JsonEditorPalette.lerp(fromScheme, fromTheme, 0.5)!;
    expect(mixed.background, isNotNull);
    expect(mixed == mixed.copyWith(), isTrue);
  });

  test('metrics presets, adaptive, copyWith, lerp and equality', () {
    expect(JsonEditorMetrics.sm.actionExtent, 22);
    expect(JsonEditorMetrics.lg.menuItemHeight, 48);
    expect(JsonEditorMetrics.lg.verticalPadding, 8);
    expect(JsonEditorMetrics.defaults, JsonEditorMetrics.md);

    final copy = JsonEditorMetrics.sm.copyWith(fontSize: 20);
    expect(copy.fontSize, 20);
    expect(copy == JsonEditorMetrics.sm, isFalse);
    expect(copy.hashCode, isNot(JsonEditorMetrics.sm.hashCode));
    expect(JsonEditorMetrics.lerp(null, copy, 0.5), same(copy));
    expect(JsonEditorMetrics.lerp(copy, null, 0.5), same(copy));
    expect(JsonEditorMetrics.lerp(copy, JsonEditorMetrics.lg, 0), copy);
    expect(
      JsonEditorMetrics.lerp(copy, JsonEditorMetrics.lg, 1),
      JsonEditorMetrics.lg,
    );
    expect(
      JsonEditorMetrics.lerp(copy, JsonEditorMetrics.lg, 0.7),
      isNot(copy),
    );
  });

  test('guide style value semantics', () {
    const a = JsonEditorGuideStyle(
      visible: true,
      pattern: JsonEditorGuidePattern.solid,
    );
    const b = JsonEditorGuideStyle(visible: false, width: 2);
    expect(a.copyWith(width: 3).width, 3);
    expect(a == b, isFalse);
    expect(a.hashCode, isNot(b.hashCode));
    expect(JsonEditorGuideStyle.lerp(null, a, 0.5), same(a));
    expect(JsonEditorGuideStyle.lerp(a, null, 0.5), same(a));
    expect(JsonEditorGuideStyle.lerp(a, b, 0), a);
    expect(JsonEditorGuideStyle.lerp(a, b, 1), b);
    expect(JsonEditorGuideStyle.lerp(a, b, 0.5)!.visible, isFalse);
  });

  test('style composition, factories, getters, lerp and equality', () {
    const scheme = ColorScheme.dark();
    final style = JsonEditorStyle.fromColorScheme(
      scheme,
      metrics: const JsonEditorMetrics(fontSize: 16),
    );
    expect(style.metrics.fontSize, 16);
    expect(style.keyTextStyle, style.keyTextStyle);
    expect(style.stringTextStyle.fontSize, 16);
    expect(style.numberTextStyle, isNotNull);
    expect(style.booleanTextStyle, isNotNull);
    expect(style.nullTextStyle, isNotNull);
    expect(style.bracketTextStyle, isNotNull);
    expect(style.palette.focusRing, scheme.primary);
    expect(style.palette.selectionFill, isNotNull);
    expect(style.guides.visible, isTrue);
    expect(style.guides.pattern, JsonEditorGuidePattern.dashed);
    expect(JsonTreeFormat.defaults.showBrackets, isTrue);
    expect(style.icons.expanded, Icons.expand_more);
    expect(style.icons.collapsed, Icons.chevron_right);
    expect(style.expandAnimationDuration, const Duration(milliseconds: 150));

    final themed = JsonEditorStyle.fromHighlightTheme({
      'attr': const TextStyle(color: Color(0xFF123456)),
    });
    expect(themed.palette.key, const Color(0xFF123456));

    final copy = style.copyWith(
      palette: JsonEditorPalette.defaults,
      metrics: JsonEditorMetrics.lg,
      guides: const JsonEditorGuideStyle(visible: false),
      icons: const JsonEditorIcons(
        expanded: Icons.add,
        collapsed: Icons.remove,
      ),
      expandAnimationDuration: const Duration(milliseconds: 10),
    );
    expect(copy.guides.visible, isFalse);
    expect(copy.icons.expanded, Icons.add);
    expect(copy.icons.collapsed, Icons.remove);
    expect(copy.expandAnimationDuration, const Duration(milliseconds: 10));
    expect(copy == style, isFalse);
    expect(copy.hashCode, isNot(style.hashCode));

    expect(JsonEditorStyle.lerp(null, style, 0.5), same(style));
    expect(JsonEditorStyle.lerp(style, null, 0.5), same(style));
    final mixed = JsonEditorStyle.lerp(style, copy, 0.5)!;
    expect(mixed.icons.expanded, Icons.add);
    expect(mixed.expandAnimationDuration, isNotNull);
    expect(JsonEditorStyle.lerp(style, JsonEditorStyle.defaults, 0), style);
    expect(
      JsonEditorStyle.lerp(style, JsonEditorStyle.defaults, 1),
      JsonEditorStyle.defaults,
    );
  });

  test('theme extension resolves styles', () {
    const scheme = ColorScheme.light();
    final theme = JsonEditorTheme.fromColorScheme(scheme);
    expect(theme.style.palette.key, scheme.primary);
    expect(
      theme.copyWith(style: JsonEditorStyle.defaults).style,
      JsonEditorStyle.defaults,
    );
    expect(theme.lerp(theme, 0.5).style, isNotNull);
  });

  testWidgets('JsonEditorTheme.of and styleOf return null when absent', (
    tester,
  ) async {
    JsonEditorTheme? resolvedTheme;
    JsonEditorStyle? resolvedStyle;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            resolvedTheme = JsonEditorTheme.of(context);
            resolvedStyle = JsonEditorTheme.styleOf(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(resolvedTheme, isNull);
    expect(resolvedStyle, isNull);
  });

  test('metrics expose spacing measurements', () {
    const metrics = JsonEditorMetrics();
    expect(metrics.indentWidth, 16);
    expect(metrics.copyWith(indentWidth: 24).indentWidth, 24);
    expect(
      JsonEditorMetrics.lerp(
        metrics,
        const JsonEditorMetrics(indentWidth: 24),
        1,
      )!.indentWidth,
      24,
    );
  });

  test('palette foreground and clear flags restore nullable colors', () {
    for (final scheme in const [ColorScheme.light(), ColorScheme.dark()]) {
      final palette = JsonEditorPalette.fromColorScheme(scheme);
      expect(palette.foreground, scheme.onSurface);
      expect(palette.background, scheme.surface);
      expect(
        contrastRatio(palette.foreground!, palette.background!) >= 4.5,
        isTrue,
      );
    }

    final full = JsonEditorPalette.fromColorScheme(const ColorScheme.light());
    expect(full.matchFill, isNotNull);
    expect(full.currentMatchFill, isNotNull);
    expect(full.copyWith(matchFill: null).matchFill, full.matchFill);
    final cleared = full.copyWith(
      background: () => null,
      foreground: () => null,
      actionIcon: () => null,
      matchFill: () => null,
      matchText: () => null,
      currentMatchFill: () => null,
      currentMatchText: () => null,
    );
    expect(cleared.background, isNull);
    expect(cleared.foreground, isNull);
    expect(cleared.actionIcon, isNull);
    expect(cleared.matchFill, isNull);
    expect(cleared.matchText, isNull);
    expect(cleared.currentMatchFill, isNull);
    expect(cleared.currentMatchText, isNull);
    expect(cleared == full, isFalse);
  });

  test(
    'highlight themes choose a contrast-checked focus ring and foreground',
    () {
      final dark = JsonEditorPalette.fromHighlightTheme({
        'root': const TextStyle(backgroundColor: Color(0xFF101014)),
        'keyword': const TextStyle(color: Color(0xFFBB86FC)),
      });
      expect(dark.background, const Color(0xFF101014));
      expect(contrastRatio(dark.focusRing, dark.background!) >= 3, isTrue);
      expect(contrastRatio(dark.foreground!, dark.background!) >= 4.5, isTrue);

      final plain = JsonEditorPalette.fromHighlightTheme({
        'root': const TextStyle(
          backgroundColor: Color(0xFFFAFAFA),
          color: Color(0xFF222222),
        ),
        'keyword': const TextStyle(color: Color(0xFFEEEEEE)),
      });
      expect(plain.foreground, const Color(0xFF222222));
      expect(contrastRatio(plain.focusRing, plain.background!) >= 3, isTrue);

      final fallback = JsonEditorPalette.fromHighlightTheme({
        'plain': const TextStyle(color: Color(0xFF123456)),
      });
      // Without a surface there is no contrast to check, so the neutral
      // default is retained.
      expect(fallback.foreground, JsonEditorPalette.defaults.foreground);
      expect(fallback.focusRing, isNotNull);
    },
  );

  test('chrome foreground is contrast-aware against the highlight surface', () {
    final dark = JsonEditorPalette.fromHighlightTheme({
      'root': const TextStyle(backgroundColor: Color(0xFF101014)),
    });
    expect(dark.background, const Color(0xFF101014));
    expect(contrastRatio(dark.foreground!, dark.background!) >= 4.5, isTrue);

    final darkBadToken = JsonEditorPalette.fromHighlightTheme({
      'root': const TextStyle(
        backgroundColor: Color(0xFF101014),
        color: Color(0xFF202024),
      ),
    });
    expect(
      contrastRatio(darkBadToken.foreground!, darkBadToken.background!) >= 4.5,
      isTrue,
    );

    final lightBadToken = JsonEditorPalette.fromHighlightTheme({
      'root': const TextStyle(
        backgroundColor: Color(0xFFFAFAFA),
        color: Color(0xFFEEEEEE),
      ),
    });
    expect(
      contrastRatio(lightBadToken.foreground!, lightBadToken.background!) >=
          4.5,
      isTrue,
    );

    // Explicit overrides and the no-surface default are unchanged.
    expect(
      JsonEditorPalette.fromHighlightTheme({
        'root': const TextStyle(backgroundColor: Color(0xFF101014)),
      }, foreground: const Color(0xFF123456)).foreground,
      const Color(0xFF123456),
    );
    expect(
      JsonEditorPalette.fromHighlightTheme({}).foreground,
      JsonEditorPalette.defaults.foreground,
    );
  });

  test('foreground participates in palette copyWith, lerp and equality', () {
    final a = JsonEditorPalette.fromColorScheme(const ColorScheme.light());
    final b = a.copyWith(foreground: () => const Color(0xFF111111));
    expect(b.foreground, const Color(0xFF111111));
    expect(b == a, isFalse);
    expect(b.hashCode, isNot(a.hashCode));
    expect(b.copyWith(foreground: () => null).foreground, isNull);
    expect(JsonEditorPalette.lerp(a, b, 0)!.foreground, a.foreground);
    expect(JsonEditorPalette.lerp(a, b, 1)!.foreground, b.foreground);
    expect(JsonEditorPalette.lerp(a, b, 0.5)!.foreground, isNot(a.foreground));
    expect(a.copyWith().foreground, a.foreground);
  });

  test('style exposes chrome colors and theme equality is value-based', () {
    const scheme = ColorScheme.light();
    final style = JsonEditorStyle.fromColorScheme(scheme);
    expect(style.palette.background, scheme.surface);
    expect(style.palette.foreground, scheme.onSurface);

    final a = JsonEditorTheme.fromColorScheme(scheme);
    final b = JsonEditorTheme.fromColorScheme(scheme);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.copyWith(style: JsonEditorStyle.defaults) == a, isFalse);
  });

  test('strings equality and helpers', () {
    const a = JsonEditorStrings();
    const b = JsonEditorStrings();
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.childrenLabel(isObject: true, count: 1), 'property');
    expect(a.childrenLabel(isObject: false, count: 2), 'items');
    expect(a.matchCount(current: 1, total: 2), '1 of 2');
    expect(a.selectedCount(3), '3 selected');
    expect(const JsonEditorStrings(copied: 'Copied!') == a, isFalse);
    expect(a.revert, 'Revert');
    expect(a.copyRow, 'Copy row');
    expect(const JsonEditorStrings(revert: 'Back') == a, isFalse);
    expect(const JsonEditorStrings(copyRow: 'Copy') == a, isFalse);

    final custom = a.copyWith(
      matchCountTemplate: '{current}/{total}',
      selectedCountTemplate: '{count} items',
      clearSelection: 'Clear',
      selectAll: 'All',
      revert: 'Discard draft',
      copyRow: 'Copy this row',
    );
    expect(custom.matchCount(current: 2, total: 5), '2/5');
    expect(custom.selectedCount(4), '4 items');
    expect(custom.clearSelection, 'Clear');
    expect(custom.selectAll, 'All');
    expect(custom.revert, 'Discard draft');
    expect(custom.copyRow, 'Copy this row');
  });

  test('icons defaults, copyWith, equality and hashCode', () {
    const a = JsonEditorIcons.defaults;
    final b = a.copyWith(
      expanded: Icons.add,
      collapsed: Icons.remove,
      expandAll: Icons.unfold_more,
      collapseAll: Icons.unfold_less,
      collapseToDepth: Icons.vertical_align_center,
    );
    expect(b.expanded, Icons.add);
    expect(b.collapsed, Icons.remove);
    expect(b.expandAll, Icons.unfold_more);
    expect(b.collapseAll, Icons.unfold_less);
    expect(b.collapseToDepth, Icons.vertical_align_center);
    expect(b == a, isFalse);
    expect(b.hashCode, isNot(a.hashCode));
    expect(a.copyWith(), a);
  });

  test(
    'palette extended colors, clear flags, lerp and dark highlight theme',
    () {
      final schemePalette = JsonEditorPalette.fromColorScheme(
        const ColorScheme.dark(),
      );
      expect(schemePalette.hoverFill, isNotNull);
      expect(schemePalette.link, isNotNull);
      expect(schemePalette.error, isNotNull);
      expect(schemePalette.circularReference, isNotNull);

      final cleared = schemePalette.copyWith(
        hoverFill: () => null,
        link: () => null,
        error: () => null,
        circularReference: () => null,
      );
      expect(cleared.hoverFill, isNull);
      expect(cleared.link, isNull);
      expect(cleared.error, isNull);
      expect(cleared.circularReference, isNull);
      expect(cleared == schemePalette, isFalse);

      final darkHighlight = JsonEditorPalette.fromHighlightTheme({
        'root': const TextStyle(
          backgroundColor: Color(0xFF181825),
          color: Color(0xFFCDD6F4),
        ),
        'keyword': const TextStyle(color: Color(0xFF89B4FA)),
      });
      expect(darkHighlight.currentMatchFill, darkHighlight.focusRing);
      expect(darkHighlight.currentMatchText, isNotNull);
      expect(
        contrastRatio(
          darkHighlight.currentMatchText!,
          darkHighlight.currentMatchFill!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(darkHighlight.hoverFill, isNotNull);
      expect(darkHighlight.error, isNotNull);

      final mixed = JsonEditorPalette.lerp(schemePalette, darkHighlight, 0.5)!;
      expect(mixed.hoverFill, isNotNull);
      expect(mixed.error, isNotNull);
    },
  );

  test('guide style color clearing, lerp and equality', () {
    const a = JsonEditorGuideStyle(color: Color(0xFF123456));
    const b = JsonEditorGuideStyle(color: Color(0xFF654321));
    expect(a.copyWith(color: () => null).color, isNull);
    expect(a == b, isFalse);
    expect(a.hashCode, isNot(b.hashCode));
    expect(JsonEditorGuideStyle.lerp(a, b, 0.5)!.color, isNotNull);
  });

  test('metrics spacing, format fields, and fontFamily clearing', () {
    const base = JsonEditorMetrics();
    expect(base.fontFamily, isNull);
    expect(base.fontFamilyFallback, isNotEmpty);
    expect(base.horizontalPadding, 4);
    expect(base.borderRadius, 12);

    final custom = base.copyWith(
      fontFamily: () => 'JetBrains Mono',
      horizontalPadding: 8,
      borderRadius: 6,
    );
    expect(custom.fontFamily, 'JetBrains Mono');
    expect(custom.copyWith(fontFamily: () => null).fontFamily, isNull);
    expect(custom == base, isFalse);
    expect(custom.hashCode, isNot(base.hashCode));
    expect(JsonEditorMetrics.lerp(base, custom, 0.5)!.horizontalPadding, 6);

    const baseFormat = JsonTreeFormat();
    expect(baseFormat.showBrackets, isTrue);
    expect(baseFormat.showArrayIndices, isTrue);
    expect(baseFormat.quoteKeys, isFalse);
    expect(baseFormat.keyValueSeparator, ' : ');
    final customFormat = baseFormat.copyWith(
      showBrackets: false,
      showArrayIndices: false,
      quoteKeys: true,
      keyValueSeparator: ': ',
    );
    expect(JsonTreeFormat.lerp(baseFormat, customFormat, 0.7)!.quoteKeys, true);
  });

  testWidgets('adaptive metrics and style adjust to platform and viewport', (
    tester,
  ) async {
    late JsonEditorMetrics mobileNarrow;
    late JsonEditorMetrics tabletWide;
    late JsonEditorMetrics desktopWide;
    late JsonEditorStyle resolvedDefault;

    Widget probe(
      TargetPlatform platform,
      Size size,
      void Function(BuildContext) capture,
    ) {
      return MaterialApp(
        key: ValueKey(platform),
        theme: ThemeData(platform: platform),
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: Builder(
            builder: (context) {
              capture(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    }

    await tester.pumpWidget(
      probe(TargetPlatform.android, const Size(375, 812), (context) {
        mobileNarrow = JsonEditorMetrics.adaptive(context);
        resolvedDefault = JsonEditorTheme.resolve(context);
      }),
    );
    expect(mobileNarrow.fontSize, 13);
    expect(mobileNarrow.indentWidth, 12);
    expect(mobileNarrow.actionExtent, 36);
    expect(mobileNarrow.menuItemHeight, 48);
    expect(resolvedDefault.metrics, mobileNarrow);

    await tester.pumpWidget(
      probe(TargetPlatform.iOS, const Size(800, 1024), (context) {
        tabletWide = JsonEditorMetrics.adaptive(context);
      }),
    );
    expect(tabletWide.fontSize, 14);
    expect(tabletWide.indentWidth, 16);
    expect(tabletWide.actionExtent, 36);

    await tester.pumpWidget(
      probe(TargetPlatform.macOS, const Size(1280, 800), (context) {
        desktopWide = JsonEditorMetrics.adaptive(context);
      }),
    );
    expect(desktopWide.fontSize, 14);
    expect(desktopWide.indentWidth, 16);
    expect(desktopWide.actionExtent, 24);
    expect(desktopWide.menuItemHeight, 40);
  });

  test('palette selectionBorder/actionBackground, selectionIndicator, guide layout, and format rootLabel support copyWith, clear flags, lerp, and equality', () {
    final fromScheme = JsonEditorPalette.fromColorScheme(
      const ColorScheme.dark(),
      selectionBorder: const Color(0xFF11AAFF),
      actionBackground: const Color(0xFF222233),
    );
    expect(fromScheme.selectionBorder, const Color(0xFF11AAFF));
    expect(fromScheme.actionBackground, const Color(0xFF222233));

    final fromHighlight = JsonEditorPalette.fromHighlightTheme({
      'root': const TextStyle(backgroundColor: Color(0xFF181825)),
      'keyword': const TextStyle(color: Color(0xFF89B4FA)),
    });
    expect(fromHighlight.selectionBorder, isNotNull);
    expect(fromHighlight.actionBackground, isNull);

    final cleared = fromScheme.copyWith(
      selectionBorder: () => null,
      actionBackground: () => null,
    );
    expect(cleared.selectionBorder, isNull);
    expect(cleared.actionBackground, isNull);
    expect(cleared == fromScheme, isFalse);
    expect(cleared.hashCode, isNot(fromScheme.hashCode));

    final mixedPalette = JsonEditorPalette.lerp(
      fromScheme,
      fromHighlight.copyWith(actionBackground: () => const Color(0xFF444466)),
      0.5,
    )!;
    expect(mixedPalette.selectionBorder, isNotNull);
    expect(mixedPalette.actionBackground, isNotNull);

    const defaultStyle = JsonEditorStyle();
    expect(
      defaultStyle.selectionIndicator,
      JsonEditorSelectionIndicator.highlight,
    );
    final checkboxStyle = defaultStyle.copyWith(
      palette: fromScheme,
      selectionIndicator: JsonEditorSelectionIndicator.checkbox,
    );
    expect(
      checkboxStyle.selectionIndicator,
      JsonEditorSelectionIndicator.checkbox,
    );
    expect(checkboxStyle == defaultStyle, isFalse);
    expect(checkboxStyle.hashCode, isNot(defaultStyle.hashCode));
    expect(
      JsonEditorStyle.lerp(
        defaultStyle,
        checkboxStyle,
        0.75,
      )!.selectionIndicator,
      JsonEditorSelectionIndicator.checkbox,
    );
    expect(checkboxStyle.palette.selectionBorder, const Color(0xFF11AAFF));
    expect(checkboxStyle.palette.actionBackground, const Color(0xFF222233));

    const codeGuides = JsonEditorGuideStyle(layout: JsonEditorGuideLayout.code);
    const treeGuides = JsonEditorGuideStyle(layout: JsonEditorGuideLayout.tree);
    expect(codeGuides.layout, JsonEditorGuideLayout.code);
    expect(treeGuides == codeGuides, isFalse);
    expect(treeGuides.hashCode, isNot(codeGuides.hashCode));
    expect(
      codeGuides.copyWith(layout: JsonEditorGuideLayout.tree).layout,
      JsonEditorGuideLayout.tree,
    );
    expect(
      JsonEditorGuideStyle.lerp(codeGuides, treeGuides, 0.75)!.layout,
      JsonEditorGuideLayout.tree,
    );
    expect(
      const JsonEditorStyle(guides: treeGuides).guides.layout,
      JsonEditorGuideLayout.tree,
    );

    const icons = JsonEditorIcons.defaults;
    final customIcons = icons.copyWith(
      selectAll: Icons.done_all,
      filter: Icons.filter_list,
      closeSearch: Icons.cancel,
      checkboxIndeterminate: Icons.remove_circle_outline,
    );
    expect(customIcons == icons, isFalse);
    expect(customIcons.hashCode, isNot(icons.hashCode));

    const strings = JsonEditorStrings.defaults;
    final customStrings = strings.copyWith(
      closeSearch: 'Dismiss',
      circularReference: '[Cycle]',
    );
    expect(customStrings.closeSearch, 'Dismiss');
    expect(customStrings.circularReference, '[Cycle]');
    expect(customStrings == strings, isFalse);
    expect(customStrings.hashCode, isNot(strings.hashCode));

    const defaultFormat = JsonTreeFormat();
    expect(defaultFormat.rootLabel, isNull);
    final rootFormat = defaultFormat.copyWith(rootLabel: () => 'root');
    expect(rootFormat.rootLabel, 'root');
    expect(rootFormat.copyWith(rootLabel: () => null).rootLabel, isNull);
    expect(rootFormat == defaultFormat, isFalse);
    expect(rootFormat.hashCode, isNot(defaultFormat.hashCode));
    expect(
      JsonTreeFormat.lerp(defaultFormat, rootFormat, 0.75)!.rootLabel,
      'root',
    );
    expect(rootFormat.rootLabel, 'root');
  });

  test('xs preset, checkbox indicator, and legacy metric aliases', () {
    expect(JsonEditorMetrics.xs.fontSize, 12);
    expect(JsonEditorMetrics.xs.verticalPadding, 0);
    expect(JsonEditorMetrics.xs.actionExtent, 18);
    expect(JsonEditorMetrics.xs.menuItemHeight, 32);
    expect(JsonEditorMetrics.xs.indentWidth, 12);
    expect(JsonEditorMetrics.xs.borderRadius, 6);

    const inlineStyle = JsonEditorStyle(
      selectionIndicator: JsonEditorSelectionIndicator.checkbox,
    );
    expect(
      inlineStyle.selectionIndicator,
      JsonEditorSelectionIndicator.checkbox,
    );
    expect(
      JsonEditorStyle.lerp(
        JsonEditorStyle.defaults,
        inlineStyle,
        0.75,
      )!.selectionIndicator,
      JsonEditorSelectionIndicator.checkbox,
    );
  });

  testWidgets('JsonEditorMetrics.fromSize resolves every JsonEditorSize', (
    tester,
  ) async {
    late Map<JsonEditorSize, JsonEditorMetrics> resolved;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(1024, 768)),
          child: Builder(
            builder: (context) {
              resolved = {
                for (final size in JsonEditorSize.values)
                  size: JsonEditorMetrics.fromSize(context, size),
              };
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(resolved[JsonEditorSize.xs], JsonEditorMetrics.xs);
    expect(resolved[JsonEditorSize.sm], JsonEditorMetrics.sm);
    expect(resolved[JsonEditorSize.md], JsonEditorMetrics.md);
    expect(resolved[JsonEditorSize.lg], JsonEditorMetrics.lg);
    expect(resolved[JsonEditorSize.adaptive], isNotNull);
  });

  test('edit strings defaults, helpers, copyWith and equality', () {
    const defaults = JsonEditorEditStrings.defaults;
    const another = JsonEditorEditStrings();
    expect(defaults, another);
    expect(defaults.hashCode, another.hashCode);

    for (final code in JsonEditErrorCode.values) {
      expect(defaults.errorMessage(code), isNotEmpty, reason: '$code');
    }
    expect(
      defaults.errorMessage(JsonEditErrorCode.nodeNotFound),
      defaults.errorNodeNotFound,
    );
    expect(
      defaults.errorMessage(JsonEditErrorCode.rejectedByValidator),
      defaults.errorRejectedByValidator,
    );

    for (final kind in JsonNodeKind.values) {
      expect(() => defaults.typeName(kind), returnsNormally, reason: '$kind');
    }
    expect(defaults.typeName(JsonNodeKind.string), defaults.typeString);
    expect(defaults.typeName(JsonNodeKind.number), defaults.typeNumber);
    expect(defaults.typeName(JsonNodeKind.boolean), defaults.typeBoolean);
    expect(defaults.typeName(JsonNodeKind.nullValue), defaults.typeNull);
    expect(defaults.typeName(JsonNodeKind.object), defaults.typeObject);
    expect(defaults.typeName(JsonNodeKind.array), defaults.typeArray);

    expect(defaults.removeMultiple(3), 'Remove 3');
    expect(defaults.duplicateMultiple(2), 'Duplicate 2');
    expect(defaults.cutMultiple(4), 'Cut 4');
    expect(defaults.editValueOf('name'), 'Edit value of name');
    expect(defaults.editKeyOf('name'), 'Edit key of name');

    final custom = defaults.copyWith(
      edit: 'Modify',
      typeString: 'Text',
      errorDuplicateKey: 'That key is taken.',
      removeMultipleTemplate: 'Delete {count}',
    );
    expect(custom.edit, 'Modify');
    expect(custom.typeName(JsonNodeKind.string), 'Text');
    expect(
      custom.errorMessage(JsonEditErrorCode.duplicateKey),
      'That key is taken.',
    );
    expect(custom.removeMultiple(5), 'Delete 5');
    expect(custom == defaults, isFalse);
    expect(custom.hashCode, isNot(defaults.hashCode));
    expect(custom.copyWith(), custom);

    expect(JsonEditorStrings.defaults.edit, defaults);
    expect(JsonEditorStrings.defaults.copyWith(edit: custom).edit, custom);
    expect(
      JsonEditorStrings.defaults ==
          JsonEditorStrings.defaults.copyWith(edit: custom),
      isFalse,
    );
  });

  test('editing icons have defaults, copyWith, and value equality', () {
    const icons = JsonEditorIcons.defaults;
    expect(icons.edit, Icons.edit_outlined);
    expect(icons.insert, Icons.add_rounded);
    expect(icons.insertBefore, Icons.vertical_align_top_rounded);
    expect(icons.insertAfter, Icons.vertical_align_bottom_rounded);
    expect(icons.insertInside, Icons.subdirectory_arrow_right_rounded);
    expect(icons.changeType, Icons.swap_horiz_rounded);
    expect(icons.cut, Icons.content_cut_rounded);
    expect(icons.paste, Icons.content_paste_rounded);
    expect(icons.duplicate, Icons.control_point_duplicate_rounded);
    expect(icons.remove, Icons.delete_outline_rounded);
    expect(icons.undo, Icons.undo_rounded);
    expect(icons.redo, Icons.redo_rounded);
    expect(icons.more, Icons.more_vert_rounded);
    expect(icons.typeString, Icons.abc_rounded);
    expect(icons.typeNumber, Icons.tag_rounded);
    expect(icons.typeBoolean, Icons.toggle_on_outlined);
    expect(icons.typeNull, Icons.block_rounded);
    expect(icons.typeObject, Icons.data_object_rounded);
    expect(icons.typeArray, Icons.data_array_rounded);

    final custom = icons.copyWith(
      edit: Icons.edit,
      insert: Icons.add,
      insertBefore: Icons.arrow_upward,
      insertAfter: Icons.arrow_downward,
      insertInside: Icons.subdirectory_arrow_left,
      changeType: Icons.swap_vert,
      cut: Icons.cut,
      paste: Icons.paste,
      duplicate: Icons.copy,
      remove: Icons.delete,
      undo: Icons.history,
      redo: Icons.refresh,
      more: Icons.more_horiz,
      typeString: Icons.text_fields,
      typeNumber: Icons.numbers,
      typeBoolean: Icons.toggle_on,
      typeNull: Icons.not_interested,
      typeObject: Icons.code,
      typeArray: Icons.list,
    );
    expect(custom.edit, Icons.edit);
    expect(custom.typeArray, Icons.list);
    expect(custom == icons, isFalse);
    expect(custom.hashCode, isNot(icons.hashCode));
    expect(custom.copyWith(), custom);
  });
}
