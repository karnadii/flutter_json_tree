import 'package:material_ui/material_ui.dart';

import '../core/json_node.dart';
import '../core/json_tree_format.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'json_editor_value_display.dart';
import 'json_tree_context_menu.dart';
import 'row_text_builder.dart';

/// Context passed to `JsonTree.rowBuilder` for a single row.
@immutable
final class JsonTreeRowData {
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
    this.format = JsonTreeFormat.defaults,
    this.valueDisplay,
    this.contextMenuTarget = JsonTreeContextMenuTarget.row,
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
  final JsonEditorStyle style;

  /// The resolved strings.
  final JsonEditorStrings strings;

  /// Tree label formatting (brackets, indices, quoted keys, root label).
  final JsonTreeFormat format;

  /// The custom value display resolved for this row, if any.
  ///
  /// [buildSpans] honors it automatically; use it directly to render the same
  /// leading or trailing spans around custom content.
  final JsonEditorValueDisplay? valueDisplay;

  /// Which part of the row triggered the context menu, or
  /// [JsonTreeContextMenuTarget.row] when building row content.
  final JsonTreeContextMenuTarget contextMenuTarget;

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
  /// value segment (for example, an inline badge or color swatch). A
  /// [valueDisplay] resolved by `JsonTree.valueBuilder` is applied as well.
  ///
  /// [textDirection] controls BiDi isolation: right-to-left text wraps
  /// syntactic tokens in isolate controls so quotes and punctuation keep their
  /// logical order.
  List<InlineSpan> buildSpans({
    InlineSpan? leadingValueSpan,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    return buildRowSpans(
      node: node,
      style: style,
      format: format,
      strings: strings,
      isExpanded: isExpanded,
      searchRegExp: searchRegExp,
      matchColor: matchColor,
      matchTextColor: matchTextColor,
      leadingValueSpan: leadingValueSpan,
      valueDisplay: valueDisplay,
      textDirection: textDirection,
    );
  }
}

/// Builds custom row content. Return `null` to use default rendering.
typedef JsonTreeRowBuilder = Widget? Function(
  BuildContext context,
  JsonNode node,
  JsonTreeRowData data,
);
