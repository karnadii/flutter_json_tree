import 'package:material_ui/material_ui.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'row_text_builder.dart';

/// Context passed to `JsonTree.rowBuilder` for a single row.
@immutable
class JsonTreeRowData {
  /// Creates row metadata for a custom row builder.
  const JsonTreeRowData({
    required this.node,
    required this.isExpanded,
    required this.isCurrentMatch,
    required this.isSelected,
    required this.isPartiallySelected,
    required this.hasKeyboardFocus,
    required this.isHovered,
    required this.hasSearchQuery,
    required this.searchRegExp,
    required this.matchColor,
    required this.matchTextColor,
    required this.style,
    required this.strings,
  });

  /// The node rendered by this row.
  final JsonNode node;

  /// Whether the node is an expanded collection.
  final bool isExpanded;

  /// Whether this row is the active search match.
  final bool isCurrentMatch;

  /// Whether the row is selected.
  final bool isSelected;

  /// Whether this collection has some (but not all) descendants selected.
  final bool isPartiallySelected;

  /// Whether the row has keyboard focus.
  final bool hasKeyboardFocus;

  /// Whether the pointer is over the row.
  final bool isHovered;

  /// Whether a search query is active.
  final bool hasSearchQuery;

  /// The active search expression, or `null`.
  final RegExp? searchRegExp;

  /// Background color for search-match text in this row.
  final Color matchColor;

  /// Text color for search-match text in this row.
  final Color? matchTextColor;

  /// The resolved tree style.
  final JsonTreeStyle style;

  /// The resolved strings.
  final JsonTreeStrings strings;

  /// Splits [text] into styled [TextSpan] runs with active search matches
  /// highlighted using [matchColor] and [matchTextColor].
  List<TextSpan> highlightText(String text, {required TextStyle style}) {
    return buildHighlightedSpans(
      text: text,
      style: style,
      searchRegExp: searchRegExp,
      matchColor: matchColor,
      matchTextColor: matchTextColor,
    );
  }

  /// Builds default syntax-colored and search-highlighted row spans for [node].
  ///
  /// When [leadingValueSpan] is supplied, it is inserted immediately before the
  /// value segment (for example, an inline badge or color swatch).
  List<InlineSpan> buildSpans({InlineSpan? leadingValueSpan}) {
    return buildRowSpans(
      node: node,
      style: style,
      strings: strings,
      isExpanded: isExpanded,
      searchRegExp: searchRegExp,
      matchColor: matchColor,
      matchTextColor: matchTextColor,
      leadingValueSpan: leadingValueSpan,
    );
  }
}

/// Builds custom row content. Return `null` to use default rendering.
typedef JsonTreeRowBuilder = Widget? Function(
  BuildContext context,
  JsonNode node,
  JsonTreeRowData data,
);
