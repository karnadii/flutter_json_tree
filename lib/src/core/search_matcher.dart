import '../l10n/json_tree_strings.dart';
import 'json_node.dart';

/// Pure search text construction and matching, with no Flutter dependency.
///
/// `JsonTreeController` owns caching and match navigation; this class only
/// answers what text is searchable for a node and whether a given string
/// matches the active filter.
class SearchMatcher {
  /// Creates a matcher with the given presentation inputs.
  const SearchMatcher({
    required this.strings,
    required this.showBrackets,
    this.showArrayIndices = true,
    this.quoteKeys = false,
    this.keyValueSeparator = ' : ',
  });

  /// Localized labels used for collapsed-collection summaries.
  final JsonTreeStrings strings;

  /// Whether brackets are part of the searchable text.
  final bool showBrackets;

  /// Whether array element indices such as `[0]` appear in searchable text.
  final bool showArrayIndices;

  /// Whether object keys are wrapped in double quotes in searchable text.
  final bool quoteKeys;

  /// Separator inserted between a key (or array index) and its value.
  final String keyValueSeparator;

  /// Builds the text that a filter is matched against for [node].
  ///
  /// [isExpanded] must reflect the controller's current expansion state so a
  /// collapsed collection reports its "N items" summary instead of `{`.
  String searchableText(JsonNode node, {required bool isExpanded}) {
    final key = _keyPrefix(node);
    switch (node.kind) {
      case JsonNodeKind.string:
        return '$key"${node.value}"';
      case JsonNodeKind.number:
      case JsonNodeKind.boolean:
      case JsonNodeKind.nullValue:
        return '$key${node.value}';
      case JsonNodeKind.circularReference:
        return '$key${strings.circularReference}';
      case JsonNodeKind.object:
      case JsonNodeKind.array:
        if (isExpanded) {
          return '$key${showBrackets ? node.openBracket : ''}';
        }
        final label = strings.childrenLabel(
          isObject: node.isObject,
          count: node.childrenCount,
        );
        final open = showBrackets ? '${node.openBracket} ' : '';
        final close = showBrackets ? ' ${node.closeBracket}' : '';
        return '$key$open${node.childrenCount} $label$close';
      case JsonNodeKind.closingBracket:
        return showBrackets ? node.closeBracket : '';
    }
  }

  /// Returns whether [text] matches the active query.
  ///
  /// When [fastPath] is `true`, [text] is matched with a case-insensitive
  /// literal `contains` against [lowerQuery]; otherwise [regExp] is evaluated.
  /// Callers that cached an already-lowercased copy of [text] can set
  /// [textAlreadyLowercased] to skip a redundant second `toLowerCase()`.
  bool matchesText(
    String text, {
    required bool fastPath,
    String? lowerQuery,
    RegExp? regExp,
    bool textAlreadyLowercased = false,
  }) {
    if (fastPath) {
      if (lowerQuery == null || lowerQuery.isEmpty) return false;
      final candidate = textAlreadyLowercased ? text : text.toLowerCase();
      return candidate.contains(lowerQuery);
    }
    return regExp?.hasMatch(text) ?? false;
  }

  String _keyPrefix(JsonNode node) {
    final key = node.key;
    if (key != null) {
      final formatted = quoteKeys ? '"$key"' : key;
      return '$formatted$keyValueSeparator';
    }
    final arrayIndex = node.arrayIndex;
    if (arrayIndex == null || !showArrayIndices) return '';
    return '[$arrayIndex]$keyValueSeparator';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SearchMatcher &&
          strings == other.strings &&
          showBrackets == other.showBrackets &&
          showArrayIndices == other.showArrayIndices &&
          quoteKeys == other.quoteKeys &&
          keyValueSeparator == other.keyValueSeparator;

  @override
  int get hashCode => Object.hash(
    strings,
    showBrackets,
    showArrayIndices,
    quoteKeys,
    keyValueSeparator,
  );
}
