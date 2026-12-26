import 'package:meta/meta.dart';

import 'json_number.dart';

/// Decodes JSON [source] like `jsonDecode`, keeping numbers exact.
///
/// The result uses the same types as `jsonDecode` (growable lists and
/// insertion-ordered `Map<String, dynamic>`), except that a number a [num]
/// cannot write back unchanged becomes a [JsonNumber]. Later duplicates of an
/// object key replace earlier ones, as in `jsonDecode`.
///
/// Decoding is iterative, so nesting depth never consumes the call stack.
/// Malformed input throws a [FormatException] with [source] and the offset of
/// the problem.
@internal
Object? decodeJson(String source) => _JsonDecoder(source).decode();

/// Pending container state: the container being filled and, for an object,
/// the key its next value belongs to.
class _Container {
  _Container.object() : map = <String, dynamic>{}, list = null;
  _Container.array() : map = null, list = <dynamic>[];

  final Map<String, dynamic>? map;
  final List<dynamic>? list;
  String key = '';

  Object get value => map ?? list!;
}

class _JsonDecoder {
  _JsonDecoder(this.source) : length = source.length;

  final String source;
  final int length;
  int position = 0;

  Object? decode() {
    final stack = <_Container>[];
    while (true) {
      _skipWhitespace();
      // Read one value; opening brackets push and continue with their first
      // child instead of recursing.
      Object? value;
      final code = position < length ? source.codeUnitAt(position) : -1;
      if (code == 0x7B) {
        position++;
        final container = _Container.object();
        _skipWhitespace();
        if (!_take(0x7D)) {
          _readKey(container);
          stack.add(container);
          continue;
        }
        value = container.value;
      } else if (code == 0x5B) {
        position++;
        final container = _Container.array();
        _skipWhitespace();
        if (!_take(0x5D)) {
          stack.add(container);
          continue;
        }
        value = container.value;
      } else {
        value = _readScalar(code);
      }

      // Attach the finished value, then close every container it completes.
      while (true) {
        _skipWhitespace();
        if (stack.isEmpty) {
          if (position < length) _fail();
          return value;
        }
        final container = stack.last;
        final map = container.map;
        if (map != null) {
          map[container.key] = value;
        } else {
          container.list!.add(value);
        }
        if (_take(0x2C)) {
          if (map != null) {
            _skipWhitespace();
            _readKey(container);
          }
          break;
        }
        if (!_take(map != null ? 0x7D : 0x5D)) _fail();
        stack.removeLast();
        value = container.value;
      }
    }
  }

  void _skipWhitespace() {
    while (position < length) {
      final code = source.codeUnitAt(position);
      if (code != 0x20 && code != 0x0A && code != 0x0D && code != 0x09) return;
      position++;
    }
  }

  bool _take(int code) {
    if (position >= length || source.codeUnitAt(position) != code) return false;
    position++;
    return true;
  }

  /// Reads `"key" :` into [container].
  void _readKey(_Container container) {
    if (position >= length || source.codeUnitAt(position) != 0x22) _fail();
    container.key = _readString();
    _skipWhitespace();
    if (!_take(0x3A)) _fail();
  }

  Object? _readScalar(int code) {
    switch (code) {
      case 0x22:
        return _readString();
      case 0x74:
        _readLiteral('true');
        return true;
      case 0x66:
        _readLiteral('false');
        return false;
      case 0x6E:
        _readLiteral('null');
        return null;
      default:
        if (code == 0x2D || (code >= 0x30 && code <= 0x39)) {
          return _readNumber();
        }
        _fail();
    }
  }

  void _readLiteral(String literal) {
    if (!source.startsWith(literal, position)) _fail();
    position += literal.length;
  }

  Object _readNumber() {
    final start = position;
    var dot = -1;
    var hasExponent = false;
    _take(0x2D);
    // A leading zero stands alone.
    if (!_take(0x30)) _skipDigits();
    if (position < length && source.codeUnitAt(position) == 0x2E) {
      dot = position++;
      _skipDigits();
    }
    if (position < length && (source.codeUnitAt(position) | 0x20) == 0x65) {
      hasExponent = true;
      position++;
      if (!_take(0x2B)) _take(0x2D);
      _skipDigits();
    }
    return exactJsonNumberIn(
      source,
      start,
      position,
      dot: dot,
      hasExponent: hasExponent,
    );
  }

  void _skipDigits() {
    final start = position;
    while (position < length) {
      final code = source.codeUnitAt(position);
      if (code < 0x30 || code > 0x39) break;
      position++;
    }
    if (position == start) _fail();
  }

  String _readString() {
    final start = ++position;
    while (position < length) {
      final code = source.codeUnitAt(position);
      if (code == 0x22) return source.substring(start, position++);
      if (code == 0x5C) return _readEscapedString(start);
      if (code < 0x20) _fail();
      position++;
    }
    _fail();
  }

  String _readEscapedString(int start) {
    final buffer = StringBuffer();
    var chunk = start;
    while (position < length) {
      final code = source.codeUnitAt(position);
      if (code == 0x22) {
        buffer.write(source.substring(chunk, position++));
        return buffer.toString();
      }
      if (code < 0x20) _fail();
      if (code != 0x5C) {
        position++;
        continue;
      }
      buffer.write(source.substring(chunk, position));
      position++;
      if (position >= length) _fail();
      final escape = source.codeUnitAt(position);
      final decoded = switch (escape) {
        0x22 || 0x5C || 0x2F => escape,
        0x62 => 0x08,
        0x66 => 0x0C,
        0x6E => 0x0A,
        0x72 => 0x0D,
        0x74 => 0x09,
        0x75 => _readUnicodeEscape(),
        _ => _fail(),
      };
      buffer.writeCharCode(decoded);
      position++;
      chunk = position;
    }
    _fail();
  }

  /// Reads the four digits after `\u`, leaving [position] on the last one.
  int _readUnicodeEscape() {
    var value = 0;
    for (var i = 0; i < 4; i++) {
      position++;
      if (position >= length) _fail();
      final code = source.codeUnitAt(position);
      final lower = code | 0x20;
      final int digit;
      if (code >= 0x30 && code <= 0x39) {
        digit = code - 0x30;
      } else if (lower >= 0x61 && lower <= 0x66) {
        digit = lower - 0x61 + 10;
      } else {
        _fail();
      }
      value = value * 16 + digit;
    }
    return value;
  }

  Never _fail() {
    throw FormatException(
      position < length ? 'Unexpected character' : 'Unexpected end of input',
      source,
      position,
    );
  }
}
