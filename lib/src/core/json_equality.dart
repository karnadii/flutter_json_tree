import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_number.dart';

/// Whether two JSON values encode to the same compact JSON text.
///
/// Equivalent to comparing both encodings without materializing them: object
/// entries are compared in insertion order, and numbers as written, so `1`,
/// `1.0`, and `1.00` all differ. Iterative (two explicit stacks), so deep or
/// large values never recurse.
///
/// Decoded JSON is acyclic. For values a caller supplied, pass [maxValues] to
/// give up and return `false` after that many comparisons.
@internal
bool sameJsonValue(Object? a, Object? b, {int? maxValues}) {
  final left = <Object?>[a];
  final right = <Object?>[b];
  var visited = 0;
  while (left.isNotEmpty) {
    if (maxValues != null && ++visited > maxValues) return false;
    final x = left.removeLast();
    final y = right.removeLast();
    if (x is Map) {
      if (y is! Map || x.length != y.length) return false;
      final xKeys = x.keys.iterator;
      final yKeys = y.keys.iterator;
      while (xKeys.moveNext()) {
        if (!yKeys.moveNext() || xKeys.current != yKeys.current) return false;
        left.add(x[xKeys.current]);
        right.add(y[xKeys.current]);
      }
      continue;
    }
    if (x is List) {
      if (y is! List || x.length != y.length) return false;
      // Push in reverse so children are compared in document order: the first
      // difference is then found near its source position instead of at the
      // end of the document.
      for (var i = x.length - 1; i >= 0; i--) {
        left.add(x[i]);
        right.add(y[i]);
      }
      continue;
    }
    if (!sameExactScalar(x, y)) return false;
  }
  return true;
}

/// Whether two documents hold the same JSON, whatever their node ids are.
@internal
bool sameJsonDocument(JsonDocument a, JsonDocument b) {
  if (identical(a, b)) return true;
  final x = a.nodes;
  final y = b.nodes;
  if (x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    final left = x[i];
    final right = y[i];
    if (left.kind != right.kind ||
        left.key != right.key ||
        left.depth != right.depth ||
        left.hasNestedJson != right.hasNestedJson ||
        !sameExactScalar(left.exactValue, right.exactValue)) {
      return false;
    }
  }
  return true;
}
