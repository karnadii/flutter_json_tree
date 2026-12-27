import 'package:meta/meta.dart';

import '../core/json_diff.dart' show JsonDiffKind;
import '../core/json_duplicate_key.dart';
import '../core/json_syntax_error.dart';
import 'json_tree_edit_strings.dart';

/// Localizable strings used by `JsonTree`.
///
/// This is a pure data class with no Flutter dependency so the core search
/// matcher can build searchable text from localized labels. To integrate with
/// Flutter's `Localizations` lookup, use `JsonEditorStringsDelegate`.
@immutable
class JsonEditorStrings {
  /// Creates a [JsonEditorStrings] with the given labels.
  const JsonEditorStrings({
    this.copyValue = 'Copy Value',
    this.copyKey = 'Copy key',
    this.copyJson = 'Copy JSON',
    this.copyRow = 'Copy row',
    this.copyPath = 'Copy JSON Path',
    this.copyPathAsJsonPath = 'Copy path (JSONPath)',
    this.copyPathAsJavaScript = 'Copy path (JavaScript)',
    this.copyPathAsJq = 'Copy path (jq)',
    this.expandSubtree = 'Expand subtree',
    this.collapseSubtree = 'Collapse subtree',
    this.expandAll = 'Expand all',
    this.collapseAll = 'Collapse all',
    this.collapseToThisDepth = 'Collapse to this level',
    this.expandPath = 'Expand path to node',
    this.select = 'Select',
    this.deselect = 'Deselect',
    this.copySelected = 'Copy selected',
    this.copySelectedCountTemplate = 'Copy selected ({count})',
    this.clearSelection = 'Clear selection',
    this.selectAll = 'Select all',
    this.copied = 'Copied',
    this.filterToMatches = 'Show only matches',
    this.openMenu = 'Open context menu',
    this.showFullValue = 'Show full value',
    this.close = 'Close',
    this.fullValueTruncatedTemplate =
        'Showing the first {shown} of {total} characters. '
        'Copy copies the full value.',
    this.property = 'property',
    this.properties = 'properties',
    this.item = 'item',
    this.items = 'items',
    this.depth = 'depth',
    this.expanded = 'expanded',
    this.collapsed = 'collapsed',
    this.object = 'object',
    this.array = 'array',
    this.closingBracket = 'close',
    this.circularReference = '[Circular Reference]',
    this.noMatches = 'No matches',
    this.loading = 'Loading JSON…',
    this.errorTitle = 'Unable to display JSON',
    this.emptyTitle = 'No JSON data',
    this.searchHint = 'Search key or value…',
    this.clearSearch = 'Clear search',
    this.closeSearch = 'Close search',
    this.previousMatch = 'Previous match',
    this.nextMatch = 'Next match',
    this.caseSensitive = 'Case sensitive',
    this.regex = 'Regex',
    this.wholeWord = 'Whole word',
    this.searchError = 'Invalid pattern',
    this.matchCountTemplate = '{current} of {total}',
    this.selectedCountTemplate = '{count} selected',
    this.nestedJsonBadge = 'JSON',
    this.chunkRangeTemplate = '{start} … {end}',
    this.chunkEntriesLabel = 'entries',
    this.nextProblem = 'Next problem',
    this.previousProblem = 'Previous problem',
    this.treeMode = 'Tree',
    this.codeMode = 'Code',
    this.tableEmpty = 'No rows to display',
    this.tableMissing = 'Missing value',
    this.copyFailed = 'Copy failed',
    this.draftOutdated = 'Document changed since this draft began.',
    this.expandEditor = 'Expand editor',
    this.collapseEditor = 'Collapse editor',
    this.tableMode = 'Table',
    this.tableUnavailable = 'Table view needs an array of objects.',
    this.tableRowIndexHeader = '#',
    this.formatJson = 'Format',
    this.minifyJson = 'Minify',
    this.invalidJson = 'Invalid JSON',
    this.find = 'Find',
    this.more = 'More',
    this.undoTyping = 'Undo typing',
    this.undoDocumentChange = 'Undo document change',
    this.pendingDraft = 'Pending draft',
    this.revert = 'Revert',
    this.codePendingDraft = 'Code has an unapplied draft',
    this.replaceWithDraft = 'Replace document with draft',
    this.replaceWithDraftMessage = 'The document changed since this draft began. Replacing it discards those changes.',
    this.codeSearchHint = 'Find in code…',
    this.tableSearchHint = 'Find in table…',
    this.selectRowTemplate = 'Select row {index}',
    this.selectAllRows = 'Select all rows',
    this.tableSearchAllColumns = 'All columns',
    this.tableHiddenColumnsTemplate = '+{count} hidden',
    this.tableReplaceRejectedTemplate =
        'Cannot replace in row {row}, column {column}',
    this.tableBulkRejected = 'Cannot apply this change to every selected row.',
    this.validJson = 'Valid JSON',
    this.codeLineColumnTemplate = 'Ln {line}, Col {column}',
    this.line = 'line',
    this.lines = 'lines',
    this.tableShownTemplate = '{count} shown',
    this.duplicateKey = 'Duplicate key',
    this.duplicateKeyTemplate = '"{key}" appears more than once ({position}). Only its last value is kept.',
    this.duplicateKeysTemplate = '{count} repeated keys, the first is "{key}" ({position}). Only the last value of each is kept.',
    this.openLink = 'Open link',
    this.emptyHint = 'Start with an object or an array, or paste JSON.',
    this.codeHint = 'Type or paste JSON',
    this.repair = 'Repair',
    this.repairedTemplate =
        'Repaired {count} places. Check the text before you apply it.',
    this.repairedOne = 'Repaired 1 place. Check the text before you apply it.',
    this.repairFailed = 'This text cannot be repaired automatically.',
    this.noDifferences = 'No differences',
    this.syntaxErrorTemplates = const {},
    this.checkingJson = 'Checking JSON…',
    this.suggestionOne = '1 suggestion',
    this.suggestionsTemplate = '{count} suggestions',
    this.differenceOne = '1 difference',
    this.differencesTemplate = '{count} differences',
    this.currentDifferenceTemplate = '{current} of {count} differences',
    this.nextDifference = 'Next difference',
    this.previousDifference = 'Previous difference',
    this.added = 'Added',
    this.removed = 'Removed',
    this.changed = 'Changed',
    this.hasDifferencesInside = 'Differences inside',
    this.exportCsv = 'Export CSV',
    this.csvDelimiter = 'Separator',
    this.csvComma = 'Comma',
    this.csvSemicolon = 'Semicolon',
    this.csvTab = 'Tab',
    this.csvVerticalBar = 'Vertical bar',
    this.csvHeader = 'First line has the column names',
    this.csvNestedColumns = 'Nested objects get their own columns',
    this.columnWider = 'Make the column wider',
    this.columnNarrower = 'Make the column narrower',
    this.columnFit = 'Fit the column to its content',
    this.copyPathAsJsonPointer = 'Copy path (JSON Pointer)',
    this.copyPathAsJsonPointerFragment = 'Copy path (#/ JSON Pointer)',
    this.goToReference = 'Go to reference',
    this.referenceNotFound = 'Nothing is at this reference',
    this.edit = JsonEditorEditStrings.defaults,
  });

  /// Tooltip for the action that copies a primitive value.
  final String copyValue;

  /// Menu label for copying an object property key.
  final String copyKey;

  /// Tooltip for the action that copies a complete collection subtree.
  final String copyJson;

  /// Label for copying the active table row.
  final String copyRow;

  /// Tooltip for the action that copies the node's JSONPath.
  final String copyPath;

  /// Menu label for copying the path as JSONPath.
  final String copyPathAsJsonPath;

  /// Menu label for copying the path as a JavaScript accessor.
  final String copyPathAsJavaScript;

  /// Menu label for copying the path as a jq filter.
  final String copyPathAsJq;

  /// Label for expanding a collection subtree.
  final String expandSubtree;

  /// Label for collapsing a collection subtree.
  final String collapseSubtree;

  /// Label for expanding every collection.
  final String expandAll;

  /// Label for collapsing every collection.
  final String collapseAll;

  /// Label for collapsing collections at or deeper than the focused level.
  final String collapseToThisDepth;

  /// Label for expanding all ancestors of a node.
  final String expandPath;

  /// Label for selecting a row.
  final String select;

  /// Label for deselecting a row.
  final String deselect;

  /// Label for copying all selected rows.
  final String copySelected;

  /// Template for [copySelectedCount], using the `{count}` placeholder.
  final String copySelectedCountTemplate;

  /// Tooltip and label for clearing the active selection.
  final String clearSelection;

  /// Tooltip and label for selecting all rows.
  final String selectAll;

  /// Announcement made after a value, path, or selection is copied.
  final String copied;

  /// Label for the search-bar toggle that hides non-matching branches.
  final String filterToMatches;

  /// Accessibility label for the row's open-context-menu action.
  final String openMenu;

  /// Menu label for opening the full value of a primitive node.
  final String showFullValue;

  /// Label for closing a dialog or popup.
  final String close;

  /// Template for the note shown when a full value preview is truncated,
  /// using `{shown}` and `{total}` placeholders.
  final String fullValueTruncatedTemplate;

  /// Singular label for an object member.
  final String property;

  /// Plural label for object members.
  final String properties;

  /// Singular label for an array element.
  final String item;

  /// Plural label for array elements.
  final String items;

  /// Accessibility prefix describing nesting depth.
  final String depth;

  /// Accessibility state for an expanded collection.
  final String expanded;

  /// Accessibility state for a collapsed collection.
  final String collapsed;

  /// Accessibility description for a JSON object.
  final String object;

  /// Accessibility description for a JSON array.
  final String array;

  /// Accessibility description for a closing bracket.
  final String closingBracket;

  /// Label displayed and searched for circular-reference sentinel rows.
  final String circularReference;

  /// Message shown when a filter has no visible matches.
  final String noMatches;

  /// Message shown while JSON is being parsed in a background isolate.
  final String loading;

  /// Heading shown when parsing fails.
  final String errorTitle;

  /// Heading shown when the document has no rows.
  final String emptyTitle;

  /// Hint text for the default search bar.
  final String searchHint;

  /// Tooltip for the search bar's clear button.
  final String clearSearch;

  /// Tooltip for the search bar's close button.
  final String closeSearch;

  /// Tooltip for the previous-search-match action.
  final String previousMatch;

  /// Tooltip for the next-search-match action.
  final String nextMatch;

  /// Label for the case-sensitive search option.
  final String caseSensitive;

  /// Label for the regular-expression search option.
  final String regex;

  /// Label for the whole-word search option.
  final String wholeWord;

  /// Label shown when a regular expression is invalid.
  final String searchError;

  /// Template for [matchCount], using `{current}` and `{total}` placeholders.
  final String matchCountTemplate;

  /// Template for [selectedCount], using the `{count}` placeholder.
  final String selectedCountTemplate;

  /// Badge shown after a string value that contains parsed nested JSON.
  final String nestedJsonBadge;

  /// Template for a chunked range label, using `{start}` and `{end}`.
  final String chunkRangeTemplate;

  /// Word used inside an object chunk range label (for example `entries`).
  final String chunkEntriesLabel;

  /// Menu label for jumping to the next schema problem.
  final String nextProblem;

  /// Menu label for jumping to the previous schema problem.
  final String previousProblem;

  /// Label for the tree view mode.
  final String treeMode;

  /// Label for the code (text) view mode.
  final String codeMode;

  /// Shown for an empty table.
  final String tableEmpty;

  /// Accessible label for a missing table cell.
  final String tableMissing;

  /// Feedback when writing to the clipboard fails.
  final String copyFailed;

  /// Shown when a draft no longer matches its source document.
  final String draftOutdated;

  /// Opens the multiline cell editor.
  final String expandEditor;

  /// Returns to the inline cell editor.
  final String collapseEditor;

  /// Label for the table view mode.
  final String tableMode;

  /// Shown when table mode has no array of objects to tabulate.
  final String tableUnavailable;

  /// Header label of the table's leading row-number column.
  final String tableRowIndexHeader;

  ///

  /// Button pretty-printing JSON in code mode.
  final String formatJson;

  /// Button compacting JSON in code mode.
  final String minifyJson;

  /// Prefix for invalid-JSON errors in code mode.
  final String invalidJson;

  /// Label for opening Find where it is supported.
  final String find;

  /// Label for the overflow menu holding commands that do not fit.
  final String more;

  /// Label for undoing local typing in a code draft.
  final String undoTyping;

  /// Label for undoing a committed document change.
  final String undoDocumentChange;

  /// Indicator shown when a code draft has not been applied.
  final String pendingDraft;

  /// Label for discarding a code draft and restoring the document text
  /// (the Code editor stays open, unlike a Cancel that ends an edit).
  final String revert;

  /// Semantics label and tooltip for the pending-draft indicator dot on
  /// the Code segment of the mode toggle.
  final String codePendingDraft;

  /// Action replacing a stale but valid code draft over the document.
  final String replaceWithDraft;

  /// Confirmation message for [replaceWithDraft].
  final String replaceWithDraftMessage;

  /// Hint text for the Code pane's Find field.
  final String codeSearchHint;

  /// Hint text for the Table pane's Find field.
  final String tableSearchHint;

  /// Template for [selectRowLabel], using the `{index}` placeholder.
  final String selectRowTemplate;

  /// Label for selecting every (filtered) table row.
  final String selectAllRows;

  /// Scope label covering every displayed table column.
  final String tableSearchAllColumns;

  /// Template for [tableHiddenColumns], using the `{count}` placeholder.
  final String tableHiddenColumnsTemplate;

  /// Template for [tableReplaceRejected], using `{row}` and `{column}`.
  final String tableReplaceRejectedTemplate;

  /// Shown when a bulk table change is denied for a selected row.
  final String tableBulkRejected;

  /// Status-bar indicator shown when the Code text is valid JSON.
  final String validJson;

  /// Template for [codeLineColumn], using `{line}` and `{column}`.
  final String codeLineColumnTemplate;

  /// Singular noun for one line of Code text.
  final String line;

  /// Plural noun for lines of Code text.
  final String lines;

  /// Template for [tableShownCount], using the `{count}` placeholder.
  final String tableShownTemplate;

  /// Code status-bar label while the draft repeats an object key.
  final String duplicateKey;

  /// Template for [duplicateKeysWarning] with one repeated key, using `{key}`
  /// and `{position}` (see [codeLineColumn]).
  final String duplicateKeyTemplate;

  /// Template for [duplicateKeysWarning] with several repeated keys, using
  /// `{count}`, `{key}`, and `{position}`.
  final String duplicateKeysTemplate;

  /// Screen-reader action that opens the link in a Tree row.
  final String openLink;

  /// Text under [emptyTitle] when the empty document can be edited.
  final String emptyHint;

  /// Hint shown in the Code editor of an empty document.
  final String codeHint;

  /// Button that turns almost-valid JSON into JSON.
  final String repair;

  /// Template for [repaired] with several repaired places, using `{count}`.
  final String repairedTemplate;

  /// [repaired] with one repaired place.
  final String repairedOne;

  /// Shown when the text is too far from JSON to repair.
  final String repairFailed;

  /// Shown when two compared documents hold the same data.
  final String noDifferences;

  /// Templates for [syntaxError], using the `{token}` placeholder.
  ///
  /// A code without a template has an English message.
  final Map<JsonSyntaxErrorCode, String> syntaxErrorTemplates;

  /// Shown in place of [validJson] until a large text in Code is checked.
  final String checkingJson;

  /// [suggestionCount] for one suggestion.
  final String suggestionOne;

  /// Template for [suggestionCount], using the `{count}` placeholder.
  final String suggestionsTemplate;

  /// [differenceCount] for one difference.
  final String differenceOne;

  /// Template for [differenceCount], using the `{count}` placeholder.
  final String differencesTemplate;

  /// Template for [currentDifference], using `{current}` and `{count}`.
  final String currentDifferenceTemplate;

  /// Tooltip for moving to the next difference between two documents.
  final String nextDifference;

  /// Tooltip for moving to the previous difference.
  final String previousDifference;

  /// Name of a node that only the second document has.
  final String added;

  /// Name of a node that only the first document has.
  final String removed;

  /// Name of a node with another value in the other document.
  final String changed;

  /// Spoken for a closed object or array that contains differences.
  final String hasDifferencesInside;

  /// Command and title of the CSV export window.
  final String exportCsv;

  /// Heading of the choice between comma, semicolon, tab, and vertical bar in
  /// the CSV windows.
  final String csvDelimiter;

  /// A comma between CSV cells.
  final String csvComma;

  /// A semicolon between CSV cells.
  final String csvSemicolon;

  /// A tab between CSV cells.
  final String csvTab;

  /// A vertical bar between CSV cells.
  final String csvVerticalBar;

  /// Checkbox for a CSV header.
  final String csvHeader;

  /// Checkbox of the CSV export for columns like `address.city`.
  final String csvNestedColumns;

  /// Screen reader action on a table header.
  final String columnWider;

  /// Screen reader action on a table header.
  final String columnNarrower;

  /// Screen reader action on a table header.
  final String columnFit;

  /// Copies the path as a JSON Pointer.
  final String copyPathAsJsonPointer;

  /// Copies the path as a JSON Pointer that starts with `#`.
  final String copyPathAsJsonPointerFragment;

  /// Shows the node that a reference such as `#/users/0` names.
  final String goToReference;

  /// Shown when a reference names no node.
  final String referenceNotFound;

  /// Labels for the editing UI.
  final JsonEditorEditStrings edit;

  /// The default English labels.
  static const JsonEditorStrings defaults = JsonEditorStrings();

  /// Returns the label for a chunked range row (for example `[0 … 99]` for
  /// arrays or `{entries maple … oak}` for objects).
  ///
  /// An object shows its [firstKey] and [lastKey] in the range, or the
  /// positions [start] and [end] without them.
  String chunkRangeLabel({
    required bool isObject,
    required int start,
    required int end,
    String? firstKey,
    String? lastKey,
  }) {
    if (!isObject) return '[${_chunkRange('$start', '$end')}]';
    if (firstKey == null || lastKey == null) {
      return '{$chunkEntriesLabel ${_chunkRange('$start', '$end')}}';
    }
    final keys = start == end
        ? _shortKey(firstKey)
        : _chunkRange(_shortKey(firstKey), _shortKey(lastKey));
    return '{$chunkEntriesLabel $keys}';
  }

  /// Fills both placeholders at once, since a key can hold `{end}` itself.
  String _chunkRange(String start, String end) =>
      chunkRangeTemplate.replaceAllMapped(
        RegExp(r'\{(start|end)\}'),
        (match) => match[1] == 'start' ? start : end,
      );

  static String _shortKey(String key) {
    final line = key.replaceAll(RegExp(r'\s+'), ' ');
    return line.length <= 24
        ? line
        : '${String.fromCharCodes(line.runes.take(23))}…';
  }

  /// Returns the singular or plural label for [count] children.
  String childrenLabel({required bool isObject, required int count}) {
    if (isObject) {
      return count == 1 ? property : properties;
    }
    return count == 1 ? item : items;
  }

  /// Returns the formatted match position label (for example `1 of 4`).
  String matchCount({required int current, required int total}) =>
      matchCountTemplate
          .replaceAll('{current}', '$current')
          .replaceAll('{total}', '$total');

  /// Returns the formatted selection summary label (for example `3 selected`).
  String selectedCount(int count) =>
      selectedCountTemplate.replaceAll('{count}', '$count');

  /// Returns the context-menu label for copying [count] selected rows (for
  /// example `Copy selected (3)`).
  String copySelectedCount(int count) =>
      copySelectedCountTemplate.replaceAll('{count}', '$count');

  /// Returns the accessibility label for selecting the table row at
  /// 1-based [index].
  String selectRowLabel(int index) =>
      selectRowTemplate.replaceAll('{index}', '$index');

  /// Returns the label for [count] columns hidden by the table cap.
  String tableHiddenColumns(int count) =>
      tableHiddenColumnsTemplate.replaceAll('{count}', '$count');

  /// Returns the rejection message naming the offending table cell at
  /// 1-based [row] in [column].
  String tableReplaceRejected({required int row, required String column}) =>
      tableReplaceRejectedTemplate
          .replaceAll('{row}', '$row')
          .replaceAll('{column}', column);

  /// Returns the truncated-preview note for [shown] of [total] characters.
  String fullValueTruncated({required int shown, required int total}) =>
      fullValueTruncatedTemplate
          .replaceAll('{shown}', '$shown')
          .replaceAll('{total}', '$total');

  /// Returns the Code status-bar caret position (for example `Ln 3, Col 5`).
  String codeLineColumn({required int line, required int column}) =>
      codeLineColumnTemplate
          .replaceAll('{line}', '$line')
          .replaceAll('{column}', '$column');

  /// Says what is wrong in text that is not JSON.
  String syntaxError(JsonSyntaxError error) => error.describe(
    syntaxErrorTemplates[error.code] ?? JsonSyntaxError.messages[error.code]!,
  );

  /// Spoken when the list of suggestions opens, for [count] of at least one.
  String suggestionCount(int count) => count == 1
      ? suggestionOne
      : suggestionsTemplate.replaceAll('{count}', '$count');

  /// How many differences two documents have, for [count] of at least one.
  String differenceCount(int count) => count == 1
      ? differenceOne
      : differencesTemplate.replaceAll('{count}', '$count');

  /// The position among [count] differences; [current] starts at one.
  String currentDifference({required int current, required int count}) =>
      currentDifferenceTemplate
          .replaceAll('{current}', '$current')
          .replaceAll('{count}', '$count');

  /// The name of a kind of difference.
  String differenceName(JsonDiffKind kind) => switch (kind) {
    JsonDiffKind.added => added,
    JsonDiffKind.removed => removed,
    JsonDiffKind.changed => changed,
  };

  /// The notice after a repair of [count] places.
  String repaired(int count) => count == 1
      ? repairedOne
      : repairedTemplate.replaceAll('{count}', '$count');

  /// Returns the warning for source text that repeats object [keys].
  ///
  /// [keys] must not be empty.
  String duplicateKeysWarning(List<JsonDuplicateKey> keys) {
    final first = keys.first;
    final key = first.key.length > 40
        ? '${String.fromCharCodes(first.key.runes.take(40))}…'
        : first.key;
    // The key goes in last: it is the only part that may contain braces.
    return (keys.length == 1 ? duplicateKeyTemplate : duplicateKeysTemplate)
        .replaceAll('{count}', keys.length < 100 ? '${keys.length}' : '100+')
        .replaceAll(
          '{position}',
          codeLineColumn(line: first.line, column: first.column),
        )
        .replaceAll('{key}', key);
  }

  /// Returns the Code status-bar line count (for example `1 line`).
  String codeLineCount(int count) => '$count ${count == 1 ? line : lines}';

  /// Returns the Table status-bar filtered-row count (for example `2 shown`).
  String tableShownCount(int count) =>
      tableShownTemplate.replaceAll('{count}', '$count');

  /// Creates a copy with selected fields replaced.
  JsonEditorStrings copyWith({
    String? copyValue,
    String? copyKey,
    String? copyJson,
    String? copyRow,
    String? copyPath,
    String? copyPathAsJsonPath,
    String? copyPathAsJavaScript,
    String? copyPathAsJq,
    String? expandSubtree,
    String? collapseSubtree,
    String? expandAll,
    String? collapseAll,
    String? collapseToThisDepth,
    String? expandPath,
    String? select,
    String? deselect,
    String? copySelected,
    String? copySelectedCountTemplate,
    String? clearSelection,
    String? selectAll,
    String? copied,
    String? filterToMatches,
    String? openMenu,
    String? showFullValue,
    String? close,
    String? fullValueTruncatedTemplate,
    String? property,
    String? properties,
    String? item,
    String? items,
    String? depth,
    String? expanded,
    String? collapsed,
    String? object,
    String? array,
    String? closingBracket,
    String? circularReference,
    String? noMatches,
    String? loading,
    String? errorTitle,
    String? emptyTitle,
    String? searchHint,
    String? clearSearch,
    String? closeSearch,
    String? previousMatch,
    String? nextMatch,
    String? caseSensitive,
    String? regex,
    String? wholeWord,
    String? searchError,
    String? matchCountTemplate,
    String? selectedCountTemplate,
    String? nestedJsonBadge,
    String? chunkRangeTemplate,
    String? chunkEntriesLabel,
    String? nextProblem,
    String? previousProblem,
    String? treeMode,
    String? codeMode,
    String? tableEmpty,
    String? tableMissing,
    String? copyFailed,
    String? draftOutdated,
    String? expandEditor,
    String? collapseEditor,
    String? tableMode,
    String? tableUnavailable,
    String? tableRowIndexHeader,
    String? formatJson,
    String? minifyJson,
    String? invalidJson,
    String? find,
    String? more,
    String? undoTyping,
    String? undoDocumentChange,
    String? pendingDraft,
    String? revert,
    String? codePendingDraft,
    String? replaceWithDraft,
    String? replaceWithDraftMessage,
    String? codeSearchHint,
    String? tableSearchHint,
    String? selectRowTemplate,
    String? selectAllRows,
    String? tableSearchAllColumns,
    String? tableHiddenColumnsTemplate,
    String? tableReplaceRejectedTemplate,
    String? tableBulkRejected,
    String? validJson,
    String? codeLineColumnTemplate,
    String? line,
    String? lines,
    String? tableShownTemplate,
    String? duplicateKey,
    String? duplicateKeyTemplate,
    String? duplicateKeysTemplate,
    String? openLink,
    String? emptyHint,
    String? codeHint,
    String? repair,
    String? repairedTemplate,
    String? repairedOne,
    String? repairFailed,
    String? noDifferences,
    Map<JsonSyntaxErrorCode, String>? syntaxErrorTemplates,
    String? checkingJson,
    String? suggestionOne,
    String? suggestionsTemplate,
    String? differenceOne,
    String? differencesTemplate,
    String? currentDifferenceTemplate,
    String? nextDifference,
    String? previousDifference,
    String? added,
    String? removed,
    String? changed,
    String? hasDifferencesInside,
    String? exportCsv,
    String? csvDelimiter,
    String? csvComma,
    String? csvSemicolon,
    String? csvTab,
    String? csvVerticalBar,
    String? csvHeader,
    String? csvNestedColumns,
    String? columnWider,
    String? columnNarrower,
    String? columnFit,
    String? copyPathAsJsonPointer,
    String? copyPathAsJsonPointerFragment,
    String? goToReference,
    String? referenceNotFound,
    JsonEditorEditStrings? edit,
  }) {
    return JsonEditorStrings(
      copyValue: copyValue ?? this.copyValue,
      copyKey: copyKey ?? this.copyKey,
      copyJson: copyJson ?? this.copyJson,
      copyRow: copyRow ?? this.copyRow,
      copyPath: copyPath ?? this.copyPath,
      copyPathAsJsonPath: copyPathAsJsonPath ?? this.copyPathAsJsonPath,
      copyPathAsJavaScript: copyPathAsJavaScript ?? this.copyPathAsJavaScript,
      copyPathAsJq: copyPathAsJq ?? this.copyPathAsJq,
      expandSubtree: expandSubtree ?? this.expandSubtree,
      collapseSubtree: collapseSubtree ?? this.collapseSubtree,
      expandAll: expandAll ?? this.expandAll,
      collapseAll: collapseAll ?? this.collapseAll,
      collapseToThisDepth: collapseToThisDepth ?? this.collapseToThisDepth,
      expandPath: expandPath ?? this.expandPath,
      select: select ?? this.select,
      deselect: deselect ?? this.deselect,
      copySelected: copySelected ?? this.copySelected,
      copySelectedCountTemplate:
          copySelectedCountTemplate ?? this.copySelectedCountTemplate,
      clearSelection: clearSelection ?? this.clearSelection,
      selectAll: selectAll ?? this.selectAll,
      copied: copied ?? this.copied,
      filterToMatches: filterToMatches ?? this.filterToMatches,
      openMenu: openMenu ?? this.openMenu,
      showFullValue: showFullValue ?? this.showFullValue,
      close: close ?? this.close,
      fullValueTruncatedTemplate:
          fullValueTruncatedTemplate ?? this.fullValueTruncatedTemplate,
      property: property ?? this.property,
      properties: properties ?? this.properties,
      item: item ?? this.item,
      items: items ?? this.items,
      depth: depth ?? this.depth,
      expanded: expanded ?? this.expanded,
      collapsed: collapsed ?? this.collapsed,
      object: object ?? this.object,
      array: array ?? this.array,
      closingBracket: closingBracket ?? this.closingBracket,
      circularReference: circularReference ?? this.circularReference,
      noMatches: noMatches ?? this.noMatches,
      loading: loading ?? this.loading,
      errorTitle: errorTitle ?? this.errorTitle,
      emptyTitle: emptyTitle ?? this.emptyTitle,
      searchHint: searchHint ?? this.searchHint,
      clearSearch: clearSearch ?? this.clearSearch,
      closeSearch: closeSearch ?? this.closeSearch,
      previousMatch: previousMatch ?? this.previousMatch,
      nextMatch: nextMatch ?? this.nextMatch,
      caseSensitive: caseSensitive ?? this.caseSensitive,
      regex: regex ?? this.regex,
      wholeWord: wholeWord ?? this.wholeWord,
      searchError: searchError ?? this.searchError,
      matchCountTemplate: matchCountTemplate ?? this.matchCountTemplate,
      selectedCountTemplate:
          selectedCountTemplate ?? this.selectedCountTemplate,
      nestedJsonBadge: nestedJsonBadge ?? this.nestedJsonBadge,
      chunkRangeTemplate: chunkRangeTemplate ?? this.chunkRangeTemplate,
      chunkEntriesLabel: chunkEntriesLabel ?? this.chunkEntriesLabel,
      nextProblem: nextProblem ?? this.nextProblem,
      previousProblem: previousProblem ?? this.previousProblem,
      treeMode: treeMode ?? this.treeMode,
      codeMode: codeMode ?? this.codeMode,
      tableEmpty: tableEmpty ?? this.tableEmpty,
      tableMissing: tableMissing ?? this.tableMissing,
      copyFailed: copyFailed ?? this.copyFailed,
      draftOutdated: draftOutdated ?? this.draftOutdated,
      expandEditor: expandEditor ?? this.expandEditor,
      collapseEditor: collapseEditor ?? this.collapseEditor,
      tableMode: tableMode ?? this.tableMode,
      tableUnavailable: tableUnavailable ?? this.tableUnavailable,
      tableRowIndexHeader: tableRowIndexHeader ?? this.tableRowIndexHeader,
      formatJson: formatJson ?? this.formatJson,
      minifyJson: minifyJson ?? this.minifyJson,
      invalidJson: invalidJson ?? this.invalidJson,
      find: find ?? this.find,
      more: more ?? this.more,
      undoTyping: undoTyping ?? this.undoTyping,
      undoDocumentChange: undoDocumentChange ?? this.undoDocumentChange,
      pendingDraft: pendingDraft ?? this.pendingDraft,
      revert: revert ?? this.revert,
      codePendingDraft: codePendingDraft ?? this.codePendingDraft,
      replaceWithDraft: replaceWithDraft ?? this.replaceWithDraft,
      replaceWithDraftMessage:
          replaceWithDraftMessage ?? this.replaceWithDraftMessage,
      codeSearchHint: codeSearchHint ?? this.codeSearchHint,
      tableSearchHint: tableSearchHint ?? this.tableSearchHint,
      selectRowTemplate: selectRowTemplate ?? this.selectRowTemplate,
      selectAllRows: selectAllRows ?? this.selectAllRows,
      tableSearchAllColumns:
          tableSearchAllColumns ?? this.tableSearchAllColumns,
      tableHiddenColumnsTemplate:
          tableHiddenColumnsTemplate ?? this.tableHiddenColumnsTemplate,
      tableReplaceRejectedTemplate:
          tableReplaceRejectedTemplate ?? this.tableReplaceRejectedTemplate,
      tableBulkRejected: tableBulkRejected ?? this.tableBulkRejected,
      validJson: validJson ?? this.validJson,
      codeLineColumnTemplate:
          codeLineColumnTemplate ?? this.codeLineColumnTemplate,
      line: line ?? this.line,
      lines: lines ?? this.lines,
      tableShownTemplate: tableShownTemplate ?? this.tableShownTemplate,
      duplicateKey: duplicateKey ?? this.duplicateKey,
      duplicateKeyTemplate: duplicateKeyTemplate ?? this.duplicateKeyTemplate,
      duplicateKeysTemplate:
          duplicateKeysTemplate ?? this.duplicateKeysTemplate,
      openLink: openLink ?? this.openLink,
      emptyHint: emptyHint ?? this.emptyHint,
      codeHint: codeHint ?? this.codeHint,
      repair: repair ?? this.repair,
      repairedTemplate: repairedTemplate ?? this.repairedTemplate,
      repairedOne: repairedOne ?? this.repairedOne,
      repairFailed: repairFailed ?? this.repairFailed,
      noDifferences: noDifferences ?? this.noDifferences,
      syntaxErrorTemplates: syntaxErrorTemplates ?? this.syntaxErrorTemplates,
      checkingJson: checkingJson ?? this.checkingJson,
      suggestionOne: suggestionOne ?? this.suggestionOne,
      suggestionsTemplate: suggestionsTemplate ?? this.suggestionsTemplate,
      differenceOne: differenceOne ?? this.differenceOne,
      differencesTemplate: differencesTemplate ?? this.differencesTemplate,
      currentDifferenceTemplate:
          currentDifferenceTemplate ?? this.currentDifferenceTemplate,
      nextDifference: nextDifference ?? this.nextDifference,
      previousDifference: previousDifference ?? this.previousDifference,
      added: added ?? this.added,
      removed: removed ?? this.removed,
      changed: changed ?? this.changed,
      hasDifferencesInside: hasDifferencesInside ?? this.hasDifferencesInside,
      exportCsv: exportCsv ?? this.exportCsv,
      csvDelimiter: csvDelimiter ?? this.csvDelimiter,
      csvComma: csvComma ?? this.csvComma,
      csvSemicolon: csvSemicolon ?? this.csvSemicolon,
      csvTab: csvTab ?? this.csvTab,
      csvVerticalBar: csvVerticalBar ?? this.csvVerticalBar,
      csvHeader: csvHeader ?? this.csvHeader,
      csvNestedColumns: csvNestedColumns ?? this.csvNestedColumns,
      columnWider: columnWider ?? this.columnWider,
      columnNarrower: columnNarrower ?? this.columnNarrower,
      columnFit: columnFit ?? this.columnFit,
      copyPathAsJsonPointer:
          copyPathAsJsonPointer ?? this.copyPathAsJsonPointer,
      copyPathAsJsonPointerFragment:
          copyPathAsJsonPointerFragment ?? this.copyPathAsJsonPointerFragment,
      goToReference: goToReference ?? this.goToReference,
      referenceNotFound: referenceNotFound ?? this.referenceNotFound,
      edit: edit ?? this.edit,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsonEditorStrings &&
          copyValue == other.copyValue &&
          copyKey == other.copyKey &&
          copyJson == other.copyJson &&
          copyRow == other.copyRow &&
          copyPath == other.copyPath &&
          copyPathAsJsonPath == other.copyPathAsJsonPath &&
          copyPathAsJavaScript == other.copyPathAsJavaScript &&
          copyPathAsJq == other.copyPathAsJq &&
          expandSubtree == other.expandSubtree &&
          collapseSubtree == other.collapseSubtree &&
          expandAll == other.expandAll &&
          collapseAll == other.collapseAll &&
          collapseToThisDepth == other.collapseToThisDepth &&
          expandPath == other.expandPath &&
          select == other.select &&
          deselect == other.deselect &&
          copySelected == other.copySelected &&
          copySelectedCountTemplate == other.copySelectedCountTemplate &&
          clearSelection == other.clearSelection &&
          selectAll == other.selectAll &&
          copied == other.copied &&
          filterToMatches == other.filterToMatches &&
          openMenu == other.openMenu &&
          showFullValue == other.showFullValue &&
          close == other.close &&
          fullValueTruncatedTemplate == other.fullValueTruncatedTemplate &&
          property == other.property &&
          properties == other.properties &&
          item == other.item &&
          items == other.items &&
          depth == other.depth &&
          expanded == other.expanded &&
          collapsed == other.collapsed &&
          object == other.object &&
          array == other.array &&
          closingBracket == other.closingBracket &&
          circularReference == other.circularReference &&
          noMatches == other.noMatches &&
          loading == other.loading &&
          errorTitle == other.errorTitle &&
          emptyTitle == other.emptyTitle &&
          searchHint == other.searchHint &&
          clearSearch == other.clearSearch &&
          closeSearch == other.closeSearch &&
          previousMatch == other.previousMatch &&
          nextMatch == other.nextMatch &&
          caseSensitive == other.caseSensitive &&
          regex == other.regex &&
          wholeWord == other.wholeWord &&
          searchError == other.searchError &&
          matchCountTemplate == other.matchCountTemplate &&
          selectedCountTemplate == other.selectedCountTemplate &&
          nestedJsonBadge == other.nestedJsonBadge &&
          chunkRangeTemplate == other.chunkRangeTemplate &&
          chunkEntriesLabel == other.chunkEntriesLabel &&
          nextProblem == other.nextProblem &&
          previousProblem == other.previousProblem &&
          treeMode == other.treeMode &&
          codeMode == other.codeMode &&
          tableEmpty == other.tableEmpty &&
          tableMissing == other.tableMissing &&
          copyFailed == other.copyFailed &&
          draftOutdated == other.draftOutdated &&
          expandEditor == other.expandEditor &&
          collapseEditor == other.collapseEditor &&
          tableMode == other.tableMode &&
          tableUnavailable == other.tableUnavailable &&
          tableRowIndexHeader == other.tableRowIndexHeader &&
          formatJson == other.formatJson &&
          minifyJson == other.minifyJson &&
          invalidJson == other.invalidJson &&
          find == other.find &&
          more == other.more &&
          undoTyping == other.undoTyping &&
          undoDocumentChange == other.undoDocumentChange &&
          pendingDraft == other.pendingDraft &&
          revert == other.revert &&
          codePendingDraft == other.codePendingDraft &&
          replaceWithDraft == other.replaceWithDraft &&
          replaceWithDraftMessage == other.replaceWithDraftMessage &&
          codeSearchHint == other.codeSearchHint &&
          tableSearchHint == other.tableSearchHint &&
          selectRowTemplate == other.selectRowTemplate &&
          selectAllRows == other.selectAllRows &&
          tableSearchAllColumns == other.tableSearchAllColumns &&
          tableHiddenColumnsTemplate == other.tableHiddenColumnsTemplate &&
          tableReplaceRejectedTemplate == other.tableReplaceRejectedTemplate &&
          tableBulkRejected == other.tableBulkRejected &&
          validJson == other.validJson &&
          codeLineColumnTemplate == other.codeLineColumnTemplate &&
          line == other.line &&
          lines == other.lines &&
          tableShownTemplate == other.tableShownTemplate &&
          duplicateKey == other.duplicateKey &&
          duplicateKeyTemplate == other.duplicateKeyTemplate &&
          duplicateKeysTemplate == other.duplicateKeysTemplate &&
          openLink == other.openLink &&
          emptyHint == other.emptyHint &&
          codeHint == other.codeHint &&
          repair == other.repair &&
          repairedTemplate == other.repairedTemplate &&
          repairedOne == other.repairedOne &&
          repairFailed == other.repairFailed &&
          noDifferences == other.noDifferences &&
          _sameTemplates(syntaxErrorTemplates, other.syntaxErrorTemplates) &&
          checkingJson == other.checkingJson &&
          suggestionOne == other.suggestionOne &&
          suggestionsTemplate == other.suggestionsTemplate &&
          differenceOne == other.differenceOne &&
          differencesTemplate == other.differencesTemplate &&
          currentDifferenceTemplate == other.currentDifferenceTemplate &&
          nextDifference == other.nextDifference &&
          previousDifference == other.previousDifference &&
          added == other.added &&
          removed == other.removed &&
          changed == other.changed &&
          hasDifferencesInside == other.hasDifferencesInside &&
          exportCsv == other.exportCsv &&
          csvDelimiter == other.csvDelimiter &&
          csvComma == other.csvComma &&
          csvSemicolon == other.csvSemicolon &&
          csvTab == other.csvTab &&
          csvVerticalBar == other.csvVerticalBar &&
          csvHeader == other.csvHeader &&
          csvNestedColumns == other.csvNestedColumns &&
          columnWider == other.columnWider &&
          columnNarrower == other.columnNarrower &&
          columnFit == other.columnFit &&
          copyPathAsJsonPointer == other.copyPathAsJsonPointer &&
          copyPathAsJsonPointerFragment ==
              other.copyPathAsJsonPointerFragment &&
          goToReference == other.goToReference &&
          referenceNotFound == other.referenceNotFound &&
          edit == other.edit;

  @override
  int get hashCode => Object.hashAll([
    copyValue,
    copyKey,
    copyJson,
    copyRow,
    copyPath,
    copyPathAsJsonPath,
    copyPathAsJavaScript,
    copyPathAsJq,
    expandSubtree,
    collapseSubtree,
    expandAll,
    collapseAll,
    collapseToThisDepth,
    expandPath,
    select,
    deselect,
    copySelected,
    copySelectedCountTemplate,
    clearSelection,
    selectAll,
    copied,
    filterToMatches,
    openMenu,
    showFullValue,
    close,
    fullValueTruncatedTemplate,
    property,
    properties,
    item,
    items,
    depth,
    expanded,
    collapsed,
    object,
    array,
    closingBracket,
    circularReference,
    noMatches,
    loading,
    errorTitle,
    emptyTitle,
    searchHint,
    clearSearch,
    closeSearch,
    previousMatch,
    nextMatch,
    caseSensitive,
    regex,
    wholeWord,
    searchError,
    matchCountTemplate,
    selectedCountTemplate,
    nestedJsonBadge,
    chunkRangeTemplate,
    chunkEntriesLabel,
    nextProblem,
    previousProblem,
    treeMode,
    codeMode,
    tableEmpty,
    tableMissing,
    copyFailed,
    draftOutdated,
    expandEditor,
    collapseEditor,
    tableMode,
    tableUnavailable,
    tableRowIndexHeader,
    formatJson,
    minifyJson,
    invalidJson,
    find,
    more,
    undoTyping,
    undoDocumentChange,
    pendingDraft,
    revert,
    codePendingDraft,
    replaceWithDraft,
    replaceWithDraftMessage,
    codeSearchHint,
    tableSearchHint,
    selectRowTemplate,
    selectAllRows,
    tableSearchAllColumns,
    tableHiddenColumnsTemplate,
    tableReplaceRejectedTemplate,
    tableBulkRejected,
    validJson,
    codeLineColumnTemplate,
    line,
    lines,
    tableShownTemplate,
    duplicateKey,
    duplicateKeyTemplate,
    duplicateKeysTemplate,
    openLink,
    emptyHint,
    codeHint,
    repair,
    repairedTemplate,
    repairedOne,
    repairFailed,
    noDifferences,
    Object.hashAllUnordered(syntaxErrorTemplates.values),
    checkingJson,
    suggestionOne,
    suggestionsTemplate,
    differenceOne,
    differencesTemplate,
    currentDifferenceTemplate,
    nextDifference,
    previousDifference,
    added,
    removed,
    changed,
    hasDifferencesInside,
    exportCsv,
    csvDelimiter,
    csvComma,
    csvSemicolon,
    csvTab,
    csvVerticalBar,
    csvHeader,
    csvNestedColumns,
    columnWider,
    columnNarrower,
    columnFit,
    copyPathAsJsonPointer,
    copyPathAsJsonPointerFragment,
    goToReference,
    referenceNotFound,
    edit,
  ]);
}

bool _sameTemplates(
  Map<JsonSyntaxErrorCode, String> a,
  Map<JsonSyntaxErrorCode, String> b,
) =>
    a.length == b.length &&
    a.entries.every((entry) => b[entry.key] == entry.value);
