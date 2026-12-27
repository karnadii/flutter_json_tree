import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/json_diff.dart';
import '../core/json_document.dart';
import '../core/json_node_marks.dart';
import 'json_document_controller.dart';

/// Compares two documents while they are edited, marks the differences in
/// every view that shows them, and steps through them.
///
/// ```dart
/// final compare = JsonCompareController(left: before, right: after);
///
/// Column(
///   children: [
///     JsonCompareBar(controller: compare),
///     Expanded(
///       child: Row(
///         children: [
///           Expanded(child: JsonTree.controlled(document: before)),
///           Expanded(child: JsonTree.controlled(document: after)),
///         ],
///       ),
///     ),
///   ],
/// );
/// ```
///
/// The views can be of any kind and editable. An edit is compared right after
/// it, or for large documents once the user pauses.
///
/// It owns [JsonDocumentController.marks] of both documents until [dispose],
/// which has to come before the documents are disposed.
final class JsonCompareController extends ChangeNotifier {
  /// Compares [left] with [right] right away and after every change.
  JsonCompareController({
    required this.left,
    required this.right,
    JsonArrayMatching arrayMatching = const JsonArrayMatching.byContent(),
    // ignore: prefer_initializing_formals
  }) : _arrayMatching = arrayMatching {
    _compare();
    left.documentListenable.addListener(_onDocumentChanged);
    right.documentListenable.addListener(_onDocumentChanged);
  }

  /// The document before. Removed nodes are marked here.
  final JsonDocumentController left;

  /// The document after. Added nodes are marked here.
  final JsonDocumentController right;

  JsonDocument? _comparedLeft;
  JsonDocument? _comparedRight;
  JsonDiff _diff = JsonDiff.none;
  int _currentIndex = -1;

  /// Where [next] goes on after the current difference went away.
  int _resumeIndex = 0;

  /// Up to here a comparison takes a few milliseconds.
  static const _maxInstantNodes = 20000;

  Timer? _timer;
  bool _scheduled = false;
  bool _disposed = false;

  /// How array items pair up. Setting it compares again.
  JsonArrayMatching get arrayMatching => _arrayMatching;
  JsonArrayMatching _arrayMatching;

  set arrayMatching(JsonArrayMatching value) {
    if (identical(value, _arrayMatching)) return;
    _arrayMatching = value;
    _comparedLeft = null;
    refresh();
  }

  /// The differences found last.
  JsonDiff get diff => _diff;

  /// Index of the difference on show in [JsonDiff.entries], or `-1`.
  int get currentIndex => _currentIndex;

  /// The difference on show, or `null`.
  JsonDiffEntry? get current =>
      _currentIndex < 0 ? null : _diff.entries[_currentIndex];

  /// Shows the next difference in both documents, starting over after the
  /// last one. Returns whether there is one.
  bool next() {
    refresh();
    return goTo(_currentIndex < 0 ? _resumeIndex : _currentIndex + 1);
  }

  /// Shows the previous difference in both documents, going on with the last
  /// one after the first. Returns whether there is one.
  bool previous() {
    refresh();
    return goTo((_currentIndex < 0 ? _resumeIndex : _currentIndex) - 1);
  }

  /// Shows the difference at [index], counting on from the other end when it
  /// is out of range. Returns whether there is one.
  bool goTo(int index) {
    refresh();
    final entries = _diff.entries;
    if (entries.isEmpty) return false;
    _currentIndex = index % entries.length;
    _resumeIndex = _currentIndex;
    _mark();
    notifyListeners();
    final entry = entries[_currentIndex];
    if (entry.leftAnchor case final node?) left.revealNode(node);
    if (entry.rightAnchor case final node?) right.revealNode(node);
    return true;
  }

  /// Compares now if a change is still waiting for it.
  void refresh() {
    if (_disposed ||
        identical(left.document, _comparedLeft) &&
            identical(right.document, _comparedRight)) {
      return;
    }
    _compare();
    notifyListeners();
  }

  void _onDocumentChanged() {
    if (left.document.length + right.document.length <= _maxInstantNodes) {
      // Together with other changes of this turn, and never inside a build.
      if (_scheduled) return;
      _scheduled = true;
      scheduleMicrotask(() {
        _scheduled = false;
        refresh();
      });
      return;
    }
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 300), refresh);
  }

  void _compare() {
    _timer?.cancel();
    _timer = null;
    final before = current;
    _comparedLeft = left.document;
    _comparedRight = right.document;
    _diff = JsonDiff.between(
      left.document,
      right.document,
      arrayMatching: _arrayMatching,
    );
    if (before != null) {
      _resumeIndex = _currentIndex;
      _currentIndex = _diff.entries.indexWhere(
        (entry) =>
            entry.left?.id == before.left?.id &&
            entry.right?.id == before.right?.id,
      );
    }
    _mark();
  }

  void _mark() {
    left.marks = JsonNodeMarks.fromDiff(
      _diff,
      isRight: false,
      currentIndex: _currentIndex,
    );
    right.marks = JsonNodeMarks.fromDiff(
      _diff,
      isRight: true,
      currentIndex: _currentIndex,
    );
  }

  /// Stops comparing and removes the marks.
  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    left.documentListenable.removeListener(_onDocumentChanged);
    right.documentListenable.removeListener(_onDocumentChanged);
    left.marks = JsonNodeMarks.none;
    right.marks = JsonNodeMarks.none;
    super.dispose();
  }
}
