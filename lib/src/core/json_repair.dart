import 'json_decoder.dart';

/// What [repairJson] changed at one place.
///
/// New kinds can appear in any minor release, so give a `switch` a default
/// case.
enum JsonRepairKind {
  /// A comment was removed.
  comment,

  /// A comma was added or removed.
  comma,

  /// Quotes were added or replaced around a key or text.
  quotes,

  /// A character inside a string was escaped, or a wrong escape fixed.
  escape,

  /// A word became `true`, `false`, or `null`.
  literal,

  /// A number was written the way JSON writes it.
  number,

  /// A closing bracket was added, replaced, or removed.
  bracket,

  /// A colon was added, or replaces another sign.
  colon,

  /// A missing value became `null`.
  missingValue,

  /// Text around the JSON, or an ellipsis inside it, was removed.
  extraText,

  /// Several values in a row became one array.
  severalValues,
}

/// One change made by [repairJson].
final class JsonRepairChange {
  /// Creates a change.
  const JsonRepairChange(this.kind, this.offset);

  /// What was changed.
  final JsonRepairKind kind;

  /// Where, as an offset in the original text.
  final int offset;

  @override
  bool operator ==(Object other) =>
      other is JsonRepairChange && kind == other.kind && offset == other.offset;

  @override
  int get hashCode => Object.hash(kind, offset);

  @override
  String toString() => 'JsonRepairChange(${kind.name} at $offset)';
}

/// The outcome of [repairJson].
final class JsonRepairResult {
  /// Creates a result.
  const JsonRepairResult(this.text, this.changes);

  /// Valid JSON. Everything that needed no repair, line breaks and
  /// indentation included, is as it was.
  final String text;

  /// What was changed, in the order of the original text. Empty when the
  /// text was valid already.
  final List<JsonRepairChange> changes;

  @override
  String toString() => 'JsonRepairResult(${changes.length} changes)';
}

/// Turns almost-valid JSON into JSON.
///
/// Handles what people and programs commonly write instead of JSON:
///
/// - comments, trailing commas, missing commas, and an ellipsis
/// - single quotes, typographic quotes, and unquoted keys or text
/// - `True`, `False`, `None`, and `undefined`; `NaN` and `Infinity` become
///   text, because JSON has no such numbers
/// - numbers such as `.5`, `+1`, `0xFF`, and `1_000`
/// - line breaks and unescaped quotes inside a string
/// - text that is cut off, and missing or mixed up closing brackets
/// - a Markdown code block, a JavaScript assignment, or a function call
///   around the JSON
/// - one value per line (NDJSON), which becomes an array
///
/// Some repairs are a guess, so show the result before you save it.
/// Throws a [FormatException] when nothing in [source] looks like JSON.
///
/// ```dart
/// final result = repairJson("{name: 'Ada', tags: ['math',],}");
/// result.text; // {"name": "Ada", "tags": ["math"]}
/// ```
JsonRepairResult repairJson(String source) {
  if (isJson(source)) return JsonRepairResult(source, const []);
  final repair = _Repair(source)..run();
  final text = repair.output;
  // A repair that is not JSON after all must never reach a document.
  if (!isJson(text)) {
    throw FormatException('Cannot repair this text', source, repair.position);
  }
  repair.changes.sort((a, b) => a.offset.compareTo(b.offset));
  return JsonRepairResult(text, List.unmodifiable(repair.changes));
}

/// How far a string is read on after a quote that could end it.
const int _kInnerQuoteReach = 2000;

enum _Frame { object, array, call }

enum _State { value, key, afterValue }

class _Repair {
  _Repair(this.source) : end = source.length;

  final String source;

  /// Where the JSON ends; before the end of a code block it sits in.
  int end;
  int position = 0;
  final List<JsonRepairChange> changes = [];

  final StringBuffer _out = StringBuffer();

  /// White space read since the last token, not written yet.
  String _gap = '';

  /// White space before a comma that is only written once a value follows.
  String? _commaGap;
  int _commaOffset = 0;

  final List<_Frame> _stack = [];

  /// How many frames of each kind are open.
  final List<int> _open = List.filled(_Frame.values.length, 0);

  /// The line and its indentation each open container starts on.
  final List<({int line, String indent})> _starts = [];
  int _line = 0;
  String _indent = '';

  void _push(_Frame frame) {
    _stack.add(frame);
    _starts.add((line: _line, indent: _indent));
    _open[frame.index]++;
  }

  _Frame _pop() {
    final frame = _stack.removeLast();
    _starts.removeLast();
    _open[frame.index]--;
    return frame;
  }

  /// Whether nothing was written since the last opening bracket.
  bool _justOpened = false;
  int _rootValues = 0;

  String get output {
    final text = _out.toString();
    return _rootValues > 1 ? '[\n$text\n]' : text;
  }

  void _note(JsonRepairKind kind, [int? offset]) =>
      changes.add(JsonRepairChange(kind, offset ?? position));

  Never _fail() =>
      throw FormatException('Cannot repair this text', source, position);

  int get _code => position < end ? source.codeUnitAt(position) : -1;

  int _codeAt(int index) =>
      index >= 0 && index < end ? source.codeUnitAt(index) : -1;

  bool _startsWith(String text) =>
      position + text.length <= end && source.startsWith(text, position);

  // ---------------------------------------------------------------- output

  void _writeGap() {
    if (_gap.isEmpty) return;
    _writeSpace(_gap);
    _gap = '';
  }

  void _writeSpace(String space) {
    _out.write(space);
    final lineBreak = space.lastIndexOf('\n');
    if (lineBreak < 0) return;
    _line++;
    _indent = space.substring(lineBreak + 1);
  }

  /// Writes the comma that was held back, then the white space after it.
  void _beforeItem() {
    _justOpened = false;
    final commaGap = _commaGap;
    if (commaGap != null) {
      _writeSpace(commaGap);
      _out.write(',');
      _commaGap = null;
    }
    _writeGap();
  }

  /// Drops a comma with nothing after it.
  void _dropComma() {
    final commaGap = _commaGap;
    if (commaGap == null) return;
    _note(JsonRepairKind.comma, _commaOffset);
    _gap = commaGap + _gap;
    _commaGap = null;
  }

  // ----------------------------------------------------------------- input

  void run() {
    _enterCodeBlock();
    _skipLeadingText();
    var state = _State.value;
    while (true) {
      _skipSpace();
      switch (state) {
        case _State.value:
          state = _readValue();
        case _State.key:
          state = _readKey();
        case _State.afterValue:
          if (_stack.isEmpty) {
            if (!_nextRootValue()) return;
            state = _State.value;
          } else {
            state = _readSeparator();
          }
      }
    }
  }

  /// Moves into the first Markdown code block that holds JSON.
  void _enterCodeBlock() {
    final fence = source.indexOf('```');
    if (fence < 0) return;
    var start = fence + 3;
    while (start < source.length && _isWordCode(source.codeUnitAt(start))) {
      start++;
    }
    final before = source.substring(0, fence).trimLeft();
    if (before.startsWith('{') || before.startsWith('[')) return;
    final close = source.indexOf('```', start);
    _note(JsonRepairKind.extraText, fence);
    position = start;
    if (close >= 0) end = close;
    // The line break after the opening fence is not part of the JSON.
    while (_isPlainSpace(_code)) {
      position++;
    }
    while (end > position && _isPlainSpace(source.codeUnitAt(end - 1))) {
      end--;
    }
  }

  /// Skips `data = `, `callback(`, or a sentence before the first bracket.
  void _skipLeadingText() {
    _skipSpace();
    final code = _code;
    if (code < 0) _fail();
    if (!_isWordCode(code) || _isDigit(code)) return;
    var bracket = position;
    while (bracket < end) {
      final next = source.codeUnitAt(bracket);
      if (next == _openBrace || next == _openBracket) break;
      if (_isQuote(next) || next == _comma) return;
      bracket++;
    }
    if (bracket >= end) return;
    final text = source.substring(position, bracket).trimRight();
    // `key: {` without outer braces is a value of its own kind, not text.
    if (_literalOf(text) != null) return;
    _note(JsonRepairKind.extraText);
    _gap = '';
    position = bracket;
    _droppedLeadingText = true;
  }

  bool _droppedLeadingText = false;

  /// Whether another top-level value follows the one just read.
  bool _nextRootValue() {
    while (true) {
      final code = _code;
      if (code < 0) {
        _writeGap();
        return false;
      }
      if (code == _semicolon ||
          code == _closeParen ||
          code == _closeBrace ||
          code == _closeBracket) {
        _note(
          code == _closeBrace || code == _closeBracket
              ? JsonRepairKind.bracket
              : JsonRepairKind.extraText,
        );
        position++;
        _skipSpace();
        continue;
      }
      final comma = code == _comma;
      if (comma) {
        position++;
        _skipSpace();
      }
      final next = _code;
      if (_droppedLeadingText || next < 0 || !_startsValue(next)) {
        if (comma && next < 0) {
          _note(JsonRepairKind.comma, position);
        } else if (next == _colon && !_droppedLeadingText) {
          _fail();
        } else if (next >= 0) {
          _note(JsonRepairKind.extraText);
          position = end;
        }
        _gap = '';
        return false;
      }
      if (_rootValues == 1) _note(JsonRepairKind.severalValues);
      _out.write(',');
      if (_gap.isEmpty) _gap = ' ';
      return true;
    }
  }

  _State _readValue() {
    final code = _code;
    final frame = _stack.isEmpty ? null : _stack.last;
    if (frame == _Frame.array) {
      if (code == _comma) {
        _note(JsonRepairKind.comma);
        position++;
        return _State.value;
      }
      if (_skipEllipsis()) return _State.value;
    }
    if (code < 0 ||
        code == _closeBracket ||
        code == _closeBrace ||
        code == _closeParen ||
        code == _comma ||
        code == _semicolon) {
      if (frame == _Frame.array) {
        _dropComma();
        return _close();
      }
      if (frame == null) _fail();
      // A property, or a call such as `f()`, without a value.
      _note(JsonRepairKind.missingValue);
      if (_gap.isEmpty && frame == _Frame.object) _gap = ' ';
      _writeGap();
      _out.write('null');
      return _State.afterValue;
    }
    if (code == _colon) _fail();

    _beforeItem();
    if (frame == null) _rootValues++;
    if (code == _openBrace) {
      position++;
      _out.write('{');
      _push(_Frame.object);
      _justOpened = true;
      return _State.key;
    }
    if (code == _openBracket) {
      position++;
      _out.write('[');
      _push(_Frame.array);
      _justOpened = true;
      return _State.value;
    }
    if (_isQuote(code)) {
      _out.write(_readStrings());
      return _State.afterValue;
    }
    return _readBareValue();
  }

  _State _readKey() {
    final code = _code;
    if (code == _comma || code == _semicolon) {
      _note(JsonRepairKind.comma);
      position++;
      return _State.key;
    }
    if (_skipEllipsis()) return _State.key;
    if (code < 0 || code == _closeBrace || code == _closeBracket) {
      _dropComma();
      return _close();
    }
    if (_isQuote(code)) {
      _beforeItem();
      _out.write(_readString(isKey: true));
    } else {
      final start = position;
      var stop = position;
      while (stop < end && !_endsKey(source.codeUnitAt(stop))) {
        stop++;
      }
      final name = source.substring(start, stop).trimRight();
      if (name.isEmpty) _fail();
      _beforeItem();
      _note(JsonRepairKind.quotes);
      _out.write(_quoted(name));
      position = start + name.length;
    }

    _skipSpace();
    if (_code == _colon) {
      position++;
      _writeGap();
      _out.write(':');
    } else if (_code == _equals) {
      _note(JsonRepairKind.colon);
      position++;
      if (_code == _greater) position++;
      _gap = '';
      _out.write(':');
    } else {
      _note(JsonRepairKind.colon);
      _out.write(':');
      if (_startsValue(_code) && _gap.isEmpty) _gap = ' ';
    }
    return _State.value;
  }

  /// Reads what follows a value inside a container.
  _State _readSeparator() {
    final frame = _stack.last;
    final next = frame == _Frame.object ? _State.key : _State.value;
    final code = _code;
    if (frame == _Frame.call) {
      // Only the first argument counts.
      if (code >= 0 && code != _closeParen) {
        final close = source.indexOf(')', position);
        position = close >= 0 && close < end ? close : end;
      }
      if (_code == _closeParen) position++;
      _pop();
      _gap = '';
      return _State.afterValue;
    }
    if (code == _comma || code == _semicolon) {
      if (code == _semicolon) _note(JsonRepairKind.comma);
      _commaOffset = position;
      _commaGap = _gap;
      _gap = '';
      position++;
      return next;
    }
    if (code < 0 || code == _closeBrace || code == _closeBracket) {
      return _close();
    }
    if (_skipEllipsis()) return _State.afterValue;
    if (code == _closeParen || code == _colon) _fail();
    // Another item without a comma before it.
    _note(JsonRepairKind.comma, position);
    _out.write(',');
    if (_gap.isEmpty) _gap = ' ';
    return next;
  }

  /// Closes the innermost container at a closing bracket or the end.
  _State _close() {
    _justOpened = false;
    final start = _starts.last;
    final frame = _pop();
    final own = frame == _Frame.object ? _closeBrace : _closeBracket;
    final code = _code;
    if (code == own) {
      _writeGap();
      position++;
    } else {
      _note(JsonRepairKind.bracket);
      final other = frame == _Frame.object ? _Frame.array : _Frame.object;
      // `[1, 2}`: the bracket belongs to an outer container, or it is the
      // wrong one. It is when closing the outermost container here would
      // leave more items behind.
      if (code >= 0 &&
          (_open[other.index] == 0 ||
              _stack.length == 1 && _hasMoreItems(position + 1))) {
        _writeGap();
        position++;
      } else if (start.line != _line) {
        // A bracket added to several lines gets a line of its own.
        _writeSpace('\n${start.indent}');
      }
    }
    _out.write(frame == _Frame.object ? '}' : ']');
    return _State.afterValue;
  }

  /// Whether a comma and something after it follow at [index].
  bool _hasMoreItems(int index) {
    var next = index;
    while (_isPlainSpace(_codeAt(next))) {
      next++;
    }
    if (_codeAt(next) != _comma) return false;
    do {
      next++;
    } while (_isPlainSpace(_codeAt(next)));
    return _startsValue(_codeAt(next));
  }

  bool _skipEllipsis() {
    final dots = _startsWith('...')
        ? 3
        : _code == 0x2026
        ? 1
        : 0;
    if (dots == 0) return false;
    _note(JsonRepairKind.extraText);
    position += dots;
    _skipSpace();
    // `1, 2, ...` and `..., 9` each have one comma too many.
    if (_code == _comma && (_commaGap != null || _justOpened)) {
      position++;
    }
    if (!_gap.contains('\n')) _gap = '';
    return true;
  }

  // ----------------------------------------------------------- white space

  /// Reads white space into [_gap] and drops comments.
  void _skipSpace() {
    final buffer = StringBuffer(_gap);
    while (position < end) {
      final code = source.codeUnitAt(position);
      if (_isPlainSpace(code)) {
        buffer.writeCharCode(code);
        position++;
      } else if (_isOddSpace(code)) {
        // A byte order mark or a typographic space.
        if (code != 0xFEFF) buffer.write(' ');
        position++;
      } else if (_startsComment(position)) {
        _note(JsonRepairKind.comment);
        _skipComment();
        final kept = _withoutBlankLine(buffer.toString());
        buffer
          ..clear()
          ..write(kept);
      } else {
        break;
      }
    }
    _gap = buffer.toString();
  }

  /// [gap] without the line, or the trailing spaces, a comment stood in.
  String _withoutBlankLine(String gap) {
    final next = _code;
    if (next >= 0 && next != 0x0A && next != 0x0D) return gap;
    var length = gap.length;
    while (length > 0 && (gap[length - 1] == ' ' || gap[length - 1] == '\t')) {
      length--;
    }
    if (length > 0 && gap[length - 1] == '\n') length--;
    if (length > 0 && gap[length - 1] == '\r') length--;
    return gap.substring(0, length);
  }

  bool _startsComment(int index) {
    final code = _codeAt(index);
    final next = _codeAt(index + 1);
    if (code == 0x2F) return next == 0x2F || next == 0x2A;
    // `#fff` is text, `# note` is a comment.
    return code == 0x23 && (next == 0x20 || next == 0x21 || next == 0x23);
  }

  void _skipComment() {
    if (_startsWith('/*')) {
      final close = source.indexOf('*/', position + 2);
      position = close < 0 || close + 2 > end ? end : close + 2;
      return;
    }
    while (position < end) {
      final code = source.codeUnitAt(position);
      if (code == 0x0A || code == 0x0D) return;
      position++;
    }
  }

  // --------------------------------------------------------------- strings

  /// Reads a string and any others joined to it with `+`.
  String _readStrings() {
    var text = _readString();
    while (true) {
      var next = position;
      while (next < end && _isPlainSpace(source.codeUnitAt(next))) {
        next++;
      }
      if (_codeAt(next) != 0x2B) return text;
      next++;
      while (next < end && _isPlainSpace(source.codeUnitAt(next))) {
        next++;
      }
      if (!_isQuote(_codeAt(next))) return text;
      _note(JsonRepairKind.quotes);
      position = next;
      final more = _readString();
      text = text.substring(0, text.length - 1) + more.substring(1);
    }
  }

  /// Reads one quoted string and returns it as a JSON string.
  String _readString({bool isKey = false}) {
    final start = position;
    final quote = source.codeUnitAt(start);
    for (final triple in const ['"""', "'''"]) {
      final close = _startsWith(triple)
          ? source.indexOf(triple, start + 3)
          : -1;
      if (close >= 0 && close < end) {
        _note(JsonRepairKind.quotes);
        position = close + 3;
        return _quoted(source.substring(start + 3, close));
      }
    }

    final buffer = StringBuffer('"');
    // Notes are only kept for the reading that is used in the end.
    final notes = <JsonRepairChange>[
      if (quote != 0x22) JsonRepairChange(JsonRepairKind.quotes, start),
    ];
    // The first quote that could end the string, if a later one does not.
    ({int position, int length, int notes})? candidate;
    ({int position, int length, int notes})? lastInner;

    String finish(int next, int length, int noteCount) {
      changes.addAll(notes.take(noteCount));
      position = next;
      return '${buffer.toString().substring(0, length)}"';
    }

    // Until where the answer of [_continuesOnNextLine] holds.
    var nextQuote = -1;

    var index = start + 1;
    while (index < end) {
      // Quotes inside a text come close together. Without a limit, a text
      // full of them would be read again from each one to its end.
      if (candidate != null && index > candidate.position + _kInnerQuoteReach) {
        break;
      }
      final code = source.codeUnitAt(index);
      if (_closesQuote(quote, code)) {
        if (_endsString(index + 1, isKey: isKey)) {
          return finish(index + 1, buffer.length, notes.length);
        }
        final inner = (
          position: index + 1,
          length: buffer.length,
          notes: notes.length,
        );
        // `"a, "b": 1`: this quote ends the next key, so the quote before it
        // starts that key, and the string itself was never closed.
        if (!isKey && lastInner != null && _isColonAfter(index + 1)) {
          return _endWithoutQuote(
            start,
            lastInner.position - 1,
            buffer.toString().substring(0, lastInner.length),
            notes.take(lastInner.notes),
          );
        }
        lastInner = inner;
        candidate ??= inner;
        notes.add(JsonRepairChange(JsonRepairKind.escape, index));
        buffer.write(code == 0x22 ? r'\"' : String.fromCharCode(code));
        index++;
      } else if (code == 0x5C) {
        index = _readEscape(index, buffer, notes);
      } else if (code == 0x0A || code == 0x0D) {
        if (candidate != null) break;
        if (index > nextQuote) {
          nextQuote = _continuesOnNextLine(quote, index);
          if (nextQuote < 0) {
            return _endWithoutQuote(start, index, buffer.toString(), notes);
          }
        }
        notes.add(JsonRepairChange(JsonRepairKind.escape, index));
        buffer.write(code == 0x0A ? r'\n' : r'\r');
        index++;
      } else {
        if (code < 0x20 || (code == 0x22 && quote != 0x22)) {
          if (code < 0x20) {
            notes.add(JsonRepairChange(JsonRepairKind.escape, index));
          }
          buffer.write(_escapeCode(code));
        } else {
          buffer.writeCharCode(code);
        }
        index++;
      }
    }
    if (candidate != null) {
      return finish(candidate.position, candidate.length, candidate.notes);
    }
    return _endWithoutQuote(start, end, buffer.toString(), notes);
  }

  /// Ends a string that has no closing quote before [stop], the end of its
  /// line or of the text. Commas and brackets at its end are not part of it.
  String _endWithoutQuote(
    int start,
    int stop,
    String text,
    Iterable<JsonRepairChange> notes,
  ) {
    changes
      ..addAll(notes)
      ..add(JsonRepairChange(JsonRepairKind.quotes, stop));
    var length = text.length;
    var next = stop;
    var trimmed = length;
    while (length > 1 && next > start + 1) {
      final code = text.codeUnitAt(length - 1);
      if (code == _comma || code == _closeBrace || code == _closeBracket) {
        trimmed = length - 1;
      } else if (!_isPlainSpace(code)) {
        break;
      }
      length--;
      next--;
    }
    position = stop - (text.length - trimmed);
    return '${text.substring(0, trimmed)}"';
  }

  /// Reads the escape at [index] into [buffer]; returns the offset after it.
  int _readEscape(
    int index,
    StringBuffer buffer,
    List<JsonRepairChange> notes,
  ) {
    final next = _codeAt(index + 1);
    switch (next) {
      case 0x22 || 0x5C || 0x2F || 0x62 || 0x66 || 0x6E || 0x72 || 0x74:
        buffer
          ..writeCharCode(0x5C)
          ..writeCharCode(next);
        return index + 2;
      case 0x75:
        final digits = _hexDigits(index + 2, 4);
        if (digits != null) {
          buffer.write('\\u$digits');
          return index + 6;
        }
        // Cut off in the middle of the escape.
        if (index + 6 > end) {
          notes.add(JsonRepairChange(JsonRepairKind.escape, index));
          return end;
        }
      case 0x78:
        final digits = _hexDigits(index + 2, 2);
        if (digits != null) {
          notes.add(JsonRepairChange(JsonRepairKind.escape, index));
          buffer.write('\\u00$digits');
          return index + 4;
        }
      case 0x0A || 0x0D:
        // A JavaScript line continuation.
        notes.add(JsonRepairChange(JsonRepairKind.escape, index));
        return index + (next == 0x0D && _codeAt(index + 2) == 0x0A ? 3 : 2);
      case -1:
        notes.add(JsonRepairChange(JsonRepairKind.escape, index));
        return end;
      case 0x27 || 0x60:
        notes.add(JsonRepairChange(JsonRepairKind.escape, index));
        buffer.writeCharCode(next);
        return index + 2;
    }
    // Not an escape, as in `C:\data`.
    notes.add(JsonRepairChange(JsonRepairKind.escape, index));
    buffer.write(r'\\');
    return index + 1;
  }

  String? _hexDigits(int index, int count) {
    if (index + count > end) return null;
    final digits = source.substring(index, index + count);
    return RegExp(r'^[0-9a-fA-F]+$').hasMatch(digits) ? digits : null;
  }

  /// Whether a quote followed by the text at [index] ends its string.
  bool _endsString(int index, {required bool isKey}) {
    var next = index;
    while (next < end) {
      final code = source.codeUnitAt(next);
      if (code == 0x0A || code == 0x0D) return true;
      if (!_isPlainSpace(code)) break;
      next++;
    }
    final code = _codeAt(next);
    if (code < 0 ||
        code == _comma ||
        isKey &&
            (code == _colon ||
                code == _equals ||
                code == _openBrace ||
                code == _openBracket ||
                code == 0x2D ||
                _isDigit(code)) ||
        code == _semicolon ||
        code == _closeBrace ||
        code == _closeBracket ||
        code == _closeParen ||
        code == 0x2B ||
        _startsComment(next)) {
      return true;
    }
    // `"a" "b"` misses a comma.
    return next > index && _isQuote(code);
  }

  bool _isColonAfter(int index) {
    var next = index;
    while (_isPlainSpace(_codeAt(next))) {
      next++;
    }
    return _codeAt(next) == _colon;
  }

  /// Where the string interrupted by the line break at [index] ends, or `-1`
  /// when it misses its closing quote.
  int _continuesOnNextLine(int quote, int index) {
    var next = index;
    while (next < end) {
      final code = source.codeUnitAt(next);
      if (code == 0x5C) {
        next += 2;
        continue;
      }
      if (_closesQuote(quote, code)) {
        // An opening quote of the next key or value is followed by text.
        var after = next + 1;
        while (after < end && _isPlainSpace(source.codeUnitAt(after))) {
          after++;
        }
        final code = _codeAt(after);
        final ends =
            code < 0 ||
            code == _comma ||
            code == _closeBrace ||
            code == _closeBracket ||
            code == _closeParen;
        return ends ? next : -1;
      }
      next++;
    }
    return -1;
  }

  // ---------------------------------------------------------- bare values

  /// Reads a number, a word, a function call, or text without quotes.
  _State _readBareValue() {
    final start = position;
    var stop = start;
    while (stop < end && _isBareCode(source.codeUnitAt(stop))) {
      stop++;
    }
    final word = source.substring(start, stop);

    // `ObjectId("...")`, `new Date(0)`: the argument is the value.
    if (word.isNotEmpty && _isWordCode(word.codeUnitAt(0)) ||
        word.startsWith(r'$')) {
      var name = stop;
      if (word == 'new') {
        while (_isPlainSpace(_codeAt(name))) {
          name++;
        }
        while (_isBareCode(_codeAt(name))) {
          name++;
        }
      }
      if (_codeAt(name) == _openParen && !_isDigit(word.codeUnitAt(0))) {
        _note(JsonRepairKind.extraText);
        position = name + 1;
        _push(_Frame.call);
        return _State.value;
      }
    }

    final written = _literalOf(word) ?? _numberOf(word);
    if (written != null && _endsBareValue(stop)) {
      if (written != word) {
        _note(
          _literalOf(word) != null
              ? JsonRepairKind.literal
              : JsonRepairKind.number,
        );
      }
      _out.write(written);
      position = stop;
      return _State.afterValue;
    }

    // Cut off inside a word or number.
    if (stop == end && stop == source.length) {
      final completed = _completeWord(word);
      if (completed != null) {
        _note(
          _isDigit(completed.codeUnitAt(0)) || completed.startsWith('-')
              ? JsonRepairKind.number
              : JsonRepairKind.literal,
        );
        _out.write(completed);
        position = stop;
        return _State.afterValue;
      }
    }

    // Text without quotes, up to the next comma, bracket, or line.
    while (stop < end) {
      final code = source.codeUnitAt(stop);
      if (code == _comma ||
          code == _closeBrace ||
          code == _closeBracket ||
          code == 0x0A ||
          code == 0x0D ||
          (_isPlainSpace(_codeAt(stop - 1)) && _startsComment(stop))) {
        break;
      }
      stop++;
    }
    final text = source.substring(start, stop).trimRight();
    if (text.isEmpty) _fail();
    _note(JsonRepairKind.quotes);
    _out.write(_quoted(text));
    position = start + text.length;
    return _State.afterValue;
  }

  /// Whether a number or literal ending at [index] stands alone.
  bool _endsBareValue(int index) {
    var next = index;
    while (next < end) {
      final code = source.codeUnitAt(next);
      if (code == 0x0A || code == 0x0D) return true;
      if (!_isPlainSpace(code)) break;
      next++;
    }
    final code = _codeAt(next);
    if (code < 0 || !_isBareCode(code) || _startsComment(next)) return true;
    // `1 2` and `1 name: 2` miss a comma, `12 Main Street` is text.
    var stop = next;
    while (stop < end && _isBareCode(source.codeUnitAt(stop))) {
      stop++;
    }
    final word = source.substring(next, stop);
    if (_literalOf(word) != null || _numberOf(word) != null) return true;
    if (word.endsWith(':')) return true;
    while (_isPlainSpace(_codeAt(stop))) {
      stop++;
    }
    return _codeAt(stop) == _colon || word.contains(':');
  }

  static String? _literalOf(String word) => switch (word) {
    'true' || 'True' || 'TRUE' => 'true',
    'false' || 'False' || 'FALSE' => 'false',
    'null' || 'Null' || 'NULL' || 'None' || 'nil' || 'undefined' => 'null',
    _ => null,
  };

  static String? _completeWord(String word) {
    if (word.isEmpty) return null;
    for (final (full, value) in const [
      ('true', 'true'),
      ('false', 'false'),
      ('null', 'null'),
      ('True', 'true'),
      ('False', 'false'),
      ('None', 'null'),
      ('undefined', 'null'),
    ]) {
      if (full.startsWith(word)) return value;
    }
    final number = RegExp(r'^(-?\d+(?:\.\d+)?)(?:\.|[eE][+-]?)?$')
        .firstMatch(word);
    return number == null ? null : _numberOf(number[1]!);
  }

  static final _jsonNumber = RegExp(
    r'^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$',
  );
  static final _looseNumber = RegExp(
    r'^([+-]?)(0|[1-9][\d_]*)?(?:\.([\d_]*))?([eE][+-]?\d+)?$',
  );
  static final _hexNumber = RegExp(r'^([+-]?)0[xX]([0-9a-fA-F]+)$');

  /// [word] as a JSON number, or `null` when it is something else. Digits
  /// with a leading zero are more likely a code than a number.
  static String? _numberOf(String word) {
    if (_jsonNumber.hasMatch(word)) return word;
    final hex = _hexNumber.firstMatch(word);
    if (hex != null) {
      final value = BigInt.parse(hex[2]!, radix: 16);
      return '${hex[1] == '-' ? '-' : ''}$value';
    }
    final loose = _looseNumber.firstMatch(word);
    if (loose == null) return null;
    final whole = (loose[2] ?? '').replaceAll('_', '');
    final fraction = (loose[3] ?? '').replaceAll('_', '');
    if (whole.isEmpty && fraction.isEmpty) return null;
    final written =
        '${loose[1] == '-' ? '-' : ''}${whole.isEmpty ? '0' : whole}'
        '${fraction.isEmpty ? '' : '.$fraction'}${loose[4] ?? ''}';
    return _jsonNumber.hasMatch(written) ? written : null;
  }

  // ------------------------------------------------------------ characters

  static const int _openBrace = 0x7B;
  static const int _closeBrace = 0x7D;
  static const int _openBracket = 0x5B;
  static const int _closeBracket = 0x5D;
  static const int _openParen = 0x28;
  static const int _closeParen = 0x29;
  static const int _comma = 0x2C;
  static const int _colon = 0x3A;
  static const int _semicolon = 0x3B;
  static const int _equals = 0x3D;
  static const int _greater = 0x3E;

  static bool _isPlainSpace(int code) =>
      code == 0x20 || code == 0x0A || code == 0x0D || code == 0x09;

  static bool _isOddSpace(int code) =>
      code == 0xA0 ||
      (code >= 0x2000 && code <= 0x200B) ||
      code == 0x2028 ||
      code == 0x2029 ||
      code == 0x202F ||
      code == 0x205F ||
      code == 0x3000 ||
      code == 0xFEFF ||
      code == 0x0B ||
      code == 0x0C;

  static bool _isDigit(int code) => code >= 0x30 && code <= 0x39;

  static bool _isWordCode(int code) =>
      _isDigit(code) ||
      (code | 0x20) >= 0x61 && (code | 0x20) <= 0x7A ||
      code == 0x5F ||
      code == 0x24;

  static bool _isDoubleQuote(int code) =>
      code == 0x22 || (code >= 0x201C && code <= 0x201F);

  static bool _isQuote(int code) =>
      _isDoubleQuote(code) ||
      code == 0x27 ||
      code == 0x60 ||
      code == 0xB4 ||
      (code >= 0x2018 && code <= 0x201B);

  static bool _closesQuote(int open, int code) {
    if (open == 0x22 || open == 0x27) return code == open;
    if (_isDoubleQuote(open)) return _isDoubleQuote(code);
    return _isQuote(code) && !_isDoubleQuote(code);
  }

  /// Whether [code] can be part of a word or number without quotes.
  static bool _isBareCode(int code) =>
      code >= 0 &&
      !_isPlainSpace(code) &&
      code != _comma &&
      code != _openBrace &&
      code != _closeBrace &&
      code != _openBracket &&
      code != _closeBracket &&
      code != _openParen &&
      code != _closeParen &&
      code != _semicolon &&
      code != 0x22;

  static bool _endsKey(int code) =>
      code == _colon ||
      code == _equals ||
      code == _comma ||
      code == _semicolon ||
      code == _openBrace ||
      code == _closeBrace ||
      code == _openBracket ||
      code == _closeBracket ||
      code == 0x0A ||
      code == 0x0D ||
      code == 0x22;

  static bool _startsValue(int code) =>
      code == _openBrace ||
      code == _openBracket ||
      code == 0x2D ||
      code == 0x2B ||
      code == 0x2E ||
      _isQuote(code) ||
      _isWordCode(code);

  static String _escapeCode(int code) => switch (code) {
    0x22 => r'\"',
    0x5C => r'\\',
    0x08 => r'\b',
    0x09 => r'\t',
    0x0A => r'\n',
    0x0C => r'\f',
    0x0D => r'\r',
    _ => '\\u${code.toRadixString(16).padLeft(4, '0')}',
  };

  static String _quoted(String text) {
    final buffer = StringBuffer('"');
    for (var i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (code < 0x20 || code == 0x22 || code == 0x5C) {
        buffer.write(_escapeCode(code));
      } else {
        buffer.writeCharCode(code);
      }
    }
    buffer.write('"');
    return buffer.toString();
  }
}
