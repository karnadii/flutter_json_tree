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
