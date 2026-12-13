import 'package:flutter/foundation.dart';

import '../core/json_node.dart';

/// Holds the view state of one `JsonTable` pane across unmounts and mode
/// switches: the chosen array target, grid sort, and load identity.
///
/// The target is stored both as a node id (for incremental edits, where ids
/// survive) and as typed path segments (for root replacements such as Code
/// Apply, where a typed key/index path is the only stable anchor). The
/// mounted widget revalidates both against the current document and clears
/// the target when it no longer resolves to an array of objects.
///
/// Row selection is intentionally not part of this session in the first
/// breaking release; table selection is an additive follow-up.
///
/// Create sessions once outside `build` and dispose them when the pane goes
/// away. Standalone `JsonTable` widgets create and dispose an internal
/// session when none is supplied; `JsonEditorController` keeps one lazy
/// session for its table mode.
class JsonTableSession extends ChangeNotifier {
  /// Node id of the chosen array, when known in the current document.
  JsonNodeId? targetId;

  /// Typed path segments (`String` keys and `int` indices) of the chosen
  /// array from the root, used to re-resolve the target after a root
  /// replacement.
  List<Object>? targetPath;

  /// Identity of the sort column, or `null` for document order.
  String? sortIdentity;

  /// Sort direction for [sortIdentity].
  bool sortAscending = true;

  /// Load generation the target was chosen in.
  int? targetLoadGeneration;

  /// Chooses a new array target and notifies listeners.
  void selectTarget({
    required JsonNodeId? id,
    required List<Object>? path,
    required int loadGeneration,
  }) {
    targetId = id;
    targetPath = path == null ? null : List<Object>.unmodifiable(path);
    targetLoadGeneration = loadGeneration;
    notifyListeners();
  }

  /// Updates the grid sort and notifies listeners.
  void setSort({required String? identity, required bool ascending}) {
    sortIdentity = identity;
    sortAscending = ascending;
    notifyListeners();
  }

  /// Clears the target and sort without notifying (used during build-time
  /// revalidation by the mounted widget).
  void clearTargetSilently() {
    targetId = null;
    targetPath = null;
    targetLoadGeneration = null;
  }

  /// Resets the session for a fresh document load.
  void resetForNewLoad() {
    clearTargetSilently();
    sortIdentity = null;
    sortAscending = true;
    notifyListeners();
  }
}
