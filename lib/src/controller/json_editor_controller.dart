import 'package:flutter/foundation.dart';

import '../widgets/json_editor_modes.dart';
import 'json_code_session.dart';
import 'json_document_controller.dart';
import 'json_table_session.dart';
import 'json_tree_session.dart';

/// Coordinates mode switching for a `JsonEditor` over one borrowed
/// [JsonDocumentController].
///
/// The controller owns the current mode and one lazy session per mode
/// ([treeSession], [codeSession], [tableSession]); it owns no document data
/// and no second history. Sessions are created on first access, survive
/// mode switches, and are disposed with this controller — the borrowed
/// document controller is *not* disposed here, so dispose the editor
/// controller before its document controller.
///
/// Switching goes through [requestMode] only: there is no writable mode
/// property. The mounted `JsonEditor` registers a transition guard while an
/// editor with a possibly-invalid draft is active; a refused request keeps
/// the current mode, field text, focus, and error untouched. Leaving Code
/// mode never applies or discards its draft.
class JsonEditorController extends ChangeNotifier {
  /// Creates an editor controller for [document] starting in
  /// [initialMode] (Tree by default).
  JsonEditorController({
    required this.document,
    JsonEditorMode initialMode = JsonEditorMode.tree,
  }) : _mode = ValueNotifier<JsonEditorMode>(initialMode) {
    document.documentListenable.addListener(_onDocumentChanged);
    _lastLoadGeneration = document.loadGeneration;
  }

  /// The borrowed document controller shared by all modes.
  final JsonDocumentController document;

  final ValueNotifier<JsonEditorMode> _mode;
  bool Function()? _transitionGuard;
  int _lastLoadGeneration = 0;

  JsonTreeSession? _treeSession;
  JsonCodeSession? _codeSession;
  JsonTableSession? _tableSession;

  /// The currently active mode.
  JsonEditorMode get mode => _mode.value;

  /// Listen to mode changes without rebuilding the whole editor host.
  ValueListenable<JsonEditorMode> get modeListenable => _mode;

  /// The tree mode session, created lazily on first access.
  JsonTreeSession get treeSession =>
      _treeSession ??= JsonTreeSession(document: document);

  /// The code mode session, created lazily on first access.
  JsonCodeSession get codeSession => _codeSession ??= JsonCodeSession();

  /// The table mode session, created lazily on first access.
  JsonTableSession get tableSession => _tableSession ??= JsonTableSession();

  /// Whether the tree session has been created.
  bool get hasTreeSession => _treeSession != null;

  /// Whether the code session has been created.
  bool get hasCodeSession => _codeSession != null;

  /// Whether the table session has been created.
  bool get hasTableSession => _tableSession != null;

  /// Whether a code draft has been created and diverges from the
  /// document (see [JsonCodeSession.isDiverged]).
  ///
  /// `false` until the code session exists, so reading this never
  /// creates the lazy session. Hosts use it for pending-draft
  /// indicators (for example `JsonModeToggle.hasPendingCodeDraft`)
  /// without reaching into the session.
  bool get hasPendingCodeDraft => _codeSession?.isDiverged ?? false;

  /// Requests a switch to [next]. Returns whether the switch happened.
  ///
  /// Requests for the current mode are harmless and return `true`. When a
  /// transition guard is registered (an invalid inline tree edit or table
  /// cell draft is active), the guard runs first; if it refuses, the mode,
  /// field text, focus, and error stay exactly as they are and `false` is
  /// returned. A valid dirty inline edit or cell is committed by the guard
  /// before the switch proceeds.
  bool requestMode(JsonEditorMode next) {
    if (next == _mode.value) return true;
    final guard = _transitionGuard;
    if (guard != null && !guard()) return false;
    _mode.value = next;
    notifyListeners();
    return true;
  }

  /// Registers (or clears, with `null`) the active editor's transition
  /// guard.
  ///
  /// Internal: the mounted `JsonEditor` registers a guard while a tree
  /// inline editor or table cell editor is mounted, and clears it on
  /// unmount or when the editor closes. Code drafts never guard: leaving
  /// Code keeps the draft in its session.
  @internal
  void setTransitionGuard(bool Function()? guard) {
    _transitionGuard = guard;
  }

  void _onDocumentChanged() {
    final generation = document.loadGeneration;
    if (generation == _lastLoadGeneration) return;
    _lastLoadGeneration = generation;
    // A fresh load is a new document identity: code drafts and table
    // targets never carry over. The tree session resets itself through its
    // binding to the document controller.
    _codeSession?.resetForNewLoad();
    _tableSession?.resetForNewLoad();
  }

  @override
  void dispose() {
    document.documentListenable.removeListener(_onDocumentChanged);
    _transitionGuard = null;
    _treeSession?.dispose();
    _codeSession?.dispose();
    _tableSession?.dispose();
    _mode.dispose();
    super.dispose();
  }
}
