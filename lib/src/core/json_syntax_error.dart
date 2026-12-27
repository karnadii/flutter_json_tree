import 'package:meta/meta.dart';

import 'text_boundaries.dart';

/// What is wrong in text that is not JSON.
///
/// [JsonSyntaxError.token] holds the part of the text that the message names.
enum JsonSyntaxErrorCode {
  /// There is no JSON in the text.
  emptyText,

  /// A comma without a value after it. The token is what follows.
  extraComma,

  /// Two values without a comma between them. The token is the second one.
  missingComma,

  /// A key without a colon. The token is the key.
  missingColon,

  /// A key without a value. The token is the key.
  missingValue,

  /// A value without a key. The token is what stands there instead.
  missingKey,

  /// A key without quotes. The token is the key.
  unquotedKey,

  /// Text without quotes. The token is the text.
  unquotedText,

  /// `True`, `None`, or `undefined`. The token is what JSON calls it.
  wrongLiteral,

  /// Single or typographic quotes.
  wrongQuotes,

  /// A comment.
  comment,

  /// Text without its closing quote.
  unclosedText,

  /// A quote in the middle of text.
  unescapedQuote,

  /// A tab or another control character in text. The token is its escape.
  controlCharacter,

  /// A backslash before a character that needs none. The token is both.
  badEscape,

  /// A number that JSON does not know. The token is the number.
  badNumber,

  /// An object or array that is not closed. The token is the bracket.
  missingBracket,

  /// A closing bracket without an opening one. The token is the bracket.
  extraBracket,

  /// More text after the value of the document.
  extraContent,

  /// Any other character. The token is the character.
  unexpectedCharacter,
}

/// Thrown for text that is not JSON.
///
/// [message] says in English what is wrong. `JsonEditorStrings.syntaxError`
/// says it in the language of the app.
final class JsonSyntaxError implements FormatException {
  /// Creates an error.
  const JsonSyntaxError(
    this.code, {
    required this.source,
    required this.offset,
    required this.length,
    this.token = '',
  });

  /// What is wrong.
  final JsonSyntaxErrorCode code;

  @override
  final String source;

  /// Where in [source] the mistake starts.
  @override
  final int offset;

  /// How many characters are wrong; `0` when something is missing at
  /// [offset].
  final int length;

  /// The part of the text that the message names, or an empty string.
  final String token;

  @override
  String get message => describe(messages[code]!);

  /// Puts [token] into [template].
  @internal
  String describe(String template) => template.replaceAll('{token}', token);

  /// The English messages.
  @internal
  static const Map<JsonSyntaxErrorCode, String> messages = {
    JsonSyntaxErrorCode.emptyText: 'The text is empty',
    JsonSyntaxErrorCode.extraComma: 'Extra comma before {token}',
    JsonSyntaxErrorCode.missingComma: 'Missing comma before {token}',
    JsonSyntaxErrorCode.missingColon: 'Missing : after {token}',
    JsonSyntaxErrorCode.missingValue: 'Missing value for {token}',
    JsonSyntaxErrorCode.missingKey: 'Missing key before {token}',
    JsonSyntaxErrorCode.unquotedKey: 'The key {token} needs double quotes',
    JsonSyntaxErrorCode.unquotedText: '{token} needs double quotes',
    JsonSyntaxErrorCode.wrongLiteral: 'Use {token} instead',
    JsonSyntaxErrorCode.wrongQuotes: 'Use double quotes',
    JsonSyntaxErrorCode.comment: 'JSON has no comments',
    JsonSyntaxErrorCode.unclosedText: 'Missing closing quote',
    JsonSyntaxErrorCode.unescapedQuote: r'Write \" for a quote inside text',
    JsonSyntaxErrorCode.controlCharacter: 'Write {token} for this character',
    JsonSyntaxErrorCode.badEscape:
        r'Unknown escape {token}, write \\ for a backslash',
    JsonSyntaxErrorCode.badNumber: '{token} is not a JSON number',
    JsonSyntaxErrorCode.missingBracket: 'Missing closing {token}',
    JsonSyntaxErrorCode.extraBracket: 'Extra closing {token}',
    JsonSyntaxErrorCode.extraContent: 'Text after the end of the JSON',
    JsonSyntaxErrorCode.unexpectedCharacter: 'Unexpected {token}',
  };

  @override
  String toString() {
    final before = source.substring(0, offset);
    final line = '\n'.allMatches(before).length + 1;
    final column = offset - before.lastIndexOf('\n');
    return 'JsonSyntaxError: $message (at line $line, character $column)';
  }
}

/// What JSON allows at the place where decoding stopped.
@internal
enum JsonExpected {
  /// A value, or the end of an empty array.
  value,

  /// A key, after a comma or an opening bracket.
  key,

  /// The colon after a key.
  colon,

  /// A comma or the closing bracket after a value.
  commaOrClose,

  /// Nothing: the document is complete.
  end,

  /// The rest of a string.
  text,

  /// The character after a backslash.
  escape,

  /// Digits.
  digits,
}

/// Finds out what is wrong in [source] at [position], where a decoder expected
/// something else.
///
/// [closer] is the bracket that closes the innermost open container, or an
/// empty string. [start] is where the last key or string starts.
@internal
JsonSyntaxError explainJsonError(
  String source,
  int position,
  JsonExpected expected, {
  required String closer,
  required int start,
}) => _Explainer(source, position, closer, start).explain(expected);

class _Explainer {
  _Explainer(this.source, this.position, this.closer, this.start);

  final String source;
  final int position;
  final String closer;
  final int start;

  late final String next = position < source.length ? source[position] : '';

  /// The end of what stands before [position], without white space.
  late final int before = () {
    var end = position;
    while (end > 0 && _isSpace(source.codeUnitAt(end - 1))) {
      end--;
    }
    return end;
  }();

  late final String previous = before > 0 ? source[before - 1] : '';

  JsonSyntaxError explain(JsonExpected expected) => switch (expected) {
    JsonExpected.text => _text(),
    JsonExpected.escape => _escape(),
    JsonExpected.digits => _word(_wordStart(position)),
    JsonExpected.value => _value(),
    JsonExpected.key => _key(),
    JsonExpected.colon => _common() ?? _colon(),
    JsonExpected.commaOrClose || JsonExpected.end => _afterValue(),
  };

  JsonSyntaxError _error(
    JsonSyntaxErrorCode code,
    int from,
    int to, [
    String token = '',
  ]) => JsonSyntaxError(
    code,
    source: source,
    offset: from,
    length: to - from,
    token: drawableText(token),
  );

  JsonSyntaxError _text() {
    // A line break ends the search for the closing quote.
    if (next.isEmpty || next == '\n' || next == '\r') {
      return _error(JsonSyntaxErrorCode.unclosedText, start, position);
    }
    final code = next.codeUnitAt(0);
    final escape = code == 0x09
        ? r'\t'
        : '\\u${code.toRadixString(16).padLeft(4, '0')}';
    return _error(
      JsonSyntaxErrorCode.controlCharacter,
      position,
      position + 1,
      escape,
    );
  }

  JsonSyntaxError _escape() {
    if (next.isEmpty || next == '\n' || next == '\r') return _text();
    final slash = source.lastIndexOf(r'\', position - 1);
    var end = position;
    // Leave out half of a character and the quote that ends the text.
    if (next != '"' && !_isSurrogate(next.codeUnitAt(0))) end++;
    return _error(
      JsonSyntaxErrorCode.badEscape,
      slash,
      end,
      source.substring(slash, end),
    );
  }

  /// Mistakes that look the same everywhere outside a string.
  JsonSyntaxError? _common() {
    if (next == '#' || next == '/' && _isAt('//') || _isAt('/*')) {
      final block = _isAt('/*');
      final end = source.indexOf(block ? '*/' : '\n', position);
      return _error(
        JsonSyntaxErrorCode.comment,
        position,
        end == -1 ? source.length : end + (block ? 2 : 0),
      );
    }
    return null;
  }

  JsonSyntaxError? _quotes() {
    const closing = {
      "'": "'",
      '`': '`',
      '‘': '’',
      '’': '’',
      '“': '”',
      '”': '”',
    };
    final quote = closing[next];
    if (quote == null) return null;
    final end = source.indexOf(quote, position + 1);
    final line = source.indexOf('\n', position);
    final closes = end != -1 && (line == -1 || end < line);
    return _error(
      JsonSyntaxErrorCode.wrongQuotes,
      position,
      closes ? end + 1 : position + 1,
    );
  }

  JsonSyntaxError _value() {
    if (previous.isEmpty && next.isEmpty) {
      return _error(JsonSyntaxErrorCode.emptyText, 0, 0);
    }
    final common = _common() ?? _quotes();
    if (common != null) return common;
    final needsValue = previous == ':';
    if (next.isEmpty || next == '}' || next == ']' || next == ',') {
      if (needsValue) {
        return _error(
          JsonSyntaxErrorCode.missingValue,
          before,
          before,
          _tokenAt(start),
        );
      }
      if (next.isNotEmpty) return _comma();
      return _missingBracket();
    }
    if (_isWord(next.codeUnitAt(0))) return _word(position);
    return _unexpected();
  }

  JsonSyntaxError _key() {
    final common = _common() ?? _quotes();
    if (common != null) return common;
    if (next.isEmpty) return _missingBracket();
    if (next == ',' || next == '}') return _comma();
    if (next == ']') return _missingBracket();
    if (next == '{' || next == '[' || next == ':') {
      return _error(JsonSyntaxErrorCode.missingKey, position, position, next);
    }
    if (!_isWord(next.codeUnitAt(0))) return _unexpected();
    final end = _wordEnd(position);
    return _error(
      JsonSyntaxErrorCode.unquotedKey,
      position,
      end,
      _short(source.substring(position, end)),
    );
  }

  JsonSyntaxError _colon() =>
      _error(JsonSyntaxErrorCode.missingColon, before, before, _tokenAt(start));

  JsonSyntaxError _afterValue() {
    final common = _common();
    if (common != null) return common;
    if (next.isEmpty) return _missingBracket();
    final code = next.codeUnitAt(0);
    if (before == position && _isWord(code)) {
      // Straight after a value, so it belongs to it.
      if (previous == '"') {
        return _error(
          JsonSyntaxErrorCode.unescapedQuote,
          position - 1,
          position,
        );
      }
      if (_isWord(previous.codeUnitAt(0))) return _word(_wordStart(position));
    }
    if (next == '}' || next == ']') {
      return closer.isEmpty
          ? _error(
              JsonSyntaxErrorCode.extraBracket,
              position,
              position + 1,
              next,
            )
          : _missingBracket();
    }
    if (closer.isEmpty && next != ',' && next != ':') {
      return _error(
        JsonSyntaxErrorCode.extraContent,
        position,
        _lineEnd(position),
      );
    }
    const values = {'"', '{', '[', "'", '‘', '“'};
    if (values.contains(next) || _isWord(code)) {
      return _error(
        JsonSyntaxErrorCode.missingComma,
        before,
        before,
        _tokenAt(position),
      );
    }
    return _unexpected();
  }

  /// The comma before [position], or the one there.
  JsonSyntaxError _comma() {
    final bracket = next == '}' || next == ']';
    if (bracket && previous != ',') return _missingBracket();
    final offset = bracket ? before - 1 : position;
    var after = offset + 1;
    while (after < source.length && _isSpace(source.codeUnitAt(after))) {
      after++;
    }
    return after < source.length
        ? _error(
            JsonSyntaxErrorCode.extraComma,
            offset,
            offset + 1,
            _tokenAt(after),
          )
        : _unexpected();
  }

  JsonSyntaxError _missingBracket() => closer.isEmpty
      ? _unexpected()
      : _error(JsonSyntaxErrorCode.missingBracket, before, before, closer);

  JsonSyntaxError _unexpected() {
    if (next.isEmpty) {
      return _error(JsonSyntaxErrorCode.emptyText, position, position);
    }
    final end = _characterEnd(position);
    return _error(
      JsonSyntaxErrorCode.unexpectedCharacter,
      position,
      end,
      source.substring(position, end),
    );
  }

  /// A word that is no value, or a number that JSON writes differently.
  JsonSyntaxError _word(int from) {
    final end = _wordEnd(from);
    final word = source.substring(from, end);
    final literal = switch (word.toLowerCase()) {
      'true' => 'true',
      'false' => 'false',
      'null' || 'none' || 'nil' || 'undefined' => 'null',
      _ => null,
    };
    if (literal != null) {
      return _error(JsonSyntaxErrorCode.wrongLiteral, from, end, literal);
    }
    final number =
        RegExp(r'^[+\-.]?\d').hasMatch(word) ||
        RegExp(r'^[+\-.]*(NaN|Infinity)?$').hasMatch(word);
    return _error(
      number ? JsonSyntaxErrorCode.badNumber : JsonSyntaxErrorCode.unquotedText,
      from,
      end,
      _short(word),
    );
  }

  bool _isAt(String text) => source.startsWith(text, position);

  int _wordStart(int offset) {
    var result = offset;
    while (result > 0 && _isWord(source.codeUnitAt(result - 1))) {
      result--;
    }
    return result;
  }

  int _wordEnd(int offset) {
    var result = offset;
    while (result < source.length && _isWord(source.codeUnitAt(result))) {
      result++;
    }
    return result;
  }

  int _lineEnd(int offset) {
    final end = source.indexOf('\n', offset);
    return end == -1 ? source.length : end;
  }

  /// The string, word, or character at [offset], for a message.
  String _tokenAt(int offset) {
    if (source.codeUnitAt(offset) == 0x22) {
      var end = offset + 1;
      while (end < source.length && end - offset <= _maxToken) {
        final unit = source.codeUnitAt(end++);
        if (unit == 0x22 || unit == 0x0A) break;
        if (unit == 0x5C) end++;
      }
      return _short(source.substring(offset, end.clamp(0, source.length)));
    }
    final end = _wordEnd(offset);
    return end > offset
        ? _short(source.substring(offset, end))
        : source.substring(offset, _characterEnd(offset));
  }

  int _characterEnd(int offset) =>
      _isPair(source, offset) ? offset + 2 : offset + 1;

  static const int _maxToken = 24;

  /// A long [token] would push the rest of the message off the screen.
  static String _short(String token) {
    if (token.length <= _maxToken) return token;
    var end = _maxToken - 1;
    if (_isPair(token, end - 1)) end--;
    return '${token.substring(0, end)}…';
  }
}

bool _isSpace(int unit) =>
    unit == 0x20 || unit == 0x0A || unit == 0x0D || unit == 0x09;

bool _isSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDFFF;

/// Whether the character at [offset] takes two units.
bool _isPair(String text, int offset) =>
    offset + 1 < text.length &&
    text.codeUnitAt(offset) & 0xFC00 == 0xD800 &&
    text.codeUnitAt(offset + 1) & 0xFC00 == 0xDC00;

/// Letters, digits, and what numbers and names have between them.
bool _isWord(int unit) =>
    unit >= 0x30 && unit <= 0x39 ||
    unit >= 0x41 && unit <= 0x5A ||
    unit >= 0x61 && unit <= 0x7A ||
    unit == 0x5F ||
    unit == 0x24 ||
    unit == 0x2B ||
    unit == 0x2D ||
    unit == 0x2E ||
    unit >= 0xC0 && !_isTypographic(unit) && !_isSurrogate(unit);

bool _isTypographic(int unit) => unit >= 0x2000 && unit <= 0x206F;
