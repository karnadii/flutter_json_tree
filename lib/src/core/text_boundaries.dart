import 'package:characters/characters.dart';
import 'package:meta/meta.dart';

/// Greatest grapheme-cluster boundary at or before [offset].
///
/// Window slices, undo edits and selection clamps must never split a
/// surrogate pair, a combining sequence or an emoji ZWJ sequence; snapping an
/// arbitrary UTF-16 offset to a cluster boundary keeps the text well formed.
@internal
int graphemeBoundaryBefore(String text, int offset) {
  final index = offset.clamp(0, text.length);
  if (index <= 0) return 0;
  if (index >= text.length) return text.length;
  return CharacterRange.at(text, index).stringBeforeLength;
}

/// Least grapheme-cluster boundary at or after [offset].
@internal
int graphemeBoundaryAfter(String text, int offset) {
  final index = offset.clamp(0, text.length);
  if (index <= 0) return 0;
  if (index >= text.length) return text.length;
  final range = CharacterRange.at(text, index);
  return range.stringBeforeLength + range.current.length;
}

/// The start of [text], at most [length] units long, that ends between two
/// characters.
@internal
String textStart(String text, int length) => text.length <= length
    ? text
    : text.substring(0, graphemeBoundaryBefore(text, length));

/// [text] with a replacement character for each half of a character.
///
/// JSON can hold such halves, as in `"\ud83d"`, but Flutter throws when it has
/// to draw one. The length stays the same.
@internal
String drawableText(String text) {
  List<int>? units;
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit & 0xF800 != 0xD800) continue;
    if (unit & 0xFC00 == 0xD800 &&
        i + 1 < text.length &&
        text.codeUnitAt(i + 1) & 0xFC00 == 0xDC00) {
      i++;
      continue;
    }
    (units ??= text.codeUnits.toList())[i] = 0xFFFD;
  }
  return units == null ? text : String.fromCharCodes(units);
}
