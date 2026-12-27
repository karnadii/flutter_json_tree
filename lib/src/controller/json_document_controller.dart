import 'package:flutter/foundation.dart';

import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit.dart';
import '../core/json_edit_history.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_node_marks.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_schema.dart';
import '../core/json_transform.dart';
import 'json_bound_session.dart';
import 'json_document_core.dart';

/// Owns a JSON document, its edit history, and document-level schema
/// diagnostics.
///
/// This controller deliberately knows nothing about expansion, selection,
/// search, focus, or scrolling; that mutable view state lives in a
/// `JsonTreeSession` bound to this controller (see `JsonTreeSession`). One
/// document controller can back several panes at once — a standalone
/// `JsonCode` or `JsonTable`, a `JsonEditor`, or multiple widgets — while
/// each tree pane keeps an isolated session. Mounting a code or table pane,
/// or using this controller bare, never computes tree expansion, visible
/// rows, or a tree search matcher: all of that exists only inside a bound
/// tree session.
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
final class JsonDocumentController extends ChangeNotifier {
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
  }) : _core = JsonDocumentCore(
         validator: validator,
         onChanged: onChanged,
         maxHistoryEntries: maxHistoryEntries,
         schema: schema,
       ) {
    _core.addListener(_forwardCoreNotification);
  }

  final JsonDocumentCore _core;
  final Set<JsonBoundSession> _sessions = <JsonBoundSession>{};
  bool _disposed = false;

  /// The internal document core backing this controller.
  ///
  /// Internal plumbing shared with bound sessions; not part of the public
  /// API.
  @internal
  JsonDocumentCore get core => _core;

  void _forwardCoreNotification() {
    if (!_disposed) notifyListeners();
  }

  /// The current parsed document.
  JsonDocument get document => _core.document;

  /// Rebuilds when the document is replaced, edited, undone, or redone.
  ///
  /// Metadata-only changes (markClean, clearHistory, schema) do not fire
  /// this listenable; see [metadataListenable] (internal).
  Listenable get documentListenable => _core.documentListenable;

  /// Rebuilds when metadata-only state changes: dirty/history state and
  /// the schema (and therefore diagnostics).
  ///
  /// Internal plumbing for the panes in this package; not part of the
  /// public API.
  @internal
  Listenable get metadataListenable => _core.metadataListenable;

  /// Counter incremented whenever a whole new document is installed.
  ///
  /// In-place edits, undo, and redo keep the value stable, so widgets can
  /// tell a fresh load (reset per-document state) from an edit (preserve
  /// it).
  @internal
  int get loadGeneration => _core.loadGeneration;

  /// Monotonic counter incremented on every document change: loads, edits,
  /// undo, and redo.
  ///
  /// Mode sessions use it to distinguish a current draft or target from one
  /// whose document moved on underneath it.
  int get contentRevision => _core.contentRevision;

  /// Sessions currently bound to this controller.
  @internal
  Set<JsonBoundSession> get boundSessions =>
      Set<JsonBoundSession>.unmodifiable(_sessions);

  /// Binds [session] for lifecycle purposes (dispose cascade).
  @internal
  void attachSession(JsonBoundSession session) {
    _sessions.add(session);
  }

  /// Removes a previously bound [session] without disposing it.
  @internal
  void detachSession(JsonBoundSession session) {
    _sessions.remove(session);
  }

  /// The JSON Schema the current document is validated against, or `null`
  /// for no validation.
  ///
  /// Decoded JSON (`Map`/`List`/scalar) or a boolean schema. Setting it
  /// revalidates the current document and notifies listeners; diagnostics
  /// are also recomputed after every applied edit, undo, and redo while a
  /// schema is set. See [validateJsonSchema] for the supported subset.
  Object? get schema => _core.schema;

  set schema(Object? value) => _core.schema = value;

  /// Problems found by validating the current document against [schema],
  /// in document order. Empty when no schema is set.
  List<JsonSchemaDiagnostic> get diagnostics => _core.diagnostics;

  /// Whether [diagnostics] contains at least one entry.
  bool get hasDiagnostics => _core.hasDiagnostics;

  /// Number of error-severity diagnostics.
  int get errorCount => _core.errorCount;

  /// Number of warning-severity diagnostics.
  int get warningCount => _core.warningCount;

  /// Diagnostics attached to [node] (empty for clean nodes).
  List<JsonSchemaDiagnostic> diagnosticsForNode(JsonNode node) =>
      _core.diagnosticsForNode(node);

  /// The effective schema applying to [node], or `null` when no schema is
  /// set or the path crosses a combinator. Used for editor suggestions.
  Object? schemaForNode(JsonNode node) => _core.schemaForNode(node);

  /// Nodes to point out in every view of this document, for example the
  /// differences from another one.
  ///
  /// Marks go by node id, so they stay on their nodes through edits. A load
  /// removes them. `JsonCompareController` sets them for two documents and
  /// keeps them up to date.
  JsonNodeMarks get marks => _core.marks;

  set marks(JsonNodeMarks value) => _core.marks = value;

  /// Asks every view of this document on screen to show [node].
  ///
  /// Tree opens the collections around it, Code its folds, and Table shows
  /// the array it is in. The root node brings every view to its top. The
  /// keyboard focus stays where it is. Does nothing when the node is not part
  /// of the document. Code does not move while it has a draft that is not
  /// applied.
  void revealNode(JsonNode node) => _core.revealNode(node);

  /// Installs a pre-parsed document as a fresh load.
  ///
  /// Installing a document resets the edit history, resets bound sessions,
  /// and notifies [documentListenable].
  void setDocument(JsonDocument document) => _core.setDocument(document);

  /// Parses encoded JSON [source] synchronously and installs the document.
  ///
  /// Use [loadValue] for an already decoded Dart value (including a literal
  /// [String]). [maxDepth] bounds nesting and [maxNodes] bounds the emitted
  /// node count; both are forwarded to [JsonDocument.parse] (defaulting to
  /// [kMaxJsonDepth] and [kMaxJsonNodes]) and remembered as the defaults for
  /// later edits. A parse failure leaves the current document untouched.
  void load(
    String source, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) => _core.load(
    source,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
  );

  /// Wraps an already decoded JSON [value] synchronously and installs it.
  ///
  /// A [String] value is data, not JSON text; use [load] for encoded source.
  /// Limits and remembered options match [load].
  void loadValue(
    Object? value, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) => _core.loadValue(
    value,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
  );

  /// Parses encoded JSON [source] on a background isolate (main thread on the
  /// web).
  ///
  /// A generation counter discards stale results when a newer load starts
  /// before the isolate finishes. [maxDepth] and [maxNodes] are forwarded to
  /// [JsonDocument.parse] in the same way as [load] and remembered as the
  /// defaults for later edits.
  Future<void> loadAsync(
    String source, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) => _core.loadAsync(
    source,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
  );

  /// Wraps an already decoded JSON [value] on a background isolate (main
  /// thread on the web).
  ///
  /// A [String] value is data, not JSON text; use [loadAsync] for encoded
  /// source. Stale-result handling matches [loadAsync].
  Future<void> loadValueAsync(
    Object? value, {
    int maxDepth = kMaxJsonDepth,
    int maxNodes = kMaxJsonNodes,
    bool parseNestedJsonStrings = false,
    int nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
  }) => _core.loadValueAsync(
    value,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
    parseNestedJsonStrings: parseNestedJsonStrings,
    nestedJsonStringMaxLength: nestedJsonStringMaxLength,
  );

  /// Validator run after built-in structural validation for every edit.
  ///
  /// A per-call validator passed to [applyEdit] runs after this one, so both
  /// must accept the edit for it to apply. The validator lives here so every
  /// commit path (tree, code text, table cells, and direct programmatic
  /// edits) follows the same rules. Bound sessions read it through the
  /// shared core.
  JsonEditValidator? get validator => _core.validator;

  set validator(JsonEditValidator? value) => _core.validator = value;

  /// Called after an edit is applied, undone, or redone.
  ///
  /// The callback runs once the document is fully updated, so it can read it
  /// directly. Bound sessions edit through the same core, so edits made
  /// through a tree pane report through this callback exactly once.
  // ignore: unnecessary_getters_setters
  ValueChanged<JsonDocumentChange>? get onChanged => _core.onChanged;

  set onChanged(ValueChanged<JsonDocumentChange>? value) =>
      _core.onChanged = value;

  /// Maximum undo entries retained (0 disables undo history).
  @internal
  int get maxHistoryEntries => _core.maxHistoryEntries;

  /// Whether there is an edit to undo.
  bool get canUndo => _core.canUndo;

  /// Next history entry that undo would restore, or `null`.
  @internal
  JsonEditHistoryEntry? get peekUndo => _core.peekUndo;

  /// Next history entry that redo would restore, or `null`.
  @internal
  JsonEditHistoryEntry? get peekRedo => _core.peekRedo;

  /// Whether there is an undone edit to redo.
  bool get canRedo => _core.canRedo;

  /// Number of undoable edits.
  int get undoCount => _core.undoCount;

  /// Number of redoable edits.
  int get redoCount => _core.redoCount;

  /// Whether edits were made since the last [markClean] (or document load).
  bool get isDirty => _core.isDirty;

  /// Marks the current document as the clean baseline for [isDirty].
  ///
  /// Notifies listeners when this actually clears a dirty state. Marking
  /// clean is metadata only: it never discards a code draft or a table cell
  /// draft edited against the current document.
  void markClean() => _core.markClean();

  /// Discards the undo/redo history and notifies when anything was
  /// discarded.
  ///
  /// Clearing history is metadata only: it never discards an in-progress
  /// draft in any mode.
  void clearHistory() => _core.clearHistory();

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
  }) => _core.applyEdit(
    edit,
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Applies [edits] in order as one atomic batch.
  ///
  /// The batch is recorded as a single undo step and [onChanged] fires once.
  /// A rejection rolls every sub-edit back, exactly like [applyEdit].
  JsonEditResult applyEdits(
    List<JsonEdit> edits, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) => _core.applyEdits(
    edits,
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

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
  }) => _core.validateEdit(
    edit,
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Makes [value] the whole document as one step that can be undone.
  ///
  /// Unlike [loadValue], this keeps the history and the ids of entries that
  /// stay. It also gives an empty document its first value.
  JsonEditResult setRoot(Object? value, {JsonEditValidator? validator}) =>
      applyEdit(JsonSetRootEdit(value), validator: validator);

  /// Replaces [id]'s value with [value].
  JsonEditResult setValue(
    JsonNodeId id,
    Object? value, {
    JsonEditValidator? validator,
  }) => _core.setValue(id, value, validator: validator);

  /// Renames the object property [id] to [newKey].
  JsonEditResult renameKey(
    JsonNodeId id,
    String newKey, {
    JsonEditValidator? validator,
  }) => _core.renameKey(id, newKey, validator: validator);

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
  }) => _core.insert(
    parentId,
    value,
    key: key,
    index: index,
    validator: validator,
  );

  /// Removes [id] and, for collections, its whole subtree.
  JsonEditResult remove(JsonNodeId id, {JsonEditValidator? validator}) =>
      _core.remove(id, validator: validator);

  /// Moves [id] under [newParentId].
  ///
  /// [index] selects the position in the new parent, without the node, and [newKey]
  /// renames an object property.
  JsonEditResult move(
    JsonNodeId id,
    JsonNodeId newParentId, {
    int? index,
    String? newKey,
    JsonEditValidator? validator,
  }) => _core.move(
    id,
    newParentId,
    index: index,
    newKey: newKey,
    validator: validator,
  );

  /// Duplicates [id]'s subtree immediately after it with fresh node ids.
  JsonEditResult duplicate(
    JsonNodeId id, {
    String? newKey,
    JsonEditValidator? validator,
  }) => _core.duplicate(id, newKey: newKey, validator: validator);

  /// Changes [id]'s kind, preserving its id.
  JsonEditResult changeType(
    JsonNodeId id,
    JsonNodeKind newKind, {
    Object? initialValue,
    JsonEditValidator? validator,
  }) => _core.changeType(
    id,
    newKind,
    initialValue: initialValue,
    validator: validator,
  );

  /// Reorders the children of the collection [id] by key or by value.
  ///
  /// Recorded as a single undo step; child node ids are preserved.
  JsonEditResult sortChildren(
    JsonNodeId id, {
    JsonSortMode mode = JsonSortMode.byKeys,
    bool descending = false,
    JsonEditValidator? validator,
  }) => _core.sortChildren(
    id,
    mode: mode,
    descending: descending,
    validator: validator,
  );

  /// Replaces the whole document with the subtree at [id] as the new root.
  ///
  /// Recorded as a single undo step (undo restores the previous document).
  /// Extracting the root itself is rejected. [maxDepth] and [maxNodes]
  /// override the limits remembered from [load] / [loadAsync]. See
  /// [JsonDocument.extractSubtree].
  JsonEditResult extractSubtree(
    JsonNodeId id, {
    JsonEditValidator? validator,
    int? maxDepth,
    int? maxNodes,
  }) => _core.extractSubtree(
    id,
    validator: validator,
    maxDepth: maxDepth,
    maxNodes: maxNodes,
  );

  /// Filters, sorts, or reshapes the array or object [id] as one step that
  /// can be undone.
  ///
  /// Returns an applied result without a change when [transform] is empty.
  /// Throws a [FormatException] when its filter is malformed.
  JsonEditResult transform(
    JsonNodeId id,
    JsonTransform transform, {
    JsonEditValidator? validator,
  }) => _core.transform(id, transform, validator: validator);

  /// Applies [transform] to the JSON value of every canonical match of
  /// [expression] as a single undo step.
  ///
  /// See [JsonDocument.transformJsonPath]. When nothing matches, returns an
  /// applied no-op result without recording history.
  JsonEditResult transformJsonPath(
    String expression,
    Object? Function(Object? value) transform, {
    JsonEditValidator? validator,
  }) => _core.transformJsonPath(expression, transform, validator: validator);

  /// Prunes the document to canonical matches of [expression] as a single
  /// undo step.
  ///
  /// See [JsonDocument.filterJsonPath]. When nothing matches, returns an
  /// applied no-op result without recording history.
  JsonEditResult filterJsonPath(
    String expression, {
    JsonEditValidator? validator,
  }) => _core.filterJsonPath(expression, validator: validator);

  /// Undoes the last edit. Returns `false` when there is nothing to undo.
  bool undo() => _core.undo();

  /// Redoes the last undone edit. Returns `false` when there is nothing to
  /// redo.
  bool redo() => _core.redo();

  /// Converts the current document back to Dart JSON values.
  ///
  /// See [JsonDocument.toJson] for [exactNumbers].
  Object? toJson({bool exactNumbers = false}) =>
      _core.toJson(exactNumbers: exactNumbers);

  /// Encodes the current document as JSON, optionally pretty-printed.
  String encode({String? indent}) => _core.encode(indent: indent);

  /// Encodes [node] as JSON, optionally pretty-printed with [indent].
  String encodeNode(JsonNode node, {String? indent}) =>
      _core.encodeNode(node, indent: indent);

  /// Evaluates a JSONPath expression against the current document.
  List<JsonNode> queryJsonPath(String expression) =>
      _core.queryJsonPath(expression);

  /// Returns the first JSONPath match, or `null`.
  JsonNode? queryFirstJsonPath(String expression) =>
      _core.queryFirstJsonPath(expression);

  /// Returns the node at [path] in the current document, or `null`.
  ///
  /// See [JsonDocument.nodeAtPath] for segment semantics.
  JsonNode? nodeAtPath(Iterable<Object> path) => _core.nodeAtPath(path);

  /// Returns the node with [id], or `null` when it no longer exists.
  JsonNode? nodeById(JsonNodeId id) => _core.nodeById(id);

  /// Whether [dispose] ran, for panes that finish work after a frame.
  @internal
  bool get isDisposed => _disposed;

  @override
  void dispose() {
    _disposed = true;
    _core.removeListener(_forwardCoreNotification);
    for (final session in _sessions.toList()) {
      session.detachFromDocument();
    }
    _sessions.clear();
    _core.dispose();
    super.dispose();
  }
}
