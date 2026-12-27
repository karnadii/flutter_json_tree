part of 'json_code.dart';

/// How long typing pauses before `JsonCodeOptions.autoApply` applies it.
///
/// Longer for a large draft, whose check takes longer too.
Duration _autoApplyDelay(int draftLength) =>
    Duration(milliseconds: 300 + math.min(draftLength ~/ 4000, 700));

/// The part of a text that differs from another text.
class _ChangedSpan {
  const _ChangedSpan._(this.start, this.oldEnd, this.newEnd);

  factory _ChangedSpan.between(String before, String after) {
    final shorter = math.min(before.length, after.length);
    var start = 0;
    while (start < shorter &&
        before.codeUnitAt(start) == after.codeUnitAt(start)) {
      start++;
    }
    var same = 0;
    while (same < shorter - start &&
        before.codeUnitAt(before.length - 1 - same) ==
            after.codeUnitAt(after.length - 1 - same)) {
      same++;
    }
    return _ChangedSpan._(start, before.length - same, after.length - same);
  }

  final int start;
  final int oldEnd;
  final int newEnd;

  /// Where [offset] of the old text is in the new one.
  int map(int offset) => offset <= start
      ? offset
      : offset >= oldEnd
      ? offset + newEnd - oldEnd
      : math.min(offset, newEnd);

  TextSelection mapSelection(TextSelection selection) => selection.isValid
      ? selection.copyWith(
          baseOffset: map(selection.baseOffset),
          extentOffset: map(selection.extentOffset),
        )
      : const TextSelection.collapsed(offset: 0);
}

/// The text the user had for recent versions of the document, so undo and
/// redo bring back their own formatting.
class _AppliedTexts {
  static const _maxChars = 4 * 1024 * 1024;

  final _texts = LinkedHashMap<JsonDocument, TextEditingValue>.identity();
  int _chars = 0;

  void remember(JsonDocument document, TextEditingValue value) {
    _chars -= _texts.remove(document)?.text.length ?? 0;
    if (value.text.length > _maxChars) return;
    _texts[document] = value;
    _chars += value.text.length;
    while (_chars > _maxChars) {
      _chars -= _texts.remove(_texts.keys.first)!.text.length;
    }
  }

  TextEditingValue? operator [](JsonDocument document) => _texts[document];

  void clear() {
    _texts.clear();
    _chars = 0;
  }
}

/// The smallest edit that turns [document], whose value is [before], into
/// [after].
///
/// Goes down while a single entry of the same collection changed, so the
/// rest of the document keeps its nodes.
JsonEdit _smallestEdit(JsonDocument document, Object? before, Object? after) {
  var node = document.root;
  if (node == null) return JsonSetRootEdit(after);
  var from = before;
  var to = after;
  while (true) {
    final int? changed;
    if (from is List && to is List) {
      changed = _onlyChange(from, to);
    } else if (from is Map && to is Map) {
      final keys = from.keys.toList(growable: false);
      final sameKeys =
          node!.childCount == keys.length && listEquals(keys, to.keys.toList());
      changed = sameKeys
          ? _onlyChange(from.values.toList(), to.values.toList())
          : null;
    } else {
      changed = null;
    }
    if (changed == null) {
      return JsonSetValueEdit(targetId: node!.id, value: to);
    }
    node = document.childrenOf(node!).elementAt(changed);
    from = _entryAt(from, changed);
    to = _entryAt(to, changed);
  }
}

Object? _entryAt(Object? collection, int index) => collection is Map
    ? collection.values.elementAt(index)
    : (collection! as List)[index];

/// The index of the only difference, or `null` for none or more than one.
int? _onlyChange(List<Object?> before, List<Object?> after) {
  if (before.length != after.length) return null;
  int? changed;
  for (var i = 0; i < before.length; i++) {
    if (sameJsonValue(before[i], after[i])) continue;
    if (changed != null) return null;
    changed = i;
  }
  return changed;
}
