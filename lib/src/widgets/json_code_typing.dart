import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:meta/meta.dart';

const int _newline = 0x0A;
const int _space = 0x20;
const int _tab = 0x09;
const int _quote = 0x22;
const int _singleQuote = 0x27;
const int _backslash = 0x5C;

/// The bracket that closes [opener], or `-1`.
int _closerOf(int opener) => switch (opener) {
  0x7B => 0x7D,
  0x5B => 0x5D,
  _ => -1,
};

/// The bracket that [closer] closes, or `-1`.
int _openerOf(int closer) => switch (closer) {
  0x7D => 0x7B,
  0x5D => 0x5B,
  _ => -1,
};

bool _isBlank(int unit) => unit == _space || unit == _tab;

/// Helps with typing JSON, on a keyboard and on a touch screen alike.
///
/// It sees what the user typed as a change of the text, so it does not matter
/// which keyboard it came from. Pasted text and text that an input method is
/// still composing stay as they are.
@internal
class JsonTypingFormatter extends TextInputFormatter {
  /// Creates a formatter.
  JsonTypingFormatter({
    required this.indent,
    required this.autoIndent,
    required this.closePairs,
  });

  /// One level of indentation.
  final String indent;

  /// Whether a new line starts below the text of the one before it.
  final bool autoIndent;

  /// Whether brackets and quotes come in pairs.
  final bool closePairs;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final selection = oldValue.selection;
    if (!selection.isValid ||
        !newValue.selection.isCollapsed ||
        !newValue.composing.isCollapsed) {
      return newValue;
    }
    final text = oldValue.text;
    final start = selection.start;
    final end = selection.end;
    final caret = newValue.selection.baseOffset;
    final typed = newValue.text.length - (text.length - (end - start));
    if (typed == 1 &&
        caret == start + 1 &&
        newValue.text.startsWith(text.substring(0, start)) &&
        newValue.text.endsWith(text.substring(end))) {
      return _typed(newValue.text.codeUnitAt(start), text, start, end) ??
          newValue;
    }
    if (typed == -1 &&
        start == end &&
        caret == start - 1 &&
        newValue.text.startsWith(text.substring(0, caret)) &&
        newValue.text.endsWith(text.substring(start))) {
      return _erased(text, start) ?? newValue;
    }
    return newValue;
  }

  TextEditingValue? _typed(int unit, String text, int start, int end) {
    if (unit == _newline) {
      final (:insertion, :caret) = jsonNewline(
        text,
        start,
        end,
        indent: indent,
        autoIndent: autoIndent,
      );
      return _replaced(text, start, end, insertion, caret);
    }
    if (_openerOf(unit) != -1) return _closed(unit, text, start, end);
    final quote = unit == _quote || unit == _singleQuote;
    if (!quote && _closerOf(unit) == -1) return null;

    final state = _stateAt(text, start);
    final next = end < text.length ? text.codeUnitAt(end) : -1;
    if (state.quoted) {
      // Typing the quote that is there already ends the string.
      return unit == _quote &&
              closePairs &&
              start == end &&
              !state.escaped &&
              next == _quote
          ? _caretAt(text, start + 1)
          : null;
    }
    // Only double quotes are JSON.
    final opener = quote ? '"' : String.fromCharCode(unit);
    final plain = unit == _singleQuote
        ? _replaced(text, start, end, opener, 1)
        : null;
    if (!closePairs) return plain;
    final closer = quote ? '"' : String.fromCharCode(_closerOf(unit));
    if (start != end) {
      final selected = text.substring(start, end);
      if (quote && selected.contains(RegExp('["\n]'))) return plain;
      return TextEditingValue(
        text: text.replaceRange(start, end, '$opener$selected$closer'),
        selection: TextSelection(baseOffset: start + 1, extentOffset: end + 1),
      );
    }
    final beforeQuote = start > 0 ? text.codeUnitAt(start - 1) : -1;
    final endsWord = quote && (beforeQuote == _quote || _isWord(beforeQuote));
    if (endsWord || !_canCloseBefore(next)) return plain;
    return _replaced(text, start, end, '$opener$closer', 1);
  }

  /// A typed closing bracket: over the one that is there already, or aligned
  /// with the line that it closes.
  TextEditingValue? _closed(int unit, String text, int start, int end) {
    if (start != end || _stateAt(text, start).quoted) return null;
    if (closePairs && start < text.length && text.codeUnitAt(start) == unit) {
      return _caretAt(text, start + 1);
    }
    if (!autoIndent) return null;
    final lineStart = _lineStart(text, start);
    if (lineStart == 0 || _indentEnd(text, lineStart) < start) return null;
    var line = _lineStart(text, lineStart - 1);
    var lineEnd = lineStart - 1;
    while (line > 0 && text.substring(line, lineEnd).trim().isEmpty) {
      lineEnd = line - 1;
      line = _lineStart(text, lineEnd);
    }
    var width = _indentEnd(text, line) - line;
    final last = text.substring(line, lineEnd).trimRight();
    if (last.isEmpty) return null;
    if (_closerOf(last.codeUnitAt(last.length - 1)) == -1) {
      width = math.max(0, width - indent.length);
    }
    if (width >= start - lineStart) return null;
    final aligned = text.substring(lineStart, lineStart + width);
    return _replaced(
      text,
      lineStart,
      end,
      '$aligned${String.fromCharCode(unit)}',
      width + 1,
    );
  }

  /// Backspace: takes an empty pair away as a whole, and indentation one
  /// level at a time.
  TextEditingValue? _erased(String text, int start) {
    final erased = text.codeUnitAt(start - 1);
    if (closePairs && start < text.length) {
      final next = text.codeUnitAt(start);
      final state = _stateAt(text, start);
      final emptyString =
          erased == _quote &&
          next == _quote &&
          state.quoted &&
          state.quoteStart == start - 1;
      if (emptyString || !state.quoted && next == _closerOf(erased)) {
        return _replaced(text, start - 1, start + 1, '', 0);
      }
    }
    if (!autoIndent || erased != _space || indent.length < 2) return null;
    final lineStart = _lineStart(text, start);
    final width = start - lineStart;
    for (var i = lineStart; i < start; i++) {
      if (text.codeUnitAt(i) != _space) return null;
    }
    final extra = width % indent.length;
    final level = extra == 0 ? indent.length : extra;
    return _replaced(text, start - level, start, '', 0);
  }
}

/// What a new line in place of `[start, end)` of [text] inserts, and where in
/// it the caret goes.
///
/// It keeps the indentation of the line, one level deeper after an opening
/// bracket. A bracket that closes right after the caret gets its own line.
@internal
({String insertion, int caret}) jsonNewline(
  String text,
  int start,
  int end, {
  required String indent,
  required bool autoIndent,
}) {
  if (!autoIndent) return (insertion: '\n', caret: 1);
  final lineStart = _lineStart(text, start);
  final current = text.substring(
    lineStart,
    math.min(start, _indentEnd(text, lineStart)),
  );
  final opener = _stateAt(text, start).lastUnit;
  final closer = _closerOf(opener);
  if (closer == -1) {
    return (insertion: '\n$current', caret: 1 + current.length);
  }
  final caret = 1 + current.length + indent.length;
  final splits =
      start == end && end < text.length && text.codeUnitAt(end) == closer;
  return (
    insertion: splits ? '\n$current$indent\n$current' : '\n$current$indent',
    caret: caret,
  );
}

/// The bracket beside [caret] in [text] and the one it belongs to, or `null`.
///
/// The bracket after the caret counts before the one in front of it. [text]
/// has to start outside a string.
@internal
({int open, int close})? jsonBracketsAt(String text, int caret) {
  bool isBracket(int offset) {
    if (offset < 0 || offset >= text.length) return false;
    final unit = text.codeUnitAt(offset);
    return _openerOf(unit) != -1 || _closerOf(unit) != -1;
  }

  final target = isBracket(caret) ? caret : caret - 1;
  if (!isBracket(target)) return null;
  final opened = <int>[];
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit == _quote) {
      // To the end of the string, or of the line of one that has no end.
      for (i++; i < text.length; i++) {
        final inside = text.codeUnitAt(i);
        if (inside == _quote || inside == _newline) break;
        if (inside == _backslash) i++;
      }
    } else if (_closerOf(unit) != -1) {
      opened.add(i);
    } else if (_openerOf(unit) != -1) {
      if (opened.isEmpty) {
        if (i >= target) return null;
        continue;
      }
      final open = opened.removeLast();
      if (open == target || i == target) {
        return text.codeUnitAt(open) == _openerOf(unit)
            ? (open: open, close: i)
            : null;
      }
    }
  }
  return null;
}

/// What stands on the line of [offset] before it. A string never spans lines.
///
/// `lastUnit` is the last character outside strings that is not blank, or
/// `-1` inside a string or without one.
({bool quoted, bool escaped, int quoteStart, int lastUnit}) _stateAt(
  String text,
  int offset,
) {
  var quoted = false;
  var escaped = false;
  var quoteStart = -1;
  var last = -1;
  for (var i = _lineStart(text, offset); i < offset; i++) {
    final unit = text.codeUnitAt(i);
    if (quoted) {
      if (escaped) {
        escaped = false;
      } else if (unit == _backslash) {
        escaped = true;
      } else if (unit == _quote) {
        quoted = false;
        last = unit;
      }
    } else if (unit == _quote) {
      quoted = true;
      quoteStart = i;
    } else if (!_isBlank(unit)) {
      last = unit;
    }
  }
  return (
    quoted: quoted,
    escaped: escaped,
    quoteStart: quoteStart,
    lastUnit: quoted ? -1 : last,
  );
}

int _lineStart(String text, int offset) =>
    offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;

int _indentEnd(String text, int lineStart) {
  var end = lineStart;
  while (end < text.length && _isBlank(text.codeUnitAt(end))) {
    end++;
  }
  return end;
}

/// Whether a pair can open before [next]: at the end of a line, or before
/// what follows a value.
bool _canCloseBefore(int next) =>
    next == -1 ||
    next <= _space ||
    next == 0x2C ||
    next == 0x3A ||
    _openerOf(next) != -1;

bool _isWord(int unit) =>
    unit >= 0x30 && unit <= 0x39 ||
    unit >= 0x41 && unit <= 0x5A ||
    unit >= 0x61 && unit <= 0x7A ||
    unit == 0x5F ||
    unit >= 0x80;

TextEditingValue _caretAt(String text, int offset) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: offset),
);

TextEditingValue _replaced(
  String text,
  int start,
  int end,
  String insertion,
  int caret,
) => _caretAt(text.replaceRange(start, end, insertion), start + caret);
