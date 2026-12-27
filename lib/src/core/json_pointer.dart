import 'dart:convert';

import 'package:meta/meta.dart';

/// Splits a JSON Pointer (RFC 6901) into its unescaped segments, or returns
/// `null` when [text] is none.
///
/// Reads both `/users/0/name` and the form in a URI, `#/users/0/name`, where
/// characters can be percent-encoded.
@internal
List<String>? parseJsonPointer(String text) {
  var pointer = text;
  if (text.startsWith('#')) {
    try {
      pointer = Uri.decodeComponent(text.substring(1));
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }
  if (pointer.isEmpty) return const [];
  if (!pointer.startsWith('/')) return null;
  final segments = pointer.substring(1).split('/');
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    if (!segment.contains('~')) continue;
    if (_badEscape.hasMatch(segment)) return null;
    segments[i] = segment.replaceAll('~1', '/').replaceAll('~0', '~');
  }
  return segments;
}

final RegExp _badEscape = RegExp('~(?![01])');

/// The index of an array item in a pointer segment, or `null`.
@internal
int? jsonPointerIndex(String segment) =>
    _index.hasMatch(segment) ? int.tryParse(segment) : null;

final RegExp _index = RegExp(r'^(?:0|[1-9]\d*)$');

/// Writes [segments], which are keys and indexes, as a JSON Pointer.
///
/// With [fragment] it starts with `#` and is percent-encoded where a URI
/// needs it.
@internal
String formatJsonPointer(Iterable<Object> segments, {bool fragment = false}) {
  final buffer = StringBuffer(fragment ? '#' : '');
  for (final segment in segments) {
    final text = '$segment'.replaceAll('~', '~0').replaceAll('/', '~1');
    buffer
      ..write('/')
      ..write(fragment ? _encodeFragment(text) : text);
  }
  return buffer.toString();
}

/// Characters that a URI fragment holds as they are.
final RegExp _plainFragment = RegExp(r"^[\w\-.~!$&'()*+,;=:@/?]*$");

String _encodeFragment(String text) {
  if (_plainFragment.hasMatch(text)) return text;
  final buffer = StringBuffer();
  for (final byte in utf8.encode(text)) {
    final char = String.fromCharCode(byte);
    buffer.write(
      byte < 0x80 && _plainFragment.hasMatch(char)
          ? char
          : '%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}',
    );
  }
  return buffer.toString();
}
