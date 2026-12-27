import 'package:flutter/foundation.dart';

import '../core/json_decoder.dart';
import '../core/json_document.dart';
import '../widgets/json_editor_modes.dart';
import 'json_code_session.dart';
import 'json_document_controller.dart';
import 'json_editor_transition_binding.dart';
import 'json_pane_session.dart';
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
/// mode never discards its draft, and applies it only with
/// `JsonCodeOptions.autoApply`.
final class JsonEditorController extends ChangeNotifier {
  /// Creates an editor controller for [document] starting in
  /// [initialMode] (Tree by default).
  JsonEditorController({
    required this.document,
    JsonEditorMode initialMode = JsonEditorMode.tree,
  }) : _mode = ValueNotifier<JsonEditorMode>(initialMode);

  /// The borrowed document controller shared by all modes.
  final JsonDocumentController document;

  final ValueNotifier<JsonEditorMode> _mode;
  final ValueNotifier<bool> _pendingCodeDraft = ValueNotifier<bool>(false);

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
  JsonCodeSession get codeSession {
    final existing = _codeSession;
    if (existing != null) return existing;
    final session = JsonCodeSession(document: document);
    _codeSession = session;
    session.addListener(_onCodeSessionChanged);
    _pendingCodeDraft.value = session.isDiverged;
    return session;
  }

  /// The table mode session, created lazily on first access.
  JsonTableSession get tableSession =>
      _tableSession ??= JsonTableSession(document: document);

  /// The session of the current [mode], for controls that work in every mode.
  JsonPaneSession get activeSession => switch (mode) {
    JsonEditorMode.tree => treeSession,
    JsonEditorMode.code => codeSession,
    JsonEditorMode.table => tableSession,
  };

  /// Finishes what the user is still typing, in every mode, so [document]
  /// holds it. See [JsonPaneSession.commitEdits].
  ///
  /// Also returns `false` when Code still has a draft that was not applied
  /// before the user switched to another mode; [hasPendingCodeDraft] tells
  /// the two apart. Switch to Code to let the user apply or revert it.
  bool commitEdits() => activeSession.commitEdits() && !hasPendingCodeDraft;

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
  bool get hasPendingCodeDraft => _pendingCodeDraft.value;

  /// Fires when [hasPendingCodeDraft] changes (false → true on divergence,
  /// true → false on apply, revert, or a new load), never on every keystroke
  /// while the flag stays true.
  ///
  /// Subscribes to the code session only when it is created; reading this
  /// never creates the lazy code session.
  ValueListenable<bool> get pendingCodeDraftListenable => _pendingCodeDraft;

  void _onCodeSessionChanged() {
    final session = _codeSession;
    final next =
        session != null && session.isDiverged && !session.draftAppliesItself;
    if (next == _pendingCodeDraft.value) return;
    _pendingCodeDraft.value = next;
    notifyListeners();
  }

  /// Loads [source] into [document], or opens it in Code when it is not
  /// valid JSON, where the user can fix or repair it.
  ///
  /// Returns whether [source] was loaded. When it was not, [document] is
  /// empty until the user applies the text. Anything that was open before,
  /// unfinished edits included, is replaced, so call [commitEdits] first to
  /// keep it. Every view starts at the top. Valid JSON beyond the depth or size limit throws the
  /// [FormatException] of [JsonDocumentController.load].
  bool openText(String source) {
    if (source.trim().isEmpty) {
      document.setDocument(JsonDocument.empty());
      return true;
    }
    try {
      document.load(source);
      if (document.document.root case final root?) document.revealNode(root);
      return true;
    } on FormatException {
      if (isJson(source)) rethrow;
    }
    document.setDocument(JsonDocument.empty());
    codeSession.setDraft(source);
    if (_mode.value != JsonEditorMode.code) {
      // No guard: the edit it would protect belongs to the old document.
      _mode.value = JsonEditorMode.code;
      notifyListeners();
    }
    return false;
  }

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
    final guard = JsonEditorTransitionBinding.guardFor(this);
    if (guard != null && !guard()) return false;
    _mode.value = next;
    notifyListeners();
    return true;
  }

  @override
  void dispose() {
    JsonEditorTransitionBinding.releaseAll(this);
    _codeSession?.removeListener(_onCodeSessionChanged);
    _treeSession?.dispose();
    _codeSession?.dispose();
    _tableSession?.dispose();
    _mode.dispose();
    _pendingCodeDraft.dispose();
    super.dispose();
  }
}
