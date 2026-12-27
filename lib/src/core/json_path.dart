import 'json_node.dart';
import 'json_number.dart';

/// Evaluates a JSONPath expression against a flat tree produced by `parseJson`.
///
/// Follows RFC 9535. Supported syntax:
/// - `$` — the document root.
/// - `.key`, `['key']`, `["key"]` — named child.
/// - `[0]`, `[-1]` — array index; a negative one counts from the end.
/// - `[1:3]`, `[::2]`, `[::-1]` — array slice `[start:end:step]`.
/// - `.*`, `[*]` — all direct children.
/// - `[?@.price < 10]` — children for which the filter is true, where `@` is
///   the child. Filters have `==`, `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`,
///   `!`, parentheses, and the functions `length`, `count`, `match`,
///   `search`, and `value`. A path alone tests whether it finds anything.
/// - `['a', 'b']`, `[0, 2:4]` — several selectors at once.
/// - `..key`, `..*`, `..[?@.id]` — the same on every level below. The
///   starting node itself is never returned.
///
/// Results never contain a node twice nor synthetic closing-bracket rows.
/// `..` returns them in document order, other segments in the order of the
/// selectors. Values from nested-JSON strings count as strings in filters.
///
/// The whole expression is validated even when [nodes] is empty; a valid
/// expression against an empty document simply produces no matches.
/// Malformed syntax throws a [FormatException].
List<JsonNode> evaluateJsonPath(List<JsonNode> nodes, String expression) {
  final segments = _Parser(expression.trim()).parse();
  if (nodes.isEmpty) return [];
  return _Evaluator(nodes).run(segments, nodes.first);
}

/// The children of [parent] for which [filter] is true, in order.
///
/// [filter] is what comes after `[?` in a JSONPath, for example
/// `@.price < 10`. Throws a [FormatException] when it is malformed.
List<JsonNode> filterJsonChildren(
  List<JsonNode> nodes,
  JsonNode parent,
  String filter,
) {
  final selector = _FilterSelector(_Parser(filter).parseFilter());
  return _Evaluator(nodes)._children([parent], [selector]);
}

/// Deepest nesting of parentheses and filters in an expression.
const int _maxNesting = 100;

// ---------------------------------------------------------------------------
// Expression model
// ---------------------------------------------------------------------------

/// One step of a path: selectors for the children, or with [recursive] for
/// everything below.
final class _Segment {
  const _Segment(this.selectors, {required this.recursive});

  final List<_Selector> selectors;
  final bool recursive;
}

sealed class _Selector {
  const _Selector();

  /// Whether [child] of [parent] is selected.
  bool matches(JsonNode child, JsonNode parent, _Evaluator evaluator);
}

final class _WildcardSelector extends _Selector {
  const _WildcardSelector();

  @override
  bool matches(JsonNode child, JsonNode parent, _Evaluator evaluator) => true;
}

final class _KeySelector extends _Selector {
  const _KeySelector(this.key);

  final String key;

  @override
  bool matches(JsonNode child, JsonNode parent, _Evaluator evaluator) =>
      child.key == key;
}

final class _IndexSelector extends _Selector {
  const _IndexSelector(this.index);

  final int index;

  @override
  bool matches(JsonNode child, JsonNode parent, _Evaluator evaluator) =>
      child.arrayIndex != null &&
      child.arrayIndex == (index < 0 ? parent.childCount + index : index);
}

final class _SliceSelector extends _Selector {
  const _SliceSelector(this.start, this.end, this.step);

  final int? start;
  final int? end;
  final int step;

  @override
  bool matches(JsonNode child, JsonNode parent, _Evaluator evaluator) {
    final index = child.arrayIndex;
    if (index == null || step == 0) return false;
    final length = parent.childCount;
    int bound(int? value, int otherwise, int low, int high) {
      if (value == null) return otherwise;
      return (value < 0 ? length + value : value).clamp(low, high);
    }

    if (length == 0) return false;
    if (step > 0) {
      final from = bound(start, 0, 0, length);
      final to = bound(end, length, 0, length);
      return index >= from && index < to && (index - from) % step == 0;
    }
    final from = bound(start, length - 1, -1, length - 1);
    final to = bound(end, -1, -1, length - 1);
    return index <= from && index > to && (from - index) % -step == 0;
  }
}

final class _FilterSelector extends _Selector {
  const _FilterSelector(this.test);

  final _Test test;

  @override
  bool matches(JsonNode child, JsonNode parent, _Evaluator evaluator) =>
      test.holds(child, evaluator);
}

/// Something that is true or false for a node.
sealed class _Test {
  const _Test();

  bool holds(JsonNode node, _Evaluator evaluator);
}

final class _AnyTest extends _Test {
  const _AnyTest(this.tests);

  final List<_Test> tests;

  @override
  bool holds(JsonNode node, _Evaluator evaluator) =>
      tests.any((test) => test.holds(node, evaluator));
}

final class _AllTest extends _Test {
  const _AllTest(this.tests);

  final List<_Test> tests;

  @override
  bool holds(JsonNode node, _Evaluator evaluator) =>
      tests.every((test) => test.holds(node, evaluator));
}

final class _NotTest extends _Test {
  const _NotTest(this.test);

  final _Test test;

  @override
  bool holds(JsonNode node, _Evaluator evaluator) =>
      !test.holds(node, evaluator);
}

/// A path that finds something.
final class _ExistsTest extends _Test {
  const _ExistsTest(this.query);

  final _Query query;

  @override
  bool holds(JsonNode node, _Evaluator evaluator) =>
      query.find(node, evaluator).isNotEmpty;
}

/// `match()` for the whole text or `search()` for a part of it.
final class _RegExpTest extends _Test {
  const _RegExpTest(this.text, this.pattern, {required this.whole});

  final _Operand text;
  final _Operand pattern;
  final bool whole;

  @override
  bool holds(JsonNode node, _Evaluator evaluator) {
    final value = text.of(node, evaluator);
    final source = pattern.of(node, evaluator);
    if (value is! String || source is! String) return false;
    return evaluator.regExp(source, whole: whole)?.hasMatch(value) ?? false;
  }
}

final class _CompareTest extends _Test {
  const _CompareTest(this.left, this.operator, this.right);

  final _Operand left;
  final String operator;
  final _Operand right;

  @override
  bool holds(JsonNode node, _Evaluator evaluator) {
    final a = left.of(node, evaluator);
    final b = right.of(node, evaluator);
    return switch (operator) {
      '==' => evaluator.same(a, b),
      '!=' => !evaluator.same(a, b),
      '<' => _isLess(a, b),
      '<=' => _isLess(a, b) || evaluator.same(a, b),
      '>' => _isLess(b, a),
      _ => _isLess(b, a) || evaluator.same(a, b),
    };
  }

  static bool _isNumber(Object? value) => value is num || value is JsonNumber;

  static bool _isLess(Object? a, Object? b) {
    if (_isNumber(a) && _isNumber(b)) return compareJsonNumbers(a!, b!) < 0;
    return a is String && b is String && _isBefore(a, b);
  }

  /// Orders by Unicode character: surrogate pairs come after everything else.
  static bool _isBefore(String a, String b) {
    final length = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final x = a.codeUnitAt(i);
      final y = b.codeUnitAt(i);
      if (x == y) continue;
      final xPair = x & 0xF800 == 0xD800;
      return xPair == (y & 0xF800 == 0xD800) ? x < y : !xPair;
    }
    return a.length < b.length;
  }
}

/// What an operand without a value has; equal only to itself.
const Object _nothing = Object();

/// One side of a comparison, or the argument of a function.
///
/// Its value is a scalar, the [JsonNode] of an object or array, or
/// [_nothing].
sealed class _Operand {
  const _Operand();

  Object? of(JsonNode node, _Evaluator evaluator);
}

final class _Literal extends _Operand {
  const _Literal(this.value);

  final Object? value;

  @override
  Object? of(JsonNode node, _Evaluator evaluator) => value;
}

/// The value of a path that finds at most one node.
final class _SingleValue extends _Operand {
  const _SingleValue(this.query);

  final _Query query;

  @override
  Object? of(JsonNode node, _Evaluator evaluator) {
    final found = query.find(node, evaluator);
    return found.length == 1 ? _valueOf(found.first) : _nothing;
  }
}

final class _Length extends _Operand {
  const _Length(this.operand);

  final _Operand operand;

  @override
  Object? of(JsonNode node, _Evaluator evaluator) =>
      switch (operand.of(node, evaluator)) {
        final String text => text.runes.length,
        final JsonNode collection => collection.childCount,
        _ => _nothing,
      };
}

final class _Count extends _Operand {
  const _Count(this.query);

  final _Query query;

  @override
  Object? of(JsonNode node, _Evaluator evaluator) =>
      query.find(node, evaluator).length;
}

Object? _valueOf(JsonNode node) => switch (node.kind) {
  JsonNodeKind.object || JsonNodeKind.array => node,
  JsonNodeKind.string => node.value,
  JsonNodeKind.circularReference || JsonNodeKind.closingBracket => _nothing,
  _ => node.exactValue,
};

/// A path inside a filter, from the tested node (`@`) or the root (`$`).
final class _Query {
  _Query(this.segments, {required this.fromRoot});

  final List<_Segment> segments;
  final bool fromRoot;

  /// Whether it can find one node at most.
  bool get isSingular => segments.every(
    (segment) =>
        !segment.recursive &&
        segment.selectors.length == 1 &&
        (segment.selectors.single is _KeySelector ||
            segment.selectors.single is _IndexSelector),
  );

  List<JsonNode> find(JsonNode node, _Evaluator evaluator) =>
      fromRoot ? evaluator.fromRoot(this) : evaluator.run(segments, node);
}

// ---------------------------------------------------------------------------
// Evaluation
// ---------------------------------------------------------------------------

final class _Evaluator {
  _Evaluator(this.nodes);

  final List<JsonNode> nodes;

  /// Paths from the root do not depend on the tested node.
  final Map<_Query, List<JsonNode>> _fromRoot = {};
  final Map<(String, bool), RegExp?> _patterns = {};

  List<JsonNode> fromRoot(_Query query) =>
      _fromRoot[query] ??= run(query.segments, nodes.first);

  /// The compiled [source], or `null` when it is not a valid pattern.
  RegExp? regExp(String source, {required bool whole}) =>
      _patterns.putIfAbsent((source, whole), () {
        try {
          return RegExp(whole ? '^(?:$source)\$' : source, unicode: true);
        } on FormatException {
          return null;
        }
      });

  List<JsonNode> run(List<_Segment> segments, JsonNode start) {
    var current = [start];
    for (final segment in segments) {
      if (current.isEmpty) break;
      current = segment.recursive
          ? _below(current, segment.selectors)
          : _children(current, segment.selectors);
    }
    return current;
  }

  /// Children of [current] by selector, without repeats.
  List<JsonNode> _children(List<JsonNode> current, List<_Selector> selectors) {
    final result = <JsonNode>[];
    final seen = selectors.length > 1 ? <int>{} : null;
    void add(JsonNode node) {
      if (seen == null || seen.add(node.flatIndex)) result.add(node);
    }

    for (final parent in current) {
      if (!parent.isCollection) continue;
      final isObject = _isObjectLike(parent);
      for (final selector in selectors) {
        switch (selector) {
          case _KeySelector() when !isObject:
          case _IndexSelector() || _SliceSelector() when isObject:
            continue;
          case _KeySelector() || _IndexSelector():
            // At most one child.
            for (
              var i = _firstChild(parent);
              i >= 0;
              i = _nextSibling(i, parent)
            ) {
              if (selector.matches(nodes[i], parent, this)) {
                add(nodes[i]);
                break;
              }
            }
          case _:
            final from = result.length;
            for (
              var i = _firstChild(parent);
              i >= 0;
              i = _nextSibling(i, parent)
            ) {
              if (selector.matches(nodes[i], parent, this)) add(nodes[i]);
            }
            if (selector is _SliceSelector && selector.step < 0) {
              result.setRange(
                from,
                result.length,
                result.sublist(from).reversed.toList(growable: false),
              );
            }
        }
      }
    }
    return result;
  }

  /// Everything below [current] that a selector takes, in document order.
  List<JsonNode> _below(List<JsonNode> current, List<_Selector> selectors) {
    final ordered = _inOrder(current);
    final result = <JsonNode>[];
    final parents = <JsonNode>[];
    var coveredUntil = -1;
    for (final node in ordered) {
      final start = node.flatIndex;
      final end = node.subtreeEndIndex;
      if (!node.isCollection || start <= coveredUntil || end <= start) continue;
      if (end > coveredUntil) coveredUntil = end;
      parents
        ..clear()
        ..add(node);
      for (var i = start + 1; i < end && i < nodes.length; i++) {
        final below = nodes[i];
        if (below.isClosingBracket) continue;
        while (parents.length > 1 && below.parentId != parents.last.id) {
          parents.removeLast();
        }
        final parent = parents.last;
        for (final selector in selectors) {
          if (selector.matches(below, parent, this)) {
            result.add(below);
            break;
          }
        }
        if (below.isCollection) parents.add(below);
      }
    }
    return result;
  }

  static List<JsonNode> _inOrder(List<JsonNode> current) {
    for (var i = 1; i < current.length; i++) {
      if (current[i].flatIndex <= current[i - 1].flatIndex) {
        return [...current]..sort((a, b) => a.flatIndex.compareTo(b.flatIndex));
      }
    }
    return current;
  }

  int _firstChild(JsonNode parent) {
    final index = parent.flatIndex + 1;
    return index < parent.subtreeEndIndex &&
            parent.subtreeEndIndex < nodes.length &&
            !nodes[index].isClosingBracket
        ? index
        : -1;
  }

  int _nextSibling(int index, JsonNode parent) {
    final node = nodes[index];
    // Hand-built nodes can have a subtree end before them; always go on.
    final next = node.isCollection && node.subtreeEndIndex >= index
        ? node.subtreeEndIndex + 1
        : index + 1;
    return next < parent.subtreeEndIndex && !nodes[next].isClosingBracket
        ? next
        : -1;
  }

  static bool _isObjectLike(JsonNode node) =>
      node.isObject ||
      (node.kind == JsonNodeKind.string && nestedStringOriginIsObject(node));

  /// Whether two operand values are equal: numbers by value, objects
  /// whatever their key order.
  bool same(Object? a, Object? b) {
    final pending = [(a, b)];
    while (pending.isNotEmpty) {
      final (x, y) = pending.removeLast();
      if (x is JsonNode && y is JsonNode) {
        if (identical(x, y)) continue;
        if (x.kind != y.kind || x.childCount != y.childCount) return false;
        final others = <Object?, JsonNode>{
          for (var i = _firstChild(y); i >= 0; i = _nextSibling(i, y))
            nodes[i].key ?? nodes[i].arrayIndex: nodes[i],
        };
        for (var i = _firstChild(x); i >= 0; i = _nextSibling(i, x)) {
          final other = others[nodes[i].key ?? nodes[i].arrayIndex];
          if (other == null) return false;
          pending.add((_valueOf(nodes[i]), _valueOf(other)));
        }
      } else if (_CompareTest._isNumber(x) && _CompareTest._isNumber(y)) {
        if (compareJsonNumbers(x!, y!) != 0) return false;
      } else if (x != y) {
        return false;
      }
    }
    return true;
  }
}

// ---------------------------------------------------------------------------
// Parsing
// ---------------------------------------------------------------------------

final class _Parser {
  _Parser(this.source);

  final String source;
  int _offset = 0;
  int _nesting = 0;

  List<_Segment> parse() {
    if (!source.startsWith(r'$')) {
      throw FormatException(r'JSONPath must start with "$".', source, 0);
    }
    _offset = 1;
    final segments = _segments();
    if (_offset < source.length) {
      throw _error('Unexpected character "${source[_offset]}"');
    }
    return segments;
  }

  /// Parses a filter without the `[?` and `]` around it.
  _Test parseFilter() {
    _skipBlanks();
    final test = _any();
    _skipBlanks();
    if (_offset < source.length) {
      throw _error('Unexpected character "${source[_offset]}"');
    }
    return test;
  }

  FormatException _error(String message, [int? offset]) =>
      FormatException('$message.', source, offset ?? _offset);

  bool _at(String text) => source.startsWith(text, _offset);

  bool _take(String text) {
    if (!_at(text)) return false;
    _offset += text.length;
    return true;
  }

  void _expect(String text) {
    if (_take(text)) return;
    throw _error(
      _offset < source.length
          ? 'Expected "$text" instead of "${source[_offset]}"'
          : 'Expected "$text" at the end',
    );
  }

  void _skipBlanks() {
    while (_offset < source.length && ' \t\n\r'.contains(source[_offset])) {
      _offset++;
    }
  }

  List<_Segment> _segments() {
    final segments = <_Segment>[];
    while (true) {
      final before = _offset;
      _skipBlanks();
      if (_at('[')) {
        segments.add(_Segment(_brackets(), recursive: false));
      } else if (_take('..')) {
        segments.add(
          _Segment(_at('[') ? _brackets() : [_dotted()], recursive: true),
        );
      } else if (_take('.')) {
        segments.add(_Segment([_dotted()], recursive: false));
      } else {
        _offset = before;
        return segments;
      }
    }
  }

  /// `*` or a name after a dot.
  _Selector _dotted() {
    if (_take('*')) return const _WildcardSelector();
    final start = _offset;
    while (_offset < source.length && _isNameChar(source.codeUnitAt(_offset))) {
      _offset++;
    }
    if (_offset == start) throw _error('Expected a name after "."');
    if (_at('-')) {
      throw _error('Write a name with "-" in brackets, like [\'first-name\']');
    }
    return _KeySelector(source.substring(start, _offset));
  }

  static bool _isNameChar(int code) =>
      code >= 0x61 && code <= 0x7A || // a-z
      code >= 0x41 && code <= 0x5A || // A-Z
      code >= 0x30 && code <= 0x39 || // 0-9
      code == 0x5F || // _
      code == 0x24 || // $
      code >= 0x80;

  List<_Selector> _brackets() {
    final open = _offset;
    _expect('[');
    final selectors = <_Selector>[];
    do {
      _skipBlanks();
      if (_offset >= source.length) {
        throw _error('Missing closing bracket', open);
      }
      selectors.add(_selector());
      _skipBlanks();
    } while (_take(','));
    if (_offset >= source.length) throw _error('Missing closing bracket', open);
    _expect(']');
    return selectors;
  }

  _Selector _selector() {
    if (_take('*')) return const _WildcardSelector();
    if (_take('?')) {
      _skipBlanks();
      return _FilterSelector(_any());
    }
    if (_at("'") || _at('"')) return _KeySelector(_string());
    final start = _integer();
    _skipBlanks();
    if (!_take(':')) {
      if (start == null) {
        throw _error(
          'Expected a key in quotes, an index, a slice, or a filter',
        );
      }
      return _IndexSelector(start);
    }
    _skipBlanks();
    final end = _integer();
    _skipBlanks();
    int? step;
    if (_take(':')) {
      _skipBlanks();
      step = _integer();
    }
    return _SliceSelector(start, end, step ?? 1);
  }

  static final _integerPattern = RegExp(r'-?[0-9]+');

  int? _integer() {
    final match = _integerPattern.matchAsPrefix(source, _offset);
    if (match == null) return null;
    final value = int.tryParse(match[0]!);
    if (value == null) throw _error('The number ${match[0]} is too large');
    _offset = match.end;
    return value;
  }

  /// A quoted string with the escapes of JSON, plus `\'`.
  String _string() {
    final start = _offset;
    final quote = source[_offset++];
    final buffer = StringBuffer();
    while (_offset < source.length) {
      final character = source[_offset++];
      if (character == quote) return buffer.toString();
      if (character != r'\' || _offset >= source.length) {
        buffer.write(character);
        continue;
      }
      final escape = source[_offset++];
      switch (escape) {
        case 'n':
          buffer.write('\n');
        case 't':
          buffer.write('\t');
        case 'r':
          buffer.write('\r');
        case 'b':
          buffer.write('\b');
        case 'f':
          buffer.write('\f');
        case '/' || r'\' || "'" || '"':
          buffer.write(escape);
        case 'u':
          final digits = _offset + 4 <= source.length
              ? source.substring(_offset, _offset + 4)
              : '';
          if (!RegExp(r'^[0-9a-fA-F]{4}$').hasMatch(digits)) {
            throw _error(r'Expected four hex digits after "\u"');
          }
          buffer.writeCharCode(int.parse(digits, radix: 16));
          _offset += 4;
        default:
          throw _error('Unknown escape "\\$escape"', _offset - 2);
      }
    }
    throw _error('Unclosed quote', start);
  }

  _Test _any() {
    if (++_nesting > _maxNesting) throw _error('Too many parentheses');
    final tests = [_all()];
    _skipBlanks();
    while (_take('||')) {
      _skipBlanks();
      tests.add(_all());
      _skipBlanks();
    }
    _nesting--;
    return tests.length == 1 ? tests.single : _AnyTest(tests);
  }

  _Test _all() {
    final tests = [_basicTest()];
    _skipBlanks();
    while (_take('&&')) {
      _skipBlanks();
      tests.add(_basicTest());
      _skipBlanks();
    }
    return tests.length == 1 ? tests.single : _AllTest(tests);
  }

  _Test _basicTest() {
    var negated = false;
    while (_at('!') && !_at('!=')) {
      _offset++;
      negated = !negated;
      _skipBlanks();
    }
    final start = _offset;
    final _Test test;
    if (_take('(')) {
      _skipBlanks();
      test = _any();
      _skipBlanks();
      _expect(')');
    } else {
      final part = _part();
      _skipBlanks();
      final operator = _comparison();
      if (operator == null) {
        test = switch (part) {
          _RegExpTest() => part,
          _Query() => _ExistsTest(part),
          _ => throw _error('Compare this with something, like "== 1"', start),
        };
      } else {
        if (negated) {
          throw _error('Put the comparison after "!" in parentheses', start);
        }
        _skipBlanks();
        final left = _operand(part, start);
        final rightStart = _offset;
        test = _CompareTest(left, operator, _operand(_part(), rightStart));
      }
    }
    return negated ? _NotTest(test) : test;
  }

  String? _comparison() {
    for (final operator in const ['==', '!=', '<=', '>=', '<', '>']) {
      if (_take(operator)) return operator;
    }
    if (_at('=~')) {
      throw _error("Use search(@.name, 'pattern') instead of \"=~\"");
    }
    if (_at('=')) throw _error('Use "==" to compare');
    return null;
  }

  _Operand _operand(Object part, int offset) => switch (part) {
    _Operand() => part,
    _Query() when part.isSingular => _SingleValue(part),
    _Query() => throw _error(
      'This path can find several values, so it cannot be compared',
      offset,
    ),
    _ => throw _error('match() and search() are not compared', offset),
  };

  static final _numberPattern = RegExp(
    r'-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?',
  );
  static final _wordPattern = RegExp('[a-z][a-z0-9_]*');

  /// A literal, path, or function call: an [_Operand], [_Query], or
  /// [_RegExpTest].
  Object _part() {
    if (_at("'") || _at('"')) return _Literal(_string());
    if (_at('@') || _at(r'$')) {
      final fromRoot = source[_offset++] == r'$';
      return _Query(_segments(), fromRoot: fromRoot);
    }
    final number = _numberPattern.matchAsPrefix(source, _offset);
    if (number != null) {
      _offset = number.end;
      return _Literal(tryParseExactJsonNumber(number[0]!));
    }
    final start = _offset;
    final word = _wordPattern.matchAsPrefix(source, _offset)?[0];
    if (word == null) {
      throw _error('Expected "@", a value in quotes, or a number');
    }
    _offset += word.length;
    switch (word) {
      case 'true':
        return const _Literal(true);
      case 'false':
        return const _Literal(false);
      case 'null':
        return const _Literal(null);
    }
    if (!_take('(')) throw _error('Put text in quotes, like "$word"', start);
    final arguments = <(Object, int)>[];
    if (++_nesting > _maxNesting) throw _error('Too many parentheses');
    do {
      _skipBlanks();
      arguments.add((_part(), _offset));
      _skipBlanks();
    } while (_take(','));
    _expect(')');
    _nesting--;
    _Operand value(int index) =>
        _operand(arguments[index].$1, arguments[index].$2);
    return switch ((word, arguments)) {
      ('length', [_]) => _Length(value(0)),
      ('count', [(final _Query query, _)]) => _Count(query),
      ('value', [(final _Query query, _)]) => _SingleValue(query),
      ('match', [_, _]) => _RegExpTest(value(0), value(1), whole: true),
      ('search', [_, _]) => _RegExpTest(value(0), value(1), whole: false),
      ('length' || 'count' || 'value', _) => throw _error(
        '$word() takes one path, like $word(@.name)',
        start,
      ),
      ('match' || 'search', _) => throw _error(
        "$word() takes a path and a pattern, like $word(@.name, 'a.*')",
        start,
      ),
      _ => throw _error('Unknown function "$word"', start),
    };
  }
}
