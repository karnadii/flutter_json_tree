part of 'json_tree_code_view.dart';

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

List<InlineSpan> _highlight(String text, JsonTreeStyle theme) {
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

class _CodeBuffer extends TextEditingController {
  late JsonTreeStyle theme;
  _CodeLines lines = _CodeLines('');

  // Keep a single platform text input and selection across the whole draft,
  // but limit expensive per-token spans to the viewport and its surroundings.
  int firstColored = 0;
  int lastColored = 0;

  List<InlineSpan> _colored(String displayed) {
    final start = firstColored.clamp(0, displayed.length);
    final end = lastColored.clamp(start, displayed.length);
    if (end <= start) return _highlight(displayed, theme);
    return [
      if (start > 0) TextSpan(text: displayed.substring(0, start)),
      ..._highlight(displayed.substring(start, end), theme),
      if (end < displayed.length) TextSpan(text: displayed.substring(end)),
    ];
  }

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

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final displayed = lines.display;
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
    return TextSpan(style: style, children: _colored(displayed));
  }
}
