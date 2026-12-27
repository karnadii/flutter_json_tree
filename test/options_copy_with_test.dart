// ignore_for_file: prefer_const_constructors
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('copyWith clearing nullable fields', () {
    test('JsonTreeOptions clears every nullable field', () {
      final vScroll = ScrollController();
      final hScroll = ScrollController();
      addTearDown(() {
        vScroll.dispose();
        hScroll.dispose();
      });
      final full = JsonTreeOptions(
        indentWidth: 20,
        initialExpandDepth: 2,
        chunkSize: 10,
        rowActionsBuilder: (context, node, color) => const [],
        rowBuilder: (context, node, data) => null,
        valueBuilder: (context, details) => null,
        contextMenuBuilder: (context, node, data, defaults) => defaults,
        onLinkTap: (_) {},
        onNodeTap: (_) {},
        scrollController: vScroll,
        horizontalScrollController: hScroll,
        scrollPhysics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(4),
        copyIndent: '  ',
        fullValueBuilder: (context, details) => const SizedBox.shrink(),
        valueEditorBuilder: (context, details, defaultEditor) => defaultEditor,
        noMatchesBuilder: (context, query) => const SizedBox.shrink(),
        durationFormat: (_) => null,
        referenceFormat: (_) => null,
      );
      expect(full.copyWith().durationFormat, isNotNull);
      expect(full.copyWith(durationFormat: () => null).durationFormat, isNull);
      expect(full.copyWith().referenceFormat, isNotNull);
      expect(
        full.copyWith(referenceFormat: () => null).referenceFormat,
        isNull,
      );
      // Omitting a parameter keeps the current value.
      expect(full.copyWith().indentWidth, 20);
      expect(full.copyWith().copyIndent, '  ');

      expect(full.copyWith(indentWidth: () => null).indentWidth, isNull);
      expect(
        full.copyWith(initialExpandDepth: () => null).initialExpandDepth,
        isNull,
      );
      expect(full.copyWith(chunkSize: () => null).chunkSize, isNull);
      expect(
        full.copyWith(rowActionsBuilder: () => null).rowActionsBuilder,
        isNull,
      );
      expect(full.copyWith(rowBuilder: () => null).rowBuilder, isNull);
      expect(full.copyWith(valueBuilder: () => null).valueBuilder, isNull);
      expect(
        full.copyWith(showColorSwatches: false).showColorSwatches,
        isFalse,
      );
      expect(
        full.copyWith(contextMenuBuilder: () => null).contextMenuBuilder,
        isNull,
      );
      expect(full.copyWith(onLinkTap: () => null).onLinkTap, isNull);
      expect(full.copyWith(onNodeTap: () => null).onNodeTap, isNull);
      expect(
        full.copyWith(scrollController: () => null).scrollController,
        isNull,
      );
      expect(
        full
            .copyWith(horizontalScrollController: () => null)
            .horizontalScrollController,
        isNull,
      );
      expect(full.copyWith(scrollPhysics: () => null).scrollPhysics, isNull);
      expect(full.copyWith(padding: () => null).padding, isNull);
      expect(full.copyWith(copyIndent: () => null).copyIndent, isNull);
      expect(
        full.copyWith(fullValueBuilder: () => null).fullValueBuilder,
        isNull,
      );
      expect(
        full.copyWith(valueEditorBuilder: () => null).valueEditorBuilder,
        isNull,
      );
      expect(
        full.copyWith(noMatchesBuilder: () => null).noMatchesBuilder,
        isNull,
      );

      // Setting through a getter replaces the value.
      expect(full.copyWith(indentWidth: () => 7).indentWidth, 7);
      expect(full.copyWith(copyIndent: () => '\t').copyIndent, '\t');
    });

    test('JsonTableOptions clears every nullable field', () {
      void onCopy(JsonNode node) {}
      final full = JsonTableOptions(
        targetPath: const ['items', 0],
        valueBuilder: (context, details) => null,
        onCopyValue: onCopy,
        onCopyPath: onCopy,
        copyIndent: '  ',
        durationFormat: (_) => null,
        referenceFormat: (_) => null,
      );
      expect(full.copyWith(durationFormat: () => null).durationFormat, isNull);
      expect(
        full.copyWith(referenceFormat: () => null).referenceFormat,
        isNull,
      );
      expect(full.copyWith().targetPath, ['items', 0]);
      expect(full.copyWith().copyIndent, '  ');

      expect(full.copyWith(targetPath: () => null).targetPath, isNull);
      expect(full.copyWith(valueBuilder: () => null).valueBuilder, isNull);
      expect(
        full.copyWith(showColorSwatches: false).showColorSwatches,
        isFalse,
      );
      expect(full.copyWith(onCopyValue: () => null).onCopyValue, isNull);
      expect(full.copyWith(onCopyPath: () => null).onCopyPath, isNull);
      expect(full.copyWith(copyIndent: () => null).copyIndent, isNull);

      expect(full.copyWith(targetPath: () => const ['a']).targetPath, ['a']);
      expect(full.copyWith(copyIndent: () => '').copyIndent, '');
      // New shared Tree+Table fields replace normally.
      expect(
        full
            .copyWith(copyPathFormats: const [JsonPathFormat.jq])
            .copyPathFormats,
        [JsonPathFormat.jq],
      );
      expect(
        full
            .copyWith(
              selectionBarPlacement: JsonEditorSelectionBarPlacement.floating,
            )
            .selectionBarPlacement,
        JsonEditorSelectionBarPlacement.floating,
      );
      expect(full.copyWith(selectOnRowTap: true).selectOnRowTap, isTrue);
      expect(
        full.copyWith(showColorSwatches: false).showColorSwatches,
        isFalse,
      );
    });

    test('JsonCodeOptions copyWith replaces non-nullable fields', () {
      const base = JsonCodeOptions();
      final copy = base.copyWith(
        indentSpaces: 2,
        showIndentGuides: false,
        autoIndent: false,
        autoClosePairs: false,
        tabIndents: false,
        showLineNumbers: false,
        enableFolding: false,
      );
      expect(copy.showLineNumbers, isFalse);
      expect(copy.enableFolding, isFalse);
      expect(copy, isNot(copy.copyWith(showLineNumbers: true)));
      expect(copy, isNot(copy.copyWith(enableFolding: true)));
      expect(copy.indentSpaces, 2);
      expect(copy.showIndentGuides, isFalse);
      expect(copy.autoIndent, isFalse);
      expect(copy.autoClosePairs, isFalse);
      expect(copy.tabIndents, isFalse);
      expect(base.copyWith(), base);
    });

    test('style models clear nullable fields', () {
      // Palette: every nullable color.
      const color = Color(0xFF112233);
      final palette = JsonEditorPalette.defaults.copyWith(
        background: () => color,
        foreground: () => color,
        actionIcon: () => color,
        matchFill: () => color,
        matchText: () => color,
        currentMatchFill: () => color,
        currentMatchText: () => color,
        selectionBorder: () => color,
        hoverFill: () => color,
        actionBackground: () => color,
        link: () => color,
        error: () => color,
        circularReference: () => color,
      );
      expect(palette.copyWith(background: () => null).background, isNull);
      expect(palette.copyWith(foreground: () => null).foreground, isNull);
      expect(palette.copyWith(actionIcon: () => null).actionIcon, isNull);
      expect(palette.copyWith(matchFill: () => null).matchFill, isNull);
      expect(palette.copyWith(matchText: () => null).matchText, isNull);
      expect(
        palette.copyWith(currentMatchFill: () => null).currentMatchFill,
        isNull,
      );
      expect(
        palette.copyWith(currentMatchText: () => null).currentMatchText,
        isNull,
      );
      expect(
        palette.copyWith(selectionBorder: () => null).selectionBorder,
        isNull,
      );
      expect(palette.copyWith(hoverFill: () => null).hoverFill, isNull);
      expect(
        palette.copyWith(actionBackground: () => null).actionBackground,
        isNull,
      );
      expect(palette.copyWith(link: () => null).link, isNull);
      expect(palette.copyWith(error: () => null).error, isNull);
      expect(
        palette.copyWith(circularReference: () => null).circularReference,
        isNull,
      );
      // Omitting keeps, setting replaces.
      expect(palette.copyWith().background, color);
      expect(
        palette.copyWith(background: () => const Color(0xFF000000)).background,
        const Color(0xFF000000),
      );

      // Metrics font family.
      final metrics = JsonEditorMetrics(fontFamily: 'Mono');
      expect(metrics.copyWith().fontFamily, 'Mono');
      expect(metrics.copyWith(fontFamily: () => null).fontFamily, isNull);
      expect(metrics.copyWith(fontFamily: () => 'Other').fontFamily, 'Other');

      // Guide style color.
      final guides = JsonEditorGuideStyle(color: color);
      expect(guides.copyWith().color, color);
      expect(guides.copyWith(color: () => null).color, isNull);

      // Token styles: every override.
      const style = TextStyle(fontWeight: FontWeight.bold);
      final tokens = JsonEditorTokenStyles.defaults.copyWith(
        key: () => style,
        string: () => style,
        number: () => style,
        boolean: () => style,
        nullValue: () => style,
        bracket: () => style,
        link: () => style,
        circularReference: () => style,
      );
      expect(tokens.copyWith(key: () => null).key, isNull);
      expect(tokens.copyWith(string: () => null).string, isNull);
      expect(tokens.copyWith(number: () => null).number, isNull);
      expect(tokens.copyWith(boolean: () => null).boolean, isNull);
      expect(tokens.copyWith(nullValue: () => null).nullValue, isNull);
      expect(tokens.copyWith(bracket: () => null).bracket, isNull);
      expect(tokens.copyWith(link: () => null).link, isNull);
      expect(
        tokens.copyWith(circularReference: () => null).circularReference,
        isNull,
      );
      expect(tokens.copyWith().key, style);

      // Tree format root label.
      final format = JsonTreeFormat(rootLabel: 'root');
      expect(format.copyWith().rootLabel, 'root');
      expect(format.copyWith(rootLabel: () => null).rootLabel, isNull);
      expect(format.copyWith(rootLabel: () => 'data').rootLabel, 'data');

      // Edit draft key/value.
      final draft = JsonTreeEditDraft(
        key: 'k',
        kind: JsonNodeKind.string,
        value: 'v',
      );
      expect(draft.copyWith().key, 'k');
      expect(draft.copyWith(key: () => null).key, isNull);
      expect(draft.copyWith(value: () => null).value, isNull);
      expect(draft.copyWith(key: () => 'x').key, 'x');
      expect(draft.copyWith(value: () => 3).value, 3);
    });

    test('session collections are unmodifiable views', () {
      final document = JsonDocumentController();
      addTearDown(document.dispose);
      final code = JsonCodeSession(document: document);
      addTearDown(code.dispose);
      expect(code.isDiverged, isFalse);
      expect(code.hasDraft, isFalse);
      expect(() => code.collapsedFolds.add(1), throwsUnsupportedError);
      code.search('x');
      expect(code.searchQuery, 'x');
      code.setSearchOptions(const JsonSearchOptions(caseSensitive: true));
      expect(code.searchOptions.caseSensitive, isTrue);
      code.clearSearch();
      expect(code.searchQuery, '');

      final table = JsonTableSession(document: document);
      addTearDown(table.dispose);
      expect(table.targetId, isNull);
      expect(table.targetPath, isNull);
      expect(table.columns, isEmpty);
      expect(table.sortColumnId, isNull);
      expect(table.sortAscending, isTrue);
      final target = table.selectTarget(const ['items']);
      expect(target.succeeded, isFalse);
      expect(target.failure, JsonTableTargetFailure.notMounted);
      expect(table.targetPath, isNull);
      expect(table.setSort(null).succeeded, isTrue);
      expect(table.setSearchColumn(null).succeeded, isTrue);
      expect(table.sortColumnId, isNull);
      expect(() => table.columns.add(table.columns.first), throwsStateError);
      expect(
        () => table.selectedRowIds.add(const JsonNodeId(1)),
        throwsUnsupportedError,
      );
    });
  });
}
