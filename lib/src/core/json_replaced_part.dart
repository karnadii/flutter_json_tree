import 'package:meta/meta.dart';

/// Text that takes the place of a part of `JsonReplaceChange.before`.
@immutable
final class JsonReplacedPart {
  /// Creates a replaced part.
  const JsonReplacedPart(this.start, this.end, this.text);

  /// Where the old text starts.
  final int start;

  /// Where the old text ends.
  final int end;

  /// The new text.
  final String text;

  @override
  bool operator ==(Object other) =>
      other is JsonReplacedPart &&
      start == other.start &&
      end == other.end &&
      text == other.text;

  @override
  int get hashCode => Object.hash(start, end, text);

  @override
  String toString() => 'JsonReplacedPart($start, $end, $text)';
}

/// The [JsonReplacedPart]s of a whole-text replacement that gave [result].
@internal
List<JsonReplacedPart> replacedParts(
  String result,
  List<({int start, int end, int replacementLength})> replacements,
) {
  final parts = <JsonReplacedPart>[];
  var delta = 0;
  for (final part in replacements) {
    final start = part.start + delta;
    parts.add(
      JsonReplacedPart(
        part.start,
        part.end,
        result.substring(start, start + part.replacementLength),
      ),
    );
    delta += part.replacementLength - (part.end - part.start);
  }
  return parts;
}
