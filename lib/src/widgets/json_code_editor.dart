part of 'json_code.dart';

// Keep source offsets in UTF-16 units, as required by TextSelection.
typedef _Fold = ({int start, int end, int lastLine});

/// A tolerant index over the draft. Incomplete tokens are normal while typing.
///
/// The visible line list, the longest rendered visible line, and the display
/// string (folds rendered as an ellipsis plus zero-width joiners) are derived
/// caches. They are invalidated only by the fold mutators below, never by
/// reading [collapsed] (an unmodifiable view), so scrolling and caret moves
/// with unchanged folds rebuild nothing.
class _CodeLines {
  _CodeLines(this.source)
    : starts = [0],
      folds = <int, _Fold>{},
      _collapsed = <int>{} {
    _scan();
  }

  String source;
  final List<int> starts;
  final Map<int, _Fold> folds;
  final Set<int> _collapsed;

  List<int>? _visibleCache;
  List<int>? _sortedCollapsedCache;
  List<_Fold>? _topLevelCollapsedCache;
  int? _longestVisibleCache;
  int? _longestVisibleLine;

  void _scan() {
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

  /// Whether `[from, to)` of [text] changes no line, quote, escape or
  /// bracket, so the lexical state and fold structure around it are
  /// unchanged and only offsets after it move.
  static bool _lexicallyNeutral(String text, int from, int to) {
    for (var i = from; i < to; i++) {
      switch (text.codeUnitAt(i)) {
        case 10 || 13 || 34 || 92 || 91 || 93 || 123 || 125:
          return false;
      }
    }
    return true;
  }

  /// Returns the index for [next], rebasing this scan in place when the edit
  /// is safe.
  ///
  /// For a lexically neutral edit (no newline, quote, escape or bracket) the
  /// line count and fold structure are unchanged: line starts after the edit
  /// shift by the length delta, folds after it shift whole, and folds that
  /// contain it keep their opener while their closer shifts. Collapsed folds
  /// keep their line keys. Every other edit falls back to a full tolerant
  /// scan, retaining folds by content ([retainFolds]).
  ///
  /// The returned instance is this one (mutated) after a safe edit: the
  /// mounted Code buffer is its only owner, and rebasing in place keeps a
  /// keystroke from copying every line start and fold.
  _CodeLines updated(String next, {int? changedStart, int? changedEnd}) {
    if (identical(next, source) || next == source) return this;
    final old = source;
    final int head;
    final int removedEnd;
    final int insertedEnd;
    if (changedStart != null &&
        changedEnd != null &&
        changedStart >= 0 &&
        changedStart <= changedEnd &&
        changedEnd <= old.length) {
      // The caller (the mounted window) knows the replaced range, so no
      // whole-draft diff is needed. The untouched prefix and suffix are
      // identical by construction of the window edit.
      head = changedStart;
      removedEnd = changedEnd;
      insertedEnd = head + (next.length - (old.length - (removedEnd - head)));
      assert(insertedEnd >= head && insertedEnd <= next.length);
    } else {
      final limit = math.min(old.length, next.length);
      var prefix = 0;
      while (prefix < limit &&
          old.codeUnitAt(prefix) == next.codeUnitAt(prefix)) {
        prefix++;
      }
      var tail = 0;
      while (tail < limit - prefix &&
          old.codeUnitAt(old.length - 1 - tail) ==
              next.codeUnitAt(next.length - 1 - tail)) {
        tail++;
      }
      head = prefix;
      removedEnd = old.length - tail;
      insertedEnd = next.length - tail;
    }
    if (!_lexicallyNeutral(old, head, removedEnd) ||
        !_lexicallyNeutral(next, head, insertedEnd)) {
      JsonCodePerfCounters.fullIndexScans++;
      return _CodeLines(next)..retainFolds(this);
    }
    final delta = next.length - old.length;
    final firstShift = _firstStartAfter(head);
    if (firstShift < starts.length && starts[firstShift] < removedEnd) {
      // A line start inside the edit means a removed newline, which the
      // neutral check already rejected.
      JsonCodePerfCounters.fullIndexScans++;
      return _CodeLines(next)..retainFolds(this);
    }
    // Decide before mutating: the fallback retains folds from this index.
    if (removedEnd != head) {
      var unsafe = false;
      folds.forEach((line, fold) {
        if (unsafe) return;
        if (fold.end <= head ||
            fold.start >= removedEnd ||
            (fold.start <= head && fold.end >= removedEnd)) {
          return;
        }
        unsafe = true;
      });
      if (unsafe) {
        JsonCodePerfCounters.fullIndexScans++;
        return _CodeLines(next)..retainFolds(this);
      }
    }
    if (delta != 0) {
      for (var i = firstShift; i < starts.length; i++) {
        starts[i] += delta;
        JsonCodePerfCounters.suffixOffsetUpdates++;
      }
      folds.forEach((line, fold) {
        if (removedEnd == head) {
          // Pure insertion at [head]: before the fold shifts it whole, inside
          // it (boundaries included) only moves the closer.
          if (head < fold.start) {
            folds[line] = (
              start: fold.start + delta,
              end: fold.end + delta,
              lastLine: fold.lastLine,
            );
            JsonCodePerfCounters.suffixOffsetUpdates += 2;
          } else if (head <= fold.end) {
            folds[line] = (
              start: fold.start,
              end: fold.end + delta,
              lastLine: fold.lastLine,
            );
            JsonCodePerfCounters.suffixOffsetUpdates++;
          }
        } else if (fold.start >= removedEnd) {
          folds[line] = (
            start: fold.start + delta,
            end: fold.end + delta,
            lastLine: fold.lastLine,
          );
          JsonCodePerfCounters.suffixOffsetUpdates += 2;
        } else if (fold.start <= head && fold.end >= removedEnd) {
          folds[line] = (
            start: fold.start,
            end: fold.end + delta,
            lastLine: fold.lastLine,
          );
          JsonCodePerfCounters.suffixOffsetUpdates++;
        }
      });
    }
    source = next;
    _carryDerived(head: head, insertedEnd: insertedEnd);
    JsonCodePerfCounters.incrementalIndexUpdates++;
    return this;
  }

  /// Index of the first line start greater than [offset] (binary search).
  int _firstStartAfter(int offset) {
    var lo = 0;
    var hi = starts.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (starts[mid] <= offset) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// Keeps the derived caches valid after a neutral in-place rebase.
  ///
  /// Line count, fold opener lines and collapsed keys are unchanged, so the
  /// visible mapping and the sorted collapsed list still hold. The longest
  /// line only needs a rescan when the edit touched its winner or produced a
  /// longer line: every other line keeps its length.
  void _carryDerived({required int head, required int insertedEnd}) {
    final longest = _longestVisibleCache;
    if (longest == null) return;
    if (_collapsed.isNotEmpty) {
      _longestVisibleCache = null;
      _longestVisibleLine = null;
      return;
    }
    final first = lineAt(head);
    final last = lineAt(insertedEnd);
    final winner = _longestVisibleLine;
    if (winner != null && winner >= first && winner <= last) {
      _longestVisibleCache = null;
      _longestVisibleLine = null;
      return;
    }
    for (var line = first; line <= last; line++) {
      final count = endOf(line) - starts[line];
      if (count > _longestVisibleCache!) {
        _longestVisibleCache = count;
        _longestVisibleLine = line;
      }
    }
  }

  /// Collapsed fold opener lines, as a read-only view.
  ///
  /// Mutate folds only through [collapse], [expand], [clearCollapsed], or
  /// [openFoldsWhere] so the derived caches are invalidated.
  Set<int> get collapsed => UnmodifiableSetView(_collapsed);

  /// Whether any fold is collapsed.
  bool get hasCollapsed => _collapsed.isNotEmpty;

  /// Number of collapsed folds.
  int get collapsedCount => _collapsed.length;

  /// Whether [line]'s fold is collapsed.
  bool isCollapsed(int line) => _collapsed.contains(line);

  int _foldVersion = 0;

  /// Increments whenever the set of collapsed folds changes.
  int get foldVersion => _foldVersion;

  void _invalidateDerived() {
    _foldVersion++;
    _visibleCache = null;
    _sortedCollapsedCache = null;
    _topLevelCollapsedCache = null;
    _longestVisibleCache = null;
    _longestVisibleLine = null;
  }

  /// Collapses [line] when it opens a fold; returns whether it changed.
  bool collapse(int line) {
    if (!folds.containsKey(line) || !_collapsed.add(line)) return false;
    _invalidateDerived();
    return true;
  }

  /// Expands [line]; returns whether it was collapsed.
  bool expand(int line) {
    if (!_collapsed.remove(line)) return false;
    _invalidateDerived();
    return true;
  }

  /// Collapses every fold but the one around the whole document, so its
  /// entries stay in sight. Returns whether anything changed.
  bool collapseAll() {
    final before = _collapsed.length;
    final outer = folds[0];
    for (final line in folds.keys) {
      if (line == 0 && outer!.lastLine == starts.length - 1) continue;
      _collapsed.add(line);
    }
    if (_collapsed.length == before) return false;
    _invalidateDerived();
    return true;
  }

  /// Expands every fold.
  void clearCollapsed() {
    if (_collapsed.isEmpty) return;
    _collapsed.clear();
    _invalidateDerived();
  }

  /// Expands folds matching [test]; returns how many were opened.
  int openFoldsWhere(bool Function(int line, _Fold fold) test) {
    final before = _collapsed.length;
    _collapsed.removeWhere((line) {
      final fold = folds[line];
      return fold != null && test(line, fold);
    });
    if (_collapsed.length != before) _invalidateDerived();
    return before - _collapsed.length;
  }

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

  /// Number of visible lines without materializing the list when unfolded.
  int get visibleCount => _collapsed.isEmpty ? starts.length : visible.length;

  /// Index in [visible] of the row showing [line].
  ///
  /// Direct indexing when nothing is folded; binary search otherwise.
  int displayIndexOf(int line) =>
      _collapsed.isEmpty ? line : _displayIndexOf(visible, line);

  /// Source line index for display row [displayIndex] without materializing
  /// [visible] when nothing is folded.
  int visibleLineAt(int displayIndex) =>
      _collapsed.isEmpty ? displayIndex : visible[displayIndex];

  List<int> get visible {
    final cached = _visibleCache;
    if (cached != null) return cached;
    JsonCodePerfCounters.visibleLineBuilds++;
    return JsonCodePerfCounters.time(
      'visibleLines',
      () => _visibleCache = [
        for (
          var i = 0;
          i < starts.length;
          i = (isCollapsed(i) ? folds[i]!.lastLine : i) + 1
        )
          i,
      ],
    );
  }

  /// Length of the longest visible line as rendered (folded lines count
  /// their ellipsized logical text).
  int get longestVisibleLength {
    final cached = _longestVisibleCache;
    if (cached != null) return cached;
    JsonCodePerfCounters.longestLineScans++;
    return JsonCodePerfCounters.time('longestLine', () {
      var longest = 0;
      var longestLine = 0;
      if (_collapsed.isEmpty) {
        for (var i = 0; i < starts.length; i++) {
          final count = endOf(i) - starts[i];
          if (count > longest) {
            longest = count;
            longestLine = i;
          }
        }
        _longestVisibleLine = longestLine;
      } else {
        for (final i in visible) {
          final count = lineTextLength(i);
          if (count > longest) longest = count;
        }
        _longestVisibleLine = null;
      }
      return _longestVisibleCache = longest;
    });
  }

  /// Logical length of [line] as rendered (a collapsed fold is its visible
  /// prefix, one ellipsis and its visible suffix).
  int lineTextLength(int line) {
    if (!isCollapsed(line)) return endOf(line) - starts[line];
    final fold = folds[line]!;
    return (fold.start - starts[line]) + 1 + (endOf(fold.lastLine) - fold.end);
  }

  /// Rendered text of [line], built without materializing hidden content.
  String lineText(int line) => lineTextSlice(line, 0, lineTextLength(line));

  /// Rendered text of [line] for logical range `[from, to)`.
  ///
  /// Offsets index the same [lineText] mapping, so a huge folded suffix can
  /// be rendered one bounded slice at a time.
  String lineTextSlice(int line, int from, int to) {
    final length = lineTextLength(line);
    final start = from.clamp(0, length);
    final end = to.clamp(start, length);
    if (!isCollapsed(line)) {
      return source.substring(starts[line] + start, starts[line] + end);
    }
    final fold = folds[line]!;
    final prefixLength = fold.start - starts[line];
    final buffer = StringBuffer();
    final prefixEnd = math.min(end, prefixLength);
    if (start < prefixEnd) {
      buffer.write(
        source.substring(starts[line] + start, starts[line] + prefixEnd),
      );
    }
    if (start <= prefixLength && end > prefixLength) buffer.write('…');
    final suffixStart = math.max(start, prefixLength + 1);
    if (suffixStart < end) {
      buffer.write(
        source.substring(
          fold.end + suffixStart - prefixLength - 1,
          fold.end + end - prefixLength - 1,
        ),
      );
    }
    return buffer.toString();
  }

  List<int> _sortedCollapsed() {
    final cached = _sortedCollapsedCache;
    if (cached != null) return cached;
    return _sortedCollapsedCache = _collapsed.toList()..sort();
  }

  List<_Fold> _topLevelCollapsed() {
    final cached = _topLevelCollapsedCache;
    if (cached != null) return cached;
    final sorted = _sortedCollapsed();
    final top = <_Fold>[];
    var maxEnd = -1;
    for (final line in sorted) {
      final fold = folds[line]!;
      if (fold.end <= maxEnd) continue;
      top.add(fold);
      if (fold.end > maxEnd) maxEnd = fold.end;
    }
    return _topLevelCollapsedCache = top;
  }

  /// Display text for source range `[start, end)`, built without
  /// materializing the whole draft.
  ///
  /// Collapsed folds render as an ellipsis plus zero-width joiners so every
  /// caret, clipboard, IME and undo offset continues to refer to the same
  /// source character (display length equals source length).
  String displayRange(int start, int end) {
    final from = start.clamp(0, source.length);
    final to = end.clamp(from, source.length);
    if (_collapsed.isEmpty || from == to) return source.substring(from, to);
    final top = _topLevelCollapsed();
    // First disjoint top-level fold ending after [from].
    var lo = 0;
    var hi = top.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (top[mid].end <= from) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final output = StringBuffer();
    var cursor = from;
    for (var i = lo; i < top.length; i++) {
      final fold = top[i];
      if (fold.start >= to) break;
      if (cursor < fold.start) {
        final visibleEnd = math.min(fold.start, to);
        output.write(source.substring(cursor, visibleEnd));
        cursor = visibleEnd;
      }
      if (cursor >= to) break;
      final hiddenEnd = math.min(fold.end, to);
      if (hiddenEnd <= cursor) continue;
      if (cursor == fold.start) {
        output.write('…');
        cursor++;
      }
      if (hiddenEnd > cursor) {
        output.write('\u2060' * (hiddenEnd - cursor));
        cursor = hiddenEnd;
      }
    }
    if (cursor < to) output.write(source.substring(cursor, to));
    return output.toString();
  }

  void retainFolds(_CodeLines previous) {
    if (previous._collapsed.isEmpty) return;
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
    for (final line in previous._collapsed) {
      final fold = previous.folds[line]!;
      final delta = source.length - old.length;
      if (fold.end >= head && fold.start <= old.length - tail) continue;
      final shift = fold.end < head ? 0 : delta;
      final next = lineAt((fold.start + shift - 1).clamp(0, source.length));
      final candidate = folds[next];
      if (candidate != null &&
          candidate.start == fold.start + shift &&
          candidate.end == fold.end + shift) {
        collapse(next);
      }
    }
  }
}

// JSON strings, punctuation, literals and numbers. Stop an incomplete string
// at a line break so an error on one line doesn't recolor the rest.
final _tokens = RegExp(
  r'"(?:[^"\\\r\n]|\\[^\r\n])*"?(\s*:)?|[{}\[\],:]|\b(?:true|false|null)\b|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?',
);

List<InlineSpan> _highlight(String text, JsonEditorStyle theme) =>
    JsonCodePerfCounters.time('highlight', () => _highlightImpl(text, theme));

List<InlineSpan> _highlightImpl(String text, JsonEditorStyle theme) {
  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final token in _tokens.allMatches(text)) {
    // A minified file may be a single very long line. Bound the paragraph's
    // style runs even when there is no off-screen line to break at.
    if (spans.length >= 3000) break;
    if (token.start > cursor) {
      spans.add(
        TextSpan(
          text: text.substring(cursor, token.start),
          style: theme.measurementTextStyle,
        ),
      );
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
  if (cursor < text.length) {
    spans.add(
      TextSpan(text: text.substring(cursor), style: theme.measurementTextStyle),
    );
  }
  return spans;
}

/// A match range to highlight, in source (UTF-16) offsets.
typedef _MatchRange = ({int start, int end, bool current});

/// A range of text, in source (UTF-16) offsets.
typedef _TextRange = ({int start, int end});

/// Splits flat [spans] at [ranges] boundaries and paints match backgrounds.
List<InlineSpan> _applyMatchHighlights(
  List<InlineSpan> spans,
  List<_MatchRange> ranges,
  JsonEditorStyle theme,
) {
  final palette = theme.palette;
  return _restyle(
    spans,
    ranges,
    theme.measurementTextStyle,
    (style, isCurrent) => style.copyWith(
      backgroundColor: isCurrent
          ? palette.currentMatchFill ?? palette.matchFill
          : palette.matchFill,
      color: isCurrent
          ? palette.currentMatchText ?? palette.matchText
          : palette.matchText,
    ),
  );
}

/// Splits flat [spans] at [ranges] boundaries and styles the parts inside.
List<InlineSpan> _restyle(
  List<InlineSpan> spans,
  List<_MatchRange> ranges,
  TextStyle fallback,
  TextStyle Function(TextStyle style, bool isCurrent) restyle,
) {
  if (ranges.isEmpty) return spans;
  final result = <InlineSpan>[];
  var offset = 0;
  var r = 0;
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
    while (r < ranges.length &&
        (ranges[r].end <= spanStart || ranges[r].start >= ranges[r].end)) {
      r++;
    }
    if (r >= ranges.length || ranges[r].start >= spanEnd) {
      result.add(span);
      continue;
    }
    var cursor = spanStart;
    var i = r;
    while (i < ranges.length && ranges[i].start < spanEnd) {
      final range = ranges[i];
      if (range.start < range.end) {
        final segStart = math.max(cursor, range.start);
        final segEnd = math.min(spanEnd, range.end);
        if (segStart < segEnd) {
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
              style: restyle(span.style ?? fallback, range.current),
            ),
          );
          cursor = segEnd;
        }
      }
      if (range.end <= spanEnd) {
        i++;
        r = i;
      } else {
        break;
      }
    }
    if (cursor < spanEnd) {
      result.add(
        TextSpan(
          text: cursor == spanStart ? text : text.substring(cursor - spanStart),
          style: span.style,
        ),
      );
    }
  }
  return result;
}

/// Match ranges intersecting viewer [line], mapped into `lineText` offsets
/// (folded lines map their visible prefix and suffix segments).
///
/// Only matches intersecting the logical range `[from, to)` are visited: a
/// multi-megabyte line with many matches never builds a range per match.
List<_MatchRange> _viewerLineRanges(
  _CodeLines lines,
  int line,
  List<JsonTextMatch> matches,
  int currentIndex, {
  int from = 0,
  int? to,
}) {
  if (matches.isEmpty) return const [];
  final lineStart = lines.starts[line];
  final collapsed = lines.isCollapsed(line);
  final _Fold? fold = collapsed ? lines.folds[line] : null;
  final logicalLength = lines.lineTextLength(line);
  final logicalStart = from.clamp(0, logicalLength);
  final logicalEnd = (to ?? logicalLength).clamp(logicalStart, logicalLength);
  if (logicalStart >= logicalEnd) return const [];

  // Matches are sorted by start and never overlap, so their ends are sorted
  // too: binary-search the first one ending after a source offset.
  int firstEndingAfter(int offset) {
    var lo = 0;
    var hi = matches.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (matches[mid].end <= offset) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  final ranges = <_MatchRange>[];
  void collect(int sourceFrom, int sourceTo, int logicalFrom) {
    if (sourceFrom >= sourceTo) return;
    for (var i = firstEndingAfter(sourceFrom); i < matches.length; i++) {
      final match = matches[i];
      if (match.start >= sourceTo) break;
      final start = math.max(match.start, sourceFrom);
      final end = math.min(match.end, sourceTo);
      if (start >= end) continue;
      ranges.add((
        start: logicalFrom + (start - sourceFrom),
        end: logicalFrom + (end - sourceFrom),
        current: i == currentIndex,
      ));
    }
  }

  if (fold == null) {
    collect(lineStart + logicalStart, lineStart + logicalEnd, logicalStart);
  } else {
    // Visible prefix before the fold.
    final prefixLength = fold.start - lineStart;
    final prefixEnd = math.min(logicalEnd, prefixLength);
    if (logicalStart < prefixEnd) {
      collect(lineStart + logicalStart, lineStart + prefixEnd, logicalStart);
    }
    // Visible suffix after the fold: lineText places it right after '…'.
    final suffixStart = math.max(logicalStart, prefixLength + 1);
    if (suffixStart < logicalEnd) {
      collect(
        fold.end + (suffixStart - prefixLength - 1),
        fold.end + (logicalEnd - prefixLength - 1),
        suffixStart,
      );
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

  /// Exact source range replaced by the current [applyEdit], so the line
  /// index rebases its suffix instead of diffing the whole draft.
  ({int start, int end})? _pendingHint;

  /// Exact changed range of the last [applyEdit], in source offsets.
  ({int start, int end, int insertedEnd})? _lastHint;

  /// Exact changed range of the last [applyEdit], or `null` after any other
  /// text change.
  ({int start, int end, int insertedEnd})? get lastEditHint => _lastHint;

  @override
  set value(TextEditingValue next) {
    if (!identical(next.text, text) && next.text != text) {
      final hint = _pendingHint;
      if (hint == null) _lastHint = null;
      lines = JsonCodePerfCounters.time(
        'lineIndex',
        () => lines.updated(
          next.text,
          changedStart: hint?.start,
          changedEnd: hint?.end,
        ),
      );
    }
    // Moving the caret inside hidden content (including error navigation)
    // reveals it before another keystroke can modify an invisible value;
    // an IME composition inside a fold is revealed for the same reason.
    final composing = next.composing;
    JsonCodePerfCounters.time('openFolds', () {
      lines.openFoldsWhere((line, fold) {
        bool inside(int offset) => offset > fold.start && offset < fold.end;
        return inside(next.selection.baseOffset) ||
            inside(next.selection.extentOffset) ||
            (composing.isValid &&
                (inside(composing.start) || inside(composing.end)));
      });
    });
    super.value = next;
  }

  /// Applies [next], which replaced source range `[start, end)`.
  ///
  /// The replaced range is trimmed to the part that actually changed inside
  /// it (bounded by the mounted window), so an edit keeps only its changed
  /// characters in the undo history and the line index only rebases what
  /// follows it.
  void applyEdit(
    TextEditingValue next, {
    required int start,
    required int end,
  }) {
    final before = text;
    final after = next.text;
    if (identical(before, after)) {
      _lastHint = null;
      value = next;
      return;
    }
    final removed = end - start;
    final inserted = after.length - (before.length - removed);
    final limit = math.min(removed, inserted);
    var prefix = 0;
    while (prefix < limit &&
        before.codeUnitAt(start + prefix) == after.codeUnitAt(start + prefix)) {
      prefix++;
    }
    // Compare the replaced range against its replacement, not the text
    // tails: a window edit in the middle of the draft shares no suffix with
    // the end of the whole draft.
    final insertedEnd = start + inserted;
    var suffix = 0;
    while (suffix < limit - prefix &&
        before.codeUnitAt(end - 1 - suffix) ==
            after.codeUnitAt(insertedEnd - 1 - suffix)) {
      suffix++;
    }
    _pendingHint = (start: start + prefix, end: end - suffix);
    _lastHint = (
      start: start + prefix,
      end: end - suffix,
      insertedEnd: insertedEnd - suffix,
    );
    try {
      value = next;
    } finally {
      _pendingHint = null;
    }
  }

  void setAllFolded(bool folded) {
    if (folded) {
      if (!lines.collapseAll()) return;
      // The caret cannot stay inside a fold.
      final offset = selection.extentOffset;
      for (final fold in lines._topLevelCollapsed()) {
        if (fold.start < offset && offset <= fold.end) {
          selection = TextSelection.collapsed(offset: fold.start);
          return;
        }
        if (fold.start >= offset) break;
      }
    } else {
      if (!lines.hasCollapsed) return;
      lines.clearCollapsed();
    }
    notifyListeners();
  }

  void toggle(int line) {
    final fold = lines.folds[line]!;
    if (!lines.expand(line)) {
      lines.collapse(line);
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

  /// The bracket beside the caret and the one it belongs to.
  List<_TextRange> bracketRanges = const [];

  /// What is wrong in the text, underlined.
  _TextRange? errorRange;

  String? _hlText;
  JsonEditorStyle? _hlTheme;
  List<InlineSpan>? _hlSpans;

  String? _spanText;
  JsonEditorStyle? _spanTheme;
  TextStyle? _spanBaseStyle;
  List<_MatchRange> _spanMatches = const [];
  List<_TextRange> _spanBrackets = const [];
  _TextRange? _spanError;
  TextSpan? _cachedSpan;

  List<InlineSpan> _highlightCached(String source) {
    final cached = _hlSpans;
    if (cached != null && identical(source, _hlText) && theme == _hlTheme) {
      return cached;
    }
    final built = _highlight(source, theme);
    _hlText = source;
    _hlTheme = theme;
    _hlSpans = built;
    return built;
  }

  static bool _sameRanges(List<_MatchRange> a, List<_MatchRange> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final displayed = drawableText(
      display.length == text.length ? display : text,
    );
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
            style: theme.measurementTextStyle.copyWith(
              decoration: TextDecoration.underline,
            ),
          ),
          ..._highlight(composing.textAfter(displayed), theme),
        ],
      );
    }
    final cachedSpan = _cachedSpan;
    if (cachedSpan != null &&
        identical(displayed, _spanText) &&
        theme == _spanTheme &&
        style == _spanBaseStyle &&
        listEquals(bracketRanges, _spanBrackets) &&
        errorRange == _spanError &&
        _sameRanges(matchRanges, _spanMatches)) {
      return cachedSpan;
    }
    final palette = theme.palette;
    var spans = _restyle(
      _highlightCached(displayed),
      [
        for (final (:start, :end) in bracketRanges)
          (start: start, end: end, current: false),
      ],
      theme.measurementTextStyle,
      (style, _) => style.copyWith(
        backgroundColor: palette.bracket.withValues(alpha: 0.24),
      ),
    );
    if (errorRange case (:final start, :final end)) {
      final error = palette.error ?? Theme.of(context).colorScheme.error;
      spans = _restyle(
        spans,
        [(start: start, end: end, current: false)],
        theme.measurementTextStyle,
        (style, _) => style.copyWith(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.wavy,
          decorationColor: error,
        ),
      );
    }
    final built = TextSpan(
      style: style,
      children: _applyMatchHighlights(spans, matchRanges, theme),
    );
    _spanText = displayed;
    _spanTheme = theme;
    _spanBaseStyle = style;
    _spanMatches = matchRanges.isEmpty ? const [] : List.of(matchRanges);
    _spanBrackets = bracketRanges;
    _spanError = errorRange;
    _cachedSpan = built;
    return built;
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
  TextStyle fallbackStyle,
) {
  if (ranges.isEmpty) return spans;
  final result = <InlineSpan>[];
  var offset = 0;
  var r = 0;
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
    while (r < ranges.length &&
        (ranges[r].end <= spanStart || ranges[r].start >= ranges[r].end)) {
      r++;
    }
    if (r >= ranges.length || ranges[r].start >= spanEnd) {
      result.add(span);
      continue;
    }
    var cursor = spanStart;
    var i = r;
    while (i < ranges.length && ranges[i].start < spanEnd) {
      final range = ranges[i];
      if (range.start < range.end) {
        final segStart = math.max(cursor, range.start);
        final segEnd = math.min(spanEnd, range.end);
        if (segStart < segEnd) {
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
              style: (span.style ?? fallbackStyle).copyWith(
                backgroundColor: color,
              ),
            ),
          );
          cursor = segEnd;
        }
      }
      if (range.end <= spanEnd) {
        i++;
        r = i;
      } else {
        break;
      }
    }
    if (cursor < spanEnd) {
      result.add(
        TextSpan(
          text: cursor == spanStart ? text : text.substring(cursor - spanStart),
          style: span.style,
        ),
      );
    }
  }
  return result;
}

/// One vertical indent-guide segment in content coordinates.
typedef _CodeGuideSegment = ({
  double x,
  double top,
  double bottom,
  bool active,
});

typedef _CodeFoldScope = ({int startLine, int endLine, int level});

/// Counts leading indentation levels of `[start, end)` in [source] in units
/// of [indentSpaces] spaces (a tab counts as one level).
///
/// Stops after [maxLevels] levels so a line with megabytes of indentation
/// never costs more than the deepest guide that can be painted.
int _codeIndentLevels(
  String source,
  int start,
  int end,
  int indentSpaces, {
  int maxLevels = 200,
}) {
  var spaces = 0;
  var tabs = 0;
  final limit = math.min(end, start + maxLevels * indentSpaces + 1);
  for (var i = start; i < limit; i++) {
    final c = source.codeUnitAt(i);
    if (c == 0x20) {
      spaces++;
    } else if (c == 0x09) {
      tabs++;
    } else {
      break;
    }
  }
  return math.min(tabs + spaces ~/ indentSpaces, maxLevels);
}

/// Whether `[start, end)` contains only whitespace, scanning at most
/// [scanLimit] code units (a line longer than that is not treated as blank).
bool _codeLineIsBlank(String source, int start, int end, int scanLimit) {
  final limit = math.min(end, start + scanLimit);
  for (var i = start; i < limit; i++) {
    final c = source.codeUnitAt(i);
    if (c != 0x20 && c != 0x09) return false;
  }
  return limit == end;
}

/// Returns the innermost fold scope enclosing [caretLine], or `null`.
_CodeFoldScope? _activeCodeFoldScope(
  _CodeLines lines,
  int caretLine,
  int indentSpaces,
) {
  if (caretLine < 0 || caretLine >= lines.starts.length) return null;
  _Fold? best;
  var bestStart = -1;
  for (final entry in lines.folds.entries) {
    final start = entry.key;
    if (start > caretLine) break;
    final fold = entry.value;
    if (fold.lastLine <= start) continue;
    if (start <= caretLine && caretLine <= fold.lastLine) {
      if (best == null || start > bestStart) {
        best = fold;
        bestStart = start;
      }
    }
  }
  if (best == null) return null;
  final levels = _codeIndentLevels(
    lines.source,
    lines.starts[bestStart],
    lines.endOf(bestStart),
    indentSpaces,
  );
  return (startLine: bestStart, endLine: best.lastLine, level: levels + 1);
}

/// Builds guide segments for [displayLines] (source line indices in display
/// order) aligned with actual leading whitespace. [textX] is the x of the
/// first text column.
List<_CodeGuideSegment> _codeGuideSegments(
  _CodeLines lines,
  List<int> displayLines, {
  required double lineHeight,
  required double indentWidth,
  required int indentSpaces,
  required double textX,
  _CodeFoldScope? activeScope,
}) {
  final segments = <_CodeGuideSegment>[];
  for (var d = 0; d < displayLines.length; d++) {
    final line = displayLines[d];
    final start = lines.starts[line];
    final end = lines.endOf(line);
    var levels = _codeIndentLevels(lines.source, start, end, indentSpaces);
    if (levels > 0 &&
        _codeLineIsBlank(lines.source, start, end, levels * indentSpaces + 1)) {
      levels--;
    }
    if (levels == 0) continue;
    final top = d * lineHeight;
    final inActiveLines =
        activeScope != null &&
        line > activeScope.startLine &&
        line < activeScope.endLine;
    for (var level = 1; level <= levels; level++) {
      segments.add((
        x: textX + (level - 1) * indentWidth + 0.5,
        top: top,
        bottom: top + lineHeight,
        active: inActiveLines && level == activeScope.level,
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
    this.activeColor,
    this.phaseOffset = 0.0,
  });

  /// Segments in canvas coordinates.
  final List<_CodeGuideSegment> segments;

  /// Dash pattern.
  final JsonEditorGuidePattern pattern;

  /// Stroke color.
  final Color color;

  /// Stroke width.
  final double width;

  /// Highlight color for the active enclosing fold guide.
  final Color? activeColor;

  /// Vertical phase offset in pixels so dashed guides align across rows.
  final double phaseOffset;

  @override
  void paint(Canvas canvas, Size size) {
    if (color == Colors.transparent || segments.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    final activePaint = activeColor != null
        ? (Paint()
            ..color = activeColor!
            ..strokeWidth = width + 0.4
            ..style = PaintingStyle.stroke)
        : paint;
    final dashHeight = pattern == JsonEditorGuidePattern.dotted ? 1.0 : 4.0;
    final dashSpace = pattern == JsonEditorGuidePattern.dotted ? 2.0 : 3.0;
    final period = dashHeight + dashSpace;
    for (final segment in segments) {
      final x = segment.x;
      if (x < 0 || x > size.width) continue;
      if (segment.bottom < 0 || segment.top > size.height) continue;
      final segPaint = segment.active ? activePaint : paint;
      if (pattern == JsonEditorGuidePattern.solid) {
        canvas.drawLine(
          Offset(x, segment.top),
          Offset(x, segment.bottom),
          segPaint,
        );
        continue;
      }
      final phase = period <= 0 ? 0.0 : (segment.top + phaseOffset) % period;
      var y = segment.top - phase;
      while (y < segment.bottom) {
        final from = y < segment.top ? segment.top : y;
        final to = (y + dashHeight)
            .clamp(segment.top, segment.bottom)
            .toDouble();
        if (to > from) {
          canvas.drawLine(Offset(x, from), Offset(x, to), segPaint);
        }
        y += period;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CodeGuidePainter oldDelegate) =>
      pattern != oldDelegate.pattern ||
      color != oldDelegate.color ||
      width != oldDelegate.width ||
      activeColor != oldDelegate.activeColor ||
      phaseOffset != oldDelegate.phaseOffset ||
      !identical(segments, oldDelegate.segments);
}

/// Test-only: applies [after] to an index built for [before] and compares the
/// incremental result with a fresh full scan.
@internal
///
/// Returns whether line starts and folds match exactly, whether the carried
/// visible/longest-line caches still match a fresh scan, and whether the perf
/// counters recorded an in-place rebase rather than a full scan.
({bool matches, bool cachesMatch, bool incremental}) debugCompareCodeLineIndex(
  String before,
  String after,
) {
  final base = _CodeLines(before);
  final incrementalBefore = JsonCodePerfCounters.incrementalIndexUpdates;
  final updated = base.updated(after);
  final incremental =
      JsonCodePerfCounters.incrementalIndexUpdates != incrementalBefore;
  final reference = _CodeLines(after);
  final cachedVisible = updated.visible;
  final expectedVisible = reference.visible;
  var visibleMatches = cachedVisible.length == expectedVisible.length;
  if (visibleMatches) {
    for (var i = 0; i < cachedVisible.length; i++) {
      if (cachedVisible[i] != expectedVisible[i]) {
        visibleMatches = false;
        break;
      }
    }
  }
  return (
    matches: _sameLineIndex(updated, reference),
    cachesMatch:
        visibleMatches &&
        updated.longestVisibleLength == reference.longestVisibleLength,
    incremental: incremental,
  );
}

bool _sameLineIndex(_CodeLines a, _CodeLines b) {
  if (a.starts.length != b.starts.length) return false;
  for (var i = 0; i < a.starts.length; i++) {
    if (a.starts[i] != b.starts[i]) return false;
  }
  if (a.folds.length != b.folds.length) return false;
  for (final entry in a.folds.entries) {
    final other = b.folds[entry.key];
    if (other == null ||
        other.start != entry.value.start ||
        other.end != entry.value.end ||
        other.lastLine != entry.value.lastLine) {
      return false;
    }
  }
  return true;
}

/// Test-only: applies [edits] one after another to a single index whose
/// derived caches were warmed first, comparing every step with a fresh scan.
///
/// Returns whether line starts/folds and the carried visible/longest-line
/// caches still match the uncached reference after every edit.
@internal
({bool matches, bool cachesMatch}) debugCompareCodeLineSequence(
  String source,
  Iterable<String Function(String)> edits,
) {
  var index = _CodeLines(source);
  var current = source;
  // Warm the caches so in-place rebases carry them across edits.
  index.visible;
  index.longestVisibleLength;
  var matches = true;
  var cachesMatch = true;
  for (final edit in edits) {
    final next = edit(current);
    index = index.updated(next);
    final reference = _CodeLines(next);
    matches &= _sameLineIndex(index, reference);
    final visible = index.visible;
    final expected = reference.visible;
    var same = visible.length == expected.length;
    for (var i = 0; same && i < visible.length; i++) {
      same = visible[i] == expected[i];
    }
    cachesMatch &=
        same && index.longestVisibleLength == reference.longestVisibleLength;
    current = next;
  }
  return (matches: matches, cachesMatch: cachesMatch);
}

/// Test-only: display text for `[start, end)` of [source] with [collapsed]
/// fold opener lines collapsed.
@internal
String debugCodeDisplayRange(
  String source,
  Set<int> collapsed,
  int start,
  int end,
) {
  final lines = _CodeLines(source);
  for (final line in collapsed) {
    lines.collapse(line);
  }
  return lines.displayRange(start, end);
}

/// Test-only: collapses [collapsed] folds on [source] and checks the cached
/// visible mapping, nearest-fold display lookup and longest-line length
/// against direct recomputation.
@internal
bool debugCodeLineCachesMatch(String source, Iterable<int> collapsed) {
  final lines = _CodeLines(source);
  for (final line in collapsed) {
    lines.collapse(line);
  }
  final reference = <int>[
    for (
      var i = 0;
      i < lines.starts.length;
      i = (lines.isCollapsed(i) ? lines.folds[i]!.lastLine : i) + 1
    )
      i,
  ];
  final cached = lines.visible;
  if (cached.length != reference.length) return false;
  for (var i = 0; i < reference.length; i++) {
    if (cached[i] != reference[i]) return false;
  }
  var longest = 0;
  for (final line in reference) {
    final count = lines.lineTextLength(line);
    if (count > longest) longest = count;
  }
  if (lines.longestVisibleLength != longest) return false;
  // Nearest fold boundary: the display index is the last visible line at or
  // before the source line.
  var display = 0;
  for (var line = 0; line < lines.starts.length; line++) {
    while (display + 1 < reference.length && reference[display + 1] <= line) {
      display++;
    }
    if (lines.displayIndexOf(line) != display) return false;
  }
  return true;
}
