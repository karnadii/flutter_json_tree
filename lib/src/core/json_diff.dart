import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'json_document.dart';
import 'json_node.dart';
import 'json_number.dart';

/// What happened to a node between two documents.
enum JsonDiffKind {
  /// The node is only in the second document.
  added,

  /// The node is only in the first document.
  removed,

  /// The node is in both documents with another value or type.
  changed,
}

/// One difference between two documents.
@immutable
final class JsonDiffEntry {
  const JsonDiffEntry._(
    this.kind, {
    this.left,
    this.right,
    this.leftAnchor,
    this.rightAnchor,
  });

  /// What happened.
  final JsonDiffKind kind;

  /// The node in the first document, or `null` for an addition.
  final JsonNode? left;

  /// The node in the second document, or `null` for a removal.
  final JsonNode? right;

  /// The node to show in the first document: [left], or for an addition the
  /// closest node before the place where it is missing.
  ///
  /// `null` only when the first document is empty.
  final JsonNode? leftAnchor;

  /// The node to show in the second document: [right], or for a removal the
  /// closest node before the place where it was.
  ///
  /// `null` only when the second document is empty.
  final JsonNode? rightAnchor;

  /// The JSONPath of the change: where it is in the second document, or for a
  /// removal where it was in the first.
  String get path => (right ?? left)!.path;

  @override
  String toString() => '${kind.name} $path';
}

/// How [JsonDiff] pairs up the items of two arrays.
///
/// Object members always pair up by key, whatever their order.
@immutable
final class JsonArrayMatching {
  /// Pairs items by what they are, so an insertion does not mark everything
  /// after it as changed. This is the default.
  ///
  /// 1. When every item of both arrays is an object with the same key out of
  ///    [idKeys], holding a string or number that is unique in its array,
  ///    items with the same id pair up and items with other ids never do.
  /// 2. Otherwise equal items pair up, and what is left between them pairs up
  ///    with the most similar item there, so an edited record shows as an
  ///    edit and not as a removal and an addition.
  ///
  /// Pairs keep their order: an item that moved is a removal and an addition.
  const JsonArrayMatching.byContent({
    this.idKeys = const ['id', '_id', 'uuid', 'key'],
  }) : isByPosition = false;

  /// Pairs the first item with the first, the second with the second, and so
  /// on. Items past the end of the shorter array are added or removed.
  const JsonArrayMatching.byPosition() : isByPosition = true, idKeys = const [];

  /// Whether items pair up by position.
  final bool isByPosition;

  /// Keys tried, in order, to recognize an item.
  final List<String> idKeys;
}

/// The differences between two documents.
///
/// ```dart
/// final diff = JsonDiff.between(
///   JsonDocument.parse('{"name": "Ada", "age": 36}'),
///   JsonDocument.parse('{"name": "Ada", "age": 37, "admin": true}'),
/// );
/// print(diff.entries); // [changed $['age'], added $['admin']]
/// ```
///
/// Whitespace, the order of object keys, and how a number is written (`1`,
/// `1.0`, `1e0`) are not differences. Digits count exactly, also beyond what
/// a Dart number can hold. An added or removed collection is one entry.
@immutable
final class JsonDiff {
  const JsonDiff._(
    this.entries, {
    required this.addedCount,
    required this.removedCount,
    required this.changedCount,
  });

  /// Compares [left] with [right].
  ///
  /// [arrayMatching] decides how array items pair up. Runs in one pass over
  /// both documents plus the work to line up arrays that differ, and never
  /// recurses.
  factory JsonDiff.between(
    JsonDocument left,
    JsonDocument right, {
    JsonArrayMatching arrayMatching = const JsonArrayMatching.byContent(),
  }) => _Differ(left, right, arrayMatching).run();

  /// A comparison that found nothing.
  static const JsonDiff none = JsonDiff._(
    [],
    addedCount: 0,
    removedCount: 0,
    changedCount: 0,
  );

  /// Every difference, from top to bottom.
  final List<JsonDiffEntry> entries;

  /// Number of [JsonDiffKind.added] entries.
  final int addedCount;

  /// Number of [JsonDiffKind.removed] entries.
  final int removedCount;

  /// Number of [JsonDiffKind.changed] entries.
  final int changedCount;

  /// Whether both documents hold the same data.
  bool get isEmpty => entries.isEmpty;

  /// Whether the documents differ.
  bool get isNotEmpty => entries.isNotEmpty;
}

/// Largest number of item pairs scored when edited items are paired up.
const int _kMaxScoredPairs = 4096;

/// Bound on the steps spent lining up arrays without unique items.
const int _kMaxAlignSteps = 20000000;

/// Gives equal values equal numbers, across both documents.
final class _Interner {
  final Map<Object, int> _ids = {};

  int id(Object value) => _ids[value] ??= _ids.length;
}

/// The members of a collection by id; equal when the collections are.
final class _Shape {
  _Shape(this.type, this.parts)
    : hashCode = Object.hash(type, Object.hashAll(parts));

  final _Type type;
  final List<int> parts;

  @override
  final int hashCode;

  @override
  bool operator ==(Object other) {
    if (other is! _Shape ||
        other.hashCode != hashCode ||
        other.type != type ||
        other.parts.length != parts.length) {
      return false;
    }
    for (var i = 0; i < parts.length; i++) {
      if (parts[i] != other.parts[i]) return false;
    }
    return true;
  }
}

/// Object and array, as such or as the content of a nested-JSON string.
enum _Type { object, array, nestedObject, nestedArray, scalar }

const Object _null = Object();

/// A document with the id of every node's value.
final class _Side {
  _Side(this.document, this._values, {required this.nested})
    : ids = Int32List(document.length) {
    final nodes = document.nodes;
    // Flat indices of the siblings after the current node.
    final stack = <int>[];
    for (var i = nodes.length - 1; i >= 0; i--) {
      final node = nodes[i];
      if (node.isClosingBracket) continue;
      final type = typeOf(node);
      final Object value;
      if (node.isCollection) {
        final start = math.max(0, stack.length - node.childCount);
        final children = stack.sublist(start).reversed;
        stack.length = start;
        value = switch (type) {
          _Type.scalar => document.subtreeJsonValue(node)!,
          _Type.object ||
          _Type.nestedObject => _Shape(type, _members(children)),
          _ => _Shape(type, [for (final child in children) ids[child]]),
        };
      } else {
        value = _scalarKey(node);
      }
      ids[i] = _values.id(value);
      stack.add(i);
    }
  }

  final JsonDocument document;
  final _Interner _values;

  /// Whether nested-JSON strings are compared by their content.
  final bool nested;

  /// The id of each node's value, by flat index.
  final Int32List ids;

  int idOf(JsonNode node) => ids[node.flatIndex];

  _Type typeOf(JsonNode node) {
    if (node.kind == JsonNodeKind.object) return _Type.object;
    if (node.kind == JsonNodeKind.array) return _Type.array;
    if (!nested || !node.isCollection) return _Type.scalar;
    return nestedStringOriginIsObject(node)
        ? _Type.nestedObject
        : _Type.nestedArray;
  }

  /// Key and value ids of the members in [children], ordered by key id.
  List<int> _members(Iterable<int> children) {
    final parts = <int>[];
    var sorted = true;
    for (final child in children) {
      final key = _values.id(document.nodes[child].key ?? '');
      if (parts.isNotEmpty && key < parts[parts.length - 2]) sorted = false;
      parts
        ..add(key)
        ..add(ids[child]);
    }
    if (sorted) return parts;
    final order = [for (var i = 0; i < parts.length; i += 2) i]
      ..sort((a, b) => parts[a].compareTo(parts[b]));
    return [
      for (final i in order) ...[parts[i], parts[i + 1]],
    ];
  }

  List<JsonNode> childrenOf(JsonNode node) =>
      document.childrenOf(node).toList(growable: false);
}

/// What tells scalars apart: numbers by value, everything else as it is.
Object _scalarKey(JsonNode node) {
  if (node.kind == JsonNodeKind.circularReference) return node.kind;
  final value = node.exactValue;
  if (value is! JsonNumber) return value ?? _null;
  final plain = value.value;
  final exact = _decimal(value.source);
  return plain.isFinite && _decimal('$plain') == exact ? plain : exact;
}

/// The digits and exponent of a JSON number, the same for every way to write
/// one number.
(String, BigInt) _decimal(String source) {
  final e = source.indexOf(RegExp('[eE]'));
  final mantissa = e < 0 ? source : source.substring(0, e);
  var exponent = e < 0 ? BigInt.zero : BigInt.parse(source.substring(e + 1));
  final dot = mantissa.indexOf('.');
  if (dot >= 0) exponent -= BigInt.from(mantissa.length - dot - 1);
  final negative = mantissa.startsWith('-');
  final all = mantissa.substring(negative ? 1 : 0).replaceFirst('.', '');
  var start = 0;
  var end = all.length;
  while (end > 0 && all.codeUnitAt(end - 1) == 0x30) {
    end--;
  }
  if (end == 0) return ('0', BigInt.zero);
  while (all.codeUnitAt(start) == 0x30) {
    start++;
  }
  exponent += BigInt.from(all.length - end);
  final digits = all.substring(start, end);
  return (negative ? '-$digits' : digits, exponent);
}

/// Two nodes to compare, or a finished entry.
typedef _Step = ({JsonNode? left, JsonNode? right, JsonDiffEntry? entry});

final class _Differ {
  _Differ(JsonDocument left, JsonDocument right, JsonArrayMatching matching)
    : this._(left, right, matching, _Interner());

  _Differ._(
    JsonDocument left,
    JsonDocument right,
    this.matching,
    _Interner values,
  ) : a = _Side(left, values, nested: _bothNested(left, right)),
      b = _Side(right, values, nested: _bothNested(left, right));

  static bool _bothNested(JsonDocument left, JsonDocument right) =>
      left.parseNestedJsonStrings && right.parseNestedJsonStrings;

  final JsonArrayMatching matching;
  final _Side a;
  final _Side b;
  final List<JsonDiffEntry> _entries = [];
  final List<_Step> _pending = [];

  JsonDiff run() {
    final left = a.document.root;
    final right = b.document.root;
    if (left == null || right == null) {
      if (left != null) _entries.add(_removed(left, null));
      if (right != null) _entries.add(_added(right, null));
    } else {
      _pending.add((left: left, right: right, entry: null));
    }
    while (_pending.isNotEmpty) {
      final step = _pending.removeLast();
      final entry = step.entry;
      if (entry != null) {
        _entries.add(entry);
      } else {
        _compare(step.left!, step.right!);
      }
    }
    if (_entries.isEmpty) return JsonDiff.none;
    final counts = List.filled(JsonDiffKind.values.length, 0);
    for (final entry in _entries) {
      counts[entry.kind.index]++;
    }
    return JsonDiff._(
      List.unmodifiable(_entries),
      addedCount: counts[JsonDiffKind.added.index],
      removedCount: counts[JsonDiffKind.removed.index],
      changedCount: counts[JsonDiffKind.changed.index],
    );
  }

  static JsonDiffEntry _added(JsonNode right, JsonNode? leftAnchor) =>
      JsonDiffEntry._(
        JsonDiffKind.added,
        right: right,
        leftAnchor: leftAnchor,
        rightAnchor: right,
      );

  static JsonDiffEntry _removed(JsonNode left, JsonNode? rightAnchor) =>
      JsonDiffEntry._(
        JsonDiffKind.removed,
        left: left,
        leftAnchor: left,
        rightAnchor: rightAnchor,
      );

  bool _same(JsonNode left, JsonNode right) => a.idOf(left) == b.idOf(right);

  void _compare(JsonNode left, JsonNode right) {
    if (_same(left, right)) return;
    final type = a.typeOf(left);
    if (type == _Type.scalar || type != b.typeOf(right)) {
      _entries.add(
        JsonDiffEntry._(
          JsonDiffKind.changed,
          left: left,
          right: right,
          leftAnchor: left,
          rightAnchor: right,
        ),
      );
      return;
    }
    final leftItems = a.childrenOf(left);
    final rightItems = b.childrenOf(right);
    final partners = switch (type) {
      _Type.object ||
      _Type.nestedObject => _matchMembers(leftItems, rightItems),
      _ when matching.isByPosition => _matchPositions(
        leftItems.length,
        rightItems.length,
      ),
      _ => _matchItems(leftItems, rightItems),
    };
    _queue(left, right, leftItems, rightItems, partners);
  }

  /// Queues the children of [left] and [right] from top to bottom.
  ///
  /// [partners] holds, for each right child, the index of its left partner or
  /// `-1`.
  void _queue(
    JsonNode left,
    JsonNode right,
    List<JsonNode> leftItems,
    List<JsonNode> rightItems,
    List<int> partners,
  ) {
    final paired = Uint8List(leftItems.length);
    for (final partner in partners) {
      if (partner >= 0) paired[partner] = 1;
    }
    final steps = <_Step>[];
    var leftAnchor = left;
    var rightAnchor = right;
    var next = 0;
    void removeUntil(int end) {
      for (; next < end; next++) {
        leftAnchor = leftItems[next];
        if (paired[next] == 1) continue;
        steps.add((
          left: null,
          right: null,
          entry: _removed(leftItems[next], rightAnchor),
        ));
      }
    }

    for (var i = 0; i < rightItems.length; i++) {
      final item = rightItems[i];
      final partner = partners[i];
      if (partner < 0) {
        // What was here before goes first, like in a text comparison.
        var end = next;
        while (end < leftItems.length && paired[end] == 0) {
          end++;
        }
        removeUntil(end);
        steps.add((left: null, right: null, entry: _added(item, leftAnchor)));
        rightAnchor = item;
        continue;
      }
      // Members can come in another order; only go forward.
      removeUntil(partner);
      if (partner == next) next++;
      leftAnchor = leftItems[partner];
      rightAnchor = item;
      if (!_same(leftAnchor, item)) {
        steps.add((left: leftAnchor, right: item, entry: null));
      }
    }
    removeUntil(leftItems.length);
    _pending.addAll(steps.reversed);
  }

  List<int> _matchMembers(List<JsonNode> left, List<JsonNode> right) {
    final byKey = <String?, int>{
      for (var i = left.length - 1; i >= 0; i--) left[i].key: i,
    };
    return [for (final member in right) byKey.remove(member.key) ?? -1];
  }

  List<int> _matchPositions(int left, int right) => [
    for (var i = 0; i < right; i++) i < left ? i : -1,
  ];

  List<int> _matchItems(List<JsonNode> left, List<JsonNode> right) {
    final ids = _itemIds(left, right);
    if (ids != null) return alignJsonDiffItems(ids.$1, ids.$2);
    final partners = alignJsonDiffItems(
      [for (final item in left) a.idOf(item)],
      [for (final item in right) b.idOf(item)],
    );
    _pairSimilar(left, right, partners);
    return partners;
  }

  /// The ids of the items when both arrays are lists of records with one, or
  /// `null`.
  (List<int>, List<int>)? _itemIds(List<JsonNode> left, List<JsonNode> right) {
    if (left.isEmpty || right.isEmpty) return null;
    for (final key in matching.idKeys) {
      final leftIds = _uniqueIds(a, left, key);
      if (leftIds == null) continue;
      final rightIds = _uniqueIds(b, right, key);
      if (rightIds != null) return (leftIds, rightIds);
    }
    return null;
  }

  static List<int>? _uniqueIds(_Side side, List<JsonNode> items, String key) {
    final result = <int>[];
    final seen = <int>{};
    for (final item in items) {
      if (side.typeOf(item) != _Type.object) return null;
      JsonNode? id;
      for (final member in side.document.childrenOf(item)) {
        if (member.key == key) {
          id = member;
          break;
        }
      }
      if (id == null ||
          id.kind != JsonNodeKind.string && id.kind != JsonNodeKind.number ||
          !seen.add(side.idOf(id))) {
        return null;
      }
      result.add(side.idOf(id));
    }
    return result;
  }

  /// Pairs up the items [partners] left over between two equal items.
  void _pairSimilar(
    List<JsonNode> left,
    List<JsonNode> right,
    List<int> partners,
  ) {
    var leftStart = 0;
    var rightStart = 0;
    for (var i = 0; i <= right.length; i++) {
      if (i < right.length && partners[i] < 0) continue;
      final leftEnd = i < right.length ? partners[i] : left.length;
      if (leftStart < leftEnd && rightStart < i) {
        _pairRun(left, leftStart, leftEnd, right, rightStart, i, partners);
      }
      leftStart = leftEnd + 1;
      rightStart = i + 1;
    }
  }

  void _pairRun(
    List<JsonNode> left,
    int leftStart,
    int leftEnd,
    List<JsonNode> right,
    int rightStart,
    int rightEnd,
    List<int> partners,
  ) {
    final n = leftEnd - leftStart;
    final m = rightEnd - rightStart;
    if (n == m && n == 1 || n * m > _kMaxScoredPairs) {
      for (var i = 0; i < math.min(n, m); i++) {
        partners[rightStart + i] = leftStart + i;
      }
      return;
    }
    final leftParts = [
      for (var i = leftStart; i < leftEnd; i++) _partsOf(a, left[i]),
    ];
    final rightParts = [
      for (var i = rightStart; i < rightEnd; i++) _partsOf(b, right[i]),
    ];
    // Best total similarity of the items from `i` and `j` on.
    final best = List.generate(n + 1, (_) => Float64List(m + 1));
    final scores = List.generate(n, (_) => Float64List(m));
    for (var i = n - 1; i >= 0; i--) {
      for (var j = m - 1; j >= 0; j--) {
        final score = _similarity(leftParts[i], rightParts[j]);
        scores[i][j] = score;
        best[i][j] = math.max(
          score == 0 ? 0 : score + best[i + 1][j + 1],
          math.max(best[i + 1][j], best[i][j + 1]),
        );
      }
    }
    var i = 0;
    var j = 0;
    while (i < n && j < m) {
      final score = scores[i][j];
      if (score > 0 && best[i][j] == score + best[i + 1][j + 1]) {
        partners[rightStart + j++] = leftStart + i++;
      } else if (best[i][j] == best[i + 1][j]) {
        i++;
      } else {
        j++;
      }
    }
  }

  static ({_Type type, Map<int, int> parts}) _partsOf(
    _Side side,
    JsonNode item,
  ) {
    final type = side.typeOf(item);
    final parts = <int, int>{};
    if (type != _Type.scalar) {
      for (final child in side.document.childrenOf(item)) {
        final id = side.idOf(child);
        if (child.key case final key?) {
          parts[side._values.id(key)] = id;
        } else {
          parts[id] = id;
        }
      }
    }
    return (type: type, parts: parts);
  }

  /// How much two items have in common, from 0 for nothing to about 1.
  static double _similarity(
    ({_Type type, Map<int, int> parts}) x,
    ({_Type type, Map<int, int> parts}) y,
  ) {
    if (x.type != y.type) return 0;
    if (x.type == _Type.scalar) return 0.1;
    final longest = math.max(x.parts.length, y.parts.length);
    if (longest == 0) return 1;
    var equal = 0;
    var shared = 0;
    for (final MapEntry(:key, :value) in x.parts.entries) {
      final other = y.parts[key];
      if (other == null) continue;
      shared++;
      if (other == value) equal++;
    }
    return shared == 0 ? 0 : (0.9 * equal + 0.1 * shared) / longest;
  }
}

/// Lines up two lists of value ids, keeping the order of both.
///
/// Returns, for each item of [right], the index of an equal item of [left] or
/// `-1`. Items that occur once on each side become anchors; what is between
/// them is lined up with the shortest edit script, up to a fixed amount of
/// work.
@internal
List<int> alignJsonDiffItems(List<int> left, List<int> right) {
  final partners = List.filled(right.length, -1);
  final pending = [(0, left.length, 0, right.length)];
  while (pending.isNotEmpty) {
    var (a, aEnd, b, bEnd) = pending.removeLast();
    while (a < aEnd && b < bEnd && left[a] == right[b]) {
      partners[b++] = a++;
    }
    while (a < aEnd && b < bEnd && left[aEnd - 1] == right[bEnd - 1]) {
      partners[--bEnd] = --aEnd;
    }
    if (a == aEnd || b == bEnd) continue;
    final anchors = _uniqueAnchors(left, a, aEnd, right, b, bEnd);
    if (anchors.isEmpty) {
      _alignShortest(left, a, aEnd, right, b, bEnd, partners);
      continue;
    }
    for (final (x, y) in anchors) {
      partners[y] = x;
      pending.add((a, x, b, y));
      a = x + 1;
      b = y + 1;
    }
    pending.add((a, aEnd, b, bEnd));
  }
  return partners;
}

/// The longest run of pairs, in order on both sides, of values that occur
/// once in each range.
List<(int, int)> _uniqueAnchors(
  List<int> left,
  int a,
  int aEnd,
  List<int> right,
  int b,
  int bEnd,
) {
  // Index of a value's only occurrence, or -1 for several.
  Map<int, int> uniques(List<int> items, int start, int end) {
    final result = <int, int>{};
    for (var i = start; i < end; i++) {
      result.update(items[i], (_) => -1, ifAbsent: () => i);
    }
    return result;
  }

  final inLeft = uniques(left, a, aEnd);
  final inRight = uniques(right, b, bEnd);
  // Longest increasing sequence of left indices, by patience sorting.
  final pairs = <(int, int)>[];
  final previous = <int>[];
  final piles = <int>[];
  for (var y = b; y < bEnd; y++) {
    if (inRight[right[y]] != y) continue;
    final x = inLeft[right[y]] ?? -1;
    if (x < 0) continue;
    var low = 0;
    var high = piles.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (pairs[piles[middle]].$1 < x) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    pairs.add((x, y));
    previous.add(low == 0 ? -1 : piles[low - 1]);
    if (low == piles.length) {
      piles.add(pairs.length - 1);
    } else {
      piles[low] = pairs.length - 1;
    }
  }
  final result = <(int, int)>[];
  for (var i = piles.isEmpty ? -1 : piles.last; i >= 0; i = previous[i]) {
    result.add(pairs[i]);
  }
  return result.reversed.toList(growable: false);
}

/// Myers' shortest edit script over the given ranges. Leaves the items
/// unpaired when the ranges have too little in common to be worth it.
void _alignShortest(
  List<int> left,
  int a,
  int aEnd,
  List<int> right,
  int b,
  int bEnd,
  List<int> partners,
) {
  final n = aEnd - a;
  final m = bEnd - b;
  final maxEdits = math.min(
    n + m,
    math.min(1500, math.max(16, _kMaxAlignSteps ~/ (n + m))),
  );
  final trace = <Int32List>[];
  var reached = Int32List(3);
  var edits = -1;
  for (var d = 0; d <= maxEdits && edits < 0; d++) {
    // `reached[k + d + 1]` is the furthest left index on diagonal `k`.
    final next = Int32List(2 * d + 3);
    for (var k = -d; k <= d; k += 2) {
      final int start;
      if (d == 0) {
        start = 0;
      } else if (k == -d || k != d && reached[k - 1 + d] < reached[k + 1 + d]) {
        start = reached[k + 1 + d];
      } else {
        start = reached[k - 1 + d] + 1;
      }
      var x = start;
      while (x < n && x - k < m && left[a + x] == right[b + x - k]) {
        x++;
      }
      next[k + d + 1] = x;
      if (x >= n && x - k >= m) {
        edits = d;
        break;
      }
    }
    trace.add(next);
    reached = next;
  }
  if (edits < 0) return;
  var x = n;
  var y = m;
  for (var d = edits; d >= 0; d--) {
    final k = x - y;
    var fromX = 0;
    var fromY = 0;
    var enter = 0;
    if (d > 0) {
      final before = trace[d - 1];
      final down = k == -d || k != d && before[k - 1 + d] < before[k + 1 + d];
      fromX = down ? before[k + 1 + d] : before[k - 1 + d];
      fromY = fromX - (down ? k + 1 : k - 1);
      enter = down ? fromX : fromX + 1;
    }
    while (x > enter && y > enter - k) {
      partners[b + --y] = a + --x;
    }
    x = fromX;
    y = fromY;
  }
}
