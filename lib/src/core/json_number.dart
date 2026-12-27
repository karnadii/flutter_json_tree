import 'package:meta/meta.dart';

/// Matches the JSON number grammar exactly.
final RegExp _jsonNumberPattern = RegExp(
  r'^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?$',
);

/// Whether this runtime represents every number as a JavaScript double.
///
/// There, `1.0` prints as `1` and integers above 2^53 lose digits.
const bool _numbersAreJavaScript = identical(1, 1.0);

/// A JSON number kept exactly as it was written.
///
/// Dart's [num] cannot hold every number JSON can: `12345678901234567890`
/// loses digits, `1e400` overflows, and on the web even `1.0` turns into `1`.
/// Documents keep such numbers as a [JsonNumber] internally, so opening and
/// saving a file never changes them. Numbers that a [num] already writes back
/// unchanged are not wrapped.
///
/// Pass a [JsonNumber] wherever a JSON value is accepted to write an exact
/// number:
///
/// ```dart
/// controller.setValue(node.id, JsonNumber('12345678901234567890'));
/// ```
///
/// Reading is unchanged: `JsonNode.value` and `JsonDocument.toJson()` return
/// the nearest [num]. Use `JsonNode.numberText` for the exact text, or
/// `JsonDocument.toJson(exactNumbers: true)` to receive [JsonNumber]s.
@immutable
final class JsonNumber {
  /// Creates a number from its JSON [source] text.
  ///
  /// Throws a [FormatException] when [source] is not a valid JSON number.
  JsonNumber(this.source) {
    if (!_jsonNumberPattern.hasMatch(source)) {
      throw FormatException('Invalid JSON number', source);
    }
  }

  const JsonNumber._(this.source);

  /// The number exactly as written, for example `12345678901234567890`.
  final String source;

  /// The nearest Dart number.
  ///
  /// This is infinite for a number beyond the range of a double.
  num get value => num.parse(source);

  /// The nearest Dart number, so `jsonEncode` accepts a [JsonNumber].
  ///
  /// `dart:convert` cannot write raw number text; use `JsonDocument.encode`
  /// to keep the exact digits.
  num? toJson() {
    final number = value;
    return number.isFinite ? number : null;
  }

  /// Compares by [source], so `1.0` and `1.00` are different.
  @override
  bool operator ==(Object other) =>
      other is JsonNumber && other.source == source;

  @override
  int get hashCode => source.hashCode;

  /// Returns [source].
  @override
  String toString() => source;
}

/// Parses [text] as a JSON number: a plain [num] when that writes back as
/// exactly [text], a [JsonNumber] otherwise, or `null` when [text] is not a
/// JSON number.
@internal
Object? tryParseExactJsonNumber(String text) =>
    _jsonNumberPattern.hasMatch(text) ? exactJsonNumber(text) : null;

/// Like [tryParseExactJsonNumber] for text already known to match the JSON
/// number grammar.
@internal
Object exactJsonNumber(String text) {
  final number = num.parse(text);
  return '$number' == text ? number : JsonNumber._(text);
}

/// Like [exactJsonNumber] for the slice `start..end` of [source], avoiding
/// the round trip through text for the common short numbers.
///
/// [dot] is the offset of the decimal point or `-1`, and [hasExponent] tells
/// whether the slice has an exponent.
@internal
Object exactJsonNumberIn(
  String source,
  int start,
  int end, {
  required int dot,
  required bool hasExponent,
}) {
  if (!hasExponent) {
    final negative = source.codeUnitAt(start) == 0x2D;
    final first = negative ? start + 1 : start;
    if (dot < 0) {
      // At most 15 digits fit a double exactly on every runtime.
      if (end - first <= 15) {
        var value = 0;
        for (var i = first; i < end; i++) {
          value = value * 10 + (source.codeUnitAt(i) - 0x30);
        }
        if (!negative) return value;
        if (value != 0) return -value;
      }
    } else if (end - first <= 16 && source.codeUnitAt(first) != 0x30) {
      // A decimal with at most 15 digits is the shortest text for its double,
      // so it prints back unchanged unless it ends in a zero. `1.0` is the
      // exception where doubles print a fraction.
      if (source.codeUnitAt(end - 1) != 0x30 ||
          (!_numbersAreJavaScript && end - dot == 2)) {
        return double.parse(source.substring(start, end));
      }
    }
  }
  return exactJsonNumber(source.substring(start, end));
}

/// Whether two JSON scalars are the same value written the same way, so `1`
/// and `1.0` differ.
@internal
bool sameExactScalar(Object? a, Object? b) {
  final numeric =
      (a is num || a is JsonNumber) && (b is num || b is JsonNumber);
  return numeric ? '$a' == '$b' : a == b;
}

/// Orders two JSON numbers by value, telling apart integers whose nearest
/// [num]s are equal.
@internal
int compareJsonNumbers(Object a, Object b) {
  final result = (plainScalar(a)! as num).compareTo(plainScalar(b)! as num);
  if (result != 0 || (a is! JsonNumber && b is! JsonNumber)) return result;
  final exactA = BigInt.tryParse('$a');
  final exactB = BigInt.tryParse('$b');
  if (exactA == null || exactB == null) return 0;
  return exactA.compareTo(exactB);
}

/// The [num] standing for [value] when it is a [JsonNumber]; every other
/// value is returned unchanged. Does not look inside collections.
@internal
Object? plainScalar(Object? value) => value is JsonNumber ? value.value : value;

/// Copies [value] with every [JsonNumber] replaced by its nearest [num].
///
/// Returns [value] itself when it holds none, so ordinary payloads are not
/// copied.
@internal
Object? plainJsonValue(Object? value) {
  if (value is! Map && value is! List) return plainScalar(value);
  if (!_containsJsonNumber(value!)) return value;
  final copies = Map<Object, Object>.identity();
  final pending = <Object>[];

  Object copyOf(Object source) => copies.putIfAbsent(source, () {
    pending.add(source);
    return source is Map ? <Object?, Object?>{} : <Object?>[];
  });
  Object? convert(Object? child) =>
      child is Map || child is List ? copyOf(child!) : plainScalar(child);

  final root = copyOf(value);
  while (pending.isNotEmpty) {
    final source = pending.removeLast();
    final copy = copies[source]!;
    if (source is Map) {
      final target = copy as Map<Object?, Object?>;
      for (final entry in source.entries) {
        target[entry.key] = convert(entry.value);
      }
    } else {
      final target = copy as List<Object?>;
      for (final child in source as List) {
        target.add(convert(child));
      }
    }
  }
  return root;
}

bool _containsJsonNumber(Object root) {
  final seen = Set<Object>.identity()..add(root);
  final pending = <Object>[root];
  while (pending.isNotEmpty) {
    final source = pending.removeLast();
    for (final child in source is Map ? source.values : source as List) {
      if (child is JsonNumber) return true;
      if ((child is Map || child is List) && seen.add(child as Object)) {
        pending.add(child);
      }
    }
  }
  return false;
}
