import 'package:meta/meta.dart';

/// An object key that JSON source text repeats inside one object.
///
/// JSON decoders keep only the last value of a repeated key, so the earlier
/// values are not part of the parsed document. `JsonDocument.duplicateKeys`
/// lists them, which lets an app warn before such a file is saved.
@immutable
final class JsonDuplicateKey {
  /// Creates a report for the property at [path] repeated at [offset].
  const JsonDuplicateKey({
    required this.path,
    required this.offset,
    required this.line,
    required this.column,
  });

  /// Path segments of the repeated property: `String` keys and `int` array
  /// indexes, ending with the repeated key.
  final List<Object> path;

  /// Offset of the repeated key's opening quote in the source text.
  final int offset;

  /// One-based source line of [offset].
  final int line;

  /// One-based column of [offset] in its [line], in UTF-16 code units.
  final int column;

  /// The repeated key.
  String get key => path.last as String;

  @override
  bool operator ==(Object other) {
    if (other is! JsonDuplicateKey ||
        other.offset != offset ||
        other.line != line ||
        other.column != column ||
        other.path.length != path.length) {
      return false;
    }
    for (var i = 0; i < path.length; i++) {
      if (other.path[i] != path[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(offset, line, column, Object.hashAll(path));

  @override
  String toString() =>
      'JsonDuplicateKey(${path.join('/')}, offset: $offset, line: $line, '
      'column: $column)';
}
