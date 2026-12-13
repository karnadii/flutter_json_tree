import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_json_tree/flutter_json_tree.dart';
import 'package:flutter_json_tree/src/core/search_matcher.dart';

void main() {
  group('strings, format, and options', () {
    test('all JsonEditorStrings fields are independently settable', () {
      const a = JsonEditorStrings(
        copyValue: 'v',
        copyJson: 'j',
        copyPath: 'p',
        copyPathAsJsonPath: 'pj',
        copyPathAsJavaScript: 'pjs',
        copyPathAsJq: 'pjsq',
        expandSubtree: 'es',
        collapseSubtree: 'cs',
        expandAll: 'ea',
        collapseAll: 'ca',
        collapseToThisDepth: 'ctd',
        expandPath: 'ep',
        select: 's',
        deselect: 'd',
        selectAll: 'sa',
        copySelected: 'csl',
        copySelectedCountTemplate: 'Copy ({count})',
        clearSelection: 'cls',
        copied: 'cd',
        filterToMatches: 'pm',
        selectedCountTemplate: '{count} sel',
        openMenu: 'om',
        property: 'pr',
        properties: 'prs',
        item: 'it',
        items: 'its',
        depth: 'dp',
        expanded: 'ex',
        collapsed: 'cl',
        object: 'ob',
        array: 'ar',
        closingBracket: 'c',
        circularReference: '[cr]',
        noMatches: 'nm',
        loading: 'ld',
        errorTitle: 'et',
        emptyTitle: 'mt',
        searchHint: 'sh',
        clearSearch: 'cs2',
        closeSearch: 'cs3',
        previousMatch: 'pv',
        nextMatch: 'nx',
        caseSensitive: 'case',
        regex: 're',
        wholeWord: 'ww',
        searchError: 'se',
      );
      expect(a.copyValue, 'v');
      expect(a.copyJson, 'j');
      expect(a.copyPath, 'p');
      expect(a.copyPathAsJsonPath, 'pj');
      expect(a.copyPathAsJavaScript, 'pjs');
      expect(a.copyPathAsJq, 'pjsq');
      expect(a.expandSubtree, 'es');
      expect(a.collapseSubtree, 'cs');
      expect(a.expandAll, 'ea');
      expect(a.collapseAll, 'ca');
      expect(a.collapseToThisDepth, 'ctd');
      expect(a.expandPath, 'ep');
      expect(a.select, 's');
      expect(a.deselect, 'd');
      expect(a.selectAll, 'sa');
      expect(a.copySelected, 'csl');
      expect(a.copySelectedCount(4), 'Copy (4)');
      expect(a.clearSelection, 'cls');
      expect(a.copied, 'cd');
      expect(a.filterToMatches, 'pm');
      expect(a.selectedCount(3), '3 sel');
      expect(a.openMenu, 'om');
      expect(a.property, 'pr');
      expect(a.properties, 'prs');
      expect(a.item, 'it');
      expect(a.items, 'its');
      expect(a.depth, 'dp');
      expect(a.expanded, 'ex');
      expect(a.collapsed, 'cl');
      expect(a.object, 'ob');
      expect(a.array, 'ar');
      expect(a.closingBracket, 'c');
      expect(a.circularReference, '[cr]');
      expect(a.noMatches, 'nm');
      expect(a.loading, 'ld');
      expect(a.errorTitle, 'et');
      expect(a.emptyTitle, 'mt');
      expect(a.searchHint, 'sh');
      expect(a.clearSearch, 'cs2');
      expect(a.closeSearch, 'cs3');
      expect(a.previousMatch, 'pv');
      expect(a.nextMatch, 'nx');
      expect(a.caseSensitive, 'case');
      expect(a.regex, 're');
      expect(a.wholeWord, 'ww');
      expect(a.searchError, 'se');
      expect(a.hashCode, isA<int>());
      expect(a == JsonEditorStrings.defaults, isFalse);
      expect(
        JsonEditorStrings.defaults.copySelectedCount(2),
        'Copy selected (2)',
      );
    });

    test('JsonTreeFormat value semantics, copyWith, and lerp', () {
      const a = JsonTreeFormat(
        showBrackets: false,
        showArrayIndices: false,
        quoteKeys: true,
        keyValueSeparator: ': ',
        rootLabel: 'root',
      );
      expect(
        a,
        const JsonTreeFormat(
          showBrackets: false,
          showArrayIndices: false,
          quoteKeys: true,
          keyValueSeparator: ': ',
          rootLabel: 'root',
        ),
      );
      expect(a.hashCode, isA<int>());
      expect(a == JsonTreeFormat.defaults, isFalse);
      expect(a.copyWith(clearRootLabel: true).rootLabel, isNull);
      expect(a.copyWith(quoteKeys: false).rootLabel, 'root');
      expect(JsonTreeFormat.lerp(a, JsonTreeFormat.defaults, 0.2), a);
      expect(
        JsonTreeFormat.lerp(a, JsonTreeFormat.defaults, 0.8),
        JsonTreeFormat.defaults,
      );
    });

    test('search options value semantics', () {
      const a = JsonTreeSearchOptions(
        caseSensitive: true,
        regex: true,
        wholeWord: true,
      );
      expect(a.copyWith(caseSensitive: false).caseSensitive, isFalse);
      expect(a.toString(), contains('caseSensitive'));
      expect(
        a,
        const JsonTreeSearchOptions(
          caseSensitive: true,
          regex: true,
          wholeWord: true,
        ),
      );
      expect(a.hashCode, isA<int>());
      expect(a == JsonTreeSearchOptions.defaults, isFalse);
    });

    test('localization delegate', () {
      const strings = JsonEditorStrings(copied: 'ok');
      const delegate = JsonEditorStringsDelegate(strings);
      expect(delegate.isSupported(const Locale('id')), isTrue);
      expect(delegate.load(const Locale('id')), completion(strings));
      expect(
        delegate.shouldReload(const JsonEditorStringsDelegate(strings)),
        isFalse,
      );
      expect(
        delegate.shouldReload(
          const JsonEditorStringsDelegate(JsonEditorStrings()),
        ),
        isTrue,
      );
    });
  });

  group('core edge cases', () {
    test('empty document and node invariants', () {
      final empty = JsonDocument(const []);
      expect(empty.isEmpty, isTrue);
      expect(empty.isNotEmpty, isFalse);
      expect(empty.root, isNull);
      expect(empty.nodeById(const JsonNodeId(0)), isNull);
      expect(
        empty.childrenOf(
          const JsonNode(
            id: JsonNodeId(0),
            kind: JsonNodeKind.nullValue,
            depth: 0,
            path: r'$',
          ),
        ),
        isEmpty,
      );
    });

    test('node kind and bracket accessors', () {
      final node = JsonDocument.parse({'a': 1}).nodes[1];
      expect(node.key, 'a');
      expect(node.isObject, isFalse);
      expect(node.isArray, isFalse);
      expect(node.isCircularReference, isFalse);
      expect(node.openBracket, '');
      final arr = JsonDocument.parse([1]).nodes.first;
      expect(arr.isArray, isTrue);
      expect(arr.openBracket, '[');
      expect(arr.closeBracket, ']');
      final closing = JsonDocument.parse([1]).nodes.last;
      expect(closing.closesObject, isFalse);
      expect(closing.closeBracket, ']');
      final objClose = JsonDocument.parse({'a': 1}).nodes.last;
      expect(objClose.closesObject, isTrue);
    });

    test('parser rejects unsupported input and decodes strings', () {
      expect(() => JsonDocument.parse(DateTime.now()), throwsArgumentError);
      expect(JsonDocument.parse('{"a":1}').root!.isObject, isTrue);
      expect(
        () => JsonDocument.parse({'a': 1}, maxDepth: -1),
        throwsFormatException,
      );
    });

    test('encoder handles unknown primitives', () {
      final node = JsonNode(
        id: const JsonNodeId(0),
        kind: JsonNodeKind.nullValue,
        depth: 0,
        path: r'$',
        value: DateTime(2020),
      );
      expect(JsonDocument([node]).encodeNode(node), isA<String>());
    });
  });

  group('painter and selection edge values', () {
    test('guide style metrics and equality branches', () {
      const a = JsonTreeGuideStyle(
        visible: true,
        pattern: JsonTreeGuidePattern.solid,
      );
      expect(
        a ==
            const JsonTreeGuideStyle(
              visible: true,
              pattern: JsonTreeGuidePattern.solid,
            ),
        isTrue,
      );
      expect(JsonTreeGuideStyle.lerp(a, a, 0.5), a);
    });
  });

  group('search matcher', () {
    test('honors an already-lowercased fast-path input', () {
      const matcher = SearchMatcher(
        strings: JsonEditorStrings.defaults,
        showBrackets: true,
      );
      expect(
        matcher.matchesText(
          'ABC',
          fastPath: true,
          lowerQuery: 'abc',
          textAlreadyLowercased: true,
        ),
        isFalse,
      );
      expect(
        matcher.matchesText('ABC', fastPath: true, lowerQuery: 'abc'),
        isTrue,
      );
    });
  });
}
