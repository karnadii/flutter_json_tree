import 'package:flutter/foundation.dart';

import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_schema.dart';
import 'json_tree_engine.dart';
import 'json_tree_session.dart';

/// Owns a JSON document, its edit history, and document-level schema
/// diagnostics.
///
/// This controller deliberately knows nothing about expansion, selection,
/// search, focus, or scrolling; that mutable view state lives in a
/// `JsonTreeSession` bound to this controller (see `JsonTreeSession`). One
/// document controller can back several panes at once — a standalone
/// `JsonCode` or `JsonTable`, a `JsonEditor`, or multiple widgets — while
/// each tree pane keeps an isolated session.
///
/// Create the controller once outside `build`, load data with [load] or
/// [loadAsync], and dispose it when the document is no longer needed.
/// Dispose any bound sessions and any `JsonEditorController` before
/// disposing this controller.
///
/// A fresh [load] (or [setDocument]) starts a new document identity: undo
/// history is cleared and bound sessions reset their view state. Ordinary
/// edits, undo, and redo keep the identity and preserve session state by
/// stable node id.
class JsonDocumentController extends ChangeNotifier {
  /// Creates a controller with an empty document.
  ///
  /// [validator] runs after built-in structural validation for every edit
  /// applied through this controller; [onChanged] is notified after each
  /// applied edit, undo, or redo; and [maxHistoryEntries] bounds the undo
  /// history (zero disables undo while keeping change notifications).
  JsonDocumentController({
    JsonEditValidator? validator,
    ValueChanged<JsonDocumentChange>? onChanged,
    int maxHistoryEntries = 100,
    Object? schema,
  }) : _engine = JsonTreeEngine(
         validator: validator,
         onChanged: onChanged,
         maxHistoryEntries: maxHistoryEntries,
         schema: schema,
       ) {
    _lastDocument = _engine.document;
    _engine.documentListenable.addListener(_onEngineDocumentChanged);
    _engine.addListener(_noteDocument);
  }

  final JsonTreeEngine _engine;
  final Set<JsonTreeSession> _sessions = <JsonTreeSession>{};
  JsonDocument? _lastDocument;
  int _contentRevision = 0;
  bool _disposed = false;

  /// The internal tree engine backing this controller.
  ///
  /// Internal plumbing shared with bound sessions; not part of the public
  /// API.
  @internal
  JsonTreeEngine get engine => _engine;

  /// The current parsed document.
  JsonDocument get document => _engine.document;

  /// Rebuilds when the document is replaced, edited, undone, or redone.
  Listenable get documentListenable => _engine.documentListenable;

  /// Counter incremented whenever a whole new document is installed.
  ///
  /// In-place edits, undo, and redo keep the value stable, so widgets can
  /// tell a fresh load (reset per-document state) from an edit (preserve
  /// it).
  @internal
  int get loadGeneration => _engine.loadGeneration;

  /// Monotonic counter incremented on every document change: loads, edits,
  /// undo, and redo.
  ///
  /// Mode sessions use it to distinguish a current draft or target from one
  /// whose document moved on underneath it.
  int get contentRevision => _contentRevision;

  /// Sessions currently bound to this controller.
  @internal
  Set<JsonTreeSession> get boundSessions => _sessions;

  void _noteDocument() {
    final current = _engine.document;
    if (!identical(current, _lastDocument)) {
      _lastDocument = current;
      _contentRevision++;
    }
    if (!_disposed) notifyListeners();
  }

  void _onEngineDocumentChanged() {
    _noteDocument();
    _propagateToSessions();
  }

  bool _propagatingFromSession = false;
  bool _preparingSessionEdit = false;

  void _propagateToSessions() {
    if (_sessions.isEmpty) return;
    final next = _engine.document;
    for (final session in _sessions.toList()) {
      if (session.engine.hasProvisionalInsert) {
        if (identical(next, session.engine.provisionalBaseDocument)) {
          // Metadata-only change: the canonical document has not moved, so
          // the provisional row stays visible untouched.
          continue;
        }
        // The canonical document changed underneath a pending insert (a
        // load, or an edit path that did not discard provisionals first):
        // discard it now. Discarding reverts to its base, which
        // [syncFromSession] recognizes as stale and heals from [next], so
        // no committed edit is ever overwritten.
        session.discardProvisionalInsert();
      }
      if (identical(next, session.engine.document)) {
        session.lastSyncedLoadGeneration = _engine.loadGeneration;
        session.lastSyncedDocument = next;
        if (!_propagatingFromSession) {
          // Metadata-only change (markClean/clearHistory): the document is
          // unchanged, but session listeners must still fire.
          session.engine.notifyDocumentChanged();
        }
        continue;
      }
      final reset = _engine.loadGeneration != session.lastSyncedLoadGeneration;
      session.lastSyncedLoadGeneration = _engine.loadGeneration;
      session.lastSyncedDocument = next;
      session.engine.syncDocument(
        next,
        resetView: reset,
        maxDepth: _engine.rememberedMaxDepth,
        maxNodes: _engine.rememberedMaxNodes,
      );
    }
  }

  /// Discards provisional inserts in bound sessions.
  ///
  /// Document-level edits, undo, and redo discard a session's provisional
  /// row first (matching single-engine semantics), so a provisional insert
  /// never survives underneath a committed change. [except] spares the
  /// session originating an edit: its own engine discards its provisional
  /// row as part of applying the edit.
  void _discardSessionProvisionals({JsonTreeSession? except}) {
    for (final session in _sessions.toList()) {
      if (identical(session, except)) continue;
      if (session.engine.hasProvisionalInsert) {
        session.discardProvisionalInsert();
      }
    }
  }

  /// Prepares a session-originated edit before its engine applies it.
  ///
  /// Discards other sessions' pending inserts first. When the originating
  /// session's own provisional base is no longer the current document, its
  /// insert is discarded and healed from the current document, so a later
  /// commit is rejected instead of installing a stale-based document over
  /// newer edits.
  void _prepareSessionEdit(JsonTreeSession source) {
    if (_disposed || _preparingSessionEdit) return;
    _preparingSessionEdit = true;
    try {
      _discardSessionProvisionals(except: source);
      if (source.engine.hasProvisionalInsert &&
          !identical(source.engine.provisionalBaseDocument, _engine.document)) {
        source.discardProvisionalInsert();
      }
    } finally {
      _preparingSessionEdit = false;
    }
  }

  /// Synchronizes the canonical document from a bound [session] engine.
  ///
  /// Called by sessions when their own engine installs a new document
  /// through an edit, undo, or redo. Provisional inserts are never
  /// propagated until they commit.
  ///
  /// A session reverting to its last synchronized document (discarding a
  /// provisional insert) never pushes that document back over a newer
  /// canonical one; instead the session is healed from the current
  /// document. This makes cancel/commit after an intervening edit safe
  /// even on paths that did not discard provisionals first.
  @internal
  void syncFromSession(JsonTreeSession session) {
    if (_disposed || session.engine.hasProvisionalInsert) return;
    final next = session.engine.document;
    if (identical(next, _engine.document)) {
      session.lastSyncedDocument = next;
      session.lastSyncedLoadGeneration = _engine.loadGeneration;
      return;
    }
    if (identical(next, session.lastSyncedDocument)) {
      final reset = _engine.loadGeneration != session.lastSyncedLoadGeneration;
      session.lastSyncedDocument = _engine.document;
      session.lastSyncedLoadGeneration = _engine.loadGeneration;
      session.engine.syncDocument(
        _engine.document,
        resetView: reset,
        maxDepth: _engine.rememberedMaxDepth,
        maxNodes: _engine.rememberedMaxNodes,
      );
      return;
    }
    _propagatingFromSession = true;
    try {
      _engine.syncDocument(
        next,
        resetView: false,
        maxDepth: _engine.rememberedMaxDepth,
        maxNodes: _engine.rememberedMaxNodes,
      );
    } finally {
      _propagatingFromSession = false;
    }
    session.lastSyncedDocument = next;
    session.lastSyncedLoadGeneration = _engine.loadGeneration;
    // syncDocument notified documentListenable listeners, which ran
    // _onEngineDocumentChanged and propagated to the other sessions.
  }

  /// Binds [session] so future document changes synchronize into it.
  @internal
  void attachSession(JsonTreeSession session) {
    _sessions.add(session);
    session.engine.onBeforeDocumentEdit = (_) => _prepareSessionEdit(session);
    session.lastSyncedLoadGeneration = _engine.loadGeneration;
    session.lastSyncedDocument = _engine.document;
    session.engine.syncDocument(
      _engine.document,
      resetView: true,
      maxDepth: _engine.rememberedMaxDepth,
      maxNodes: _engine.rememberedMaxNodes,
    );
  }

  /// Removes a previously bound [session] without disposing it.
  @internal
  void detachSession(JsonTreeSession session) {
    _sessions.remove(session);
    session.engine.onBeforeDocumentEdit = null;
  }

  /// The JSON Schema the current document is validated against, or `null`
  /// for no validation.
  ///
  /// Decoded JSON (`Map`/`List`/scalar) or a boolean schema. Setting it
  /// revalidates the current document and notifies listeners; diagnostics
  /// are also recomputed after every applied edit, undo, and redo while a
  /// schema is set. See [validateJsonSchema] for the supported subset.
  Object? get schema => _engine.schema;

  set schema(Object? value) {
    _engine.schema = value;
    for (final session in _sessions) {
      session.engine.schema = value;
    }
    notifyListeners();
  }

  /// Problems found by validating the current document against [schema],
  /// in document order. Empty when no schema is set.
  List<JsonSchemaDiagnostic> get diagnostics => _engine.diagnostics;

  /// Whether [diagnostics] contains at least one entry.
  bool get hasDiagnostics => _engine.hasDiagnostics;

  /// Number of error-severity diagnostics.
  int get errorCount => _engine.errorCount;

  /// Number of warning-severity diagnostics.
  int get warningCount => _engine.warningCount;

  /// Diagnostics attached to [node] (empty for clean nodes).
  List<JsonSchemaDiagnostic> diagnosticsForNode(JsonNode node) =>
      _engine.diagnosticsForNode(node);

  /// The effective schema applying to [node], or `null` when no schema is
  /// set or the path crosses a combinator. Used for editor suggestions.
  Object? schemaForNode(JsonNode node) => _engine.schemaForNode(node);

  /// Installs a pre-parsed document as a fresh load.
  ///
  /// Installing a document resets the edit history, resets bound sessions,
  /// and notifies [documentListenable].
  void setDocument(JsonDocument document) {
    _discardSessionProvisionals();
    _engine.setDocument(document);
  }

  /// Parses [data] synchronously and installs the resulting document.
  ///
  /// [maxDepth] bounds nesting and [maxNodes] bounds the emitted node count;
  /// both are forwarded to [JsonDocument.parse] (defaulting to
  /// [kMaxJsonDepth] and [kMaxJsonNodes]) and remembered as the defaults for
  /// later edits.
  void load(
    Object? data, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) {
    _engine.load(
      data,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
      parseNestedJsonStrings: parseNestedJsonStrings,
      nestedJsonStringMaxLength: nestedJsonStringMaxLength,
    );
  }

  /// Parses [data] on a background isolate (main thread on the web).
  ///
  /// A generation counter discards stale results when a newer load starts
  /// before the isolate finishes. [maxDepth] and [maxNodes] are forwarded to
  /// [JsonDocument.parse] in the same way as [load] and remembered as the
  /// defaults for later edits.
  Future<void> loadAsync(
    Object? data, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) {
    return _engine.loadAsync(
      data,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
      parseNestedJsonStrings: parseNestedJsonStrings,
      nestedJsonStringMaxLength: nestedJsonStringMaxLength,
    );
  }

  /// Validator run after built-in structural validation for every edit.
  ///
  /// A per-call validator passed to [applyEdit] runs after this one, so both
  /// must accept the edit for it to apply. The validator lives here so every
  /// commit path (tree, code text, table cells, and direct programmatic
  /// edits) follows the same rules. Setting it also updates bound sessions.
  JsonEditValidator? get validator => _engine.validator;

  set validator(JsonEditValidator? value) {
    _engine.validator = value;
    for (final session in _sessions) {
      session.engine.validator = value;
    }
  }

  /// Called after an edit is applied, undone, or redone.
  ///
  /// The callback runs once the document is fully updated, so it can read it
  /// directly. Setting it also updates bound sessions so edits made through
  /// a tree pane report through the same callback exactly once.
  // ignore: unnecessary_getters_setters
  ValueChanged<JsonDocumentChange>? get onChanged => _engine.onChanged;

  set onChanged(ValueChanged<JsonDocumentChange>? value) {
    _engine.onChanged = value;
    for (final session in _sessions) {
      session.engine.onChanged = value;
    }
  }

  /// Maximum undo entries retained (0 disables undo history).
  @internal
  int get maxHistoryEntries => _engine.historyMaxEntries;

  /// Whether there is an edit to undo.
  bool get canUndo => _engine.canUndo;

  /// Whether there is an undone edit to redo.
  bool get canRedo => _engine.canRedo;

  /// Number of undoable edits.
  int get undoCount => _engine.undoCount;

  /// Number of redoable edits.
  int get redoCount => _engine.redoCount;

  /// Whether edits were made since the last [markClean] (or document load).
  bool get isDirty => _engine.isDirty;

  /// Marks the current document as the clean baseline for [isDirty].
  ///
  /// Notifies listeners when this actually clears a dirty state. Marking
  /// clean is metadata only: it never discards a code draft or a table cell
  /// draft edited against the current document.
  void markClean() => _engine.markClean();

  /// Discards the undo/redo history and notifies when anything was
  /// discarded.
  ///
  /// Clearing history is metadata only: it never discards an in-progress
  /// draft in any mode.
  void clearHistory() => _engine.clearHistory();

  /// Applies [edit] and returns the outcome.
  ///
  /// Built-in structural validation runs first, then [validator] (this
  /// controller's) and finally the per-call [validator], if any. [maxDepth]
  /// and [maxNodes] override the limits remembered from [load] /
  /// [loadAsync].
  ///
  /// Rejected edits change nothing: no history entry, no notification, and
  /// no [onChanged] call. Applied edits record undo history, notify
  /// listeners, and synchronize bound sessions by stable node id.
  JsonEditResult applyEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) {
    _discardSessionProvisionals();
    return _engine.applyEdit(
      edit,
      validator: validator,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
    );
  }

  /// Applies [edits] in order as one atomic batch.
  ///
  /// The batch is recorded as a single undo step and [onChanged] fires once.
  /// A rejection rolls every sub-edit back, exactly like [applyEdit].
  JsonEditResult applyEdits(
    List<JsonEdit> edits, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) {
    _discardSessionProvisionals();
    return _engine.applyEdits(
      edits,
      validator: validator,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
    );
  }

  /// Validates [edit] without touching the document, history, or listeners.
  ///
  /// Runs this controller's [validator] and then the per-call [validator], if
  /// any, using the limits remembered from [load] / [loadAsync] unless
  /// [maxDepth] or [maxNodes] override them.
  JsonEditValidationResult validateEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) => _engine.validateEdit(
    edit,
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Replaces [id]'s value with [value].
  JsonEditResult setValue(
    JsonNodeId id,
    Object? value, {
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.setValue(id, value, validator: validator);
  }

  /// Renames the object property [id] to [newKey].
  JsonEditResult renameKey(
    JsonNodeId id,
    String newKey, {
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.renameKey(id, newKey, validator: validator);
  }

  /// Inserts [value] under [parentId].
  ///
  /// Object parents require `key`; array parents use `index` and append when
  /// it is `null`.
  JsonEditResult insert(
    JsonNodeId parentId,
    Object? value, {
    String? key,
    int? index,
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.insert(
      parentId,
      value,
      key: key,
      index: index,
      validator: validator,
    );
  }

  /// Removes [id] and, for collections, its whole subtree.
  JsonEditResult remove(JsonNodeId id, {JsonEditValidator? validator}) {
    _discardSessionProvisionals();
    return _engine.remove(id, validator: validator);
  }

  /// Moves [id] under [newParentId].
  ///
  /// [index] selects the destination position in array parents and [newKey]
  /// renames an object property.
  JsonEditResult move(
    JsonNodeId id,
    JsonNodeId newParentId, {
    int? index,
    String? newKey,
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.move(
      id,
      newParentId,
      index: index,
      newKey: newKey,
      validator: validator,
    );
  }

  /// Duplicates [id]'s subtree immediately after it with fresh node ids.
  JsonEditResult duplicate(
    JsonNodeId id, {
    String? newKey,
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.duplicate(id, newKey: newKey, validator: validator);
  }

  /// Changes [id]'s kind, preserving its id.
  JsonEditResult changeType(
    JsonNodeId id,
    JsonNodeKind newKind, {
    Object? initialValue,
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.changeType(
      id,
      newKind,
      initialValue: initialValue,
      validator: validator,
    );
  }

  /// Reorders the children of the collection [id] by key or by value.
  ///
  /// Recorded as a single undo step; child node ids are preserved.
  JsonEditResult sortChildren(
    JsonNodeId id, {
    JsonSortMode mode = JsonSortMode.byKeys,
    bool descending = false,
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.sortChildren(
      id,
      mode: mode,
      descending: descending,
      validator: validator,
    );
  }

  /// Replaces the whole document with the subtree at [id] as the new root.
  ///
  /// Recorded as a single undo step (undo restores the previous document).
  /// Extracting the root itself is rejected. See
  /// [JsonDocument.extractSubtree].
  JsonEditResult extractSubtree(JsonNodeId id, {JsonEditValidator? validator}) {
    _discardSessionProvisionals();
    return _engine.extractSubtree(id, validator: validator);
  }

  /// Applies [transform] to the JSON value of every canonical match of
  /// [expression] as a single undo step.
  ///
  /// See [JsonDocument.transformJsonPath]. When nothing matches, returns an
  /// applied no-op result without recording history.
  JsonEditResult transformJsonPath(
    String expression,
    Object? Function(Object? value) transform, {
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.transformJsonPath(
      expression,
      transform,
      validator: validator,
    );
  }

  /// Prunes the document to canonical matches of [expression] as a single
  /// undo step.
  ///
  /// See [JsonDocument.filterJsonPath]. When nothing matches, returns an
  /// applied no-op result without recording history.
  JsonEditResult filterJsonPath(
    String expression, {
    JsonEditValidator? validator,
  }) {
    _discardSessionProvisionals();
    return _engine.filterJsonPath(expression, validator: validator);
  }

  /// Undoes the last edit. Returns `false` when there is nothing to undo.
  bool undo() {
    _discardSessionProvisionals();
    return _engine.undo();
  }

  /// Redoes the last undone edit. Returns `false` when there is nothing to
  /// redo.
  bool redo() {
    _discardSessionProvisionals();
    return _engine.redo();
  }

  /// Converts the current document back to Dart JSON values.
  Object? toJson() => _engine.toJson();

  /// Encodes the current document as JSON, optionally pretty-printed.
  String encode({String? indent}) => _engine.encode(indent: indent);

  /// Encodes [node] as JSON, optionally pretty-printed with [indent].
  String encodeNode(JsonNode node, {String? indent}) =>
      _engine.encodeNode(node, indent: indent);

  /// Evaluates a JSONPath expression against the current document.
  List<JsonNode> queryJsonPath(String expression) =>
      _engine.queryJsonPath(expression);

  /// Returns the first JSONPath match, or `null`.
  JsonNode? queryFirstJsonPath(String expression) =>
      _engine.queryFirstJsonPath(expression);

  /// Returns the node at [path] in the current document, or `null`.
  ///
  /// See [JsonDocument.nodeAtPath] for segment semantics.
  JsonNode? nodeAtPath(Iterable<Object> path) => _engine.nodeAtPath(path);

  /// Returns the node with [id], or `null` when it no longer exists.
  JsonNode? nodeById(JsonNodeId id) => _engine.nodeById(id);

  @override
  void dispose() {
    _disposed = true;
    _engine.documentListenable.removeListener(_onEngineDocumentChanged);
    _engine.removeListener(_noteDocument);
    for (final session in _sessions.toList()) {
      session.detachFromDocument();
    }
    _sessions.clear();
    _engine.dispose();
    super.dispose();
  }
}
