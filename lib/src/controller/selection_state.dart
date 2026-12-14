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

  JsonDocument _document = JsonDocument(const []);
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
  bool isSelected(JsonNode node) {
    if (node.isClosingBracket || _selected.isEmpty) return false;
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

  /// Selects all data nodes in [nodes].
  void selectAll(Iterable<JsonNode> nodes) {
    for (final node in nodes) {
      if (node.isClosingBracket) continue;
      set(node, true);
    }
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
      final added = set(target, true);
      return replace ? (_sameSet(before!, _selected) ? 0 : 1) : (added ? 1 : 0);
    }

    var start = -1;
    var end = -1;
    for (var i = 0; i < visibleNodes.length; i++) {
      final node = visibleNodes[i];
      if (node.id == anchor) start = i;
      if (node.id == target.id) end = i;
    }
    if (start < 0 || end < 0) {
      if (replace) {
        _selected.clear();
        _partialAncestors = null;
      }
      final added = set(target, true);
      return replace ? (_sameSet(before!, _selected) ? 0 : 1) : (added ? 1 : 0);
    }

    if (replace) {
      _selected.clear();
      _partialAncestors = null;
    }
    final from = start < end ? start : end;
    final to = start < end ? end : start;
    var changed = 0;
    for (var i = from; i <= to; i++) {
      final node = visibleNodes[i];
      if (node.isClosingBracket) continue;
      if (set(node, true)) changed++;
    }
    if (replace) return _sameSet(before!, _selected) ? 0 : 1;
    return changed;
  }

  static bool _sameSet(Set<JsonNodeId> a, Set<JsonNodeId> b) =>
      a.length == b.length && a.containsAll(b);
}
