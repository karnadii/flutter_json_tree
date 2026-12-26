import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_code_session.dart';
import '../controller/json_pane_binding.dart';
import '../controller/json_document_controller.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_decoder.dart';
import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_duplicate_key.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_encoder.dart';
import '../core/json_number.dart';
import '../core/json_search_options.dart';
import '../core/text_boundaries.dart';
import '../core/text_search.dart';
import '../l10n/json_tree_strings.dart';
import '../painters/scrollbar_match_painter.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_editor_guide_style.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_theme.dart';
import 'code_perf_counters.dart';
import 'json_document_host.dart';
import 'json_editor_options.dart';
import 'json_find_bar.dart';
import 'json_editor_toolbar.dart';
import 'json_editor_viewport.dart';
import 'chrome/json_duplicate_keys_notice.dart';
import 'chrome/json_editor_button.dart';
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
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonCodeOptions(),
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.onEditRejected,
    this.onJsonCopied,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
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
  }) : _dataIsSource = false,
       document = null,
       session = null;

  /// Creates a code pane that parses encoded JSON [source] with internally
  /// owned controllers.
  ///
  /// [source] must be valid JSON text; use the default constructor to show an
  /// already decoded value, including a literal string.
  const JsonCode.source({
    super.key,
    required String source,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonCodeOptions(),
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.onEditRejected,
    this.onJsonCopied,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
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
  }) : data = source,
       _dataIsSource = true,
       document = null,
       session = null;

  /// Creates a code pane driven by externally owned controllers.
  ///
  /// [document] is expected to have data already loaded. When [session] is
  /// omitted, the widget creates (and disposes) an internal session; draft
  /// state then survives widget rebuilds but not unmount. The widget never
  /// loads or disposes caller-owned controllers.
  const JsonCode.controlled({
    super.key,
    required JsonDocumentController document,
    this.session,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonCodeOptions(),
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.onEditRejected,
    this.onJsonCopied,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.autofocus = false,
  }) : document = document, // ignore: prefer_initializing_formals
       data = null,
       _dataIsSource = false,
       loadingBuilder = null,
       errorBuilder = null,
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

  /// Whether [data] holds encoded JSON source rather than a decoded value.
  final bool _dataIsSource;

  /// Externally owned document controller (controlled constructor only).
  final JsonDocumentController? document;

  /// Externally owned code session, or `null` for an internal session.
  final JsonCodeSession? session;

  /// Whether text editing is disabled (viewing, folding, and copying still
  /// work). Defaults to `true`.
  final bool readOnly;

  /// Whole-document editing permission gate.
  ///
  /// Code replaces the whole document, so any non-null gate locks editing
  /// with a `permissionRestricted` failure and an announced reason; per-node
  /// policies cannot be enforced on a whole-document text replacement.
  final JsonEditorCanEdit? canEdit;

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

  /// Persists the document when the user presses the toolbar Save button.
  ///
  /// When set, the default toolbar shows a Save button while the document has
  /// unsaved edits (and is not read-only). The callback receives the document
  /// snapshot; once it completes normally with no edits made meanwhile, the
  /// document is marked clean. Leave `null` to omit the button and manage
  /// persistence yourself with `JsonDocumentController.isDirty` and
  /// `markClean`.
  final JsonEditorSaveCallback? onSave;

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

  /// Whether the built-in search bar slot is available.
  ///
  /// Defaults to `true` (the slot still starts collapsed). When `false`, the
  /// slot is suppressed and its builder is never called; search shortcuts
  /// still update the session's search visibility state and invoke
  /// [onSearchVisibilityChanged] for external chrome.
  final bool showSearchBar;

  /// Whether the panel starts open when the search slot is available.
  ///
  /// Defaults to `false` so the published layout starts collapsed. Set to
  /// `true` for explicitly open search; visibility remains independent of
  /// [showSearchBar].
  final bool initiallySearchVisible;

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
  int? _indexedViewerIndentSpaces;
  _CodeLines? _viewer;
  double _codeLineHeight = 1;

  TextStyle? _metricsBaseStyle;
  TextScaler? _metricsScaler;
  double _metricsAdvance = 8;
  int? _metricsIndentSpaces;
  double _metricsIndentWidth = 0;
  double _metricsLineHeight = 16;
  StrutStyle? _metricsStrut;

  _CodeLines _ensureViewer() => _viewer ??= _CodeLines(_prettyText);

  /// Most visible lines mounted in the edit field at once. Smaller drafts
  /// mount whole; larger ones mount a window around the caret, or around
  /// the viewport once scrolling settles. Kept small so mounting or moving
  /// the window (a full text layout) stays well under a frame.
  static const _kWindowLines = 240;

  /// Most UTF-16 units mounted in the edit field at once.
  ///
  /// The line count alone does not bound a window: a minified draft can be
  /// one line of several megabytes. A window is clamped around the caret to
  /// this budget, so the mounted field never holds the whole document.
  static const _kWindowMaxChars = 64 * 1024;

  /// Source code units kept between the caret and a window edge before the
  /// window re-centers.
  ///
  /// A minified draft is one line, so line-based margins never fire: the
  /// window follows caret and horizontal viewport offsets instead.
  static const _kWindowMarginChars = 512;

  /// Most characters of one line laid out per Code row.
  ///
  /// The horizontal extent still covers the whole line (so scrolling reaches
  /// every column), but only the slice near the horizontal viewport is built
  /// into a paragraph. A multi-megabyte minified line therefore never lays
  /// out as one document-sized paragraph.
  static const _kRenderedLineMaxChars = 8192;

  /// Quantization of the rendered line slice: rows rebuild only when a new
  /// block enters the horizontal viewport, not on every scrolled pixel.
  static const _kRenderedLineBlock = 4096;

  /// Margin between the visible horizontal range and the rendered slice.
  static const _kRenderedLineMargin = 1024;

  /// Effective budgets, overridable by internal perf tests.
  int get _windowMaxChars =>
      JsonCodePerfCounters.windowMaxCharsOverride ?? _kWindowMaxChars;
  int get _renderedLineMaxChars =>
      JsonCodePerfCounters.renderedLineMaxCharsOverride ??
      _kRenderedLineMaxChars;
  int get _renderedLineBlock =>
      JsonCodePerfCounters.renderedLineBlockOverride ?? _kRenderedLineBlock;

  /// Delay after the last scroll event before the window follows the
  /// viewport, so it never moves while a fling is still running.
  static const _kScrollSettleDelay = Duration(milliseconds: 120);

  /// Debounces [_followViewport] after scrolling.
  Timer? _scrollSettleTimer;

  /// Text of the mounted edit window (see [_WindowBuffer]).
  final _window = _WindowBuffer();

  /// Draft source range `[start, end)` shown by [_window]: whole lines, from
  /// the start of its first visible line to the end of its last one.
  int _winStart = 0;
  int _winEnd = 0;

  /// Window text as last synced, to tell user edits from selection moves.
  String _windowSyncedText = '';

  /// Whether a large draft currently mounts its edit field.
  bool _windowActive = false;

  /// Guards the draft/window sync against its own notifications.
  bool _syncingWindow = false;
  bool _editingFromWindow = false;
  bool _windowDirty = true;
  bool _rebaseScheduled = false;

  /// Keeps the window in place on the next sync (Select All selects past
  /// both window edges; the view must not jump to the selection's end).
  bool _keepWindowOnce = false;

  final _viewerVScroll = ScrollController(keepScrollOffset: false);
  final _viewerHScroll = ScrollController(keepScrollOffset: false);

  /// Rendered-slice block for each pane, updated as its horizontal
  /// viewport scrolls (see [_renderedLineBlock]).
  int _viewerSliceBlock = 0;
  int _editorSliceBlock = 0;

  final _searchFocus = FocusNode(debugLabel: 'JsonCode.find');
  final _replaceFocus = FocusNode(debugLabel: 'JsonCode.replace');
  late TextEditingController _searchText;
  late TextEditingController _replaceText;
  bool _replaceExpanded = false;

  JsonDocument? _draftSource;
  bool get _editing => _draftSource != null;

  // Cached encodes and draft checks: toolbar builds run on every scroll
  // block and keystroke, and must not re-encode the whole document.
  final List<({JsonDocument doc, String indent, String text})> _prettySlots =
      [];
  ({JsonDocument source, String draft, String indent, bool result})?
  _pristineCache;

  bool _pristineSnapshotValid = false;
  final Map<int, String> _modifiedValueLines = <int, String>{};
  ({_CodeLines lines, int caretLine, int indentSpaces, _CodeFoldScope? scope})?
  _activeScopeCache;
  ({
    List<JsonTextMatch> matches,
    _CodeLines lines,
    int foldVersion,
    List<int> displayLines,
  })?
  _matchLensCache;

  _CodeFoldScope? _resolveActiveScope(
    _CodeLines lines,
    int caretLine,
    int indentSpaces,
  ) {
    final cached = _activeScopeCache;
    if (cached != null &&
        identical(cached.lines, lines) &&
        cached.caretLine == caretLine &&
        cached.indentSpaces == indentSpaces) {
      return cached.scope;
    }
    final scope = _activeCodeFoldScope(lines, caretLine, indentSpaces);
    _activeScopeCache = (
      lines: lines,
      caretLine: caretLine,
      indentSpaces: indentSpaces,
      scope: scope,
    );
    return scope;
  }

  List<int> _resolveMatchDisplayLines(
    List<JsonTextMatch> matches,
    _CodeLines lines,
  ) {
    if (matches.isEmpty) return const [];
    final cached = _matchLensCache;
    final foldVersion = lines.foldVersion;
    if (cached != null &&
        identical(cached.matches, matches) &&
        identical(cached.lines, lines) &&
        cached.foldVersion == foldVersion) {
      return cached.displayLines;
    }
    final displayLines = <int>[];
    var lastDisplay = -1;
    for (final match in matches) {
      final display = lines.displayIndexOf(lines.lineAt(match.start));
      if (display != lastDisplay) {
        displayLines.add(display);
        lastDisplay = display;
      }
    }
    _matchLensCache = (
      matches: matches,
      lines: lines,
      foldVersion: foldVersion,
      displayLines: displayLines,
    );
    return displayLines;
  }

  final ValueNotifier<int> _chromeVersion = ValueNotifier<int>(0);
  final ValueNotifier<int> _searchVersion = ValueNotifier<int>(0);
  Listenable? _outerListenable;
  late final Listenable _editorBodyListenable = Listenable.merge([
    _text,
    _searchVersion,
  ]);

  bool _chromeEditing = false;
  bool _chromeStale = false;
  bool _chromeStaleValid = false;
  bool _chromeDiverged = false;
  bool _chromeCanUndo = false;
  bool _chromeCanRedo = false;
  String? _chromeError;
  bool _chromeSearchVisible = false;
  String _chromeSearchQuery = '';
  JsonSearchOptions _chromeSearchOptions = JsonSearchOptions.defaults;
  String? _chromeSearchError;
  int _chromeSearchMatchCount = 0;
  int _chromeCurrentMatchIndex = -1;
  List<JsonTextMatch> _lastBodyMatches = const [];
  int _lastBodyMatchIndex = -1;

  /// Decoded compact value of one baseline document, keyed by identity.
  ///
  /// The pristine check compares the decoded draft against this value
  /// instead of re-encoding the draft on every keystroke. Only the current
  /// baseline is kept; a different document replaces it.
  ({JsonDocument source, Object? value})? _baselineValueCache;

  /// One decode per draft text revision, shared by validity, status, and
  /// the pristine (formatting-only) comparison. Only the current revision's
  /// decoded value is kept; syntax-only checks skip building `value` until
  /// needed.
  ({
    String draft,
    bool valid,
    bool hasValue,
    Object? value,
    int? errorOffset,
    int? duplicateKeyOffset,
  })?
  _syntaxCache;
  bool _applying = false;
  bool _draftRestartPending = false;
  String? _error;
  Timer? _copyTimer;
  bool? _copySucceeded;
  final _focus = FocusNode();

  JsonDocumentController? _document;
  JsonDocumentController? _listenedDocument;
  JsonCodeSession? _sessionState;
  JsonCodeSession get _session => _sessionState!;
  JsonPaneBinding? _sessionBinding;
  bool _ownsSession = true;
  bool _bound = false;
  JsonCodeSession? _pendingSessionStateNotify;
  bool _lifecycleSuspended = false;
  int? _draftRevision;
  int? _draftLoadGeneration;
  TextEditingValue _lastTextValue = TextEditingValue.empty;

  /// Whether the last observed draft value was an active IME composition.
  ///
  /// Window edit hints are only valid relative to the immediately previous
  /// value; after a composition the undo base is the pre-composition value.
  bool _lastValueComposing = false;

  /// Last value seen by [_onTextChanged], to distinguish text, selection and
  /// composition updates in the perf counters.
  TextEditingValue _observedValue = TextEditingValue.empty;
  bool _programmaticTextChange = false;

  /// The bound document controller (set by the document host builder).
  JsonDocumentController get _doc => _document!;

  /// Indentation for every pretty-print in this pane.
  String get _codeIndent => widget.options.indent;

  /// Whether a permission gate locks whole-document editing.
  bool get _permissionLocked => widget.canEdit != null;

  /// Whether Code is effectively read-only (explicit or permission-locked).
  bool get _locked => widget.readOnly || _permissionLocked;

  JsonCodeDraftResult _lockedFailure() {
    if (widget.readOnly) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.readOnly);
    }
    return JsonCodeDraftResult.failure(
      JsonCodeDraftFailure.permissionRestricted,
      message: _resolveStrings(context).edit.permissionRestricted,
    );
  }

  // Effective undo/redo: draft typing history first, document history only
  // while a pristine draft is current.
  bool get _effectiveCanUndo {
    if (_locked) return false;
    final doc = _document;
    final source = _draftSource;
    if (doc != null &&
        _editing &&
        (source == null || source != doc.document || !_isPristine(source))) {
      return _canUndoTyping;
    }
    return _canUndoTyping || (doc?.canUndo ?? false);
  }

  bool get _effectiveCanRedo {
    if (_locked) return false;
    final doc = _document;
    final source = _draftSource;
    if (doc != null &&
        _editing &&
        (source == null || source != doc.document || !_isPristine(source))) {
      return _canRedoTyping;
    }
    return _canRedoTyping || (doc?.canRedo ?? false);
  }

  @override
  void didUpdateWidget(JsonCode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) {
      final oldSession = _sessionState;
      if (oldSession != null) {
        _sessionBinding?.release();
        _sessionBinding = null;
        oldSession.removeListener(_onSessionChanged);
        if (_ownsSession) {
          oldSession.dispose();
        } else {
          _scheduleDetachedNotify(oldSession);
        }
      }
      _sessionState = null;
      _ownsSession = widget.session == null;
      _bound = false;
      _searchText.dispose();
      _replaceText.dispose();
      _searchText = TextEditingController();
      _replaceText = TextEditingController();
      _replaceExpanded = false;
      _viewer = null;
    }
    if (oldWidget.readOnly != widget.readOnly ||
        oldWidget.canEdit != widget.canEdit) {
      _scheduleSessionStateNotify();
    }
    if (_locked) {
      if (_draftSource != null) {
        _draftSource = null;
        _error = null;
        _viewer = null;
        _pristineCache = null;
        _pristineSnapshotValid = false;
        _modifiedValueLines.clear();
        // Runs during didUpdateWidget: a detached mode toggle listening to
        // this session must not be marked dirty mid-build, so clear silently
        // and let the post-frame notification update external listeners.
        final session = _sessionState;
        if (session != null) {
          session.clearDraftSilently();
          _text.lines.clearCollapsed();
          _scheduleDerivedNotify(session);
        }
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
        if (!mounted || _locked || !_editing) return;
        setState(_revertDraft);
        _saveDraft();
      });
      return;
    }
    if (oldWidget.readOnly || oldWidget.canEdit != null) {
      if (_draftRestartPending) return;
      _draftRestartPending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _draftRestartPending = false;
        if (!mounted || _locked) return;
        setState(_revertDraft);
        _saveDraft();
        _focusEditor();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _ownsSession = widget.session == null;
    _searchText = TextEditingController();
    _replaceText = TextEditingController();
    // An autofocused editor is about to be typed into: mount its window.
    _windowActive = widget.autofocus;
    _text.addListener(_onTextChanged);
    _window.addListener(_onWindowChanged);
    _focus.addListener(_onEditorFocusChanged);
    _editorScroll.addListener(_onEditorScrolled);
    _editorHScroll.addListener(_onEditorHScrolled);
    _viewerHScroll.addListener(_onViewerHScrolled);
    _lastTextValue = _text.value;
    _observedValue = _text.value;
  }

  /// Whether the draft is too large to keep a whole-draft field mounted.
  ///
  /// Either dimension can exceed the budget: many lines, or one very long
  /// line (a minified draft is a single line).
  bool get _windowed =>
      _text.lines.visibleCount > _kWindowLines ||
      _text.text.length > _windowMaxChars;

  /// Whether the edit field is mounted in this frame.
  bool get _fieldMounted => !_windowed || _windowActive;

  /// Marks the window stale after a draft change that did not come from
  /// the field, and syncs it now unless a build is in progress (the edit
  /// layout syncs dirty windows itself while building).
  void _markWindowDirty() {
    _windowDirty = true;
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      return;
    }
    _syncWindowFromDraft();
  }

  /// Re-centers the window on the caret and copies the draft slice, the
  /// mapped selection and composing range, and the display text into it.
  void _syncWindowFromDraft() {
    _windowDirty = false;
    if (_keepWindowOnce) {
      _keepWindowOnce = false;
    } else {
      JsonCodePerfCounters.time(
        'placeWindow',
        () => _placeWindow(_text.lines, _text.selection),
      );
    }
    _writeWindow();
  }

  /// Chooses window bounds around [selection] (whole draft when small).
  void _placeWindow(_CodeLines lines, TextSelection selection) {
    final length = lines.source.length;
    final extent = selection.isValid
        ? selection.extentOffset.clamp(0, length)
        : 0;
    final visibleCount = lines.visibleCount;
    if (visibleCount <= _kWindowLines && length <= _windowMaxChars) {
      _winStart = 0;
      _winEnd = length;
      return;
    }
    _placeWindowAround(
      lines,
      visibleCount,
      lines.displayIndexOf(lines.lineAt(extent)),
      anchorOffset: extent,
    );
  }

  /// Clamps `[_winStart, _winEnd)` to [_windowMaxChars] around [anchor].
  ///
  /// Boundaries may fall inside a line: the window is an arbitrary source
  /// range, and every offset mapping works on slices. Boundaries are snapped
  /// to grapheme-cluster edges so a mounted field never starts or ends inside
  /// a surrogate pair or combining sequence, and an active composition is
  /// always included whole (see [_writeWindow] for the IME exception).
  void _clampWindowToBudget(int anchor) {
    final source = _text.text;
    var start = _winStart;
    var end = _winEnd;
    if (end - start > _windowMaxChars) {
      start = (anchor - _windowMaxChars ~/ 2).clamp(
        start,
        end - _windowMaxChars,
      );
      end = start + _windowMaxChars;
    }
    start = graphemeBoundaryBefore(source, start);
    end = graphemeBoundaryAfter(source, end);
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      start = math.min(start, graphemeBoundaryBefore(source, composing.start));
      end = math.max(end, graphemeBoundaryAfter(source, composing.end));
    }
    _winStart = start.clamp(0, source.length);
    _winEnd = end.clamp(_winStart, source.length);
  }

  /// Chooses window bounds centered on display row [center] of a draft
  /// larger than the window, then clamps them around [anchorOffset] (the
  /// caret, or the visible range when following the viewport).
  void _placeWindowAround(
    _CodeLines lines,
    int visibleCount,
    int center, {
    int? anchorOffset,
  }) {
    var first = math.max(0, center - _kWindowLines ~/ 2);
    final last = math.min(visibleCount, first + _kWindowLines);
    first = math.max(0, last - _kWindowLines);
    _winStart = lines.starts[lines.visibleLineAt(first)];
    final lastLine = lines.visibleLineAt(last - 1);
    final fold = lines.isCollapsed(lastLine) ? lines.folds[lastLine] : null;
    _winEnd = lines.endOf(fold?.lastLine ?? lastLine);
    _clampWindowToBudget(
      (anchorOffset ?? lines.starts[lines.visibleLineAt(center)]).clamp(
        _winStart,
        _winEnd,
      ),
    );
  }

  /// Writes the draft slice `[_winStart, _winEnd)` into the window field.
  ///
  /// The slice is bounded in UTF-16 units (except while composing: an IME
  /// composition is mounted whole even past the budget, because truncating
  /// or rebasing it would corrupt input; it ends when composition ends).
  /// Display text is sliced directly from the fold mapping, never built for
  /// the whole draft first.
  void _writeWindow() {
    JsonCodePerfCounters.time('writeWindow', _writeWindowImpl);
  }

  void _writeWindowImpl() {
    JsonCodePerfCounters.windowSyncs++;
    final value = _text.value;
    final source = value.text;
    var start = _winStart.clamp(0, source.length);
    var end = _winEnd.clamp(start, source.length);
    final composing = value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      start = math.min(start, graphemeBoundaryBefore(source, composing.start));
      end = math.max(end, graphemeBoundaryAfter(source, composing.end));
    }
    _winStart = start;
    _winEnd = end;
    final slice = source.substring(start, end);
    int local(int offset) => (offset - start).clamp(0, slice.length);
    final selection = value.selection;
    final lines = _text.lines;
    _syncingWindow = true;
    _window
      ..display = lines.hasCollapsed ? lines.displayRange(start, end) : slice
      ..value = TextEditingValue(
        text: slice,
        selection: selection.isValid
            ? TextSelection(
                baseOffset: local(selection.baseOffset),
                extentOffset: local(selection.extentOffset),
                affinity: selection.affinity,
              )
            : const TextSelection.collapsed(offset: 0),
        composing: composing.isValid && !composing.isCollapsed
            ? TextRange(
                start: composing.start - start,
                end: composing.end - start,
              )
            : TextRange.empty,
      );
    _syncingWindow = false;
    _windowSyncedText = slice;
  }

  /// Whether the draft selection reaches outside the mounted window (for
  /// example after Select All on a large draft). Edits are then applied to
  /// the draft directly instead of through the field.
  bool get _selectionBeyondWindow {
    final selection = _text.selection;
    if (!selection.isValid) return false;
    return selection.start < _winStart || selection.end > _winEnd;
  }

  /// Applies field edits and selection moves back onto the draft.
  void _onWindowChanged() {
    JsonCodePerfCounters.time('windowListener', _handleWindowChanged);
  }

  void _handleWindowChanged() {
    if (_syncingWindow || !_editing) return;
    final window = _window.value;
    final draft = _text.value;
    final textChanged = window.text != _windowSyncedText;
    if (!textChanged && _selectionBeyondWindow) {
      // The field shows a clamped slice of a larger selection; keep the
      // draft selection unless the user actually moved the caret.
      final clamped = TextSelection(
        baseOffset: (draft.selection.baseOffset - _winStart).clamp(
          0,
          window.text.length,
        ),
        extentOffset: (draft.selection.extentOffset - _winStart).clamp(
          0,
          window.text.length,
        ),
      );
      if (window.selection.start == clamped.start &&
          window.selection.end == clamped.end) {
        return;
      }
    }
    final source = textChanged
        ? JsonCodePerfCounters.time(
            'draftReplace',
            () => draft.text.replaceRange(_winStart, _winEnd, window.text),
          )
        : draft.text;
    final delta = window.text.length - (_winEnd - _winStart);
    final TextSelection selection;
    if (!window.selection.isValid) {
      selection = draft.selection;
    } else if (textChanged && _selectionBeyondWindow) {
      // The field can only show a clamped projection of a larger selection:
      // keep the draft's selection, mapped through the replaced range,
      // instead of collapsing it to the window.
      final saved = draft.selection;
      int map(int offset) {
        if (offset <= _winStart) return offset;
        if (offset >= _winEnd) return offset + delta;
        return _winStart + (offset - _winStart).clamp(0, window.text.length);
      }

      selection = TextSelection(
        baseOffset: map(saved.baseOffset),
        extentOffset: map(saved.extentOffset),
        affinity: saved.affinity,
      );
    } else {
      selection = TextSelection(
        baseOffset: window.selection.baseOffset + _winStart,
        extentOffset: window.selection.extentOffset + _winStart,
        affinity: window.selection.affinity,
      );
    }
    final composing = window.composing.isValid
        ? TextRange(
            start: window.composing.start + _winStart,
            end: window.composing.end + _winStart,
          )
        : TextRange.empty;
    final previousWindowEnd = _winEnd;
    _winEnd = _winStart + window.text.length;
    _windowSyncedText = window.text;
    _editingFromWindow = true;
    final collapsedBefore = _text.lines.collapsedCount;
    JsonCodePerfCounters.time('windowApplyEdit', () {
      _text.applyEdit(
        TextEditingValue(
          text: source,
          selection: selection,
          composing: composing,
        ),
        start: _winStart,
        end: previousWindowEnd,
      );
    });
    _editingFromWindow = false;
    if (_text.lines.collapsedCount != collapsedBefore) {
      // Moving the caret into a fold opened it: the display text changed.
      _markWindowDirty();
      return;
    }
    if (textChanged && _text.lines.hasCollapsed) {
      _window.display = _text.lines.displayRange(_winStart, _winEnd);
    }
    _scheduleRebaseIfNeeded();
  }

  /// Re-centers the window after the frame when the caret or selection nears
  /// an edge.
  ///
  /// Edges are source offsets, not display lines: on a minified draft the
  /// whole document is one line, so a line-based test would never rebase and
  /// the caret could leave the mounted window.
  void _scheduleRebaseIfNeeded() {
    if (!_windowed || _rebaseScheduled) return;
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    final selection = _text.selection;
    if (!selection.isValid) return;
    final length = _text.text.length;
    final base = selection.baseOffset.clamp(0, length);
    final extent = selection.extentOffset.clamp(0, length);
    final first = math.min(base, extent);
    final last = math.max(base, extent);
    final nearStart = _winStart > 0 && first < _winStart + _kWindowMarginChars;
    final nearEnd = _winEnd < length && last > _winEnd - _kWindowMarginChars;
    final outside = first < _winStart || last > _winEnd;
    if (!nearStart && !nearEnd && !outside) return;
    _rebaseScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rebaseScheduled = false;
      if (!mounted || !_editing) return;
      final composing = _text.value.composing;
      if (composing.isValid && !composing.isCollapsed) return;
      setState(_syncWindowFromDraft);
    });
  }

  /// Restarts the settle timer on every vertical scroll offset change.
  void _onEditorScrolled() {
    if (!_editing || _locked || !_windowed) return;
    _scrollSettleTimer?.cancel();
    _scrollSettleTimer = Timer(_kScrollSettleDelay, _followViewport);
  }

  /// Horizontal counterpart of [_onEditorScrolled].
  ///
  /// Long lines have no line boundary to follow, so horizontal scrolling is
  /// what moves the edit window across a minified draft. It also refreshes
  /// the bounded render slice once a new block enters the viewport.
  void _onEditorHScrolled() {
    final block = _sliceBlockFor(_editorHScroll);
    if (block != _editorSliceBlock && mounted) {
      setState(() => _editorSliceBlock = block);
    }
    if (!_editing || _locked || !_windowed) return;
    _scrollSettleTimer?.cancel();
    _scrollSettleTimer = Timer(_kScrollSettleDelay, _followViewport);
  }

  /// Refreshes the viewer's bounded render slice as it scrolls.
  void _onViewerHScrolled() {
    final block = _sliceBlockFor(_viewerHScroll);
    if (block != _viewerSliceBlock && mounted) {
      setState(() => _viewerSliceBlock = block);
    }
  }

  /// First quantized character block visible in [controller], minus a
  /// margin, so a rendered line slice always covers the viewport.
  int _sliceBlockFor(ScrollController controller) {
    if (!controller.hasClients || _charAdvance <= 0) return 0;
    final first = controller.offset / _charAdvance - _kRenderedLineMargin;
    if (first <= 0) return 0;
    return (first ~/ _renderedLineBlock) * _renderedLineBlock;
  }

  /// Once scrolling settles, mounts the edit window over the rows on
  /// screen (when they are not already inside it), so the next tap or
  /// drag lands on the real field: caret placement and drag selection
  /// work immediately instead of first mounting a field at the tap. The
  /// draft selection is kept even when it is off screen (keys then edit
  /// the draft directly, see [_onBeyondWindowKey]); programmatic window
  /// updates never scroll the caret into view.
  void _followViewport() {
    if (!mounted || !_editing || _locked || !_windowed) return;
    if (!_editorScroll.hasClients || _codeLineHeight <= 0) return;
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    final position = _editorScroll.position;
    if (position.isScrollingNotifier.value) {
      _scrollSettleTimer = Timer(_kScrollSettleDelay, _followViewport);
      return;
    }
    final lines = _text.lines;
    final visibleCount = lines.visibleCount;
    if (visibleCount == 0) return;
    final top = (position.pixels / _codeLineHeight).floor();
    final bottom =
        ((position.pixels + position.viewportDimension) / _codeLineHeight)
            .ceil();
    final first = lines.displayIndexOf(lines.lineAt(_winStart));
    final last = lines.displayIndexOf(lines.lineAt(_winEnd)) + 1;
    final verticallyCovered =
        _windowActive &&
        (first == 0 || top >= first) &&
        (last >= visibleCount || bottom <= last);
    final center = ((top + bottom) ~/ 2).clamp(0, visibleCount - 1);
    final centerLine = lines.visibleLineAt(center);
    // Horizontal coverage is measured relative to the centered visible line's
    // source offsets, so scrolled multi-line drafts compare within that line
    // while single-line minified drafts cover their character offsets.
    final hPosition = _editorHScroll.hasClients
        ? _editorHScroll.position
        : null;
    final horizontalOffset = hPosition?.pixels ?? 0;
    final horizontalExtent = hPosition?.viewportDimension ?? 0;
    final int hStart;
    final int hEnd;
    if (_charAdvance > 0) {
      hStart = (horizontalOffset / _charAdvance).floor();
      hEnd = ((horizontalOffset + horizontalExtent) / _charAdvance).ceil();
    } else {
      hStart = 0;
      hEnd = 0;
    }
    final lineStart = centerLine < lines.starts.length
        ? lines.starts[centerLine]
        : 0;
    final lineEnd = centerLine < lines.starts.length
        ? lines.endOf(centerLine)
        : lines.source.length;
    final hSrcStart = (lineStart + hStart).clamp(lineStart, lineEnd);
    final hSrcEnd = (lineStart + hEnd).clamp(lineStart, lineEnd);
    final horizontallyCovered =
        hEnd <= hStart || (hSrcStart >= _winStart && hSrcEnd <= _winEnd);
    if (verticallyCovered && horizontallyCovered) return;
    final horizontalCenter = (hStart + hEnd) ~/ 2;
    final anchor = (lineStart + horizontalCenter).clamp(lineStart, lineEnd);
    setState(() {
      _windowActive = true;
      _windowDirty = false;
      _placeWindowAround(lines, visibleCount, center, anchorOffset: anchor);
      _writeWindow();
    });
  }

  /// Unmounts a large draft's field once the editor loses focus.
  void _onEditorFocusChanged() {
    if (_focus.hasFocus || !_windowActive) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focus.hasFocus || !_windowActive) return;
      setState(() => _windowActive = false);
    });
  }

  /// Focuses the editor, mounting a large draft's window at the caret.
  void _focusEditor() {
    if (_fieldMounted) {
      _focus.requestFocus();
      return;
    }
    setState(() {
      _windowActive = true;
      _syncWindowFromDraft();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  /// Places the caret at [offset] and focuses the editor there.
  void _activateEditorAt(int offset) {
    final length = _text.text.length;
    _text.selection = TextSelection.collapsed(offset: offset.clamp(0, length));
    _windowActive = true;
    _syncWindowFromDraft();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  /// Edits a draft selection that reaches outside the window directly:
  /// copy, cut, paste, delete, and typed characters.
  KeyEventResult _onBeyondWindowKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final shortcut = keyboard.isControlPressed || keyboard.isMetaPressed;
    final key = event.logicalKey;
    final selection = _text.selection;
    void replace(String text) {
      final value = _text.value;
      _text.applyEdit(
        TextEditingValue(
          text: value.text.replaceRange(selection.start, selection.end, text),
          selection: TextSelection.collapsed(
            offset: selection.start + text.length,
          ),
        ),
        start: selection.start,
        end: selection.end,
      );
    }

    if (shortcut && key == LogicalKeyboardKey.keyC) {
      unawaited(
        Clipboard.setData(
          ClipboardData(text: selection.textInside(_text.text)),
        ),
      );
      return KeyEventResult.handled;
    }
    if (shortcut && key == LogicalKeyboardKey.keyX) {
      unawaited(
        Clipboard.setData(
          ClipboardData(text: selection.textInside(_text.text)),
        ),
      );
      replace('');
      return KeyEventResult.handled;
    }
    if (shortcut && key == LogicalKeyboardKey.keyV) {
      unawaited(
        Clipboard.getData(Clipboard.kTextPlain).then((data) {
          if (!mounted || data?.text == null) return;
          replace(data!.text!);
        }),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      replace('');
      return KeyEventResult.handled;
    }
    final character = event.character;
    if (!shortcut &&
        character != null &&
        character.isNotEmpty &&
        character.codeUnitAt(0) >= 0x20 &&
        character.codeUnitAt(0) != 0x7f) {
      replace(character);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Select All over the whole draft (the field alone would only select
  /// the mounted window).
  void _selectAllDraft() {
    _keepWindowOnce = true;
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
  }

  /// Records typing-undo edits and mirrors the draft into the session.
  ///
  /// One entry per committed text change. IME composition updates are not
  /// recorded: undo must never replay a half-composed sequence. The edit from
  /// the last committed value to the final one is recorded when composition
  /// ends, so a composed word is one undo step.
  void _onTextChanged() {
    JsonCodePerfCounters.time('textChanged', _handleTextChanged);
  }

  void _handleTextChanged() {
    if (!_editingFromWindow) _markWindowDirty();
    final value = _text.value;
    final previous = _observedValue;
    _observedValue = value;
    final textChanged =
        !identical(value.text, previous.text) && value.text != previous.text;
    if (textChanged) {
      JsonCodePerfCounters.textChanges++;
    } else {
      JsonCodePerfCounters.selectionChanges++;
    }
    if (value.composing != previous.composing) {
      JsonCodePerfCounters.compositionChanges++;
    }
    if (_programmaticTextChange) {
      _lastTextValue = value;
      return;
    }
    final composing = value.composing;
    final isComposing = composing.isValid && !composing.isCollapsed;
    if (!isComposing) {
      if (!identical(value.text, _lastTextValue.text) &&
          value.text != _lastTextValue.text) {
        final hint = _lastValueComposing ? null : _text.lastEditHint;
        JsonCodePerfCounters.time(
          'typingUndo',
          () => _session.recordTypingUndo(
            _lastTextValue,
            value,
            changedStart: hint?.start,
            changedEnd: hint?.end,
          ),
        );
        if (hint != null &&
            _pristineSnapshotValid &&
            _draftSource != null &&
            _syntaxCache != null &&
            identical(_syntaxCache!.draft, previous.text) &&
            _syntaxCache!.valid) {
          if (!_tryFastPathStringValueEdit(previous.text, value.text, hint)) {
            _pristineSnapshotValid = false;
            _modifiedValueLines.clear();
          }
        } else if (textChanged) {
          _pristineSnapshotValid = false;
          _modifiedValueLines.clear();
        }
      }
      _lastTextValue = value;
    } else if (textChanged) {
      _pristineSnapshotValid = false;
      _modifiedValueLines.clear();
    }
    _lastValueComposing = isComposing;
    if (_session.searchQuery.isNotEmpty) {
      JsonCodePerfCounters.time(
        'search',
        () => _session.updateSearch(
          query: _session.searchQuery,
          options: _session.searchOptions,
          source: value.text,
        ),
      );
    }
    if (textChanged && _error != null) {
      _error = null;
    }
    JsonCodePerfCounters.time('saveDraft', _saveDraft);
    _syncChromeVersions();
  }

  /// Sets the editor text without recording a typing-undo snapshot.
  void _setTextValue(TextEditingValue value) {
    _programmaticTextChange = true;
    _text.value = value;
    _programmaticTextChange = false;
    _lastTextValue = _text.value;
    _lastValueComposing = false;
  }

  /// Sets the editor text using a known changed range without recording undo.
  void _setTextValueWithHint(
    TextEditingValue value, {
    required int start,
    required int end,
  }) {
    _programmaticTextChange = true;
    _text.applyEdit(value, start: start, end: end);
    _programmaticTextChange = false;
    _lastTextValue = _text.value;
    _lastValueComposing = false;
  }

  /// Fast path for safe single-line string-value edits (no quotes, backslashes,
  /// or control chars, not touching escapes or object keys). Keeps syntax valid
  /// with zero `jsonDecode` calls and tracks pristine state per modified line.
  bool _tryFastPathStringValueEdit(
    String before,
    String after,
    ({int start, int end, int insertedEnd}) hint,
  ) {
    final start = hint.start;
    final oldEnd = hint.end;
    final newEnd = hint.insertedEnd;
    if (start < 0 ||
        start > oldEnd ||
        oldEnd > before.length ||
        start > newEnd ||
        newEnd > after.length) {
      return false;
    }
    if (start == oldEnd && start == newEnd) return false;
    for (var i = start; i < oldEnd; i++) {
      final c = before.codeUnitAt(i);
      if (c < 0x20 || c == 0x22 || c == 0x5C) return false;
    }
    for (var i = start; i < newEnd; i++) {
      final c = after.codeUnitAt(i);
      if (c < 0x20 || c == 0x22 || c == 0x5C) return false;
    }
    final lines = _text.lines;
    final lineIdx = lines.lineAt(start);
    final lineStart = lines.starts[lineIdx];
    final newLineEnd = lines.endOf(lineIdx);
    final delta = after.length - before.length;
    final oldLineEnd = newLineEnd - delta;
    if (start < lineStart || oldEnd > oldLineEnd) return false;

    var inString = false;
    var tokenStart = -1;
    var escapeStart = -1;
    var escapeEnd = -1;
    var matchedTokenEnd = -1;
    var badEscape = false;
    for (var i = lineStart; i < oldLineEnd; i++) {
      final c = before.codeUnitAt(i);
      if (!inString) {
        if (c == 0x22) {
          inString = true;
          tokenStart = i;
        }
      } else if (i < escapeEnd) {
        // Still inside an escape payload (\x or \uXXXX).
      } else if (c == 0x5C) {
        escapeStart = i;
        escapeEnd = (i + 1 < oldLineEnd && before.codeUnitAt(i + 1) == 0x75)
            ? i + 6
            : i + 2;
        if (escapeEnd > oldLineEnd) return false;
        if ((start > escapeStart && start < escapeEnd) ||
            (oldEnd > escapeStart && oldEnd < escapeEnd)) {
          badEscape = true;
          break;
        }
      } else if (c == 0x22) {
        if (start > tokenStart && oldEnd <= i) {
          matchedTokenEnd = i;
          break;
        }
        inString = false;
      }
    }
    if (badEscape || matchedTokenEnd < 0) return false;

    var k = matchedTokenEnd + 1;
    while (k < before.length) {
      final c = before.codeUnitAt(k);
      if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D) break;
      k++;
    }
    if (k < before.length && before.codeUnitAt(k) == 0x3A) {
      return false;
    }

    final oldLine = before.substring(lineStart, oldLineEnd);
    final newLine = after.substring(lineStart, newLineEnd);
    final baselineLine = _modifiedValueLines.putIfAbsent(
      lineIdx,
      () => oldLine,
    );
    if (newLine == baselineLine) {
      _modifiedValueLines.remove(lineIdx);
    }
    final duplicate = _syntaxCache?.duplicateKeyOffset;
    _syntaxCache = (
      draft: after,
      valid: true,
      hasValue: false,
      value: null,
      errorOffset: null,
      duplicateKeyOffset: duplicate != null && duplicate > start
          ? duplicate + after.length - before.length
          : duplicate,
    );
    _pristineCache = (
      source: _draftSource!,
      draft: after,
      indent: _codeIndent,
      result: _modifiedValueLines.isEmpty,
    );
    return true;
  }

  /// Binds [document] from the host builder and initializes the draft once.
  void _bindDocument(JsonDocumentController document) {
    if (identical(_listenedDocument, document) && _bound) {
      _document = document;
      return;
    }
    final previousDocument = _listenedDocument;
    final swappedDocument =
        previousDocument != null && !identical(previousDocument, document);
    final previousSession = _sessionState;
    final previousOwned = _ownsSession;
    if (previousSession != null) {
      _sessionBinding?.release();
      _sessionBinding = null;
      previousSession.removeListener(_onSessionChanged);
      if (previousOwned) {
        previousSession.dispose();
      } else {
        _scheduleDetachedNotify(previousSession);
      }
      _sessionState = null;
      _bound = false;
    }
    previousDocument?.documentListenable.removeListener(_onDocumentChanged);
    _listenedDocument = document;
    _document = document;
    document.documentListenable.addListener(_onDocumentChanged);
    _indexedDocument = document.document;
    _outerListenable = Listenable.merge([
      document.documentListenable,
      document.metadataListenable,
      _chromeVersion,
    ]);
    if (swappedDocument) {
      _draftSource = null;
      _error = null;
      _pristineCache = null;
      _pristineSnapshotValid = false;
      _modifiedValueLines.clear();
      _editorSliceBlock = 0;
      _viewerSliceBlock = 0;
    }
    final supplied = widget.session;
    final JsonCodeSession session;
    if (supplied != null) {
      if (!identical(supplied.documentController, document)) {
        throw StateError(
          'JsonCode.controlled session must be bound to the supplied document',
        );
      }
      _ownsSession = false;
      session = supplied;
    } else {
      _ownsSession = true;
      session = JsonCodeSession(document: document);
    }
    final JsonPaneBinding binding;
    try {
      binding = _registerSessionHandlers(session);
    } catch (_) {
      if (_ownsSession) session.dispose();
      rethrow;
    }
    session.addListener(_onSessionChanged);
    if (widget.initiallySearchVisible) session.setSearchVisibleSilently(true);
    _searchText.text = session.searchQuery;
    _sessionState = session;
    _sessionBinding = binding;
    _bound = true;
    _viewer = null;
    if (!_locked) {
      _restoreOrStartDraft();
    }
    _snapshotChromeState();
    _scheduleSessionStateNotify();
  }

  void _scheduleDetachedNotify(JsonCodeSession session) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!session.isDisposed) session.notifyPaneStateChanged();
    });
  }

  void _scheduleSessionStateNotify() {
    final session = _sessionState;
    if (session == null || _sessionBinding == null) return;
    final pending = _pendingSessionStateNotify;
    if (pending != null) {
      if (!identical(pending, session)) _pendingSessionStateNotify = session;
      return;
    }
    _pendingSessionStateNotify = session;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _pendingSessionStateNotify;
      _pendingSessionStateNotify = null;
      if (!mounted ||
          target == null ||
          !identical(target, _sessionState) ||
          _sessionBinding == null ||
          target.isDisposed) {
        return;
      }
      target.notifyPaneStateChanged();
    });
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
        _text.lines.clearCollapsed();
        for (final line in folds) {
          _text.lines.collapse(line);
        }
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
      _text.lines.clearCollapsed();
      for (final line in session.collapsedFolds) {
        _text.lines.collapse(line);
      }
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
    JsonCodePerfCounters.draftSaves++;
    final diverged = JsonCodePerfCounters.time(
      'isPristine',
      () => !_isPristine(_draftSource!),
    );
    final syntax = _syntaxCache;
    final knownValid = syntax != null && identical(syntax.draft, _text.text)
        ? syntax.valid
        : null;
    final save = notify ? _session.saveDraft : _session.saveDraftSilently;
    JsonCodePerfCounters.time(
      'sessionSave',
      () => save(
        _text.value,
        baseline: _draftSource!,
        baselineRevision: _draftRevision ?? _doc.contentRevision,
        baselineLoadGeneration: _draftLoadGeneration ?? _doc.loadGeneration,
        baselineDocumentOwner: _doc,
        // Cached pristine check (shared with the toolbar): no re-encode on
        // rebuilds with an unchanged draft.
        diverged: diverged,
        error: _error,
        collapsedFolds: _text.lines.collapsed,
        scrollOffset: _editorScroll.hasClients
            ? _editorScroll.offset
            : _session.scrollOffset,
        knownValid: knownValid,
      ),
    );
  }

  /// Records the current chrome/search snapshot without bumping listeners
  /// (used during build-time binding).
  void _snapshotChromeState() {
    final doc = _document;
    final stale = doc != null && _editing && _draftSource != doc.document;
    _chromeEditing = _editing;
    _chromeStale = stale;
    _chromeStaleValid = stale && _draftIsValidJson;
    _chromeDiverged =
        _editing && _draftSource != null && !_isPristine(_draftSource!);
    _chromeCanUndo = _effectiveCanUndo;
    _chromeCanRedo = _effectiveCanRedo;
    _chromeError = _error;
    _chromeSearchVisible = _session.searchVisible;
    _chromeSearchQuery = _session.searchQuery;
    _chromeSearchOptions = _session.searchOptions;
    _chromeSearchError = _session.searchError;
    _chromeSearchMatchCount = _session.searchMatchCount;
    _chromeCurrentMatchIndex = _session.currentSearchMatchIndex;
    _lastBodyMatches = _session.searchMatches;
    _lastBodyMatchIndex = _session.currentSearchMatchIndex;
  }

  /// Bumps [_chromeVersion] / [_searchVersion] only when chrome-visible or
  /// highlight-visible inputs actually changed.
  void _syncChromeVersions() {
    if (!mounted || _document == null) return;
    final stale = _editing && _draftSource != _doc.document;
    final staleValid = stale && _draftIsValidJson;
    final diverged =
        _editing && _draftSource != null && !_isPristine(_draftSource!);
    final canUndo = _effectiveCanUndo;
    final canRedo = _effectiveCanRedo;
    final matches = _session.searchMatches;
    final matchIndex = _session.currentSearchMatchIndex;

    final bodyChanged =
        !identical(matches, _lastBodyMatches) ||
        matchIndex != _lastBodyMatchIndex;
    if (bodyChanged) {
      _lastBodyMatches = matches;
      _lastBodyMatchIndex = matchIndex;
      _searchVersion.value++;
    }

    final chromeChanged =
        _editing != _chromeEditing ||
        stale != _chromeStale ||
        staleValid != _chromeStaleValid ||
        diverged != _chromeDiverged ||
        canUndo != _chromeCanUndo ||
        canRedo != _chromeCanRedo ||
        _error != _chromeError ||
        _session.searchVisible != _chromeSearchVisible ||
        _session.searchQuery != _chromeSearchQuery ||
        _session.searchOptions != _chromeSearchOptions ||
        _session.searchError != _chromeSearchError ||
        _session.searchMatchCount != _chromeSearchMatchCount ||
        matchIndex != _chromeCurrentMatchIndex;
    if (chromeChanged) {
      _chromeEditing = _editing;
      _chromeStale = stale;
      _chromeStaleValid = staleValid;
      _chromeDiverged = diverged;
      _chromeCanUndo = canUndo;
      _chromeCanRedo = canRedo;
      _chromeError = _error;
      _chromeSearchVisible = _session.searchVisible;
      _chromeSearchQuery = _session.searchQuery;
      _chromeSearchOptions = _session.searchOptions;
      _chromeSearchError = _session.searchError;
      _chromeSearchMatchCount = _session.searchMatchCount;
      _chromeCurrentMatchIndex = matchIndex;
      _chromeVersion.value++;
    }
  }

  /// Reacts to external session changes: a draft saved into the session
  /// for the current baseline is adopted into the live editor. The
  /// widget's own saves save the live text, so they never re-adopt.
  void _onSessionChanged() {
    if (!mounted || _sessionState == null) return;
    if (_editing) {
      final draft = _session.draft;
      final baseline = _session.baselineDocument;
      if (draft != null &&
          baseline != null &&
          identical(baseline, _draftSource) &&
          !identical(draft, _lastSavedDraft) &&
          (draft.text != _text.text ||
              draft.selection != _text.selection ||
              draft.composing != _text.value.composing)) {
        _error = _session.errorMessage;
        _setTextValue(draft);
      }
    }
    _syncChromeVersions();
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
      if (!mounted || pending == null || !identical(pending, _sessionState)) {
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

  /// Whether two decoded JSON values encode to the same compact JSON text.
  ///
  /// Equivalent to `jsonEncode(a) == jsonEncode(b)` for values produced by
  /// `jsonDecode`, without materializing either encoding: object entries are
  /// compared in insertion order, and numbers as written, so `1`, `1.0`, and
  /// `1.00` all differ. Iterative (two explicit stacks), so a deep or large
  /// draft never recurses.
  static bool _sameJsonValue(Object? a, Object? b) {
    final left = <Object?>[a];
    final right = <Object?>[b];
    while (left.isNotEmpty) {
      final x = left.removeLast();
      final y = right.removeLast();
      if (x is Map) {
        if (y is! Map || x.length != y.length) return false;
        final xKeys = x.keys.iterator;
        final yKeys = y.keys.iterator;
        while (xKeys.moveNext()) {
          if (!yKeys.moveNext() || xKeys.current != yKeys.current) {
            return false;
          }
          left.add(x[xKeys.current]);
          right.add(y[xKeys.current]);
        }
        continue;
      }
      if (x is List) {
        if (y is! List || x.length != y.length) return false;
        // Push in reverse so children are compared in document order: the
        // first difference is then found near its source position instead of
        // at the end of the document.
        for (var i = x.length - 1; i >= 0; i--) {
          left.add(x[i]);
          right.add(y[i]);
        }
        continue;
      }
      if (!sameExactScalar(x, y)) return false;
    }
    return true;
  }

  @override
  void deactivate() {
    super.deactivate();
    if (!_bound || _lifecycleSuspended) return;
    _lifecycleSuspended = true;
    final session = _sessionState;
    if (session != null) {
      if (_document != null) _saveDraft(notify: false);
      session.removeListener(_onSessionChanged);
      _sessionBinding?.release();
      _sessionBinding = null;
    }
    _listenedDocument?.documentListenable.removeListener(_onDocumentChanged);
  }

  @override
  void activate() {
    super.activate();
    if (!_bound || !_lifecycleSuspended) return;
    _lifecycleSuspended = false;
    final document = _listenedDocument;
    document?.documentListenable.addListener(_onDocumentChanged);
    final session = _sessionState;
    if (session == null) return;
    final JsonPaneBinding binding;
    try {
      binding = _registerSessionHandlers(session);
    } catch (_) {
      return;
    }
    session.addListener(_onSessionChanged);
    _sessionBinding = binding;
    _scheduleSessionStateNotify();
  }

  @override
  void dispose() {
    final disposedSession = _sessionState;
    final hadActiveBinding = _sessionBinding != null;
    _sessionBinding?.release();
    _sessionBinding = null;
    if (disposedSession != null) {
      disposedSession.removeListener(_onSessionChanged);
      if (_document != null && _bound && hadActiveBinding) {
        _saveDraft(notify: false);
      }
      if (_ownsSession) {
        disposedSession.dispose();
      } else {
        _scheduleDetachedNotify(disposedSession);
      }
    }
    _sessionState = null;
    _listenedDocument?.documentListenable.removeListener(_onDocumentChanged);
    _text.removeListener(_onTextChanged);
    _window.removeListener(_onWindowChanged);
    _focus.removeListener(_onEditorFocusChanged);
    _editorScroll.removeListener(_onEditorScrolled);
    _editorHScroll.removeListener(_onEditorHScrolled);
    _viewerHScroll.removeListener(_onViewerHScrolled);
    _scrollSettleTimer?.cancel();
    _window.dispose();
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
    _chromeVersion.dispose();
    _searchVersion.dispose();
    _text.dispose();
    super.dispose();
  }

  JsonEditorStrings _resolveStrings(BuildContext context) =>
      widget.strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;

  String get _prettyText => _prettyFor(_doc.document);

  /// Pretty text of [document] at the current indent, 2-slot cached per
  /// identity so stale comparisons alternating between baseline and current
  /// document do not thrash.
  String _prettyFor(JsonDocument document) {
    final indent = _codeIndent;
    for (var i = 0; i < _prettySlots.length; i++) {
      final slot = _prettySlots[i];
      if (identical(slot.doc, document) && slot.indent == indent) {
        if (i != 0) {
          _prettySlots[i] = _prettySlots[0];
          _prettySlots[0] = slot;
        }
        return slot.text;
      }
    }
    JsonCodePerfCounters.documentEncodes++;
    final text = document.encode(indent: indent);
    if (_prettySlots.length >= 2) _prettySlots.removeLast();
    _prettySlots.insert(0, (doc: document, indent: indent, text: text));
    return text;
  }

  /// Points the draft at the controller's current document, with the
  /// selection at the start and every fold expanded. Plain field writes
  /// only; callers wrap it in [setState] when a rebuild is needed.
  void _startDraft() {
    final document = _doc.document;
    final text = _prettyFor(document);
    _draftSource = document;
    _draftRevision = _doc.contentRevision;
    _draftLoadGeneration = _doc.loadGeneration;
    _session.clearTypingHistory();
    _syntaxCache = (
      draft: text,
      valid: true,
      hasValue: false,
      value: null,
      errorOffset: null,
      duplicateKeyOffset: null,
    );
    _pristineCache = (
      source: document,
      draft: text,
      indent: _codeIndent,
      result: true,
    );
    _pristineSnapshotValid = true;
    _modifiedValueLines.clear();
    _setTextValue(
      TextEditingValue(
        text: text,
        selection: const TextSelection.collapsed(offset: 0),
      ),
    );
    _text.lines.clearCollapsed();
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
    // Each draft revision is a fresh string instance, so identity is the
    // cache key: an equality scan over a multi-megabyte draft per check is
    // exactly the cost this cache exists to remove.
    if (cached != null &&
        identical(cached.source, source) &&
        cached.indent == indent &&
        identical(cached.draft, draft)) {
      return cached.result;
    }
    final exactPretty = draft == _prettyFor(source);
    bool result;
    if (exactPretty) {
      result = true;
    } else {
      final syntax = JsonCodePerfCounters.time(
        'pristineSyntax',
        () => _syntaxFor(draft, needValue: true),
      );
      result =
          syntax.valid &&
          JsonCodePerfCounters.time(
            'pristineCompare',
            () => _sameJsonValue(syntax.value, _baselineValueFor(source)),
          );
    }
    _pristineCache = (
      source: source,
      draft: draft,
      indent: indent,
      result: result,
    );
    if (identical(source, _draftSource)) {
      _pristineSnapshotValid = exactPretty;
      _modifiedValueLines.clear();
    }
    return result;
  }

  /// Dart JSON representation of [source], computed directly without a
  /// round-trip encode + `jsonDecode`.
  Object? _baselineValueFor(JsonDocument source) {
    final cached = _baselineValueCache;
    if (cached != null && identical(cached.source, source)) {
      return cached.value;
    }
    final value = source.toJson(exactNumbers: true);
    _baselineValueCache = (source: source, value: value);
    return value;
  }

  void _onDocumentChanged() {
    if (!mounted || _applying || _locked) return;
    final draftSource = _draftSource;
    final document = _doc.document;
    if (draftSource == null || identical(draftSource, document)) return;
    // A fresh load is a new document identity: prior drafts and local
    // history never carry across it (and are never overwrite candidates).
    // The bound session has already cleared its snapshot on the load.
    if (_draftLoadGeneration != null &&
        _doc.loadGeneration != _draftLoadGeneration) {
      setState(_revertDraft);
      _saveDraft();
      return;
    }
    // A diverged draft stays stale/conflicting (see build); Revert or the
    // confirmed overwrite resolves it. A pristine draft follows silently.
    if (!_isPristine(draftSource)) {
      _scheduleSessionStateNotify();
      return;
    }
    setState(_revertDraft);
    _saveDraft();
  }

  /// The one draft-processing path behind the built-in toolbar commands,
  /// the `Ctrl`/`Cmd`+`Enter` shortcut, the confirmed overwrite, and the
  /// public [JsonCodeSession] headless actions (which delegate here via
  /// the registered handlers): `pretty: true` formats, `pretty: false`
  /// minifies, and `pretty: null` applies (with `overwrite` allowing a
  /// stale draft through). Results drive the headless API; the built-in
  /// UI ignores them because it surfaces the same outcomes inline.
  JsonCodeDraftResult _processDraft({bool? pretty, bool overwrite = false}) {
    if (_document == null) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);
    }
    final strings = _resolveStrings(context);
    final doc = _doc;
    if (_locked) {
      return _lockedFailure();
    }
    if (!_editing) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notEditing);
    }
    final freshLoad =
        _draftLoadGeneration != null &&
        doc.loadGeneration != _draftLoadGeneration;
    if (freshLoad) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.freshLoad);
    }
    final stale = _draftSource != doc.document;
    if (pretty == null && stale && !overwrite) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.staleDraft);
    }
    final syntax = _syntaxFor(_text.text, needValue: true);
    if (!syntax.valid) {
      final offset = (syntax.errorOffset ?? 0).clamp(0, _text.text.length);
      final line = _text.lines.lineAt(offset);
      final column = offset - _text.lines.starts[line] + 1;
      _text.selection = TextSelection.collapsed(offset: offset);
      _focusEditor();
      setState(() => _error = '${strings.invalidJson} (${line + 1}:$column)');
      _saveDraft();
      return JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.invalidJson,
        message: _error,
      );
    }
    final decoded = syntax.value;
    if (pretty != null) {
      // Format/Minify operate on local draft text only, including stale
      // drafts; they never touch the document.
      final encoded = encodeJsonValue(
        decoded,
        indent: pretty ? _codeIndent : null,
      );
      final formatted = TextEditingValue(
        text: encoded,
        selection: const TextSelection.collapsed(offset: 0),
      );
      _session.recordTypingUndo(_text.value, formatted);
      _text.lines.clearCollapsed();
      _syntaxCache = (
        draft: encoded,
        valid: true,
        hasValue: true,
        value: decoded,
        errorOffset: null,
        duplicateKeyOffset: null,
      );
      _pristineCache = null;
      _pristineSnapshotValid = false;
      _modifiedValueLines.clear();
      _setTextValue(formatted);
      _refreshSearchSilently();
      _saveDraft();
      setState(() => _error = null);
      _focusEditor();
      return const JsonCodeDraftResult.success();
    }
    final root = doc.document.root;
    if (root == null) {
      return const JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.noDocumentRoot,
      );
    }
    if (_sameJsonValue(decoded, _baselineValueFor(doc.document))) {
      _cancel();
      return const JsonCodeDraftResult.success();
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
      return JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.rejected,
        message: _error,
        editResult: result,
      );
    }
    // Stay in the editor on the applied document, draft text as typed.
    // Apply resets local typing history; document undo from here is the
    // ordinary scoped fallback.
    final wasCanonical = _pristineSnapshotValid;
    setState(() {
      _draftSource = doc.document;
      _draftRevision = doc.contentRevision;
      _draftLoadGeneration = doc.loadGeneration;
      _error = null;
      _pristineCache = null;
      _pristineSnapshotValid = wasCanonical;
      _modifiedValueLines.clear();
    });
    _session.clearTypingHistory();
    _saveDraft();
    _focusEditor();
    return JsonCodeDraftResult.success(count: 1, editResult: result);
  }

  /// Asks before replacing a changed document with a stale valid draft.
  ///
  /// The overwrite is offered only for valid text in the same load with
  /// history enabled. Revision, permissions, and validation are rechecked
  /// at commit; a revision that moved again refreshes the warning instead
  /// of applying.
  Future<void> _confirmOverwrite() async {
    final strings = _resolveStrings(context);
    final session = _session;
    final document = _doc;
    final binding = _sessionBinding;
    if (binding == null) return;
    final generationAtPrompt = document.loadGeneration;
    final revisionAtPrompt = document.contentRevision;
    final draftAtPrompt = _text.text;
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
            variant: JsonEditorButtonVariant.primary,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (!identical(_session, session) ||
        !identical(_doc, document) ||
        !identical(_sessionBinding, binding) ||
        !binding.isActive ||
        document.loadGeneration != generationAtPrompt) {
      return;
    }
    if (_locked) return;
    if (document.contentRevision != revisionAtPrompt ||
        _text.text != draftAtPrompt) {
      setState(() => _error = strings.draftOutdated);
      _saveDraft();
      return;
    }
    session.replaceWithDraft();
  }

  /// Decodes [draft] at most once per text revision.
  ///
  /// Validity, the status bar, and the pristine check all read the same
  /// result, so a keystroke that triggers all three decodes once. When
  /// [needValue] is false, cached syntax-only validations (and fast-path
  /// string edits) return without constructing `value`.
  ({bool valid, Object? value, int? errorOffset, int? duplicateKeyOffset})
  _syntaxFor(String draft, {bool needValue = false}) {
    final cached = _syntaxCache;
    final hit = JsonCodePerfCounters.time(
      'syntaxCacheCheck',
      () =>
          cached != null &&
          identical(cached.draft, draft) &&
          (!needValue || cached.hasValue || !cached.valid),
    );
    if (hit) {
      return (
        valid: cached!.valid,
        value: cached.value,
        errorOffset: cached.errorOffset,
        duplicateKeyOffset: cached.duplicateKeyOffset,
      );
    }
    final source = _draftSource;
    if (source != null) {
      for (final slot in _prettySlots) {
        if (identical(slot.doc, source) &&
            slot.indent == _codeIndent &&
            identical(slot.text, draft)) {
          final value = _baselineValueFor(source);
          _syntaxCache = (
            draft: draft,
            valid: true,
            hasValue: true,
            value: value,
            errorOffset: null,
            duplicateKeyOffset: null,
          );
          return (
            valid: true,
            value: value,
            errorOffset: null,
            duplicateKeyOffset: null,
          );
        }
      }
    }
    Object? value;
    var valid = true;
    int? errorOffset;
    final duplicateKeys = <JsonDuplicateKey>[];
    JsonCodePerfCounters.syntaxDecodes++;
    JsonCodePerfCounters.time('syntaxDecode', () {
      try {
        value = decodeJson(draft, duplicateKeys: duplicateKeys);
      } on FormatException catch (e) {
        valid = false;
        errorOffset = e.offset;
      }
    });
    _syntaxCache = (
      draft: draft,
      valid: valid,
      hasValue: valid,
      value: value,
      errorOffset: errorOffset,
      duplicateKeyOffset: duplicateKeys.firstOrNull?.offset,
    );
    return (
      valid: valid,
      value: value,
      errorOffset: errorOffset,
      duplicateKeyOffset: duplicateKeys.firstOrNull?.offset,
    );
  }

  /// Whether the current draft parses as JSON values.
  bool get _draftIsValidJson => _syntaxFor(_text.text).valid;

  bool get _canUndoTyping => _editing && _session.canUndoTyping;

  bool get _canRedoTyping => _editing && _session.canRedoTyping;

  void _undoTyping() {
    final undone = _session.undoTypingWithHint(_text.value);
    if (undone == null) return;
    _pristineSnapshotValid = false;
    _modifiedValueLines.clear();
    _setTextValueWithHint(
      undone.value,
      start: undone.changedStart,
      end: undone.changedEnd,
    );
    _refreshSearchSilently();
    _saveDraft();
    _syncChromeVersions();
    _focusEditor();
  }

  void _redoTyping() {
    final redone = _session.redoTypingWithHint(_text.value);
    if (redone == null) return;
    _pristineSnapshotValid = false;
    _modifiedValueLines.clear();
    _setTextValueWithHint(
      redone.value,
      start: redone.changedStart,
      end: redone.changedEnd,
    );
    _refreshSearchSilently();
    _saveDraft();
    _syncChromeVersions();
    _focusEditor();
  }

  /// Handles Enter auto-indent and (opt-in) Tab/Shift+Tab indentation.
  ///
  /// Composing text is always left to the platform editor so IME input is
  /// preserved.
  KeyEventResult _onEditorKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_editing || _locked) {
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
    final keyboard = HardwareKeyboard.instance;
    if (_windowed &&
        key == LogicalKeyboardKey.keyA &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        !keyboard.isShiftPressed) {
      _selectAllDraft();
      return KeyEventResult.handled;
    }
    if (_selectionBeyondWindow) {
      final result = _onBeyondWindowKey(event);
      if (result == KeyEventResult.handled) return result;
    }
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        _isApplyShortcut(event)) {
      // Ctrl+Enter (Cmd+Enter on Apple platforms) applies the draft with
      // the toolbar Apply enablement, and never inserts a newline. This
      // keeps a commit route available when the toolbar is hidden.
      _session.apply();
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
    final openChar =
        widget.options.autoIndent && !quoted && lastSignificant >= 0
        ? text.codeUnitAt(lastSignificant)
        : -1;
    if (openChar == 0x7B || openChar == 0x5B) {
      extra = widget.options.indent;
    }
    final matchingClose = openChar == 0x7B
        ? 0x7D
        : openChar == 0x5B
        ? 0x5D
        : -1;
    final splitPair =
        extra.isNotEmpty &&
        start == end &&
        end < text.length &&
        text.codeUnitAt(end) == matchingClose;
    final insertion = splitPair
        ? '\n$indent$extra\n$indent'
        : '\n$indent$extra';
    final newText = text.substring(0, start) + insertion + text.substring(end);
    final caret = start + 1 + indent.length + extra.length;
    final next = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: caret),
    );
    _session.recordTypingUndo(
      value,
      next,
      changedStart: start,
      changedEnd: end,
    );
    _pristineSnapshotValid = false;
    _modifiedValueLines.clear();
    _setTextValueWithHint(next, start: start, end: end);
    _refreshSearchSilently();
    _error = null;
    _saveDraft();
    _syncChromeVersions();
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
      final next = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: start + unit.length),
      );
      _session.recordTypingUndo(
        value,
        next,
        changedStart: start,
        changedEnd: end,
      );
      _pristineSnapshotValid = false;
      _modifiedValueLines.clear();
      _setTextValueWithHint(next, start: start, end: end);
      _refreshSearchSilently();
      _error = null;
      _saveDraft();
      _syncChromeVersions();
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
    final next = TextEditingValue(
      text: newText,
      selection: TextSelection(baseOffset: newBase, extentOffset: newExtent),
    );
    final indentStart = edits.first.pos;
    final indentEnd = edits.last.pos + edits.last.remove;
    _session.recordTypingUndo(
      value,
      next,
      changedStart: indentStart,
      changedEnd: indentEnd,
    );
    _pristineSnapshotValid = false;
    _modifiedValueLines.clear();
    _setTextValueWithHint(next, start: indentStart, end: indentEnd);
    _refreshSearchSilently();
    _error = null;
    _saveDraft();
    _syncChromeVersions();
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
    if (replace && _editing && !_locked) _replaceExpanded = true;
    if (!wasVisible) widget.onSearchVisibilityChanged?.call(true);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_session.searchVisible || !widget.showSearchBar) return;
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
    _session.clearSearch();
    _searchText.clear();
    _replaceExpanded = false;
    widget.onSearchVisibilityChanged?.call(false);
    setState(() {});
    if (_editing) {
      _focusEditor();
    } else {
      _searchFocus.unfocus();
    }
  }

  void _onFindQuery(String query) {
    _session.search(query);
    _syncChromeVersions();
    _revealCurrentMatch();
  }

  void _onFindOptions(JsonSearchOptions options) {
    _session.setSearchOptions(options);
    _syncChromeVersions();
    _revealCurrentMatch();
  }

  void _nextFindMatch() {
    _session.nextMatch();
    _syncChromeVersions();
    _revealCurrentMatch();
  }

  void _previousFindMatch() {
    _session.previousMatch();
    _syncChromeVersions();
    _revealCurrentMatch();
  }

  /// Replaces the active match in the draft only (one typing-undo step).
  JsonCodeDraftResult _replaceCurrentFromFind(String replacement) {
    if (_locked) return _lockedFailure();
    if (!_editing) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notEditing);
    }
    final match = _session.currentSearchMatch;
    final result = replaceTextMatchAt(
      _text.text,
      _session.searchQuery,
      replacement,
      _session.searchOptions,
      _session.currentSearchMatchIndex,
      knownMatch: match,
    );
    if (result == null) return const JsonCodeDraftResult.success(count: 0);
    final replaced = TextEditingValue(
      text: result.text,
      selection: TextSelection.collapsed(offset: result.end),
    );
    _session.recordTypingUndo(
      _text.value,
      replaced,
      changedStart: match?.start,
      changedEnd: match?.end,
    );
    _pristineSnapshotValid = false;
    _modifiedValueLines.clear();
    if (match != null) {
      _setTextValueWithHint(replaced, start: match.start, end: match.end);
    } else {
      _setTextValue(replaced);
    }
    _session.updateSearch(
      query: _session.searchQuery,
      options: _session.searchOptions,
      source: result.text,
    );
    _saveDraft();
    _syncChromeVersions();
    _revealCurrentMatch();
    return const JsonCodeDraftResult.success(count: 1);
  }

  /// Replaces every match in the draft from one snapshot (one undo step).
  JsonCodeDraftResult _replaceAllFromFind(String replacement) {
    if (_locked) return _lockedFailure();
    if (!_editing) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notEditing);
    }
    final result = replaceAllTextMatches(
      _text.text,
      _session.searchQuery,
      replacement,
      _session.searchOptions,
    );
    if (result.error != null) {
      return JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.rejected,
        message: result.error,
      );
    }
    if (result.count == 0) {
      return const JsonCodeDraftResult.success(count: 0);
    }
    final selection = _text.selection;
    final newBase = mapOffsetThroughReplacements(
      selection.baseOffset,
      result.replacements,
    ).clamp(0, result.text.length);
    final newExtent = mapOffsetThroughReplacements(
      selection.extentOffset,
      result.replacements,
    ).clamp(0, result.text.length);
    final replaced = TextEditingValue(
      text: result.text,
      selection: TextSelection(baseOffset: newBase, extentOffset: newExtent),
    );
    _session.recordTypingUndo(_text.value, replaced);
    _pristineSnapshotValid = false;
    _modifiedValueLines.clear();
    _setTextValue(replaced);
    _session.updateSearch(
      query: _session.searchQuery,
      options: _session.searchOptions,
      source: result.text,
    );
    _saveDraft();
    _syncChromeVersions();
    // No reveal-to-match here: the mapped caret/selection stays on the
    // same logical text the user was editing.
    return JsonCodeDraftResult.success(count: result.count);
  }

  /// Opens only the folds enclosing the active match and scrolls both
  /// axes to it (editor caret and scroll, or viewer controllers).
  void _revealCurrentMatch() {
    final match = _session.currentSearchMatch;
    if (match == null) return;
    if (_editing) {
      final lines = _text.lines;
      lines.openFoldsWhere(
        (line, fold) => match.start < fold.end && match.end > fold.start,
      );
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
      final display = _text.lines.displayIndexOf(line);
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
    final lines = _ensureViewer();
    lines.openFoldsWhere(
      (line, fold) => match.start < fold.end && match.end > fold.start,
    );
    _searchVersion.value++;
    final line = lines.lineAt(match.start);
    final column = match.start - lines.starts[line];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final display = _ensureViewer().displayIndexOf(line);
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
    if (!_locked && _isReplaceShortcut(event)) {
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

  /// Shared undo command: draft typing stack first, then document history
  /// only while the draft is pristine and current. Typing-only never falls
  /// back.
  JsonCodeDraftResult _undoFromSession({required bool typingOnly}) {
    if (_locked) return _lockedFailure();
    if (_editing) {
      if (_canUndoTyping) {
        _undoTyping();
        return const JsonCodeDraftResult.success(count: 1);
      }
      if (typingOnly) {
        return const JsonCodeDraftResult.failure(
          JsonCodeDraftFailure.nothingToUndo,
        );
      }
      final source = _draftSource;
      if (source == null || source != _doc.document || !_isPristine(source)) {
        return const JsonCodeDraftResult.failure(
          JsonCodeDraftFailure.nothingToUndo,
        );
      }
    } else if (typingOnly) {
      return const JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.nothingToUndo,
      );
    }
    if (!_doc.undo()) {
      return const JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.nothingToUndo,
      );
    }
    return const JsonCodeDraftResult.success(count: 1);
  }

  /// Shared redo command, mirroring [_undoFromSession].
  JsonCodeDraftResult _redoFromSession({required bool typingOnly}) {
    if (_locked) return _lockedFailure();
    if (_editing) {
      if (_canRedoTyping) {
        _redoTyping();
        return const JsonCodeDraftResult.success(count: 1);
      }
      if (typingOnly) {
        return const JsonCodeDraftResult.failure(
          JsonCodeDraftFailure.nothingToRedo,
        );
      }
      final source = _draftSource;
      if (source == null || source != _doc.document || !_isPristine(source)) {
        return const JsonCodeDraftResult.failure(
          JsonCodeDraftFailure.nothingToRedo,
        );
      }
    } else if (typingOnly) {
      return const JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.nothingToRedo,
      );
    }
    if (!_doc.redo()) {
      return const JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.nothingToRedo,
      );
    }
    return const JsonCodeDraftResult.success(count: 1);
  }

  /// Keyboard undo, routed exactly like the toolbar so the editor's native
  /// undo history never becomes a second source of truth.
  void _keyboardUndo() {
    if (_locked || !_editing) return;
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    _toolbarUndo();
  }

  /// Keyboard redo, mirroring [_keyboardUndo].
  void _keyboardRedo() {
    if (_locked || !_editing) return;
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    _toolbarRedo();
  }

  /// Scoped undo: draft typing first while it diverges from its baseline,
  /// otherwise document history only while pristine and current.
  void _toolbarUndo() {
    if (_locked) return;
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    _undoFromSession(typingOnly: false);
  }

  /// Scoped redo, mirroring [_toolbarUndo].
  void _toolbarRedo() {
    if (_locked) return;
    final composing = _text.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    _redoFromSession(typingOnly: false);
  }

  /// Discards draft changes and reverts to the current document, staying
  /// in the editor.
  void _cancel() {
    setState(_revertDraft);
    _saveDraft();
    _focusEditor();
  }

  /// Registers this pane's draft operations as the session's headless
  /// handlers, so the public [JsonCodeSession] actions and the built-in
  /// bars run the identical code paths against the live editor buffer.
  /// Draft mutation goes through `_text.value` (`_setTextValue`), which
  /// resyncs the mounted edit window via `_onTextChanged` — the windowed
  /// editor machinery is untouched.
  JsonPaneBinding _registerSessionHandlers(JsonCodeSession session) {
    return session.registerHeadlessHandlers(
      apply: () => _processDraft(),
      revert: _revertFromSession,
      format: () => _processDraft(pretty: true),
      minify: () => _processDraft(pretty: false),
      replaceWithDraft: _replaceWithDraftFromSession,
      replaceCurrent: _replaceCurrentFromFind,
      replaceAll: _replaceAllFromFind,
      undo: ({required bool typingOnly}) =>
          _undoFromSession(typingOnly: typingOnly),
      redo: ({required bool typingOnly}) =>
          _redoFromSession(typingOnly: typingOnly),
      copyText: () =>
          _editing ? _text.text : (_document == null ? null : _prettyText),
      searchSource: () => _searchSource,
      canApply: _canApplyFromSession,
      isStale: _isStaleFromSession,
      canUndo: () => _effectiveCanUndo,
      canRedo: () => _effectiveCanRedo,
    );
  }

  JsonCodeDraftResult _revertFromSession() {
    if (_locked) {
      return _lockedFailure();
    }
    if (!_editing) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notEditing);
    }
    _cancel();
    return const JsonCodeDraftResult.success();
  }

  /// The confirmed overwrite behind [JsonCodeSession.replaceWithDraft]:
  /// the same gates as the built-in notice action (stale, valid,
  /// same-load draft with history enabled in an editable pane), then the
  /// shared [_processDraft] path. Confirmation is the caller's job.
  JsonCodeDraftResult _replaceWithDraftFromSession() {
    if (_document == null) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notMounted);
    }
    if (_locked) {
      return _lockedFailure();
    }
    if (!_editing) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notEditing);
    }
    final doc = _doc;
    final freshLoad =
        _draftLoadGeneration != null &&
        doc.loadGeneration != _draftLoadGeneration;
    if (freshLoad) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.freshLoad);
    }
    if (_draftSource == doc.document) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.notStale);
    }
    if (!_draftIsValidJson) {
      return const JsonCodeDraftResult.failure(
        JsonCodeDraftFailure.invalidJson,
      );
    }
    if (doc.maxHistoryEntries <= 0) {
      return const JsonCodeDraftResult.failure(JsonCodeDraftFailure.rejected);
    }
    return _processDraft(overwrite: true);
  }

  /// Toolbar Apply enablement, read live: editing, editable, not stale,
  /// and not a fresh load.
  bool _canApplyFromSession() {
    if (_document == null || _locked || !_editing) return false;
    final doc = _doc;
    final freshLoad =
        _draftLoadGeneration != null &&
        doc.loadGeneration != _draftLoadGeneration;
    return !freshLoad && _draftSource == doc.document;
  }

  bool _isStaleFromSession() =>
      _document != null && _editing && _draftSource != _doc.document;

  Future<void> _copyJson() async {
    final text = _session.copyTargetText();
    if (text == null) return;
    var success = true;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      success = false;
    }
    if (success) {
      widget.onJsonCopied?.call(text);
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
        icon: style.icons.search,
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
          onInvoke: _session.format,
        ),
        JsonEditorCommand(
          id: 'minify',
          label: strings.minifyJson,
          icon: Icons.compress_rounded,
          enabled: !freshLoad,
          onInvoke: _session.minify,
        ),
        if (!_isPristine(_draftSource!) || stale) ...[
          JsonEditorCommand(
            id: 'revert',
            label: strings.revert,
            icon: Icons.close_rounded,
            onInvoke: _session.revert,
          ),
          JsonEditorCommand(
            id: 'apply',
            label: strings.edit.apply,
            icon: Icons.check_rounded,
            primary: true,
            enabled: !stale && !freshLoad,
            onInvoke: _session.apply,
          ),
        ],
      ],
    ];
    final details = JsonEditorToolbarDetails(
      document: doc,
      readOnly: _locked,
      undo: _toolbarUndo,
      redo: _toolbarRedo,
      canUndo: _effectiveCanUndo,
      canRedo: _effectiveCanRedo,
      isDirty: doc.isDirty,
      markClean: doc.markClean,
      // Saving while a draft is pending would persist a document that
      // differs from the text on screen: Apply or Revert comes first.
      onSave: _editing && (_session.isDiverged || stale)
          ? null
          : jsonEditorSaveHandler(doc, widget.onSave),
      statusMessage: null,
      commands: commands,
      style: style,
      strings: strings,
      undoTooltip: _canUndoTyping ? strings.undoTyping : null,
      redoTooltip: null,
      narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
    );
    final defaultToolbar = JsonEditorToolbar.fromDetails(details);
    final builder = widget.toolbarBuilder;
    if (builder == null) return defaultToolbar;
    return builder(context, details, defaultToolbar);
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
          onInvoke: _session.revert,
        ),
        JsonEditorCommand(
          id: 'apply',
          label: strings.edit.apply,
          icon: Icons.check_rounded,
          primary: true,
          enabled: !stale && !freshLoad,
          onInvoke: _session.apply,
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
        final lines = editing ? _text.lines : _ensureViewer();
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
        final syntax = editing ? _syntaxFor(_text.text) : null;
        final valid = syntax?.valid ?? true;
        // A repeated key is valid JSON, but only its last value survives Apply.
        final repeatsKey = valid && syntax?.duplicateKeyOffset != null;
        final problemOffset = valid
            ? syntax?.duplicateKeyOffset
            : syntax?.errorOffset;
        final chrome = JsonEditorChromeMetrics.from(style.metrics);
        final foreground = style.palette.foreground ?? style.palette.bracket;
        final accent = style.palette.focusRing;
        final errorColor =
            style.palette.error ?? Theme.of(context).colorScheme.error;
        final problemColor = repeatsKey
            ? JsonEditorNotice.warningColor(context, style)
            : errorColor;
        final problemSuffix = problemOffset != null
            ? () {
                final clamped = problemOffset.clamp(0, _text.text.length);
                final line = _text.lines.lineAt(clamped);
                final col = clamped - _text.lines.starts[line] + 1;
                return ' (${strings.codeLineColumn(line: line + 1, column: col)})';
              }()
            : '';
        final validityIndicator = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              repeatsKey
                  ? style.icons.warning
                  : valid
                  ? Icons.check_circle_outline_rounded
                  : style.icons.error,
              size: chrome.iconSize,
              color: valid && !repeatsKey
                  ? foreground.withValues(alpha: 0.78)
                  : problemColor,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: JsonEditorStatusBarText(
                repeatsKey
                    ? strings.duplicateKey
                    : valid
                    ? strings.validJson
                    : strings.invalidJson,
                style: style,
                color: valid && !repeatsKey ? null : problemColor,
              ),
            ),
            if (problemSuffix.isNotEmpty)
              Flexible(
                child: JsonEditorStatusBarText(
                  problemSuffix,
                  style: style,
                  color: problemColor.withValues(alpha: 0.85),
                ),
              ),
          ],
        );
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
              JsonEditorStatusBarSeparator(style: style),
            ],
            Flexible(
              child: problemOffset != null
                  ? InkWell(
                      borderRadius: BorderRadius.circular(chrome.buttonRadius),
                      onTap: () => _activateEditorAt(
                        problemOffset.clamp(0, _text.text.length),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: validityIndicator,
                      ),
                    )
                  : validityIndicator,
            ),
            JsonEditorStatusBarSeparator(style: style),
            Flexible(
              child: JsonEditorStatusBarText(
                strings.codeLineCount(lineCount),
                style: style,
              ),
            ),
            if (editing && _session.isDiverged) ...[
              JsonEditorStatusBarSeparator(style: style),
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                      child: const SizedBox(width: 6, height: 6),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: JsonEditorStatusBarText(
                        strings.pendingDraft,
                        style: style,
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
        dataIsSource: widget._dataIsSource,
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
    final baseTextStyle = style.measurementTextStyle.copyWith(
      inherit: false,
      textBaseline: TextBaseline.alphabetic,
      height: 1.65,
      letterSpacing: 0,
      color: foreground,
    );

    // Paint the style's background like Tree does, so a light style on a
    // dark app (or the reverse) colors the whole pane, not just its bars.
    return ColoredBox(
      color: style.palette.background ?? Colors.transparent,
      child: ListenableBuilder(
        listenable: _outerListenable!,
        builder: (context, _) {
          final document = _doc.document;
          if (document.root == null) {
            return widget.emptyBuilder?.call(context) ??
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.code_rounded,
                        size: 28,
                        color: foreground.withValues(alpha: 0.35),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        strings.emptyTitle,
                        style: TextStyle(
                          color: foreground.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                );
          }
          _window.theme = style;
          final sameViewerDocument = identical(_indexedDocument, document);
          final viewerIndentSpaces = widget.options.indentSpaces;
          if (!_editing &&
              (!sameViewerDocument ||
                  _viewer == null ||
                  _indexedViewerIndentSpaces != viewerIndentSpaces)) {
            final beforeMatches = _session.searchMatches;
            final beforeError = _session.searchError;
            final beforeCurrent = _session.currentSearchMatchIndex;
            final viewer = _CodeLines(_prettyText);
            final previous = _viewer;
            // Reindenting the same document keeps fold opener line numbers.
            if (sameViewerDocument && previous != null) {
              for (final line in previous.collapsed) {
                viewer.collapse(line);
              }
            }
            _indexedDocument = document;
            _indexedViewerIndentSpaces = viewerIndentSpaces;
            _viewer = viewer;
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
              !_locked &&
              _draftIsValidJson &&
              _doc.maxHistoryEntries > 0;
          return JsonCodePerfCounters.time(
            'paneBuild',
            () => Focus(
              canRequestFocus: false,
              onKeyEvent: _onPaneKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showToolbar)
                    _toolbar(context, strings, style, stale)
                  else if (_editing && !_locked && (stale || diverged))
                    _commitStrip(context, strings, style, stale),
                  if (widget.showSearchBar && _session.searchVisible)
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
                          enableReplace: _editing && !_locked,
                          replaceExpanded: _replaceExpanded,
                          onReplaceExpandedChanged: (value) =>
                              setState(() => _replaceExpanded = value),
                          onReplace: (replacement) =>
                              _session.replaceCurrent(replacement).count,
                          onReplaceAll: (replacement) =>
                              _session.replaceAll(replacement).count,
                          canReplace:
                              _editing &&
                              !_locked &&
                              _session.searchMatchCount > 0,
                          canReplaceAll:
                              _editing &&
                              !_locked &&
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
                                enableReplace: _editing && !_locked,
                                isReplaceExpanded: _replaceExpanded,
                                setReplaceExpanded: (value) =>
                                    setState(() => _replaceExpanded = value),
                              ),
                              defaultSearchBar,
                            ) ??
                            defaultSearchBar;
                      },
                    ),
                  JsonDuplicateKeysNotice(
                    document: _doc,
                    style: style,
                    strings: strings,
                  ),
                  if (_permissionLocked)
                    JsonEditorNotice(
                      message: strings.edit.permissionRestricted,
                      severity: JsonEditorNoticeSeverity.info,
                      messageKey: const ValueKey(
                        'jsonCodePermissionRestricted',
                      ),
                      style: style,
                      strings: strings,
                    ),
                  if (error != null)
                    JsonEditorNotice(
                      message: error,
                      severity: stale
                          ? JsonEditorNoticeSeverity.warning
                          : JsonEditorNoticeSeverity.error,
                      messageKey: const ValueKey('jsonCodeError'),
                      onDismiss: stale
                          ? null
                          : () => setState(() => _error = null),
                      actions: [
                        if (showOverwrite)
                          JsonEditorButton(
                            icon: Icons.warning_amber_rounded,
                            label: strings.replaceWithDraft,
                            tooltip: strings.replaceWithDraft,
                            size: JsonEditorButtonSize.forBar(
                              context,
                              style: style,
                            ).stepDown(1),
                            labelMode: JsonEditorButtonLabelMode.always,
                            variant: JsonEditorButtonVariant.destructive,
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
                              listenable: _editorBodyListenable,
                              builder: (context, _) =>
                                  JsonCodePerfCounters.time(
                                    'buildLines',
                                    () => _buildLines(
                                      _text.lines,
                                      baseTextStyle,
                                      foreground,
                                      strings,
                                      style,
                                    ),
                                  ),
                            )
                          : ListenableBuilder(
                              listenable: _searchVersion,
                              builder: (context, _) =>
                                  JsonCodePerfCounters.time(
                                    'buildLines',
                                    () => _buildLines(
                                      _ensureViewer(),
                                      baseTextStyle,
                                      foreground,
                                      strings,
                                      style,
                                    ),
                                  ),
                            ),
                    ),
                  ),
                  if (widget.showStatusBar) _buildStatusBar(strings, style),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLines(
    _CodeLines lines,
    TextStyle base,
    Color foreground,
    JsonEditorStrings strings,
    JsonEditorStyle theme,
  ) {
    final visibleCount = lines.visibleCount;
    final scaler = MediaQuery.textScalerOf(context);
    final indentSpaces = widget.options.indentSpaces;
    if (_metricsBaseStyle != base ||
        _metricsScaler != scaler ||
        _metricsIndentSpaces != indentSpaces) {
      final strut = StrutStyle.fromTextStyle(base, forceStrutHeight: true);
      final painter = TextPainter(
        text: TextSpan(text: 'M', style: base),
        strutStyle: strut,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      _metricsBaseStyle = base;
      _metricsScaler = scaler;
      _metricsAdvance = painter.width;
      _metricsLineHeight = painter.height;
      _metricsStrut = strut;
      // A fallback font can give spaces and letters different advances.
      // Measure the whitespace run used by the syntax-highlighted text.
      painter.text = TextSpan(text: '${' ' * indentSpaces}M', style: base);
      painter.layout();
      _metricsIndentSpaces = indentSpaces;
      _metricsIndentWidth = painter
          .getOffsetForCaret(TextPosition(offset: indentSpaces), Rect.zero)
          .dx;
      painter.dispose();
    }
    final advance = _metricsAdvance;
    final lineHeight = _metricsLineHeight;
    final strut = _metricsStrut!;
    _charAdvance = advance;
    _codeLineHeight = lineHeight;
    final guideStyle = widget.options.indentGuideStyle;
    final guidesOn = widget.options.showIndentGuides && guideStyle.visible;
    final guideColor =
        guideStyle.color ?? theme.palette.bracket.withValues(alpha: 0.30);
    final activeGuideColor = theme.palette.focusRing.withValues(alpha: 0.65);
    final gutter = lines.starts.length.toString().length * advance + 42;
    final current = _editing ? lines.lineAt(_text.selection.extentOffset) : -1;
    final activeScope = guidesOn && current >= 0
        ? _resolveActiveScope(lines, current, widget.options.indentSpaces)
        : null;
    final syntax = _editing ? _syntaxFor(_text.text) : null;
    final errorLine =
        (syntax != null && !syntax.valid && syntax.errorOffset != null)
        ? lines.lineAt(syntax.errorOffset!.clamp(0, _text.text.length))
        : -1;
    final errorColor =
        theme.palette.error ?? Theme.of(context).colorScheme.error;
    // One snapshot for the whole build: per-line reads are O(1) instead of
    // copying the match list for every rendered line.
    final searchMatches = _session.searchMatches;
    final currentMatchIndex = _session.currentSearchMatchIndex;
    final muted = foreground.withValues(alpha: 0.56);
    final border = foreground.withValues(alpha: 0.12);
    final activeLineFill = foreground.withValues(alpha: 0.045);
    final longest = lines.longestVisibleLength;

    Widget marker(int line) {
      final collapsed = lines.isCollapsed(line);
      final foldable = lines.folds.containsKey(line);
      final isErrorLine = line == errorLine;
      final isCurrentLine = current == line;
      final number = Text(
        '${line + 1}',
        style: base.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
          color: isErrorLine
              ? errorColor
              : isCurrentLine
              ? foreground
              : muted,
          fontWeight: isErrorLine || isCurrentLine ? FontWeight.w600 : null,
        ),
      );
      final body = Container(
        width: gutter,
        height: lineHeight,
        decoration: BoxDecoration(
          color: isErrorLine
              ? errorColor.withValues(alpha: 0.14)
              : isCurrentLine
              ? foreground.withValues(alpha: 0.08)
              : null,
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
      final Widget gutterBody = !_editing
          ? SelectionContainer.disabled(child: body)
          : body;
      if (!foldable) return gutterBody;
      return TextFieldTapRegion(
        child: Tooltip(
          message:
              '${collapsed ? strings.expandSubtree : strings.collapseSubtree} · ${line + 1}',
          child: InkWell(
            key: ValueKey('jsonCodeFold-$line'),
            onTap: () {
              if (_editing) {
                _text.toggle(line);
              } else {
                setState(() {
                  if (!lines.expand(line)) lines.collapse(line);
                });
              }
            },
            child: gutterBody,
          ),
        ),
      );
    }

    final textWidth = longest * advance + 36;
    final selectionColor =
        DefaultSelectionStyle.of(context).selectionColor ??
        Theme.of(context).textSelectionTheme.selectionColor ??
        Theme.of(context).colorScheme.primary.withValues(alpha: 0.4);
    final draftSelection = _editing ? _text.selection : null;

    Widget lineRow(int index) {
      final line = lines.visibleLineAt(index);
      final lineLength = lines.lineTextLength(line);
      final block = _editing ? _editorSliceBlock : _viewerSliceBlock;
      final sliceStart = lineLength <= _renderedLineMaxChars
          ? 0
          : math.min(block, lineLength - _renderedLineMaxChars);
      final sliceEnd = math.min(lineLength, sliceStart + _renderedLineMaxChars);
      // The line ranges are already limited to the slice; shift them to it.
      List<_MatchRange> shifted(List<_MatchRange> ranges) => [
        for (final range in ranges)
          (
            start: range.start - sliceStart,
            end: range.end - sliceStart,
            current: range.current,
          ),
      ];
      var spans = _applyMatchHighlights(
        _highlight(lines.lineTextSlice(line, sliceStart, sliceEnd), theme),
        shifted(
          _viewerLineRanges(
            lines,
            line,
            searchMatches,
            currentMatchIndex,
            from: sliceStart,
            to: sliceEnd,
          ),
        ),
        theme,
      );
      if (draftSelection != null &&
          draftSelection.isValid &&
          !draftSelection.isCollapsed) {
        spans = _applyBackground(
          spans,
          shifted(
            _viewerLineRanges(
              lines,
              line,
              [JsonTextMatch(draftSelection.start, draftSelection.end)],
              -1,
              from: sliceStart,
              to: sliceEnd,
            ),
          ),
          selectionColor,
          base,
        );
      }
      Widget text = Text.rich(
        TextSpan(children: spans),
        style: base,
        maxLines: 1,
        softWrap: false,
      );
      if (sliceStart > 0) {
        // The slice is laid out at its true column: scrolling reaches every
        // offset even though only a bounded part is ever built.
        text = Row(
          children: [
            SizedBox(width: sliceStart * advance),
            Flexible(child: text),
          ],
        );
      }
      if (_editing && !_locked) {
        // Rows outside the mounted window are plain text: a tap mounts
        // the edit field around the tapped position.
        text = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final column = (details.localPosition.dx / advance).round();
            final end = lines.isCollapsed(line)
                ? lines.folds[line]!.start
                : lines.endOf(line);
            _activateEditorAt(
              math.min(lines.starts[line] + math.max(0, column), end),
            );
          },
          child: text,
        );
      }
      Widget row = Row(
        children: [
          marker(line),
          const SizedBox(width: 10),
          Expanded(child: text),
        ],
      );
      if (current == line) {
        row = ColoredBox(color: activeLineFill, child: row);
      } else if (errorLine == line) {
        row = ColoredBox(color: errorColor.withValues(alpha: 0.07), child: row);
      }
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
                  indentWidth: _metricsIndentWidth,
                  indentSpaces: indentSpaces,
                  textX: gutter + 10,
                  activeScope: activeScope,
                ),
                pattern: guideStyle.pattern,
                color: guideColor,
                width: guideStyle.width,
                activeColor: activeGuideColor,
                phaseOffset: index * lineHeight,
              ),
            ),
          ),
          row,
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        Widget withMatchLens(Widget viewport) {
          final matchDisplayLines = visibleCount > 0
              ? _resolveMatchDisplayLines(searchMatches, lines)
              : const <int>[];
          int? activeMatchLine;
          if (matchDisplayLines.isNotEmpty &&
              currentMatchIndex >= 0 &&
              currentMatchIndex < searchMatches.length) {
            activeMatchLine = lines.displayIndexOf(
              lines.lineAt(searchMatches[currentMatchIndex].start),
            );
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              viewport,
              if (matchDisplayLines.isNotEmpty)
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  end: widget.showScrollbar ? 12 : 2,
                  width: 8,
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: ScrollbarMatchPainter(
                          matchIndices: matchDisplayLines,
                          totalNodes: visibleCount,
                          markerColor:
                              (theme.palette.matchFill ??
                                      Theme.of(context)
                                          .colorScheme
                                          .primaryContainer)
                                  .withValues(alpha: 0.8),
                          activeMatchIndex: activeMatchLine,
                          activeMarkerColor:
                              theme.palette.currentMatchFill ??
                              Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        }

        if (!_editing) {
          return withMatchLens(
            SelectionArea(
              child: JsonEditorViewport(
                width: math.max(textWidth + gutter, constraints.maxWidth),
                horizontalController: _viewerHScroll,
                verticalController: _viewerVScroll,
                listKey: const ValueKey('jsonCodeList'),
                showScrollbar: widget.showScrollbar,
                thumbVisibility: widget.scrollbarThumbVisibility,
                rowHeight: lineHeight.ceilToDouble(),
                count: visibleCount,
                buildRow: (context, index) => lineRow(index),
              ),
            ),
          );
        }
        if (_windowDirty) _syncWindowFromDraft();
        final mountField = _fieldMounted;
        final windowFirst = mountField
            ? lines.displayIndexOf(lines.lineAt(_winStart))
            : 0;
        final windowEnd = mountField
            ? lines.displayIndexOf(lines.lineAt(_winEnd)) + 1
            : 0;
        final windowLines = mountField
            ? JsonCodePerfCounters.time(
                'windowLines',
                () => [
                  for (var idx = windowFirst; idx < windowEnd; idx++)
                    lines.visibleLineAt(idx),
                ],
              )
            : const <int>[];
        JsonCodePerfCounters.time('matchRanges', () {
          if (!mountField || searchMatches.isEmpty) {
            _window.matchRanges = const [];
            return;
          }
          var lo = 0;
          var hi = searchMatches.length;
          while (lo < hi) {
            final mid = (lo + hi) >> 1;
            if (searchMatches[mid].end <= _winStart) {
              lo = mid + 1;
            } else {
              hi = mid;
            }
          }
          final ranges = <_MatchRange>[];
          for (var i = lo; i < searchMatches.length; i++) {
            final match = searchMatches[i];
            if (match.start >= _winEnd) break;
            ranges.add((
              start: math.max(0, match.start - _winStart),
              end: math.min(_winEnd, match.end) - _winStart,
              current: i == currentMatchIndex,
            ));
          }
          _window.matchRanges = ranges;
        });
        Widget? windowBox;
        if (mountField) {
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
              controller: _window,
              focusNode: _focus,
              autofocus: widget.autofocus,
              autocorrect: false,
              enableSuggestions: false,
              smartQuotesType: SmartQuotesType.disabled,
              smartDashesType: SmartDashesType.disabled,
              maxLines: null,
              style: base,
              strutStyle: strut,
              cursorColor: theme.palette.focusRing,
              keyboardType: TextInputType.multiline,
              decoration: null,
              scrollPadding: EdgeInsets.all(lineHeight * 2),
            ),
          );
          windowBox = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: gutter,
                height: windowLines.length * lineHeight,
                child: _WindowGutter(
                  scroll: _editorScroll,
                  top: windowFirst * lineHeight,
                  lineHeight: lineHeight,
                  viewportHeight: constraints.maxHeight,
                  windowLines: windowLines,
                  builder: marker,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Focus(
                  onKeyEvent: _onEditorKey,
                  child: RepaintBoundary(
                    child: Stack(
                      children: [
                        if (current >= 0)
                          for (var i = 0; i < windowLines.length; i++)
                            if (windowLines[i] == current)
                              Positioned(
                                top: i * lineHeight,
                                left: 0,
                                right: 0,
                                height: lineHeight,
                                child: IgnorePointer(
                                  child: ColoredBox(color: activeLineFill),
                                ),
                              ),
                        if (errorLine >= 0 && errorLine != current)
                          for (var i = 0; i < windowLines.length; i++)
                            if (windowLines[i] == errorLine)
                              Positioned(
                                top: i * lineHeight,
                                left: 0,
                                right: 0,
                                height: lineHeight,
                                child: IgnorePointer(
                                  child: ColoredBox(
                                    color: errorColor.withValues(alpha: 0.07),
                                  ),
                                ),
                              ),
                        if (guidesOn)
                          Positioned.fill(
                            child: CustomPaint(
                              key: const ValueKey('jsonCodeIndentGuides'),
                              painter: _CodeGuidePainter(
                                segments: _codeGuideSegments(
                                  lines,
                                  windowLines,
                                  lineHeight: lineHeight,
                                  indentWidth: _metricsIndentWidth,
                                  indentSpaces: indentSpaces,
                                  textX: 0,
                                  activeScope: activeScope,
                                ),
                                pattern: guideStyle.pattern,
                                color: guideColor,
                                width: guideStyle.width,
                                activeColor: activeGuideColor,
                                phaseOffset: windowFirst * lineHeight,
                              ),
                            ),
                          ),
                        field,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        return withMatchLens(
          JsonEditorViewport(
            width: math.max(textWidth + gutter + 10, constraints.maxWidth),
            horizontalController: _editorHScroll,
            verticalController: _editorScroll,
            listKey: const ValueKey('jsonCodeEditorList'),
            showScrollbar: widget.showScrollbar,
            thumbVisibility: widget.scrollbarThumbVisibility,
            rowHeight: lineHeight,
            count: visibleCount,
            buildRow: (context, index) => lineRow(index),
            window: (
              start: windowFirst,
              end: windowEnd,
              child: windowBox ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}

/// Line-number gutter for the mounted window: builds markers only for the
/// window lines currently inside the viewport.
class _WindowGutter extends StatefulWidget {
  const _WindowGutter({
    required this.scroll,
    required this.top,
    required this.lineHeight,
    required this.viewportHeight,
    required this.windowLines,
    required this.builder,
  });

  final ScrollController scroll;

  /// Content offset of the window's first line.
  final double top;
  final double lineHeight;
  final double viewportHeight;
  final List<int> windowLines;
  final Widget Function(int line) builder;

  @override
  State<_WindowGutter> createState() => _WindowGutterState();
}

class _WindowGutterState extends State<_WindowGutter> {
  int _first = 0;
  int _last = 0;

  ({int first, int last}) _range() {
    final offset = widget.scroll.hasClients ? widget.scroll.offset : 0.0;
    final first = math.max(
      0,
      ((offset - widget.top) / widget.lineHeight).floor(),
    );
    final last = math.min(
      widget.windowLines.length,
      ((offset + widget.viewportHeight - widget.top) / widget.lineHeight)
              .ceil() +
          1,
    );
    return (first: first, last: last);
  }

  void _onScroll() {
    final next = _range();
    if (next.first == _first && next.last == _last) return;
    setState(() {
      _first = next.first;
      _last = next.last;
    });
  }

  @override
  void initState() {
    super.initState();
    final r = _range();
    _first = r.first;
    _last = r.last;
    widget.scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant _WindowGutter old) {
    super.didUpdateWidget(old);
    if (widget.scroll != old.scroll) {
      old.scroll.removeListener(_onScroll);
      widget.scroll.addListener(_onScroll);
    }
    final r = _range();
    _first = r.first;
    _last = r.last;
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = _first; i < _last; i++)
            Positioned(
              key: ValueKey(widget.windowLines[i]),
              top: i * widget.lineHeight,
              left: 0,
              child: widget.builder(widget.windowLines[i]),
            ),
        ],
      ),
    );
  }
}
