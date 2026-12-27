import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_duplicate_key.dart';
import '../core/json_edit.dart';
import '../core/json_edit_history.dart';
import '../core/json_edit_validation.dart';
import '../core/json_equality.dart';
import '../core/json_node.dart';
import '../core/json_node_marks.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_schema.dart';
import '../core/json_transform.dart';

/// The single owner of document state behind `JsonDocumentController`.
///
/// The core owns the current [JsonDocument], load identity, the one undo
/// [JsonEditHistory], the controller validator and `onChanged` callback,
/// remembered parse limits, and schema diagnostics (computed once per
/// document change, only while a schema is set). It knows nothing about
/// expansion, visible rows, selection, search, reveal, chunking, or any
/// other presentation state — tree panes layer that view state on top
/// through their own session engines.
///
/// Every document mutation goes through the core. Before an edit, undo,
/// redo, or load is applied, registered provisional-insert discarders run
/// so no session preview survives underneath a committed change; a
/// committing session can exempt itself (see `applyEdit`'s
/// `provisionalExcept`).
///
/// Internal plumbing; not part of the public API.
@internal
class JsonDocumentCore extends ChangeNotifier {
  /// Creates a core with an empty document.
  ///
  /// [validator] runs after built-in structural validation for every edit;
  /// [onChanged] is notified after each applied edit, undo, or redo; and
  /// [maxHistoryEntries] bounds the undo history (zero disables undo while
  /// keeping change notifications).
  JsonDocumentCore({
    JsonEditValidator? validator,
    ValueChanged<JsonDocumentChange>? onChanged,
    int maxHistoryEntries = 100,
    Object? schema,
  }) : _schema = schema, // ignore: prefer_initializing_formals
       // ignore: prefer_initializing_formals
       _validator = validator,
       // ignore: prefer_initializing_formals
       _onChanged = onChanged,
       _history = JsonEditHistory(maxEntries: maxHistoryEntries);

  JsonDocument _document = JsonDocument.empty();
  final JsonEditHistory _history;
  JsonEditValidator? _validator;
  ValueChanged<JsonDocumentChange>? _onChanged;
  int _loadGeneration = 0;
  List<JsonDuplicateKey> _duplicateKeyWarning = const [];
  int _loadRequestGeneration = 0;
  int _contentRevision = 0;
  int _nextNodeId = 0;
  int _maxDepth = kMaxJsonDepth;
  int _maxNodes = kMaxJsonNodes;

  Object? _schema;
  List<JsonSchemaDiagnostic> _diagnostics = const [];
  Map<JsonNodeId, List<JsonSchemaDiagnostic>> _diagnosticsByNode = const {};
  int _errorCount = 0;
  int _warningCount = 0;
  int _schemaValidationCount = 0;

  final ValueNotifier<int> _documentVersion = ValueNotifier<int>(0);
  final ValueNotifier<int> _metadataVersion = ValueNotifier<int>(0);

  /// The change currently being broadcast on [documentListenable].
  ///
  /// Set only for the synchronous document notification, so bound sessions
  /// can cheaply classify an edit before it is cleared. It is never part of
  /// the public notification order: the external `onChanged` callback runs
  /// after it is cleared and still sees the fully updated core.
  JsonDocumentChange? _pendingChangeHint;

  /// Change metadata for the document notification in progress, or `null`.
  @internal
  JsonDocumentChange? get pendingChangeHint => _pendingChangeHint;

  /// Provisional-insert discarders keyed by an owner token (the session
  /// engine registering itself). Run before every document mutation.
  final Map<Object, VoidCallback> _provisionalDiscarders =
      <Object, VoidCallback>{};

  /// The current parsed document.
  JsonDocument get document => _document;

  /// Rebuilds when the document is replaced, edited, undone, or redone.
  ///
  /// Metadata-only changes (markClean, clearHistory, schema) do not fire
  /// this listenable; see [metadataListenable].
  Listenable get documentListenable => _documentVersion;

  /// Rebuilds when metadata-only state changes: dirty/history state and
  /// the schema (and therefore diagnostics).
  @internal
  Listenable get metadataListenable => _metadataVersion;

  /// Counter incremented whenever a whole new document is installed.
  ///
  /// In-place edits, undo, and redo keep the value stable, so listeners can
  /// tell a fresh load (reset per-document state) from an edit (preserve
  /// it).
  @internal
  int get loadGeneration => _loadGeneration;

  /// Repeated source keys of the loaded document that the user has not
  /// dismissed yet.
  ///
  /// Shared by every pane, so switching views neither repeats nor loses the
  /// warning. Edits keep it: the dropped values are missing until reloading.
  @internal
  List<JsonDuplicateKey> get duplicateKeyWarning => _duplicateKeyWarning;

  /// Clears [duplicateKeyWarning].
  @internal
  void dismissDuplicateKeyWarning() {
    if (_duplicateKeyWarning.isEmpty) return;
    _duplicateKeyWarning = const [];
    _metadataVersion.value++;
    notifyListeners();
  }

  /// Monotonic counter incremented on every document change: loads, edits,
  /// undo, and redo.
  @internal
  int get contentRevision => _contentRevision;

  /// Next fresh node id, monotonic across undo/redo and provisional
  /// previews so ids are never reused.
  @internal
  int get nextNodeId => _nextNodeId;

  /// Reserves node ids below [nextId] so later edits never reuse them.
  ///
  /// Used when a session previews a provisional insert: the preview's ids
  /// stay reserved even if the preview is discarded.
  @internal
  void reserveNextId(int nextId) {
    if (nextId > _nextNodeId) _nextNodeId = nextId;
  }

  /// Limits remembered from the last load, used as edit defaults.
  @internal
  int get rememberedMaxDepth => _maxDepth;

  /// Limits remembered from the last load, used as edit defaults.
  @internal
  int get rememberedMaxNodes => _maxNodes;

  /// How many times schema diagnostics were recomputed.
  ///
  /// Lets tests prove diagnostics are computed once per document change in
  /// the core, never once per bound session.
  @internal
  int get schemaValidationCount => _schemaValidationCount;

  /// Registers [discard] to run before the next document mutation.
  ///
  /// [token] identifies the owner so a mutation can exempt it (a session
  /// committing its own provisional insert) and so it can unregister on
  /// detach.
  @internal
  void registerProvisionalDiscarder(Object token, VoidCallback discard) {
    _provisionalDiscarders[token] = discard;
  }

  /// Removes a previously registered provisional discarder.
  @internal
  void unregisterProvisionalDiscarder(Object token) {
    _provisionalDiscarders.remove(token);
  }

  void _discardProvisionals({Object? except}) {
    if (_provisionalDiscarders.isEmpty) return;
    for (final entry in _provisionalDiscarders.entries.toList()) {
      if (identical(entry.key, except)) continue;
      entry.value();
    }
  }

  /// The JSON Schema the current document is validated against, or `null`
  /// for no validation.
  Object? get schema => _schema;

  set schema(Object? value) {
    if (identical(value, _schema)) return;
    _schema = value;
    _revalidateSchema();
    _metadataVersion.value++;
    notifyListeners();
  }

  /// Replaces [_schema] without revalidating immediately, for callers about to
  /// install a fresh document load that will run validation once.
  @internal
  void setSchemaWithoutRevalidate(Object? value) {
    _schema = value;
  }

  JsonNodeMarks _marks = JsonNodeMarks.none;
  JsonMarkIndex? _markIndex;

  /// Nodes every view points out.
  JsonNodeMarks get marks => _marks;

  set marks(JsonNodeMarks value) {
    if (identical(value, _marks) || value.isEmpty && _marks.isEmpty) return;
    _marks = value;
    _metadataVersion.value++;
    notifyListeners();
  }

  /// [marks] resolved against the current document.
  JsonMarkIndex get markIndex {
    final cached = _markIndex;
    if (cached != null &&
        identical(cached.document, _document) &&
        identical(cached.marks, _marks)) {
      return cached;
    }
    return _markIndex = JsonMarkIndex(_document, _marks);
  }

  final ValueNotifier<int> _revealVersion = ValueNotifier<int>(0);
  JsonNode? _revealTarget;

  /// Fires for every [revealNode].
  Listenable get revealListenable => _revealVersion;

  /// The node of the last [revealNode], if it still exists.
  JsonNode? get revealTarget => switch (_revealTarget) {
    final node? => _document.nodeById(node.id),
    null => null,
  };

  /// Asks every mounted view to show [node].
  void revealNode(JsonNode node) {
    if (_document.nodeById(node.id) == null) return;
    _revealTarget = node;
    _revealVersion.value++;
  }

  /// Problems found by validating the current document against [schema],
  /// in document order. Empty when no schema is set.
  List<JsonSchemaDiagnostic> get diagnostics => _diagnostics;

  /// Whether [diagnostics] contains at least one entry.
  bool get hasDiagnostics => _diagnostics.isNotEmpty;

  /// Number of error-severity diagnostics.
  int get errorCount => _errorCount;

  /// Number of warning-severity diagnostics.
  int get warningCount => _warningCount;

  /// Diagnostics attached to [node] (empty for clean nodes).
  List<JsonSchemaDiagnostic> diagnosticsForNode(JsonNode node) =>
      _diagnosticsByNode[node.id] ?? const <JsonSchemaDiagnostic>[];

  /// The effective schema applying to [node], or `null` when no schema is
  /// set or the path crosses a combinator. Used for editor suggestions.
  Object? schemaForNode(JsonNode node) =>
      _schema == null ? null : resolveSchemaForNode(_document, node, _schema);

  void _revalidateSchema() {
    final schema = _schema;
    if (schema == null) {
      _diagnostics = const [];
      _diagnosticsByNode = const {};
      _errorCount = 0;
      _warningCount = 0;
      return;
    }
    _schemaValidationCount++;
    final validated = validateJsonSchema(_document, schema);
    _diagnostics = List<JsonSchemaDiagnostic>.unmodifiable(validated);
    final byNode = <JsonNodeId, List<JsonSchemaDiagnostic>>{};
    var errors = 0;
    var warnings = 0;
    for (final diagnostic in _diagnostics) {
      if (diagnostic.severity == JsonSchemaDiagnosticSeverity.error) {
        errors++;
      } else {
        warnings++;
      }
      final nodeId = diagnostic.nodeId;
      if (nodeId != null) {
        (byNode[nodeId] ??= []).add(diagnostic);
      }
    }
    if (byNode.isEmpty) {
      _diagnosticsByNode = const {};
    } else {
      _diagnosticsByNode = <JsonNodeId, List<JsonSchemaDiagnostic>>{
        for (final entry in byNode.entries)
          entry.key: List<JsonSchemaDiagnostic>.unmodifiable(entry.value),
      };
    }
    _errorCount = errors;
    _warningCount = warnings;
  }

  /// Validator run after built-in structural validation for every edit.
  // ignore: unnecessary_getters_setters
  JsonEditValidator? get validator => _validator;

  set validator(JsonEditValidator? value) => _validator = value;

  /// Called after an edit is applied, undone, or redone.
  // ignore: unnecessary_getters_setters
  ValueChanged<JsonDocumentChange>? get onChanged => _onChanged;

  set onChanged(ValueChanged<JsonDocumentChange>? value) => _onChanged = value;

  /// Maximum undo entries retained (0 disables undo history).
  @internal
  int get maxHistoryEntries => _history.maxEntries;

  /// Whether there is an edit to undo.
  bool get canUndo => _history.canUndo;

  /// Next history entry that undo would restore, or `null`.
  @internal
  JsonEditHistoryEntry? get peekUndo => _history.peekUndo;

  /// Next history entry that redo would restore, or `null`.
  @internal
  JsonEditHistoryEntry? get peekRedo => _history.peekRedo;

  /// Whether there is an undone edit to redo.
  bool get canRedo => _history.canRedo;

  /// Number of undoable edits.
  int get undoCount => _history.undoCount;

  /// Number of redoable edits.
  int get redoCount => _history.redoCount;

  /// Whether edits were made since the last [markClean] (or document load).
  bool get isDirty => _history.isDirty;

  /// Marks the current document as the clean baseline for [isDirty].
  ///
  /// Metadata only: notifies [metadataListenable] listeners when this
  /// actually clears a dirty state, never [documentListenable].
  void markClean() {
    if (!_history.isDirty) return;
    _history.markClean();
    _metadataVersion.value++;
    notifyListeners();
  }

  /// Discards the undo/redo history and notifies when anything was
  /// discarded.
  ///
  /// Metadata only: notifies [metadataListenable] listeners, never
  /// [documentListenable].
  void clearHistory() {
    if (!_history.canUndo && !_history.canRedo && !_history.isDirty) return;
    _history.clear();
    _metadataVersion.value++;
    notifyListeners();
  }

  /// Installs a pre-parsed document as a fresh load.
  ///
  /// Installing a document resets the edit history, discards session
  /// provisional inserts, and notifies [documentListenable].
  void setDocument(JsonDocument document) {
    _discardProvisionals();
    _installFreshLoad(document);
  }

  /// Installs an empty document as a fresh load, remembering the limits and
  /// nested-string behavior for the value it gets later.
  void loadEmpty({
    required int maxDepth,
    required int maxNodes,
    required bool parseNestedJsonStrings,
    required int nestedJsonStringMaxLength,
  }) {
    _maxDepth = maxDepth;
    _maxNodes = maxNodes;
    setDocument(
      JsonDocument.fromNodes(
        const [],
        parseNestedJsonStrings: parseNestedJsonStrings,
        nestedJsonStringMaxLength: nestedJsonStringMaxLength,
      ),
    );
  }

  void _installFreshLoad(JsonDocument document) {
    _loadGeneration++;
    // Installing a document supersedes any still-running async load.
    _loadRequestGeneration++;
    _history.clear();
    _document = document;
    // Node ids start over, so old marks would land on other nodes.
    _marks = JsonNodeMarks.none;
    _duplicateKeyWarning = document.duplicateKeys;
    _nextNodeId = document.nextId;
    _revalidateSchema();
    _contentRevision++;
    _documentVersion.value++;
    notifyListeners();
  }

  /// Parses encoded JSON [source] synchronously and installs the document.
  ///
  /// [maxDepth] bounds nesting and [maxNodes] bounds the emitted node
  /// count; both are remembered as the defaults for later edits. A parse
  /// failure changes nothing: the current document, generation, and any
  /// provisional insert all stay as they were.
  ///
  /// With [keepSame], source that parses to exactly the current document also
  /// changes nothing, so history and view state survive a host echoing an
  /// edited document back.
  void load(
    String source, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    bool keepSame = false,
  }) => _installParsed(
    JsonDocument.parse(
      source,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
      parseNestedJsonStrings: parseNestedJsonStrings,
      nestedJsonStringMaxLength: nestedJsonStringMaxLength,
    ),
    maxDepth,
    maxNodes,
    keepSame: keepSame,
  );

  /// Wraps an already decoded [value] synchronously and installs the document.
  ///
  /// A [String] value is data, not JSON text; use [load] for encoded source.
  void loadValue(
    Object? value, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    bool keepSame = false,
  }) => _installParsed(
    JsonDocument.fromValue(
      value,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
      parseNestedJsonStrings: parseNestedJsonStrings,
      nestedJsonStringMaxLength: nestedJsonStringMaxLength,
    ),
    maxDepth,
    maxNodes,
    keepSame: keepSame,
  );

  void _installParsed(
    JsonDocument document,
    int maxDepth,
    int maxNodes, {
    required bool keepSame,
  }) {
    _maxDepth = maxDepth;
    _maxNodes = maxNodes;
    if (keepSame && sameJsonDocument(document, _document)) return;
    _discardProvisionals();
    _installFreshLoad(document);
  }

  /// Parses encoded JSON [source] on a background isolate (main thread on the
  /// web).
  ///
  /// A generation counter discards stale results when a newer load starts
  /// before the isolate finishes: neither a superseded nor a failed async
  /// load bumps the load generation or touches the current document.
  Future<void> loadAsync(
    String source, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    bool keepSame = false,
  }) => _loadAsync(
    source,
    isSource: true,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
    keepSame: keepSame,
  );

  /// Wraps an already decoded [value] on a background isolate (main thread on
  /// the web).
  ///
  /// A [String] value is data, not JSON text; use [loadAsync] for encoded
  /// source. Stale-result handling matches [loadAsync].
  Future<void> loadValueAsync(
    Object? value, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    bool keepSame = false,
  }) => _loadAsync(
    value,
    isSource: false,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
    keepSame: keepSame,
  );

  Future<void> _loadAsync(
    Object? data, {
    required bool isSource,
    required int maxDepth,
    required int maxNodes,
    required bool parseNestedJsonStrings,
    required int nestedJsonStringMaxLength,
    required bool keepSame,
  }) async {
    final generation = ++_loadRequestGeneration;
    final JsonDocument document;
    if (kIsWeb) {
      document = _parseLoadRequest(
        _LoadRequest(
          data,
          isSource,
          maxDepth,
          maxNodes,
          parseNestedJsonStrings,
          nestedJsonStringMaxLength,
        ),
      );
    } else {
      document = await compute(
        _parseForIsolate,
        _LoadRequest(
          data,
          isSource,
          maxDepth,
          maxNodes,
          parseNestedJsonStrings,
          nestedJsonStringMaxLength,
        ),
      );
    }
    if (generation != _loadRequestGeneration) return;
    _installParsed(document, maxDepth, maxNodes, keepSame: keepSame);
  }

  /// Runs this core's validator before the per-call [override].
  @internal
  JsonEditValidator? combinedValidatorFor(JsonEditValidator? override) {
    final primary = _validator;
    if (primary == null) return override;
    if (override == null || identical(override, primary)) return primary;
    return (document, edit) {
      final first = primary(document, edit);
      if (!first.isValid) return first;
      return override(document, edit);
    };
  }

  /// Applies [edit] and returns the outcome.
  ///
  /// Built-in structural validation runs first, then [validator] (this
  /// core's) and finally the per-call [validator], if any. [maxDepth] and
  /// [maxNodes] override the limits remembered from [load] / [loadAsync].
  ///
  /// Registered provisional inserts are discarded first, except
  /// [provisionalExcept] (a session committing its own insert). Rejected
  /// edits change nothing further: no history entry, no notification, and
  /// no [onChanged] call. Applied edits record undo history, install the
  /// new document, notify listeners, and finally call [onChanged].
  @internal
  JsonEditResult applyEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
    Object? provisionalExcept,
    int? minNextId,
  }) {
    _discardProvisionals(except: provisionalExcept);
    final previous = _document;
    final result = previous.applyEditWithMinNextId(
      edit,
      minNextId: minNextId ?? _nextNodeId,
      validator: combinedValidatorFor(validator),
      maxDepth: maxDepth ?? _maxDepth,
      maxNodes: maxNodes ?? _maxNodes,
    );
    if (!result.applied) return result;
    _nextNodeId = math.max(_nextNodeId, result.document.nextId);
    _history.record(
      previous: previous,
      edit: edit,
      affectedNodeId: result.affectedNodeId,
    );
    _installEdited(
      previous: previous,
      next: result.document,
      edit: edit,
      source: JsonChangeSource.edit,
      affectedNodeId: result.affectedNodeId,
    );
    return result;
  }

  /// Applies [edits] in order as one atomic batch.
  ///
  /// The batch is recorded as a single undo step and [onChanged] fires
  /// once. A rejection rolls every sub-edit back, exactly like [applyEdit].
  @internal
  JsonEditResult applyEdits(
    List<JsonEdit> edits, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
    Object? provisionalExcept,
    int? minNextId,
  }) => applyEdit(
    JsonBatchEdit(edits),
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    provisionalExcept: provisionalExcept,
    minNextId: minNextId,
  );

  /// Validates [edit] without touching the document, history, or listeners.
  @internal
  JsonEditValidationResult validateEdit(
    JsonEdit edit, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) => _document.validateEdit(
    edit,
    validator: combinedValidatorFor(validator),
    maxDepth: maxDepth ?? _maxDepth,
    maxNodes: maxNodes ?? _maxNodes,
  );

  /// Replaces [id]'s value with [value].
  @internal
  JsonEditResult setValue(
    JsonNodeId id,
    Object? value, {
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonSetValueEdit(targetId: id, value: value),
    validator: validator,
  );

  /// Renames the object property [id] to [newKey].
  @internal
  JsonEditResult renameKey(
    JsonNodeId id,
    String newKey, {
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonRenameKeyEdit(targetId: id, newKey: newKey),
    validator: validator,
  );

  /// Inserts [value] under [parentId].
  ///
  /// Object parents require `key`; array parents use `index` and append
  /// when it is `null`.
  @internal
  JsonEditResult insert(
    JsonNodeId parentId,
    Object? value, {
    String? key,
    int? index,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonInsertEdit(parentId: parentId, value: value, key: key, index: index),
    validator: validator,
  );

  /// Removes [id] and, for collections, its whole subtree.
  @internal
  JsonEditResult remove(JsonNodeId id, {JsonEditValidator? validator}) =>
      applyEdit(JsonRemoveEdit(targetId: id), validator: validator);

  /// Moves [id] under [newParentId].
  ///
  /// [index] selects the position in the new parent, without the node, and
  /// [newKey] renames an object property.
  @internal
  JsonEditResult move(
    JsonNodeId id,
    JsonNodeId newParentId, {
    int? index,
    String? newKey,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonMoveEdit(
      targetId: id,
      newParentId: newParentId,
      index: index,
      newKey: newKey,
    ),
    validator: validator,
  );

  /// Duplicates [id]'s subtree immediately after it with fresh node ids.
  @internal
  JsonEditResult duplicate(
    JsonNodeId id, {
    String? newKey,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonDuplicateEdit(targetId: id, newKey: newKey),
    validator: validator,
  );

  /// Changes [id]'s kind, preserving its id.
  @internal
  JsonEditResult changeType(
    JsonNodeId id,
    JsonNodeKind newKind, {
    Object? initialValue,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonChangeTypeEdit(
      targetId: id,
      newKind: newKind,
      initialValue: initialValue,
    ),
    validator: validator,
  );

  /// Reorders the children of the collection [id] by key or by value.
  ///
  /// Recorded as a single undo step; child node ids are preserved.
  @internal
  JsonEditResult sortChildren(
    JsonNodeId id, {
    JsonSortMode mode = JsonSortMode.byKeys,
    bool descending = false,
    JsonEditValidator? validator,
  }) => applyEdit(
    JsonSortEdit(targetId: id, mode: mode, descending: descending),
    validator: validator,
  );

  /// Replaces the whole document with the subtree at [id] as the new root.
  ///
  /// Recorded as a single undo step (undo restores the previous document).
  /// Extracting the root itself is rejected. [maxDepth] and [maxNodes]
  /// override the limits remembered from [load] / [loadAsync].
  @internal
  JsonEditResult extractSubtree(
    JsonNodeId id, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) {
    _discardProvisionals();
    return applyEdit(
      JsonExtractSubtreeEdit(targetId: id),
      validator: validator,
      maxDepth: maxDepth,
      maxNodes: maxNodes,
    );
  }

  /// Replaces the collection [id] by its transformed value.
  JsonEditResult transform(
    JsonNodeId id,
    JsonTransform transform, {
    JsonEditValidator? validator,
  }) {
    final node = _document.nodeById(id);
    if (node != null && transform.isEmpty) {
      return JsonEditResult(
        document: _document,
        edit: const JsonBatchEdit.empty(),
        validation: const JsonEditValidationResult.valid(),
      );
    }
    return applyEdit(
      JsonSetValueEdit(
        targetId: id,
        value: node == null ? null : transform.applyTo(_document, node).value,
      ),
      validator: validator,
    );
  }

  /// Applies [transform] to the JSON value of every canonical match of
  /// [expression] as a single undo step.
  ///
  /// When nothing matches, returns an applied no-op result without
  /// recording history.
  @internal
  JsonEditResult transformJsonPath(
    String expression,
    Object? Function(Object? value) transform, {
    JsonEditValidator? validator,
  }) {
    _discardProvisionals();
    final matches = _document.canonicalJsonPathMatches(expression);
    if (matches.isEmpty) {
      return JsonEditResult(
        document: _document,
        edit: const JsonBatchEdit.empty(),
        validation: const JsonEditValidationResult.valid(),
      );
    }
    return applyEdits([
      for (final match in matches)
        JsonSetValueEdit(
          targetId: match.id,
          value: transform(_document.subtreeJsonValue(match)),
        ),
    ], validator: validator);
  }

  /// Prunes the document to canonical matches of [expression] as a single
  /// undo step.
  ///
  /// When nothing matches, returns an applied no-op result without
  /// recording history.
  @internal
  JsonEditResult filterJsonPath(
    String expression, {
    JsonEditValidator? validator,
  }) {
    _discardProvisionals();
    final matches = _document.canonicalJsonPathMatches(expression);
    if (matches.isEmpty) {
      return JsonEditResult(
        document: _document,
        edit: const JsonBatchEdit.empty(),
        validation: const JsonEditValidationResult.valid(),
      );
    }
    return applyEdits([
      for (final root in _document.filterRootsForMatches(matches))
        JsonRemoveEdit(targetId: root.id),
    ], validator: validator);
  }

  /// Undoes the last edit. Returns `false` when there is nothing to undo.
  @internal
  bool undo() {
    _discardProvisionals();
    final previous = _document;
    final entry = _history.undo(previous);
    if (entry == null) return false;
    _installEdited(
      previous: previous,
      next: entry.document,
      edit: entry.edit,
      source: JsonChangeSource.undo,
      affectedNodeId: _undoTargetFor(entry.edit, entry.document),
    );
    return true;
  }

  /// Redoes the last undone edit. Returns `false` when there is nothing to
  /// redo.
  @internal
  bool redo() {
    _discardProvisionals();
    final previous = _document;
    final entry = _history.redo(previous);
    if (entry == null) return false;
    _installEdited(
      previous: previous,
      next: entry.document,
      edit: entry.edit,
      source: JsonChangeSource.redo,
      affectedNodeId: entry.affectedNodeId,
    );
    return true;
  }

  /// Best node to focus after undoing [edit] in the restored document.
  ///
  /// An inserted node disappears on undo, so its parent is the natural
  /// target; every other edit restores or keeps its target (a duplicated
  /// node's original still exists). For a batch, the first sub-edit target
  /// that exists in [restored] wins, because later targets may be nodes the
  /// batch itself created.
  static JsonNodeId? _undoTargetFor(JsonEdit edit, JsonDocument restored) =>
      switch (edit) {
        JsonSetValueEdit(:final targetId) => targetId,
        JsonSetRootEdit() => restored.root?.id,
        JsonRenameKeyEdit(:final targetId) => targetId,
        JsonRemoveEdit(:final targetId) => targetId,
        JsonInsertEdit(:final parentId) => parentId,
        JsonMoveEdit(:final targetId) => targetId,
        JsonDuplicateEdit(:final targetId) => targetId,
        JsonChangeTypeEdit(:final targetId) => targetId,
        JsonSortEdit(:final targetId) => targetId,
        JsonExtractSubtreeEdit() => restored.root?.id,
        JsonBatchEdit(:final edits) => _batchUndoTarget(edits, restored),
      };

  static JsonNodeId? _batchUndoTarget(
    List<JsonEdit> edits,
    JsonDocument restored,
  ) {
    for (final edit in edits) {
      final id = _undoTargetFor(edit, restored);
      if (id != null && restored.nodeById(id) != null) return id;
    }
    return null;
  }

  /// Converts the current document back to Dart JSON values.
  @internal
  Object? toJson({bool exactNumbers = false}) =>
      _document.toJson(exactNumbers: exactNumbers);

  /// Encodes the current document as JSON, optionally pretty-printed.
  @internal
  String encode({String? indent}) => _document.encode(indent: indent);

  /// Encodes [node] as JSON, optionally pretty-printed with [indent].
  @internal
  String encodeNode(JsonNode node, {String? indent}) =>
      _document.encodeNode(node, indent: indent);

  /// Evaluates a JSONPath expression against the current document.
  @internal
  List<JsonNode> queryJsonPath(String expression) =>
      _document.queryJsonPath(expression);

  /// Returns the first JSONPath match, or `null`.
  @internal
  JsonNode? queryFirstJsonPath(String expression) {
    final matches = queryJsonPath(expression);
    return matches.isEmpty ? null : matches.first;
  }

  /// Returns the node at [path] in the current document, or `null`.
  @internal
  JsonNode? nodeAtPath(Iterable<Object> path) => _document.nodeAtPath(path);

  /// Returns the node with [id], or `null` when it no longer exists.
  @internal
  JsonNode? nodeById(JsonNodeId id) => _document.nodeById(id);

  /// Installs an edited document, recomputes diagnostics once, then
  /// reports the change.
  ///
  /// [JsonDocumentChange] runs last so callbacks observe the fully updated
  /// core (and every bound session, which updated during the document
  /// notification).
  void _installEdited({
    required JsonDocument previous,
    required JsonDocument next,
    required JsonEdit edit,
    required JsonChangeSource source,
    required JsonNodeId? affectedNodeId,
  }) {
    _document = next;
    _revalidateSchema();
    _contentRevision++;
    final change = JsonDocumentChange(
      previousDocument: previous,
      document: next,
      edit: edit,
      source: source,
      affectedNodeId: affectedNodeId,
    );
    // Save/restore rather than clear: a listener may synchronously apply
    // another edit, and the outer notification must still see its own hint.
    final previousHint = _pendingChangeHint;
    _pendingChangeHint = change;
    try {
      _documentVersion.value++;
      notifyListeners();
    } finally {
      _pendingChangeHint = previousHint;
    }
    _onChanged?.call(change);
  }

  @override
  void dispose() {
    _loadGeneration++;
    _loadRequestGeneration++;
    _provisionalDiscarders.clear();
    _documentVersion.dispose();
    _metadataVersion.dispose();
    _revealVersion.dispose();
    super.dispose();
  }
}

class _LoadRequest {
  const _LoadRequest(
    this.data,
    this.isSource,
    this.maxDepth,
    this.maxNodes,
    this.parseNestedJsonStrings,
    this.nestedJsonStringMaxLength,
  );

  final Object? data;
  final bool isSource;
  final int maxDepth;
  final int maxNodes;
  final bool parseNestedJsonStrings;
  final int nestedJsonStringMaxLength;
}

JsonDocument _parseLoadRequest(_LoadRequest request) {
  final options = (
    maxDepth: request.maxDepth,
    maxNodes: request.maxNodes,
    nested: request.parseNestedJsonStrings,
    nestedMax: request.nestedJsonStringMaxLength,
  );
  return request.isSource
      ? JsonDocument.parse(
          request.data! as String,
          maxDepth: options.maxDepth,
          maxNodes: options.maxNodes,
          parseNestedJsonStrings: options.nested,
          nestedJsonStringMaxLength: options.nestedMax,
        )
      : JsonDocument.fromValue(
          request.data,
          maxDepth: options.maxDepth,
          maxNodes: options.maxNodes,
          parseNestedJsonStrings: options.nested,
          nestedJsonStringMaxLength: options.nestedMax,
        );
}

JsonDocument _parseForIsolate(_LoadRequest request) =>
    _parseLoadRequest(request);
