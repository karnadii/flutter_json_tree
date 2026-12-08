import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'json_tree_value_display.dart';

/// Maximum number of leading characters scanned for search highlights.
///
/// Dart regular expressions have no step limit, so capping per-row highlight
/// scanning bounds CPU time on pathological queries. Text past this cap is
/// still displayed, just left unhighlighted.
const int kMaxHighlightChars = 4096;

class _RowSegment {
  const _RowSegment({
    required this.text,
    required this.style,
    this.recognizer,
    this.isValue = false,
    this.valueDisplay,
  });

  final String text;
  final TextStyle style;
  final TapGestureRecognizer? recognizer;
  final bool isValue;
  final JsonTreeValueDisplay? valueDisplay;
}

/// Builds the rich text spans for a single row, including search highlighting
/// and validated URL link recognizers.
///
/// Highlights are matched against the concatenated row text, so a query that
/// spans a key/value boundary (for example `a : "hello"` or `: 1`) is visible
/// even though each segment carries its own text style. When
/// [leadingValueSpan] is supplied, it is inserted immediately before the value
/// segment (for example, an inline color swatch before a hex string).
///
/// When [valueDisplay] is supplied, it replaces or decorates the value segment
/// of primitive nodes and collapsed collections. Search highlighting still
/// applies to its replacement text, and a link recognizer still applies to a
/// displayed URL.
List<InlineSpan> buildRowSpans({
  required JsonNode node,
  required JsonTreeStyle style,
  required JsonTreeStrings strings,
  required bool isExpanded,
  required RegExp? searchRegExp,
  required Color matchColor,
  Color? matchTextColor,
  String? linkUrl,
  TapGestureRecognizer? linkRecognizer,
  InlineSpan? leadingValueSpan,
  JsonTreeValueDisplay? valueDisplay,
}) {
  final bracket = style.bracketTextStyle;
  final segments = <_RowSegment>[];

  final isRoot =
      node.depth == 0 &&
      node.key == null &&
      node.arrayIndex == null &&
      !node.isClosingBracket;
  final String? effectiveRootLabel;
  if (isRoot) {
    final configured = style.format.rootLabel;
    if (configured != null && configured.isNotEmpty) {
      effectiveRootLabel = configured;
    } else if (!style.format.showBrackets && node.isCollection && isExpanded) {
      effectiveRootLabel = r'$';
    } else {
      effectiveRootLabel = null;
    }
  } else {
    effectiveRootLabel = null;
  }

  final String keyPrefix;
  if (node.key != null) {
    final formatted = style.format.quoteKeys ? '"${node.key}"' : node.key!;
    keyPrefix = '$formatted${style.format.keyValueSeparator}';
  } else if (node.arrayIndex != null && style.format.showArrayIndices) {
    keyPrefix = '[${node.arrayIndex}]${style.format.keyValueSeparator}';
  } else if (effectiveRootLabel != null) {
    final omitSeparator =
        node.isCollection && isExpanded && !style.format.showBrackets;
    keyPrefix = omitSeparator
        ? effectiveRootLabel
        : '$effectiveRootLabel${style.format.keyValueSeparator}';
  } else {
    keyPrefix = '';
  }

  if (keyPrefix.isNotEmpty) {
    segments.add(
      _RowSegment(
        text: keyPrefix,
        style: node.key != null ? style.keyTextStyle : bracket,
      ),
    );
  }

  switch (node.kind) {
    case JsonNodeKind.circularReference:
      segments.add(
        _RowSegment(
          text: strings.circularReference,
          style: style.circularReferenceTextStyle,
          isValue: true,
        ),
      );
    case JsonNodeKind.string:
    case JsonNodeKind.number:
    case JsonNodeKind.boolean:
    case JsonNodeKind.nullValue:
      segments.add(
        _withValueDisplay(
          _valueSegment(
            node,
            style,
            linkUrl: linkUrl,
            linkRecognizer: linkRecognizer,
          ),
          valueDisplay,
        ),
      );
    case JsonNodeKind.object:
    case JsonNodeKind.array:
      final showBrackets = style.format.showBrackets;
      if (isExpanded) {
        if (showBrackets) {
          segments.add(
            _RowSegment(text: node.openBracket, style: bracket, isValue: true),
          );
        }
      } else {
        segments.add(
          _withValueDisplay(
            _RowSegment(
              text: _collectionSummary(
                node: node,
                style: style,
                strings: strings,
              ),
              style: bracket,
              isValue: true,
            ),
            valueDisplay,
          ),
        );
      }
    case JsonNodeKind.closingBracket:
      if (style.format.showBrackets) {
        segments.add(_RowSegment(text: node.closeBracket, style: bracket));
      }
  }

  final fullText = segments.map((segment) => segment.text).join();
  final scanLength = math.min(fullText.length, kMaxHighlightChars);
  final matches = searchRegExp == null
      ? const <RegExpMatch>[]
      : searchRegExp.allMatches(fullText.substring(0, scanLength)).toList();

  final spans = <InlineSpan>[];
  var segmentStart = 0;
  var insertedLeadingValue = false;
  for (final segment in segments) {
    final leading = segment.valueDisplay?.leading;
    final trailing = segment.valueDisplay?.trailing;
    if (segment.text.isEmpty) {
      if (leading != null) spans.add(leading);
      if (trailing != null) spans.add(trailing);
      continue;
    }
    if (!insertedLeadingValue && segment.isValue && leadingValueSpan != null) {
      spans.add(leadingValueSpan);
      insertedLeadingValue = true;
    }
    if (leading != null) spans.add(leading);
    final segmentEnd = segmentStart + segment.text.length;
    final ranges = <({int start, int end})>[];
    for (final match in matches) {
      if (match.start == match.end) continue;
      final from = math.max(segmentStart, match.start);
      final to = math.min(segmentEnd, match.end);
      if (to > from) {
        ranges.add((start: from - segmentStart, end: to - segmentStart));
      }
    }
    ranges.sort((a, b) => a.start.compareTo(b.start));

    var cursor = 0;
    for (final range in ranges) {
      if (range.start < cursor || range.start > segment.text.length) continue;
      if (range.start > cursor) {
        spans.add(_span(segment, segment.text.substring(cursor, range.start)));
      }
      spans.add(
        _span(
          segment,
          segment.text.substring(range.start, range.end),
          highlight: true,
          matchColor: matchColor,
          matchTextColor: matchTextColor,
        ),
      );
      cursor = range.end;
    }
    if (cursor < segment.text.length) {
      spans.add(_span(segment, segment.text.substring(cursor)));
    }
    if (trailing != null) spans.add(trailing);
    segmentStart = segmentEnd;
  }
  return spans;
}

/// Returns the default value text rendered for [node] without a custom value
/// display.
///
/// Strings include their quotes, collapsed collections include their bracket
/// summary, and expanded collections render only their opening bracket.
String defaultRowValueText({
  required JsonNode node,
  required JsonTreeStyle style,
  required JsonTreeStrings strings,
  required bool isExpanded,
}) {
  switch (node.kind) {
    case JsonNodeKind.circularReference:
      return strings.circularReference;
    case JsonNodeKind.string:
      return '"${node.value}"';
    case JsonNodeKind.number:
    case JsonNodeKind.boolean:
    case JsonNodeKind.nullValue:
      return '${node.value}';
    case JsonNodeKind.object:
    case JsonNodeKind.array:
      if (isExpanded) {
        return style.format.showBrackets ? node.openBracket : '';
      }
      return _collectionSummary(node: node, style: style, strings: strings);
    case JsonNodeKind.closingBracket:
      return style.format.showBrackets ? node.closeBracket : '';
  }
}

String _collectionSummary({
  required JsonNode node,
  required JsonTreeStyle style,
  required JsonTreeStrings strings,
}) {
  final label = strings.childrenLabel(
    isObject: node.isObject,
    count: node.childCount,
  );
  final summary = StringBuffer();
  if (style.format.showBrackets) summary.write('${node.openBracket} ');
  summary.write('${node.childCount} $label');
  if (style.format.showBrackets) summary.write(' ${node.closeBracket}');
  return summary.toString();
}

_RowSegment _withValueDisplay(
  _RowSegment segment,
  JsonTreeValueDisplay? display,
) {
  if (display == null) return segment;
  final style = display.style;
  return _RowSegment(
    text: display.text ?? segment.text,
    style: style == null ? segment.style : segment.style.merge(style),
    recognizer: segment.recognizer,
    isValue: segment.isValue,
    valueDisplay: display,
  );
}

_RowSegment _valueSegment(
  JsonNode node,
  JsonTreeStyle style, {
  String? linkUrl,
  TapGestureRecognizer? linkRecognizer,
}) {
  final value = node.value;
  final String text;
  final TextStyle textStyle;
  switch (value) {
    case String():
      text = '"$value"';
      textStyle = style.stringTextStyle;
      if (linkUrl != null && value == linkUrl && linkRecognizer != null) {
        final linkStyle = style.linkTextStyle;
        return _RowSegment(
          text: text,
          style: linkStyle.copyWith(
            decoration: TextDecoration.underline,
            decorationColor: linkStyle.color,
            decorationThickness: 1.5,
          ),
          recognizer: linkRecognizer,
          isValue: true,
        );
      }
    case num():
      text = value.toString();
      textStyle = style.numberTextStyle;
    case bool():
      text = value.toString();
      textStyle = style.booleanTextStyle;
    default:
      text = value?.toString() ?? 'null';
      textStyle = style.nullTextStyle;
  }
  return _RowSegment(text: text, style: textStyle, isValue: true);
}

/// Splits [text] into styled spans, highlighting every match of
/// [searchRegExp] (within the leading [kMaxHighlightChars] characters)
/// using [matchColor] and [matchTextColor].
List<TextSpan> buildHighlightedSpans({
  required String text,
  required TextStyle style,
  required RegExp? searchRegExp,
  required Color matchColor,
  Color? matchTextColor,
}) {
  if (text.isEmpty || searchRegExp == null) {
    return [TextSpan(text: text, style: style)];
  }
  final scanLength = math.min(text.length, kMaxHighlightChars);
  final matches = searchRegExp.allMatches(text.substring(0, scanLength));
  final spans = <TextSpan>[];
  var cursor = 0;
  for (final match in matches) {
    if (match.start == match.end || match.start < cursor) continue;
    if (match.start > cursor) {
      spans.add(
        TextSpan(text: text.substring(cursor, match.start), style: style),
      );
    }
    spans.add(
      TextSpan(
        text: text.substring(match.start, match.end),
        style: style.copyWith(
          backgroundColor: matchColor,
          color: matchTextColor,
        ),
      ),
    );
    cursor = match.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: style));
  }
  return spans;
}

InlineSpan _span(
  _RowSegment segment,
  String text, {
  bool highlight = false,
  Color? matchColor,
  Color? matchTextColor,
}) {
  var style = segment.style;
  if (highlight) {
    style = style.copyWith(backgroundColor: matchColor, color: matchTextColor);
  }
  return TextSpan(
    text: text,
    style: style,
    recognizer: segment.recognizer,
    mouseCursor: segment.recognizer != null ? SystemMouseCursors.click : null,
  );
}

/// Returns [value] as a link only for valid absolute http/https URLs.
String? validatedLink(String? value) {
  if (value == null) return null;
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return value;
}
