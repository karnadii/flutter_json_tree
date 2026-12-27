import 'package:meta/meta.dart';

import 'json_number.dart';

class _CompareFrame {
  _CompareFrame.list(this.aList, this.bList)
    : isMap = false,
      aMap = null,
      bMap = null,
      aKeys = null,
      bKeys = null,
      shared = aList!.length < bList!.length ? aList.length : bList.length;

  _CompareFrame.map(this.aMap, this.bMap, this.aKeys, this.bKeys)
    : isMap = true,
      aList = null,
      bList = null,
      shared = aKeys!.length < bKeys!.length ? aKeys.length : bKeys.length;

  final bool isMap;
  final List<dynamic>? aList;
  final List<dynamic>? bList;
  final Map<dynamic, dynamic>? aMap;
  final Map<dynamic, dynamic>? bMap;
  final List<String>? aKeys;
  final List<String>? bKeys;
  final int shared;
  int index = 0;
}

int _jsonValueRank(Object? v) => switch (v) {
  null => 0,
  bool() => 1,
  num() || JsonNumber() => 2,
  String() => 3,
  List() => 4,
  Map() => 5,
  _ => 6,
};

int? _compareScalarOrRank(Object? a, Object? b) {
  final ra = _jsonValueRank(a);
  final rb = _jsonValueRank(b);
  if (ra != rb) return ra.compareTo(rb);
  if (ra == 2) return compareJsonNumbers(a!, b!);
  if (ra < 4 || ra == 6) {
    return switch ((a, b)) {
      (final bool x, final bool y) => x == y ? 0 : (x ? 1 : -1),
      (final String x, final String y) => x.compareTo(y),
      _ => 0,
    };
  }
  return null;
}

_CompareFrame _makeCompareFrame(Object? a, Object? b) {
  if (a is List && b is List) return _CompareFrame.list(a, b);
  final ma = a as Map<dynamic, dynamic>;
  final mb = b as Map<dynamic, dynamic>;
  final aKeys = ma.keys.map((k) => '$k').toList()..sort();
  final bKeys = mb.keys.map((k) => '$k').toList()..sort();
  return _CompareFrame.map(ma, mb, aKeys, bKeys);
}

/// Orders two JSON values like `JsonSortMode.byValues`: `null`, booleans,
/// numbers, strings, arrays by item, and objects by key and value.
///
/// Iterative, so deep values never recurse.
@internal
int compareJsonValues(Object? a, Object? b) {
  final top = _compareScalarOrRank(a, b);
  if (top != null) return top;
  final stack = <_CompareFrame>[_makeCompareFrame(a, b)];
  while (stack.isNotEmpty) {
    final frame = stack.last;
    if (frame.index >= frame.shared) {
      final lenDiff = frame.isMap
          ? frame.aKeys!.length.compareTo(frame.bKeys!.length)
          : frame.aList!.length.compareTo(frame.bList!.length);
      if (lenDiff != 0) return lenDiff;
      stack.removeLast();
      continue;
    }
    final i = frame.index++;
    final Object? va;
    final Object? vb;
    if (frame.isMap) {
      final ka = frame.aKeys![i];
      final kb = frame.bKeys![i];
      final byKey = ka.compareTo(kb);
      if (byKey != 0) return byKey;
      va = frame.aMap![ka];
      vb = frame.bMap![kb];
    } else {
      va = frame.aList![i];
      vb = frame.bList![i];
    }
    final diff = _compareScalarOrRank(va, vb);
    if (diff != null) {
      if (diff != 0) return diff;
    } else {
      stack.add(_makeCompareFrame(va, vb));
    }
  }
  return 0;
}
