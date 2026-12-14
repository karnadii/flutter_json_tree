import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controller/json_code_session.dart';
import '../controller/json_document_controller.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_search_options.dart';
import '../core/text_search.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_editor_guide_style.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_theme.dart';
import 'json_document_host.dart';
import 'json_editor_options.dart';
import 'json_find_bar.dart';
import 'json_editor_toolbar.dart';
import 'json_editor_viewport.dart';
import 'chrome/json_chrome_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'chrome/json_editor_notice.dart';
import 'chrome/json_editor_status_bar.dart';
import 'json_tree_slot_builders.dart';

part 'json_code_editor.dart';

/// JSON text presentation with syntax highlighting, folds, and draft editing.
///
/// Shows pretty-printed JSON. With editing enabled ([readOnly] set to
/// `false`) the view opens directly in the editor — selecting editable Code
/// is the single activation needed to start typing — while keeping token
/// colors and folding in the draft. Format and Minify reformat the draft,
/// Revert restores it from the document, and Apply parses it as
/// one undoable edit (invalid JSON is reported inline and changes nothing).
/// Apply is also bound to `Ctrl`/`Cmd`+`Enter` in the editor, and when the
/// toolbar is hidden a compact Revert/Apply strip appears while the draft
/// diverges, so the draft always has an accessible commit/discard route.
///
/// Use [JsonCode] with `data` when the widget should own its controllers,
/// or [JsonCode.controlled] with a caller-owned `JsonDocumentController`
/// (and optionally a `JsonCodeSession` that preserves the draft across
/// unmounts and mode switches). Editing defaults to off: the widget never
/// takes focus on mount unless [autofocus] is set, so embedding it does not
/// steal focus.
///
/// Pretty-print indentation is controlled by `JsonCodeOptions.indentSpaces`
/// (four spaces by default) and affects only this pane.
class JsonCode extends StatefulWidget {
  /// Creates a code pane that parses [data] with internally owned
  /// controllers.
  const JsonCode({
    super.key,
    this.data,
    this.readOnly = true,
    this.style,
    this.strings,
    this.options = const JsonCodeOptions(),
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.onEditRejected,
    this.onJsonCopied,
    this.showSearchBar = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.autofocus = false,
    this.maxParseDepth = kMaxJsonDepth,
    this.maxParseNodes = kMaxJsonNodes,
    this.parseInIsolate = false,
    this.parseNestedJsonStrings = false,
    this.nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    this.onChanged,
    this.validator,
    this.schema,
  }) : document = null,
       session = null;

  /// Creates a code pane driven by externally owned controllers.
  ///
  /// [document] is expected to have data already loaded. When [session] is
  /// omitted, the widget creates (and disposes) an internal session; draft
  /// state then survives widget rebuilds but not unmount. The widget never
  /// loads or disposes caller-owned controllers.
  const JsonCode.controlled({
    super.key,
    required this.document,
    this.session,
    this.readOnly = true,
    this.style,
    this.strings,
    this.options = const JsonCodeOptions(),
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.onEditRejected,
    this.onJsonCopied,
    this.showSearchBar = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.autofocus = false,
  }) : data = null,
       maxParseDepth = kMaxJsonDepth,
       maxParseNodes = kMaxJsonNodes,
       parseInIsolate = false,
       parseNestedJsonStrings = false,
       nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
       onChanged = null,
       validator = null,
       schema = null;

  /// JSON data to display (owned constructor only).
  final Object? data;

  /// Externally owned document controller (controlled constructor only).
  final JsonDocumentController? document;

  /// Externally owned code session, or `null` for an internal session.
  final JsonCodeSession? session;

  /// Whether text editing is disabled (viewing, folding, and copying still
  /// work). Defaults to `true`.
  final bool readOnly;

  /// Visual style override; resolved from the theme when omitted.
  final JsonEditorStyle? style;

  /// Localized labels override.
  final JsonEditorStrings? strings;

  /// Code-specific behavior settings (indent spaces, rejection callback).
  final JsonCodeOptions options;

  /// Whether both axes can display scrollbars.
  final bool showScrollbar;

  /// Optional visibility override for the scrollbar thumbs.
  final bool? scrollbarThumbVisibility;

  /// Whether the shared toolbar slot is shown.
  final bool showToolbar;

  /// Builds custom content for the toolbar slot.
  final JsonEditorToolbarBuilder? toolbarBuilder;

  /// Whether the shared status bar (caret, validity, line count) is
  /// shown.
  final bool showStatusBar;

  /// Builds custom content for the status bar slot.
  final JsonCodeStatusBarBuilder? statusBarBuilder;

  /// Builds custom content for the search bar slot.
  ///
  /// The slot is shown while search is visible ([showSearchBar] or the
  /// search shortcut); the builder receives the default shared find bar.
  final JsonCodeSearchBarBuilder? searchBarBuilder;

  /// Called when the controller rejects an applied draft.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// Called when the document JSON (or draft) is copied.
  final ValueChanged<String>? onJsonCopied;

  /// Whether the Find panel starts visible.
  ///
  /// Search state itself (query, options, matches) lives in the
  /// [JsonCodeSession] and is independent of tree search.
  final bool showSearchBar;

  /// Whether `Ctrl`/`Cmd`+`F` (and the replace shortcut) toggle Find.
  final bool enableSearchShortcut;

  /// Called when the Find panel is shown or hidden by interaction.
  final ValueChanged<bool>? onSearchVisibilityChanged;

  /// Loading state builder (owned async parses).
  final WidgetBuilder? loadingBuilder;

  /// Error state builder.
  final JsonEditorErrorBuilder? errorBuilder;

  /// Empty state builder.
  final WidgetBuilder? emptyBuilder;

  /// Width below which toolbar actions collapse to icons.
  final double narrowLayoutBreakpoint;

  /// Whether the editor takes focus when an editable pane mounts.
  ///
  /// Defaults to `false` so embedding a standalone `JsonCode` never steals
  /// focus. `JsonEditor` passes `true` so selecting editable Code opens
  /// and focuses the draft in one action.
  final bool autofocus;

  /// Maximum nesting depth when parsing [data] (owned constructor only).
  final int maxParseDepth;

  /// Maximum node count when parsing [data] (owned constructor only).
  final int maxParseNodes;

  /// Whether to parse [data] in a background isolate.
  final bool parseInIsolate;

  /// Whether nested JSON strings expand into inspectable children.
  final bool parseNestedJsonStrings;

  /// Size cap for nested JSON-string inspection.
  final int nestedJsonStringMaxLength;

  /// Called after an edit is applied, undone, or redone (owned only).
  final ValueChanged<JsonDocumentChange>? onChanged;

  /// Validator for edits (owned constructor only).
  final JsonEditValidator? validator;

  /// JSON Schema for the owned document (owned constructor only).
  final Object? schema;

  @override
  State<JsonCode> createState() => _JsonCodeState();
}

class _JsonCodeState extends State<JsonCode> {
  final _text = _CodeBuffer();
  final _editorScroll = ScrollController(keepScrollOffset: false);
  final _editorHScroll = ScrollController(keepScrollOffset: false);

  /// Measured monospace advance from the last build (for guide/search math).
  double _charAdvance = 8;
  JsonDocument? _indexedDocument;
  late _CodeLines _viewer;
  int _scrollBlock = 0;
  double _lineHeight = 1;
  double _codeLineHeight = 1;

  final _viewerVScroll = ScrollController(keepScrollOffset: false);
  final _viewerHScroll = ScrollController(keepScrollOffset: false);
  final _searchFocus = FocusNode(debugLabel: 'JsonCode.find');
  final _replaceFocus = FocusNode(debugLabel: 'JsonCode.replace');
  late TextEditingController _searchText;
  late TextEditingController _replaceText;
  bool _replaceExpanded = false;

  void _onEditorScroll() {
    if (!_editing ||
        !_editorScroll.hasClients ||
        _text.lines.starts.length < 400) {
      return;
    }
    final block = _editorScroll.offset ~/ (_lineHeight * 64);
    if (_scrollBlock != block) setState(() => _scrollBlock = block);
  }

  JsonDocument? _draftSource;
  bool get _editing => _draftSource != null;

  // Cached encodes and draft checks: toolbar builds run on every scroll
  // block and keystroke, and must not re-encode the whole document.
  JsonDocument? _cachedPrettyDocument;
  String? _cachedPrettyIndent;
  String? _cachedPrettyText;
  JsonDocument? _cachedCompactDocument;
  String? _cachedCompactText;
  ({JsonDocument source, String draft, String indent, bool result})?
  _pristineCache;
  ({String draft, bool result})? _validJsonCache;
  bool _applying = false;
  bool _draftRestartPending = false;
  String? _error;
  Timer? _copyTimer;
  bool? _copySucceeded;
  final _focus = FocusNode();

  JsonDocumentController? _document;
  JsonDocumentController? _listenedDocument;
  late JsonCodeSession _session;
  bool _ownsSession = true;
  bool _bound = false;
  int? _draftRevision;
  int? _draftLoadGeneration;
  TextEditingValue _lastTextValue = TextEditingValue.empty;
  bool _programmaticTextChange = false;

  /// The bound document controller (set by the document host builder).
  JsonDocumentController get _doc => _document!;

  /// Indentation for every pretty-print in this pane.
  String get _codeIndent => widget.options.indent;

  @override
  void didUpdateWidget(JsonCode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) {
      _session.removeListener(_onSessionChanged);
      if (_ownsSession) _session.dispose();
      _ownsSession = widget.session == null;
      _session = widget.session ?? JsonCodeSession();
      _session.addListener(_onSessionChanged);
      _searchText.dispose();
      _replaceText.dispose();
      _searchText = TextEditingController(text: _session.searchQuery);
      _replaceText = TextEditingController();
      _replaceExpanded = false;
      _bound = false;
    }
    if (widget.showSearchBar != oldWidget.showSearchBar) {
      final visible = widget.showSearchBar;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _session.setSearchVisible(visible));
        widget.onSearchVisibilityChanged?.call(visible);
      });
    }
    if (widget.readOnly) {
      if (_draftSource != null) {
        _draftSource = null;
        _error = null;
        // Runs during didUpdateWidget: a detached mode toggle listening to
        // this session must not be marked dirty mid-build, so clear silently
        // and let the post-frame notification update external listeners.
        _session.clearDraftSilently();
        _text.lines.collapsed.clear();
        _scheduleDerivedNotify(_session);
      }
      return;
    }
    if (oldWidget.options.indentSpaces != widget.options.indentSpaces &&
        _editing &&
        _draftSource != null &&
        _isPristine(_draftSource!)) {
      // Changing indent spaces refreshes generated text; a pristine draft
      // follows immediately, a diverged draft stays untouched until
      // Format or Revert.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.readOnly || !_editing) return;
        setState(_revertDraft);
        _saveDraft();
      });
      return;
    }
    if (oldWidget.readOnly) {
      if (_draftRestartPending) return;
      _draftRestartPending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _draftRestartPending = false;
        if (!mounted || widget.readOnly) return;
        setState(_revertDraft);
        _saveDraft();
        _focus.requestFocus();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _ownsSession = widget.session == null;
    _session = widget.session ?? JsonCodeSession();
    _session.addListener(_onSessionChanged);
    if (widget.showSearchBar) _session.setSearchVisibleSilently(true);
    _searchText = TextEditingController(text: _session.searchQuery);
    _replaceText = TextEditingController();
    _editorScroll.addListener(_onEditorScroll);
    _text.addListener(_onTextChanged);
    _lastTextValue = _text.value;
  }

  /// Records typing-undo snapshots and mirrors the draft into the session.
  void _onTextChanged() {
    final value = _text.value;
    if (_programmaticTextChange) {
      _lastTextValue = value;
      return;
    }
    if (value.text != _lastTextValue.text) {
      _session.recordTypingUndo(_lastTextValue);
    }
    _lastTextValue = value;
    final canUndoTyping = _session.canUndoTyping;
    var changed = canUndoTyping != _lastCanUndoTyping;
    if (changed) _lastCanUndoTyping = canUndoTyping;
    if (_session.searchQuery.isNotEmpty) {
      final beforeCount = _session.searchMatchCount;
      final beforeCurrent = _session.currentSearchMatchIndex;
      _session.updateSearch(
        query: _session.searchQuery,
        options: _session.searchOptions,
        source: value.text,
      );
      if (_session.searchMatchCount != beforeCount ||
          _session.currentSearchMatchIndex != beforeCurrent) {
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
    if (_error != null) {
      setState(() => _error = null);
    }
    _saveDraft();
  }

  /// Sets the editor text without recording a typing-undo snapshot.
  void _setTextValue(TextEditingValue value) {
    _programmaticTextChange = true;
    _text.value = value;
    _programmaticTextChange = false;
    _lastTextValue = _text.value;
  }

  /// Binds [document] from the host builder and initializes the draft once.
  void _bindDocument(JsonDocumentController document) {
    if (identical(_listenedDocument, document) && _bound) {
      _document = document;
      return;
    }
    final previous = _listenedDocument;
    final swapped = previous != null && !identical(previous, document);
    previous?.documentListenable.removeListener(_onDocumentChanged);
    _listenedDocument = document;
    _document = document;
    document.documentListenable.addListener(_onDocumentChanged);
    _indexedDocument = document.document;
    if (!_bound) {
      _bound = true;
      _viewer = _CodeLines(_prettyText);
      if (!widget.readOnly) {
        _restoreOrStartDraft();
      }
      return;
    }
    if (swapped) {
      // Runs inside the host builder (build): reset silently so no
      // notification can schedule a rebuild during build.
      _session.resetForNewLoadSilently();
      _draftSource = null;
      _bound = true;
      _viewer = _CodeLines(_prettyText);
      _indexedDocument = document.document;
      if (!widget.readOnly) _startDraft();
    }
  }

  /// Restores a saved session draft from the same load, or starts fresh.
  void _restoreOrStartDraft() {
    final session = _session;
    final saved = session.draft;
    final baseline = session.baselineDocument;
    if (saved != null &&
        baseline != null &&
        identical(session.baselineDocumentOwner, _doc) &&
        session.baselineLoadGeneration == _doc.loadGeneration) {
      _draftSource = baseline;
      _draftRevision = session.baselineRevision;
      _draftLoadGeneration = session.baselineLoadGeneration;
      _error = session.errorMessage;
      _scrollBlock = 0;
      _setTextValue(saved);
      if (!identical(baseline, _doc.document) && _isPristine(baseline)) {
        // The draft never diverged from its baseline, so it follows the
        // current document instead of showing a false conflict. Folds,
        // the caret (clamped), and the scroll offset carry over.
        final folds = session.collapsedFolds.toSet();
        final scroll = session.scrollOffset;
        final selection = saved.selection;
        _startDraft();
        _error = null;
        _text.lines.collapsed
          ..clear()
          ..addAll(folds.where(_text.lines.folds.containsKey));
        if (selection.isValid) {
          final length = _text.text.length;
          _setTextValue(
            _text.value.copyWith(
              selection: TextSelection(
                baseOffset: selection.baseOffset.clamp(0, length),
                extentOffset: selection.extentOffset.clamp(0, length),
              ),
            ),
          );
        }
        _restoreScrollOffset(scroll);
        return;
      }
      _refreshSearchSilently();
      _text.lines.collapsed
        ..clear()
        ..addAll(session.collapsedFolds.where(_text.lines.folds.containsKey));
      _restoreScrollOffset(session.scrollOffset);
      return;
    }
    if (session.hasDraft) session.resetForNewLoadSilently();
    _startDraft();
  }

  /// Restores a saved vertical scroll offset after the first frame.
  void _restoreScrollOffset(double offset) {
    if (offset <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editorScroll.hasClients) {
        _editorScroll.jumpTo(
          offset.clamp(0.0, _editorScroll.position.maxScrollExtent),
        );
      }
    });
  }

  /// The exact draft instance this widget last saved into the session,
  /// used to distinguish its own saves from external session writes.
  TextEditingValue? _lastSavedDraft;

  /// Mirrors the current draft into the session (never route storage).
  ///
  /// [notify] is false only from `dispose`, where notifying session
  /// listeners (such as a mode toggle subscribed to the code session)
  /// during unmount would mark widgets as needing build while the
  /// framework tree is locked.
  void _saveDraft({bool notify = true}) {
    if (!_editing || _draftSource == null) {
      _session.setErrorMessage(_error);
      return;
    }
    _lastSavedDraft = _text.value;
    final save = notify ? _session.saveDraft : _session.saveDraftSilently;
    save(
      _text.value,
      baseline: _draftSource!,
      baselineRevision: _draftRevision ?? _doc.contentRevision,
      baselineLoadGeneration: _draftLoadGeneration ?? _doc.loadGeneration,
      baselineDocumentOwner: _doc,
      // Cached pristine check (shared with the toolbar): no re-encode on
      // rebuilds with an unchanged draft.
      diverged: !_isPristine(_draftSource!),
      error: _error,
      collapsedFolds: _text.lines.collapsed,
      scrollOffset: _editorScroll.hasClients
          ? _editorScroll.offset
          : _session.scrollOffset,
    );
  }

  /// Reacts to external session changes: a draft saved into the session
  /// for the current baseline is adopted into the live editor. The
  /// widget's own saves save the live text, so they never re-adopt.
  void _onSessionChanged() {
    if (!mounted || !_editing) return;
    final draft = _session.draft;
    final baseline = _session.baselineDocument;
    if (draft == null ||
        baseline == null ||
        !identical(baseline, _draftSource) ||
        identical(draft, _lastSavedDraft) ||
        (draft.text == _text.text &&
            draft.selection == _text.selection &&
            draft.composing == _text.value.composing)) {
      return;
    }
    _error = _session.errorMessage;
    _setTextValue(draft);
  }

  bool _derivedNotifyScheduled = false;
  JsonCodeSession? _pendingDerivedSession;

  /// Schedules a post-frame session notification for matches the build
  /// recomputed silently, so external session listeners observe them
  /// without any notification firing during build.
  void _scheduleDerivedNotify(JsonCodeSession session) {
    _pendingDerivedSession = session;
    if (_derivedNotifyScheduled) return;
    _derivedNotifyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _derivedNotifyScheduled = false;
      final pending = _pendingDerivedSession;
      _pendingDerivedSession = null;
      if (!mounted || pending == null || !identical(pending, _session)) {
        return;
      }
      pending.notifyDerivedChanged();
    });
  }

  static bool _sameCodeMatches(List<JsonTextMatch> a, List<JsonTextMatch> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    if (_document != null) _saveDraft(notify: false);
    _listenedDocument?.documentListenable.removeListener(_onDocumentChanged);
    _text.removeListener(_onTextChanged);
    _editorScroll.removeListener(_onEditorScroll);
    _editorScroll.dispose();
    _editorHScroll.dispose();
    _viewerVScroll.dispose();
    _viewerHScroll.dispose();
    _searchText.dispose();
    _replaceText.dispose();
    _searchFocus.dispose();
    _replaceFocus.dispose();
    _focus.dispose();
    _copyTimer?.cancel();
    _text.dispose();
    if (_ownsSession) _session.dispose();
    super.dispose();
  }

  JsonEditorStrings _resolveStrings(BuildContext context) =>
      widget.strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;

  String get _prettyText => _prettyFor(_doc.document);

  /// Pretty text of [document] at the current indent, cached per identity.
  String _prettyFor(JsonDocument document) {
    final indent = _codeIndent;
    final cached = _cachedPrettyText;
    if (cached != null &&
        identical(_cachedPrettyDocument, document) &&
        _cachedPrettyIndent == indent) {
      return cached;
    }
    final text = document.encode(indent: indent);
    _cachedPrettyDocument = document;
    _cachedPrettyIndent = indent;
    _cachedPrettyText = text;
    return text;
  }

  /// Compact text of [document], cached per identity.
  String _compactFor(JsonDocument document) {
    final cached = _cachedCompactText;
    if (cached != null && identical(_cachedCompactDocument, document)) {
      return cached;
    }
    final text = document.encode();
    _cachedCompactDocument = document;
    _cachedCompactText = text;
    return text;
  }

  /// Points the draft at the controller's current document, with the
  /// selection at the start and every fold expanded. Plain field writes
  /// only; callers wrap it in [setState] when a rebuild is needed.
  void _startDraft() {
    final document = _doc.document;
    _draftSource = document;
    _draftRevision = _doc.contentRevision;
    _draftLoadGeneration = _doc.loadGeneration;
    _scrollBlock = 0;
    _session.clearTypingHistory();
    _lastCanUndoTyping = false;
    _setTextValue(
      TextEditingValue(
        text: _prettyFor(document),
        selection: const TextSelection.collapsed(offset: 0),
      ),
    );
    _text.lines.collapsed.clear();
    _refreshSearchSilently();
  }

  void _revertDraft() {
    _startDraft();
    _error = null;
  }

  /// A draft still carrying the source document's JSON (formatting aside)
  /// has no unsaved changes, so it may silently follow external edits
  /// instead of going stale.
  bool _isPristine(JsonDocument source) {
    final draft = _text.text;
    final indent = _codeIndent;
    final cached = _pristineCache;
    if (cached != null &&
        identical(cached.source, source) &&
        cached.indent == indent &&
        (identical(cached.draft, draft) || cached.draft == draft)) {
      return cached.result;
    }
    bool result;
    if (draft == _prettyFor(source)) {
      result = true;
    } else {
      try {
        result = jsonEncode(jsonDecode(draft)) == _compactFor(source);
      } on FormatException {
        result = false;
      } on JsonUnsupportedObjectError {
        result = false;
      }
    }
    _pristineCache = (
      source: source,
      draft: draft,
      indent: indent,
      result: result,
    );
    return result;
  }

  void _onDocumentChanged() {
    if (!mounted || _applying || widget.readOnly) return;
    final draftSource = _draftSource;
    final document = _doc.document;
    if (draftSource == null || identical(draftSource, document)) return;
    // A fresh load is a new document identity: prior drafts and local
    // history never carry across it (and are never overwrite candidates).
    if (_draftLoadGeneration != null &&
        _doc.loadGeneration != _draftLoadGeneration) {
      _session.resetForNewLoad();
      setState(_revertDraft);
      _saveDraft();
      return;
    }
    // A diverged draft stays stale/conflicting (see build); Revert or the
    // confirmed overwrite resolves it. A pristine draft follows silently.
    if (!_isPristine(draftSource)) return;
    setState(_revertDraft);
    _saveDraft();
  }

  void _processDraft({bool? pretty, bool overwrite = false}) {
    final strings = _resolveStrings(context);
    final doc = _doc;
    if (widget.readOnly) return;
    final freshLoad =
        _draftLoadGeneration != null &&
        doc.loadGeneration != _draftLoadGeneration;
    if (freshLoad) return;
    final stale = _draftSource != doc.document;
    if (pretty == null && stale && !overwrite) return;
    final Object? decoded;
    final String encoded;
    try {
      decoded = jsonDecode(_text.text);
      encoded = pretty == true
          ? JsonEncoder.withIndent(_codeIndent).convert(decoded)
          : jsonEncode(decoded);
    } on FormatException catch (error) {
      final offset = error.offset ?? 0;
      final before = _text.text.substring(0, offset);
      final line = '\n'.allMatches(before).length + 1;
      final column = offset - before.lastIndexOf('\n');
      _text.selection = TextSelection.collapsed(offset: offset);
      _focus.requestFocus();
      setState(() => _error = '${strings.invalidJson} ($line:$column)');
      _saveDraft();
      return;
    } on JsonUnsupportedObjectError {
      setState(() => _error = strings.edit.invalidNumber);
      _saveDraft();
      return;
    }
    if (pretty != null) {
      // Format/Minify operate on local draft text only, including stale
      // drafts; they never touch the document.
      _session.recordTypingUndo(_text.value);
      _scrollBlock = 0;
      _text.lines.collapsed.clear();
      _setTextValue(
        TextEditingValue(
          text: encoded,
          selection: const TextSelection.collapsed(offset: 0),
        ),
      );
      _refreshSearchSilently();
      _saveDraft();
      setState(() => _error = null);
      _focus.requestFocus();
      return;
    }
    final root = doc.document.root;
    if (root == null) return;
    if (_compactFor(doc.document) == encoded) {
      _cancel();
      return;
    }
    _applying = true;
    final JsonEditResult result;
    try {
      result = doc.applyEdit(
        JsonSetValueEdit(targetId: root.id, value: decoded),
      );
    } finally {
      _applying = false;
    }
    if (!result.applied) {
      widget.onEditRejected?.call(result);
      setState(
        () => _error =
            result.validation.message ?? strings.edit.errorInvalidValue,
      );
      _saveDraft();
      return;
    }
    // Stay in the editor on the applied document, draft text as typed.
    // Apply resets local typing history; document undo from here is the
    // ordinary scoped fallback.
    setState(() {
      _draftSource = doc.document;
      _draftRevision = doc.contentRevision;
      _draftLoadGeneration = doc.loadGeneration;
      _error = null;
    });
    _session.clearTypingHistory();
    _lastCanUndoTyping = false;
    _saveDraft();
    _focus.requestFocus();
  }

  /// Asks before replacing a changed document with a stale valid draft.
  ///
  /// The overwrite is offered only for valid text in the same load with
  /// history enabled. Revision, permissions, and validation are rechecked
  /// at commit; a revision that moved again refreshes the warning instead
  /// of applying.
  Future<void> _confirmOverwrite() async {
    final strings = _resolveStrings(context);
    final revisionAtPrompt = _doc.contentRevision;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => JsonEditorDialog(
        title: strings.replaceWithDraft,
        body: Text(strings.replaceWithDraftMessage),
        style: JsonEditorTheme.resolve(context, style: widget.style),
        strings: strings,
        onEscape: () => Navigator.of(dialogContext).pop(false),
        actions: [
          JsonEditorDialogAction(
            label: strings.edit.cancel,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          JsonEditorDialogAction(
            label: strings.edit.apply,
            variant: JsonEditorChromeButtonVariant.primary,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || widget.readOnly) return;
    if (_doc.contentRevision != revisionAtPrompt) {
      setState(() => _error = strings.draftOutdated);
      _saveDraft();
      return;
    }
    _processDraft(overwrite: true);
  }

  /// Whether the current draft parses as JSON values.
  bool get _draftIsValidJson {
    final draft = _text.text;
    final cached = _validJsonCache;
    if (cached != null &&
        (identical(cached.draft, draft) || cached.draft == draft)) {
      return cached.result;
    }
    bool result;
    try {
      jsonDecode(draft);
      result = true;
    } on FormatException {
      result = false;
    }
    _validJsonCache = (draft: draft, result: result);
    return result;
  }

  bool get _canUndoTyping => _editing && _session.canUndoTyping;

  bool get _canRedoTyping => _editing && _session.canRedoTyping;

  bool _lastCanUndoTyping = false;

  void _undoTyping() {
    final value = _session.undoTypingTo(_text.value);
    if (value == null) return;
    _setTextValue(value);
    _refreshSearchSilently();
    _saveDraft();
    setState(() {});
    _focus.requestFocus();
  }

  void _redoTyping() {
    final value = _session.redoTypingTo(_text.value);
    if (value == null) return;
    _setTextValue(value);
    _refreshSearchSilently();
    _saveDraft();
    setState(() {});
    _focus.requestFocus();
  }

  /// Handles Enter auto-indent and (opt-in) Tab/Shift+Tab indentation.
  ///
  /// Composing text is always left to the platform editor so IME input is
  /// preserved.
  KeyEventResult _onEditorKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_editing || widget.readOnly) {
      return KeyEventResult.ignored;
    }
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      // IME owns the key while composing: swallow Enter/Tab so the field
      // neither inserts/commits nor moves focus unexpectedly. Returning
      // `ignored` would let the platform editor act on the key.
      final composingKey = event.logicalKey;
      if (composingKey == LogicalKeyboardKey.enter ||
          composingKey == LogicalKeyboardKey.numpadEnter ||
          composingKey == LogicalKeyboardKey.tab) {
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        _isApplyShortcut(event)) {
      // Ctrl+Enter (Cmd+Enter on Apple platforms) applies the draft with
      // the toolbar Apply enablement, and never inserts a newline. This
      // keeps a commit route available when the toolbar is hidden.
      final doc = _doc;
      final freshLoad =
          _draftLoadGeneration != null &&
          doc.loadGeneration != _draftLoadGeneration;
      final stale = _draftSource != doc.document;
      if (!stale && !freshLoad) {
        _processDraft();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _applyEnterIndent();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      if (!widget.options.tabIndents) return KeyEventResult.ignored;
      _applyIndentCommand(outdent: HardwareKeyboard.instance.isShiftPressed);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      // Close the innermost search panel first.
      if (_session.searchVisible) {
        _closeFind();
        return KeyEventResult.handled;
      }
      if (widget.options.tabIndents) {
        // Documented keyboard exit from the editor when Tab is captured.
        FocusScope.of(context).unfocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    return KeyEventResult.ignored;
  }

  /// Replaces the selection with a newline carrying the current line's
  /// indentation, plus one level after an opening bracket outside strings.
  void _applyEnterIndent() {
    final value = _text.value;
    final text = value.text;
    final start = value.selection.start;
    final end = value.selection.end;
    if (start < 0 || end > text.length) return;
    final lines = _text.lines;
    final line = lines.lineAt(start);
    final lineStart = lines.starts[line];
    var indentEnd = lineStart;
    while (indentEnd < text.length &&
        (text.codeUnitAt(indentEnd) == 0x20 ||
            text.codeUnitAt(indentEnd) == 0x09)) {
      indentEnd++;
    }
    final indent = widget.options.autoIndent
        ? text.substring(lineStart, indentEnd)
        : '';
    var extra = '';
    // Scan this line up to the caret with the tolerant quote rules.
    var quoted = false;
    var escaped = false;
    var lastSignificant = -1;
    for (var i = lineStart; i < start; i++) {
      final c = text.codeUnitAt(i);
      if (quoted) {
        if (escaped) {
          escaped = false;
        } else if (c == 0x5C) {
          escaped = true;
        } else if (c == 0x22) {
          quoted = false;
        }
      } else if (c == 0x22) {
        quoted = true;
      } else if (c != 0x20 && c != 0x09) {
        lastSignificant = i;
      }
    }
    if (widget.options.autoIndent &&
        !quoted &&
        lastSignificant >= 0 &&
        (text.codeUnitAt(lastSignificant) == 0x7B ||
            text.codeUnitAt(lastSignificant) == 0x5B)) {
      extra = widget.options.indent;
    }
    final insertion = '\n$indent$extra';
    final newText = text.substring(0, start) + insertion + text.substring(end);
    final caret = start + insertion.length;
    _session.recordTypingUndo(value);
    _setTextValue(
      TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: caret),
      ),
    );
    _refreshSearchSilently();
    _error = null;
    _saveDraft();
    _lastCanUndoTyping = _session.canUndoTyping;
    if (mounted) setState(() {});
  }

  /// Indents or outdents the caret line / touched lines as one undo step.
  void _applyIndentCommand({required bool outdent}) {
    final value = _text.value;
    final text = value.text;
    final selection = value.selection;
    final start = selection.start;
    final end = selection.end;
    if (start < 0 || end > text.length) return;
    final unit = widget.options.indent;
    final lines = _text.lines;

    // Collapsed caret + indent: insert at the caret (standard editor).
    if (!outdent && start == end) {
      final newText = text.substring(0, start) + unit + text.substring(end);
      _session.recordTypingUndo(value);
      _setTextValue(
        TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: start + unit.length),
        ),
      );
      _refreshSearchSilently();
      _error = null;
      _saveDraft();
      _lastCanUndoTyping = _session.canUndoTyping;
      if (mounted) setState(() {});
      return;
    }

    final firstLine = lines.lineAt(start);
    var lastLine = lines.lineAt(end);
    if (end > start && end == lines.starts[lastLine] && lastLine > firstLine) {
      lastLine--;
    }

    // One edit per touched line, applied left to right.
    final edits = <({int pos, int remove, String insert})>[];
    for (var line = firstLine; line <= lastLine; line++) {
      final pos = lines.starts[line];
      if (!outdent) {
        edits.add((pos: pos, remove: 0, insert: unit));
      } else {
        final lineEnd = lines.endOf(line);
        var remove = 0;
        if (pos < lineEnd && text.codeUnitAt(pos) == 0x09) {
          remove = 1;
        } else {
          while (remove < unit.length &&
              pos + remove < lineEnd &&
              text.codeUnitAt(pos + remove) == 0x20) {
            remove++;
          }
        }
        if (remove > 0) edits.add((pos: pos, remove: remove, insert: ''));
      }
    }
    if (edits.isEmpty) return;

    int transform(int offset) {
      var delta = 0;
      for (final edit in edits) {
        if (edit.remove > 0) {
          if (offset >= edit.pos + edit.remove) {
            delta -= edit.remove;
          } else if (offset > edit.pos) {
            delta += edit.pos - offset;
          }
        } else if (edit.pos <= offset) {
          delta += edit.insert.length;
        }
      }
      return offset + delta;
    }

    final buffer = StringBuffer();
    var cursor = 0;
    for (final edit in edits) {
      buffer.write(text.substring(cursor, edit.pos));
      buffer.write(edit.insert);
      cursor = edit.pos + edit.remove;
    }
    buffer.write(text.substring(cursor));
    final newText = buffer.toString();
    final newBase = transform(selection.baseOffset).clamp(0, newText.length);
    final newExtent = transform(selection.extentOffset)
        .clamp(0, newText.length);
    _session.recordTypingUndo(value);
    _setTextValue(
      TextEditingValue(
        text: newText,
        selection: TextSelection(baseOffset: newBase, extentOffset: newExtent),
      ),
    );
    _refreshSearchSilently();
    _error = null;
    _saveDraft();
    _lastCanUndoTyping = _session.canUndoTyping;
    if (mounted) setState(() {});
  }

  /// The text Code search runs over: the draft while editing (including
  /// invalid text), otherwise the generated read-only source.
  String get _searchSource => _editing ? _text.text : _prettyText;

  /// Recomputes matches against the current source without notifying
  /// (build-time use).
  void _refreshSearchSilently() {
    _session.updateSearch(
      query: _session.searchQuery,
      options: _session.searchOptions,
      source: _searchSource,
      notify: false,
    );
  }

  /// Opens the Find panel (optionally with the replace row) and focuses it.
  void _openFind({bool replace = false}) {
    final wasVisible = _session.searchVisible;
    _session.setSearchVisible(true);
    if (replace && _editing && !widget.readOnly) _replaceExpanded = true;
    if (!wasVisible) widget.onSearchVisibilityChanged?.call(true);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_session.searchVisible) return;
      if (_replaceExpanded) {
        _replaceFocus.requestFocus();
      } else {
        _searchFocus.requestFocus();
        _searchText.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _searchText.text.length,
        );
      }
    });
  }

  /// Closes the Find panel, clearing the query, and restores editor focus.
  void _closeFind() {
    if (!_session.searchVisible) return;
    _session.setSearchVisible(false);
    _session.updateSearch(
      query: '',
      options: _session.searchOptions,
      source: _searchSource,
      resetCurrent: true,
    );
    _searchText.clear();
    _replaceExpanded = false;
    widget.onSearchVisibilityChanged?.call(false);
    setState(() {});
    if (_editing) {
      _focus.requestFocus();
    } else {
      _searchFocus.unfocus();
    }
  }

  void _onFindQuery(String query) {
    _session.updateSearch(
      query: query,
      options: _session.searchOptions,
      source: _searchSource,
      resetCurrent: true,
    );
    setState(() {});
    _revealCurrentMatch();
  }

  void _onFindOptions(JsonSearchOptions options) {
    _session.updateSearch(
      query: _session.searchQuery,
      options: options,
      source: _searchSource,
      resetCurrent: true,
    );
    setState(() {});
    _revealCurrentMatch();
  }

  void _nextFindMatch() {
    _session.nextSearchMatch();
    setState(() {});
    _revealCurrentMatch();
  }

  void _previousFindMatch() {
    _session.previousSearchMatch();
    setState(() {});
    _revealCurrentMatch();
  }

  /// Replaces the active match in the draft only (one typing-undo step).
  int _replaceCurrentFromFind(String replacement) {
    if (widget.readOnly || !_editing) return 0;
    final result = replaceTextMatchAt(
      _text.text,
      _session.searchQuery,
      replacement,
      _session.searchOptions,
      _session.currentSearchMatchIndex,
    );
    if (result == null) return 0;
    _session.recordTypingUndo(_text.value);
    _setTextValue(
      TextEditingValue(
        text: result.text,
        selection: TextSelection.collapsed(offset: result.end),
      ),
    );
    _session.updateSearch(
      query: _session.searchQuery,
      options: _session.searchOptions,
      source: result.text,
    );
    _saveDraft();
    setState(() {});
    _revealCurrentMatch();
    return 1;
  }

  /// Replaces every match in the draft from one snapshot (one undo step).
  int _replaceAllFromFind(String replacement) {
    if (widget.readOnly || !_editing) return 0;
    final result = replaceAllTextMatches(
      _text.text,
      _session.searchQuery,
      replacement,
      _session.searchOptions,
    );
    if (result.error != null || result.count == 0) return 0;
    final selection = _text.selection;
    final newBase = mapOffsetThroughReplacements(
      selection.baseOffset,
      result.replacements,
    ).clamp(0, result.text.length);
    final newExtent = mapOffsetThroughReplacements(
      selection.extentOffset,
      result.replacements,
    ).clamp(0, result.text.length);
    _session.recordTypingUndo(_text.value);
    _setTextValue(
      TextEditingValue(
        text: result.text,
        selection: TextSelection(baseOffset: newBase, extentOffset: newExtent),
      ),
    );
    _session.updateSearch(
      query: _session.searchQuery,
      options: _session.searchOptions,
      source: result.text,
    );
    _saveDraft();
    setState(() {});
    // No reveal-to-match here: the mapped caret/selection stays on the
    // same logical text the user was editing.
    return result.count;
  }

  /// Opens only the folds enclosing the active match and scrolls both
  /// axes to it (editor caret and scroll, or viewer controllers).
  void _revealCurrentMatch() {
    final match = _session.currentSearchMatch;
    if (match == null) return;
    if (_editing) {
      final lines = _text.lines;
      lines.collapsed.removeWhere((line) {
        final fold = lines.folds[line]!;
        return match.start < fold.end && match.end > fold.start;
      });
      _setTextValue(
        _text.value.copyWith(
          selection: TextSelection(
            baseOffset: match.start,
            extentOffset: match.end,
          ),
        ),
      );
      _saveDraft();
      final line = _text.lines.lineAt(match.start);
      final display = _text.lines.visible.indexOf(line);
      final column = match.start - _text.lines.starts[line];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _jumpReveal(
          _editorScroll,
          display * _codeLineHeight,
          _editorHScroll,
          column * _charAdvance,
        );
      });
      return;
    }
    final lines = _viewer;
    lines.collapsed.removeWhere((line) {
      final fold = lines.folds[line]!;
      return match.start < fold.end && match.end > fold.start;
    });
    setState(() {});
    final line = lines.lineAt(match.start);
    final column = match.start - lines.starts[line];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final display = _viewer.visible.indexOf(line);
      if (display < 0) return;
      _jumpReveal(
        _viewerVScroll,
        display * _codeLineHeight,
        _viewerHScroll,
        column * _charAdvance,
      );
    });
  }

  void _jumpReveal(
    ScrollController vertical,
    double y,
    ScrollController horizontal,
    double x,
  ) {
    if (vertical.hasClients) {
      final position = vertical.position;
      final target = y - position.viewportDimension * 0.35;
      vertical.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }
    if (horizontal.hasClients) {
      final position = horizontal.position;
      horizontal.jumpTo(
        (x - 40).clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }
  }

  /// Pane-level `Ctrl`/`Cmd`+`F` and replace-shortcut handling.
  KeyEventResult _onPaneKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !widget.enableSearchShortcut) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (!widget.readOnly && _isReplaceShortcut(event)) {
      _openFind(replace: true);
      return KeyEventResult.handled;
    }
    if ((keyboard.isControlPressed || keyboard.isMetaPressed) &&
        event.logicalKey == LogicalKeyboardKey.keyF) {
      if (_session.searchVisible) {
        _closeFind();
      } else {
        _openFind();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Whether [event] is the editor's Apply shortcut: `Ctrl`+`Enter`, or
  /// `Cmd`+`Enter` on Apple platforms.
  bool _isApplyShortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final platform = Theme.of(context).platform;
    final apple =
        platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
    return apple ? keyboard.isMetaPressed : keyboard.isControlPressed;
  }

  bool _isReplaceShortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final platform = Theme.of(context).platform;
    final apple =
        platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
    if (apple) {
      return key == LogicalKeyboardKey.keyF &&
          keyboard.isMetaPressed &&
          keyboard.isAltPressed;
    }
    return key == LogicalKeyboardKey.keyH && keyboard.isControlPressed;
  }

  /// Keyboard undo, routed exactly like the toolbar so the editor's native
  /// undo history never becomes a second source of truth.
  void _keyboardUndo() {
    if (widget.readOnly || !_editing) return;
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    _toolbarUndo();
  }

  /// Keyboard redo, mirroring [_keyboardUndo].
  void _keyboardRedo() {
    if (widget.readOnly || !_editing) return;
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    _toolbarRedo();
  }

  /// Scoped undo: draft typing first while it diverges from its baseline,
  /// otherwise document history. Never falls through in one command.
  void _toolbarUndo() {
    if (widget.readOnly) return;
    if (_canUndoTyping) {
      _undoTyping();
      return;
    }
    _doc.undo();
  }

  /// Scoped redo, mirroring [_toolbarUndo].
  void _toolbarRedo() {
    if (widget.readOnly) return;
    if (_canRedoTyping) {
      _redoTyping();
      return;
    }
    _doc.redo();
  }

  /// Discards draft changes and reverts to the current document, staying
  /// in the editor.
  void _cancel() {
    setState(_revertDraft);
    _saveDraft();
    _focus.requestFocus();
  }

  Future<void> _copyJson() async {
    var success = true;
    try {
      await Clipboard.setData(
        ClipboardData(text: _editing ? _text.text : _prettyText),
      );
    } on PlatformException {
      success = false;
    }
    if (success) {
      widget.onJsonCopied?.call(_editing ? _text.text : _prettyText);
      if (mounted && MediaQuery.supportsAnnounceOf(context)) {
        unawaited(
          SemanticsService.sendAnnouncement(
            View.of(context),
            _resolveStrings(context).copied,
            Directionality.of(context),
          ),
        );
      }
    }
    if (!mounted) return;
    _copyTimer?.cancel();
    setState(() => _copySucceeded = success);
    _copyTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copySucceeded = null);
    });
  }

  Widget _toolbar(
    BuildContext context,
    JsonEditorStrings strings,
    JsonEditorStyle style,
    bool stale,
  ) {
    final doc = _doc;
    final freshLoad =
        _draftLoadGeneration != null &&
        doc.loadGeneration != _draftLoadGeneration;
    final commands = <JsonEditorCommand>[
      JsonEditorCommand(
        id: 'find',
        label: strings.find,
        icon: Icons.search_rounded,
        toggle: true,
        selected: _session.searchVisible,
        onInvoke: _openFind,
      ),
      JsonEditorCommand(
        id: 'copy',
        label: _copySucceeded == false ? strings.copyFailed : strings.copyJson,
        icon: _copySucceeded == false
            ? Icons.error_outline
            : Icons.copy_rounded,
        copied: _copySucceeded == true,
        onInvoke: _copyJson,
      ),
      if (_editing) ...[
        JsonEditorCommand(
          id: 'format',
          label: strings.formatJson,
          icon: Icons.format_align_left_rounded,
          enabled: !freshLoad,
          onInvoke: () => _processDraft(pretty: true),
        ),
        JsonEditorCommand(
          id: 'minify',
          label: strings.minifyJson,
          icon: Icons.compress_rounded,
          enabled: !freshLoad,
          onInvoke: () => _processDraft(pretty: false),
        ),
        JsonEditorCommand(
          id: 'revert',
          label: strings.revert,
          icon: Icons.close_rounded,
          onInvoke: _cancel,
        ),
        JsonEditorCommand(
          id: 'apply',
          label: strings.edit.apply,
          icon: Icons.check_rounded,
          primary: true,
          enabled: !stale && !freshLoad,
          onInvoke: () => _processDraft(),
        ),
      ],
    ];
    final diverged =
        _editing && _draftSource != null && !_isPristine(_draftSource!);
    final defaultToolbar = JsonEditorToolbar(
      document: doc,
      readOnly: widget.readOnly,
      commands: commands,
      canUndo: !widget.readOnly && (_canUndoTyping || doc.canUndo),
      canRedo: !widget.readOnly && (_canRedoTyping || doc.canRedo),
      onUndo: _toolbarUndo,
      onRedo: _toolbarRedo,
      undoTooltip: _canUndoTyping ? strings.undoTyping : null,
      redoTooltip: null,
      isDirty: doc.isDirty,
      statusMessage: diverged ? strings.pendingDraft : null,
      style: style,
      strings: strings,
      narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
    );
    final builder = widget.toolbarBuilder;
    if (builder == null) return defaultToolbar;
    return builder(
      context,
      JsonEditorToolbarDetails(
        document: doc,
        readOnly: widget.readOnly,
        undo: _toolbarUndo,
        redo: _toolbarRedo,
        canUndo: !widget.readOnly && (_canUndoTyping || doc.canUndo),
        canRedo: !widget.readOnly && (_canRedoTyping || doc.canRedo),
        isDirty: doc.isDirty,
        markClean: doc.markClean,
        statusMessage: diverged ? strings.pendingDraft : null,
        commands: commands,
        style: style,
        strings: strings,
      ),
      defaultToolbar,
    );
  }

  /// Compact commit/discard strip shown in place of the toolbar when
  /// [JsonCode.showToolbar] is false but the draft diverges (or is stale):
  /// only Revert and Apply, with the same enablement and strings as the
  /// full toolbar. The confirmed Replace-with-draft overwrite lives in the
  /// stale-draft notice instead.
  /// Suppressing the toolbar must never strand a draft with no accessible
  /// route to commit or discard it.
  Widget _commitStrip(
    BuildContext context,
    JsonEditorStrings strings,
    JsonEditorStyle style,
    bool stale,
  ) {
    final doc = _doc;
    final freshLoad =
        _draftLoadGeneration != null &&
        doc.loadGeneration != _draftLoadGeneration;
    final diverged =
        _editing && _draftSource != null && !_isPristine(_draftSource!);
    return JsonEditorToolbar(
      key: const ValueKey('jsonCodeCommitStrip'),
      readOnly: true,
      canUndo: false,
      canRedo: false,
      isDirty: false,
      statusMessage: diverged ? strings.pendingDraft : null,
      commands: [
        JsonEditorCommand(
          id: 'revert',
          label: strings.revert,
          icon: Icons.close_rounded,
          onInvoke: _cancel,
        ),
        JsonEditorCommand(
          id: 'apply',
          label: strings.edit.apply,
          icon: Icons.check_rounded,
          primary: true,
          enabled: !stale && !freshLoad,
          onInvoke: () => _processDraft(),
        ),
      ],
      style: style,
      strings: strings,
      narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
    );
  }

  /// Shared status bar: caret position (edit mode), JSON validity, and
  /// line count. Reads the live editor buffer without restructuring it:
  /// caret/validity come from `_text`/`_draftIsValidJson` while editing
  /// and from the viewer lines otherwise.
  Widget _buildStatusBar(JsonEditorStrings strings, JsonEditorStyle style) {
    return ListenableBuilder(
      listenable: _text,
      builder: (context, _) {
        final editing = _editing;
        final lines = editing ? _text.lines : _viewer;
        final lineCount = lines.starts.length;
        int? caretLine;
        int? caretColumn;
        if (editing) {
          final offset = _text.selection.extentOffset.clamp(
            0,
            _text.text.length,
          );
          final line = lines.lineAt(offset);
          caretLine = line + 1;
          caretColumn = offset - lines.starts[line] + 1;
        }
        final valid = editing ? _draftIsValidJson : true;
        final chrome = JsonEditorChromeMetrics.from(style.metrics);
        final foreground = style.palette.foreground ?? style.palette.bracket;
        final errorColor =
            style.palette.error ?? Theme.of(context).colorScheme.error;
        final defaultStatusBar = JsonEditorStatusBar(
          key: const ValueKey('jsonCodeStatusBar'),
          style: style,
          content: [
            if (caretLine != null) ...[
              Flexible(
                child: JsonEditorStatusBarText(
                  strings.codeLineColumn(line: caretLine, column: caretColumn!),
                  style: style,
                ),
              ),
              const SizedBox(width: 12),
            ],
            Icon(
              valid ? Icons.check_circle_outline_rounded : style.icons.error,
              size: chrome.iconSize,
              color: valid ? foreground.withValues(alpha: 0.8) : errorColor,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: JsonEditorStatusBarText(
                valid ? strings.validJson : strings.invalidJson,
                style: style,
                color: valid ? null : errorColor,
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: JsonEditorStatusBarText(
                strings.codeLineCount(lineCount),
                style: style,
              ),
            ),
          ],
        );
        final builder = widget.statusBarBuilder;
        if (builder == null) return defaultStatusBar;
        return builder(
          context,
          JsonCodeStatusBarDetails(
            session: _session,
            caretLine: caretLine,
            caretColumn: caretColumn,
            isValid: valid,
            lineCount: lineCount,
            style: style,
            strings: strings,
          ),
          defaultStatusBar,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    return Theme(
      data: jsonEditorMaterialTheme(context, style),
      child: JsonDocumentHost(
        document: widget.document,
        data: widget.data,
        maxParseDepth: widget.maxParseDepth,
        maxParseNodes: widget.maxParseNodes,
        parseInIsolate: widget.parseInIsolate,
        parseNestedJsonStrings: widget.parseNestedJsonStrings,
        nestedJsonStringMaxLength: widget.nestedJsonStringMaxLength,
        onChanged: widget.onChanged,
        validator: widget.validator,
        schema: widget.schema,
        strings: widget.strings,
        loadingBuilder: widget.loadingBuilder,
        errorBuilder: widget.errorBuilder,
        builder: (context, document) {
          _bindDocument(document);
          return _buildThemed(context);
        },
      ),
    );
  }

  Widget _buildThemed(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final strings = _resolveStrings(context);
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final baseTextStyle = TextStyle(
      fontFamily: style.metrics.fontFamily ?? 'monospace',
      fontFamilyFallback: style.metrics.fontFamilyFallback,
      fontSize: style.metrics.fontSize,
      height: 1.65,
      letterSpacing: 0,
      color: foreground,
    );

    return ListenableBuilder(
      listenable: Listenable.merge([
        _doc.documentListenable,
        _doc.metadataListenable,
        _session,
      ]),
      builder: (context, _) {
        final document = _doc.document;
        if (document.root == null) {
          return widget.emptyBuilder?.call(context) ??
              Center(
                child: Text(
                  strings.emptyTitle,
                  style: TextStyle(color: foreground.withValues(alpha: 0.7)),
                ),
              );
        }
        _text.theme = style;
        if (!_editing && _indexedDocument != document) {
          final beforeMatches = _session.searchMatches;
          final beforeError = _session.searchError;
          final beforeCurrent = _session.currentSearchMatchIndex;
          _indexedDocument = document;
          _viewer = _CodeLines(_prettyText);
          _refreshSearchSilently();
          final matchesChanged =
              !_sameCodeMatches(beforeMatches, _session.searchMatches) ||
              beforeError != _session.searchError ||
              beforeCurrent != _session.currentSearchMatchIndex;
          if (matchesChanged) _scheduleDerivedNotify(_session);
        }
        final stale = _editing && _draftSource != document;
        final diverged =
            _editing && _draftSource != null && !_isPristine(_draftSource!);
        final error = stale ? strings.draftOutdated : _error;
        final freshLoad =
            _draftLoadGeneration != null &&
            _doc.loadGeneration != _draftLoadGeneration;
        final showOverwrite =
            _editing &&
            stale &&
            !freshLoad &&
            !widget.readOnly &&
            _draftIsValidJson &&
            _doc.maxHistoryEntries > 0;
        return Focus(
          canRequestFocus: false,
          onKeyEvent: _onPaneKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showToolbar)
                _toolbar(context, strings, style, stale)
              else if (_editing && !widget.readOnly && (stale || diverged))
                _commitStrip(context, strings, style, stale),
              if (_session.searchVisible)
                Builder(
                  builder: (context) {
                    final defaultSearchBar = JsonFindBar(
                      query: _session.searchQuery,
                      options: _session.searchOptions,
                      error: _session.searchError,
                      totalMatches: _session.searchMatchCount,
                      currentMatchIndex: _session.currentSearchMatchIndex,
                      onQueryChanged: _onFindQuery,
                      onOptionsChanged: _onFindOptions,
                      onPreviousMatch: _previousFindMatch,
                      onNextMatch: _nextFindMatch,
                      onClose: _closeFind,
                      enableReplace: _editing && !widget.readOnly,
                      replaceExpanded: _replaceExpanded,
                      onReplaceExpandedChanged: (value) =>
                          setState(() => _replaceExpanded = value),
                      onReplace: _replaceCurrentFromFind,
                      onReplaceAll: _replaceAllFromFind,
                      canReplace:
                          _editing &&
                          !widget.readOnly &&
                          _session.searchMatchCount > 0,
                      canReplaceAll:
                          _editing &&
                          !widget.readOnly &&
                          _session.searchMatchCount > 0,
                      hintText: strings.codeSearchHint,
                      style: style,
                      strings: strings,
                      textController: _searchText,
                      focusNode: _searchFocus,
                      replaceController: _replaceText,
                      replaceFocusNode: _replaceFocus,
                    );
                    final builder = widget.searchBarBuilder;
                    return builder?.call(
                          context,
                          JsonCodeSearchBarDetails(
                            session: _session,
                            focusNode: _searchFocus,
                            replaceFocusNode: _replaceFocus,
                            close: _closeFind,
                            style: style,
                            strings: strings,
                            enableReplace: _editing && !widget.readOnly,
                            isReplaceExpanded: _replaceExpanded,
                            setReplaceExpanded: (value) =>
                                setState(() => _replaceExpanded = value),
                          ),
                          defaultSearchBar,
                        ) ??
                        defaultSearchBar;
                  },
                ),
              if (error != null)
                JsonEditorNotice(
                  message: error,
                  severity: stale
                      ? JsonEditorNoticeSeverity.warning
                      : JsonEditorNoticeSeverity.error,
                  messageKey: const ValueKey('jsonCodeError'),
                  onDismiss: stale ? null : () => setState(() => _error = null),
                  actions: [
                    if (showOverwrite)
                      JsonEditorChromeButton(
                        icon: Icons.warning_amber_rounded,
                        label: strings.replaceWithDraft,
                        tooltip: strings.replaceWithDraft,
                        variant: JsonEditorChromeButtonVariant.destructive,
                        onPressed: _confirmOverwrite,
                        style: style,
                      ),
                  ],
                  style: style,
                  strings: strings,
                ),
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: _editing
                      ? ListenableBuilder(
                          listenable: _text,
                          builder: (context, _) => _buildLines(
                            _text.lines,
                            baseTextStyle,
                            foreground,
                            strings,
                            style,
                          ),
                        )
                      : _buildLines(
                          _viewer,
                          baseTextStyle,
                          foreground,
                          strings,
                          style,
                        ),
                ),
              ),
              if (widget.showStatusBar) _buildStatusBar(strings, style),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLines(
    _CodeLines lines,
    TextStyle base,
    Color foreground,
    JsonEditorStrings strings,
    JsonEditorStyle theme,
  ) {
    final visible = lines.visible;
    final strut = StrutStyle.fromTextStyle(base, forceStrutHeight: true);
    final painter = TextPainter(
      text: TextSpan(text: 'M', style: base),
      strutStyle: strut,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final advance = painter.width;
    final lineHeight = painter.height;
    painter.dispose();
    _charAdvance = advance;
    _codeLineHeight = lineHeight;
    if (_editing) {
      final matches = _session.searchMatches;
      final currentIndex = _session.currentSearchMatchIndex;
      _text.matchRanges = [
        for (var i = 0; i < matches.length; i++)
          (
            start: matches[i].start,
            end: matches[i].end,
            current: i == currentIndex,
          ),
      ];
    }
    final guideStyle = widget.options.indentGuideStyle;
    final guidesOn = widget.options.showIndentGuides && guideStyle.visible;
    final guideColor = guideStyle.color ?? foreground.withValues(alpha: 0.18);
    final gutter = lines.starts.length.toString().length * advance + 42;
    final current = _editing ? lines.lineAt(_text.selection.extentOffset) : -1;
    final muted = foreground.withValues(alpha: 0.62);
    final border = foreground.withValues(alpha: 0.12);
    var longest = 0;
    for (final i in visible) {
      final count = lines.collapsed.contains(i)
          ? lines.lineText(i).length
          : lines.endOf(i) - lines.starts[i];
      longest = math.max(count, longest);
    }

    Widget marker(int line) {
      final collapsed = lines.collapsed.contains(line);
      final foldable = lines.folds.containsKey(line);
      final number = Text(
        '${line + 1}',
        style: base.copyWith(color: current == line ? foreground : muted),
      );
      final body = Container(
        width: gutter,
        height: lineHeight,
        decoration: BoxDecoration(
          color: current == line ? foreground.withValues(alpha: 0.09) : null,
          border: Border(right: BorderSide(color: border)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ExcludeSemantics(child: number),
            SizedBox(
              width: 29,
              child: foldable
                  ? Icon(
                      collapsed
                          ? Icons.chevron_right_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: collapsed ? foreground : muted,
                    )
                  : null,
            ),
          ],
        ),
      );
      if (!foldable) return body;
      return Tooltip(
        message:
            '${collapsed ? strings.expandSubtree : strings.collapseSubtree} · ${line + 1}',
        child: InkWell(
          key: ValueKey('jsonCodeFold-$line'),
          onTap: () {
            if (_editing) {
              _text.toggle(line);
              _focus.requestFocus();
            } else {
              setState(() {
                if (!lines.collapsed.remove(line)) lines.collapsed.add(line);
              });
            }
          },
          child: body,
        ),
      );
    }

    final textWidth = longest * advance + 36;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!_editing) {
          return JsonEditorViewport(
            width: math.max(textWidth + gutter, constraints.maxWidth),
            horizontalController: _viewerHScroll,
            verticalController: _viewerVScroll,
            listKey: const ValueKey('jsonCodeList'),
            showScrollbar: widget.showScrollbar,
            thumbVisibility: widget.scrollbarThumbVisibility,
            rowHeight: lineHeight.ceilToDouble(),
            count: visible.length,
            buildRow: (context, index) {
              final line = visible[index];
              final row = Row(
                children: [
                  marker(line),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: _applyMatchHighlights(
                          _highlight(lines.lineText(line), theme),
                          _viewerLineRanges(
                            lines,
                            line,
                            _session.searchMatches,
                            _session.currentSearchMatchIndex,
                          ),
                          theme,
                        ),
                        style: base,
                      ),
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ],
              );
              if (!guidesOn) return row;
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      key: const ValueKey('jsonCodeIndentGuides'),
                      painter: _CodeGuidePainter(
                        segments: _codeGuideSegments(
                          lines,
                          [line],
                          lineHeight: lineHeight,
                          advance: advance,
                          indentSpaces: widget.options.indentSpaces,
                          textX: gutter + 10,
                          firstDisplayIndex: index,
                        ),
                        pattern: guideStyle.pattern,
                        color: guideColor,
                        width: guideStyle.width,
                      ),
                    ),
                  ),
                  row,
                ],
              );
            },
          );
        }
        _lineHeight = lineHeight;
        final first = (64 * (_scrollBlock - 1)).clamp(0, visible.length - 1);
        final last = first + 192 + (constraints.maxHeight / lineHeight).ceil();
        final windowed = visible.length >= 400;
        _text.firstColored = windowed ? lines.starts[visible[first]] : 0;
        _text.lastColored = windowed && last < visible.length
            ? lines.starts[visible[last]]
            : lines.source.length;
        final field = CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                _keyboardUndo,
            const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
                _keyboardUndo,
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              control: true,
              shift: true,
            ): _keyboardRedo,
            const SingleActivator(
              LogicalKeyboardKey.keyZ,
              meta: true,
              shift: true,
            ): _keyboardRedo,
            const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                _keyboardRedo,
            const SingleActivator(LogicalKeyboardKey.keyY, meta: true):
                _keyboardRedo,
          },
          child: TextField(
            key: const ValueKey('jsonCodeField'),
            controller: _text,
            scrollController: _editorScroll,
            focusNode: _focus,
            autofocus: widget.autofocus,
            autocorrect: false,
            enableSuggestions: false,
            smartQuotesType: SmartQuotesType.disabled,
            smartDashesType: SmartDashesType.disabled,
            expands: true,
            maxLines: null,
            minLines: null,
            style: base,
            strutStyle: strut,
            keyboardType: TextInputType.multiline,
            textAlignVertical: TextAlignVertical.top,
            decoration: null,
            onChanged: (_) {
              _saveDraft();
              if (_error != null) setState(() => _error = null);
            },
          ),
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: gutter,
              child: ListenableBuilder(
                listenable: _editorScroll,
                builder: (context, _) {
                  final offset = _editorScroll.hasClients
                      ? _editorScroll.offset
                      : 0.0;
                  final first = math.max(0, (offset / lineHeight).floor());
                  final last = math.min(
                    visible.length,
                    ((offset + constraints.maxHeight) / lineHeight).ceil(),
                  );
                  return Stack(
                    children: [
                      for (var i = first; i < last; i++)
                        Positioned(
                          top: i * lineHeight - offset,
                          child: marker(visible[i]),
                        ),
                    ],
                  );
                },
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _editorHScroll,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: math.max(textWidth, constraints.maxWidth - gutter),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Focus(
                      onKeyEvent: _onEditorKey,
                      child: Stack(
                        children: [
                          if (guidesOn)
                            Positioned.fill(
                              child: CustomPaint(
                                key: const ValueKey('jsonCodeIndentGuides'),
                                painter: _CodeGuidePainter(
                                  segments: _codeGuideSegments(
                                    lines,
                                    visible,
                                    lineHeight: lineHeight,
                                    advance: advance,
                                    indentSpaces: widget.options.indentSpaces,
                                    textX: 0,
                                  ),
                                  pattern: guideStyle.pattern,
                                  color: guideColor,
                                  width: guideStyle.width,
                                ),
                              ),
                            ),
                          field,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
