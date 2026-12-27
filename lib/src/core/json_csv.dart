import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'json_decoder.dart';
import 'json_document.dart';
import 'json_node.dart';
import 'json_number.dart';

/// Writes an array as CSV and reads CSV as an array.
///
/// ```dart
/// final csv = const JsonCsv().encode(controller.document);
/// final rows = const JsonCsv().decode(await file.readAsString());
/// ```
///
/// Each object is a row and each key a column. What [encode] writes,
/// [decode] reads back as the same data, with two exceptions: a missing
/// value comes back as `null`, and a text that holds a JSON array or object
/// comes back as that array or object.
@immutable
final class JsonCsv {
  /// Creates a CSV format.
  const JsonCsv({
    this.delimiter,
    this.hasHeader = true,
    this.nestedKeys = true,
    this.convertValues = true,
    this.lineBreak = '\n',
  }) : assert(
         delimiter == null || delimiter.length == 1,
         'delimiter is a single character',
       );

  /// The character between two cells, for example `;` or a tab.
  ///
  /// With `null`, [encode] writes a comma, and [decode] takes the one that
  /// the text seems to use, see [detectDelimiter].
  final String? delimiter;

  /// Whether the first line holds the names of the columns.
  ///
  /// Without it, [decode] returns a list for each line.
  final bool hasHeader;

  /// Whether `{"address": {"city": "Oslo"}}` is the column `address.city`.
  ///
  /// With `false`, an object in a cell is written as JSON and a dot in a
  /// column name has no meaning.
  final bool nestedKeys;

  /// Whether [decode] turns `12`, `true`, `null`, empty cells, and cells with
  /// a JSON array or object into those values instead of text.
  ///
  /// `007` stays text, as does a cell in quotes, unless everything is in
  /// quotes, the header too. [encode] puts a text that looks like another value in quotes.
  final bool convertValues;

  /// Ends each line that [encode] writes. [decode] takes any.
  final String lineBreak;

  /// Returns a copy with the given fields replaced.
  JsonCsv copyWith({
    String? Function()? delimiter,
    bool? hasHeader,
    bool? nestedKeys,
    bool? convertValues,
    String? lineBreak,
  }) => JsonCsv(
    delimiter: delimiter == null ? this.delimiter : delimiter(),
    hasHeader: hasHeader ?? this.hasHeader,
    nestedKeys: nestedKeys ?? this.nestedKeys,
    convertValues: convertValues ?? this.convertValues,
    lineBreak: lineBreak ?? this.lineBreak,
  );

  // ---------------------------------------------------------------- Writing

  /// Writes [node] of [document], or the whole document, as CSV.
  ///
  /// Every item of an array is a line. Another value is a single line. An
  /// array of arrays has no column names, so it gets no header. Other items
  /// that are not objects are in a column named `value`.
  ///
  /// With [maxRows] the text stops after that many items, for a preview.
  String encode(JsonDocument document, {JsonNode? node, int? maxRows}) {
    final target = node ?? document.root;
    if (target == null) return '';
    final nodes = document.nodes;
    var items = target.isArray
        ? _childrenOf(nodes, target).toList(growable: false)
        : [target];
    final keyed = !items.every((item) => item.isArray);
    final root = _Column(null, null);
    void visit(JsonNode item, void Function(_Column, JsonNode) found) =>
        _visitCells(nodes, item, root, keyed: keyed, found: found);

    // The columns come from every item, so a preview shows them all.
    for (final item in items) {
      visit(item, (column, _) => column.isUsed = true);
    }
    final columns = <_Column>[];
    final pending = [root];
    while (pending.isNotEmpty) {
      final column = pending.removeLast();
      if (column.isUsed) {
        column.index = columns.length;
        columns.add(column);
      }
      pending.addAll(column.children.reversed);
    }

    final out = StringBuffer();
    final delimiter = this.delimiter ?? ',';
    void writeLine(List<String?> cells) {
      for (var i = 0; i < cells.length; i++) {
        if (i > 0) out.write(delimiter);
        // A line with nothing on it would not count as a row.
        out.write(cells[i] ?? (cells.length == 1 ? 'null' : ''));
      }
      out.write(lineBreak);
    }

    if (keyed && hasHeader && columns.isNotEmpty) {
      writeLine([
        for (final column in columns)
          _quoted(_nameOf(column), delimiter, isName: true),
      ]);
    }
    if (maxRows != null) items = items.take(maxRows).toList(growable: false);
    for (final item in items) {
      final cells = List<String?>.filled(columns.length, null);
      visit(item, (column, node) {
        cells[column.index] = _cellOf(document, node, delimiter);
      });
      writeLine(cells);
    }
    return '$out';
  }

  static Iterable<JsonNode> _childrenOf(
    List<JsonNode> nodes,
    JsonNode node,
  ) sync* {
    var index = node.flatIndex + 1;
    for (var i = 0; i < node.childCount; i++) {
      final child = nodes[index];
      yield child;
      index = math.max(child.subtreeEndIndex, index) + 1;
    }
  }

  /// Calls [found] for each cell of [item], adding columns that are new.
  void _visitCells(
    List<JsonNode> nodes,
    JsonNode item,
    _Column root, {
    required bool keyed,
    required void Function(_Column column, JsonNode node) found,
  }) {
    if (!keyed) {
      for (final (i, cell) in _childrenOf(nodes, item).indexed) {
        found(root.childNamed('$i', after: i - 1), cell);
      }
      return;
    }
    if (!item.isObject) {
      found(root, item);
      return;
    }
    // The object being read, where its next entry is, and how many are left.
    final open = <({_Column column, int left, int before})>[];
    var column = root;
    var index = item.flatIndex + 1;
    var left = item.childCount;
    var before = -1;
    while (true) {
      if (left == 0) {
        if (open.isEmpty) return;
        final outer = open.removeLast();
        column = outer.column;
        left = outer.left;
        before = outer.before;
        // Skip the closing bracket.
        index++;
        continue;
      }
      final node = nodes[index];
      final child = column.childNamed(node.key ?? '', after: before);
      before = child.position;
      left--;
      if (nestedKeys && node.isObject && node.childCount > 0) {
        open.add((column: column, left: left, before: before));
        column = child;
        left = node.childCount;
        before = -1;
        index++;
        continue;
      }
      found(child, node);
      index = math.max(node.subtreeEndIndex, index) + 1;
    }
  }

  String _nameOf(_Column column) {
    if (column.key == null) return 'value';
    if (!nestedKeys) return column.key!;
    final keys = <String>[];
    _Column? at = column;
    while (at != null && at.key != null) {
      keys.add(at.key!);
      at = at.parent;
    }
    final name = StringBuffer();
    for (final key in keys.reversed) {
      // Only what `decode` would split needs the long way.
      if (key.isEmpty || key.contains('.') || key.startsWith('["')) {
        name.write('["${key.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"]');
      } else {
        if (name.isNotEmpty) name.write('.');
        name.write(key);
      }
    }
    return '$name';
  }

  String? _cellOf(JsonDocument document, JsonNode node, String delimiter) {
    if (node.kind == JsonNodeKind.nullValue) return null;
    if (node.isArray || node.isObject) {
      return _quoted(document.encodeNode(node), delimiter, isName: true);
    }
    final value = document.subtreeJsonValue(node, exactNumbers: true);
    return value is String ? _quoted(value, delimiter) : '$value';
  }

  /// [text] as a cell, in quotes where it needs them. A name, or JSON, does
  /// not need them for looking like another value.
  static String _quoted(String text, String delimiter, {bool isName = false}) {
    var needsQuotes = !isName && _valueOf(text) is! String;
    for (var i = 0; i < text.length && !needsQuotes; i++) {
      final code = text.codeUnitAt(i);
      needsQuotes =
          code == _quote ||
          code == 0x0A ||
          code == 0x0D ||
          code == delimiter.codeUnitAt(0) ||
          (code == 0x20 || code == 0xFEFF) && (i == 0 || i == text.length - 1);
    }
    return needsQuotes ? '"${text.replaceAll('"', '""')}"' : text;
  }

  // ---------------------------------------------------------------- Reading

  /// Reads [csv] as the items of an array: maps by column name, or lists
  /// without a header.
  ///
  /// Lines without any text are skipped. A line with fewer cells than the
  /// header lacks the last keys, and one with more gets keys like `column4`.
  /// So does a column without a name. A name that repeats gets a number.
  ///
  /// Throws a [FormatException] with the offset when a quote never closes.
  List<Object?> decode(String csv) {
    final body = _Body.of(csv, delimiter);
    final lines = _readCells(csv, body.start, body.delimiter);
    if (lines.isEmpty) return [];
    // Programs that quote everything say nothing with it.
    final allQuoted =
        hasHeader && lines.every((line) => line.every((cell) => cell.quoted));
    Object? value(_Cell cell) {
      final text = cell.text;
      if (!convertValues) return text;
      if (!cell.quoted || allQuoted) return _valueOf(text);
      return _nestedValueOf(text) ?? text;
    }

    if (!hasHeader) {
      return [
        for (final line in lines) [for (final cell in line) value(cell)],
      ];
    }
    final width = lines.fold(0, (width, line) => math.max(width, line.length));
    final names = _namesOf(lines.first, width);
    final paths = [
      for (final name in names) nestedKeys ? _pathOf(name) : [name],
    ];
    return [
      for (final line in lines.skip(1))
        _rowOf([for (final cell in line) value(cell)], names, paths),
    ];
  }

  /// The character that separates the cells of [csv]: a comma, semicolon,
  /// tab, or vertical bar.
  ///
  /// Takes the one that gives the first lines the same number of cells. An
  /// Excel line like `sep=;` at the start decides it.
  static String detectDelimiter(String csv) => _Body.of(csv, null).delimiter;

  /// Whether [text] is probably CSV: several lines with the same number of
  /// cells, at least two.
  @internal
  static bool looksLikeTable(String text) {
    final body = _Body.of(text, null);
    try {
      final lines = _readCells(text, body.start, body.delimiter, maxLines: 20);
      return lines.length > 1 &&
          lines.first.length > 1 &&
          lines.every((line) => line.length == lines.first.length);
    } on FormatException {
      return false;
    }
  }

  static List<String> _namesOf(List<_Cell> header, int width) {
    final taken = <String>{};
    return [
      for (var i = 0; i < width; i++)
        () {
          final text = i < header.length ? header[i].text.trim() : '';
          final name = text.isEmpty ? 'column${i + 1}' : text;
          var unique = name;
          for (var count = 2; !taken.add(unique); count++) {
            unique = '${name}_$count';
          }
          return unique;
        }(),
    ];
  }

  /// Splits `a.b` and `["x.y"].z`; a name that is neither stays whole.
  static List<String> _pathOf(String name) {
    final path = <String>[];
    var index = 0;
    while (true) {
      final quoted = _quotedKey.matchAsPrefix(name, index);
      if (quoted != null) {
        path.add(quoted[1]!.replaceAllMapped(_escape, (escape) => escape[1]!));
        index = quoted.end;
      } else {
        var end = index;
        while (end < name.length &&
            name[end] != '.' &&
            _quotedKey.matchAsPrefix(name, end) == null) {
          end++;
        }
        if (end == index) return [name];
        path.add(name.substring(index, end));
        index = end;
      }
      if (index == name.length) return path;
      if (name[index] == '.') index++;
    }
  }

  static final _quotedKey = RegExp(r'\["((?:[^"\\]|\\.)*)"\]');
  static final _escape = RegExp(r'\\(.)');

  static Map<String, Object?> _rowOf(
    List<Object?> cells,
    List<String> names,
    List<List<String>> paths,
  ) {
    final row = <String, Object?>{};
    for (var i = 0; i < cells.length; i++) {
      final path = paths[i];
      final value = cells[i];
      Map<String, Object?>? target = row;
      for (var j = 0; j < path.length - 1; j++) {
        final next = target![path[j]];
        if (next is Map<String, Object?>) {
          target = next;
        } else if (next == null) {
          target = target[path[j]] = <String, Object?>{};
        } else {
          target = null;
          break;
        }
      }
      // `a` and `a.b` can both have a column, but only one of them a value.
      if (target == null || target[path.last] != null) {
        if (value != null) row['${names[i]}_2'] = value;
      } else {
        target[path.last] = value;
      }
    }
    return row;
  }

  /// What an unquoted cell means.
  static Object? _valueOf(String text) {
    if (text.isEmpty) return null;
    final code = text.codeUnitAt(0);
    if (code == 0x2D || code >= 0x30 && code <= 0x39) {
      return tryParseExactJsonNumber(text) ?? text;
    }
    return switch (text) {
      'true' || 'TRUE' => true,
      'false' || 'FALSE' => false,
      'null' || 'NULL' => null,
      _ => _nestedValueOf(text) ?? text,
    };
  }

  static Object? _nestedValueOf(String text) {
    if (text.length < 2) return null;
    final isCollection =
        text.startsWith('{') && text.endsWith('}') ||
        text.startsWith('[') && text.endsWith(']');
    if (!isCollection) return null;
    try {
      return decodeJson(text);
    } on FormatException {
      return null;
    }
  }

  static const _quote = 0x22;

  /// Splits [csv] from [start] into the cells of each line.
  ///
  /// With [partial], a quote that does not close ends the reading instead of
  /// throwing.
  static List<List<_Cell>> _readCells(
    String csv,
    int start,
    String delimiter, {
    int? maxLines,
    bool partial = false,
  }) {
    final separator = delimiter.codeUnitAt(0);
    final lines = <List<_Cell>>[];
    var line = <_Cell>[];
    var index = start;
    while (index < csv.length || line.isNotEmpty) {
      // One cell, starting at `index`.
      _Cell cell;
      var from = index;
      // Spaces before a quote do not make it part of the text.
      while (from < csv.length && csv.codeUnitAt(from) == 0x20) {
        from++;
      }
      if (from < csv.length && csv.codeUnitAt(from) == _quote) {
        final text = StringBuffer();
        final opened = from++;
        while (true) {
          final end = csv.indexOf('"', from);
          if (end < 0) {
            if (partial) return lines;
            throw FormatException('A quote is not closed', csv, opened);
          }
          text.write(csv.substring(from, end));
          from = end + 1;
          if (from < csv.length && csv.codeUnitAt(from) == _quote) {
            text.write('"');
            from++;
            continue;
          }
          break;
        }
        index = _endOfCell(csv, from, separator);
        // Text after the closing quote is kept rather than lost.
        final rest = csv.substring(from, index);
        if (rest.trim().isNotEmpty) text.write(rest);
        cell = _Cell('$text', quoted: true);
      } else {
        final end = _endOfCell(csv, index, separator);
        cell = _Cell(csv.substring(index, end));
        index = end;
      }
      line.add(cell);
      if (index < csv.length && csv.codeUnitAt(index) == separator) {
        index++;
        // A delimiter at the end of the text is followed by an empty cell.
        if (index < csv.length) continue;
        line.add(const _Cell(''));
      }
      if (index < csv.length) {
        index += csv.startsWith('\r\n', index) ? 2 : 1;
      }
      final isBlank =
          line.length == 1 &&
          !line.single.quoted &&
          line.single.text.trim().isEmpty;
      if (!isBlank) {
        lines.add(line);
        if (lines.length == maxLines) break;
      }
      line = [];
    }
    return lines;
  }

  static int _endOfCell(String csv, int from, int separator) {
    var end = from;
    while (end < csv.length) {
      final code = csv.codeUnitAt(end);
      if (code == separator || code == 0x0A || code == 0x0D) break;
      end++;
    }
    return end;
  }

  @override
  bool operator ==(Object other) =>
      other is JsonCsv &&
      other.delimiter == delimiter &&
      other.hasHeader == hasHeader &&
      other.nestedKeys == nestedKeys &&
      other.convertValues == convertValues &&
      other.lineBreak == lineBreak;

  @override
  int get hashCode =>
      Object.hash(delimiter, hasHeader, nestedKeys, convertValues, lineBreak);

  @override
  String toString() =>
      'JsonCsv(delimiter: $delimiter, hasHeader: $hasHeader, '
      'nestedKeys: $nestedKeys, convertValues: $convertValues)';
}

/// A column to write; its [children] are the columns of a nested object.
class _Column {
  _Column(this.parent, this.key);

  final _Column? parent;

  /// The key in the object of [parent]; `null` for the row itself.
  final String? key;

  final List<_Column> children = [];
  final Map<String, _Column> _byKey = {};

  /// Place among the siblings.
  int position = 0;

  /// Whether some row has a value here, not only in [children].
  bool isUsed = false;
  int index = 0;

  /// The column of [key], which is new right behind the sibling at [after],
  /// so a key that only some rows have is where they have it.
  _Column childNamed(String key, {required int after}) {
    final known = _byKey[key];
    if (known != null) return known;
    final added = _byKey[key] = _Column(this, key);
    children.insert(after + 1, added);
    for (var i = after + 1; i < children.length; i++) {
      children[i].position = i;
    }
    return added;
  }
}

class _Cell {
  const _Cell(this.text, {this.quoted = false});

  final String text;
  final bool quoted;
}

/// Where the lines of a file start, and what separates its cells.
class _Body {
  _Body._(this.start, this.delimiter);

  factory _Body.of(String csv, String? delimiter) {
    final start = csv.startsWith('\uFEFF') ? 1 : 0;
    // Excel writes and reads `sep=;` as the first line.
    if (_excelLine.matchAsPrefix(csv, start) case final match?) {
      return _Body._(match.end, delimiter ?? match[1]!);
    }
    return _Body._(start, delimiter ?? _detect(csv, start));
  }

  static final _excelLine = RegExp(r'sep=([^\r\n])(\r\n|\r|\n|$)');

  final int start;
  final String delimiter;

  static String _detect(String csv, int start) {
    // Enough to see a pattern, however long the file is.
    final sample = csv.length > 65536 ? csv.substring(0, 65536) : csv;
    var best = ',';
    var bestScore = 0.0;
    for (final candidate in const [',', ';', '\t', '|']) {
      final lines = JsonCsv._readCells(
        sample,
        start,
        candidate,
        maxLines: 30,
        partial: true,
      );
      if (lines.isEmpty) continue;
      final width = lines.first.length;
      if (width < 2) continue;
      final same = lines.where((line) => line.length == width).length;
      // Agreement between lines first, then the number of cells.
      final score = same / lines.length + width / (width + 1000);
      if (score > bestScore) {
        best = candidate;
        bestScore = score;
      }
    }
    return best;
  }
}
