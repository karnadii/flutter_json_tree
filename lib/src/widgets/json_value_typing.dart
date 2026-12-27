import 'dart:convert';

import 'package:meta/meta.dart';

import '../core/json_node.dart';
import '../core/json_number.dart';
import '../l10n/json_tree_strings.dart';

/// How text typed into an inline editor is converted to a JSON value.
enum JsonValueTyping {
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

/// Parses [text] as a strict finite JSON number, or returns `null`.
///
/// Matches the JSON number grammar exactly, rejecting hex, leading `+` or
/// zeroes, `NaN`, and `Infinity`. The result is a [num], or a [JsonNumber]
/// when a [num] would not keep every digit.
@internal
Object? parseJsonNumber(String text) {
  final value = tryParseExactJsonNumber(text);
  if (value == null || !(plainScalar(value)! as num).isFinite) return null;
  return value;
}

/// Outcome of parsing one inline draft.
@immutable
class JsonInlineValue {
  /// A draft that resolved to [value].
  const JsonInlineValue.valid(this.value) : error = null;

  /// A draft that cannot be committed, with a localized [error].
  const JsonInlineValue.invalid(String this.error) : value = null;

  /// The parsed JSON value, or `null` when [error] is set (or the draft parses
  /// to JSON `null`).
  final Object? value;

  /// Localized validation message, or `null` when the draft is valid.
  final String? error;

  /// Whether the draft can be committed.
  bool get isValid => error == null;
}

/// Infers a value from [text] using the [JsonValueTyping.infer] rules.
JsonInlineValue _inferInlineValue(String text) {
  switch (text) {
    case 'true':
      return const JsonInlineValue.valid(true);
    case 'false':
      return const JsonInlineValue.valid(false);
    case 'null':
      return const JsonInlineValue.valid(null);
    case '{}':
      return const JsonInlineValue.valid(<String, Object?>{});
    case '[]':
      return const JsonInlineValue.valid(<Object?>[]);
  }
  final number = parseJsonNumber(text);
  if (number != null) return JsonInlineValue.valid(number);
  if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is String) return JsonInlineValue.valid(decoded);
    } on FormatException {
      // Not a valid JSON string literal: fall through to a plain string.
    }
  }
  return JsonInlineValue.valid(text);
}

/// Parses [text] typed into the inline editor for [node].
///
/// [node] is the node being edited, or `null` for a provisional insert. Set
/// [alwaysInfer] for provisional nodes: their type is always inferred, even in
/// [JsonValueTyping.preserve] mode. `null` nodes infer too, because their
/// text draft has no existing type to preserve.
JsonInlineValue parseJsonInlineValue({
  required String text,
  required JsonNode? node,
  required JsonValueTyping typing,
  required JsonEditorStrings strings,
  bool alwaysInfer = false,
}) {
  if (alwaysInfer ||
      node == null ||
      node.kind == JsonNodeKind.nullValue ||
      typing == JsonValueTyping.infer) {
    return _inferInlineValue(text);
  }
  switch (node.kind) {
    case JsonNodeKind.string:
      return JsonInlineValue.valid(text);
    case JsonNodeKind.number:
      if (text == node.numberText) {
        return JsonInlineValue.valid(node.exactValue);
      }
      final number = parseJsonNumber(text);
      if (number == null) {
        return JsonInlineValue.invalid(strings.edit.invalidNumber);
      }
      return JsonInlineValue.valid(number);
    case JsonNodeKind.boolean:
      if (text == 'true') return const JsonInlineValue.valid(true);
      if (text == 'false') return const JsonInlineValue.valid(false);
      return JsonInlineValue.invalid(strings.edit.errorInvalidValue);
    case JsonNodeKind.object:
    case JsonNodeKind.array:
    case JsonNodeKind.circularReference:
    case JsonNodeKind.closingBracket:
    case JsonNodeKind.nullValue:
      return _inferInlineValue(text);
  }
}

/// The value [node] takes when the user converts it to [kind].
///
/// Keeps what the old value can express in the new kind (`"12"` becomes `12`,
/// `true` becomes `1`) and otherwise falls back to that kind's empty value.
/// [encode] writes the JSON text used when a container becomes a string.
@internal
Object? convertedNodeValue(
  JsonNode node,
  JsonNodeKind kind, {
  required String Function(JsonNode node) encode,
}) {
  final value = node.exactValue;
  return switch (kind) {
    JsonNodeKind.string =>
      node.isCollection || node.isCircularReference ? encode(node) : '$value',
    JsonNodeKind.number => switch (value) {
      num() || JsonNumber() => value,
      final String text => _numberFromText(text),
      true => 1,
      _ => 0,
    },
    JsonNodeKind.boolean => switch (plainScalar(value)) {
      final bool flag => flag,
      final String text => text == 'true',
      final num number => number != 0,
      _ => false,
    },
    JsonNodeKind.nullValue => null,
    JsonNodeKind.object => <String, Object?>{},
    JsonNodeKind.array => <Object?>[],
    JsonNodeKind.circularReference || JsonNodeKind.closingBracket => null,
  };
}

Object _numberFromText(String text) {
  final exact = tryParseExactJsonNumber(text.trim());
  if (exact != null) return exact;
  final number = num.tryParse(text);
  return number != null && number.isFinite ? number : 0;
}
