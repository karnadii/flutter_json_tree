import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/theme/color_contrast.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('palette factories, overrides, lerp and equality', () {
    const scheme = ColorScheme.light();
    final fromScheme = JsonTreePalette.fromColorScheme(
      scheme,
      key: const Color(0xFF123456),
    );
    expect(fromScheme.key, const Color(0xFF123456));
    expect(fromScheme.focusRing, scheme.primary);
    expect(fromScheme.selectionFill, isNotNull);

    final fromTheme = JsonTreePalette.fromHighlightTheme({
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
    expect(fromTheme.highlight, const Color(0xFF333333));
    expect(fromTheme.highlightText, const Color(0xFFFFFFFF));

    final copy = fromScheme.copyWith(string: const Color(0xFF222222));
    expect(copy.string, const Color(0xFF222222));
    expect(copy == fromScheme, isFalse);
    expect(copy.hashCode, isNot(fromScheme.hashCode));
    expect(JsonTreePalette.lerp(null, fromScheme, 0.5), same(fromScheme));
    expect(JsonTreePalette.lerp(fromScheme, null, 0.5), same(fromScheme));
    expect(JsonTreePalette.lerp(fromScheme, fromTheme, 0), fromScheme);
    expect(JsonTreePalette.lerp(fromScheme, fromTheme, 1), fromTheme);
    final mixed = JsonTreePalette.lerp(fromScheme, fromTheme, 0.5)!;
    expect(mixed.background, isNotNull);
    expect(mixed == mixed.copyWith(), isTrue);
  });

  test('metrics presets, adaptive, copyWith, lerp and equality', () {
    expect(JsonTreeMetrics.sm.actionExtent, 22);
    expect(JsonTreeMetrics.lg.menuItemHeight, 48);
    expect(JsonTreeMetrics.lg.verticalPadding, 8);
    expect(JsonTreeMetrics.defaults, JsonTreeMetrics.md);

    final copy = JsonTreeMetrics.sm.copyWith(fontSize: 20);
    expect(copy.fontSize, 20);
    expect(copy == JsonTreeMetrics.sm, isFalse);
    expect(copy.hashCode, isNot(JsonTreeMetrics.sm.hashCode));
    expect(JsonTreeMetrics.lerp(null, copy, 0.5), same(copy));
    expect(JsonTreeMetrics.lerp(copy, null, 0.5), same(copy));
    expect(JsonTreeMetrics.lerp(copy, JsonTreeMetrics.lg, 0), copy);
    expect(
      JsonTreeMetrics.lerp(copy, JsonTreeMetrics.lg, 1),
      JsonTreeMetrics.lg,
    );
    expect(JsonTreeMetrics.lerp(copy, JsonTreeMetrics.lg, 0.7), isNot(copy));
  });

  test('guide style value semantics', () {
    const a = JsonTreeGuideStyle(
      visible: true,
      pattern: JsonTreeGuidePattern.solid,
    );
    const b = JsonTreeGuideStyle(visible: false, width: 2);
    expect(a.copyWith(width: 3).width, 3);
    expect(a == b, isFalse);
    expect(a.hashCode, isNot(b.hashCode));
    expect(JsonTreeGuideStyle.lerp(null, a, 0.5), same(a));
    expect(JsonTreeGuideStyle.lerp(a, null, 0.5), same(a));
    expect(JsonTreeGuideStyle.lerp(a, b, 0), a);
    expect(JsonTreeGuideStyle.lerp(a, b, 1), b);
    expect(JsonTreeGuideStyle.lerp(a, b, 0.5)!.visible, isFalse);
  });

  test('style composition, factories, getters, lerp and equality', () {
    const scheme = ColorScheme.dark();
    final style = JsonTreeStyle.fromColorScheme(
      scheme,
      metrics: const JsonTreeMetrics(fontSize: 16),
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
    expect(style.guides.pattern, JsonTreeGuidePattern.dashed);
    expect(style.format.showBrackets, isTrue);
    expect(style.icons.expanded, Icons.expand_more);
    expect(style.icons.collapsed, Icons.chevron_right);
    expect(style.iconAnimationDuration, const Duration(milliseconds: 150));

    final themed = JsonTreeStyle.fromHighlightTheme({
      'attr': const TextStyle(color: Color(0xFF123456)),
    });
    expect(themed.palette.key, const Color(0xFF123456));

    final copy = style.copyWith(
      palette: JsonTreePalette.defaults,
      metrics: JsonTreeMetrics.lg,
      guides: const JsonTreeGuideStyle(visible: false),
      icons: const JsonTreeIcons(expanded: Icons.add, collapsed: Icons.remove),
      iconAnimationDuration: const Duration(milliseconds: 10),
    );
    expect(copy.guides.visible, isFalse);
    expect(copy.icons.expanded, Icons.add);
    expect(copy.icons.collapsed, Icons.remove);
    expect(copy.iconAnimationDuration, const Duration(milliseconds: 10));
    expect(copy == style, isFalse);
    expect(copy.hashCode, isNot(style.hashCode));

    expect(JsonTreeStyle.lerp(null, style, 0.5), same(style));
    expect(JsonTreeStyle.lerp(style, null, 0.5), same(style));
    final mixed = JsonTreeStyle.lerp(style, copy, 0.5)!;
    expect(mixed.icons.expanded, Icons.add);
    expect(mixed.iconAnimationDuration, isNotNull);
    expect(JsonTreeStyle.lerp(style, JsonTreeStyle.defaults, 0), style);
    expect(
      JsonTreeStyle.lerp(style, JsonTreeStyle.defaults, 1),
      JsonTreeStyle.defaults,
    );
    // ignore: deprecated_member_use_from_same_package
    expect(JsonTreeStyle.comfortable.metrics.verticalPadding, 8);
    // ignore: deprecated_member_use_from_same_package
    expect(JsonTreeStyle.compact.metrics.actionExtent, 22);
  });

  test('theme extension resolves styles', () {
    const scheme = ColorScheme.light();
    final theme = JsonTreeTheme.fromColorScheme(scheme);
    expect(theme.style.palette.key, scheme.primary);
    expect(
      theme.copyWith(style: JsonTreeStyle.defaults).style,
      JsonTreeStyle.defaults,
    );
    expect(theme.lerp(theme, 0.5).style, isNotNull);
  });

  testWidgets('JsonTreeTheme.of and styleOf return null when absent', (
    tester,
  ) async {
    JsonTreeTheme? resolvedTheme;
    JsonTreeStyle? resolvedStyle;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            resolvedTheme = JsonTreeTheme.of(context);
            resolvedStyle = JsonTreeTheme.styleOf(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(resolvedTheme, isNull);
    expect(resolvedStyle, isNull);
  });

  test('metrics expose spacing measurements', () {
    const metrics = JsonTreeMetrics();
    expect(metrics.indentSize, 16);
    expect(metrics.copyWith(indentSize: 24).indentSize, 24);
    expect(
      JsonTreeMetrics.lerp(
        metrics,
        const JsonTreeMetrics(indentSize: 24),
        1,
      )!.indentSize,
      24,
    );
  });

  test('palette foreground and clear flags restore nullable colors', () {
    for (final scheme in const [ColorScheme.light(), ColorScheme.dark()]) {
      final palette = JsonTreePalette.fromColorScheme(scheme);
      expect(palette.foreground, scheme.onSurface);
      expect(palette.background, scheme.surface);
      expect(
        contrastRatio(palette.foreground!, palette.background!) >= 4.5,
        isTrue,
      );
    }

    final full = JsonTreePalette.fromColorScheme(const ColorScheme.light());
    expect(full.highlight, isNotNull);
    expect(full.activeMatch, isNotNull);
    expect(full.copyWith(highlight: null).highlight, full.highlight);
    final cleared = full.copyWith(
      clearBackground: true,
      clearForeground: true,
      clearActionIcon: true,
      clearHighlight: true,
      clearHighlightText: true,
      clearActiveMatch: true,
      clearActiveMatchText: true,
    );
    expect(cleared.background, isNull);
    expect(cleared.foreground, isNull);
    expect(cleared.actionIcon, isNull);
    expect(cleared.highlight, isNull);
    expect(cleared.highlightText, isNull);
    expect(cleared.activeMatch, isNull);
    expect(cleared.activeMatchText, isNull);
    expect(cleared == full, isFalse);
  });

  test(
    'highlight themes choose a contrast-checked focus ring and foreground',
    () {
      final dark = JsonTreePalette.fromHighlightTheme({
        'root': const TextStyle(backgroundColor: Color(0xFF101014)),
        'keyword': const TextStyle(color: Color(0xFFBB86FC)),
      });
      expect(dark.background, const Color(0xFF101014));
      expect(contrastRatio(dark.focusRing, dark.background!) >= 3, isTrue);
      expect(contrastRatio(dark.foreground!, dark.background!) >= 4.5, isTrue);

      final plain = JsonTreePalette.fromHighlightTheme({
        'root': const TextStyle(
          backgroundColor: Color(0xFFFAFAFA),
          color: Color(0xFF222222),
        ),
        'keyword': const TextStyle(color: Color(0xFFEEEEEE)),
      });
      expect(plain.foreground, const Color(0xFF222222));
      expect(contrastRatio(plain.focusRing, plain.background!) >= 3, isTrue);

      final fallback = JsonTreePalette.fromHighlightTheme({
        'plain': const TextStyle(color: Color(0xFF123456)),
      });
      // Without a surface there is no contrast to check, so the neutral
      // default is retained.
      expect(fallback.foreground, JsonTreePalette.defaults.foreground);
      expect(fallback.focusRing, isNotNull);
    },
  );

  test('chrome foreground is contrast-aware against the highlight surface', () {
    final dark = JsonTreePalette.fromHighlightTheme({
      'root': const TextStyle(backgroundColor: Color(0xFF101014)),
    });
    expect(dark.background, const Color(0xFF101014));
    expect(contrastRatio(dark.foreground!, dark.background!) >= 4.5, isTrue);

    final darkBadToken = JsonTreePalette.fromHighlightTheme({
      'root': const TextStyle(
        backgroundColor: Color(0xFF101014),
        color: Color(0xFF202024),
      ),
    });
    expect(
      contrastRatio(darkBadToken.foreground!, darkBadToken.background!) >= 4.5,
      isTrue,
    );

    final lightBadToken = JsonTreePalette.fromHighlightTheme({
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
      JsonTreePalette.fromHighlightTheme({
        'root': const TextStyle(backgroundColor: Color(0xFF101014)),
      }, foreground: const Color(0xFF123456)).foreground,
      const Color(0xFF123456),
    );
    expect(
      JsonTreePalette.fromHighlightTheme({}).foreground,
      JsonTreePalette.defaults.foreground,
    );
  });

  test('foreground participates in palette copyWith, lerp and equality', () {
    final a = JsonTreePalette.fromColorScheme(const ColorScheme.light());
    final b = a.copyWith(foreground: const Color(0xFF111111));
    expect(b.foreground, const Color(0xFF111111));
    expect(b == a, isFalse);
    expect(b.hashCode, isNot(a.hashCode));
    expect(b.copyWith(clearForeground: true).foreground, isNull);
    expect(JsonTreePalette.lerp(a, b, 0)!.foreground, a.foreground);
    expect(JsonTreePalette.lerp(a, b, 1)!.foreground, b.foreground);
    expect(JsonTreePalette.lerp(a, b, 0.5)!.foreground, isNot(a.foreground));
    expect(a.copyWith().foreground, a.foreground);
  });

  test('style exposes chrome colors and theme equality is value-based', () {
    const scheme = ColorScheme.light();
    final style = JsonTreeStyle.fromColorScheme(scheme);
    expect(style.palette.background, scheme.surface);
    expect(style.palette.foreground, scheme.onSurface);

    final a = JsonTreeTheme.fromColorScheme(scheme);
    final b = JsonTreeTheme.fromColorScheme(scheme);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.copyWith(style: JsonTreeStyle.defaults) == a, isFalse);
  });

  test('strings equality and helpers', () {
    const a = JsonTreeStrings();
    const b = JsonTreeStrings();
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.childrenLabel(isObject: true, count: 1), 'property');
    expect(a.childrenLabel(isObject: false, count: 2), 'items');
    expect(a.matchCount(current: 1, total: 2), '1 of 2');
    expect(a.selectedCount(3), '3 selected');
    expect(const JsonTreeStrings(copied: 'Copied!') == a, isFalse);

    final custom = a.copyWith(
      matchCountTemplate: '{current}/{total}',
      selectedCountTemplate: '{count} items',
      clearSelection: 'Clear',
      selectAll: 'All',
    );
    expect(custom.matchCount(current: 2, total: 5), '2/5');
    expect(custom.selectedCount(4), '4 items');
    expect(custom.clearSelection, 'Clear');
    expect(custom.selectAll, 'All');
  });

  test('icons defaults, copyWith, equality and hashCode', () {
    const a = JsonTreeIcons.defaults;
    final b = a.copyWith(expanded: Icons.add, collapsed: Icons.remove);
    expect(b.expanded, Icons.add);
    expect(b.collapsed, Icons.remove);
    expect(b == a, isFalse);
    expect(b.hashCode, isNot(a.hashCode));
    expect(a.copyWith(), a);
  });

  test(
    'palette extended colors, clear flags, lerp and dark highlight theme',
    () {
      final schemePalette = JsonTreePalette.fromColorScheme(
        const ColorScheme.dark(),
      );
      expect(schemePalette.hoverFill, isNotNull);
      expect(schemePalette.link, isNotNull);
      expect(schemePalette.error, isNotNull);
      expect(schemePalette.circularReference, isNotNull);

      final cleared = schemePalette.copyWith(
        clearHoverFill: true,
        clearLink: true,
        clearError: true,
        clearCircularReference: true,
      );
      expect(cleared.hoverFill, isNull);
      expect(cleared.link, isNull);
      expect(cleared.error, isNull);
      expect(cleared.circularReference, isNull);
      expect(cleared == schemePalette, isFalse);

      final darkHighlight = JsonTreePalette.fromHighlightTheme({
        'root': const TextStyle(
          backgroundColor: Color(0xFF181825),
          color: Color(0xFFCDD6F4),
        ),
        'keyword': const TextStyle(color: Color(0xFF89B4FA)),
      });
      expect(darkHighlight.activeMatch, darkHighlight.focusRing);
      expect(darkHighlight.activeMatchText, isNotNull);
      expect(
        contrastRatio(
          darkHighlight.activeMatchText!,
          darkHighlight.activeMatch!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(darkHighlight.hoverFill, isNotNull);
      expect(darkHighlight.error, isNotNull);

      final mixed = JsonTreePalette.lerp(schemePalette, darkHighlight, 0.5)!;
      expect(mixed.hoverFill, isNotNull);
      expect(mixed.error, isNotNull);
    },
  );

  test('guide style color, clearColor, lerp and equality', () {
    const a = JsonTreeGuideStyle(color: Color(0xFF123456));
    const b = JsonTreeGuideStyle(color: Color(0xFF654321));
    expect(a.copyWith(clearColor: true).color, isNull);
    expect(a == b, isFalse);
    expect(a.hashCode, isNot(b.hashCode));
    expect(JsonTreeGuideStyle.lerp(a, b, 0.5)!.color, isNotNull);
  });

  test('metrics spacing, format fields, and clearFontFamily', () {
    const base = JsonTreeMetrics();
    expect(base.fontFamily, isNull);
    expect(base.fontFamilyFallback, isNotEmpty);
    expect(base.horizontalPadding, 4);
    expect(base.borderRadius, 12);

    final custom = base.copyWith(
      fontFamily: 'JetBrains Mono',
      horizontalPadding: 8,
      borderRadius: 6,
    );
    expect(custom.fontFamily, 'JetBrains Mono');
    expect(custom.copyWith(clearFontFamily: true).fontFamily, isNull);
    expect(custom == base, isFalse);
    expect(custom.hashCode, isNot(base.hashCode));
    expect(JsonTreeMetrics.lerp(base, custom, 0.5)!.horizontalPadding, 6);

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
    late JsonTreeMetrics mobileNarrow;
    late JsonTreeMetrics tabletWide;
    late JsonTreeMetrics desktopWide;
    late JsonTreeStyle resolvedDefault;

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
        mobileNarrow = JsonTreeMetrics.adaptive(context);
        resolvedDefault = JsonTreeTheme.resolve(context);
      }),
    );
    expect(mobileNarrow.fontSize, 13);
    expect(mobileNarrow.indentSize, 12);
    expect(mobileNarrow.actionExtent, 36);
    expect(mobileNarrow.menuItemHeight, 48);
    expect(resolvedDefault.metrics, mobileNarrow);

    await tester.pumpWidget(
      probe(TargetPlatform.iOS, const Size(800, 1024), (context) {
        tabletWide = JsonTreeMetrics.adaptive(context);
      }),
    );
    expect(tabletWide.fontSize, 14);
    expect(tabletWide.indentSize, 16);
    expect(tabletWide.actionExtent, 36);

    await tester.pumpWidget(
      probe(TargetPlatform.macOS, const Size(1280, 800), (context) {
        desktopWide = JsonTreeMetrics.adaptive(context);
      }),
    );
    expect(desktopWide.fontSize, 14);
    expect(desktopWide.indentSize, 16);
    expect(desktopWide.actionExtent, 24);
    expect(desktopWide.menuItemHeight, 40);
  });

  test('palette selectionBorder/actionBackground, selectionIndicator, guide layout, and format rootLabel support copyWith, clear flags, lerp, and equality', () {
    final fromScheme = JsonTreePalette.fromColorScheme(
      const ColorScheme.dark(),
      selectionBorder: const Color(0xFF11AAFF),
      actionBackground: const Color(0xFF222233),
    );
    expect(fromScheme.selectionBorder, const Color(0xFF11AAFF));
    expect(fromScheme.actionBackground, const Color(0xFF222233));

    final fromHighlight = JsonTreePalette.fromHighlightTheme({
      'root': const TextStyle(backgroundColor: Color(0xFF181825)),
      'keyword': const TextStyle(color: Color(0xFF89B4FA)),
    });
    expect(fromHighlight.selectionBorder, isNotNull);
    expect(fromHighlight.actionBackground, isNull);

    final cleared = fromScheme.copyWith(
      clearSelectionBorder: true,
      clearActionBackground: true,
    );
    expect(cleared.selectionBorder, isNull);
    expect(cleared.actionBackground, isNull);
    expect(cleared == fromScheme, isFalse);
    expect(cleared.hashCode, isNot(fromScheme.hashCode));

    final mixedPalette = JsonTreePalette.lerp(
      fromScheme,
      fromHighlight.copyWith(actionBackground: const Color(0xFF444466)),
      0.5,
    )!;
    expect(mixedPalette.selectionBorder, isNotNull);
    expect(mixedPalette.actionBackground, isNotNull);

    const defaultStyle = JsonTreeStyle();
    expect(
      defaultStyle.selectionIndicator,
      JsonTreeSelectionIndicator.highlight,
    );
    final checkboxStyle = defaultStyle.copyWith(
      palette: fromScheme,
      selectionIndicator: JsonTreeSelectionIndicator.checkbox,
    );
    expect(
      checkboxStyle.selectionIndicator,
      JsonTreeSelectionIndicator.checkbox,
    );
    expect(checkboxStyle == defaultStyle, isFalse);
    expect(checkboxStyle.hashCode, isNot(defaultStyle.hashCode));
    expect(
      JsonTreeStyle.lerp(defaultStyle, checkboxStyle, 0.75)!.selectionIndicator,
      JsonTreeSelectionIndicator.checkbox,
    );
    expect(checkboxStyle.palette.selectionBorder, const Color(0xFF11AAFF));
    expect(checkboxStyle.palette.actionBackground, const Color(0xFF222233));

    const codeGuides = JsonTreeGuideStyle(layout: JsonTreeGuideLayout.code);
    const treeGuides = JsonTreeGuideStyle(layout: JsonTreeGuideLayout.tree);
    expect(codeGuides.layout, JsonTreeGuideLayout.code);
    expect(treeGuides == codeGuides, isFalse);
    expect(treeGuides.hashCode, isNot(codeGuides.hashCode));
    expect(
      codeGuides.copyWith(layout: JsonTreeGuideLayout.tree).layout,
      JsonTreeGuideLayout.tree,
    );
    expect(
      JsonTreeGuideStyle.lerp(codeGuides, treeGuides, 0.75)!.layout,
      JsonTreeGuideLayout.tree,
    );
    expect(
      const JsonTreeStyle(guides: treeGuides).guides.layout,
      JsonTreeGuideLayout.tree,
    );

    const icons = JsonTreeIcons.defaults;
    final customIcons = icons.copyWith(
      selectAll: Icons.done_all,
      pruneMode: Icons.filter_list,
      closeSearch: Icons.cancel,
      checkboxIndeterminate: Icons.remove_circle_outline,
    );
    expect(customIcons == icons, isFalse);
    expect(customIcons.hashCode, isNot(icons.hashCode));

    const strings = JsonTreeStrings.defaults;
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
    final rootFormat = defaultFormat.copyWith(rootLabel: 'root');
    expect(rootFormat.rootLabel, 'root');
    expect(rootFormat.copyWith(clearRootLabel: true).rootLabel, isNull);
    expect(rootFormat == defaultFormat, isFalse);
    expect(rootFormat.hashCode, isNot(defaultFormat.hashCode));
    expect(
      JsonTreeFormat.lerp(defaultFormat, rootFormat, 0.75)!.rootLabel,
      'root',
    );
    expect(JsonTreeStyle(format: rootFormat).format.rootLabel, 'root');
  });

  test('xs preset, inlineCheckbox indicator, and legacy metric aliases', () {
    expect(JsonTreeMetrics.xs.fontSize, 12);
    expect(JsonTreeMetrics.xs.verticalPadding, 0);
    expect(JsonTreeMetrics.xs.actionExtent, 18);
    expect(JsonTreeMetrics.xs.menuItemHeight, 32);
    expect(JsonTreeMetrics.xs.indentSize, 12);
    expect(JsonTreeMetrics.xs.borderRadius, 6);
    // ignore: deprecated_member_use_from_same_package
    expect(JsonTreeMetrics.compact, JsonTreeMetrics.sm);
    // ignore: deprecated_member_use_from_same_package
    expect(JsonTreeMetrics.comfortable, JsonTreeMetrics.lg);

    const inlineStyle = JsonTreeStyle(
      selectionIndicator: JsonTreeSelectionIndicator.inlineCheckbox,
    );
    expect(
      inlineStyle.selectionIndicator,
      JsonTreeSelectionIndicator.inlineCheckbox,
    );
    expect(
      JsonTreeStyle.lerp(
        JsonTreeStyle.defaults,
        inlineStyle,
        0.75,
      )!.selectionIndicator,
      JsonTreeSelectionIndicator.inlineCheckbox,
    );
  });

  testWidgets('JsonTreeMetrics.fromSize resolves every JsonTreeSize', (
    tester,
  ) async {
    late Map<JsonTreeSize, JsonTreeMetrics> resolved;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(1024, 768)),
          child: Builder(
            builder: (context) {
              resolved = {
                for (final size in JsonTreeSize.values)
                  size: JsonTreeMetrics.fromSize(context, size),
              };
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(resolved[JsonTreeSize.xs], JsonTreeMetrics.xs);
    expect(resolved[JsonTreeSize.sm], JsonTreeMetrics.sm);
    expect(resolved[JsonTreeSize.md], JsonTreeMetrics.md);
    expect(resolved[JsonTreeSize.lg], JsonTreeMetrics.lg);
    expect(resolved[JsonTreeSize.adaptive], isNotNull);
  });
}
