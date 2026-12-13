import 'dart:convert';

import 'package:meta/meta.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';

/// How text typed into an inline editor is converted to a JSON value.
enum JsonTreeValueTyping {
  /// Keeps the edited node's existing type.
  ///
  /// Strings stay strings (the raw text is used, so typing `123` into a string
  /// produces `"123"`), numbers must be valid finite JSON numbers, and
  /// booleans accept `true` or `false`. Nodes whose type carries no text value
  /// (`null`) and newly inserted provisional nodes always infer their type.
  preserve,

  /// Infers a type from every draft.
  ///
  /// `true`/`false` become booleans, `null` becomes `null`, `{}` and `[]`
  /// become empty collections, a strict finite JSON number becomes a number, a
  /// quoted JSON string becomes its decoded string, and anything else stays a
  /// plain string.
  infer,
}

/// Matches the JSON number grammar exactly, rejecting hex, leading `+` or
/// zeroes, `NaN`, and `Infinity`.
final RegExp _jsonNumberPattern = RegExp(
  r'^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?$',
);

/// Parses [text] as a strict finite JSON number, or returns `null`.
///
/// Matches the JSON number grammar exactly, rejecting hex, leading `+` or
/// zeroes, `NaN`, and `Infinity`.
@internal
num? parseJsonTreeNumber(String text) {
  if (!_jsonNumberPattern.hasMatch(text)) return null;
  final value = num.tryParse(text);
  if (value == null || !value.isFinite) return null;
  return value;
}

/// Outcome of parsing one inline draft.
@immutable
class JsonTreeInlineValue {
  /// A draft that resolved to [value].
  const JsonTreeInlineValue.valid(this.value) : error = null;

  /// A draft that cannot be committed, with a localized [error].
  const JsonTreeInlineValue.invalid(String this.error) : value = null;

  /// The parsed JSON value, or `null` when [error] is set (or the draft parses
  /// to JSON `null`).
  final Object? value;

  /// Localized validation message, or `null` when the draft is valid.
  final String? error;

  /// Whether the draft can be committed.
  bool get isValid => error == null;
}

/// Infers a value from [text] using the [JsonTreeValueTyping.infer] rules.
JsonTreeInlineValue _inferInlineValue(String text) {
  switch (text) {
    case 'true':
      return const JsonTreeInlineValue.valid(true);
    case 'false':
      return const JsonTreeInlineValue.valid(false);
    case 'null':
      return const JsonTreeInlineValue.valid(null);
    case '{}':
      return const JsonTreeInlineValue.valid(<String, Object?>{});
    case '[]':
      return const JsonTreeInlineValue.valid(<Object?>[]);
  }
  final number = parseJsonTreeNumber(text);
  if (number != null) return JsonTreeInlineValue.valid(number);
  if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is String) return JsonTreeInlineValue.valid(decoded);
    } on FormatException {
      // Not a valid JSON string literal: fall through to a plain string.
    }
  }
  return JsonTreeInlineValue.valid(text);
}

/// Parses [text] typed into the inline editor for [node].
///
/// [node] is the node being edited, or `null` for a provisional insert. Set
/// [alwaysInfer] for provisional nodes: their type is always inferred, even in
/// [JsonTreeValueTyping.preserve] mode. `null` nodes infer too, because their
/// text draft has no existing type to preserve.
JsonTreeInlineValue parseJsonTreeInlineValue({
  required String text,
  required JsonNode? node,
  required JsonTreeValueTyping typing,
  required JsonEditorStrings strings,
  bool alwaysInfer = false,
}) {
  if (alwaysInfer ||
      node == null ||
      node.kind == JsonNodeKind.nullValue ||
      typing == JsonTreeValueTyping.infer) {
    return _inferInlineValue(text);
  }
  switch (node.kind) {
    case JsonNodeKind.string:
      return JsonTreeInlineValue.valid(text);
    case JsonNodeKind.number:
      final number = parseJsonTreeNumber(text);
      if (number == null) {
        return JsonTreeInlineValue.invalid(strings.edit.invalidNumber);
      }
      return JsonTreeInlineValue.valid(number);
    case JsonNodeKind.boolean:
      if (text == 'true') return const JsonTreeInlineValue.valid(true);
      if (text == 'false') return const JsonTreeInlineValue.valid(false);
      return JsonTreeInlineValue.invalid(strings.edit.errorInvalidValue);
    case JsonNodeKind.object:
    case JsonNodeKind.array:
    case JsonNodeKind.circularReference:
    case JsonNodeKind.closingBracket:
    case JsonNodeKind.nullValue:
      return _inferInlineValue(text);
  }
}
