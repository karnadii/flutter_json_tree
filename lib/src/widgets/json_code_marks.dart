part of 'json_code.dart';

/// The marks of a document, by line of the code that shows it.
class _CodeMarks {
  _CodeMarks._(
    this.index,
    this.source,
    this._map,
    this._lines,
    this._starts, {
    this.isMoved = false,
  });

  /// Resolves [index] in the text of [lines], or `null` when the text does
  /// not hold the document.
  static _CodeMarks? locate(JsonMarkIndex index, _CodeLines lines) {
    final map = JsonSourceMap.locate(lines.source, index.document);
    if (map == null) return null;
    final kinds = Uint8List(lines.starts.length);
    final starts = <int>[];
    for (final (node, kind, isCurrent) in index.nodes) {
      final range = map.rangeOf(node, index.document);
      if (range == null) continue;
      starts.add(range.start);
      kinds.fillRange(
        lines.lineAt(range.start),
        lines.lineAt(range.end) + 1,
        kind.index + 1 + (isCurrent ? _currentFlag : 0),
      );
    }
    return _CodeMarks._(index, lines.source, map, kinds, starts);
  }

  static const _currentFlag = 8;

  final JsonMarkIndex index;
  final String source;

  /// Whether [movedTo] made this, so it is close but not exact.
  final bool isMoved;

  /// Places in the text that [locate] read, not in one that it [movedTo].
  final JsonSourceMap _map;

  /// Kind and flag for each line, zero for none.
  final Uint8List _lines;

  /// Where the marked nodes start, in order.
  final List<int> _starts;

  /// The same marks on [lines], a newer text: the lines around the change
  /// keep theirs, and new lines have none.
  _CodeMarks movedTo(_CodeLines lines) {
    if (identical(source, lines.source)) return this;
    final span = _ChangedSpan.between(source, lines.source);
    final kinds = Uint8List(lines.starts.length);
    final shift = kinds.length - _lines.length;
    final first = lines.lineAt(span.start);
    final last = lines.lineAt(span.newEnd);
    for (var line = 0; line < kinds.length; line++) {
      final from = line <= first
          ? line
          : line >= last
          ? line - shift
          : -1;
      if (from >= 0 && from < _lines.length) kinds[line] = _lines[from];
    }
    return _CodeMarks._(index, lines.source, _map, kinds, [
      for (final start in _starts) span.map(start),
    ], isMoved: true);
  }

  /// How to show [line]; [fold] is the text it hides, if any.
  JsonNodeMark markOf(int line, _Fold? fold) {
    final value = line < _lines.length ? _lines[line] : 0;
    if (value > 0) {
      return (
        kind: JsonDiffKind.values[(value & (_currentFlag - 1)) - 1],
        isCurrent: value & _currentFlag != 0,
        hasInside: false,
      );
    }
    if (fold == null) return JsonMarkIndex.unmarked;
    var low = 0;
    var high = _starts.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (_starts[middle] < fold.start) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low < _starts.length && _starts[low] < fold.end
        ? const (kind: null, isCurrent: false, hasInside: true)
        : JsonMarkIndex.unmarked;
  }

  /// Offset of [node] in [source].
  int? offsetOf(JsonNode node) => _map.rangeOf(node, index.document)?.start;
}
