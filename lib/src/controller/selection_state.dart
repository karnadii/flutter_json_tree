import '../core/json_document.dart';
import '../core/json_node.dart';

/// Owns hierarchical multi-selection state, including a shift-range anchor.
///
/// `_selected` maintains a canonical invariant of non-overlapping selected
/// roots: no closing-bracket node is ever stored, and no node is stored alongside
/// one of its ancestors. Selecting a collection therefore selects its entire
/// subtree and absorbs any previously selected descendants, while deselecting a
/// descendant splits the enclosing selected ancestor into remaining siblings.
class SelectionState {
  /// Creates an empty selection state.
  SelectionState();

  JsonDocument _document = JsonDocument.empty();
  final Set<JsonNodeId> _selected = <JsonNodeId>{};
  Set<JsonNodeId>? _partialAncestors;
  JsonNodeId? _anchor;

  /// Canonical ids of top-level selected nodes (internal).
  Set<JsonNodeId> get selectedIds => _selected;

  /// The shift-range anchor id, if any.
  JsonNodeId? get anchor => _anchor;

  /// Whether at least one node is selected.
  bool get hasSelection => _selected.isNotEmpty;

  /// Number of canonical top-level selected nodes.
  int get count => _selected.length;

  /// Associates this selection state with [document] and clears prior picks.
  void setDocument(JsonDocument document) {
    _document = document;
    clear();
  }

  /// Swaps in an edited [document] while preserving the selection by id.
  ///
  /// Removed nodes and closing brackets are pruned, the non-overlapping
  /// invariant is restored (a moved node may now sit inside a selected
  /// ancestor), and the shift anchor is dropped when its row is gone.
  void updateDocument(JsonDocument document) {
    _document = document;
    _selected.removeWhere((id) {
      final node = document.nodeById(id);
      return node == null || node.isClosingBracket;
    });
    _removeDescendantsOfSelected();
    final anchor = _anchor;
    if (anchor != null) {
      final node = document.nodeById(anchor);
      if (node == null || node.isClosingBracket) _anchor = null;
    }
    _partialAncestors = null;
  }

  /// Points at a structurally identical [document] without pruning.
  ///
  /// Only for edits proven to keep every id and parent in place (a scalar
  /// value edit), where no selected row can disappear or move.
  void replaceDocument(JsonDocument document) => _document = document;

  /// Drops selected ids that lie inside another selected node.
  ///
  /// Multiple selected ids can only overlap after a structural edit moved one
  /// of them under the other, so this keeps the canonical roots invariant
  /// maintained by [set].
  void _removeDescendantsOfSelected() {
    if (_selected.length < 2) return;
    final redundant = <JsonNodeId>[];
    for (final id in _selected) {
      final node = _document.nodeById(id);
      if (node == null) continue;
      var parent = _document.parentOf(node);
      while (parent != null) {
        if (_selected.contains(parent.id)) {
          redundant.add(id);
          break;
        }
        parent = _document.parentOf(parent);
      }
    }
    if (redundant.isNotEmpty) _selected.removeAll(redundant);
  }

  /// Whether [node] is selected (either directly or via a selected ancestor).
  ///
  /// A chunk row is when its whole slice is.
  bool isSelected(JsonNode node) {
    if (node.isClosingBracket || _selected.isEmpty) return false;
    if (node.isRangeChunk) return _childrenIn(node).every(isSelected);
    JsonNode? current = node;
    while (current != null) {
      if (_selected.contains(current.id)) return true;
      current = _document.parentOf(current);
    }
    return false;
  }

  /// Whether [node]'s rendered row should appear selected, including a
  /// closing-bracket row whose opening collection is selected.
  bool isVisuallySelected(JsonNode node) {
    if (!node.isClosingBracket) return isSelected(node);
    final parent = node.parentId == null
        ? null
        : _document.nodeById(node.parentId!);
    return parent != null && isSelected(parent);
  }

  /// Whether [node] is an unselected collection that has at least one selected
  /// descendant.
  bool isPartiallySelected(JsonNode node) {
    if (!node.isCollection || _selected.isEmpty || isSelected(node)) {
      return false;
    }
    final ancestors = _partialAncestors ??= _buildPartialAncestors();
    return ancestors.contains(node.id);
  }

  Set<JsonNodeId> _buildPartialAncestors() {
    final ancestors = <JsonNodeId>{};
    for (final id in _selected) {
      var current = _document.nodeById(id);
      while (current != null) {
        final parent = _document.parentOf(current);
        if (parent == null || !ancestors.add(parent.id)) break;
        current = parent;
      }
    }
    return ancestors;
  }

  /// Toggles [node]'s selection. Closing brackets cannot be selected.
  bool toggle(JsonNode node) {
    if (node.isClosingBracket) return false;
    return set(node, !isSelected(node));
  }

  /// Sets [node]'s selection explicitly.
  bool set(JsonNode node, bool selected) {
    if (node.isClosingBracket) return false;
    if (selected) {
      if (isSelected(node)) return false;
      _partialAncestors = null;
      if (node.isCollection && node.subtreeEndIndex > node.flatIndex) {
        final start = node.flatIndex;
        final end = node.subtreeEndIndex;
        _selected.removeWhere((id) {
          final index = _document.nodeById(id)?.flatIndex;
          return index != null && index > start && index < end;
        });
      }
      return _selected.add(node.id);
    }

    if (_selected.remove(node.id)) {
      _partialAncestors = null;
      return true;
    }

    final path = <JsonNode>[node];
    JsonNode? current = _document.parentOf(node);
    JsonNode? selectedAncestor;
    while (current != null) {
      path.add(current);
      if (_selected.contains(current.id)) {
        selectedAncestor = current;
        break;
      }
      current = _document.parentOf(current);
    }

    if (selectedAncestor != null) {
      _partialAncestors = null;
      _selected.remove(selectedAncestor.id);
      for (var i = path.length - 1; i >= 1; i--) {
        final parent = path[i];
        final excluded = path[i - 1];
        for (final child in _document.childrenOf(parent)) {
          if (!child.isClosingBracket && child.id != excluded.id) {
            _selected.add(child.id);
          }
        }
      }
      return true;
    }

    if (node.isCollection && node.subtreeEndIndex > node.flatIndex) {
      final start = node.flatIndex;
      final end = node.subtreeEndIndex;
      final before = _selected.length;
      _selected.removeWhere((id) {
        final index = _document.nodeById(id)?.flatIndex;
        return index != null && index > start && index < end;
      });
      if (_selected.length != before) {
        _partialAncestors = null;
        return true;
      }
      return false;
    }

    return false;
  }

  /// Removes every selected node and the shift-range anchor.
  void clear() {
    _selected.clear();
    _partialAncestors = null;
    _anchor = null;
  }

  /// Selects all data nodes in the visible or document rows [nodes].
  void selectAll(Iterable<JsonNode> nodes) {
    var coveredUntil = -1;
    final bulk = _selected.isEmpty;
    for (final node in _dataRows(nodes)) {
      if (node.flatIndex <= coveredUntil) continue;
      if (bulk) {
        _selected.add(node.id);
      } else {
        set(node, true);
      }
      if (node.isCollection && node.subtreeEndIndex > node.flatIndex) {
        coveredUntil = node.subtreeEndIndex;
      }
    }
    if (bulk && _selected.isNotEmpty) _partialAncestors = null;
  }

  /// [rows] without closing brackets, and with the children of a collapsed
  /// chunk row in its place. The children of an expanded one are rows already.
  Iterable<JsonNode> _dataRows(Iterable<JsonNode> rows) sync* {
    JsonNode? chunk;
    for (final row in rows) {
      if (chunk != null && row.flatIndex != chunk.flatIndex) {
        yield* _childrenIn(chunk);
      }
      chunk = row.isRangeChunk ? row : null;
      if (chunk == null && !row.isClosingBracket) yield row;
    }
    if (chunk != null) yield* _childrenIn(chunk);
  }

  /// The children that the chunk row [chunk] stands for.
  Iterable<JsonNode> _childrenIn(JsonNode chunk) sync* {
    final nodes = _document.nodes;
    var index = chunk.flatIndex;
    for (var i = 0; i < chunk.childCount && index < nodes.length; i++) {
      final child = nodes[index];
      yield child;
      index = child.isCollection && child.subtreeEndIndex > index
          ? child.subtreeEndIndex + 1
          : index + 1;
    }
  }

  bool _setRow(JsonNode row) {
    if (!row.isRangeChunk) return set(row, true);
    var added = false;
    for (final child in _childrenIn(row)) {
      if (set(child, true)) added = true;
    }
    return added;
  }

  /// Records [node] as the anchor for a subsequent shift-range selection.
  void setAnchor(JsonNode? node) => _anchor = node?.id;

  /// Selects the inclusive visible range from the anchor to [target].
  ///
  /// When [replace] is `true` (standard `Shift+click` / `Shift+arrow`),
  /// existing selections outside the range are replaced cleanly by the new
  /// range. When [replace] is `false` (`Ctrl/Cmd+Shift+click`), the range is
  /// added to the existing selection. Closing-bracket rows are skipped.
  /// Returns a non-zero count when the selected set changed; with no anchor,
  /// [target] alone becomes both selected and the anchor.
  int selectRangeTo(
    JsonNode target,
    List<JsonNode> visibleNodes, {
    bool replace = false,
    int? anchorIndex,
    int? targetIndex,
  }) {
    if (target.isClosingBracket) return 0;
    final before = replace ? Set<JsonNodeId>.of(_selected) : null;
    final anchor = _anchor;
    if (anchor == null) {
      if (replace) {
        _selected.clear();
        _partialAncestors = null;
      }
      setAnchor(target);
      final added = _setRow(target);
      return replace ? (_sameSet(before!, _selected) ? 0 : 1) : (added ? 1 : 0);
    }

    var start =
        (anchorIndex != null &&
            anchorIndex >= 0 &&
            anchorIndex < visibleNodes.length &&
            visibleNodes[anchorIndex].id == anchor)
        ? anchorIndex
        : -1;
    var end =
        (targetIndex != null &&
            targetIndex >= 0 &&
            targetIndex < visibleNodes.length &&
            visibleNodes[targetIndex].id == target.id)
        ? targetIndex
        : -1;
    if (start < 0 || end < 0) {
      for (var i = 0; i < visibleNodes.length; i++) {
        final node = visibleNodes[i];
        if (node.id == anchor) start = i;
        if (node.id == target.id) end = i;
        if (start >= 0 && end >= 0) break;
      }
    }
    if (start < 0 || end < 0) {
      if (replace) {
        _selected.clear();
        _partialAncestors = null;
      }
      final added = _setRow(target);
      return replace ? (_sameSet(before!, _selected) ? 0 : 1) : (added ? 1 : 0);
    }

    if (replace) {
      _selected.clear();
      _partialAncestors = null;
    }
    final from = start < end ? start : end;
    final to = start < end ? end : start;

    final candidateRoots = <JsonNode>[];
    final collectionIntervals = <({int start, int end})>[];
    var coveredUntil = -1;
    for (final node in _dataRows(visibleNodes.getRange(from, to + 1))) {
      if (node.flatIndex <= coveredUntil) continue;
      candidateRoots.add(node);
      if (node.isCollection && node.subtreeEndIndex > node.flatIndex) {
        coveredUntil = node.subtreeEndIndex;
        collectionIntervals.add((
          start: node.flatIndex,
          end: node.subtreeEndIndex,
        ));
      }
    }

    if (candidateRoots.isEmpty) {
      return replace ? (_sameSet(before!, _selected) ? 0 : 1) : 0;
    }

    if (_selected.isEmpty) {
      for (final root in candidateRoots) {
        _selected.add(root.id);
      }
      _partialAncestors = null;
      return replace
          ? (_sameSet(before!, _selected) ? 0 : 1)
          : candidateRoots.length;
    }

    // Remove existing selections inside any newly selected collections in one pass.
    if (collectionIntervals.isNotEmpty) {
      _selected.removeWhere((id) {
        final index = _document.nodeById(id)?.flatIndex;
        return index != null && _strictlyInsideAny(collectionIntervals, index);
      });
    }
    var changed = 0;
    for (final root in candidateRoots) {
      if (!isSelected(root) && _selected.add(root.id)) {
        changed++;
      }
    }
    if (changed > 0 || collectionIntervals.isNotEmpty) {
      _partialAncestors = null;
    }
    if (replace) return _sameSet(before!, _selected) ? 0 : 1;
    return changed;
  }

  static bool _strictlyInsideAny(
    List<({int start, int end})> intervals,
    int flatIndex,
  ) {
    var lo = 0;
    var hi = intervals.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (intervals[mid].start < flatIndex) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo == 0) return false;
    final candidate = intervals[lo - 1];
    return flatIndex > candidate.start && flatIndex < candidate.end;
  }

  static bool _sameSet(Set<JsonNodeId> a, Set<JsonNodeId> b) =>
      a.length == b.length && a.containsAll(b);
}
