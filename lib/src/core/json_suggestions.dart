import 'dart:convert';

import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_node.dart';
import 'json_schema.dart';

/// How far into a text suggestions work: they have to know what is open at
/// the caret, and read everything before it for that.
const int _maxOffset = 2 * 1024 * 1024;

/// How far the object at the caret is read on, for the keys it has already.
const int _maxLookAhead = 64 * 1024;

/// How many places with the same path are searched for keys.
const int _maxNodes = 200;

const int _maxSuggestions = 100;

/// One thing that can stand at the caret.
@internal
@immutable
class JsonSuggestion {
  /// Creates a suggestion.
  const JsonSuggestion(
    this.label, {
    required this.insertion,
    required this.caret,
    this.kind,
    this.note,
  });

  /// The key, or the value as JSON.
  final String label;

  /// What replaces the text at the caret.
  final String insertion;

  /// Where the caret goes in [insertion].
  final int caret;

  /// The type of the value, when it is known.
  final JsonNodeKind? kind;

  /// The title that a schema gives it.
  final String? note;

  @override
  String toString() => 'JsonSuggestion($label)';
}

/// What can stand at the caret, and the range of the text that it replaces.
@internal
typedef JsonSuggestions = ({
  int start,
  int end,
  bool isKey,
  List<JsonSuggestion> items,
});

/// What can stand at [caret] in [text], which need not be JSON yet.
///
/// Keys come from [schema] and from objects at the same place in [document],
/// values from [schema]. Returns `null` when there is nothing to suggest, or
/// when the text at the caret is one of the suggestions already.
///
/// With [always], an empty place gets suggestions too, not only text that has
/// been started.
@internal
JsonSuggestions? jsonSuggestionsAt(
  String text,
  int caret, {
  JsonDocument? document,
  Object? schema,
  bool always = false,
  bool closePairs = true,
}) {
  if (caret < 0 || caret > _maxOffset || caret > text.length) return null;
  final place = _Scanner(text, caret).scan();
  if (place == null) return null;
  final typed = place.typed;
  final items = place.isKey
      ? _keys(place, document, schema, closePairs)
      : _values(place, schema, always);
  if (typed.isEmpty && !place.isQuoted && !always) {
    // Only a short list of allowed values comes by itself.
    if (place.isKey || schema == null) return null;
  }
  final needle = typed.toLowerCase();
  final starting = <JsonSuggestion>[];
  final containing = <JsonSuggestion>[];
  for (final item in items) {
    final label = _bare(item.label).toLowerCase();
    if (label.startsWith(needle)) {
      starting.add(item);
    } else if (label.contains(needle)) {
      containing.add(item);
    }
  }
  final matching = [...starting, ...containing].take(_maxSuggestions).toList();
  if (matching.isEmpty) return null;
  final isComplete =
      place.end > place.start &&
      matching.length == 1 &&
      caret >= place.end - (place.isQuoted ? 1 : 0) &&
      _bare(matching.single.label) == typed &&
      (!place.isKey || place.hasColon);
  if (isComplete) return null;
  return (
    start: place.start,
    end: place.end,
    isKey: place.isKey,
    items: matching,
  );
}

/// [label] without the quotes of a string.
String _bare(String label) => label.length > 1 && label.startsWith('"')
    ? label.substring(1, label.length - 1)
    : label;

Iterable<JsonSuggestion> _keys(
  _Place place,
  JsonDocument? document,
  Object? schema,
  bool closePairs,
) {
  final result = <String, JsonSuggestion>{};
  void add(String key, {JsonNodeKind? kind, String? note, bool fixed = false}) {
    if (place.keys.contains(key) || result.containsKey(key)) return;
    final name = jsonEncode(key);
    final value = place.hasColon || !closePairs || fixed
        ? ''
        : switch (kind) {
            JsonNodeKind.string => '""',
            JsonNodeKind.object => '{}',
            JsonNodeKind.array => '[]',
            _ => '',
          };
    final insertion = place.hasColon ? name : '$name: $value';
    result[key] = JsonSuggestion(
      key,
      insertion: insertion,
      caret: insertion.length - (value.isEmpty ? 0 : 1),
      kind: kind,
      note: note,
    );
  }

  final resolved = schema == null ? null : resolveSchemaAt(place.path, schema);
  if (resolved case {'properties': final Map<Object?, Object?> properties}) {
    final required = resolved['required'];
    final isRequired = required is List ? required.toSet() : const <Object?>{};
    final keys = properties.keys.whereType<String>();
    for (final key in [
      ...keys.where(isRequired.contains),
      ...keys.where((key) => !isRequired.contains(key)),
    ]) {
      final property = propertySchemaForKey(resolved, key, schema);
      final title = property is Map ? property['title'] : null;
      add(
        key,
        kind: _kindOf(property),
        note: title is String ? title : null,
        fixed: _allowed(property).isNotEmpty,
      );
    }
  }

  final counts = <String, int>{};
  final kinds = <String, JsonNodeKind>{};
  for (final node in _nodesAt(place.path, document)) {
    if (node.kind != JsonNodeKind.object) continue;
    for (final child in document!.childrenOf(node).take(_maxNodes)) {
      final key = child.key;
      if (key == null) continue;
      counts[key] = (counts[key] ?? 0) + 1;
      kinds[key] ??= child.kind;
    }
  }
  final used = counts.keys.toList();
  final order = {for (var i = 0; i < used.length; i++) used[i]: i};
  used.sort((a, b) {
    final byCount = counts[b]!.compareTo(counts[a]!);
    return byCount != 0 ? byCount : order[a]!.compareTo(order[b]!);
  });
  for (final key in used) {
    add(key, kind: kinds[key]);
  }
  return result.values;
}

Iterable<JsonSuggestion> _values(_Place place, Object? schema, bool always) {
  final resolved = schema == null ? null : resolveSchemaAt(place.path, schema);
  final allowed = _allowed(resolved);
  final Iterable<Object?> values;
  if (allowed.isNotEmpty) {
    values = allowed;
  } else if (place.isQuoted || place.typed.isEmpty && !always) {
    values = const [];
  } else {
    values = const [true, false, null];
  }
  return [
    for (final value in values)
      if (jsonEncode(value) case final encoded)
        JsonSuggestion(encoded, insertion: encoded, caret: encoded.length),
  ];
}

/// The values that [schema] allows, when it names them.
List<Object?> _allowed(Object? schema) {
  if (schema is! Map) return const [];
  if (schema.containsKey('const')) return [schema['const']];
  if (schema['enum'] case final List<Object?> values) return values;
  final type = schema['type'];
  final types = type is List ? type : [type];
  if (types.every((type) => type == 'boolean' || type == 'null')) {
    return [
      if (types.contains('boolean')) ...[true, false],
      if (types.contains('null')) null,
    ];
  }
  return const [];
}

JsonNodeKind? _kindOf(Object? schema) => switch (schema) {
  {'type': 'string'} => JsonNodeKind.string,
  {'type': 'number' || 'integer'} => JsonNodeKind.number,
  {'type': 'boolean'} => JsonNodeKind.boolean,
  {'type': 'object'} => JsonNodeKind.object,
  {'type': 'array'} => JsonNodeKind.array,
  _ => null,
};

/// The nodes of [document] at [path], in every item of the arrays on the way.
///
/// In an object that holds only objects, like users by their id, a key that
/// is not there yet looks like the others.
List<JsonNode> _nodesAt(List<Object> path, JsonDocument? document) {
  final root = document?.root;
  if (root == null) return const [];
  var nodes = [root];
  for (final step in path) {
    final next = <JsonNode>[];
    for (final node in nodes) {
      if (next.length >= _maxNodes) break;
      final children = document!.childrenOf(node).take(_maxNodes);
      if (node.kind == JsonNodeKind.array) {
        if (step is int) next.addAll(children);
      } else if (node.kind == JsonNodeKind.object && step is String) {
        next.addAll(children.where((child) => child.key == step));
      }
    }
    if (next.isEmpty && step is String) {
      for (final node in nodes) {
        if (next.length >= _maxNodes) break;
        if (node.kind != JsonNodeKind.object) continue;
        final entries = document!.childrenOf(node).take(_maxNodes);
        if (entries.every((entry) => entry.kind == JsonNodeKind.object)) {
          next.addAll(entries);
        }
      }
    }
    nodes = next;
  }
  return nodes;
}

/// The place of the caret in a text.
class _Place {
  const _Place({
    required this.path,
    required this.isKey,
    required this.keys,
    required this.start,
    required this.end,
    required this.isQuoted,
    required this.typed,
    required this.hasColon,
  });

  /// The way to the value, or to the object that gets a key.
  final List<Object> path;
  final bool isKey;

  /// The other keys of the object.
  final Set<String> keys;

  /// The string or word at the caret, quotes included.
  final int start;
  final int end;
  final bool isQuoted;

  /// What stands before the caret in it, without the quote.
  final String typed;
  final bool hasColon;
}

enum _State { key, colon, value, comma }

class _Frame {
  _Frame({required this.isObject})
    : state = isObject ? _State.key : _State.value;

  final bool isObject;
  final Set<String> keys = {};
  _State state;
  String key = '';
  int index = 0;

  Object get step => isObject ? key : index;
}

class _Scanner {
  _Scanner(this.text, this.caret);

  final String text;
  final int caret;
  final List<_Frame> _frames = [];
  _State _rootState = _State.value;

  _Place? scan() {
    var i = 0;
    while (i < caret) {
      final unit = text.codeUnitAt(i);
      if (unit == 0x22) {
        final end = _stringEnd(i);
        final closes = end - i > 1 && text.codeUnitAt(end - 1) == 0x22;
        if (caret < end || caret == end && !closes) {
          return _place(i, closes ? end : caret, isQuoted: true);
        }
        _string(i, end);
        i = end;
      } else if (_isWord(unit)) {
        final end = _wordEnd(i);
        if (caret <= end) return _place(i, end);
        _value();
        i = end;
      } else {
        _punctuation(unit);
        i++;
      }
    }
    // Text that starts right after the caret is not for a suggestion.
    final next = caret < text.length ? text.codeUnitAt(caret) : 0x20;
    return next == 0x22 || _isWord(next) ? null : _place(caret, caret);
  }

  _Place? _place(int start, int end, {bool isQuoted = false}) {
    final frame = _frames.lastOrNull;
    var state = frame?.state ?? _rootState;
    // A new entry whose comma is still missing.
    if (state == _State.comma && frame != null && start < end) {
      state = frame.isObject ? _State.key : _State.value;
    }
    final isKey = state == _State.key;
    if (!isKey && state != _State.value) return null;
    if (isKey) _readOn(end);
    return _Place(
      path: [
        for (final frame in _frames)
          if (!isKey || frame != _frames.last) frame.step,
      ],
      isKey: isKey,
      keys: frame?.keys ?? const {},
      start: start,
      end: end,
      isQuoted: isQuoted,
      typed: text.substring(isQuoted ? start + 1 : start, caret),
      hasColon: _hasColon(end),
    );
  }

  /// Collects the keys that the object at the caret has behind it.
  void _readOn(int from) {
    final depth = _frames.length;
    final limit = (from + _maxLookAhead).clamp(0, text.length);
    var i = from;
    _frames.last.state = _State.colon;
    while (i < limit && _frames.length >= depth) {
      final unit = text.codeUnitAt(i);
      if (unit == 0x22) {
        final end = _stringEnd(i);
        // A key right behind the caret, whose comma is still missing.
        if (_frames.length == depth && _hasColon(end)) {
          _frames.last.state = _State.key;
        }
        _string(i, end);
        i = end;
      } else {
        if (unit == 0x7D || unit == 0x5D) {
          if (_frames.length == depth) return;
        }
        _punctuation(unit);
        i++;
      }
    }
    while (_frames.length > depth) {
      _frames.removeLast();
    }
  }

  void _string(int start, int end) {
    final frame = _frames.lastOrNull;
    if (frame == null || frame.state != _State.key) return _value();
    final raw = text.substring(start, end);
    if (raw.length < 2 || !raw.endsWith('"')) {
      // The key has no end yet.
      frame.key = raw.substring(1);
    } else {
      try {
        frame.key = raw.contains(r'\')
            ? jsonDecode(raw) as String
            : raw.substring(1, raw.length - 1);
      } on FormatException {
        frame.key = raw;
      }
    }
    frame.keys.add(frame.key);
    frame.state = _State.colon;
  }

  void _value() {
    final frame = _frames.lastOrNull;
    if (frame == null) {
      _rootState = _State.comma;
    } else if (frame.state == _State.value) {
      frame.state = _State.comma;
    }
  }

  void _punctuation(int unit) {
    final frame = _frames.lastOrNull;
    switch (unit) {
      case 0x7B || 0x5B:
        _value();
        _frames.add(_Frame(isObject: unit == 0x7B));
      case 0x7D || 0x5D:
        if (frame != null) _frames.removeLast();
      case 0x3A:
        if (frame != null && frame.isObject) frame.state = _State.value;
      case 0x2C:
        if (frame == null) return;
        frame.index++;
        frame.state = frame.isObject ? _State.key : _State.value;
    }
  }

  bool _hasColon(int from) {
    var i = from;
    while (i < text.length && text.codeUnitAt(i) <= 0x20) {
      i++;
    }
    return i < text.length && text.codeUnitAt(i) == 0x3A;
  }

  /// The end of the string at [start], or of its line when it has no end.
  int _stringEnd(int start) {
    for (var i = start + 1; i < text.length; i++) {
      final unit = text.codeUnitAt(i);
      if (unit == 0x22) return i + 1;
      if (unit == 0x0A) return i;
      if (unit == 0x5C) i++;
    }
    return text.length;
  }

  int _wordEnd(int start) {
    var end = start;
    while (end < text.length && _isWord(text.codeUnitAt(end))) {
      end++;
    }
    return end;
  }
}

bool _isWord(int unit) =>
    unit >= 0x30 && unit <= 0x39 ||
    unit >= 0x41 && unit <= 0x5A ||
    unit >= 0x61 && unit <= 0x7A ||
    unit == 0x5F ||
    unit == 0x24 ||
    unit == 0x2B ||
    unit == 0x2D ||
    unit == 0x2E ||
    unit >= 0x80;
