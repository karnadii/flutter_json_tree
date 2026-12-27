import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_tree_editing_target.dart';
import '../core/json_node.dart';
import '../core/json_tree_format.dart';
import '../core/text_boundaries.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'json_editor_value_display.dart';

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
    this.isKey = false,
    this.isValue = false,
    this.isSeparator = false,
    this.valueDisplay,
    this.isolateBidi = false,
  });

  final String text;
  final TextStyle style;
  final TapGestureRecognizer? recognizer;
  final bool isKey;
  final bool isValue;
  final bool isSeparator;
  final JsonEditorValueDisplay? valueDisplay;

  /// Whether this segment is wrapped in BiDi isolate controls in RTL text.
  ///
  /// Syntactic tokens (quoted keys, separators' neighbours, primitive values)
  /// must not let the surrounding right-to-left paragraph reorder their
  /// neutrals. Bare brackets stay unisolated so they mirror naturally.
  final bool isolateBidi;
}

/// Span output for one row, split at the key/value boundary.
///
/// Built alongside the visual spans so an inline editor can reuse the exact
/// key, separator, and value runs, and pointer hit-testing can compare a
/// logical text offset against [keyPrefixEndOffset].
@internal
class RowSpanDetails {
  const RowSpanDetails({
    required this.spans,
    required this.keySpans,
    required this.separatorSpans,
    required this.valueSpans,
    required this.keyPrefixEndOffset,
    this.keyRange,
    this.valueRange,
  });

  /// Every span of the row in visual order.
  final List<InlineSpan> spans;

  /// Key and separator spans, before the first value span.
  final List<InlineSpan> keySpans;

  /// Separator spans only.
  final List<InlineSpan> separatorSpans;

  /// Value spans, starting at the first value segment.
  final List<InlineSpan> valueSpans;

  /// Logical text offset where the value starts.
  ///
  /// Counts BiDi isolate controls exactly like the rendered paragraph, so it
  /// can be compared with `RenderParagraph.getPositionForOffset` in both
  /// directions.
  final int keyPrefixEndOffset;

  /// Rendered UTF-16 range of the object key token, or `null` when the row
  /// has no property key.
  final ({int start, int end})? keyRange;

  /// Rendered UTF-16 range of the value or bracket token, or `null` when none
  /// is rendered.
  final ({int start, int end})? valueRange;
}

void _appendRange(List<InlineSpan> target, List<InlineSpan> source, int from) {
  for (var i = from; i < source.length; i++) {
    target.add(source[i]);
  }
}

/// Whether [s] contains only ASCII letters, and at least one character.
///
/// Such unquoted keys carry no boundary neutrals, so BiDi resolution keeps
/// them contiguous with the separator without an explicit isolate.
bool _isPlainAsciiLetters(String s) {
  if (s.isEmpty) return false;
  for (var i = 0; i < s.length; i++) {
    final code = s.codeUnitAt(i);
    if (!((code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A))) {
      return false;
    }
  }
  return true;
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
///
/// [textDirection] controls BiDi isolation. In right-to-left text, quoted
/// keys, array indices, root labels, primitive values, circular references,
/// and collapsed collection summaries are wrapped in isolate controls so the
/// paragraph direction cannot reorder their quotes, punctuation, or the
/// key/value tokens around them. Left-to-right text gets no control
/// characters.
List<InlineSpan> buildRowSpans({
  required JsonNode node,
  required JsonEditorStyle style,
  JsonTreeFormat format = JsonTreeFormat.defaults,
  required JsonEditorStrings strings,
  required bool isExpanded,
  required RegExp? searchRegExp,
  required Color matchColor,
  Color? matchTextColor,
  String? linkUrl,
  TapGestureRecognizer? linkRecognizer,
  InlineSpan? leadingValueSpan,
  JsonEditorValueDisplay? valueDisplay,
  TextDirection textDirection = TextDirection.ltr,
  Color? errorDecorationColor,
}) => _buildRowSpansImpl(
  node: node,
  style: style,
  format: format,
  strings: strings,
  isExpanded: isExpanded,
  searchRegExp: searchRegExp,
  matchColor: matchColor,
  matchTextColor: matchTextColor,
  linkUrl: linkUrl,
  linkRecognizer: linkRecognizer,
  leadingValueSpan: leadingValueSpan,
  valueDisplay: valueDisplay,
  textDirection: textDirection,
  errorDecorationColor: errorDecorationColor,
  collectSplitSpans: false,
).spans;

/// Builds the row spans together with their key/separator/value splits.
///
/// Internal: inline editing reuses the exact key and value runs, and pointer
/// hit-testing compares a logical text offset against
/// [RowSpanDetails.keyPrefixEndOffset].
@internal
RowSpanDetails buildRowSpansDetailed({
  required JsonNode node,
  required JsonEditorStyle style,
  JsonTreeFormat format = JsonTreeFormat.defaults,
  required JsonEditorStrings strings,
  required bool isExpanded,
  required RegExp? searchRegExp,
  required Color matchColor,
  Color? matchTextColor,
  String? linkUrl,
  TapGestureRecognizer? linkRecognizer,
  InlineSpan? leadingValueSpan,
  JsonEditorValueDisplay? valueDisplay,
  TextDirection textDirection = TextDirection.ltr,
  JsonTreeEditField? hoveredField,
  Color? hoverFill,
  JsonTreeEditField? focusedField,
  Color? focusFill,
  Color? focusUnderlineColor,
  Color? errorDecorationColor,
}) => _buildRowSpansImpl(
  node: node,
  style: style,
  format: format,
  strings: strings,
  isExpanded: isExpanded,
  searchRegExp: searchRegExp,
  matchColor: matchColor,
  matchTextColor: matchTextColor,
  linkUrl: linkUrl,
  linkRecognizer: linkRecognizer,
  leadingValueSpan: leadingValueSpan,
  valueDisplay: valueDisplay,
  textDirection: textDirection,
  hoveredField: hoveredField,
  hoverFill: hoverFill,
  focusedField: focusedField,
  focusFill: focusFill,
  focusUnderlineColor: focusUnderlineColor,
  errorDecorationColor: errorDecorationColor,
  collectSplitSpans: true,
);

RowSpanDetails _buildRowSpansImpl({
  required JsonNode node,
  required JsonEditorStyle style,
  JsonTreeFormat format = JsonTreeFormat.defaults,
  required JsonEditorStrings strings,
  required bool isExpanded,
  required RegExp? searchRegExp,
  required Color matchColor,
  Color? matchTextColor,
  String? linkUrl,
  TapGestureRecognizer? linkRecognizer,
  InlineSpan? leadingValueSpan,
  JsonEditorValueDisplay? valueDisplay,
  TextDirection textDirection = TextDirection.ltr,
  JsonTreeEditField? hoveredField,
  Color? hoverFill,
  JsonTreeEditField? focusedField,
  Color? focusFill,
  Color? focusUnderlineColor,
  Color? errorDecorationColor,
  required bool collectSplitSpans,
}) {
  final isolate = textDirection == TextDirection.rtl;
  final bracket = style.bracketTextStyle;
  final segments = <_RowSegment>[];

  final isRoot =
      node.depth == 0 &&
      node.key == null &&
      node.arrayIndex == null &&
      !node.isClosingBracket;
  final String? effectiveRootLabel;
  if (isRoot) {
    final configured = format.rootLabel;
    if (configured != null && configured.isNotEmpty) {
      effectiveRootLabel = configured;
    } else if (!format.showBrackets && node.isCollection && isExpanded) {
      effectiveRootLabel = r'$';
    } else {
      effectiveRootLabel = null;
    }
  } else {
    effectiveRootLabel = null;
  }

  final String keyText;
  String? separatorText;
  if (node.key != null) {
    keyText = format.quoteKeys ? '"${node.key}"' : node.key!;
    separatorText = format.keyValueSeparator;
  } else if (node.arrayIndex != null &&
      format.showArrayIndices &&
      !node.isRangeChunk) {
    keyText = '[${node.arrayIndex}]';
    separatorText = format.keyValueSeparator;
  } else if (effectiveRootLabel != null) {
    final omitSeparator =
        node.isCollection && isExpanded && !format.showBrackets;
    keyText = effectiveRootLabel;
    separatorText = omitSeparator ? null : format.keyValueSeparator;
  } else {
    keyText = '';
    separatorText = null;
  }
  TextStyle decorateToken(TextStyle base, JsonTreeEditField field) {
    if (focusedField == field && focusFill != null) {
      return base.copyWith(
        backgroundColor: focusFill,
        decoration: TextDecoration.underline,
        decorationColor: focusUnderlineColor,
        decorationThickness: 1.5,
      );
    }
    if (hoveredField == field && hoverFill != null) {
      return base.copyWith(backgroundColor: hoverFill);
    }
    return base;
  }

  final keyStyle = node.key != null ? style.keyTextStyle : bracket;
  final effectiveKeyStyle = node.key != null
      ? decorateToken(keyStyle, JsonTreeEditField.key)
      : keyStyle;

  if (keyText.isNotEmpty) {
    // Plain unquoted ASCII-letter keys have no boundary neutrals, so N2
    // resolves the separator and isolated value to RTL while keeping the key
    // contiguous with its separator in plain text.
    segments.add(
      _RowSegment(
        text: keyText,
        style: effectiveKeyStyle,
        isKey: node.key != null,
        isolateBidi: isolate && !_isPlainAsciiLetters(keyText),
      ),
    );
  }
  if (separatorText != null && separatorText.isNotEmpty) {
    segments.add(
      _RowSegment(
        text: separatorText,
        style: keyStyle,
        isolateBidi: false,
        isSeparator: true,
      ),
    );
  }

  final highlightValue =
      (focusedField == JsonTreeEditField.value && focusFill != null) ||
      (hoveredField == JsonTreeEditField.value && hoverFill != null);
  switch (node.kind) {
    case JsonNodeKind.circularReference:
      segments.add(
        _RowSegment(
          text: strings.circularReference,
          style: highlightValue
              ? decorateToken(
                  style.circularReferenceTextStyle,
                  JsonTreeEditField.value,
                )
              : style.circularReferenceTextStyle,
          isValue: true,
          isolateBidi: true,
        ),
      );
    case JsonNodeKind.string:
    case JsonNodeKind.number:
    case JsonNodeKind.boolean:
    case JsonNodeKind.nullValue:
      final baseValue = _withValueDisplay(
        _valueSegment(
          node,
          style,
          linkUrl: linkUrl,
          linkRecognizer: linkRecognizer,
        ),
        valueDisplay,
      );
      var valueSegment = highlightValue
          ? _RowSegment(
              text: baseValue.text,
              style: decorateToken(baseValue.style, JsonTreeEditField.value),
              recognizer: baseValue.recognizer,
              isValue: baseValue.isValue,
              valueDisplay: baseValue.valueDisplay,
              isolateBidi: baseValue.isolateBidi,
            )
          : baseValue;
      if (!highlightValue && errorDecorationColor != null) {
        // Schema problem on this token: wavy underline in the error color,
        // keeping the token's type color underneath.
        valueSegment = _RowSegment(
          text: valueSegment.text,
          style: valueSegment.style.copyWith(
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.wavy,
            decorationColor: errorDecorationColor,
            decorationThickness: 1.5,
          ),
          recognizer: valueSegment.recognizer,
          isValue: valueSegment.isValue,
          valueDisplay: valueSegment.valueDisplay,
          isolateBidi: valueSegment.isolateBidi,
        );
      }
      segments.add(valueSegment);
      if (node.hasNestedJson) {
        segments.add(
          _RowSegment(text: ' ${strings.nestedJsonBadge}', style: bracket),
        );
      }
    case JsonNodeKind.object:
    case JsonNodeKind.array:
      final showBrackets = format.showBrackets;
      if (node.rangeLabel != null) {
        segments.add(
          _withValueDisplay(
            _RowSegment(
              text: node.rangeLabel!,
              style: bracket,
              isValue: true,
              isolateBidi: true,
            ),
            valueDisplay,
          ),
        );
      } else if (isExpanded) {
        if (showBrackets) {
          // Bare opening brackets mirror naturally in RTL to face their
          // indented children.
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
                format: format,
                strings: strings,
              ),
              style: bracket,
              isValue: true,
              isolateBidi: true,
            ),
            valueDisplay,
          ),
        );
      }
    case JsonNodeKind.closingBracket:
      if (format.showBrackets) {
        segments.add(
          _RowSegment(text: node.closeBracket, style: bracket, isValue: true),
        );
      }
  }

  // Search offsets are computed against the marker-free text so queries that
  // span segment boundaries keep matching at exact character offsets. Avoid
  // concatenating segments when no search is active, and cap concatenation
  // at kMaxHighlightChars when searching.
  final List<RegExpMatch> matches;
  if (searchRegExp == null) {
    matches = const <RegExpMatch>[];
  } else {
    final buf = StringBuffer();
    var remaining = kMaxHighlightChars;
    for (final segment in segments) {
      if (remaining <= 0) break;
      final t = segment.text;
      if (t.length <= remaining) {
        buf.write(t);
        remaining -= t.length;
      } else {
        buf.write(t.substring(0, remaining));
        remaining = 0;
      }
    }
    matches = buf.isEmpty
        ? const <RegExpMatch>[]
        : searchRegExp.allMatches(buf.toString()).toList();
  }

  final spans = <InlineSpan>[];
  final keySpans = collectSplitSpans ? <InlineSpan>[] : const <InlineSpan>[];
  final separatorSpans = collectSplitSpans
      ? <InlineSpan>[]
      : const <InlineSpan>[];
  final valueSpans = collectSplitSpans ? <InlineSpan>[] : const <InlineSpan>[];
  var keyPrefixEndOffset = 0;
  ({int start, int end})? keyRange;
  ({int start, int end})? valueRange;
  var valueStarted = false;
  var segmentStart = 0;
  var renderedOffset = 0;
  var insertedLeadingValue = false;
  for (final segment in segments) {
    final leading = segment.valueDisplay?.leading;
    final trailing = segment.valueDisplay?.trailing;
    final firstSpan = spans.length;
    final segmentRenderedStart = renderedOffset;
    if (segment.text.isEmpty) {
      if (leading != null) spans.add(leading);
      if (trailing != null) spans.add(trailing);
    } else {
      if (!insertedLeadingValue &&
          segment.isValue &&
          leadingValueSpan != null) {
        spans.add(leadingValueSpan);
        insertedLeadingValue = true;
      }
      if (leading != null) spans.add(leading);
      final wrapsBidi = isolate && segment.isolateBidi;
      if (wrapsBidi) spans.add(TextSpan(text: '\u2068', style: segment.style));
      final segmentEnd = segmentStart + segment.text.length;
      if (matches.isEmpty) {
        spans.add(_span(segment, segment.text));
      } else {
        final ranges = <({int start, int end})>[];
        for (final match in matches) {
          if (match.start == match.end) continue;
          final from = math.max(segmentStart, match.start);
          final to = math.min(segmentEnd, match.end);
          if (to > from) {
            ranges.add((start: from - segmentStart, end: to - segmentStart));
          }
        }
        if (ranges.length > 1) {
          ranges.sort((a, b) => a.start.compareTo(b.start));
        }

        var cursor = 0;
        for (final range in ranges) {
          if (range.start < cursor || range.start > segment.text.length) {
            continue;
          }
          if (range.start > cursor) {
            spans.add(
              _span(segment, segment.text.substring(cursor, range.start)),
            );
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
          spans.add(
            _span(
              segment,
              cursor == 0 ? segment.text : segment.text.substring(cursor),
            ),
          );
        }
      }
      if (wrapsBidi) spans.add(TextSpan(text: '\u2069', style: segment.style));
      if (trailing != null) spans.add(trailing);
      segmentStart = segmentEnd;
    }
    for (var i = firstSpan; i < spans.length; i++) {
      final span = spans[i];
      renderedOffset += span is TextSpan ? (span.text?.length ?? 0) : 1;
    }
    if (collectSplitSpans) {
      if (segment.isKey && renderedOffset > segmentRenderedStart) {
        keyRange = (start: segmentRenderedStart, end: renderedOffset);
      }
      if (segment.isValue) {
        if (!valueStarted) {
          valueStarted = true;
          keyPrefixEndOffset = segmentRenderedStart;
        }
        if (renderedOffset > segmentRenderedStart) {
          valueRange = (
            start: valueRange?.start ?? segmentRenderedStart,
            end: renderedOffset,
          );
        }
        _appendRange(valueSpans, spans, firstSpan);
      } else if (segment.isSeparator) {
        _appendRange(separatorSpans, spans, firstSpan);
        _appendRange(keySpans, spans, firstSpan);
      } else {
        _appendRange(keySpans, spans, firstSpan);
      }
    }
  }
  return RowSpanDetails(
    spans: spans,
    keySpans: keySpans,
    separatorSpans: separatorSpans,
    valueSpans: valueSpans,
    keyPrefixEndOffset: keyPrefixEndOffset,
    keyRange: keyRange,
    valueRange: valueRange,
  );
}

/// Returns the default value text rendered for [node] without a custom value
/// display.
///
/// Strings include their quotes, collapsed collections include their bracket
/// summary, and expanded collections render only their opening bracket.
String defaultRowValueText({
  required JsonNode node,
  required JsonEditorStyle style,
  JsonTreeFormat format = JsonTreeFormat.defaults,
  required JsonEditorStrings strings,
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
      return '${node.exactValue}';
    case JsonNodeKind.object:
    case JsonNodeKind.array:
      if (node.rangeLabel != null) return node.rangeLabel!;
      if (isExpanded) {
        return format.showBrackets ? node.openBracket : '';
      }
      return _collectionSummary(
        node: node,
        style: style,
        format: format,
        strings: strings,
      );
    case JsonNodeKind.closingBracket:
      return format.showBrackets ? node.closeBracket : '';
  }
}

String _collectionSummary({
  required JsonNode node,
  required JsonEditorStyle style,
  required JsonTreeFormat format,
  required JsonEditorStrings strings,
}) {
  final label = strings.childrenLabel(
    isObject: node.isObject,
    count: node.childCount,
  );
  final summary = StringBuffer();
  if (format.showBrackets) summary.write('${node.openBracket} ');
  summary.write('${node.childCount} $label');
  if (format.showBrackets) summary.write(' ${node.closeBracket}');
  return summary.toString();
}

_RowSegment _withValueDisplay(
  _RowSegment segment,
  JsonEditorValueDisplay? display,
) {
  if (display == null) return segment;
  final style = display.style;
  return _RowSegment(
    text: display.text ?? segment.text,
    style: style == null ? segment.style : segment.style.merge(style),
    recognizer: segment.recognizer,
    isValue: segment.isValue,
    valueDisplay: display,
    isolateBidi: segment.isolateBidi,
  );
}

_RowSegment _valueSegment(
  JsonNode node,
  JsonEditorStyle style, {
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
          isolateBidi: true,
        );
      }
    case num():
      text = '${node.exactValue}';
      textStyle = style.numberTextStyle;
    case bool():
      text = value.toString();
      textStyle = style.booleanTextStyle;
    default:
      text = value?.toString() ?? 'null';
      textStyle = style.nullTextStyle;
  }
  return _RowSegment(
    text: text,
    style: textStyle,
    isValue: true,
    isolateBidi: true,
  );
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
  text = drawableText(text);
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
    text: drawableText(text),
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
