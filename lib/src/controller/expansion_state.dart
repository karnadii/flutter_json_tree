import '../core/json_document.dart';
import '../core/json_node.dart';

/// Owns expansion state for a document.
///
/// Collapsed collections are tracked by id in a set, so expansion is O(1) per
/// node and independent of any presentation or search concerns.
class ExpansionState {
  /// Creates expansion state for the given document.
  ExpansionState(this._document);

  JsonDocument _document;
  final Set<JsonNodeId> _collapsed = <JsonNodeId>{};
  int _collectionCount = 0;

  /// Collapsed collection ids (internal, for visible-row computation).
  Set<JsonNodeId> get collapsedIds => _collapsed;

  /// Replaces the document and resets every collection to expanded.
  void setDocument(JsonDocument document) {
    _document = document;
    _collapsed.clear();
    _collectionCount = document.nodes.where((node) => node.isCollection).length;
  }

  /// Swaps in an edited [document] while preserving collapse state by id.
  ///
  /// Ids that no longer exist, or whose node is no longer a collection (for
  /// example after a type change), are dropped so the collapsed set never
  /// references stale rows.
  void updateDocument(JsonDocument document) {
    _document = document;
    _collapsed.removeWhere((id) {
      final node = document.nodeById(id);
      return node == null || !node.isCollection;
    });
    _collectionCount = document.nodes.where((node) => node.isCollection).length;
  }

  /// Points at a structurally identical [document] without revalidating.
  ///
  /// Only for edits proven to keep every id, collection and depth in place
  /// (a scalar value edit): the collapsed set and collection count are
  /// still valid.
  void replaceDocument(JsonDocument document) => _document = document;

  /// Whether every collection is expanded.
  bool get areAllExpanded => _collapsed.isEmpty;

  /// Whether every collection is collapsed.
  bool get areAllCollapsed => _collapsed.length == _collectionCount;

  /// Whether at least one collection is collapsed.
  bool get hasCollapsedNodes => _collapsed.isNotEmpty;

  /// Whether [node] is an expanded collection.
  bool isExpanded(JsonNode node) =>
      node.isCollection && !_collapsed.contains(node.id);

  /// Whether [node] is a collapsed collection.
  bool isCollapsed(JsonNode node) =>
      node.isCollection && _collapsed.contains(node.id);

  /// Sets the expansion state of [node]. Returns `true` when it changed.
  bool setExpanded(JsonNode node, bool expanded) {
    if (!node.isCollection || isExpanded(node) == expanded) return false;
    if (expanded) {
      _collapsed.remove(node.id);
    } else {
      _collapsed.add(node.id);
    }
    return true;
  }

  /// Toggles [node]'s expansion state.
  void toggle(JsonNode node) => setExpanded(node, !isExpanded(node));

  /// Expands every collection, optionally down to [maxDepth].
  void expandAll({int? maxDepth}) {
    _collapsed.clear();
    if (maxDepth == null) return;
    for (final node in _document.nodes) {
      if (node.isCollection && node.depth > maxDepth) {
        _collapsed.add(node.id);
      }
    }
  }

  /// Collapses every collection.
  void collapseAll() {
    _collapsed
      ..clear()
      ..addAll(
        _document.nodes
            .where((node) => node.isCollection)
            .map((node) => node.id),
      );
  }

  /// Collapses all collections at or deeper than [depth].
  void collapseToDepth(int depth) {
    final target = depth < 0 ? 0 : depth;
    for (final node in _document.nodes) {
      if (node.isCollection) setExpanded(node, node.depth < target);
    }
  }

  /// Expands or collapses [root] and all its descendant collections.
  void setSubtree(JsonNode root, bool expanded) {
    if (!root.isCollection) return;
    setExpanded(root, expanded);
    final end = root.subtreeEndIndex;
    for (var i = root.flatIndex + 1; i < end && i < _document.length; i++) {
      final node = _document.nodes[i];
      if (node.depth <= root.depth) break;
      if (node.isCollection) setExpanded(node, expanded);
    }
  }

  /// Expands every ancestor of [node]. Returns `true` when anything changed.
  bool expandAncestors(JsonNode node) {
    var changed = false;
    var parent = _document.parentOf(node);
    while (parent != null) {
      if (setExpanded(parent, true)) changed = true;
      parent = _document.parentOf(parent);
    }
    return changed;
  }

  /// Restores a previously saved set of collapsed ids.
  void restore(Map<JsonNodeId, bool> saved) {
    for (final node in _document.nodes) {
      if (node.isCollection && saved.containsKey(node.id)) {
        setExpanded(node, saved[node.id]!);
      }
    }
  }

  /// Replaces the current collapsed set from a saved set of collapsed ids,
  /// ignoring any id that is no longer a valid collection in the document.
  void restoreCollapsedIds(Set<JsonNodeId> collapsedIds) {
    _collapsed.clear();
    for (final id in collapsedIds) {
      final node = _document.nodeById(id);
      if (node != null && node.isCollection) {
        _collapsed.add(id);
      }
    }
  }

  /// Captures the current expansion state of every collection.
  Map<JsonNodeId, bool> snapshot() => {
    for (final node in _document.nodes)
      if (node.isCollection) node.id: isExpanded(node),
  };
}
