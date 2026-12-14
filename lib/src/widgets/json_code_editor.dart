part of 'json_code.dart';

// Keep source offsets in UTF-16 units, as required by TextSelection.
typedef _Fold = ({int start, int end, int lastLine});

/// A tolerant index over the draft. Incomplete tokens are normal while typing.
class _CodeLines {
  _CodeLines(this.source) {
    final stack = <({int offset, int line, int closer})>[];
    var quoted = false;
    var escaped = false;
    for (var i = 0; i < source.length; i++) {
      final c = source.codeUnitAt(i);
      if (c == 10) {
        starts.add(i + 1);
        quoted = escaped = false;
      } else if (quoted) {
        if (escaped) {
          escaped = false;
        } else if (c == 92) {
          escaped = true;
        } else if (c == 34) {
          quoted = false;
        }
      } else if (c == 34) {
        quoted = true;
      } else if (c == 123 || c == 91) {
        stack.add((offset: i, line: starts.length - 1, closer: c + 2));
      } else if ((c == 125 || c == 93) && stack.isNotEmpty) {
        final open = stack.removeLast();
        if (c == open.closer && open.line < starts.length - 1) {
          folds[open.line] = (
            start: open.offset + 1,
            end: i,
            lastLine: starts.length - 1,
          );
        }
      }
    }
  }

  final String source;
  final starts = [0];
  final folds = <int, _Fold>{};
  final collapsed = <int>{};

  int endOf(int line) =>
      line + 1 == starts.length ? source.length : starts[line + 1] - 1;

  int lineAt(int offset) {
    var lo = 0;
    var hi = starts.length;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (starts[mid] <= offset) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  List<int> get visible => [
    for (
      var i = 0;
      i < starts.length;
      i = (collapsed.contains(i) ? folds[i]!.lastLine : i) + 1
    )
      i,
  ];

  String lineText(int line) {
    if (!collapsed.contains(line)) {
      return source.substring(starts[line], endOf(line));
    }
    final fold = folds[line]!;
    return '${source.substring(starts[line], fold.start)}…${source.substring(fold.end, endOf(fold.lastLine))}';
  }

  // The actual editing value is always the original JSON. Render the contents
  // as an ellipsis and zero-width joiners so every caret, clipboard, IME and
  // undo offset continues to refer to the same source character.
  String get display {
    if (collapsed.isEmpty) return source;
    final output = StringBuffer();
    var start = 0;
    for (final line in collapsed.toList()..sort()) {
      final fold = folds[line]!;
      if (fold.start < start) continue;
      output.write(source.substring(start, fold.start));
      output.write('…');
      output.write('\u2060' * (fold.end - fold.start - 1));
      start = fold.end;
    }
    output.write(source.substring(start));
    return output.toString();
  }

  void retainFolds(_CodeLines previous) {
    if (previous.collapsed.isEmpty) return;
    final old = previous.source;
    var head = 0;
    final limit = math.min(old.length, source.length);
    while (head < limit && old.codeUnitAt(head) == source.codeUnitAt(head)) {
      head++;
    }
    var tail = 0;
    while (tail < limit - head &&
        old.codeUnitAt(old.length - tail - 1) ==
            source.codeUnitAt(source.length - tail - 1)) {
      tail++;
    }
    for (final line in previous.collapsed) {
      final fold = previous.folds[line]!;
      final delta = source.length - old.length;
      if (fold.end >= head && fold.start <= old.length - tail) continue;
      final shift = fold.end < head ? 0 : delta;
      final next = lineAt(fold.start + shift - 1);
      final candidate = folds[next];
      if (candidate != null &&
          candidate.start == fold.start + shift &&
          candidate.end == fold.end + shift) {
        collapsed.add(next);
      }
    }
  }
}

// JSON strings, punctuation, literals and numbers. Stop an incomplete string
// at a line break so an error on one line doesn't recolor the rest.
final _tokens = RegExp(
  r'"(?:[^"\\\r\n]|\\[^\r\n])*"?(\s*:)?|[{}\[\],:]|\b(?:true|false|null)\b|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?',
);

List<InlineSpan> _highlight(String text, JsonEditorStyle theme) {
  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final token in _tokens.allMatches(text)) {
    // A minified file may be a single very long line. Bound the paragraph's
    // style runs even when there is no off-screen line to break at.
    if (spans.length >= 3000) break;
    if (token.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, token.start)));
    }
    final suffix = token.group(1);
    final end = token.end - (suffix?.length ?? 0);
    final value = text.substring(token.start, end);
    final style = switch (value[0]) {
      '"' => suffix != null ? theme.keyTextStyle : theme.stringTextStyle,
      't' || 'f' => theme.booleanTextStyle,
      'n' => theme.nullTextStyle,
      '{' || '}' || '[' || ']' || ',' || ':' => theme.bracketTextStyle,
      _ => theme.numberTextStyle,
    };
    spans.add(TextSpan(text: value, style: style));
    if (suffix != null) {
      spans.add(TextSpan(text: suffix, style: theme.bracketTextStyle));
    }
    cursor = token.end;
  }
  if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
  return spans;
}

/// A match range to highlight, in source (UTF-16) offsets.
typedef _MatchRange = ({int start, int end, bool current});

/// Splits flat [spans] at [ranges] boundaries and paints match backgrounds.
List<InlineSpan> _applyMatchHighlights(
  List<InlineSpan> spans,
  List<_MatchRange> ranges,
  JsonEditorStyle theme,
) {
  if (ranges.isEmpty) return spans;
  final palette = theme.palette;
  final result = <InlineSpan>[];
  var offset = 0;
  for (final span in spans) {
    if (span is! TextSpan || span.text == null) {
      result.add(span);
      offset += span.toPlainText().length;
      continue;
    }
    final text = span.text!;
    final spanStart = offset;
    final spanEnd = offset + text.length;
    offset = spanEnd;
    var cursor = spanStart;
    for (final range in ranges) {
      final segStart = math.max(cursor, range.start);
      final segEnd = math.min(spanEnd, range.end);
      if (segStart >= segEnd || range.start >= range.end) continue;
      if (segStart > cursor) {
        result.add(
          TextSpan(
            text: text.substring(cursor - spanStart, segStart - spanStart),
            style: span.style,
          ),
        );
      }
      result.add(
        TextSpan(
          text: text.substring(segStart - spanStart, segEnd - spanStart),
          style: span.style?.copyWith(
            backgroundColor: range.current
                ? palette.currentMatchFill ?? palette.matchFill
                : palette.matchFill,
            color: range.current
                ? palette.currentMatchText ?? palette.matchText
                : palette.matchText,
          ),
        ),
      );
      cursor = segEnd;
    }
    if (cursor < spanEnd) {
      result.add(
        TextSpan(text: text.substring(cursor - spanStart), style: span.style),
      );
    }
  }
  return result;
}

/// Match ranges intersecting viewer [line], mapped into `lineText` offsets
/// (folded lines map their visible prefix and suffix segments).
List<_MatchRange> _viewerLineRanges(
  _CodeLines lines,
  int line,
  List<JsonTextMatch> matches,
  int currentIndex,
) {
  if (matches.isEmpty) return const [];
  final lineStart = lines.starts[line];
  final collapsed = lines.collapsed.contains(line);
  final int spanEnd;
  final _Fold? fold = collapsed ? lines.folds[line] : null;
  if (fold != null) {
    spanEnd = lines.endOf(fold.lastLine) + 1;
  } else {
    spanEnd = lines.endOf(line) + 1;
  }
  final ranges = <_MatchRange>[];
  // Matches are sorted by start and never overlap, so only those ending
  // after the line start can touch it: binary-search the first one and stop
  // at the first match starting past the line (or its fold).
  var lo = 0;
  var hi = matches.length;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (matches[mid].end <= lineStart) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  for (var i = lo; i < matches.length; i++) {
    final match = matches[i];
    if (match.start >= spanEnd) break;
    final current = i == currentIndex;
    if (fold == null) {
      final start = math.max(match.start, lineStart);
      final end = math.min(match.end, spanEnd - 1);
      if (start < end) {
        ranges.add((
          start: start - lineStart,
          end: end - lineStart,
          current: current,
        ));
      }
      continue;
    }
    // Visible prefix before the fold.
    final prefixEnd = math.min(match.end, fold.start);
    if (match.start < prefixEnd && prefixEnd > lineStart) {
      final start = math.max(match.start, lineStart);
      if (start < prefixEnd) {
        ranges.add((
          start: start - lineStart,
          end: prefixEnd - lineStart,
          current: current,
        ));
      }
    }
    // Visible suffix after the fold: lineText places it right after '…'.
    final suffixStart = math.max(match.start, fold.end);
    final suffixEnd = math.min(match.end, spanEnd - 1);
    if (suffixStart < suffixEnd) {
      final base = (fold.start - lineStart) + 1;
      ranges.add((
        start: base + (suffixStart - fold.end),
        end: base + (suffixEnd - fold.end),
        current: current,
      ));
    }
  }
  ranges.sort((a, b) => a.start.compareTo(b.start));
  return ranges;
}

/// The full code draft: the editing model shared by every edit operation.
///
/// It is never attached to a text field directly. Rendering virtualizes
/// lines, and only a bounded window around the caret is mounted in a real
/// text field (see [_WindowBuffer]), so the cost of a frame does not grow
/// with the size of the draft.
class _CodeBuffer extends TextEditingController {
  _CodeLines lines = _CodeLines('');

  @override
  set value(TextEditingValue next) {
    if (next.text != text) lines = _CodeLines(next.text)..retainFolds(lines);
    // Moving the caret inside hidden content (including error navigation)
    // reveals it before another keystroke can modify an invisible value.
    lines.collapsed.removeWhere((line) {
      final fold = lines.folds[line]!;
      bool inside(int offset) => offset > fold.start && offset < fold.end;
      return inside(next.selection.baseOffset) ||
          inside(next.selection.extentOffset);
    });
    super.value = next;
  }

  void toggle(int line) {
    final fold = lines.folds[line]!;
    if (!lines.collapsed.remove(line)) {
      lines.collapsed.add(line);
      if (selection.start < fold.end && selection.end > fold.start) {
        selection = TextSelection.collapsed(offset: fold.start);
        return;
      }
    }
    notifyListeners();
  }
}

/// The text of the edit window: a contiguous run of whole visible lines of
/// the draft, mounted in the only text field.
///
/// [display] is the window slice of the draft's display text (collapsed
/// folds rendered as an ellipsis plus zero-width joiners, so offsets stay
/// identical to the source).
class _WindowBuffer extends TextEditingController {
  late JsonEditorStyle theme;

  /// Window slice of the draft's display text (same length as [text]).
  String display = '';

  /// Search-match ranges in window offsets, highlighted over the colors.
  List<_MatchRange> matchRanges = const [];

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final displayed = display.length == text.length ? display : text;
    final composing = value.composing;
    if (withComposing &&
        value.isComposingRangeValid &&
        !composing.isCollapsed) {
      return TextSpan(
        style: style,
        children: [
          ..._highlight(composing.textBefore(displayed), theme),
          TextSpan(
            text: composing.textInside(displayed),
            style: const TextStyle(decoration: TextDecoration.underline),
          ),
          ..._highlight(composing.textAfter(displayed), theme),
        ],
      );
    }
    final spans = _highlight(displayed, theme);
    return TextSpan(
      style: style,
      children: matchRanges.isEmpty
          ? spans
          : _applyMatchHighlights(spans, matchRanges, theme),
    );
  }
}

/// Index in the ascending [visible] line list of the last entry `<= line`
/// (the visible line that shows [line], including inside a collapsed fold).
int _displayIndexOf(List<int> visible, int line) {
  var lo = 0;
  var hi = visible.length;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (visible[mid] <= line) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return math.max(0, lo - 1);
}

/// Paints [color] behind the text of [spans] inside each of [ranges]
/// (offsets into the concatenated span text).
List<InlineSpan> _applyBackground(
  List<InlineSpan> spans,
  List<_MatchRange> ranges,
  Color color,
) {
  if (ranges.isEmpty) return spans;
  final result = <InlineSpan>[];
  var offset = 0;
  for (final span in spans) {
    if (span is! TextSpan || span.text == null) {
      result.add(span);
      offset += span.toPlainText().length;
      continue;
    }
    final text = span.text!;
    final spanStart = offset;
    final spanEnd = offset + text.length;
    offset = spanEnd;
    var cursor = spanStart;
    for (final range in ranges) {
      final segStart = math.max(cursor, range.start);
      final segEnd = math.min(spanEnd, range.end);
      if (segStart >= segEnd) continue;
      if (segStart > cursor) {
        result.add(
          TextSpan(
            text: text.substring(cursor - spanStart, segStart - spanStart),
            style: span.style,
          ),
        );
      }
      result.add(
        TextSpan(
          text: text.substring(segStart - spanStart, segEnd - spanStart),
          style: (span.style ?? const TextStyle()).copyWith(
            backgroundColor: color,
          ),
        ),
      );
      cursor = segEnd;
    }
    if (cursor < spanEnd) {
      result.add(
        TextSpan(text: text.substring(cursor - spanStart), style: span.style),
      );
    }
  }
  return result;
}

/// One vertical indent-guide segment in content coordinates.
typedef _CodeGuideSegment = ({double x, double top, double bottom});

/// Counts leading indentation levels of [line] in units of [indentSpaces]
/// spaces (a tab counts as one level).
int _codeIndentLevels(String line, int indentSpaces) {
  var spaces = 0;
  var tabs = 0;
  for (var i = 0; i < line.length; i++) {
    final c = line.codeUnitAt(i);
    if (c == 0x20) {
      spaces++;
    } else if (c == 0x09) {
      tabs++;
    } else {
      break;
    }
  }
  return tabs + spaces ~/ indentSpaces;
}

/// Builds guide segments for [displayLines] (source line indices in display
/// order) aligned with actual leading whitespace. [textX] is the x of the
/// first text column; [firstDisplayIndex] is the display index of the first
/// entry, used to phase-align dashes across rows.
List<_CodeGuideSegment> _codeGuideSegments(
  _CodeLines lines,
  List<int> displayLines, {
  required double lineHeight,
  required double advance,
  required int indentSpaces,
  required double textX,
  int firstDisplayIndex = 0,
}) {
  final indentPx = indentSpaces * advance;
  final segments = <_CodeGuideSegment>[];
  for (var d = 0; d < displayLines.length; d++) {
    final line = displayLines[d];
    final raw = lines.source.substring(lines.starts[line], lines.endOf(line));
    var levels = _codeIndentLevels(raw, indentSpaces);
    if (raw.trim().isEmpty && levels > 0) levels--;
    final top = (firstDisplayIndex + d) * lineHeight;
    for (var level = 1; level <= levels; level++) {
      segments.add((
        x: textX + (level - 0.5) * indentPx,
        top: top,
        bottom: top + lineHeight,
      ));
    }
  }
  return segments;
}

/// Paints Code indent guides reusing the tree guide pattern vocabulary.
class _CodeGuidePainter extends CustomPainter {
  const _CodeGuidePainter({
    required this.segments,
    required this.pattern,
    required this.color,
    required this.width,
  });

  /// Segments in canvas coordinates.
  final List<_CodeGuideSegment> segments;

  /// Dash pattern.
  final JsonEditorGuidePattern pattern;

  /// Stroke color.
  final Color color;

  /// Stroke width.
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (color == Colors.transparent || segments.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    final dashHeight = pattern == JsonEditorGuidePattern.dotted ? 1.0 : 4.0;
    final dashSpace = pattern == JsonEditorGuidePattern.dotted ? 2.0 : 3.0;
    for (final segment in segments) {
      final x = segment.x;
      if (x < 0 || x > size.width) continue;
      if (segment.bottom < 0 || segment.top > size.height) continue;
      if (pattern == JsonEditorGuidePattern.solid) {
        canvas.drawLine(
          Offset(x, segment.top),
          Offset(x, segment.bottom),
          paint,
        );
        continue;
      }
      final period = dashHeight + dashSpace;
      final phase = period <= 0 ? 0.0 : segment.top % period;
      var y = segment.top - phase;
      while (y < segment.bottom) {
        final from = y < segment.top ? segment.top : y;
        final to = (y + dashHeight)
            .clamp(segment.top, segment.bottom)
            .toDouble();
        if (to > from) canvas.drawLine(Offset(x, from), Offset(x, to), paint);
        y += period;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CodeGuidePainter oldDelegate) =>
      pattern != oldDelegate.pattern ||
      color != oldDelegate.color ||
      width != oldDelegate.width ||
      !identical(segments, oldDelegate.segments);
}
