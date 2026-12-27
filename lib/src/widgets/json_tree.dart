import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_document_controller.dart';
import '../controller/json_pane_binding.dart';
import '../controller/json_replace_preview.dart';
import '../controller/json_tree_editing_target.dart';
import '../controller/json_tree_engine.dart';
import '../controller/json_tree_session.dart';
import '../core/json_document.dart';
import '../core/json_document_change.dart';
import '../core/json_edit.dart';
import '../core/json_edit_validation.dart';
import '../core/json_node.dart';
import '../core/json_number.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../core/json_path_format.dart';
import '../core/json_schema.dart' show propertySchemaForKey;
import '../core/json_tree_format.dart';
import '../core/json_tree_replace.dart';
import '../l10n/json_tree_strings.dart';
import '../painters/scrollbar_match_painter.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_duplicate_keys_notice.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_menu.dart';
import 'chrome/json_editor_notice.dart';
import 'chrome/json_empty_document.dart';
import 'chrome/json_save_shortcut.dart';
import 'json_csv_dialog.dart';
import 'json_document_host.dart';
import 'json_editor_date_time_picker.dart';
import 'json_editor_host_binding.dart';
import 'json_editor_options.dart';
import 'json_editor_toolbar.dart';
import 'json_history_permission.dart';
import 'json_row_drag.dart';
import 'json_transform_dialog.dart';
import 'json_tree_action_sheet.dart';
import 'json_tree_clipboard.dart';
import 'json_tree_color_picker.dart';
import 'json_tree_context_menu.dart';
import 'json_tree_full_value_dialog.dart';
import 'json_tree_node_editor.dart';
import 'json_tree_row.dart';
import 'json_tree_row_data.dart';
import 'json_tree_search_bar.dart';
import 'json_tree_selection_bar.dart';
import 'json_tree_slot_builders.dart';
import 'json_tree_status_bar.dart';
import 'json_tree_sticky_parents.dart';
import 'json_tree_web_context_menu.dart';
import 'json_value_typing.dart';
import 'row_text_builder.dart';

/// A Flutter widget for displaying JSON in an expandable, searchable tree.
///
/// Use [JsonTree] with `data` when the widget should create, load, and
/// dispose its own document controller and tree session. Use
/// [JsonTree.controlled] with an externally owned `JsonDocumentController`
/// (and optionally a `JsonTreeSession`) when the caller owns the document
/// lifecycle. To switch between tree, code, and table presentations, use
/// `JsonEditor` instead; this widget always shows the tree.
///
/// Editing is opt-in: [readOnly] defaults to `true`.
class JsonTree extends StatefulWidget {
  /// Creates a tree that parses [data] with internally owned controllers.
  const JsonTree({
    super.key,
    this.data,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonTreeOptions(),
    this.onJsonCopied,
    this.onPathCopied,
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showSelectionBar = true,
    this.selectionBarBuilder,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.onEditRejected,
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

  /// Creates a tree that parses encoded JSON [source] with internally owned
  /// controllers.
  ///
  /// [source] must be valid JSON text; use the default constructor to show an
  /// already decoded value, including a literal string.
  const JsonTree.source({
    super.key,
    required String source,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonTreeOptions(),
    this.onJsonCopied,
    this.onPathCopied,
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showSelectionBar = true,
    this.selectionBarBuilder,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.onEditRejected,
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

  /// Creates a tree driven by externally owned controllers.
  ///
  /// [document] is expected to have data already loaded, avoiding an empty
  /// first frame and a second source of truth. When [session] is omitted,
  /// the widget creates (and disposes) an internal session bound to
  /// [document]; share [document] across panes with a distinct supplied
  /// session per pane. The widget never loads or disposes caller-owned
  /// controllers.
  const JsonTree.controlled({
    super.key,
    required JsonDocumentController document,
    this.session,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.options = const JsonTreeOptions(),
    this.onJsonCopied,
    this.onPathCopied,
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showSearchBar = true,
    this.initiallySearchVisible = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.onSave,
    this.showSelectionBar = true,
    this.selectionBarBuilder,
    this.showStatusBar = true,
    this.statusBarBuilder,
    this.searchBarBuilder,
    this.onEditRejected,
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

  /// JSON data to display. May be a `Map`, `List`, JSON string, or scalar.
  ///
  /// Only used by the default constructor, which owns its controllers. A
  /// controlled tree gets its data from the supplied document controller.
  ///
  /// Rebuilding with an equal value, or with the document `onChanged` last
  /// reported, keeps the user's edits, undo history, and expansion. To start
  /// over from the original data, change the widget's [key].
  final Object? data;

  /// Whether [data] holds encoded JSON source rather than a decoded value.
  final bool _dataIsSource;

  /// Externally owned document controller (controlled constructor only).
  final JsonDocumentController? document;

  /// Externally owned tree session, or `null` for an internal session.
  final JsonTreeSession? session;

  /// Whether the tree is read-only (the default) and only offers viewer
  /// actions.
  ///
  /// Set to `false` to enable the toolbar history actions, editing row
  /// actions, editing context-menu entries, and editing keyboard
  /// shortcuts.
  final bool readOnly;

  /// Per-node editing permission gate.
  ///
  /// Checked before any tree edit affordance, context-menu entry, shortcut,
  /// or row action is shown or run. Structural limits still apply.
  final JsonEditorCanEdit? canEdit;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Localized strings override.
  ///
  /// When omitted, resolves from [Localizations] or falls back to
  /// [JsonEditorStrings.defaults].
  final JsonEditorStrings? strings;

  /// Tree-specific behavior settings.
  final JsonTreeOptions options;

  /// Called when a JSON value, subtree, or selection is copied.
  final ValueChanged<String>? onJsonCopied;

  /// Called when a path is copied.
  final ValueChanged<String>? onPathCopied;

  /// Whether a vertical [Scrollbar] wraps the tree viewport.
  final bool showScrollbar;

  /// Overrides [Scrollbar.thumbVisibility] when [showScrollbar] is `true`.
  final bool? scrollbarThumbVisibility;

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

  /// Whether `Ctrl`/`Cmd`+`F` toggles the search bar visible/hidden.
  final bool enableSearchShortcut;

  /// Called when user interaction shows or hides the search bar.
  final ValueChanged<bool>? onSearchVisibilityChanged;

  /// Loading state builder.
  final WidgetBuilder? loadingBuilder;

  /// Error state builder.
  final JsonEditorErrorBuilder? errorBuilder;

  /// Empty state builder.
  final WidgetBuilder? emptyBuilder;

  /// Width below which chrome and row actions switch to compact layouts.
  final double narrowLayoutBreakpoint;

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

  /// Whether the selection bar slot is shown while rows are selected.
  ///
  /// Hiding it never disables selection state or shortcuts; when
  /// selection is enabled and this is `false`, the status bar shows the
  /// selection controls instead.
  final bool showSelectionBar;

  /// Builds custom content for the selection bar slot.
  final JsonTreeSelectionBarBuilder? selectionBarBuilder;

  /// Whether the shared status bar (focused-node breadcrumb) is shown.
  final bool showStatusBar;

  /// Builds custom content for the status bar slot.
  final JsonTreeStatusBarBuilder? statusBarBuilder;

  /// Builds custom content for the search bar slot.
  ///
  /// The slot is shown while search is visible ([showSearchBar] or the
  /// search shortcut); the builder receives the default shared find bar.
  final JsonTreeSearchBarBuilder? searchBarBuilder;

  /// Called whenever an edit is rejected by validation.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// Maximum nesting depth accepted when parsing [data] (default
  /// [kMaxJsonDepth]).
  ///
  /// Only the default constructor parses data, so only it exposes this
  /// parameter.
  final int maxParseDepth;

  /// Maximum number of nodes emitted when parsing [data] (default
  /// [kMaxJsonNodes]).
  ///
  /// Only the default constructor parses data, so only it exposes this
  /// parameter.
  final int maxParseNodes;

  /// Whether to parse in a background isolate.
  final bool parseInIsolate;

  /// Whether string values that decode as JSON objects or arrays expand
  /// into inspectable nested-JSON children (default `false`).
  ///
  /// Only the default constructor parses data, so only it exposes this
  /// parameter; controlled trees get the behavior from the document their
  /// controller loaded.
  final bool parseNestedJsonStrings;

  /// Maximum string length inspected for nested JSON (default
  /// [kDefaultNestedJsonStringMaxLength]).
  final int nestedJsonStringMaxLength;

  /// Called after an edit is applied, undone, or redone.
  ///
  /// Only used by the default constructor, which owns its document
  /// controller; forwarded to it.
  final ValueChanged<JsonDocumentChange>? onChanged;

  /// Validator run after built-in structural validation for every edit.
  ///
  /// Only used by the default constructor; forwarded to its owned document
  /// controller, where the validator canonically lives.
  final JsonEditValidator? validator;

  /// JSON Schema (decoded JSON or boolean) the document is validated
  /// against.
  ///
  /// Only used by the default constructor; forwarded to its owned document
  /// controller. With [JsonTree.controlled], set the schema on the supplied
  /// document controller instead.
  final Object? schema;

  @override
  State<JsonTree> createState() => _JsonTreeState();
}

/// Before child `gap` of a collection, shown at `depth`.
typedef _DropPlace = ({JsonNodeId parentId, int gap, int depth});

class _JsonTreeState extends State<JsonTree> {
  /// Session/engine/document resolved by the [JsonDocumentHost] builder.
  ///
  /// Storage is nullable because a supplied session can only be bound once
  /// the host provides the document controller; the non-null getters below
  /// are safe after the first bind (every other use site runs post-bind).
  JsonTreeSession? _sessionState;
  JsonDocumentController? _documentState;
  JsonTreeEngine? _engineState;
  bool _ownsSession = true;
  JsonPaneBinding Function(bool Function())? _transitionGuardSink;
  JsonPaneBinding? _transitionGuardBinding;
  bool Function()? _transitionGuard;
  JsonPaneBinding? _sessionBinding;
  JsonTreeSession? _pendingSessionStateNotify;
  bool _lifecycleSuspended = false;
  bool _bound = false;
  JsonTreeSession? _boundWidgetSession;
  int _appliedInitialDepthGeneration = -1;
  int _ownedReloadRevision = 0;
  bool _suppressNextInlineBlur = false;
  bool _expandedInlineEditor = false;

  JsonTreeSession get _session => _sessionState!;
  JsonDocumentController get _documentController => _documentState!;
  JsonTreeEngine get _controller => _engineState!;

  late ScrollController _scrollController;
  bool _ownsScrollController = true;
  late ScrollController _horizontalController;
  bool _ownsHorizontalController = true;

  JsonDocument? _lastDocument;
  int _lastLoadGeneration = -1;
  JsonEditorStyle? _resolvedStyle;
  JsonEditorStrings? _resolvedStrings;

  final Map<JsonNodeId, FocusNode> _focusNodes = {};
  final ValueNotifier<JsonNodeId?> _activeId = ValueNotifier<JsonNodeId?>(null);
  final ValueNotifier<({JsonNodeId? prev, JsonNodeId? next})?>
  _activeTransition = ValueNotifier(null);
  final ValueNotifier<JsonTreeScopeHighlight?> _hoveredScope =
      ValueNotifier<JsonTreeScopeHighlight?>(null);
  final ValueNotifier<JsonTreeScopeTransition?> _hoveredScopeTransition =
      ValueNotifier<JsonTreeScopeTransition?>(null);
  final ValueNotifier<JsonNodeId?> _toolbarFocusId = ValueNotifier<JsonNodeId?>(
    null,
  );
  final ValueNotifier<JsonNodeId?> _footerId = ValueNotifier<JsonNodeId?>(null);
  final ValueNotifier<double> _stickyOffset = ValueNotifier<double>(0);
  Listenable? _toolbarListenable;
  late final FocusNode _searchFocus = FocusNode(
    debugLabel: 'JsonTreeSearch',
    onKeyEvent: _onSearchFocusKey,
  );
  late final FocusNode _replaceFocus = FocusNode(
    debugLabel: 'JsonTreeReplace',
    onKeyEvent: _onSearchFocusKey,
  );
  bool _isSearchVisible = false;
  bool _isReplaceExpanded = false;
  JsonNodeId? _pendingFocusId;
  JsonNodeId? _lastScrolledMatchId;

  /// Steps through the matches that this pane scrolled for.
  int _seenSearchSteps = 0;
  double? _measuredRowHeight;
  TextStyle? _measuredTextStyle;
  TextScaler? _measuredTextScaler;
  TextDirection? _measuredTextDirection;
  bool? _measuredShowDefaultRowActions;
  Object? _measuredRowActionsBuilder;
  bool? _measuredEnableSelection;
  JsonEditorSelectionIndicator? _measuredSelectionIndicator;
  double? _measuredFontSize;
  double? _measuredActionExtent;
  double? _measuredVerticalPadding;
  double? _measuredWidestRowWidth;
  Object? _widestToken;
  JsonEditorStyle? _widestStyle;
  JsonEditorStrings? _widestStrings;
  TextScaler? _widestTextScaler;
  TextDirection? _widestTextDirection;
  bool? _widestEnableSelection;
  bool? _widestShowRowActions;
  double? _widestMaxWidth;
  JsonTreeFormat? _widestFormat;
  double? _widestExtent;
  JsonNodeId? _widestNodeId;
  int _widestRowComputations = 0;

  /// How many times the widest-row estimate was computed from scratch.
  ///
  /// Internal test hook: a proven scalar edit that cannot change the widest
  /// row must not increment it, while a presentation or winner change does.
  @internal
  int get widestRowComputations => _widestRowComputations;

  final MenuController _menuController = MenuController();
  JsonNode? _menuNode;
  JsonTreeContextMenuTarget _menuTarget = JsonTreeContextMenuTarget.row;
  JsonTreeScopeHighlight? _menuScope;
  List<JsonTreeContextMenuItem> _menuItems = const [];
  Offset? _menuPosition;
  bool _keyboardNavigationActive = false;
  bool _webContextMenuSuppressed = false;
  String? _editStatusMessage;
  Timer? _editStatusTimer;
  String? _noticeMessage;
  bool _toolbarCopied = false;
  Timer? _toolbarCopyTimer;

  void _setTransitionGuard(bool Function()? guard) {
    _transitionGuard = guard;
    _transitionGuardBinding?.release();
    _transitionGuardBinding = null;
    if (guard != null) {
      _transitionGuardBinding = _transitionGuardSink?.call(guard);
    }
  }

  /// Commits an open inline edit; `false` keeps it open with its error.
  bool _commitEdits() => _transitionGuard?.call() ?? true;

  void _saveFromShortcut() {
    if (_sessionBinding == null || !_commitEdits()) return;
    final document = _documentController;
    if (!document.isDirty) return;
    jsonEditorSaveHandler(
      document,
      widget.onSave,
      commitEdits: _commitEdits,
    )?.call();
  }

  void _scheduleDetachedNotify(JsonTreeSession session) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!session.isDisposed) session.notifyPaneStateChanged();
    });
  }

  void _onFocusIdentityChanged() => _scheduleSessionStateNotify();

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

  void _setKeyboardNavigation(bool active) {
    if (_keyboardNavigationActive == active) return;
    setState(() => _keyboardNavigationActive = active);
  }

  /// Suppresses the browser's native context menu while the pointer hovers
  /// this tree on web, so right-click shows only the tree's own menu.
  void _acquireWebContextMenuSuppression() {
    if (_webContextMenuSuppressed || !widget.options.enableContextMenu) return;
    _webContextMenuSuppressed = true;
    JsonTreeWebContextMenuSuppressor.acquire();
  }

  void _releaseWebContextMenuSuppression() {
    if (!_webContextMenuSuppressed) return;
    _webContextMenuSuppressed = false;
    JsonTreeWebContextMenuSuppressor.release();
  }

  // Single inline edit session. The draft lives here, not in the row, so
  // scrolling (or a kept-alive row being rebuilt) never loses typed text.
  final TextEditingController _inlineText = TextEditingController();
  late final FocusNode _inlineFocus = FocusNode(
    debugLabel: 'JsonTreeInlineEditor',
    onKeyEvent: _onInlineKey,
  );
  JsonNodeId? _inlineNodeId;
  JsonTreeEditField _inlineField = JsonTreeEditField.value;
  bool _inlineProvisional = false;
  _ProvisionalPermission? _provisionalPermission;
  bool _inlineDirty = false;
  String _draftKey = '';
  String _draftValue = '';
  String _initialValueText = '';
  String? _inlineError;
  Timer? _inlineValidationTimer;
  bool _endingInlineSession = false;

  /// Whether the inline editor's schema-enum menu is currently open.
  bool _inlineEnumMenuOpen = false;

  /// Width of the tree viewport from the most recent layout pass.
  double? _viewportWidth;

  JsonTreeEngine get controller => _controller;
  JsonEditorStyle get _style => _resolvedStyle ?? JsonEditorStyle.defaults;

  JsonEditorStrings get _strings =>
      widget.strings ??
      Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
      JsonEditorStrings.defaults;

  /// Binds the host-provided [document] and the tree session for this pane.
  ///
  /// Runs inside the [JsonDocumentHost] builder (build), like the code and
  /// table panes' binding: a supplied session is adopted, otherwise an
  /// internal session is created (and owned) on first bind. Caller-owned
  /// documents and sessions are never loaded or disposed here; the host
  /// owns the document lifecycle. A session or document swap tears the old
  /// binding down silently (no notifications during build) and rebinds.
  void _bindDocument(JsonDocumentController document) {
    final suppliedSession = widget.session;
    final sessionSwapped =
        _bound && !identical(suppliedSession, _boundWidgetSession);
    final documentSwapped = _bound && !identical(_documentState, document);
    if (!_bound || sessionSwapped || documentSwapped) {
      if (_bound) {
        final previousSession = _sessionState;
        final previousOwned = _ownsSession;
        _sessionBinding?.release();
        _sessionBinding = null;
        if (previousSession != null && !previousOwned) {
          _scheduleDetachedNotify(previousSession);
        }
        _detachControllerListeners();
        _toolbarListenable = null;
        _setTransitionGuard(null);
        _resetInlineSession(clearText: false);
        _resetFocusState();
        if (previousOwned) previousSession?.dispose();
        _sessionState = null;
        _engineState = null;
      }
      final JsonTreeSession session;
      if (suppliedSession != null) {
        // A tree session is bound to one document controller for life
        // (its engine reads that controller's core directly), so a
        // session bound elsewhere can never present this document.
        // Fail loudly in every build mode instead of silently showing
        // the other controller's document under this one's toolbar.
        if (!identical(suppliedSession.documentController, document)) {
          throw StateError(
            'JsonTree.controlled session must be bound to the supplied document',
          );
        }
        _ownsSession = false;
        session = suppliedSession;
      } else {
        _ownsSession = true;
        session = JsonTreeSession(
          document: document,
          strings: widget.strings,
          format: widget.options.format,
          chunkSize: widget.options.chunkSize,
        );
      }
      final JsonPaneBinding binding;
      try {
        binding = _registerSessionHandlers(session);
      } catch (_) {
        if (_ownsSession) session.dispose();
        rethrow;
      }
      _sessionState = session;
      _sessionBinding = binding;
      _boundWidgetSession = suppliedSession;
      _documentState = document;
      _engineState = session.engine;
      final chunkSize = widget.options.chunkSize;
      if (chunkSize != null && session.chunkSize != chunkSize) {
        session.setChunkSizeSilently(chunkSize);
      }
      _bound = true;
      _appliedInitialDepthGeneration = -1;
      _maybeApplyInitialDepth();
      _lastDocument = _controller.document;
      _lastLoadGeneration = _controller.loadGeneration;
      _toolbarListenable = Listenable.merge([
        _controller.documentListenable,
        _documentController.documentListenable,
        _controller.selectionListenable,
        _toolbarFocusId,
      ]);
      _attachControllerListeners();
      _scheduleAdoptEditingTarget();
      _syncPresentationSoon();
      _scheduleSessionStateNotify();
      return;
    }
    _documentState = document;
    _maybeApplyInitialDepth();
  }

  /// Collapses to the owned-load initial depth, when configured.
  ///
  /// Owned loads only (controlled trees present their document as loaded):
  /// applied once per load generation, from the host builder before the
  /// tree body builds, so the first frame already shows the collapsed
  /// rows. The internal session has no listeners yet on first bind; on a
  /// reload the notification reaches only this state's bookkeeping
  /// listener, which never calls setState.
  void _maybeApplyInitialDepth() {
    if (widget.document != null) return;
    final depth = widget.options.initialExpandDepth;
    if (depth == null) return;
    final generation = _controller.loadGeneration;
    if (generation == _appliedInitialDepthGeneration) return;
    _appliedInitialDepthGeneration = generation;
    _session.collapseToDepth(depth);
  }

  @override
  void initState() {
    super.initState();
    _ownsScrollController = widget.options.scrollController == null;
    _scrollController = widget.options.scrollController ?? ScrollController();
    _scrollController.addListener(_onScroll);
    _ownsHorizontalController =
        widget.options.horizontalScrollController == null;
    _horizontalController =
        widget.options.horizontalScrollController ?? ScrollController();
    _isSearchVisible = widget.initiallySearchVisible;
    _inlineFocus.addListener(_onInlineFocusChanged);
    _activeId.addListener(_onFocusIdentityChanged);
    _footerId.addListener(_onFocusIdentityChanged);
  }

  /// Starts a session when the controller is already editing as the tree
  /// mounts (for example a controlled tree created mid-edit).
  void _scheduleAdoptEditingTarget() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inlineNodeId != null) return;
      if (widget.readOnly) {
        // A controlled controller can arrive mid-edit from an editable tree;
        // drop the stale target instead of mounting an editor here.
        if (_controller.isEditing) _controller.cancelEdit();
        return;
      }
      final target = _controller.editingTarget;
      if (target != null) _startInlineSession(target);
    });
  }

  void _attachControllerListeners() {
    _controller.addListener(_onControllerChanged);
    _controller.revealListenable.addListener(_onRevealChanged);
    _controller.editingListenable.addListener(_onEditingChanged);
    _documentController.core.revealListenable.addListener(_onDocumentReveal);
  }

  void _detachControllerListeners() {
    _controller.removeListener(_onControllerChanged);
    _controller.revealListenable.removeListener(_onRevealChanged);
    _controller.editingListenable.removeListener(_onEditingChanged);
    _documentController.core.revealListenable.removeListener(_onDocumentReveal);
  }

  /// Drops all per-document row state without touching controller ownership.
  void _resetFocusState() {
    for (final node in _focusNodes.values) {
      if (node.hasFocus) node.unfocus();
      node.dispose();
    }
    _focusNodes.clear();
    _pendingFocusId = null;
    _lastScrolledMatchId = null;
    _activeId.value = null;
    _activeTransition.value = null;
    _hoveredScope.value = null;
    _hoveredScopeTransition.value = null;
    _toolbarFocusId.value = null;
    _footerId.value = null;
  }

  void _setHoveredScope(JsonTreeScopeHighlight? next) {
    final prev = _hoveredScope.value;
    if (prev == next) return;
    _hoveredScope.value = next;
    _hoveredScopeTransition.value = (prev: prev, next: next);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final binding = JsonEditorHostBinding.maybeOf(context);
    final sink = binding?.registerTransitionGuard;
    if (!identical(sink, _transitionGuardSink)) {
      _transitionGuardBinding?.release();
      _transitionGuardBinding = null;
      _transitionGuardSink = sink;
      final guard = _transitionGuard;
      if (sink != null && guard != null) {
        _transitionGuardBinding = sink(guard);
      }
    }
    _resolveStyle();
    final strings = _strings;
    if (strings != _resolvedStrings) {
      _resolvedStrings = strings;
      _syncPresentationSoon();
    }
  }

  @override
  void didUpdateWidget(covariant JsonTree old) {
    super.didUpdateWidget(old);
    if (old.readOnly != widget.readOnly || old.canEdit != widget.canEdit) {
      _scheduleSessionStateNotify();
    }
    if (old.options.enableContextMenu && !widget.options.enableContextMenu) {
      _releaseWebContextMenuSuppression();
    }
    if (!old.readOnly && widget.readOnly) {
      _isReplaceExpanded = false;
      // Switching to read-only unmounts the inline field. End the session
      // first so its blur cannot commit into a tree that no longer edits.
      final boundEngine = _engineState;
      if (boundEngine != null) {
        if (_inlineNodeId != null) {
          _endingInlineSession = true;
          boundEngine.cancelEdit();
          _endingInlineSession = false;
        } else if (boundEngine.isEditing) {
          boundEngine.cancelEdit();
        }
      }
      _resetInlineSession(clearText: false);
    }
    if (widget.options.scrollController != old.options.scrollController) {
      _scrollController.removeListener(_onScroll);
      _rowDrag.cancel();
      if (_ownsScrollController) _scrollController.dispose();
      _ownsScrollController = widget.options.scrollController == null;
      _scrollController = widget.options.scrollController ?? ScrollController();
      _scrollController.addListener(_onScroll);
      _scheduleStickySync();
    }
    if (widget.options.showStickyParents != old.options.showStickyParents) {
      _scheduleStickySync();
    }
    if (widget.options.horizontalScrollController !=
        old.options.horizontalScrollController) {
      if (_ownsHorizontalController) _horizontalController.dispose();
      _ownsHorizontalController =
          widget.options.horizontalScrollController == null;
      _horizontalController =
          widget.options.horizontalScrollController ?? ScrollController();
    }
    // Document swaps are handled by JsonDocumentHost above this state and
    // session swaps by _bindDocument in the host builder; nothing to do here.

    if (widget.options.chunkSize != old.options.chunkSize &&
        _sessionState != null &&
        _session.chunkSize != widget.options.chunkSize) {
      _session.setChunkSizeSilently(widget.options.chunkSize);
      _scheduleSessionStateNotify();
    }
    if (widget.style != old.style ||
        widget.options.indentWidth != old.options.indentWidth) {
      _resolveStyle();
    }
    if (widget.strings != old.strings ||
        widget.options.format != old.options.format) {
      // Deferred, so listeners are never notified during build.
      _syncPresentationSoon();
    }
    if (widget.document == null &&
        widget.options.initialExpandDepth != old.options.initialExpandDepth) {
      // Historically an owned depth change reloads the document so the new
      // depth applies to a fresh view state; the host performs the reload
      // when the revision changes, and _bindDocument applies the depth.
      _ownedReloadRevision++;
    }
  }

  @override
  void deactivate() {
    super.deactivate();
    if (!_bound || _lifecycleSuspended) return;
    _lifecycleSuspended = true;
    _transitionGuardBinding?.release();
    _transitionGuardBinding = null;
    _sessionBinding?.release();
    _sessionBinding = null;
    _detachControllerListeners();
  }

  @override
  void activate() {
    super.activate();
    if (!_bound || !_lifecycleSuspended) return;
    _lifecycleSuspended = false;
    final session = _sessionState;
    if (session == null) return;
    final JsonPaneBinding binding;
    try {
      binding = _registerSessionHandlers(session);
    } catch (_) {
      return;
    }
    _sessionBinding = binding;
    _attachControllerListeners();
    final guard = _transitionGuard;
    if (guard != null) {
      _transitionGuardBinding = _transitionGuardSink?.call(guard);
    }
    _scheduleSessionStateNotify();
  }

  @override
  void dispose() {
    _rowDrag.dispose();
    _releaseWebContextMenuSuppression();
    _editStatusTimer?.cancel();
    _editStatusTimer = null;
    _toolbarCopyTimer?.cancel();
    _toolbarCopyTimer = null;
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _setTransitionGuard(null);
    _transitionGuardSink = null;
    final disposedSession = _sessionState;
    _sessionBinding?.release();
    _sessionBinding = null;
    if (disposedSession != null && !_ownsSession) {
      _scheduleDetachedNotify(disposedSession);
    }
    if (_bound) _detachControllerListeners();
    if (_ownsSession) disposedSession?.dispose();
    _activeId.removeListener(_onFocusIdentityChanged);
    _footerId.removeListener(_onFocusIdentityChanged);
    // The document controller is owned (and disposed) by JsonDocumentHost
    // or borrowed from the caller; never dispose it here.
    _scrollController.removeListener(_onScroll);
    if (_ownsScrollController) _scrollController.dispose();
    if (_ownsHorizontalController) _horizontalController.dispose();
    _activeId.dispose();
    _activeTransition.dispose();
    _hoveredScope.dispose();
    _hoveredScopeTransition.dispose();
    _toolbarFocusId.dispose();
    _footerId.dispose();
    _stickyOffset.dispose();
    _searchFocus.dispose();
    _replaceFocus.dispose();
    _inlineText.dispose();
    _inlineFocus.dispose();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    _focusNodes.clear();
    super.dispose();
  }

  /// Pushes resolved presentation options and strings to the controller after
  /// the current build frame.
  void _syncPresentationSoon() {
    final target = _engineState;
    if (target == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_controller, target)) return;
      target.updatePresentation(
        strings: _strings,
        format: widget.options.format,
      );
    });
  }

  void _resolveStyle() {
    var resolved = JsonEditorTheme.resolve(context, style: widget.style);
    final indentWidth = widget.options.indentWidth;
    if (indentWidth != null) {
      resolved = resolved.copyWith(
        metrics: resolved.metrics.copyWith(indentWidth: indentWidth),
      );
    }
    if (resolved == _resolvedStyle) return;
    _resolvedStyle = resolved;
    _measuredRowHeight = null;
    _measuredTextStyle = null;
    _measuredWidestRowWidth = null;
    _syncPresentationSoon();
  }

  FocusNode _focusNodeFor(JsonNodeId id) => _focusNodes.putIfAbsent(
    id,
    () => FocusNode(debugLabel: 'JsonTreeRow $id'),
  );

  /// Disposes a row's focus node when the row scrolls out of the viewport.
  ///
  /// The identity check keeps this safe for nodes already cleared during a
  /// document swap or tree disposal.
  void _onRowDisposed(JsonNodeId id, FocusNode node) {
    if (!identical(_focusNodes[id], node)) return;
    _focusNodes.remove(id);
    if (node.hasFocus) node.unfocus();
    node.dispose();
  }

  void _setActiveFocus(JsonNodeId? id) {
    final prev = _activeId.value;
    if (prev == id && _footerId.value == id && _toolbarFocusId.value == id) {
      return;
    }
    _activeId.value = id;
    _footerId.value = id;
    _toolbarFocusId.value = id;
    if (prev != id) {
      _activeTransition.value = (prev: prev, next: id);
    }
  }

  void _focusVisibleIndex(
    int index, {
    bool alignTop = false,
    bool requestFocus = true,
  }) {
    final nodes = controller.visibleNodes;
    if (index < 0 || index >= nodes.length) return;
    final id = nodes[index].id;
    _scrollToIndex(index, alignTop: alignTop);
    final focusNode = _focusNodeFor(id);
    _setActiveFocus(id);
    if (!requestFocus) return;
    if (focusNode.canRequestFocus && focusNode.context != null) {
      focusNode.requestFocus();
    } else {
      _pendingFocusId = id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pendingFocusId != id) return;
        _pendingFocusId = null;
        _focusNodeFor(id).requestFocus();
      });
    }
  }

  void _onScroll() {
    if (!widget.options.showStickyParents) return;
    final offset = _scrollController.hasClients
        ? _scrollController.offset
        : 0.0;
    if (_stickyOffset.value != offset) _stickyOffset.value = offset;
  }

  /// Refreshes the sticky offset after the current frame.
  ///
  /// Scroll-controller swaps and option changes happen during build, so the
  /// notifier must not be written synchronously there.
  void _scheduleStickySync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  /// Number of sticky rows that will cover the top of [index] once it is
  /// scrolled into view.
  ///
  /// Starts from the target's own ancestor count and corrects for chains that
  /// are deeper at the resulting offset, so a revealed row never lands under
  /// the pinned region.
  int _stickyInsetRows(int index, double rowHeight) {
    final nodes = controller.visibleNodes;
    if (!widget.options.showStickyParents ||
        widget.options.maxStickyParents <= 0 ||
        index < 0 ||
        index >= nodes.length) {
      return 0;
    }
    var inset = stickyAncestorCount(
      controller: controller,
      node: nodes[index],
      maxParents: widget.options.maxStickyParents,
    );
    for (var attempt = 0; attempt < 3; attempt++) {
      final offset = math.max(0.0, index * rowHeight - inset * rowHeight);
      final entries = computeStickyParents(
        controller: controller,
        scrollOffset: offset,
        rowHeight: rowHeight,
        maxParents: widget.options.maxStickyParents,
      );
      if (entries.length <= inset) break;
      inset = entries.length;
    }
    return inset;
  }

  void _scrollToIndex(int index, {bool alignTop = false}) {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return;
    final rowHeight = _rowHeight(context);
    // Pinned ancestors cover the top of the viewport, so scroll targets must
    // stay below them.
    final inset = _stickyInsetRows(index, rowHeight) * rowHeight;
    final top = index * rowHeight;
    final bottom = top + rowHeight;
    final viewport = position.viewportDimension;
    double? target;
    if (alignTop) {
      target = math.max(0.0, top - inset);
    } else if (top < position.pixels + inset) {
      target = math.max(0.0, top - inset);
    } else if (bottom > position.pixels + viewport) {
      target = bottom - viewport;
    }
    if (target == null || (target - position.pixels).abs() < 0.5) return;
    unawaited(
      _scrollController.animateTo(
        target.clamp(0.0, position.maxScrollExtent),
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      ),
    );
  }

  void _onStickyTap(JsonNode node) {
    final index = controller.visibleIndexOf(node);
    if (index >= 0) _focusVisibleIndex(index, alignTop: true);
  }

  void _onStickyToggle(JsonNode node) {
    controller.toggleExpanded(node);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final index = controller.visibleIndexOf(node);
      if (index >= 0) _focusVisibleIndex(index, alignTop: true);
    });
  }

  void _onNavigate(
    JsonNode node,
    LogicalKeyboardKey key, {
    bool shift = false,
  }) {
    final nodes = controller.visibleNodes;
    final index = controller.visibleIndexOf(node);
    if (index < 0) return;
    int? target;
    switch (key) {
      case LogicalKeyboardKey.arrowDown:
        target = index + 1;
      case LogicalKeyboardKey.arrowUp:
        target = index - 1;
      case LogicalKeyboardKey.home:
        target = 0;
      case LogicalKeyboardKey.end:
        target = nodes.length - 1;
      case LogicalKeyboardKey.pageUp:
        target = index - _pageSize;
      case LogicalKeyboardKey.pageDown:
        target = index + _pageSize;
      case LogicalKeyboardKey.arrowRight:
        if (node.isCollection &&
            controller.isExpanded(node) &&
            node.childCount > 0) {
          final child = node.flatIndex + 1 < controller.document.length
              ? controller.document.nodes[node.flatIndex + 1]
              : null;
          if (child != null) target = controller.visibleIndexOf(child);
        }
      case LogicalKeyboardKey.arrowLeft:
        final parent = controller.document.parentOf(node);
        if (parent != null) target = controller.visibleIndexOf(parent);
      default:
        break;
    }
    final rawTarget = target;
    if (rawTarget == null) return;
    var resolved = rawTarget;
    if (shift &&
        widget.options.enableSelection &&
        (key == LogicalKeyboardKey.pageUp ||
            key == LogicalKeyboardKey.pageDown)) {
      resolved = math.max(0, math.min(resolved, nodes.length - 1));
    }
    if (shift &&
        widget.options.enableSelection &&
        resolved >= 0 &&
        resolved < nodes.length &&
        nodes[resolved].isClosingBracket) {
      // Closing-bracket rows cannot be selected. Resolve them according to
      // travel direction: forward crosses to the next sibling after the
      // collection, backward (and the end of the list) falls back to the last
      // selectable row before it.
      if (resolved >= index) {
        var next = resolved + 1;
        while (next < nodes.length && nodes[next].isClosingBracket) {
          next++;
        }
        if (next < nodes.length) {
          resolved = next;
        } else {
          while (resolved > 0 && nodes[resolved].isClosingBracket) {
            resolved--;
          }
        }
      } else {
        while (resolved > 0 && nodes[resolved].isClosingBracket) {
          resolved--;
        }
      }
    }
    if (resolved < 0 || resolved >= nodes.length) return;
    final targetNode = nodes[resolved];
    _focusVisibleIndex(resolved);
    if (shift && widget.options.enableSelection) {
      if (controller.selectionAnchor == null) {
        controller.setSelectionAnchor(node);
      }
      controller.selectRangeTo(targetNode, replace: true);
    }
  }

  int get _pageSize {
    final height =
        _scrollController.hasClients && _scrollController.positions.length == 1
        ? _scrollController.position.viewportDimension
        : 600.0;
    return math.max(1, (height / _rowHeight(context)).floor());
  }

  void _onDocumentReveal() {
    final node = _documentController.core.revealTarget;
    if (node != null && mounted) controller.revealNode(node, focus: false);
  }

  /// Reveal requests have their own monotonic channel so repeated reveals of
  /// the same node are never swallowed by the generic controller listener.
  void _onRevealChanged() {
    final takesFocus = controller.revealTakesFocus;
    final reveal = controller.takeRevealId();
    if (reveal == null) return;
    final node = controller.document.nodeById(reveal);
    if (node == null) return;
    final index = controller.visibleIndexOf(node);
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // An active inline editor or search field owns focus; revealing only
        // scrolls in that case.
        final keepFocus =
            !takesFocus ||
            controller.isEditing ||
            _searchFocus.hasFocus ||
            _replaceFocus.hasFocus;
        _focusVisibleIndex(index, requestFocus: !keepFocus);
      }
    });
  }

  void _onControllerChanged() {
    if (!identical(controller.document, _lastDocument)) {
      final previous = _lastDocument;
      final freshLoad = controller.loadGeneration != _lastLoadGeneration;
      _lastDocument = controller.document;
      _lastLoadGeneration = controller.loadGeneration;
      if (freshLoad) {
        _resetFocusState();
      } else if (previous != null) {
        _preserveFocusAcrossEdit(previous);
      }
      _scheduleStickySync();
    }
    final matchIndex = controller.currentMatchIndex;
    final matches = controller.visibleMatchIndices;
    if (matchIndex < 0 || matchIndex >= matches.length) {
      _lastScrolledMatchId = null;
      return;
    }
    final visibleIndex = matches[matchIndex];
    if (visibleIndex >= controller.visibleNodes.length) return;
    final id = controller.visibleNodes[visibleIndex].id;
    final steps = controller.searchSteps;
    if (id == _lastScrolledMatchId && steps == _seenSearchSteps) return;
    _lastScrolledMatchId = id;
    _seenSearchSteps = steps;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = controller.currentMatchIndex;
      final currentMatches = controller.visibleMatchIndices;
      if (current < 0 || current >= currentMatches.length) return;
      final target = currentMatches[current];
      if (target >= controller.visibleNodes.length) return;
      if (controller.visibleNodes[target].id != id) return;
      _scrollToIndex(target);
    });
  }

  /// Keeps roving focus and search scroll position stable across an in-place
  /// edit, undo, or redo.
  ///
  /// Unlike a fresh load, an edit must not clear [_lastScrolledMatchId] (that
  /// would jump the viewport back to the current match) or drop focus nodes
  /// for rows that still exist. Rows removed by the edit are pruned and, when
  /// the tree owned keyboard focus, focus moves to the nearest surviving
  /// ancestor (or the first visible row).
  void _preserveFocusAcrossEdit(JsonDocument previousDocument) {
    final hadFocus = _focusNodes.values.any((node) => node.hasFocus);
    final active = _activeId.value;
    _pruneFocusNodes();
    if (active == null) return;

    final activeNode = controller.document.nodeById(active);
    if (activeNode != null && controller.visibleIndexOf(activeNode) >= 0) {
      return;
    }

    JsonNode? fallback;
    var ancestor = previousDocument.nodeById(active);
    while (ancestor != null) {
      final parent = previousDocument.parentOf(ancestor);
      if (parent == null) break;
      final survivor = controller.document.nodeById(parent.id);
      if (survivor != null && controller.visibleIndexOf(survivor) >= 0) {
        fallback = survivor;
        break;
      }
      ancestor = parent;
    }
    fallback ??= controller.visibleNodes.isEmpty
        ? null
        : controller.visibleNodes.first;

    _footerId.value = fallback?.id;
    _activeId.value = fallback?.id;
    if (!hadFocus || fallback == null) return;
    final fallbackId = fallback.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _activeId.value != fallbackId) return;
      final node = controller.document.nodeById(fallbackId);
      if (node == null) return;
      final index = controller.visibleIndexOf(node);
      if (index >= 0) _focusVisibleIndex(index);
    });
  }

  /// Disposes focus nodes whose rows no longer exist in the document.
  ///
  /// Surviving rows keep their focus nodes (and focus) untouched.
  void _pruneFocusNodes() {
    final stale = <JsonNodeId>[
      for (final id in _focusNodes.keys)
        if (controller.document.nodeById(id) == null) id,
    ];
    for (final id in stale) {
      final node = _focusNodes.remove(id);
      if (node == null) continue;
      if (node.hasFocus) node.unfocus();
      node.dispose();
    }
  }

  double _rowHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final fontSize = _style.metrics.fontSize;
    final actionExtent = _style.metrics.actionExtent;
    final verticalPadding = _style.metrics.verticalPadding;
    // Token styles may change weight or decoration but must not influence the
    // fixed row extent, so measure with the base style.
    final textStyle = _style.measurementTextStyle;
    if (_measuredRowHeight != null &&
        _measuredTextScaler == scaler &&
        _measuredTextDirection == direction &&
        _measuredShowDefaultRowActions == widget.options.showRowActions &&
        identical(
          _measuredRowActionsBuilder,
          widget.options.rowActionsBuilder,
        ) &&
        _measuredEnableSelection == widget.options.enableSelection &&
        _measuredSelectionIndicator == _style.selectionIndicator &&
        identical(_measuredTextStyle, textStyle) &&
        _measuredFontSize == fontSize &&
        _measuredActionExtent == actionExtent &&
        _measuredVerticalPadding == verticalPadding) {
      return _measuredRowHeight!;
    }
    final scaled = scaler.scale(fontSize);
    final painter = TextPainter(
      text: TextSpan(text: 'Mg', style: textStyle),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final textHeight = painter.height;
    painter.dispose();
    // Chevrons are 1.4x the scaled font size; include them so they are never
    // clipped by the fixed item extent.
    final iconSize = scaled * 1.4;
    final showCheckbox =
        widget.options.enableSelection &&
        _style.selectionIndicator == JsonEditorSelectionIndicator.checkbox;
    final selectionExtent = showCheckbox
        ? JsonEditorChromeMetrics.selectionExtentFor(_style.metrics)
        : 0.0;
    final content = math.max(
      math.max(textHeight, iconSize),
      math.max(
        selectionExtent,
        (widget.options.showRowActions ||
                widget.options.rowActionsBuilder != null)
            ? actionExtent
            : 0.0,
      ),
    );
    // Round up to an integer pixel height so adjacent rows share flush seams
    // with continuous indent guides.
    final leadingExtra = verticalPadding > 0 ? scaled * 0.2 : 0.0;
    final height = (content + verticalPadding * 2 + leadingExtra)
        .ceilToDouble();
    _measuredRowHeight = height;
    _measuredTextStyle = textStyle;
    _measuredTextScaler = scaler;
    _measuredTextDirection = direction;
    _measuredShowDefaultRowActions = widget.options.showRowActions;
    _measuredRowActionsBuilder = widget.options.rowActionsBuilder;
    _measuredEnableSelection = widget.options.enableSelection;
    _measuredSelectionIndicator = _style.selectionIndicator;
    _measuredFontSize = fontSize;
    _measuredActionExtent = actionExtent;
    _measuredVerticalPadding = verticalPadding;
    return height;
  }

  /// Estimated width of the widest row in the whole document.
  ///
  /// Computed once per document and presentation inputs, then cached, so
  /// expanding or collapsing collections never changes the horizontal extent.
  /// Only the widest row is measured exactly with a [TextPainter]; every other
  /// node contributes its monospace character count.
  ///
  /// A proven scalar edit reuses the cached extent when the edited row cannot
  /// have become the widest: the row keeps its depth and presentation, so its
  /// leading offset is unchanged, and its new estimate is below the cached
  /// winner. A presentation change, a different winner, or any other document
  /// change recomputes from scratch.
  double _widestRowWidth(BuildContext context) {
    final document = controller.document;
    final style = _style;
    final strings = _strings;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final enableSelection = widget.options.enableSelection;
    final showRowActions =
        widget.options.showRowActions ||
        widget.options.rowActionsBuilder != null;
    final maxWidth = widget.options.maxRowWidth;
    final format = widget.options.format;
    final token = controller.presentationToken;
    final presentationMatches =
        _widestStyle == style &&
        _widestStrings == strings &&
        _widestTextScaler == scaler &&
        _widestTextDirection == direction &&
        _widestEnableSelection == enableSelection &&
        _widestShowRowActions == showRowActions &&
        _widestMaxWidth == maxWidth &&
        _widestFormat == format;
    if (_measuredWidestRowWidth != null &&
        identical(_widestToken, token) &&
        presentationMatches) {
      return _measuredWidestRowWidth!;
    }

    final hint = controller.lastScalarEdit;
    final widestExtent = _widestExtent;
    if (_measuredWidestRowWidth != null &&
        presentationMatches &&
        hint != null &&
        widestExtent != null &&
        identical(hint.previousToken, _widestToken) &&
        hint.nodeId != _widestNodeId) {
      final node = document.nodeById(hint.nodeId);
      if (node != null &&
          estimateSingleRowExtent(
                node: node,
                style: style,
                strings: strings,
                textScaler: scaler,
                textDirection: direction,
                enableSelection: enableSelection,
                format: format,
              ) <
              widestExtent) {
        // Same winner, same exact measurement: only the document moved on.
        _widestToken = token;
        return _measuredWidestRowWidth!;
      }
    }

    _widestRowComputations++;
    final estimate = estimateWidestRow(
      document: document,
      style: style,
      strings: strings,
      textScaler: scaler,
      textDirection: direction,
      enableSelection: enableSelection,
      showRowActions: showRowActions,
      maxWidth: maxWidth,
      format: format,
    );
    _measuredWidestRowWidth = estimate.width;
    _widestExtent = estimate.widestExtent;
    _widestNodeId = estimate.widestNodeId;
    _widestToken = token;
    _widestStyle = style;
    _widestStrings = strings;
    _widestTextScaler = scaler;
    _widestTextDirection = direction;
    _widestEnableSelection = enableSelection;
    _widestShowRowActions = showRowActions;
    _widestMaxWidth = maxWidth;
    _widestFormat = format;
    return estimate.width;
  }

  /// One clipboard memo entry for [node], encoded now and decoded only when
  /// the memo is pasted.
  JsonTreeEncodedClipboardEntry _encodedClipboardEntry(JsonNode node) =>
      (key: node.key, encodedJson: controller.document.encodeNode(node));

  void _copyValue(JsonNode node, {VoidCallback? onSuccess}) {
    if (node.isClosingBracket) return;
    final text = node.isRangeChunk
        ? controller.encodeChunk(node, indent: widget.options.copyIndent)
        : node.isCollection || node.isCircularReference
        ? controller.encodeNode(node, indent: widget.options.copyIndent)
        : '${node.exactValue}';
    _copy(
      text,
      onCopied: widget.onJsonCopied,
      entries: widget.readOnly || node.isRangeChunk
          ? null
          : [_encodedClipboardEntry(node)],
      onSuccess: onSuccess,
    );
  }

  void _copyKey(JsonNode node) {
    final key = node.key;
    if (key == null) return;
    _copy(key, onCopied: widget.onJsonCopied);
  }

  void _copyPath(JsonNode node, [JsonPathFormat? format]) {
    final path = controller.document.formatPath(
      node,
      format: format ?? widget.options.copyPathFormats.first,
    );
    _copy(path, onCopied: widget.onPathCopied);
  }

  void _copySelection({VoidCallback? onSuccess}) {
    if (controller.hasSelection) {
      _copy(
        controller.encodeSelection(indent: widget.options.copyIndent),
        onCopied: widget.onJsonCopied,
        entries: widget.readOnly
            ? null
            : [
                for (final node in controller.selectedNodes)
                  _encodedClipboardEntry(node),
              ],
        onSuccess: onSuccess,
      );
    } else {
      final id = _activeId.value;
      final node = id == null ? null : controller.document.nodeById(id);
      if (node != null) _copyValue(node, onSuccess: onSuccess);
    }
  }

  void _showToolbarCopied() {
    _toolbarCopyTimer?.cancel();
    if (!mounted) return;
    setState(() => _toolbarCopied = true);
    _toolbarCopyTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _toolbarCopied = false);
    });
  }

  Future<void> _showFullValue(JsonNode node) async {
    await showJsonTreeFullValueDialog(
      context: context,
      node: node,
      valueText: '${node.exactValue}',
      style: _style,
      strings: _strings,
      onCopy: () => _copyValue(node),
      builder: widget.options.fullValueBuilder,
    );
    if (!mounted) return;
    final index = controller.visibleIndexOf(node);
    if (index >= 0) {
      _focusVisibleIndex(index);
    } else {
      final focusNode = _focusNodeFor(node.id);
      if (focusNode.canRequestFocus) focusNode.requestFocus();
    }
  }

  void _copy(
    String text, {
    required ValueChanged<String>? onCopied,
    List<JsonTreeEncodedClipboardEntry>? entries,
    VoidCallback? onSuccess,
  }) {
    unawaited(
      _copyAsync(
        text,
        onCopied: onCopied,
        entries: entries,
        onSuccess: onSuccess,
      ),
    );
  }

  Future<void> _copyAsync(
    String text, {
    required ValueChanged<String>? onCopied,
    List<JsonTreeEncodedClipboardEntry>? entries,
    VoidCallback? onSuccess,
  }) async {
    if (!await _writeClipboard(text, entries)) {
      if (mounted) _showNotice(_strings.copyFailed);
      return;
    }
    if (!mounted) return;
    onCopied?.call(text);
    onSuccess?.call();
    if (MediaQuery.supportsAnnounceOf(context)) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          _strings.copied,
          Directionality.of(context),
        ),
      );
    }
  }

  /// Writes [text] to the system clipboard and, when [entries] is non-null,
  /// records the key-preserving memo used by paste.
  ///
  /// Memo entries stay JSON-encoded until a paste decodes them, so copying
  /// never pays a decode. Read-only trees pass `null`: they never paste, so no
  /// memo is recorded.
  ///
  /// Returns `false` when the platform clipboard rejected the write.
  Future<bool> _writeClipboard(
    String text,
    List<JsonTreeEncodedClipboardEntry>? entries,
  ) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      return false;
    }
    if (entries != null) rememberClipboardPayload(text, entries);
    return true;
  }

  void _toggleSelection(
    JsonNode node, {
    bool range = false,
    bool replace = false,
  }) {
    if (range) {
      controller.selectRangeTo(node, replace: replace);
    } else {
      controller.setSelectionAnchor(node);
      controller.toggleSelected(node);
    }
  }

  void _showContextMenu(
    JsonNode node,
    Offset? position, {
    PointerDeviceKind? kind,
    JsonTreeContextMenuTarget target = JsonTreeContextMenuTarget.row,
  }) {
    if (!widget.options.enableContextMenu) return;
    final effectiveTarget = _isMultiSelection(node)
        ? JsonTreeContextMenuTarget.row
        : target;
    // Read-only trees keep the desktop popover on every width and pointer;
    // only editable trees use the touch-friendly action sheet.
    if (!widget.readOnly && (_isNarrowViewport || _isTouchKind(kind))) {
      unawaited(_showActionSheet(node, target: effectiveTarget));
      return;
    }
    final items = _menuItemsFor(node, target: effectiveTarget);
    if (items.isEmpty) return;
    final renderObject = context.findRenderObject();
    Offset local = Offset.zero;
    if (renderObject is RenderBox) {
      local = position == null
          ? renderObject.size.center(Offset.zero)
          : renderObject.globalToLocal(position);
    }
    final menuScope =
        (effectiveTarget == JsonTreeContextMenuTarget.object ||
                effectiveTarget == JsonTreeContextMenuTarget.array) &&
            node.isCollection &&
            !node.isRangeChunk
        ? (
            collectionId: node.id,
            depth: node.depth,
            startFlatIndex: node.flatIndex,
            endFlatIndex: node.subtreeEndIndex,
          )
        : null;
    setState(() {
      _menuNode = node;
      _menuTarget = effectiveTarget;
      _menuScope = menuScope;
      _menuItems = items;
      _menuPosition = local;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _menuNode?.id != node.id) return;
      _menuController.open(position: _menuPosition);
    });
  }

  /// Opens the touch-friendly action sheet for [node].
  Future<void> _showActionSheet(
    JsonNode node, {
    JsonTreeContextMenuTarget target = JsonTreeContextMenuTarget.row,
  }) async {
    final edit = _strings.edit;
    final icons = _style.icons;
    final multi = _isMultiSelection(node);
    final count = controller.selectionCount;
    final path = controller.document.formatPath(
      node,
      format: widget.options.copyPathFormats.first,
    );
    final actions = <JsonTreeActionSheetAction>[];
    if (!multi && !node.isClosingBracket) {
      final canEdit = !node.isCollection
          ? _isRowEditable(node) ||
                _canEditAction(node, JsonEditAction.changeType)
          : (node.key != null &&
                    _canEditAction(node, JsonEditAction.editKey)) ||
                _canEditAction(node, JsonEditAction.changeType);
      if (canEdit) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.edit,
            icon: icons.edit,
            onSelected: () => _beginEdit(
              node,
              _defaultEditField(node),
              forceModal: true,
              forceBottomSheet: true,
            ),
          ),
        );
      }
    }
    if (!multi) {
      if (node.depth > 0 && _canEditAction(node, JsonEditAction.insertBefore)) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.insertBefore,
            icon: icons.insertBefore,
            onSelected: () => _insertNode(
              node,
              before: true,
              forceModal: true,
              forceBottomSheet: true,
            ),
          ),
        );
      }
      if (node.depth > 0 && _canEditAction(node, JsonEditAction.insertAfter)) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.insertAfter,
            icon: icons.insertAfter,
            onSelected: () =>
                _insertNode(node, forceModal: true, forceBottomSheet: true),
          ),
        );
      }
      if ((node.isCollection || node.isClosingBracket) &&
          _canEditAction(node, JsonEditAction.insertInside)) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.insertInside,
            icon: icons.insertInside,
            onSelected: () => _insertNode(
              node,
              inside: true,
              forceModal: true,
              forceBottomSheet: true,
            ),
          ),
        );
      }
      if (_canEditAction(node, JsonEditAction.duplicate)) {
        actions.add(
          JsonTreeActionSheetAction(
            label: edit.duplicate,
            icon: icons.duplicate,
            onSelected: () => _duplicateNode(node),
          ),
        );
      }
    } else if (_canEditSelection(JsonEditAction.duplicate)) {
      actions.add(
        JsonTreeActionSheetAction(
          label: edit.duplicateMultiple(count),
          icon: icons.duplicate,
          onSelected: () => _duplicateNode(node),
        ),
      );
    }
    for (final item in _moveMenuItems(node)) {
      actions.add(
        JsonTreeActionSheetAction(
          label: item.label,
          icon: item.icon!,
          onSelected: item.onSelected!,
        ),
      );
    }

    final clipboard = <JsonTreeActionSheetAction>[];
    final canCut = multi
        ? _canEditSelection(JsonEditAction.cut)
        : _canEditAction(node, JsonEditAction.cut);
    if (canCut) {
      clipboard.add(
        JsonTreeActionSheetAction(
          label: multi ? edit.cutMultiple(count) : edit.cut,
          icon: icons.cut,
          onSelected: () => unawaited(_cutNode(node)),
        ),
      );
    }
    if (multi || !node.isClosingBracket) {
      clipboard.add(
        JsonTreeActionSheetAction(
          label: edit.copy,
          icon: multi ? icons.copySelected : icons.copyValue,
          onSelected: () => _copyNode(node),
        ),
      );
    }
    if (_canEditAction(node, JsonEditAction.paste)) {
      clipboard.add(
        JsonTreeActionSheetAction(
          label: edit.paste,
          icon: icons.paste,
          onSelected: () => unawaited(_pasteNode(node, inside: false)),
        ),
      );
      if (node.isCollection || node.isClosingBracket) {
        clipboard.add(
          JsonTreeActionSheetAction(
            label: edit.pasteInside,
            icon: icons.paste,
            onSelected: () => unawaited(_pasteNode(node, inside: true)),
          ),
        );
      }
    }

    final canRemove = multi
        ? _canEditSelection(JsonEditAction.remove)
        : _canEditAction(node, JsonEditAction.remove);
    final viewer = <JsonTreeActionSheetAction>[
      JsonTreeActionSheetAction(
        label: _strings.copyPath,
        icon: icons.copyPath,
        onSelected: () => _copyPath(node),
      ),
      if (_canExportCsv(node))
        JsonTreeActionSheetAction(
          label: _strings.exportCsv,
          icon: icons.csv,
          onSelected: () => unawaited(_exportCsv(node)),
        ),
      if (!node.isCollection &&
          !node.isClosingBracket &&
          !node.isCircularReference)
        JsonTreeActionSheetAction(
          label: _strings.showFullValue,
          icon: icons.showFullValue,
          onSelected: () => unawaited(_showFullValue(node)),
        ),
      if (node.isCollection)
        JsonTreeActionSheetAction(
          label: controller.isExpanded(node)
              ? _strings.collapseSubtree
              : _strings.expandSubtree,
          icon: controller.isExpanded(node)
              ? icons.collapseSubtree
              : icons.expandSubtree,
          onSelected: () =>
              controller.setExpanded(node, !controller.isExpanded(node)),
        ),
      if (controller.hasSelection)
        JsonTreeActionSheetAction(
          label: _strings.copySelectedCount(controller.selectionCount),
          icon: icons.copySelected,
          onSelected: _copySelection,
        ),
      if (widget.options.enableSelection && !node.isClosingBracket)
        JsonTreeActionSheetAction(
          label: controller.isSelected(node)
              ? _strings.deselect
              : _strings.select,
          icon: controller.isSelected(node)
              ? icons.checkboxChecked
              : icons.checkboxUnchecked,
          onSelected: () => _toggleSelection(node, range: false),
        ),
    ];

    final sheetScope =
        (target == JsonTreeContextMenuTarget.object ||
                target == JsonTreeContextMenuTarget.array) &&
            node.isCollection &&
            !node.isRangeChunk
        ? (
            collectionId: node.id,
            depth: node.depth,
            startFlatIndex: node.flatIndex,
            endFlatIndex: node.subtreeEndIndex,
          )
        : null;
    setState(() {
      _menuNode = node;
      _menuTarget = target;
      _menuScope = sheetScope;
    });
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor:
            _style.palette.background ?? Theme.of(context).colorScheme.surface,
        builder: (sheetContext) => JsonTreeActionSheet(
          title: node.key ?? path,
          subtitle: node.key == null ? null : path,
          style: _style,
          strings: _strings,
          actions: actions,
          clipboardActions: clipboard,
          removeAction: canRemove
              ? JsonTreeActionSheetAction(
                  label: multi ? edit.removeMultiple(count) : edit.remove,
                  icon: icons.remove,
                  onSelected: () => _removeNode(node),
                )
              : null,
          viewerActions: viewer,
        ),
      );
    } finally {
      if (mounted && _menuNode?.id == node.id) {
        setState(() {
          _menuNode = null;
          _menuTarget = JsonTreeContextMenuTarget.row;
          _menuScope = null;
        });
      }
    }
  }

  void _onMenuClosed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _menuController.isOpen) return;
      if (_menuNode == null && _menuItems.isEmpty) return;
      final closedNode = _menuNode;
      setState(() {
        _menuNode = null;
        _menuTarget = JsonTreeContextMenuTarget.row;
        _menuScope = null;
        _menuItems = const [];
      });
      if (closedNode == null || _inlineNodeId != null) return;
      final activeFocus = FocusManager.instance.primaryFocus;
      final focusLostToRoot =
          activeFocus == null || activeFocus is FocusScopeNode;
      if (!focusLostToRoot) return;
      final visibleIdx = controller.visibleNodes.indexWhere(
        (n) => n.id == closedNode.id,
      );
      if (visibleIdx >= 0) {
        _focusVisibleIndex(visibleIdx, requestFocus: true);
      }
    });
  }

  // ---------------------------------------------------------------------
  // Editing actions
  // ---------------------------------------------------------------------

  /// Whether [node] may run [action]: structural limits first, then the
  /// host-provided `JsonTreeOptions.canEdit` gate.
  bool _canEditAction(JsonNode node, JsonEditAction action) {
    if (widget.readOnly) return false;
    if (!_structurallyAllows(node, action)) return false;
    return _gateAllows(node, action);
  }

  bool _gateAllows(JsonNode node, JsonEditAction action) =>
      (widget.canEdit?.call(node, action) ?? true) &&
      (action != JsonEditAction.transform ||
          _gateAllows(node, JsonEditAction.editValue));

  /// Whether [node] behaves as an object parent for editing: a real
  /// object, or a nested-JSON string originating from an object.
  bool _isObjectLikeForEdit(JsonNode? node) =>
      node != null &&
      (node.isObject ||
          (node.kind == JsonNodeKind.string &&
              node.hasNestedJson &&
              nestedStringOriginIsObject(node)));

  bool _structurallyAllows(JsonNode node, JsonEditAction action) {
    // Chunk rows are view-level slices, not editable document nodes.
    if (node.isRangeChunk) return false;
    final parent = controller.document.parentOf(node);
    return switch (action) {
      JsonEditAction.editKey =>
        !node.isClosingBracket &&
            node.key != null &&
            _isObjectLikeForEdit(parent),
      JsonEditAction.editValue => !node.isClosingBracket,
      JsonEditAction.changeType =>
        !node.isClosingBracket && !node.isCircularReference,
      JsonEditAction.insertBefore ||
      JsonEditAction.insertAfter => node.depth > 0 && !node.isClosingBracket,
      JsonEditAction.insertInside => node.isCollection || node.isClosingBracket,
      JsonEditAction.duplicate ||
      JsonEditAction.remove ||
      JsonEditAction.move ||
      JsonEditAction.cut => node.depth > 0 && !node.isClosingBracket,
      // A root primitive has nowhere to receive the pasted value.
      JsonEditAction.paste => node.depth > 0 || node.isCollection,
      JsonEditAction.sort => node.isCollection && node.childCount > 1,
      JsonEditAction.extractSubtree => node.depth > 0 && !node.isClosingBracket,
      JsonEditAction.transform =>
        (node.isObject || node.isArray) && node.childCount > 0,
    };
  }

  /// Whether [node] is part of a multi-selection with more than one root.
  bool _isMultiSelection(JsonNode node) =>
      controller.selectionCount > 1 && controller.isSelected(node);

  bool _canEditSelection(JsonEditAction action) {
    final selected = controller.selectedNodes;
    if (selected.isEmpty) return false;
    return selected.every((node) => _canEditAction(node, action));
  }

  bool _gateAllowsSelection(JsonEditAction action) {
    final gate = widget.canEdit;
    if (gate == null) return true;
    return controller.selectedNodes.every((node) => gate(node, action));
  }

  /// Whether a row shows an edit affordance in its first action slot.
  bool _isRowEditable(JsonNode node) {
    if (node.isClosingBracket || node.isCircularReference) return false;
    if (node.isCollection) {
      return node.key != null && _canEditAction(node, JsonEditAction.editKey);
    }
    return _canEditAction(node, JsonEditAction.editValue);
  }

  /// Whether the tree viewport is narrower than
  /// [JsonTree.narrowLayoutBreakpoint].
  bool get _isNarrowViewport =>
      (_viewportWidth ?? MediaQuery.sizeOf(context).width) <
      widget.narrowLayoutBreakpoint;

  /// Whether [kind] is a finger or stylus.
  static bool _isTouchKind(PointerDeviceKind? kind) =>
      kind == PointerDeviceKind.touch || kind == PointerDeviceKind.stylus;

  /// The field the modal editor focuses when [node] is edited directly.
  JsonTreeEditField _defaultEditField(JsonNode node) =>
      node.isCollection ? JsonTreeEditField.key : JsonTreeEditField.value;

  /// Raw text of [node]'s value as the inline editor shows it.
  String _rawEditText(JsonNode node) => '${node.exactValue}';

  /// Picks inline, bottom sheet, or dialog for an edit of [node].
  _NodeEditorPresentation _presentationFor(
    JsonNode node,
    JsonTreeEditField field, {
    PointerDeviceKind? kind,
    bool forceModal = false,
    bool forceBottomSheet = false,
  }) {
    if (forceBottomSheet) return _NodeEditorPresentation.bottomSheet;
    final modal =
        forceModal ||
        widget.options.editorPresentation == JsonTreeEditorPresentation.modal;
    if (widget.options.editorPresentation ==
            JsonTreeEditorPresentation.inline &&
        !modal) {
      return _NodeEditorPresentation.inline;
    }
    if (_isNarrowViewport || _isTouchKind(kind)) {
      return _NodeEditorPresentation.bottomSheet;
    }
    if (modal) return _NodeEditorPresentation.dialog;
    final text = field == JsonTreeEditField.key
        ? node.key ?? ''
        : _rawEditText(node);
    final needsDialog =
        text.contains('\n') ||
        text.contains('\r') ||
        text.length > kMaxInlineEditChars;
    return needsDialog
        ? _NodeEditorPresentation.dialog
        : _NodeEditorPresentation.inline;
  }

  /// Starts editing [node], choosing inline or modal presentation.
  void _beginEdit(
    JsonNode node,
    JsonTreeEditField field, {
    PointerDeviceKind? kind,
    bool forceModal = false,
    bool forceBottomSheet = false,
  }) {
    if (widget.readOnly) return;
    if (field == JsonTreeEditField.key) {
      if (node.key == null ||
          node.isClosingBracket ||
          !_canEditAction(node, JsonEditAction.editKey)) {
        field = JsonTreeEditField.value;
      }
    }
    final presentation = _presentationFor(
      node,
      field,
      kind: kind,
      forceModal: forceModal,
      forceBottomSheet: forceBottomSheet,
    );
    if (presentation == _NodeEditorPresentation.inline) {
      if (field == JsonTreeEditField.value) {
        if (node.isCollection || node.isClosingBracket) return;
        if (!_canEditAction(node, JsonEditAction.editValue)) return;
      }
      _controller.beginEdit(node.id, field: field);
      return;
    }
    final canEditKey =
        node.key != null && _canEditAction(node, JsonEditAction.editKey);
    final canChangeType = _canEditAction(node, JsonEditAction.changeType);
    final canEditValue =
        !node.isCollection && _canEditAction(node, JsonEditAction.editValue);
    if (!canEditKey && !canChangeType && !canEditValue) return;
    unawaited(
      _openNodeEditor(
        node: node,
        parent: controller.document.parentOf(node),
        field: field,
        bottomSheet: presentation == _NodeEditorPresentation.bottomSheet,
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Modal edit session
  // ---------------------------------------------------------------------

  /// Snapshot of [node] as an editable draft.
  JsonTreeEditDraft _draftForNode(JsonNode node) {
    final kind = switch (node.kind) {
      JsonNodeKind.circularReference => JsonNodeKind.object,
      JsonNodeKind.closingBracket => JsonNodeKind.nullValue,
      final other => other,
    };
    return JsonTreeEditDraft(
      key: node.key,
      kind: kind,
      value: switch (kind) {
        JsonNodeKind.string => node.value is String ? node.value : '',
        JsonNodeKind.number => node.value is num ? node.exactValue : 0,
        JsonNodeKind.boolean => node.value is bool ? node.value : false,
        _ => null,
      },
    );
  }

  /// JSON value produced by [draft].
  Object? _draftJsonValue(JsonTreeEditDraft draft) => switch (draft.kind) {
    JsonNodeKind.string => draft.value is String ? draft.value : '',
    JsonNodeKind.number => draft.value is num ? draft.exactValue : 0,
    JsonNodeKind.boolean => draft.value is bool ? draft.value : false,
    JsonNodeKind.object => <String, Object?>{},
    JsonNodeKind.array => <Object?>[],
    _ => null,
  };

  /// Local type check that needs no document.
  String? _localDraftError(JsonTreeEditDraft draft) {
    final edit = _strings.edit;
    return switch (draft.kind) {
      JsonNodeKind.string when draft.value is! String => edit.errorInvalidValue,
      JsonNodeKind.number when draft.value is! num => edit.invalidNumber,
      JsonNodeKind.boolean when draft.value is! bool => edit.errorInvalidValue,
      _ => null,
    };
  }

  /// Combines a draft's key, type, and value changes into one atomic batch.
  List<JsonEdit> _draftEdits(JsonNode node, JsonTreeEditDraft draft) {
    final edits = <JsonEdit>[];
    if (node.key != null &&
        draft.key != null &&
        draft.key != node.key &&
        _canEditAction(node, JsonEditAction.editKey)) {
      edits.add(JsonRenameKeyEdit(targetId: node.id, newKey: draft.key!));
    }
    final valueEditable = _canEditAction(node, JsonEditAction.editValue);
    final value = _draftJsonValue(draft);
    if (_canEditAction(node, JsonEditAction.changeType) &&
        draft.kind != node.kind) {
      edits.add(
        JsonChangeTypeEdit(
          targetId: node.id,
          newKind: draft.kind,
          initialValue: valueEditable ? value : null,
        ),
      );
    } else if (valueEditable &&
        !node.isCollection &&
        !sameExactScalar(value, node.exactValue)) {
      edits.add(JsonSetValueEdit(targetId: node.id, value: value));
    }
    return edits;
  }

  /// Dry-run validation for the modal editor.
  String? _validateEditorDraft(
    JsonTreeEditDraft draft, {
    required JsonNode? node,
    required JsonNode? parent,
    int? index,
  }) {
    final local = _localDraftError(draft);
    if (local != null) return local;
    final JsonEdit edit;
    if (node == null) {
      if (parent == null) return _strings.edit.errorInvalidParent;
      edit = JsonInsertEdit(
        parentId: parent.id,
        value: _draftJsonValue(draft),
        key: _isObjectLikeForEdit(parent) ? draft.key : null,
        index: index,
      );
    } else {
      final edits = _draftEdits(node, draft);
      if (edits.isEmpty) return null;
      edit = JsonBatchEdit(edits);
    }
    final result = controller.validateEdit(edit);
    return result.isValid ? null : _validationMessage(result);
  }

  /// Applies the modal editor draft as one undo step.
  ({JsonNodeId? id, String? error}) _submitEditorDraft(
    JsonTreeEditDraft draft, {
    required JsonNode? node,
    required JsonNode? parent,
    int? index,
  }) {
    final local = _localDraftError(draft);
    if (local != null) return (id: null, error: local);
    if (node != null) {
      if (node.key != null &&
          draft.key != null &&
          draft.key != node.key &&
          !_canEditAction(node, JsonEditAction.editKey)) {
        return (id: null, error: _strings.edit.permissionRestricted);
      }
      if (draft.kind != node.kind &&
          !_canEditAction(node, JsonEditAction.changeType)) {
        return (id: null, error: _strings.edit.permissionRestricted);
      }
      if (!node.isCollection &&
          draft.kind == node.kind &&
          !sameExactScalar(_draftJsonValue(draft), node.exactValue) &&
          !_canEditAction(node, JsonEditAction.editValue)) {
        return (id: null, error: _strings.edit.permissionRestricted);
      }
    } else if (parent != null &&
        !_canEditAction(parent, JsonEditAction.insertInside)) {
      return (id: null, error: _strings.edit.permissionRestricted);
    }
    final JsonEditResult result;
    if (node == null) {
      if (parent == null) {
        return (id: null, error: _strings.edit.errorInvalidParent);
      }
      result = controller.insert(
        parent.id,
        _draftJsonValue(draft),
        key: _isObjectLikeForEdit(parent) ? draft.key : null,
        index: index,
      );
    } else {
      final edits = _draftEdits(node, draft);
      if (edits.isEmpty) return (id: node.id, error: null);
      result = controller.applyEdits(edits);
    }
    if (!result.applied) {
      widget.onEditRejected?.call(result);
      return (id: null, error: _validationMessage(result.validation));
    }
    _reportStatus(_strings.edit.updatedAnnouncement);
    return (id: result.affectedNodeId ?? node?.id, error: null);
  }

  /// Schema `enum` values from an already-resolved schema, or `null`.
  List<Object?>? _schemaEnumValues(Object? schema) {
    if (schema is Map && schema['enum'] is List) {
      return List<Object?>.from(schema['enum'] as List);
    }
    return null;
  }

  JsonNodeKind _kindOfSchemaValue(Object? value) => switch (value) {
    String() => JsonNodeKind.string,
    num() => JsonNodeKind.number,
    bool() => JsonNodeKind.boolean,
    Map() => JsonNodeKind.object,
    List() => JsonNodeKind.array,
    _ => JsonNodeKind.nullValue,
  };

  /// Required-property hints for inserting into object-like [parent]:
  /// schema-required keys that are not present yet, with seeded defaults.
  List<JsonTreeRequiredHint> _requiredHintsFor(JsonNode parent) {
    final schema = controller.schemaForNode(parent);
    if (schema is! Map) return const [];
    final required = schema['required'];
    if (required is! List) return const [];
    final existing = {
      for (final child in controller.document.childrenOf(parent)) child.key,
    };
    return [
      for (final entry in required)
        if (entry is String && !existing.contains(entry))
          _requiredHintFor(schema, entry),
    ];
  }

  JsonTreeRequiredHint _requiredHintFor(
    Map<dynamic, dynamic> parentSchema,
    String key,
  ) {
    final propSchema = propertySchemaForKey(
      parentSchema,
      key,
      controller.schema,
    );
    if (propSchema is Map) {
      final enumValues = propSchema['enum'];
      if (enumValues is List && enumValues.isNotEmpty) {
        final value = enumValues.first;
        return (key: key, kind: _kindOfSchemaValue(value), value: value);
      }
      String? typeName;
      final type = propSchema['type'];
      if (type is String) {
        typeName = type;
      } else if (type is List) {
        for (final candidate in type) {
          if (candidate is String) {
            typeName = candidate;
            break;
          }
        }
      }
      switch (typeName) {
        case 'number':
        case 'integer':
          return (key: key, kind: JsonNodeKind.number, value: 0);
        case 'boolean':
          return (key: key, kind: JsonNodeKind.boolean, value: false);
        case 'object':
          return (key: key, kind: JsonNodeKind.object, value: null);
        case 'array':
          return (key: key, kind: JsonNodeKind.array, value: null);
        case 'null':
          return (key: key, kind: JsonNodeKind.nullValue, value: null);
      }
    }
    return (key: key, kind: JsonNodeKind.string, value: '');
  }

  /// Opens the modal node editor and focuses the result after it closes.
  Future<void> _openNodeEditor({
    required JsonNode? node,
    required JsonNode? parent,
    int? index,
    String? suggestedKey,
    JsonTreeEditField field = JsonTreeEditField.value,
    required bool bottomSheet,
  }) async {
    if (widget.readOnly) return;
    final target = node;
    final initial = target == null
        ? JsonTreeEditDraft(
            key: suggestedKey,
            kind: JsonNodeKind.string,
            value: '',
          )
        : _draftForNode(target);
    final showKeyField = target == null
        ? _isObjectLikeForEdit(parent)
        : target.key != null && _isObjectLikeForEdit(parent);
    // Schema-assisted editing: enum suggestions for the value being edited
    // and required-property hints when inserting into an object.
    List<Object?>? enumValues;
    if (target != null) {
      enumValues = _schemaEnumValues(controller.schemaForNode(target));
    } else if (parent != null) {
      if (_isObjectLikeForEdit(parent) && suggestedKey != null) {
        enumValues = _schemaEnumValues(
          propertySchemaForKey(
            controller.schemaForNode(parent),
            suggestedKey,
            controller.schema,
          ),
        );
      } else if (parent.isArray || parent.hasNestedJson) {
        for (final sibling in controller.document.childrenOf(parent)) {
          enumValues = _schemaEnumValues(controller.schemaForNode(sibling));
          break;
        }
      }
    }
    final requiredHints =
        target == null && parent != null && _isObjectLikeForEdit(parent)
        ? _requiredHintsFor(parent)
        : null;
    JsonNodeId? appliedId;
    await showJsonTreeNodeEditor(
      context: context,
      node: target,
      isNewNode: target == null,
      initial: initial,
      bottomSheet: bottomSheet,
      valueEditorBuilder: widget.options.valueEditorBuilder,
      showKeyField: showKeyField,
      keyEditable:
          target == null || _canEditAction(target, JsonEditAction.editKey),
      typeEditable:
          target == null || _canEditAction(target, JsonEditAction.changeType),
      valueEditable:
          target == null || _canEditAction(target, JsonEditAction.editValue),
      autofocusField: field,
      enumValues: enumValues,
      requiredHints: requiredHints,
      validate: (draft) => _validateEditorDraft(
        draft,
        node: target,
        parent: parent,
        index: index,
      ),
      submit: (draft) {
        final result = _submitEditorDraft(
          draft,
          node: target,
          parent: parent,
          index: index,
        );
        if (result.error == null) appliedId = result.id;
        return result.error;
      },
      style: _style,
      strings: _strings,
    );
    if (!mounted) return;
    final id = appliedId;
    if (id != null) _focusEditedNode(id);
  }

  void _showStatus(String? message) {
    _editStatusTimer?.cancel();
    _editStatusTimer = null;
    if (!mounted) return;
    setState(() => _editStatusMessage = message);
    if (message == null) return;
    _editStatusTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _editStatusMessage = null);
    });
  }

  void _announce(String message) {
    if (!MediaQuery.supportsAnnounceOf(context)) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        Directionality.of(context),
      ),
    );
  }

  void _reportStatus(String message) {
    _announce(message);
  }

  /// Shows a dismissible error notice for a rejection that happened outside
  /// an open editor. The notice strip is a live region, so it announces
  /// itself; any toolbar status is cleared to avoid a duplicate message.
  void _showNotice(String? message) {
    _editStatusTimer?.cancel();
    _editStatusTimer = null;
    if (!mounted) return;
    setState(() {
      _noticeMessage = message;
      _editStatusMessage = null;
    });
  }

  /// Handles an edit outcome: reports rejections and focuses the affected row.
  void _handleEditResult(
    JsonEditResult result, {
    String? successMessage,
    JsonNodeId? focusId,
  }) {
    if (!result.applied) {
      final message = _validationMessage(result.validation);
      _showNotice(message);
      widget.onEditRejected?.call(result);
      return;
    }
    if (_noticeMessage != null) _showNotice(null);
    final target = focusId ?? result.affectedNodeId;
    if (target != null) _focusEditedNode(target);
    if (successMessage != null) {
      _reportStatus(successMessage);
    } else if (_editStatusMessage != null) {
      // A new edit without its own message clears the previous status.
      _showStatus(null);
    }
  }

  void _focusEditedNode(JsonNodeId id) {
    final node = controller.document.nodeById(id);
    if (node == null) return;
    controller.expandAncestors(node);
    final index = controller.visibleIndexOf(node);
    if (index < 0) return;
    final target = controller.visibleNodes[index].id;
    // Claim the roving index synchronously so other post-frame focus
    // restoration skips its fallback, then focus once the rebuild has made
    // the target row focusable.
    _setActiveFocus(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _activeId.value != target) return;
      final current = controller.document.nodeById(target);
      if (current == null) return;
      final currentIndex = controller.visibleIndexOf(current);
      if (currentIndex >= 0) _focusVisibleIndex(currentIndex);
    });
  }

  void _undo() {
    _undoFromSession(redo: false);
  }

  void _redo() {
    _undoFromSession(redo: true);
  }

  void _markClean() {
    _documentController.markClean();
    setState(() {});
  }

  /// Best row to focus after removing [node], resolved before the edit.
  JsonNodeId? _removalFocusTarget(JsonNode node, JsonDocument document) {
    final parent = document.parentOf(node);
    if (parent == null) return null;
    final children = document.childrenOf(parent).toList();
    final index = children.indexWhere((child) => child.id == node.id);
    if (index >= 0) {
      if (index + 1 < children.length) return children[index + 1].id;
      if (index > 0) return children[index - 1].id;
    }
    return parent.id;
  }

  /// Keeps a removal target only when it survived, otherwise climbs to the
  /// nearest surviving ancestor (or the first visible row).
  JsonNodeId? _resolveSurvivingFocus(
    JsonNodeId? target,
    JsonNode clicked,
    JsonDocument previous,
  ) {
    if (target != null && controller.document.nodeById(target) != null) {
      return target;
    }
    var ancestor = clicked;
    while (true) {
      final parent = previous.parentOf(ancestor);
      if (parent == null) break;
      if (controller.document.nodeById(parent.id) != null) return parent.id;
      ancestor = parent;
    }
    final visible = controller.visibleNodes;
    return visible.isEmpty ? null : visible.first.id;
  }

  /// The nodes an edit acts on: the whole multi-selection when [node] is part
  /// of it, otherwise just [node].
  List<JsonNode> _editTargetsFor(JsonNode node) =>
      _isMultiSelection(node) ? controller.selectedNodes : <JsonNode>[node];

  /// Whether every node in [targets] allows [action].
  bool _canEditTargets(List<JsonNode> targets, JsonEditAction action) =>
      targets.every((target) => _canEditAction(target, action));

  JsonTreeEditResult _removeNode(
    JsonNode node, {
    JsonEditAction permission = JsonEditAction.remove,
    List<JsonNode>? targetsOverride,
  }) {
    final targets = targetsOverride ?? _editTargetsFor(node);
    if (widget.readOnly) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.readOnly);
    }
    final gate = widget.canEdit;
    if (gate != null && !targets.every((target) => gate(target, permission))) {
      return const JsonTreeEditResult.failure(
        JsonTreeEditFailure.permissionRestricted,
      );
    }
    final previous = controller.document;
    final target = _removalFocusTarget(node, previous);
    final JsonEditResult result;
    if (targets.length > 1) {
      result = controller.applyEdits([
        for (final selected in targets) JsonRemoveEdit(targetId: selected.id),
      ]);
    } else {
      result = controller.remove(node.id);
    }
    if (!result.applied) {
      _handleEditResult(result);
      return JsonTreeEditResult.failure(
        JsonTreeEditFailure.rejected,
        editResult: result,
      );
    }
    _handleEditResult(
      result,
      successMessage: _strings.edit.removedAnnouncement,
      focusId: _resolveSurvivingFocus(target, node, previous),
    );
    return JsonTreeEditResult.success(
      count: targets.length,
      editResult: result,
    );
  }

  void _sortNode(
    JsonNode node, {
    required JsonSortMode mode,
    bool descending = false,
  }) {
    if (!_canEditAction(node, JsonEditAction.sort)) return;
    final result = controller.sortChildren(
      node.id,
      mode: mode,
      descending: descending,
    );
    _handleEditResult(result);
  }

  /// The collection the toolbar transforms: the focused one, or the closest
  /// array around the focused row, or the root.
  JsonNode? _transformTarget() {
    final document = _documentController.document;
    final focusedId = _activeId.value;
    var node = focusedId == null ? null : document.nodeById(focusedId);
    if (node != null && node.isClosingBracket) node = document.parentOf(node);
    if (node != null && !(node.isArray || node.isObject && node.depth == 0)) {
      while (node != null && !node.isArray) {
        node = document.parentOf(node);
      }
    }
    node ??= document.root;
    return node != null && _canEditAction(node, JsonEditAction.transform)
        ? node
        : null;
  }

  Future<void> _transformNode(JsonNode node) async {
    if (!_canEditAction(node, JsonEditAction.transform)) return;
    if (_inlineNodeId != null && !_session.commitEdits()) return;
    final document = _documentController;
    final generation = document.loadGeneration;
    final transform = await showJsonTransformDialog(
      context,
      document: document.document,
      node: document.document.nodeById(node.id) ?? node,
      style: _style,
      strings: _strings,
    );
    if (!mounted) return;
    final target = document.document.nodeById(node.id);
    if (transform != null &&
        target != null &&
        identical(document, _documentController) &&
        document.loadGeneration == generation &&
        _canEditAction(target, JsonEditAction.transform)) {
      _handleEditResult(document.transform(target.id, transform));
    }
    _restoreTreeFocus();
  }

  // ---------------------------------------------------------------------
  // Moving rows
  // ---------------------------------------------------------------------

  /// Drags the row under the handle, or the whole selection when it is part
  /// of it.
  late final _rowDrag = JsonRowDrag<_DropPlace>(
    scrollController: () => _scrollController,
    rowHeight: () => _rowDragHeight,
    rowCount: () => controller.visibleNodes.length,
    targetAt: _dropPlaceAt,
    onDrop: (place) => _moveNodes(_draggedIds, place.parentId, place.gap),
  );
  double _rowDragHeight = 1;
  List<JsonNodeId> _draggedIds = const [];

  void _startRowDrag(PointerDownEvent event, JsonNode node, int index) {
    if (_inlineNodeId != null && !_session.commitEdits()) return;
    _draggedIds = [
      if (_isMultiSelection(node))
        for (final selected in controller.selectedNodes) selected.id
      else
        node.id,
    ];
    _rowDrag.start(
      event,
      index: index,
      // The handle is in the middle of its row.
      yInRow: _rowDragHeight / 2,
    );
  }

  /// Where rows dropped above visible row [gap] go.
  _DropPlace? _dropPlaceAt(int gap) {
    final document = controller.document;
    final visible = controller.visibleNodes;
    if (gap <= 0 || gap >= visible.length) return null;
    final below = visible[gap];
    final parent = document.parentOf(below);
    if (parent == null) return null;
    final at = below.isClosingBracket
        ? parent.childCount
        : below.rangeStart ?? _childIndexOf(below, parent);
    if (!_canMoveNodes(_draggedIds, parent, at)) return null;
    return (
      parentId: parent.id,
      gap: at,
      depth: below.isClosingBracket ? below.depth + 1 : below.depth,
    );
  }

  List<(int, int)> _draggedRows() {
    final document = controller.document;
    return [
      for (final id in _draggedIds)
        if (document.nodeById(id) case final node?)
          if (controller.visibleIndexOf(node) case final first when first >= 0)
            (
              first,
              node.isCollection && controller.isExpanded(node)
                  ? controller.visibleIndexOf(
                          document.nodes[node.subtreeEndIndex],
                        ) +
                        1
                  : first + 1,
            ),
    ];
  }

  int _childIndexOf(JsonNode node, JsonNode parent) {
    if (node.arrayIndex case final index?) return index;
    var index = 0;
    for (final child in controller.document.childrenOf(parent)) {
      if (child.id == node.id) break;
      index++;
    }
    return index;
  }

  /// Whether [ids] can go before child [gap] of [parent], and are not there
  /// already.
  bool _canMoveNodes(List<JsonNodeId> ids, JsonNode parent, int gap) {
    final document = controller.document;
    var entersParent = false;
    for (final id in ids) {
      final node = document.nodeById(id);
      if (node == null ||
          !_canEditAction(node, JsonEditAction.move) ||
          document.isWithinSubtree(parent, node)) {
        return false;
      }
      if (node.parentId != parent.id) {
        if (!_canEditAction(node, JsonEditAction.cut)) return false;
        entersParent = true;
      }
    }
    if (entersParent) return _canEditAction(parent, JsonEditAction.paste);
    return planRowMoves(ids, _childIds(parent), gap).isNotEmpty;
  }

  List<JsonNodeId> _childIds(JsonNode parent) => [
    for (final child in controller.document.childrenOf(parent)) child.id,
  ];

  void _moveNodes(List<JsonNodeId> ids, JsonNodeId parentId, int gap) {
    final document = controller.document;
    final parent = document.nodeById(parentId);
    if (parent == null || !_canMoveNodes(ids, parent, gap)) return;
    final isObject = !parent.isArray && _isObjectLikeForEdit(parent);
    final used = <String>{
      if (isObject)
        for (final child in document.childrenOf(parent)) ?child.key,
    };
    final edits = <JsonEdit>[];
    for (final (:id, :index) in planRowMoves(ids, _childIds(parent), gap)) {
      final node = document.nodeById(id)!;
      String? newKey;
      if (isObject && node.parentId != parentId) {
        newKey = node.key == null
            ? _uniqueGeneratedKey(used, 'key')
            : _uniquePreservedKey(used, node.key!);
        used.add(newKey);
      }
      edits.add(
        JsonMoveEdit(
          targetId: id,
          newParentId: parentId,
          index: index,
          newKey: newKey,
        ),
      );
    }
    if (edits.isEmpty) return;
    _handleEditResult(
      edits.length == 1
          ? controller.applyEdit(edits.single)
          : controller.applyEdits(edits),
      focusId: ids.first,
    );
  }

  /// Moves [node], or the selection it is in, past the next sibling above or
  /// below.
  bool _moveNodeBy(JsonNode node, {required bool down, bool dryRun = false}) {
    final document = controller.document;
    final parent = document.parentOf(node);
    if (parent == null || node.isClosingBracket) return false;
    final ids = [
      if (_isMultiSelection(node))
        for (final selected in controller.selectedNodes) selected.id
      else
        node.id,
    ];
    final siblings = _childIds(parent);
    final places = [for (final id in ids) siblings.indexOf(id)]..sort();
    if (places.first < 0) return false;
    final gap = down ? places.last + 2 : places.first - 1;
    if (gap < 0 || gap > siblings.length) return false;
    if (!_canMoveNodes(ids, parent, gap)) return false;
    if (!dryRun) _moveNodes(ids, parent.id, gap);
    return true;
  }

  List<JsonTreeContextMenuItem> _moveMenuItems(JsonNode node) => [
    for (final down in [false, true])
      if (_moveNodeBy(node, down: down, dryRun: true))
        JsonTreeContextMenuItem(
          label: down ? _strings.edit.moveDown : _strings.edit.moveUp,
          icon: down
              ? Icons.arrow_downward_rounded
              : Icons.arrow_upward_rounded,
          shortcut: SingleActivator(
            down ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowUp,
            alt: true,
          ),
          onSelected: () => _moveNodeBy(node, down: down),
        ),
  ];

  bool _canExportCsv(JsonNode node) =>
      node.isArray && !node.isRangeChunk && node.childCount > 0;

  Future<void> _exportCsv(JsonNode node) async {
    final copied = await exportJsonCsvToClipboard(
      context,
      document: _documentController.document,
      node: node,
      style: _style,
      strings: _strings,
      onFailed: () {
        if (mounted) _showNotice(_strings.copyFailed);
      },
    );
    if (!mounted) return;
    if (copied != null) _showToolbarCopied();
    _restoreTreeFocus();
  }

  JsonTreeContextMenuItem _exportCsvMenuItem(JsonNode node) =>
      JsonTreeContextMenuItem(
        label: _strings.exportCsv,
        icon: _style.icons.csv,
        onSelected: () => unawaited(_exportCsv(node)),
      );

  void _extractNode(JsonNode node) {
    if (!_canEditAction(node, JsonEditAction.extractSubtree)) return;
    final result = controller.extractSubtree(node.id);
    _handleEditResult(
      result,
      successMessage: _strings.edit.extractedAnnouncement,
    );
  }

  JsonTreeEditResult _duplicateNode(JsonNode node) {
    final targets = _editTargetsFor(node);
    if (widget.readOnly) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.readOnly);
    }
    final gate = widget.canEdit;
    if (gate != null &&
        !targets.every((target) => gate(target, JsonEditAction.duplicate))) {
      return const JsonTreeEditResult.failure(
        JsonTreeEditFailure.permissionRestricted,
      );
    }
    final JsonEditResult result;
    if (targets.length > 1) {
      result = controller.applyEdits([
        for (final selected in targets)
          JsonDuplicateEdit(targetId: selected.id),
      ]);
    } else {
      result = controller.duplicate(node.id);
    }
    if (!result.applied) {
      _handleEditResult(result);
      return JsonTreeEditResult.failure(
        JsonTreeEditFailure.rejected,
        editResult: result,
      );
    }
    _handleEditResult(result);
    return JsonTreeEditResult.success(
      count: targets.length,
      editResult: result,
    );
  }

  /// Registers this pane's focus/visibility/bulk-edit operations as the
  /// session's headless handlers, so the public [JsonTreeSession]
  /// getters/actions and the built-in bars run the identical code
  /// paths (including the read-only/`canEdit` gates below).
  JsonPaneBinding _registerSessionHandlers(JsonTreeSession session) {
    return session.registerHeadlessHandlers(
      focusedNode: _focusedNodeFromSession,
      searchVisible: () => _isSearchVisible,
      setSearchVisible: _setSearchVisible,
      duplicateSelected: _duplicateSelectedFromSession,
      removeSelected: _removeSelectedFromSession,
      beginEdit: _beginEditFromSession,
      replaceCurrent: _replaceCurrentFromSession,
      replaceAll: _replaceAllFromSession,
      previewReplace: _previewReplaceFromSession,
      undo: ({required bool redo}) => _undoFromSession(redo: redo),
      canUndo: _canUndoFromSession,
      canRedo: _canRedoFromSession,
      copyTargetText: _copyTargetTextFromSession,
      commitEdits: _commitEdits,
    );
  }

  /// The footer/active row resolved against the current document.
  JsonNode? _focusedNodeFromSession() {
    final engine = _engineState;
    if (engine == null) return null;
    final id = _footerId.value ?? _activeId.value;
    if (id == null) return null;
    return engine.document.nodeById(id);
  }

  JsonTreeEditResult _duplicateSelectedFromSession() {
    if (widget.readOnly) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.readOnly);
    }
    if (!controller.hasSelection) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.noSelection);
    }
    if (!_gateAllowsSelection(JsonEditAction.duplicate)) {
      return const JsonTreeEditResult.failure(
        JsonTreeEditFailure.permissionRestricted,
      );
    }
    return _duplicateNode(controller.selectedNodes.first);
  }

  JsonTreeEditResult _removeSelectedFromSession() {
    if (widget.readOnly) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.readOnly);
    }
    if (!controller.hasSelection) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.noSelection);
    }
    if (!_gateAllowsSelection(JsonEditAction.remove)) {
      return const JsonTreeEditResult.failure(
        JsonTreeEditFailure.permissionRestricted,
      );
    }
    return _removeNode(controller.selectedNodes.first);
  }

  JsonTreeEditResult _beginEditFromSession(
    JsonNodeId nodeId,
    JsonTreeEditField field,
  ) {
    if (widget.readOnly) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.readOnly);
    }
    final node = controller.document.nodeById(nodeId);
    if (node == null || node.isClosingBracket) {
      return const JsonTreeEditResult.failure(
        JsonTreeEditFailure.invalidTarget,
      );
    }
    if (!_canBeginEdit(node, field)) {
      return const JsonTreeEditResult.failure(
        JsonTreeEditFailure.permissionRestricted,
      );
    }
    _beginEdit(node, field);
    return const JsonTreeEditResult.success();
  }

  JsonTreeEditResult _replaceFromSession(
    String replacement,
    JsonTreeReplaceScope scope,
    JsonEditValidator? validator,
    bool Function(JsonNode node, bool isKey)? canReplace, {
    required bool all,
  }) {
    if (widget.readOnly) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.readOnly);
    }
    bool merged(JsonNode node, bool isKey) {
      final action = isKey ? JsonEditAction.editKey : JsonEditAction.editValue;
      if (!_gateAllows(node, action)) return false;
      return canReplace?.call(node, isKey) ?? true;
    }

    final result = all
        ? controller.replaceAll(
            replacement,
            scope: scope,
            canReplace: merged,
            validator: validator,
          )
        : controller.replaceCurrent(
            replacement,
            scope: scope,
            canReplace: merged,
            validator: validator,
          );
    if (result.deniedCount > 0) {
      _showNotice(_strings.edit.permissionRestricted);
      return JsonTreeEditResult.failure(
        JsonTreeEditFailure.permissionRestricted,
        replaceResult: result,
      );
    }
    final editResult = result.editResult;
    if (editResult != null && !editResult.applied) {
      _handleEditResult(editResult);
      return JsonTreeEditResult.failure(
        JsonTreeEditFailure.rejected,
        editResult: editResult,
        replaceResult: result,
      );
    }
    return JsonTreeEditResult.success(
      count: result.replacedCount,
      editResult: editResult,
      replaceResult: result,
    );
  }

  JsonTreeEditResult _replaceCurrentFromSession(
    String replacement,
    JsonTreeReplaceScope scope,
    JsonEditValidator? validator,
    bool Function(JsonNode node, bool isKey)? canReplace,
  ) => _replaceFromSession(
    replacement,
    scope,
    validator,
    canReplace,
    all: false,
  );

  JsonTreeEditResult _replaceAllFromSession(
    String replacement,
    JsonTreeReplaceScope scope,
    JsonEditValidator? validator,
    bool Function(JsonNode node, bool isKey)? canReplace,
  ) =>
      _replaceFromSession(replacement, scope, validator, canReplace, all: true);

  /// What replacing every match would change, key by key and value by value.
  JsonReplacePreview _previewReplaceFromSession(
    String replacement,
    JsonTreeReplaceScope scope,
    JsonEditValidator? validator,
    bool Function(JsonNode node, bool isKey)? canReplace,
  ) {
    if (widget.readOnly) {
      return emptyReplacePreview(
        const JsonTreeEditResult.failure(JsonTreeEditFailure.readOnly),
      );
    }
    if (_inlineNodeId != null && !_tryLeaveInlineSession()) {
      return emptyReplacePreview(
        const JsonTreeEditResult.failure(JsonTreeEditFailure.editInProgress),
      );
    }
    final document = _documentController.document;
    final changes = <JsonReplaceChange>[];
    final edits = <JsonEdit?>[];
    buildReplacementEdits(
      document: document,
      query: controller.searchQuery,
      replacement: replacement,
      options: controller.searchOptions,
      scope: scope,
      canReplace: (node, isKey) =>
          _gateAllows(
            node,
            isKey ? JsonEditAction.editKey : JsonEditAction.editValue,
          ) &&
          (canReplace?.call(node, isKey) ?? true),
      onCandidate: (candidate) {
        changes.add(
          JsonReplaceChange(
            before: candidate.text,
            parts: candidate.parts,
            nodeId: candidate.node.id,
            path: document.formatPath(candidate.node),
            isKey: candidate.isKey,
            problem: switch (candidate.outcome) {
              JsonReplacementOutcome.replaced => null,
              JsonReplacementOutcome.duplicateKey =>
                JsonReplaceProblem.duplicateKey,
              JsonReplacementOutcome.emptyKey => JsonReplaceProblem.emptyKey,
              JsonReplacementOutcome.invalidValue =>
                JsonReplaceProblem.invalidValue,
              JsonReplacementOutcome.denied => JsonReplaceProblem.notAllowed,
            },
          ),
        );
        edits.add(candidate.edit);
      },
    );
    return JsonReplacePreview(
      changes: changes,
      isCurrent: () =>
          mounted && identical(_documentController.document, document),
      apply: (chosen) {
        if (!mounted || !identical(_documentController.document, document)) {
          return const JsonTreeEditResult.failure(JsonTreeEditFailure.rejected);
        }
        if (chosen.isEmpty) return const JsonTreeEditResult.success();
        final result = controller.applyEdits([
          for (final index in chosen) edits[index]!,
        ], validator: validator);
        if (!result.applied) {
          _handleEditResult(result);
          return JsonTreeEditResult.failure(
            JsonTreeEditFailure.rejected,
            editResult: result,
          );
        }
        return JsonTreeEditResult.success(
          count: [for (final index in chosen) changes[index].parts.length]
              .fold(0, (sum, count) => sum + count),
          editResult: result,
        );
      },
    );
  }

  bool _gateAllowsHistory({required bool redo}) {
    final gate = widget.canEdit;
    if (gate == null) return true;
    final entry = redo
        ? _documentController.peekRedo
        : _documentController.peekUndo;
    if (entry == null) return true;
    return historyEditAllowed(
      edit: entry.edit,
      current: _documentController.document,
      restored: entry.document,
      gate: gate,
      undo: !redo,
      affectedNodeId: entry.affectedNodeId,
    );
  }

  bool _canUndoFromSession() =>
      !widget.readOnly &&
      _gateAllowsHistory(redo: false) &&
      _documentController.canUndo;

  bool _canRedoFromSession() =>
      !widget.readOnly &&
      _gateAllowsHistory(redo: true) &&
      _documentController.canRedo;

  JsonTreeEditResult _undoFromSession({required bool redo}) {
    if (widget.readOnly) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.readOnly);
    }
    if (!_gateAllowsHistory(redo: redo)) {
      _showNotice(_strings.edit.permissionRestricted);
      return const JsonTreeEditResult.failure(
        JsonTreeEditFailure.permissionRestricted,
      );
    }
    if (_inlineNodeId != null && !_tryLeaveInlineSession()) {
      return const JsonTreeEditResult.failure(JsonTreeEditFailure.rejected);
    }
    final applied = redo
        ? _documentController.redo()
        : _documentController.undo();
    if (!applied) {
      return JsonTreeEditResult.failure(
        redo
            ? JsonTreeEditFailure.nothingToRedo
            : JsonTreeEditFailure.nothingToUndo,
      );
    }
    _reportStatus(
      redo
          ? _strings.edit.redoneAnnouncement
          : _strings.edit.undoneAnnouncement,
    );
    return const JsonTreeEditResult.success(count: 1);
  }

  /// Toolbar Copy text: selection else focused node, mirroring
  /// [_copyValue]'s encoding (chunk slices, collections, raw primitives)
  /// with the pane's configured copy indent.
  String? _copyTargetTextFromSession() {
    final effective = widget.options.copyIndent;
    if (controller.hasSelection) {
      return controller.encodeSelection(indent: effective);
    }
    final node = _focusedNodeFromSession();
    if (node == null || node.isClosingBracket) return null;
    if (node.isRangeChunk) {
      return controller.encodeChunk(node, indent: effective);
    }
    if (node.isCollection || node.isCircularReference) {
      return controller.encodeNode(node, indent: effective);
    }
    return '${node.exactValue}';
  }

  /// Whether an asynchronous pane command still holds the binding and document
  /// it started with.
  ///
  /// Clipboard I/O can outlive a keyed rekey, a controller swap, or a document
  /// reload. Commands check this after every await before touching a node id
  /// that may now refer to different content.
  bool _stillBoundTo(
    JsonPaneBinding? binding,
    JsonDocument document,
    int generation,
  ) {
    if (!mounted || binding == null || !binding.isActive) return false;
    if (!identical(_sessionBinding, binding) || _documentState == null) {
      return false;
    }
    return _documentController.loadGeneration == generation &&
        identical(_documentController.document, document);
  }

  Future<void> _cutNode(JsonNode node) async {
    final multi = _isMultiSelection(node);
    final allowed = multi
        ? _canEditSelection(JsonEditAction.cut)
        : _canEditAction(node, JsonEditAction.cut);
    if (!allowed) return;
    final binding = _sessionBinding;
    final document = controller.document;
    final generation = _documentController.loadGeneration;
    final cutNodes = multi ? controller.selectedNodes : <JsonNode>[node];
    final text = multi
        ? controller.encodeSelection()
        : controller.encodeNode(node);
    final entries = <JsonTreeEncodedClipboardEntry>[
      for (final cut in cutNodes)
        (key: cut.key, encodedJson: document.encodeNode(cut)),
    ];
    if (!await _writeClipboard(text, entries)) return;
    if (!_stillBoundTo(binding, document, generation)) return;
    // Re-resolve the exact nodes that were cut. A concurrent selection or edit
    // must not turn this completed cut into a different mutation.
    final currentTargets = <JsonNode>[
      for (final cut in cutNodes) ?document.nodeById(cut.id),
    ];
    if (currentTargets.length != cutNodes.length) return;
    _removeNode(
      currentTargets.first,
      permission: JsonEditAction.cut,
      targetsOverride: currentTargets,
    );
  }

  void _copyNode(JsonNode node) {
    if (_isMultiSelection(node)) {
      _copySelection();
    } else {
      _copyValue(node);
    }
  }

  Future<void> _pasteNode(JsonNode node, {required bool inside}) async {
    if (!_canEditAction(node, JsonEditAction.paste)) return;
    if (controller.isEditing) return;
    final binding = _sessionBinding;
    final document = controller.document;
    final generation = _documentController.loadGeneration;
    final targetId = node.id;
    var payload = await readJsonTreeClipboard(
      maxDepth: widget.maxParseDepth,
      maxNodes: widget.maxParseNodes,
    );
    if (payload == null) return;
    if (!_stillBoundTo(binding, document, generation)) return;
    if (controller.isEditing) return;
    if (payload.isSpreadsheet && mounted) {
      final rows = await showJsonCsvImportDialog(
        context,
        csv: payload.text,
        style: _style,
        strings: _strings,
      );
      if (!mounted) return;
      _restoreTreeFocus();
      if (rows == null || !_stillBoundTo(binding, document, generation)) {
        return;
      }
      final target = document.nodeById(targetId);
      final list = target == null
          ? null
          : _insertionTarget(target, inside: inside)?.collection;
      payload = payload.withRows(rows, asItems: list?.isArray ?? false);
    }
    final currentTarget = document.nodeById(targetId);
    if (currentTarget == null ||
        widget.readOnly ||
        !_canEditAction(currentTarget, JsonEditAction.paste)) {
      return;
    }
    final limitError = payload.errorCode;
    if (limitError != null) {
      // The clipboard holds valid JSON that is too large for this tree:
      // report the limit instead of pasting the whole blob as one string.
      final rejected = JsonEditResult(
        document: controller.document,
        edit: JsonInsertEdit(parentId: currentTarget.id, value: null),
        validation: JsonEditValidationResult.invalid(
          _strings.edit.errorMessage(limitError),
          code: limitError,
          source: JsonEditValidationSource.builtIn,
        ),
      );
      _showNotice(_validationMessage(rejected.validation));
      widget.onEditRejected?.call(rejected);
      return;
    }
    if (payload.entries.isEmpty) return;
    final target = _insertionTarget(currentTarget, inside: inside);
    if (target == null) return;
    final collection = target.collection;
    final usedKeys = <String>{
      for (final child in controller.document.childrenOf(collection))
        if (child.key != null) child.key!,
    };
    final edits = <JsonEdit>[];
    var index = target.index;
    for (final entry in payload.entries) {
      String? key;
      if (collection.isObject) {
        key = entry.key == null
            ? _uniqueGeneratedKey(usedKeys, 'key')
            : _uniquePreservedKey(usedKeys, entry.key!);
        usedKeys.add(key);
      }
      edits.add(
        JsonInsertEdit(
          parentId: collection.id,
          value: entry.value,
          key: key,
          // Paste keeps its established placement: arrays at the resolved
          // index, objects appended.
          index: collection.isArray ? index : null,
        ),
      );
      if (index != null) index++;
    }
    final result = controller.applyEdits(edits);
    _handleEditResult(result, successMessage: _strings.edit.pastedAnnouncement);
    if (!result.applied ||
        payload.fromMemo ||
        payload.entries.length != 1 ||
        !collection.isObject) {
      return;
    }
    final pastedId = result.affectedNodeId;
    if (pastedId == null) return;
    final pasted = controller.document.nodeById(pastedId);
    if (pasted == null) return;
    if (!_canEditAction(pasted, JsonEditAction.editKey)) return;
    if (_presentationFor(pasted, JsonTreeEditField.key) !=
        _NodeEditorPresentation.inline) {
      return;
    }
    controller.beginEdit(pastedId, field: JsonTreeEditField.key);
  }

  /// Resolves the collection and optional child position for an insert.
  ///
  /// Both object and array parents honor the resolved position: object
  /// properties are spliced at that exact child index, and `null` appends.
  ({JsonNode collection, int? index})? _insertionTarget(
    JsonNode node, {
    bool inside = false,
    bool before = false,
  }) {
    if (node.isClosingBracket) {
      final collection = controller.document.parentOf(node);
      if (collection == null || !collection.isCollection) return null;
      return (collection: collection, index: null);
    }
    if (inside || node.depth == 0) {
      if (!node.isCollection) return null;
      return (collection: node, index: null);
    }
    final parent = controller.document.parentOf(node);
    if (parent == null || !parent.isCollection) return null;
    final childIndex = node.arrayIndex ?? _childIndexIn(parent, node);
    return (collection: parent, index: before ? childIndex : childIndex + 1);
  }

  /// Position of [child] among [parent]'s children.
  int _childIndexIn(JsonNode parent, JsonNode child) {
    var index = 0;
    for (final candidate in controller.document.childrenOf(parent)) {
      if (candidate.id == child.id) return index;
      index++;
    }
    return parent.childCount;
  }

  String _uniqueChildKey(JsonNode parent, String base) {
    final used = <String?>{
      for (final child in controller.document.childrenOf(parent)) child.key,
    };
    if (!used.contains(base)) return base;
    var suffix = 2;
    while (used.contains('${base}_$suffix')) {
      suffix++;
    }
    return '${base}_$suffix';
  }

  /// Collision-free property name for a new child of [collection].
  ///
  /// Inserting inside a collection always suggests `key` (never the
  /// collection's own name), while inserting a sibling reuses the target's key
  /// as the base.
  String _suggestedInsertKey(
    JsonNode collection,
    JsonNode node, {
    required bool inside,
  }) {
    if (!inside && !node.isClosingBracket) {
      return _uniqueChildKey(collection, node.key ?? 'key');
    }
    final used = <String>{
      for (final child in controller.document.childrenOf(collection))
        if (child.key != null) child.key!,
    };
    return _uniqueGeneratedKey(used, 'key');
  }

  /// A collision-free name for a pasted object property that already had
  /// [key]: `key`, `key_copy`, `key_copy2`, ...
  String _uniquePreservedKey(Set<String> used, String key) {
    if (!used.contains(key)) return key;
    final base = '${key}_copy';
    if (!used.contains(base)) return base;
    var suffix = 2;
    while (used.contains('$base$suffix')) {
      suffix++;
    }
    return '$base$suffix';
  }

  /// A collision-free name for a pasted value without a key:
  /// [base], `base2`, `base3`, ...
  String _uniqueGeneratedKey(Set<String> used, String base) {
    if (!used.contains(base)) return base;
    var suffix = 2;
    while (used.contains('$base$suffix')) {
      suffix++;
    }
    return '$base$suffix';
  }

  /// Inserts a node, either through a provisional inline row or the modal
  /// editor.
  ///
  /// The provisional path makes the row visible immediately but records
  /// nothing in history or dirty state until the editor commits (Enter), and
  /// disappears without a trace when it is cancelled (Escape). The modal path
  /// leaves the document untouched until Save.
  void _insertNode(
    JsonNode node, {
    bool inside = false,
    bool before = false,
    bool forceModal = false,
    bool forceBottomSheet = false,
    PointerDeviceKind? kind,
  }) {
    final action = inside
        ? JsonEditAction.insertInside
        : (before ? JsonEditAction.insertBefore : JsonEditAction.insertAfter);
    if (!_canEditAction(node, action)) return;
    final target = _insertionTarget(node, inside: inside, before: before);
    if (target == null) return;
    final key = target.collection.isObject
        ? _suggestedInsertKey(target.collection, node, inside: inside)
        : null;
    final modal =
        forceModal ||
        forceBottomSheet ||
        widget.options.editorPresentation == JsonTreeEditorPresentation.modal ||
        _isNarrowViewport ||
        _isTouchKind(kind);
    if (modal) {
      unawaited(
        _openNodeEditor(
          node: null,
          parent: target.collection,
          index: target.index,
          suggestedKey: key,
          bottomSheet:
              forceBottomSheet || _isNarrowViewport || _isTouchKind(kind),
        ),
      );
      return;
    }
    final result = _controller.beginProvisionalInsert(
      JsonInsertEdit(
        parentId: target.collection.id,
        value: null,
        key: key,
        index: target.index,
      ),
    );
    if (!result.applied) {
      _handleEditResult(result);
      return;
    }
    _provisionalPermission = _ProvisionalPermission(
      nodeId: node.id,
      action: action,
    );
    _session.setProvisionalPermission(_provisionalPermission);
    final insertedId = result.affectedNodeId;
    final inserted = insertedId == null
        ? null
        : _controller.document.nodeById(insertedId);
    if (inserted == null) return;
    _controller.beginEdit(
      inserted.id,
      field: target.collection.isObject
          ? JsonTreeEditField.key
          : JsonTreeEditField.value,
    );
  }

  void _changeType(JsonNode node, JsonNodeKind kind) {
    if (!_canEditAction(node, JsonEditAction.changeType)) return;
    if (node.kind == kind) return;
    final result = controller.changeType(
      node.id,
      kind,
      initialValue: convertedNodeValue(
        node,
        kind,
        encode: controller.encodeNode,
      ),
    );
    _handleEditResult(
      result,
      successMessage: _strings.edit.updatedAnnouncement,
    );
  }

  void _toggleBoolean(JsonNode node) {
    if (node.kind != JsonNodeKind.boolean) return;
    if (!_canEditAction(node, JsonEditAction.editValue)) return;
    final result = controller.setValue(node.id, !(node.value as bool));
    _handleEditResult(
      result,
      successMessage: _strings.edit.updatedAnnouncement,
    );
  }

  // ---------------------------------------------------------------------
  // Inline edit session
  // ---------------------------------------------------------------------

  /// Schedules a rebuild, deferring it when a build is already in progress.
  void _requestRebuild() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() {});
  }

  /// Reacts to [JsonTreeEngine.editingTarget] changes.
  ///
  /// A new target starts (or restarts) the single session; a cleared target
  /// tears it down unless this state itself is ending it.
  void _onEditingChanged() {
    final target = _controller.editingTarget;
    if (target == null) {
      if (_endingInlineSession || _inlineNodeId == null) return;
      _inlineValidationTimer?.cancel();
      _inlineValidationTimer = null;
      _inlineNodeId = null;
      _inlineError = null;
      _expandedInlineEditor = false;
      _inlineProvisional = false;
      _provisionalPermission = null;
      _session.clearProvisionalPermission();
      _inlineDirty = false;
      _requestRebuild();
      return;
    }
    if (target.nodeId == _inlineNodeId && target.field == _inlineField) {
      return;
    }
    _startInlineSession(target);
  }

  /// Whether [field] of [node] cannot be represented by the single-line
  /// inline field and must open the modal editor instead.
  bool _needsModalEditor(JsonNode node, JsonTreeEditField field) {
    if (field != JsonTreeEditField.value) return false;
    if (node.isCollection) return true;
    if (node.kind != JsonNodeKind.string) return false;
    final text = node.value is String ? node.value as String : '';
    return text.contains('\n') ||
        text.contains('\r') ||
        text.length > kMaxInlineEditChars;
  }

  /// Initializes the session for [target] and focuses the inline field.
  ///
  /// Read-only trees never start a session, and targets the single-line field
  /// cannot represent (multiline or very long strings, collection values) are
  /// redirected to the modal editor so no text is ever truncated.
  void _startInlineSession(JsonTreeEditingTarget target) {
    if (widget.readOnly) {
      _controller.cancelEdit();
      return;
    }
    final node = _controller.document.nodeById(target.nodeId);
    if (node == null) {
      _controller.cancelEdit();
      return;
    }
    if (_needsModalEditor(node, target.field)) {
      // A collection has no inline value field; prefer its key when it has
      // one, otherwise the modal still exposes type changes.
      final field = node.isCollection && node.key != null
          ? JsonTreeEditField.key
          : target.field;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _controller.editingTarget != target) return;
        _controller.cancelEdit();
        _beginEdit(node, field, forceModal: true);
      });
      // addPostFrameCallback alone does not request a frame; make sure the
      // redirect runs even when beginEdit came from outside a frame.
      SchedulerBinding.instance.ensureVisualUpdate();
      return;
    }
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _expandedInlineEditor = false;
    _inlineNodeId = node.id;
    _inlineField = target.field;
    _inlineProvisional = _controller.provisionalNodeId == node.id;
    final storedPermission = _session.provisionalPermission;
    _provisionalPermission =
        _inlineProvisional && storedPermission is _ProvisionalPermission
        ? storedPermission
        : null;
    _inlineDirty = false;
    _draftKey = node.key ?? '';
    _draftValue = _initialDraftValue(node);
    _initialValueText = _draftValue;
    _inlineError = null;
    _syncInlineText(selectAll: true);
    _controller.revealNode(node);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inlineNodeId != node.id) return;
      if (_inlineFocus.canRequestFocus) _inlineFocus.requestFocus();
    });
    _requestRebuild();
    _setTransitionGuard(_tryLeaveInlineSession);
  }

  /// Clears the local session without touching the controller.
  ///
  /// Used when the tree switches to another controller or is disposed.
  /// [clearText] can be disabled when the shared text controller is still
  /// attached to a mounted field (for example mid-build), so its listeners are
  /// not notified during a build.
  void _resetInlineSession({bool clearText = true}) {
    _setTransitionGuard(null);
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _inlineNodeId = null;
    _inlineField = JsonTreeEditField.value;
    _expandedInlineEditor = false;
    _inlineProvisional = false;
    _provisionalPermission = null;
    _sessionState?.clearProvisionalPermission();
    _inlineDirty = false;
    _draftKey = '';
    _draftValue = '';
    _initialValueText = '';
    _inlineError = null;
    if (clearText) _inlineText.clear();
  }

  /// Initial draft text for [node].
  String _initialDraftValue(JsonNode node) {
    if (_inlineProvisional) return '';
    switch (node.kind) {
      case JsonNodeKind.string:
        return node.value as String;
      case JsonNodeKind.number:
      case JsonNodeKind.boolean:
        return '${node.exactValue}';
      case JsonNodeKind.nullValue:
        // Empty so the placeholder hint is visible; committing an unchanged
        // draft keeps the node as null.
        return '';
      case JsonNodeKind.circularReference:
      case JsonNodeKind.closingBracket:
        return '';
      case JsonNodeKind.object:
      case JsonNodeKind.array:
        return _controller.encodeNode(node);
    }
  }

  /// Loads the active draft into the shared text controller.
  void _syncInlineText({bool selectAll = false}) {
    final text = _inlineField == JsonTreeEditField.key
        ? _draftKey
        : _draftValue;
    _inlineText.value = TextEditingValue(
      text: text,
      selection: selectAll
          ? TextSelection(baseOffset: 0, extentOffset: text.length)
          : TextSelection.collapsed(offset: text.length),
    );
  }

  /// The node of the active session, or `null` once it disappeared.
  JsonNode? _nodeForInlineSession() {
    final id = _inlineNodeId;
    return id == null ? null : _controller.document.nodeById(id);
  }

  /// Handles every text change: update the draft, check it locally, then
  /// debounce the dry-run validation that catches duplicate keys and custom
  /// validator rejections.
  void _onInlineChanged(String text) {
    if (_inlineNodeId == null) return;
    _inlineDirty = true;
    if (_inlineField == JsonTreeEditField.key) {
      _draftKey = text;
    } else {
      _draftValue = text;
    }
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    final local = _localInlineError();
    if (local != _inlineError) {
      setState(() => _inlineError = local);
    }
    if (local != null) return;
    _inlineValidationTimer = Timer(
      const Duration(milliseconds: 150),
      _validateInlineDraft,
    );
  }

  /// Local parse check run on every keystroke.
  String? _localInlineError() {
    if (_inlineField != JsonTreeEditField.value) return null;
    final parsed = parseJsonInlineValue(
      text: _draftValue,
      node: _nodeForInlineSession(),
      typing: widget.options.valueTyping,
      strings: _strings,
      alwaysInfer: _inlineProvisional,
    );
    return parsed.error;
  }

  /// The edit the active draft would produce, or `null` when nothing changed.
  JsonEdit? _pendingInlineEdit(JsonNode node) {
    if (_inlineField == JsonTreeEditField.key) {
      if (node.key == null || _draftKey == node.key) return null;
      return JsonRenameKeyEdit(targetId: node.id, newKey: _draftKey);
    }
    final parsed = parseJsonInlineValue(
      text: _draftValue,
      node: node,
      typing: widget.options.valueTyping,
      strings: _strings,
      alwaysInfer: _inlineProvisional,
    );
    if (!parsed.isValid) return null;
    if (_draftValue == _initialValueText) return null;
    if (sameExactScalar(parsed.value, node.exactValue)) return null;
    return JsonSetValueEdit(targetId: node.id, value: parsed.value);
  }

  /// Debounced dry-run validation of the active draft.
  void _validateInlineDraft() {
    _inlineValidationTimer = null;
    if (!mounted) return;
    final node = _nodeForInlineSession();
    if (node == null) return;
    // A local parse error is authoritative and must not be cleared here.
    final local = _localInlineError();
    if (local != null) {
      if (_inlineError != local) setState(() => _inlineError = local);
      return;
    }
    final edit = _pendingInlineEdit(node);
    if (edit == null) {
      if (_inlineError != null) setState(() => _inlineError = null);
      return;
    }
    final result = _controller.validateEdit(edit);
    if (!mounted || _inlineNodeId != node.id) return;
    setState(() {
      _inlineError = result.isValid ? null : _validationMessage(result);
    });
  }

  /// Dry-run validation of the key draft, for Tab and commit.
  String? _keyValidationError(JsonNode node) {
    if (node.key == null || _draftKey == node.key) return null;
    final result = _controller.validateEdit(
      JsonRenameKeyEdit(targetId: node.id, newKey: _draftKey),
    );
    return result.isValid ? null : _validationMessage(result);
  }

  /// Localized message for a rejected validation.
  String _validationMessage(JsonEditValidationResult validation) {
    if (validation.source == JsonEditValidationSource.validator) {
      return validation.message ?? _strings.edit.errorRejectedByValidator;
    }
    return _strings.edit.errorMessage(
      validation.code ?? JsonEditErrorCode.rejectedByValidator,
    );
  }

  void _showInlineError(String message) {
    if (!mounted) return;
    setState(() => _inlineError = message);
  }

  /// Commits key and value drafts as one atomic edit (or one provisional
  /// insert commit).
  /// Validates the inline draft once for a guarded mode transition.
  ///
  /// Returns `true` when there is nothing to keep editing (no session, an
  /// untouched draft, or a valid commit). On validation failure the session,
  /// field text, and error stay open, the field is refocused, and the next
  /// blur (caused by the refused switch) is suppressed so the draft is
  /// never silently discarded by the competing blur handler.
  bool _tryLeaveInlineSession() {
    if (_inlineNodeId == null) return true;
    if (!_inlineDirty) {
      _finishInlineSession(restoreFocus: false);
      return true;
    }
    _commitInlineSession(focusResult: false);
    if (_inlineNodeId == null) return true;
    _suppressNextInlineBlur = true;
    _inlineFocus.requestFocus();
    return false;
  }

  void _commitInlineSession({bool focusResult = true}) {
    if (_endingInlineSession) return;
    if (_inlineNodeId == null) return;
    final node = _nodeForInlineSession();
    if (node == null) {
      _finishInlineSession();
      return;
    }

    final edits = <JsonEdit>[];
    if (node.key != null && _draftKey != node.key) {
      if (!_canEditAction(node, JsonEditAction.editKey)) {
        _showInlineError(_strings.edit.permissionRestricted);
        return;
      }
      final keyError = _keyValidationError(node);
      if (keyError != null) {
        _showInlineError(keyError);
        return;
      }
      edits.add(JsonRenameKeyEdit(targetId: node.id, newKey: _draftKey));
    }

    if (!node.isCollection || _inlineProvisional) {
      final parsed = parseJsonInlineValue(
        text: _draftValue,
        node: node,
        typing: widget.options.valueTyping,
        strings: _strings,
        alwaysInfer: _inlineProvisional,
      );
      if (!parsed.isValid) {
        _showInlineError(parsed.error!);
        return;
      }
      final changed =
          _draftValue != _initialValueText &&
          !sameExactScalar(parsed.value, node.exactValue);
      if (changed) {
        if (!_canEditAction(node, JsonEditAction.editValue)) {
          _showInlineError(_strings.edit.permissionRestricted);
          return;
        }
        final validation = _controller.validateEdit(
          JsonSetValueEdit(targetId: node.id, value: parsed.value),
        );
        if (!validation.isValid) {
          _showInlineError(_validationMessage(validation));
          return;
        }
        edits.add(JsonSetValueEdit(targetId: node.id, value: parsed.value));
      }
    }

    if (edits.isEmpty) {
      if (_inlineProvisional) {
        _commitProvisional(const [], focusResult: focusResult);
      } else {
        _finishInlineSession();
      }
      return;
    }
    if (_inlineProvisional) {
      _commitProvisional(edits, focusResult: focusResult);
      return;
    }
    final result = edits.length == 1
        ? _controller.applyEdit(edits.single)
        : _controller.applyEdits(edits);
    if (!result.applied) {
      _showInlineError(_validationMessage(result.validation));
      widget.onEditRejected?.call(result);
      return;
    }
    _finishInlineSession(restoreFocus: false);
    _reportCommitted(result, focusResult: focusResult);
  }

  /// Commits the provisional row together with [edits] as one undo step.
  void _commitProvisional(List<JsonEdit> edits, {bool focusResult = true}) {
    final permission = _provisionalPermission;
    if (permission == null) {
      _showInlineError(_strings.edit.permissionRestricted);
      return;
    }
    final permissionNode = _controller.document.nodeById(permission.nodeId);
    if (permissionNode == null ||
        !_canEditAction(permissionNode, permission.action)) {
      _showInlineError(_strings.edit.permissionRestricted);
      return;
    }
    final result = _controller.commitProvisionalInsert(edits);
    if (!result.applied) {
      _showInlineError(_validationMessage(result.validation));
      widget.onEditRejected?.call(result);
      return;
    }
    _finishInlineSession(restoreFocus: false);
    _reportCommitted(result, focusResult: focusResult);
  }

  /// Reports a committed inline edit, optionally moving focus to its node.
  void _reportCommitted(JsonEditResult result, {required bool focusResult}) {
    if (focusResult) {
      _handleEditResult(
        result,
        successMessage: _strings.edit.updatedAnnouncement,
      );
    } else {
      _reportStatus(_strings.edit.updatedAnnouncement);
    }
  }

  /// Ends the session, discarding an uncommitted provisional insert.
  void _finishInlineSession({bool restoreFocus = true}) {
    _setTransitionGuard(null);
    _endingInlineSession = true;
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _inlineNodeId = null;
    _inlineError = null;
    _expandedInlineEditor = false;
    _inlineProvisional = false;
    _provisionalPermission = null;
    _session.clearProvisionalPermission();
    _inlineDirty = false;
    _controller.cancelEdit();
    _endingInlineSession = false;
    if (mounted) setState(() {});
    if (restoreFocus) _restoreTreeFocus();
  }

  Future<void> _pickColorForNode(JsonNode node, JsonTreeHexColor hex) =>
      _pickValueForNode(node, () => _pickHex(hex));

  Future<void> _pickColorForInlineEdit(JsonTreeHexColor hex) =>
      _pickDraftValue(() => _pickHex(hex));

  Future<String?> _pickHex(JsonTreeHexColor hex) async {
    final picked = await showJsonTreeColorPicker(
      context,
      initialColor: hex.color,
      hasAlpha: hex.hasAlpha,
      style: _style,
      strings: _strings,
    );
    return picked == null
        ? null
        : formatJsonTreeHexColor(picked, digits: hex.digits);
  }

  Future<String?> _pickDateTime(JsonEditorDateTime initial) =>
      showJsonEditorDateTimePicker(
        context,
        initial: initial,
        style: _style,
        strings: _strings,
      );

  Future<void> _pickValueForNode(
    JsonNode node,
    Future<String?> Function() pick,
  ) async {
    if (!mounted || widget.readOnly) return;
    final document = _documentController;
    final generation = document.loadGeneration;
    final original = document.nodeById(node.id);
    if (original == null || original.value != node.value) return;
    if (!_canEditAction(original, JsonEditAction.editValue)) return;
    final picked = await pick();
    if (picked == null ||
        !mounted ||
        widget.readOnly ||
        !identical(document, _documentController) ||
        document.loadGeneration != generation) {
      return;
    }
    final updated = document.nodeById(node.id);
    if (updated == null ||
        updated.value != original.value ||
        picked == updated.value ||
        !_canEditAction(updated, JsonEditAction.editValue)) {
      return;
    }
    final result = _controller.applyEdit(
      JsonSetValueEdit(targetId: node.id, value: picked),
    );
    if (!result.applied) {
      _showNotice(_validationMessage(result.validation));
      widget.onEditRejected?.call(result);
      return;
    }
    _reportCommitted(result, focusResult: false);
  }

  Future<void> _pickDraftValue(Future<String?> Function() pick) async {
    final target = _inlineNodeId;
    final field = _inlineField;
    final value = _draftValue;
    if (!mounted || widget.readOnly || target == null) return;
    _suppressNextInlineBlur = true;
    final picked = await pick();
    if (!mounted ||
        widget.readOnly ||
        _inlineNodeId != target ||
        _inlineField != field ||
        _draftValue != value) {
      return;
    }
    if (picked != null) {
      _onInlineChanged(picked);
      _syncInlineText(selectAll: false);
      setState(() {});
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inlineNodeId != target || _inlineField != field) return;
      if (_inlineFocus.canRequestFocus) _inlineFocus.requestFocus();
    });
  }

  void _toggleExpandedInlineEditor() {
    if (_inlineNodeId == null) return;
    _suppressNextInlineBlur = true;
    setState(() => _expandedInlineEditor = !_expandedInlineEditor);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inlineNodeId == null) return;
      if (_inlineFocus.canRequestFocus) _inlineFocus.requestFocus();
    });
  }

  Widget _buildInlineEditToolbar(BuildContext context, JsonNode editingNode) {
    final style = _style;
    final strings = _strings;
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final barSize = JsonEditorButtonSize.forBar(context, style: style);
    final resolvedBarPadding = chrome.barPadding.resolve(
      Directionality.of(context),
    );
    final barHeight = math.max(
      32.0,
      barSize.metrics.height + resolvedBarPadding.vertical,
    );
    final accent = style.palette.focusRing;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final muted = foreground.withValues(alpha: 0.65);
    final path = _documentController.document.formatPath(editingNode);
    final badgeLabel = _inlineField == JsonTreeEditField.key
        ? strings.edit.editKey
        : strings.edit.typeName(editingNode.kind);
    final fontFamily = style.keyTextStyle.fontFamily;
    final pathStyle = TextStyle(
      fontFamily: fontFamily,
      fontSize: chrome.fontSize,
      fontWeight: FontWeight.w500,
      color: foreground,
    );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _suppressNextInlineBlur = true,
      child: Container(
        height: barHeight,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.08),
          border: Border(
            bottom: BorderSide(color: foreground.withValues(alpha: 0.14)),
          ),
        ),
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: resolvedBarPadding.left,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >
                widget.narrowLayoutBreakpoint *
                    MediaQuery.textScalerOf(context).scale(14) /
                    14;
            return Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: Tooltip(
                            message: path,
                            child: Text(
                              path,
                              textDirection: TextDirection.ltr,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: pathStyle,
                            ),
                          ),
                        ),
                      ),
                      if (wide)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: foreground.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                badgeLabel,
                                style: TextStyle(
                                  fontFamily: fontFamily,
                                  fontSize: chrome.secondaryFontSize,
                                  color: muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_inlineField == JsonTreeEditField.value) ...[
                  if (parseJsonTreeHexColor(_draftValue) case final hex?) ...[
                    JsonEditorIconButton(
                      key: const ValueKey('jsonTreeEditColorPicker'),
                      icon: style.icons.colorPicker,
                      tooltip: strings.edit.pickColor,
                      size: barSize,
                      onPressed: () => unawaited(_pickColorForInlineEdit(hex)),
                      style: style,
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (JsonEditorDateTime.tryParse(_draftValue)
                      case final dateTime?) ...[
                    JsonEditorIconButton(
                      key: const ValueKey('jsonTreeEditDateTimePicker'),
                      icon: style.icons.dateTimePicker,
                      tooltip: strings.edit.pickDateTime,
                      size: barSize,
                      onPressed: () => unawaited(
                        _pickDraftValue(() => _pickDateTime(dateTime)),
                      ),
                      style: style,
                    ),
                    const SizedBox(width: 4),
                  ],
                  JsonEditorIconButton(
                    key: const ValueKey('jsonTreeExpandEditor'),
                    icon: _expandedInlineEditor
                        ? Icons.close_fullscreen_rounded
                        : Icons.open_in_full_rounded,
                    tooltip: _expandedInlineEditor
                        ? strings.collapseEditor
                        : strings.expandEditor,
                    size: barSize,
                    onPressed: _toggleExpandedInlineEditor,
                    style: style,
                  ),
                  const SizedBox(width: 4),
                ],
                JsonEditorButton(
                  key: const ValueKey('jsonTreeEditCancel'),
                  icon: Icons.close_rounded,
                  label: strings.edit.cancel,
                  tooltip: strings.edit.cancel,
                  size: barSize,
                  labelMode: wide
                      ? JsonEditorButtonLabelMode.always
                      : JsonEditorButtonLabelMode.never,
                  onPressed: _finishInlineSession,
                  style: style,
                ),
                const SizedBox(width: 4),
                JsonEditorButton(
                  key: const ValueKey('jsonTreeEditApply'),
                  icon: Icons.check_rounded,
                  label: strings.edit.apply,
                  tooltip: strings.edit.apply,
                  size: barSize,
                  labelMode: wide
                      ? JsonEditorButtonLabelMode.always
                      : JsonEditorButtonLabelMode.never,
                  variant: JsonEditorButtonVariant.primary,
                  onPressed: _commitInlineSession,
                  style: style,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildExpandedInlineEditor(
    BuildContext context,
    JsonNode editingNode,
  ) {
    final style = _style;
    final strings = _strings;
    final accent = style.palette.focusRing;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final errorColor =
        style.palette.error ?? Theme.of(context).colorScheme.error;
    final path = _documentController.document.formatPath(editingNode);

    return Padding(
      padding: const EdgeInsets.all(6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 200),
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent) return KeyEventResult.ignored;
            if (event.logicalKey == LogicalKeyboardKey.escape) {
              _finishInlineSession();
              return KeyEventResult.handled;
            }
            if ((event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
                (HardwareKeyboard.instance.isControlPressed ||
                    HardwareKeyboard.instance.isMetaPressed)) {
              _commitInlineSession();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Semantics(
            label: strings.edit.editValueOf(path),
            child: TextField(
              key: const ValueKey('jsonTreeExpandedField'),
              controller: _inlineText,
              focusNode: _inlineFocus,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              smartQuotesType: SmartQuotesType.disabled,
              smartDashesType: SmartDashesType.disabled,
              minLines: 3,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              style: TextStyle(
                fontFamily: style.keyTextStyle.fontFamily,
                fontSize: style.metrics.fontSize,
                color: foreground,
              ),
              cursorColor: accent,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: accent.withValues(alpha: 0.06),
                border: InputBorder.none,
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(
                    color: _inlineError == null ? accent : errorColor,
                    width: 1.5,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
              ),
              onChanged: _onInlineChanged,
            ),
          ),
        ),
      ),
    );
  }

  KeyEventResult _onInlineKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.tab) {
      return _onInlineTab(shift: HardwareKeyboard.instance.isShiftPressed);
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      // Enter may only confirm an IME composition here; committing now would
      // cut a CJK candidate in half.
      final composing = _inlineText.value.composing;
      if (composing.isValid && !composing.isCollapsed) {
        return KeyEventResult.ignored;
      }
      _commitInlineSession();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _finishInlineSession();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Tab moves key → value without committing; Shift+Tab moves back.
  ///
  /// Tab from the value field (or from a key that has no value editor) commits.
  KeyEventResult _onInlineTab({required bool shift}) {
    final node = _nodeForInlineSession();
    if (shift) {
      if (_inlineField == JsonTreeEditField.value &&
          node != null &&
          node.key != null) {
        _switchInlineField(JsonTreeEditField.key);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (_inlineField == JsonTreeEditField.key) {
      if (node == null) return KeyEventResult.handled;
      final error = _keyValidationError(node);
      if (error != null) {
        _showInlineError(error);
        return KeyEventResult.handled;
      }
      if (_canEditValueInline(node)) {
        _switchInlineField(JsonTreeEditField.value);
        return KeyEventResult.handled;
      }
    }
    _commitInlineSession();
    return KeyEventResult.handled;
  }

  /// Whether [node] exposes a value field in the inline editor.
  bool _canEditValueInline(JsonNode node) =>
      _inlineProvisional || !node.isCollection;

  void _switchInlineField(JsonTreeEditField field) {
    if (_inlineField == field) return;
    _inlineValidationTimer?.cancel();
    _inlineValidationTimer = null;
    _inlineField = field;
    _inlineError = null;
    _syncInlineText();
    setState(() {});
  }

  /// Whether the app is not in the foreground (for example while the user
  /// Alt-Tabs away).
  ///
  /// Focus loss in that state must never commit or discard the inline draft;
  /// the session resumes when the window comes back.
  bool get _appIsInactive {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle != null && lifecycle != AppLifecycleState.resumed;
  }

  /// Handles focus leaving the inline field.
  ///
  /// Deferred one frame so a field switch (which reparents the same text field)
  /// never looks like a blur. On a real blur a valid draft commits and an
  /// invalid one is discarded with an announcement, so focus is never trapped.
  /// Blur caused by window deactivation is ignored entirely.
  void _onInlineFocusChanged() {
    if (_inlineFocus.hasFocus) return;
    if (_endingInlineSession || _inlineNodeId == null) return;
    if (_appIsInactive) return;
    final nodeId = _inlineNodeId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inlineNodeId != nodeId) return;
      if (_suppressNextInlineBlur) {
        _suppressNextInlineBlur = false;
        return;
      }
      if (_inlineFocus.hasFocus) return;
      // The enum dropdown menu owns focus while open; the field is
      // refocused when it closes, so do not commit on this blur.
      if (_inlineEnumMenuOpen) return;
      if (_appIsInactive) return;
      _handleInlineBlur();
    });
  }

  void _handleInlineBlur() {
    if (_inlineProvisional && !_inlineDirty) {
      // An untouched placeholder insert disappears without an undo entry or a
      // dirty flag; only explicit Enter commits it.
      _finishInlineSession(restoreFocus: false);
      return;
    }
    final node = _nodeForInlineSession();
    final error =
        _inlineError ??
        _localInlineError() ??
        (node == null ? null : _keyValidationError(node));
    if (error == null) {
      // The pointer already moved focus elsewhere (for example into a context
      // menu), so committing must not pull focus back to the row.
      _commitInlineSession(focusResult: false);
      return;
    }
    _showNotice(error);
    _finishInlineSession(restoreFocus: false);
  }

  bool get _isApplePlatform {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
  }

  SingleActivator _platformShortcut(
    LogicalKeyboardKey key, {
    bool shift = false,
  }) {
    final apple = _isApplePlatform;
    return SingleActivator(key, meta: apple, control: !apple, shift: shift);
  }

  /// Whether an edit session can start for [field] of [node].
  bool _canBeginEdit(JsonNode node, JsonTreeEditField field) {
    if (widget.readOnly) return false;
    final canEditKey =
        node.key != null && _canEditAction(node, JsonEditAction.editKey);
    if (field == JsonTreeEditField.key) return canEditKey;
    if (node.isCollection) {
      return canEditKey || _canEditAction(node, JsonEditAction.changeType);
    }
    return _canEditAction(node, JsonEditAction.editValue) ||
        _canEditAction(node, JsonEditAction.changeType) ||
        canEditKey;
  }

  /// Editing shortcuts for the focused row.
  ///
  /// Returns [KeyEventResult.ignored] while an inline editor is active so a
  /// `TextField` keeps every key, and for every shortcut whose action is not
  /// allowed so a key that does nothing is never swallowed.
  KeyEventResult _onEditKey(JsonNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (controller.isEditing) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final ctrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    final shift = keyboard.isShiftPressed;

    if (key == LogicalKeyboardKey.enter && keyboard.isAltPressed) {
      final field = _defaultEditField(node);
      if (!_canBeginEdit(node, field)) return KeyEventResult.ignored;
      _beginEdit(node, field, forceModal: true);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyZ) {
      if (shift ? !controller.canRedo : !controller.canUndo) {
        return KeyEventResult.ignored;
      }
      shift ? _redo() : _undo();
      return KeyEventResult.handled;
    }
    if (!_isApplePlatform &&
        keyboard.isControlPressed &&
        key == LogicalKeyboardKey.keyY) {
      if (!controller.canRedo) return KeyEventResult.ignored;
      _redo();
      return KeyEventResult.handled;
    }
    final targets = _editTargetsFor(node);
    if (key == LogicalKeyboardKey.delete ||
        (_isApplePlatform && !ctrl && key == LogicalKeyboardKey.backspace)) {
      if (!_canEditTargets(targets, JsonEditAction.remove)) {
        return KeyEventResult.ignored;
      }
      _removeNode(node);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyD) {
      if (!_canEditTargets(targets, JsonEditAction.duplicate)) {
        return KeyEventResult.ignored;
      }
      _duplicateNode(node);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyX) {
      if (!_canEditTargets(targets, JsonEditAction.cut)) {
        return KeyEventResult.ignored;
      }
      unawaited(_cutNode(node));
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyV) {
      if (!_canEditAction(node, JsonEditAction.paste)) {
        return KeyEventResult.ignored;
      }
      unawaited(_pasteNode(node, inside: false));
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.enter) {
      final action = shift
          ? JsonEditAction.insertBefore
          : JsonEditAction.insertAfter;
      if (!_canEditAction(node, action)) return KeyEventResult.ignored;
      shift ? _insertNode(node, before: true) : _insertNode(node);
      return KeyEventResult.handled;
    }
    if (keyboard.isAltPressed &&
        !ctrl &&
        !shift &&
        (key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown)) {
      return _moveNodeBy(node, down: key == LogicalKeyboardKey.arrowDown)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.insert) {
      if (!_canEditAction(node, JsonEditAction.insertAfter)) {
        return KeyEventResult.ignored;
      }
      _insertNode(node);
      return KeyEventResult.handled;
    }
    if (!ctrl &&
        !shift &&
        key == LogicalKeyboardKey.space &&
        node.kind == JsonNodeKind.boolean) {
      if (!_canEditAction(node, JsonEditAction.editValue)) {
        return KeyEventResult.ignored;
      }
      _toggleBoolean(node);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------------
  // Context menu
  // ---------------------------------------------------------------------

  JsonTreeRowData _rowDataFor(
    JsonNode node, {
    JsonTreeContextMenuTarget target = JsonTreeContextMenuTarget.row,
  }) {
    final isSelected = controller.isSelected(node);
    return JsonTreeRowData(
      node: node,
      isExpanded: controller.isExpanded(node),
      isCurrentMatch: false,
      isSelected: isSelected,
      isPartiallySelected: !isSelected && controller.isPartiallySelected(node),
      hasKeyboardFocus: _activeId.value == node.id,
      isHovered: false,
      hasSearchQuery: controller.hasSearchQuery,
      searchRegExp: controller.searchRegExp,
      matchColor:
          _style.palette.matchFill ??
          Theme.of(context).colorScheme.primaryContainer,
      matchTextColor: _style.palette.matchText,
      style: _style,
      strings: _strings,
      format: widget.options.format,
      contextMenuTarget: target,
    );
  }

  List<JsonTreeContextMenuItem> _menuItemsFor(
    JsonNode node, {
    JsonTreeContextMenuTarget target = JsonTreeContextMenuTarget.row,
  }) {
    // The default menu already includes the edit entries when editable, so a
    // host builder returning `const []` suppresses the whole menu and `null`
    // falls back to everything.
    final defaults = switch (target) {
      JsonTreeContextMenuTarget.key => _keyMenuItems(node),
      JsonTreeContextMenuTarget.value => _valueMenuItems(node),
      JsonTreeContextMenuTarget.object => _collectionMenuItems(
        node,
        isObject: true,
      ),
      JsonTreeContextMenuTarget.array => _collectionMenuItems(
        node,
        isObject: false,
      ),
      JsonTreeContextMenuTarget.row => <JsonTreeContextMenuItem>[
        if (!widget.readOnly) ..._editMenuItems(node),
        ..._viewerMenuItems(node),
      ],
    };
    return widget.options.contextMenuBuilder?.call(
          context,
          node,
          _rowDataFor(node, target: target),
          defaults,
        ) ??
        defaults;
  }

  List<JsonTreeContextMenuItem> _cleanMenuItems(
    List<JsonTreeContextMenuItem> items,
  ) {
    final cleaned = <JsonTreeContextMenuItem>[];
    for (final item in items) {
      if (item.isDivider) {
        if (cleaned.isEmpty || cleaned.last.isDivider) continue;
      }
      cleaned.add(item);
    }
    if (cleaned.isNotEmpty && cleaned.last.isDivider) {
      cleaned.removeLast();
    }
    return cleaned;
  }

  JsonTreeContextMenuItem _copyPathMenuItem(JsonNode node) {
    if (widget.options.copyPathFormats.length == 1) {
      return JsonTreeContextMenuItem(
        label: _strings.copyPath,
        icon: _style.icons.copyPath,
        onSelected: () => _copyPath(node),
      );
    }
    return JsonTreeContextMenuItem(
      label: _strings.copyPath,
      icon: _style.icons.copyPath,
      children: [
        for (final format in widget.options.copyPathFormats)
          JsonTreeContextMenuItem(
            label: _copyPathLabel(format),
            onSelected: () => _copyPath(node, format),
          ),
      ],
    );
  }

  List<JsonTreeContextMenuItem> _keyMenuItems(JsonNode node) {
    final strings = _strings;
    final edit = strings.edit;
    final icons = _style.icons;
    return _cleanMenuItems([
      if (!widget.readOnly && _canEditAction(node, JsonEditAction.editKey))
        JsonTreeContextMenuItem(
          label: edit.editKey,
          icon: icons.edit,
          shortcut: const SingleActivator(LogicalKeyboardKey.f2),
          onSelected: () => _beginEdit(node, JsonTreeEditField.key),
        ),
      if (node.key != null)
        JsonTreeContextMenuItem(
          label: strings.copyKey,
          icon: icons.copyValue,
          onSelected: () => _copyKey(node),
        ),
      if (!node.isRangeChunk) _copyPathMenuItem(node),
      if (!widget.readOnly) ...[
        const JsonTreeContextMenuItem.divider(),
        if (_canEditAction(node, JsonEditAction.duplicate))
          JsonTreeContextMenuItem(
            label: edit.duplicate,
            icon: icons.duplicate,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyD),
            onSelected: () => _duplicateNode(node),
          ),
        ..._moveMenuItems(node),
        if (_canEditAction(node, JsonEditAction.remove))
          JsonTreeContextMenuItem(
            label: edit.remove,
            icon: icons.remove,
            shortcut: const SingleActivator(LogicalKeyboardKey.delete),
            isDestructive: true,
            onSelected: () => _removeNode(node),
          ),
      ],
    ]);
  }

  List<JsonTreeContextMenuItem> _valueMenuItems(JsonNode node) {
    final strings = _strings;
    final edit = strings.edit;
    final icons = _style.icons;
    if (widget.readOnly) {
      return _cleanMenuItems([
        JsonTreeContextMenuItem(
          label: node.isCircularReference
              ? strings.copyJson
              : strings.copyValue,
          icon: icons.copyValue,
          onSelected: () => _copyValue(node),
        ),
        if (!node.isCollection && !node.isCircularReference)
          JsonTreeContextMenuItem(
            label: strings.showFullValue,
            icon: icons.showFullValue,
            onSelected: () => unawaited(_showFullValue(node)),
          ),
        if (!node.isRangeChunk) _copyPathMenuItem(node),
      ]);
    }
    return _cleanMenuItems([
      if (!node.isCollection && _canEditAction(node, JsonEditAction.editValue))
        JsonTreeContextMenuItem(
          label: edit.editValue,
          icon: icons.edit,
          shortcut: const SingleActivator(LogicalKeyboardKey.enter),
          onSelected: () => _beginEdit(node, JsonTreeEditField.value),
        ),
      if (!node.isCollection &&
          _canEditAction(node, JsonEditAction.editValue) &&
          node.kind == JsonNodeKind.string)
        if (parseJsonTreeHexColor(node.value as String) case final hex?)
          JsonTreeContextMenuItem(
            label: edit.pickColor,
            icon: icons.colorPicker,
            onSelected: () => unawaited(_pickColorForNode(node, hex)),
          ),
      if (!node.isCollection &&
          _canEditAction(node, JsonEditAction.editValue) &&
          node.kind == JsonNodeKind.string)
        if (JsonEditorDateTime.tryParse(node.value as String)
            case final dateTime?)
          JsonTreeContextMenuItem(
            label: edit.pickDateTime,
            icon: icons.dateTimePicker,
            onSelected: () => unawaited(
              _pickValueForNode(node, () => _pickDateTime(dateTime)),
            ),
          ),
      if (_canEditAction(node, JsonEditAction.changeType))
        JsonTreeContextMenuItem(
          label: edit.changeType,
          icon: icons.changeType,
          children: _changeTypeMenuItems(node),
        ),
      if (!node.isCollection && !node.isCircularReference)
        JsonTreeContextMenuItem(
          label: strings.showFullValue,
          icon: icons.showFullValue,
          onSelected: () => unawaited(_showFullValue(node)),
        ),
      const JsonTreeContextMenuItem.divider(),
      if (_canEditAction(node, JsonEditAction.cut))
        JsonTreeContextMenuItem(
          label: edit.cut,
          icon: icons.cut,
          shortcut: _platformShortcut(LogicalKeyboardKey.keyX),
          onSelected: () => unawaited(_cutNode(node)),
        ),
      JsonTreeContextMenuItem(
        label: strings.copyValue,
        icon: icons.copyValue,
        shortcut: _platformShortcut(LogicalKeyboardKey.keyC),
        onSelected: () => _copyValue(node),
      ),
      if (_canEditAction(node, JsonEditAction.paste))
        JsonTreeContextMenuItem(
          label: edit.paste,
          icon: icons.paste,
          shortcut: _platformShortcut(LogicalKeyboardKey.keyV),
          onSelected: () => unawaited(_pasteNode(node, inside: false)),
        ),
      const JsonTreeContextMenuItem.divider(),
      if (!node.isRangeChunk) _copyPathMenuItem(node),
    ]);
  }

  List<JsonTreeContextMenuItem> _collectionMenuItems(
    JsonNode node, {
    required bool isObject,
  }) {
    final strings = _strings;
    final edit = strings.edit;
    final icons = _style.icons;
    if (widget.readOnly) {
      return _cleanMenuItems([
        JsonTreeContextMenuItem(
          label: strings.copyJson,
          icon: icons.copyValue,
          onSelected: () => _copyValue(node),
        ),
        if (!node.isRangeChunk) _copyPathMenuItem(node),
        if (_canExportCsv(node)) _exportCsvMenuItem(node),
        if (node.isCollection && !node.isRangeChunk) ...[
          const JsonTreeContextMenuItem.divider(),
          JsonTreeContextMenuItem(
            label: strings.expandSubtree,
            icon: icons.expandSubtree,
            onSelected: () => controller.expandSubtree(node),
          ),
          JsonTreeContextMenuItem(
            label: strings.collapseSubtree,
            icon: icons.collapseSubtree,
            onSelected: () => controller.collapseSubtree(node),
          ),
        ],
      ]);
    }
    return _cleanMenuItems([
      if (_canEditAction(node, JsonEditAction.insertInside))
        JsonTreeContextMenuItem(
          label: isObject ? edit.insertProperty : edit.insertItem,
          icon: icons.insertInside,
          onSelected: () => _insertNode(node, inside: true),
        ),
      if (_canEditAction(node, JsonEditAction.paste))
        JsonTreeContextMenuItem(
          label: edit.pasteInside,
          icon: icons.paste,
          onSelected: () => unawaited(_pasteNode(node, inside: true)),
        ),
      if (_canEditAction(node, JsonEditAction.changeType))
        JsonTreeContextMenuItem(
          label: edit.changeType,
          icon: icons.changeType,
          children: _changeTypeMenuItems(node),
        ),
      if (_canEditAction(node, JsonEditAction.sort))
        JsonTreeContextMenuItem(
          label: edit.sort,
          icon: icons.sort,
          children: [
            if (isObject) ...[
              JsonTreeContextMenuItem(
                label: edit.sortKeysAscending,
                onSelected: () => _sortNode(node, mode: JsonSortMode.byKeys),
              ),
              JsonTreeContextMenuItem(
                label: edit.sortKeysDescending,
                onSelected: () => _sortNode(
                  node,
                  mode: JsonSortMode.byKeys,
                  descending: true,
                ),
              ),
            ],
            JsonTreeContextMenuItem(
              label: edit.sortValuesAscending,
              onSelected: () => _sortNode(node, mode: JsonSortMode.byValues),
            ),
            JsonTreeContextMenuItem(
              label: edit.sortValuesDescending,
              onSelected: () => _sortNode(
                node,
                mode: JsonSortMode.byValues,
                descending: true,
              ),
            ),
          ],
        ),
      if (_canEditAction(node, JsonEditAction.transform))
        JsonTreeContextMenuItem(
          label: edit.transform,
          icon: icons.transform,
          onSelected: () => unawaited(_transformNode(node)),
        ),
      if (_canEditAction(node, JsonEditAction.extractSubtree))
        JsonTreeContextMenuItem(
          label: edit.extractSubtree,
          icon: icons.extractSubtree,
          onSelected: () => _extractNode(node),
        ),
      const JsonTreeContextMenuItem.divider(),
      if (node.isCollection && !node.isRangeChunk) ...[
        JsonTreeContextMenuItem(
          label: strings.expandSubtree,
          icon: icons.expandSubtree,
          onSelected: () => controller.expandSubtree(node),
        ),
        JsonTreeContextMenuItem(
          label: strings.collapseSubtree,
          icon: icons.collapseSubtree,
          onSelected: () => controller.collapseSubtree(node),
        ),
        const JsonTreeContextMenuItem.divider(),
      ],
      JsonTreeContextMenuItem(
        label: strings.copyJson,
        icon: icons.copyValue,
        shortcut: _platformShortcut(LogicalKeyboardKey.keyC),
        onSelected: () => _copyValue(node),
      ),
      if (!node.isRangeChunk) _copyPathMenuItem(node),
      if (_canExportCsv(node)) _exportCsvMenuItem(node),
      const JsonTreeContextMenuItem.divider(),
      if (_canEditAction(node, JsonEditAction.duplicate))
        JsonTreeContextMenuItem(
          label: edit.duplicate,
          icon: icons.duplicate,
          shortcut: _platformShortcut(LogicalKeyboardKey.keyD),
          onSelected: () => _duplicateNode(node),
        ),
      ..._moveMenuItems(node),
      if (_canEditAction(node, JsonEditAction.cut))
        JsonTreeContextMenuItem(
          label: edit.cut,
          icon: icons.cut,
          shortcut: _platformShortcut(LogicalKeyboardKey.keyX),
          onSelected: () => unawaited(_cutNode(node)),
        ),
      if (_canEditAction(node, JsonEditAction.remove))
        JsonTreeContextMenuItem(
          label: edit.remove,
          icon: icons.remove,
          shortcut: const SingleActivator(LogicalKeyboardKey.delete),
          isDestructive: true,
          onSelected: () => _removeNode(node),
        ),
    ]);
  }

  /// Converts a public context-menu item to the shared menu's item type,
  /// preserving label, icon, enablement, destructive styling, shortcut,
  /// and nested submenus.
  JsonEditorMenuItem _sharedMenuItem(JsonTreeContextMenuItem item) {
    if (item.isDivider) return const JsonEditorMenuItem.divider();
    return JsonEditorMenuItem(
      label: item.label,
      onInvoke: item.onSelected,
      icon: item.icon,
      enabled: item.enabled,
      destructive: item.isDestructive,
      shortcut: item.shortcut,
      children: [for (final child in item.children) _sharedMenuItem(child)],
    );
  }

  List<JsonTreeContextMenuItem> _editMenuItems(JsonNode node) {
    final strings = _strings;
    final edit = strings.edit;
    final icons = _style.icons;
    final multi = _isMultiSelection(node);
    final count = controller.selectionCount;
    final items = <JsonTreeContextMenuItem>[];

    void addDividerIfNeeded() {
      if (items.isEmpty || items.last.isDivider) return;
      items.add(const JsonTreeContextMenuItem.divider());
    }

    if (!multi && !node.isClosingBracket) {
      if (_canEditAction(node, JsonEditAction.editKey)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.editKey,
            icon: icons.edit,
            shortcut: const SingleActivator(LogicalKeyboardKey.f2),
            onSelected: () => _beginEdit(node, JsonTreeEditField.key),
          ),
        );
      }
      if (!node.isCollection &&
          _canEditAction(node, JsonEditAction.editValue)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.editValue,
            icon: icons.edit,
            shortcut: const SingleActivator(LogicalKeyboardKey.enter),
            onSelected: () => _beginEdit(node, JsonTreeEditField.value),
          ),
        );
        if (node.kind == JsonNodeKind.string) {
          final hex = parseJsonTreeHexColor(node.value as String);
          if (hex != null) {
            items.add(
              JsonTreeContextMenuItem(
                label: edit.pickColor,
                icon: icons.colorPicker,
                onSelected: () => unawaited(_pickColorForNode(node, hex)),
              ),
            );
          }
          final dateTime = JsonEditorDateTime.tryParse(node.value as String);
          if (dateTime != null) {
            items.add(
              JsonTreeContextMenuItem(
                label: edit.pickDateTime,
                icon: icons.dateTimePicker,
                onSelected: () => unawaited(
                  _pickValueForNode(node, () => _pickDateTime(dateTime)),
                ),
              ),
            );
          }
        }
      }
      if (_canEditAction(node, JsonEditAction.changeType)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.changeType,
            icon: icons.changeType,
            children: _changeTypeMenuItems(node),
          ),
        );
      }
      addDividerIfNeeded();
    }

    if (!multi) {
      final insertItems = <JsonTreeContextMenuItem>[
        if (node.depth > 0 && _canEditAction(node, JsonEditAction.insertBefore))
          JsonTreeContextMenuItem(
            label: edit.insertBefore,
            icon: icons.insertBefore,
            onSelected: () => _insertNode(node, before: true),
          ),
        if (node.depth > 0 && _canEditAction(node, JsonEditAction.insertAfter))
          JsonTreeContextMenuItem(
            label: edit.insertAfter,
            icon: icons.insertAfter,
            onSelected: () => _insertNode(node),
          ),
        if ((node.isCollection || node.isClosingBracket) &&
            _canEditAction(node, JsonEditAction.insertInside))
          JsonTreeContextMenuItem(
            label: edit.insertInside,
            icon: icons.insertInside,
            onSelected: () => _insertNode(node, inside: true),
          ),
      ];
      if (insertItems.isNotEmpty) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.insert,
            icon: icons.insert,
            children: insertItems,
          ),
        );
      }
      if (_canEditAction(node, JsonEditAction.duplicate)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.duplicate,
            icon: icons.duplicate,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyD),
            onSelected: () => _duplicateNode(node),
          ),
        );
      }
      if (_canEditAction(node, JsonEditAction.sort)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.sort,
            icon: icons.sort,
            children: [
              if (node.isObject) ...[
                JsonTreeContextMenuItem(
                  label: edit.sortKeysAscending,
                  onSelected: () => _sortNode(node, mode: JsonSortMode.byKeys),
                ),
                JsonTreeContextMenuItem(
                  label: edit.sortKeysDescending,
                  onSelected: () => _sortNode(
                    node,
                    mode: JsonSortMode.byKeys,
                    descending: true,
                  ),
                ),
              ],
              JsonTreeContextMenuItem(
                label: edit.sortValuesAscending,
                onSelected: () => _sortNode(node, mode: JsonSortMode.byValues),
              ),
              JsonTreeContextMenuItem(
                label: edit.sortValuesDescending,
                onSelected: () => _sortNode(
                  node,
                  mode: JsonSortMode.byValues,
                  descending: true,
                ),
              ),
            ],
          ),
        );
      }
      if (_canEditAction(node, JsonEditAction.transform)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.transform,
            icon: icons.transform,
            onSelected: () => unawaited(_transformNode(node)),
          ),
        );
      }
      if (_canEditAction(node, JsonEditAction.extractSubtree)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.extractSubtree,
            icon: icons.extractSubtree,
            onSelected: () => _extractNode(node),
          ),
        );
      }
      if (_canEditAction(node, JsonEditAction.remove)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.remove,
            icon: icons.remove,
            shortcut: const SingleActivator(LogicalKeyboardKey.delete),
            isDestructive: true,
            onSelected: () => _removeNode(node),
          ),
        );
      }
      addDividerIfNeeded();
    }

    if (multi) {
      if (_canEditSelection(JsonEditAction.duplicate)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.duplicateMultiple(count),
            icon: icons.duplicate,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyD),
            onSelected: () => _duplicateNode(node),
          ),
        );
      }
      items.addAll(_moveMenuItems(node));
      if (_canEditSelection(JsonEditAction.remove)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.removeMultiple(count),
            icon: icons.remove,
            shortcut: const SingleActivator(LogicalKeyboardKey.delete),
            isDestructive: true,
            onSelected: () => _removeNode(node),
          ),
        );
      }
      if (_canEditSelection(JsonEditAction.cut)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.cutMultiple(count),
            icon: icons.cut,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyX),
            onSelected: () => unawaited(_cutNode(node)),
          ),
        );
      }
      items.add(
        JsonTreeContextMenuItem(
          label: edit.copy,
          icon: icons.copySelected,
          shortcut: _platformShortcut(LogicalKeyboardKey.keyC),
          onSelected: () => _copyNode(node),
        ),
      );
    } else {
      if (_canEditAction(node, JsonEditAction.cut)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.cut,
            icon: icons.cut,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyX),
            onSelected: () => unawaited(_cutNode(node)),
          ),
        );
      }
      if (!node.isClosingBracket) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.copy,
            icon: icons.copyValue,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyC),
            onSelected: () => _copyNode(node),
          ),
        );
      }
      if (_canEditAction(node, JsonEditAction.paste)) {
        items.add(
          JsonTreeContextMenuItem(
            label: edit.paste,
            icon: icons.paste,
            shortcut: _platformShortcut(LogicalKeyboardKey.keyV),
            onSelected: () => unawaited(_pasteNode(node, inside: false)),
          ),
        );
        if (node.isCollection || node.isClosingBracket) {
          items.add(
            JsonTreeContextMenuItem(
              label: edit.pasteInside,
              icon: icons.paste,
              onSelected: () => unawaited(_pasteNode(node, inside: true)),
            ),
          );
        }
      }
    }
    addDividerIfNeeded();
    return items;
  }

  List<JsonTreeContextMenuItem> _changeTypeMenuItems(JsonNode node) {
    final edit = _strings.edit;
    final icons = _style.icons;
    JsonTreeContextMenuItem typeItem(JsonNodeKind kind, IconData icon) {
      return JsonTreeContextMenuItem(
        label: edit.typeName(kind),
        icon: node.kind == kind ? icons.copied : icon,
        onSelected: () => _changeType(node, kind),
      );
    }

    return [
      typeItem(JsonNodeKind.string, icons.typeString),
      typeItem(JsonNodeKind.number, icons.typeNumber),
      typeItem(JsonNodeKind.boolean, icons.typeBoolean),
      typeItem(JsonNodeKind.nullValue, icons.typeNull),
      const JsonTreeContextMenuItem.divider(),
      typeItem(JsonNodeKind.object, icons.typeObject),
      typeItem(JsonNodeKind.array, icons.typeArray),
    ];
  }

  List<JsonTreeContextMenuItem> _viewerMenuItems(JsonNode node) {
    final strings = _strings;
    final icons = _style.icons;
    return [
      if (!node.isClosingBracket)
        JsonTreeContextMenuItem(
          label: node.isCollection || node.isCircularReference
              ? strings.copyJson
              : strings.copyValue,
          icon: icons.copyValue,
          onSelected: () => _copyValue(node),
        ),
      if (!node.isCollection &&
          !node.isClosingBracket &&
          !node.isCircularReference)
        JsonTreeContextMenuItem(
          label: strings.showFullValue,
          icon: icons.showFullValue,
          onSelected: () => unawaited(_showFullValue(node)),
        ),
      if (!node.isRangeChunk && widget.options.copyPathFormats.length == 1)
        JsonTreeContextMenuItem(
          label: strings.copyPath,
          icon: icons.copyPath,
          onSelected: () => _copyPath(node),
        )
      else if (!node.isRangeChunk)
        JsonTreeContextMenuItem(
          label: strings.copyPath,
          icon: icons.copyPath,
          children: [
            for (final format in widget.options.copyPathFormats)
              JsonTreeContextMenuItem(
                label: _copyPathLabel(format),
                onSelected: () => _copyPath(node, format),
              ),
          ],
        ),
      if (_canExportCsv(node)) _exportCsvMenuItem(node),
      if (node.depth > 0 && !node.isRangeChunk)
        JsonTreeContextMenuItem(
          label: strings.expandPath,
          icon: icons.expandPath,
          onSelected: () => controller.revealNode(node),
        ),
      if (controller.hasSelection)
        JsonTreeContextMenuItem(
          label: strings.copySelectedCount(controller.selectionCount),
          icon: icons.copySelected,
          onSelected: _copySelection,
        ),
      if (widget.options.enableSelection &&
          !node.isClosingBracket &&
          !node.isRangeChunk)
        JsonTreeContextMenuItem(
          label: controller.isSelected(node)
              ? strings.deselect
              : strings.select,
          icon: controller.isSelected(node)
              ? icons.checkboxChecked
              : icons.checkboxUnchecked,
          onSelected: () => _toggleSelection(node, range: false),
        ),
      if (node.isCollection && !node.isRangeChunk) ...[
        JsonTreeContextMenuItem(
          label: strings.expandSubtree,
          icon: icons.expandSubtree,
          onSelected: () => controller.expandSubtree(node),
        ),
        JsonTreeContextMenuItem(
          label: strings.collapseSubtree,
          icon: icons.collapseSubtree,
          onSelected: () => controller.collapseSubtree(node),
        ),
      ],
      if (!node.isClosingBracket) ...[
        if (!controller.areAllExpanded)
          JsonTreeContextMenuItem(
            label: strings.expandAll,
            icon: icons.expandAll,
            onSelected: controller.expandAll,
          ),
        if (!controller.areAllCollapsed)
          JsonTreeContextMenuItem(
            label: strings.collapseAll,
            icon: icons.collapseAll,
            onSelected: controller.collapseAll,
          ),
        if (node.depth > 0)
          JsonTreeContextMenuItem(
            label: strings.collapseToThisDepth,
            icon: icons.collapseToDepth,
            onSelected: () {
              controller.collapseToDepth(node.depth);
              controller.revealNode(node);
            },
          ),
      ],
      if (controller.hasDiagnostics) ...[
        JsonTreeContextMenuItem(
          label: strings.nextProblem,
          icon: icons.error,
          shortcut: const SingleActivator(LogicalKeyboardKey.f8),
          onSelected: () => controller.nextDiagnostic(),
        ),
        JsonTreeContextMenuItem(
          label: strings.previousProblem,
          icon: icons.warning,
          shortcut: const SingleActivator(LogicalKeyboardKey.f8, shift: true),
          onSelected: () => controller.previousDiagnostic(),
        ),
      ],
    ];
  }

  String _copyPathLabel(JsonPathFormat format) => switch (format) {
    JsonPathFormat.jsonPath => _strings.copyPathAsJsonPath,
    JsonPathFormat.javaScript => _strings.copyPathAsJavaScript,
    JsonPathFormat.jq => _strings.copyPathAsJq,
  };

  KeyEventResult _onSearchFocusKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (widget.enableSearchShortcut &&
        !widget.readOnly &&
        _isReplaceShortcut(event)) {
      _showReplace();
      return KeyEventResult.handled;
    }
    if (widget.enableSearchShortcut &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        event.logicalKey == LogicalKeyboardKey.keyF) {
      _toggleSearchBar();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.f8) {
      final handled = keyboard.isShiftPressed
          ? controller.previousDiagnostic()
          : controller.nextDiagnostic();
      if (handled) {
        _setKeyboardNavigation(true);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _setSearchVisible(bool visible) {
    if (_isSearchVisible == visible) return;
    if (!visible && controller.hasSearchQuery) {
      controller.clearSearch();
    }
    setState(() {
      _isSearchVisible = visible;
      if (!visible) _isReplaceExpanded = false;
    });
    _scheduleSessionStateNotify();
    widget.onSearchVisibilityChanged?.call(visible);
    if (visible) {
      if (widget.showSearchBar) _focusSearchSoon();
    } else {
      _restoreTreeFocus();
    }
  }

  void _toggleSearchBar() => _setSearchVisible(!_isSearchVisible);

  /// Whether [event] is the platform's find-and-replace shortcut.
  ///
  /// `Ctrl`+`H` on Windows and Linux, `Cmd`+`Option`+`F` on macOS.
  bool _isReplaceShortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (_isApplePlatform) {
      return key == LogicalKeyboardKey.keyF &&
          keyboard.isMetaPressed &&
          keyboard.isAltPressed;
    }
    return key == LogicalKeyboardKey.keyH && keyboard.isControlPressed;
  }

  /// Opens the search bar with the replace row expanded and focuses it.
  void _showReplace() {
    if (widget.readOnly || !widget.enableSearchShortcut) return;
    final wasVisible = _isSearchVisible;
    setState(() {
      _isSearchVisible = true;
      _isReplaceExpanded = true;
    });
    if (!wasVisible) {
      _scheduleSessionStateNotify();
      widget.onSearchVisibilityChanged?.call(true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isSearchVisible && _isReplaceExpanded) {
        _replaceFocus.requestFocus();
      }
    });
  }

  void _focusSearchSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isSearchVisible && _searchFocus.canRequestFocus) {
        _searchFocus.requestFocus();
      }
    });
  }

  void _restoreTreeFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final active = _activeId.value;
      if (active == null) return;
      final focusNode = _focusNodes[active];
      if (focusNode != null && focusNode.canRequestFocus) {
        focusNode.requestFocus();
      }
    });
  }

  /// Takes the keyboard focus after a tap beside the rows, so shortcuts reach
  /// this pane and not the one used before.
  void _focusPane() {
    if (!widget.readOnly && controller.isEditing) return;
    final active = _focusNodes[_activeId.value];
    final target = active?.context != null
        ? active
        : _focusNodes.values.where((node) => node.context != null).firstOrNull;
    if (target != null && target.canRequestFocus) target.requestFocus();
  }

  KeyEventResult _onTreeKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // The inline editor owns every key while it is active. A read-only tree
    // never has one, even if a stale editing target survived on the
    // controller, so navigation keeps working there.
    if (!widget.readOnly && controller.isEditing) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (widget.enableSearchShortcut &&
        !widget.readOnly &&
        _isReplaceShortcut(event)) {
      _showReplace();
      return KeyEventResult.handled;
    }
    if (widget.enableSearchShortcut &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        event.logicalKey == LogicalKeyboardKey.keyF) {
      _toggleSearchBar();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.f8) {
      final handled = keyboard.isShiftPressed
          ? controller.previousDiagnostic()
          : controller.nextDiagnostic();
      if (handled) {
        _setKeyboardNavigation(true);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  /// Keeps the roving-tabindex id on a visible row after expansions change.
  ///
  /// This never requests focus: on mount the tree is only made tab-reachable,
  /// and when a row disappears the nearest visible ancestor (or the first
  /// visible row) takes over the tabindex silently.
  void _ensureActiveVisible(List<JsonNode> nodes) {
    if (nodes.isEmpty) return;
    final active = _activeId.value;
    JsonNode? node;
    if (active != null) {
      node = controller.document.nodeById(active);
      if (node != null && controller.visibleIndexOf(node) >= 0) return;
    }

    while (node != null) {
      final parent = controller.document.parentOf(node);
      if (parent == null) break;
      if (controller.visibleIndexOf(parent) >= 0) {
        _activeId.value = parent.id;
        return;
      }
      node = parent;
    }
    _activeId.value = nodes.first.id;
  }

  /// Pinned ancestor rows above the viewport.
  ///
  /// Listens to the scroll offset alone, so scrolling rebuilds this overlay
  /// without rebuilding the list itself.
  Widget _buildStickyParents(
    BuildContext context, {
    required double rowHeight,
    required double scaledFontSize,
    required int currentVisibleMatch,
    required double viewportWidth,
    required double rowWidth,
  }) {
    final topPadding =
        widget.options.padding?.resolve(Directionality.of(context)).top ?? 0.0;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: _StickyParentsOverlay(
          stickyOffset: _stickyOffset,
          controller: controller,
          rowHeight: rowHeight,
          scaledFontSize: scaledFontSize,
          currentVisibleMatch: currentVisibleMatch,
          viewportWidth: viewportWidth,
          rowWidth: rowWidth,
          topPadding: topPadding,
          maxStickyParents: widget.options.maxStickyParents,
          style: _style,
          rowBuilder: (context, entry) => _buildStickyRow(
            context,
            entry,
            rowHeight: rowHeight,
            scaledFontSize: scaledFontSize,
            currentVisibleMatch: currentVisibleMatch,
            viewportWidth: viewportWidth,
            rowWidth: rowWidth,
          ),
        ),
      ),
    );
  }

  Widget _buildStickyRow(
    BuildContext context,
    JsonTreeStickyParent entry, {
    required double rowHeight,
    required double scaledFontSize,
    required int currentVisibleMatch,
    required double viewportWidth,
    required double rowWidth,
  }) {
    final node = entry.node;
    final index = entry.visibleIndex;
    final nodes = controller.visibleNodes;
    final isRowSelected = controller.isRowVisuallySelected(node);
    final mergeTop =
        isRowSelected &&
        index > 0 &&
        controller.isRowVisuallySelected(nodes[index - 1]);
    final mergeBottom =
        isRowSelected &&
        index + 1 < nodes.length &&
        controller.isRowVisuallySelected(nodes[index + 1]);
    return JsonTreeRow(
      key: ValueKey('sticky-${node.id.index}'),
      node: node,
      visibleIndex: index,
      isActive: false,
      isCurrentMatch: index == currentVisibleMatch,
      isContextMenuTarget: _menuNode?.id == node.id,
      contextMenuTarget: _menuNode?.id == node.id
          ? _menuTarget
          : JsonTreeContextMenuTarget.row,
      menuScope: _menuScope,
      hoveredScopeListenable: _hoveredScope,
      isRowSelected: isRowSelected,
      mergeSelectionTop: mergeTop,
      mergeSelectionBottom: mergeBottom,
      rowHeight: rowHeight,
      fontSize: scaledFontSize,
      style: _style,
      strings: _strings,
      session: _session,
      format: widget.options.format,
      document: controller.document,
      isSticky: true,
      onStickyTap: _onStickyTap,
      onFocused: (_) {},
      onNavigate: (_, _, {shift = false}) {},
      onToggle: _onStickyToggle,
      onCopyValue: _copyValue,
      onCopyPath: _copyPath,
      onCopySelection: _copySelection,
      onToggleSelection: _toggleSelection,
      onSelectAll: controller.selectAll,
      onContextMenu: _showContextMenu,
      onNextMatch: controller.nextMatch,
      onPreviousMatch: controller.previousMatch,
      onClearSearch: controller.clearSearch,
      showRowActions: false,
      rowActionsBuilder: null,
      readOnly: widget.readOnly,
      rowBuilder: widget.options.rowBuilder,
      valueBuilder: widget.options.valueBuilder,
      enableContextMenu: false,
      enableSelection: widget.options.enableSelection,
      expandOnRowTap: widget.options.expandOnRowTap,
      rowActionsVisibility: widget.options.rowActionsVisibility,
      selectOnRowTap: widget.options.selectOnRowTap,
      allowValueTooltip: false,
      horizontalController: _horizontalController,
      viewportWidth: viewportWidth,
      rowWidth: rowWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Loading, error, parse failures, and the owned/borrowed document
    // lifecycle all live in JsonDocumentHost (shared with JsonCode,
    // JsonTable, and JsonEditor); this state only binds the resolved
    // document controller to its tree session in the host builder.
    return Theme(
      data: jsonEditorMaterialTheme(context, _style),
      child: JsonSaveShortcut(
        onSave: widget.onSave == null || widget.readOnly
            ? null
            : _saveFromShortcut,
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
          canRepair: !widget.readOnly && widget.canEdit == null,
          reloadRevision: _ownedReloadRevision,
          builder: (context, document) {
            _bindDocument(document);
            return _buildThemed(context);
          },
        ),
      ),
    );
  }

  Widget _buildThemed(BuildContext context) {
    assert(
      widget.options.copyPathFormats.isNotEmpty,
      'copyPathFormats must not be empty',
    );
    final background = _style.palette.background ?? Colors.transparent;
    final foreground = _style.palette.foreground ?? _style.palette.bracket;

    final rowHeight = _rowHeight(context);
    _rowDragHeight = rowHeight;
    final tree = ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final nodes = controller.visibleNodes;
        _ensureActiveVisible(nodes);
        if (nodes.isEmpty && controller.hasSearchQuery) {
          final query = controller.searchQuery;
          return Semantics(
            liveRegion: true,
            child:
                widget.options.noMatchesBuilder?.call(context, query) ??
                Center(
                  child: Text(
                    _strings.noMatches,
                    style: TextStyle(color: foreground),
                  ),
                ),
          );
        }
        if (nodes.isEmpty) {
          return widget.emptyBuilder?.call(context) ??
              JsonEmptyDocument(
                document: _documentController,
                icon: Icons.account_tree_outlined,
                // A permission gate decides per node, and there is none yet.
                canStart: !widget.readOnly && widget.canEdit == null,
                style: _style,
                strings: _strings,
                onEditRejected: widget.onEditRejected,
              );
        }
        final matchIndex = controller.currentMatchIndex;
        final matches = controller.visibleMatchIndices;
        final currentVisible = matchIndex >= 0 && matchIndex < matches.length
            ? matches[matchIndex]
            : -1;
        final scaledFontSize = MediaQuery.textScalerOf(context)
            .scale(_style.metrics.fontSize);

        // The vertical scrollbar and match markers are pinned to the viewport.
        // Only the row content scrolls horizontally, so neither overlay can be
        // pushed off-screen by a deeply indented document.
        Widget viewport = Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final boundedWidth = constraints.hasBoundedWidth
                    ? constraints.maxWidth
                    : MediaQuery.sizeOf(context).width;
                _viewportWidth = boundedWidth;
                final hasCheckbox =
                    widget.options.enableSelection &&
                    _style.selectionIndicator ==
                        JsonEditorSelectionIndicator.checkbox;
                final checkboxSpace = hasCheckbox
                    ? JsonEditorChromeMetrics.selectionExtentFor(
                            _style.metrics,
                          ) +
                          8
                    : 0.0;
                final double rowWidth;
                if (widget.options.valueOverflow ==
                    JsonTreeValueOverflow.scroll) {
                  // Fit the widest row in the whole document, capped so a
                  // pathological value cannot create an unbounded surface.
                  rowWidth = math.max(
                    boundedWidth,
                    math.min(
                      _widestRowWidth(context),
                      widget.options.maxRowWidth,
                    ),
                  );
                } else {
                  final minWidth =
                      controller.document.depth * _style.metrics.indentWidth +
                      240 +
                      checkboxSpace;
                  rowWidth = math.max(boundedWidth, minWidth);
                }
                // In scroll mode the whole row is reachable horizontally, so
                // only capped rows can still hide part of a value.
                final allowValueTooltip =
                    widget.options.valueOverflow ==
                        JsonTreeValueOverflow.ellipsis ||
                    rowWidth >= widget.options.maxRowWidth;

                final list = ListView.builder(
                  controller: _scrollController,
                  physics: widget.options.scrollPhysics,
                  padding: widget.options.padding,
                  itemExtent: rowHeight,
                  itemCount: nodes.length,
                  findChildIndexCallback: (key) {
                    if (key is! ValueKey<JsonNodeId>) return null;
                    final node = controller.document.nodeById(key.value);
                    if (node == null) return null;
                    final idx = controller.visibleIndexOf(node);
                    return idx >= 0 ? idx : null;
                  },
                  itemBuilder: (context, index) {
                    final node = nodes[index];
                    final isEditingRow =
                        _inlineNodeId == node.id && !_expandedInlineEditor;
                    final isRowSelected = controller.isRowVisuallySelected(
                      node,
                    );
                    final mergeSelectionTop =
                        isRowSelected &&
                        index > 0 &&
                        controller.isRowVisuallySelected(nodes[index - 1]);
                    final mergeSelectionBottom =
                        isRowSelected &&
                        index + 1 < nodes.length &&
                        controller.isRowVisuallySelected(nodes[index + 1]);
                    final readOnly = widget.readOnly;
                    var isEditable = false;
                    var canEditKey = false;
                    var canEditValue = false;
                    VoidCallback? onEdit;
                    VoidCallback? onInsert;
                    VoidCallback? onDuplicate;
                    VoidCallback? onRemove;
                    ValueChanged<JsonNode>? onToggleBoolean;
                    if (!readOnly) {
                      final isSpecial =
                          node.isClosingBracket ||
                          node.isCircularReference ||
                          node.isRangeChunk;
                      if (!node.isRangeChunk && !node.isClosingBracket) {
                        final parent = controller.document.parentOf(node);
                        final gate = widget.canEdit;
                        if (node.key != null && _isObjectLikeForEdit(parent)) {
                          canEditKey =
                              gate?.call(node, JsonEditAction.editKey) ?? true;
                        }
                        canEditValue =
                            gate?.call(node, JsonEditAction.editValue) ?? true;
                        isEditable =
                            !isSpecial &&
                            (node.isCollection ? canEditKey : canEditValue);
                        if (isEditable) {
                          onEdit = () => _beginEdit(
                            node,
                            node.isCollection
                                ? JsonTreeEditField.key
                                : JsonTreeEditField.value,
                          );
                        }
                        if (node.isCollection) {
                          if (gate?.call(node, JsonEditAction.insertInside) ??
                              true) {
                            onInsert = () => _insertNode(node, inside: true);
                          }
                        } else if (node.depth > 0) {
                          if (gate?.call(node, JsonEditAction.insertAfter) ??
                              true) {
                            onInsert = () => _insertNode(node);
                          }
                        }
                        if (node.depth > 0) {
                          if (gate?.call(node, JsonEditAction.duplicate) ??
                              true) {
                            onDuplicate = () => _duplicateNode(node);
                          }
                          if (gate?.call(node, JsonEditAction.remove) ?? true) {
                            onRemove = () => _removeNode(node);
                          }
                        }
                        if (canEditValue) {
                          onToggleBoolean = _toggleBoolean;
                        }
                      } else if (node.isClosingBracket) {
                        final gate = widget.canEdit;
                        if (gate?.call(node, JsonEditAction.insertInside) ??
                            true) {
                          onInsert = () => _insertNode(node, inside: true);
                        }
                      }
                    }
                    return JsonTreeRow(
                      key: ValueKey(node.id),
                      node: node,
                      visibleIndex: index,
                      isActive: _activeId.value == node.id,
                      activeTransition: _activeTransition,
                      activeIdListenable: _activeId,
                      isCurrentMatch: index == currentVisible,
                      isContextMenuTarget: _menuNode?.id == node.id,
                      contextMenuTarget: _menuNode?.id == node.id
                          ? _menuTarget
                          : JsonTreeContextMenuTarget.row,
                      menuScope: _menuScope,
                      hoveredScopeTransition: _hoveredScopeTransition,
                      hoveredScopeListenable: _hoveredScope,
                      onHoverScopeChanged: _setHoveredScope,
                      showFocusRing: _keyboardNavigationActive,
                      onKeyboardActivity: () => _setKeyboardNavigation(true),
                      isRowSelected: isRowSelected,
                      mergeSelectionTop: mergeSelectionTop,
                      mergeSelectionBottom: mergeSelectionBottom,
                      rowHeight: rowHeight,
                      fontSize: scaledFontSize,
                      style: _style,
                      strings: _strings,
                      session: _session,
                      format: widget.options.format,
                      document: controller.document,
                      focusNode: _focusNodeFor(node.id),
                      onFocused: (id) {
                        // Blur must not clear the roving tabindex or the
                        // footer: the search field may now own focus and must
                        // keep it.
                        if (id == null) return;
                        _setActiveFocus(id);
                        // A tap calls focusNode.requestFocus() immediately
                        // after this callback, before the rebuild makes the row
                        // focusable. Mark the node focusable now so that
                        // request succeeds; Focus keeps it in sync on rebuild.
                        _focusNodeFor(id).canRequestFocus = true;
                        // After an edit moved focus programmatically, the
                        // first tap can lose the race against the rebuild that
                        // disables the previously focused row. Retry once the
                        // frame settles so the tapped row really gets focus.
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          final node = _focusNodes[id];
                          if (node == null ||
                              node.hasFocus ||
                              !node.canRequestFocus) {
                            return;
                          }
                          node.requestFocus();
                        });
                      },
                      onRowDisposed: _onRowDisposed,
                      onNavigate: _onNavigate,
                      onToggle: controller.toggleExpanded,
                      onCopyValue: _copyValue,
                      onCopyPath: _copyPath,
                      onCopySelection: _copySelection,
                      onToggleSelection: _toggleSelection,
                      onSelectAll: controller.selectAll,
                      onContextMenu: _showContextMenu,
                      onNextMatch: controller.nextMatch,
                      onPreviousMatch: controller.previousMatch,
                      onClearSearch: controller.clearSearch,
                      onLinkTap: widget.options.onLinkTap,
                      onNodeTap: widget.options.onNodeTap,
                      showRowActions: widget.options.showRowActions,
                      rowActionsBuilder: widget.options.rowActionsBuilder,
                      rowBuilder: widget.options.rowBuilder,
                      hasCustomValueBuilder:
                          widget.options.valueBuilder != null,
                      valueBuilder:
                          widget.options.valueBuilder == null &&
                              !widget.options.showColorSwatches &&
                              !widget.options.showDateTimeIcons
                          ? null
                          : (context, details) {
                              final custom = widget.options.valueBuilder?.call(
                                context,
                                details,
                              );
                              if (custom != null) return custom;
                              final canPick =
                                  !readOnly &&
                                  _canEditAction(
                                    details.node,
                                    JsonEditAction.editValue,
                                  );
                              if (widget.options.showColorSwatches) {
                                final swatch = buildJsonTreeHexColorSwatch(
                                  node: details.node,
                                  style: details.style,
                                  strings: details.strings,
                                  fontSize: details.fontSize,
                                  rowHeight: details.rowHeight,
                                  onPickColor: canPick
                                      ? (n, hex) =>
                                            unawaited(_pickColorForNode(n, hex))
                                      : null,
                                );
                                if (swatch != null) return swatch;
                              }
                              if (!widget.options.showDateTimeIcons) {
                                return null;
                              }
                              return buildJsonEditorDateTimeIcon(
                                node: details.node,
                                style: details.style,
                                strings: details.strings,
                                fontSize: details.fontSize,
                                rowHeight: details.rowHeight,
                                onPick: canPick
                                    ? (n, dateTime) => unawaited(
                                        _pickValueForNode(
                                          n,
                                          () => _pickDateTime(dateTime),
                                        ),
                                      )
                                    : null,
                              );
                            },
                      enableContextMenu: widget.options.enableContextMenu,
                      enableSelection: widget.options.enableSelection,
                      expandOnRowTap: widget.options.expandOnRowTap,
                      rowActionsVisibility: widget.options.rowActionsVisibility,
                      selectOnRowTap: widget.options.selectOnRowTap,
                      enableTextSelection: widget.options.enableTextSelection,
                      readOnly: readOnly,
                      enableEditShortcuts: widget.options.enableEditShortcuts,
                      isEditable: isEditable,
                      canEditKey: canEditKey,
                      canEditValue: canEditValue,
                      narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
                      onEdit: onEdit,
                      onInsert: onInsert,
                      onMore: !readOnly && widget.options.enableContextMenu
                          ? (position) => _showContextMenu(
                              node,
                              position,
                              target: JsonTreeContextMenuTarget.row,
                            )
                          : null,
                      onDragStart: _canEditAction(node, JsonEditAction.move)
                          ? (event) => _startRowDrag(event, node, index)
                          : null,
                      onDuplicate: onDuplicate,
                      onRemove: onRemove,
                      onEditKey: readOnly || !widget.options.enableEditShortcuts
                          ? null
                          : _onEditKey,
                      onDismissContextMenu: () {
                        if (!_menuController.isOpen) return false;
                        _menuController.close();
                        return true;
                      },
                      isEditingRow: isEditingRow,
                      inlineField: _inlineField,
                      inlineEnumValues: isEditingRow
                          ? _schemaEnumValues(controller.schemaForNode(node))
                          : null,
                      onInlineEnumMenuOpen: (open) =>
                          _inlineEnumMenuOpen = open,
                      inlineController: _inlineText,
                      inlineFocusNode: _inlineFocus,
                      inlineError: isEditingRow ? _inlineError : null,
                      inlineProvisional: isEditingRow && _inlineProvisional,
                      valueTyping: widget.options.valueTyping,
                      onInlineChanged: _onInlineChanged,
                      onInlineSubmitted: _commitInlineSession,
                      onBeginInlineEdit: _beginEdit,
                      onToggleBoolean: onToggleBoolean,
                      horizontalController: _horizontalController,
                      viewportWidth: boundedWidth,
                      rowWidth: rowWidth,
                      allowValueTooltip: allowValueTooltip,
                    );
                  },
                );

                return SingleChildScrollView(
                  controller: _horizontalController,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: rowWidth,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        list,
                        if (!widget.readOnly)
                          JsonRowDropOverlay(
                            drag: _rowDrag,
                            draggedRows: _draggedRows,
                            indent: () =>
                                _style.metrics.horizontalPadding +
                                (_rowDrag.target?.depth ?? 0) *
                                    _style.metrics.indentWidth,
                            top: (widget.options.padding ?? EdgeInsets.zero)
                                .resolve(Directionality.of(context))
                                .top,
                            color: _style.palette.focusRing,
                            background:
                                _style.palette.background ??
                                Theme.of(context).colorScheme.surface,
                          ),
                        if (widget.options.showStickyParents)
                          PositionedDirectional(
                            top: 0,
                            start: 0,
                            end: 0,
                            child: _buildStickyParents(
                              context,
                              rowHeight: rowHeight,
                              scaledFontSize: scaledFontSize,
                              currentVisibleMatch: currentVisible,
                              viewportWidth: boundedWidth,
                              rowWidth: rowWidth,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            if (widget.options.showSearchMarkers && controller.hasSearchQuery)
              PositionedDirectional(
                top: 0,
                bottom: 0,
                // Sit just inside the trailing scrollbar so neither covers
                // the other; both stay pinned to the viewport.
                end: widget.showScrollbar ? 12 : 2,
                width: 8,
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: ScrollbarMatchPainter(
                        matchIndices: matches,
                        totalNodes: nodes.length,
                        markerColor:
                            (_style.palette.matchFill ??
                                    Theme.of(context)
                                        .colorScheme
                                        .primaryContainer)
                                .withValues(alpha: 0.8),
                        activeMatchIndex: currentVisible >= 0
                            ? currentVisible
                            : null,
                        activeMarkerColor:
                            _style.palette.currentMatchFill ??
                            _style.palette.focusRing,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
        if (widget.options.enableTextSelection) {
          viewport = SelectionArea(child: viewport);
        }
        if (!widget.showScrollbar) return viewport;
        return Scrollbar(
          controller: _scrollController,
          thumbVisibility: widget.scrollbarThumbVisibility,
          // The vertical list is nested below a horizontal Scrollable, so the
          // default depth-based predicate would drop its notifications.
          // Notifications carry FixedScrollMetrics copies, so the scrollbar
          // must match on axis instead of controller identity.
          notificationPredicate: (notification) =>
              notification.metrics.axis == Axis.vertical,
          child: viewport,
        );
      },
    );

    Widget? searchBar;
    if (widget.showSearchBar && _isSearchVisible) {
      final close =
          (widget.enableSearchShortcut ||
              widget.onSearchVisibilityChanged != null)
          ? () => _setSearchVisible(false)
          : null;
      final defaultSearchBar = JsonTreeSearchBar(
        session: _session,
        style: _style,
        strings: _strings,
        focusNode: _searchFocus,
        replaceFocusNode: _replaceFocus,
        enableReplace: !widget.readOnly,
        replaceExpanded: _isReplaceExpanded,
        onReplaceExpandedChanged: (expanded) {
          if (mounted && _isReplaceExpanded != expanded) {
            setState(() => _isReplaceExpanded = expanded);
          }
        },
        canEdit: widget.canEdit,
        editValidator: widget.validator,
        onClose: close,
      );
      final details = JsonTreeSearchBarDetails(
        session: _session,
        focusNode: _searchFocus,
        close: close,
        style: _style,
        strings: _strings,
        enableReplace: !widget.readOnly,
        isReplaceExpanded: _isReplaceExpanded,
        setReplaceExpanded: !widget.readOnly
            ? (expanded) {
                if (mounted && _isReplaceExpanded != expanded) {
                  setState(() => _isReplaceExpanded = expanded);
                }
              }
            : null,
      );
      searchBar =
          widget.searchBarBuilder?.call(context, details, defaultSearchBar) ??
          defaultSearchBar;
    }

    final isToolbarSelection =
        widget.options.enableSelection &&
        widget.showSelectionBar &&
        widget.showToolbar &&
        widget.options.selectionBarPlacement ==
            JsonEditorSelectionBarPlacement.toolbar;
    final effectiveSelectionPlacement =
        widget.options.selectionBarPlacement ==
                JsonEditorSelectionBarPlacement.toolbar &&
            !widget.showToolbar
        ? JsonEditorSelectionBarPlacement.docked
        : widget.options.selectionBarPlacement;

    Widget? selectionBar;
    if (widget.options.enableSelection && widget.showSelectionBar) {
      selectionBar = _JsonTreeSelectionBarSlot(
        session: _session,
        style: _style,
        strings: _strings,
        readOnly: widget.readOnly,
        canEditSelection: _canEditSelection,
        onCopySelection: _copySelection,
        onCut: (anchor) => unawaited(_cutNode(anchor)),
        placement: effectiveSelectionPlacement,
        builder: widget.selectionBarBuilder,
      );
    }

    final editingNode = _nodeForInlineSession();

    Widget? toolbar;
    if (widget.showToolbar) {
      toolbar = editingNode != null
          ? _buildInlineEditToolbar(context, editingNode)
          : ListenableBuilder(
              // NOTE: _activeId is deliberately not merged: it can change during
              // the tree build itself (_ensureActiveVisible), and marking this
              // sibling ListenableBuilder dirty mid-build would throw. Interactive
              // focus changes mirror into _toolbarFocusId outside build.
              listenable: _toolbarListenable!,
              builder: (context, _) {
                final hasSelection =
                    widget.options.enableSelection && controller.hasSelection;
                if (isToolbarSelection && hasSelection) {
                  return selectionBar!;
                }
                final focusedId = _activeId.value;
                final focused = focusedId == null
                    ? null
                    : _documentController.document.nodeById(focusedId);
                final showCopyCommand =
                    !hasSelection || !widget.showSelectionBar;
                final copyLabel = hasSelection
                    ? _strings.copySelectedCount(controller.selectionCount)
                    : _strings.copyJson;
                final copyEnabled = hasSelection || focused != null;
                final hasRows = _documentController.document.isNotEmpty;
                final commands = <JsonEditorCommand>[
                  JsonEditorCommand(
                    id: 'find',
                    label: _strings.find,
                    icon: _style.icons.search,
                    toggle: true,
                    selected: _session.searchVisible,
                    enabled: hasRows,
                    onInvoke: () =>
                        _session.setSearchVisible(!_session.searchVisible),
                  ),
                  if (showCopyCommand)
                    JsonEditorCommand(
                      id: 'copy',
                      label: copyLabel,
                      icon: Icons.copy_rounded,
                      enabled: copyEnabled,
                      copied: _toolbarCopied,
                      onInvoke: !copyEnabled
                          ? null
                          : () {
                              if (hasSelection) {
                                _copySelection(onSuccess: _showToolbarCopied);
                              } else if (focused != null) {
                                _copyValue(
                                  focused,
                                  onSuccess: _showToolbarCopied,
                                );
                              }
                            },
                    ),
                  JsonEditorCommand(
                    id: 'expandAll',
                    label: _strings.expandAll,
                    icon: Icons.unfold_more_rounded,
                    enabled: hasRows,
                    onInvoke: _session.expandAll,
                  ),
                  JsonEditorCommand(
                    id: 'collapseAll',
                    label: _strings.collapseAll,
                    icon: Icons.unfold_less_rounded,
                    enabled: hasRows,
                    onInvoke: _session.collapseAll,
                  ),
                  if (!widget.readOnly)
                    JsonEditorCommand(
                      id: 'transform',
                      label: _strings.edit.transform,
                      icon: _style.icons.transform,
                      iconOnly: true,
                      enabled: _transformTarget() != null,
                      onInvoke: () {
                        final target = _transformTarget();
                        if (target != null) unawaited(_transformNode(target));
                      },
                    ),
                ];
                final details = JsonEditorToolbarDetails(
                  document: _documentController,
                  readOnly: widget.readOnly,
                  undo: _undo,
                  redo: _redo,
                  canUndo: _canUndoFromSession(),
                  canRedo: _canRedoFromSession(),
                  isDirty: _documentController.isDirty,
                  markClean: _markClean,
                  onSave: jsonEditorSaveHandler(
                    _documentController,
                    widget.onSave,
                    commitEdits: _commitEdits,
                  ),
                  statusMessage: _editStatusMessage,
                  commands: commands,
                  style: _style,
                  strings: _strings,
                  narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
                );
                final defaultToolbar = JsonEditorToolbar.fromDetails(details);
                final builder = widget.toolbarBuilder;
                if (builder == null) return defaultToolbar;
                return builder(context, details, defaultToolbar);
              },
            );
    }

    final isFloatingSelectionBar =
        selectionBar != null &&
        effectiveSelectionPlacement == JsonEditorSelectionBarPlacement.floating;
    final Widget viewportContent = ColoredBox(
      color: background,
      child: Material(type: MaterialType.transparency, child: tree),
    );
    final Widget content = isFloatingSelectionBar
        ? Stack(
            children: [
              Positioned.fill(child: viewportContent),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: selectionBar,
                ),
              ),
            ],
          )
        : viewportContent;

    final showSelectionControls =
        widget.options.enableSelection && !widget.showSelectionBar;

    Widget? footer;
    if (widget.showStatusBar) {
      footer = ValueListenableBuilder<JsonNodeId?>(
        valueListenable: _footerId,
        builder: (context, id, _) {
          final node = id == null ? null : controller.document.nodeById(id);
          final defaultFooter = JsonTreeStatusBar(
            node: node,
            session: _session,
            style: _style,
            strings: _strings,
            format: widget.options.format,
            onCopyPath: _copyPath,
            enableSelection: showSelectionControls,
            onCopySelection: _copySelection,
            onClearSelection: controller.clearSelection,
          );
          final builder = widget.statusBarBuilder;
          if (builder == null) return defaultFooter;
          return builder(
            context,
            JsonTreeStatusBarDetails(
              session: _session,
              focusedNode: node,
              copyPath: _copyPath,
              showSelectionControls: showSelectionControls,
              copySelection: _copySelection,
              clearSelection: controller.clearSelection,
              style: _style,
              strings: _strings,
            ),
            defaultFooter,
          );
        },
      );
    }

    final Widget body = ColoredBox(
      color: background,
      child: Column(
        children: [
          ?toolbar,
          ?searchBar,
          JsonDuplicateKeysNotice(
            document: _documentController,
            style: _style,
            strings: _strings,
          ),
          if (_noticeMessage != null)
            JsonEditorNotice(
              key: const ValueKey('jsonTreeNotice'),
              message: _noticeMessage!,
              severity: JsonEditorNoticeSeverity.error,
              onDismiss: () => _showNotice(null),
              style: _style,
              strings: _strings,
            ),
          if (_expandedInlineEditor && editingNode != null) ...[
            _buildExpandedInlineEditor(context, editingNode),
            if (_inlineError != null)
              JsonEditorNotice(
                key: const ValueKey('jsonTreeExpandedError'),
                message: _inlineError!,
                severity: JsonEditorNoticeSeverity.error,
                style: _style,
                strings: _strings,
              ),
          ],
          Expanded(
            key: const ValueKey('jsonTreeViewport'),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onTap: _focusPane,
              child: content,
            ),
          ),
          if (!isFloatingSelectionBar && !isToolbarSelection) ?selectionBar,
          ?footer,
        ],
      ),
    );

    final Widget treeContent = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setKeyboardNavigation(false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onTreeKey,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            body,
            // Keep MenuAnchor as a zero-sized sibling at (0, 0) rather than
            // wrapping `body`, so tapping anywhere inside the tree counts as an
            // outside tap and dismisses the context menu immediately.
            Positioned(
              left: 0,
              top: 0,
              child: JsonEditorMenuAnchor(
                controller: _menuController,
                style: _style,
                consumeOutsideTap: true,
                onClose: _onMenuClosed,
                items: [for (final item in _menuItems) _sharedMenuItem(item)],
                childBuilder: (context, controller) => const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );

    if (!widget.options.enableContextMenu) return treeContent;
    // On web, keep the browser's native context menu out of the way while
    // hovering the tree so right-click opens only the tree's menu. The
    // suppressor is reference-counted across trees and only touches the
    // platform on web, so the region is harmless elsewhere.
    return MouseRegion(
      onEnter: (_) => _acquireWebContextMenuSuppression(),
      onExit: (_) => _releaseWebContextMenuSuppression(),
      child: treeContent,
    );
  }
}

/// Widest-row estimation result: the final width plus the winning row's
/// pre-measurement extent and id.
///
/// The extent lets a caller prove that a scalar edit to a different row cannot
/// have changed the winner, so its cached exact measurement stays valid.
@internal
class WidestRowEstimate {
  /// Creates an estimate.
  const WidestRowEstimate({
    required this.width,
    required this.widestExtent,
    required this.widestNodeId,
  });

  /// Width to allocate, including horizontal padding and row actions.
  final double width;

  /// Leading offset plus estimated text extent of the widest row.
  final double widestExtent;

  /// Id of the row with the widest estimate, or `null` for an empty document.
  final JsonNodeId? widestNodeId;
}

/// Estimates the width needed to display the widest row in [document].
///
/// Every node contributes its monospace character count in O(n); only the
/// widest row is measured exactly with a [TextPainter]. Collections are
/// measured in their expanded form because collapsed summaries are short.
///
/// Internal: `JsonTree` caches this per document and presentation inputs.
@internal
double estimateWidestRowWidth({
  required JsonDocument document,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required TextScaler textScaler,
  required TextDirection textDirection,
  required bool enableSelection,
  required bool showRowActions,
  double maxWidth = double.infinity,
  JsonTreeFormat format = JsonTreeFormat.defaults,
}) => estimateWidestRow(
  document: document,
  style: style,
  strings: strings,
  textScaler: textScaler,
  textDirection: textDirection,
  enableSelection: enableSelection,
  showRowActions: showRowActions,
  maxWidth: maxWidth,
  format: format,
).width;

/// Estimates the widest row of [document] and reports the winning row.
///
/// Same work as [estimateWidestRowWidth], but also returns the winner's
/// pre-measurement extent and id so incremental callers can decide whether a
/// later edit could have changed it.
@internal
WidestRowEstimate estimateWidestRow({
  required JsonDocument document,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required TextScaler textScaler,
  required TextDirection textDirection,
  required bool enableSelection,
  required bool showRowActions,
  double maxWidth = double.infinity,
  JsonTreeFormat format = JsonTreeFormat.defaults,
}) {
  final metrics = style.metrics;
  final scaledFontSize = textScaler.scale(metrics.fontSize);
  final iconSize = scaledFontSize * 1.4;
  final contentGap = metrics.verticalPadding <= 0 ? 2.0 : 4.0;
  final hasCheckbox =
      enableSelection &&
      style.selectionIndicator == JsonEditorSelectionIndicator.checkbox;
  final checkboxExtent = hasCheckbox
      ? JsonEditorChromeMetrics.selectionExtentFor(metrics)
      : 0.0;

  final baseStyle = style.measurementTextStyle;
  final charAdvance = _monospaceCharAdvance(
    style: style,
    textDirection: textDirection,
    textScaler: textScaler,
  );

  // Compare leading indentation plus text, not text alone: a short row nested
  // deeply can be wider than a long row near the root.
  var widestEstimate = 0.0;
  JsonNode? widestNode;
  var widestLeading = 0.0;
  for (final node in document.nodes) {
    final leading = _rowLeadingExtent(
      node: node,
      style: style,
      iconSize: iconSize,
      contentGap: contentGap,
      hasCheckbox: hasCheckbox,
      checkboxExtent: checkboxExtent,
    );
    final estimate =
        leading + _rowTextLength(node, style, strings, format) * charAdvance;
    if (estimate > widestEstimate) {
      widestEstimate = estimate;
      widestNode = node;
      widestLeading = leading;
    }
  }

  var textWidth = widestEstimate - widestLeading;
  // Measure the widest row exactly only when the result can matter: past the
  // cap the row ellipsizes anyway, and laying out a multi-megabyte string
  // would stall the frame.
  if (widestNode != null && widestEstimate <= maxWidth) {
    // Reuse the span builder for the single widest row so the measured text
    // stays in sync with what actually renders (quoted keys, separators,
    // bracket summaries, and root labels).
    final spans = buildRowSpans(
      node: widestNode,
      style: style,
      format: format,
      strings: strings,
      isExpanded: widestNode.isCollection,
      searchRegExp: null,
      matchColor: const Color(0x00000000),
    );
    final text = TextSpan(children: spans).toPlainText();
    if (text.isNotEmpty) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: baseStyle),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      textWidth = math.max(textWidth, painter.width);
      painter.dispose();
    }
  }

  final actionsRoom = showRowActions ? metrics.actionExtent : 0.0;
  return WidestRowEstimate(
    width: widestLeading + textWidth + metrics.horizontalPadding + actionsRoom,
    widestExtent: widestEstimate,
    widestNodeId: widestNode?.id,
  );
}

/// Estimated extent (leading offset plus text) of a single [node]'s row.
///
/// Uses the same character-count approximation as [estimateWidestRow], so a
/// caller can compare it against that result's widest extent.
@internal
double estimateSingleRowExtent({
  required JsonNode node,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required TextScaler textScaler,
  required TextDirection textDirection,
  required bool enableSelection,
  required JsonTreeFormat format,
}) {
  final metrics = style.metrics;
  final scaledFontSize = textScaler.scale(metrics.fontSize);
  final iconSize = scaledFontSize * 1.4;
  final contentGap = metrics.verticalPadding <= 0 ? 2.0 : 4.0;
  final hasCheckbox =
      enableSelection &&
      style.selectionIndicator == JsonEditorSelectionIndicator.checkbox;
  final checkboxExtent = hasCheckbox
      ? JsonEditorChromeMetrics.selectionExtentFor(metrics)
      : 0.0;
  final charAdvance = _monospaceCharAdvance(
    style: style,
    textDirection: textDirection,
    textScaler: textScaler,
  );
  return _rowLeadingExtent(
        node: node,
        style: style,
        iconSize: iconSize,
        contentGap: contentGap,
        hasCheckbox: hasCheckbox,
        checkboxExtent: checkboxExtent,
      ) +
      _rowTextLength(node, style, strings, format) * charAdvance;
}

/// Width of one monospace character in the row measurement style.
double _monospaceCharAdvance({
  required JsonEditorStyle style,
  required TextDirection textDirection,
  required TextScaler textScaler,
}) {
  final painter = TextPainter(
    text: TextSpan(text: 'M', style: style.measurementTextStyle),
    textDirection: textDirection,
    textScaler: textScaler,
  )..layout();
  final advance = painter.width;
  painter.dispose();
  return advance;
}

/// Leading offset (indent, padding, icon, gaps) before [node]'s text.
double _rowLeadingExtent({
  required JsonNode node,
  required JsonEditorStyle style,
  required double iconSize,
  required double contentGap,
  required bool hasCheckbox,
  required double checkboxExtent,
}) {
  final metrics = style.metrics;
  var leading =
      node.depth * metrics.indentWidth +
      metrics.horizontalPadding +
      iconSize +
      contentGap;
  if (hasCheckbox && !node.isClosingBracket) {
    leading += checkboxExtent + contentGap;
  }
  return leading;
}

/// Display length of [node]'s row text, mirroring `buildRowSpans`.
int _rowTextLength(
  JsonNode node,
  JsonEditorStyle style,
  JsonEditorStrings strings,
  JsonTreeFormat format,
) {
  if (node.isRangeChunk) return node.rangeLabel?.length ?? 0;
  var length = 0;
  if (node.key != null) {
    length += node.key!.length + (format.quoteKeys ? 2 : 0);
    length += format.keyValueSeparator.length;
  } else if (node.arrayIndex != null && format.showArrayIndices) {
    length += _intCharCount(node.arrayIndex!) + 2;
    length += format.keyValueSeparator.length;
  } else if (node.depth == 0 && !node.isClosingBracket) {
    final configured = format.rootLabel;
    if (configured != null && configured.isNotEmpty) {
      length += configured.length;
      final omitSeparator = node.isCollection && !format.showBrackets;
      if (!omitSeparator) length += format.keyValueSeparator.length;
    } else if (!format.showBrackets && node.isCollection) {
      length += r'$'.length;
    }
  }
  switch (node.kind) {
    case JsonNodeKind.circularReference:
      length += strings.circularReference.length;
    case JsonNodeKind.string:
      length += (node.value as String).length + 2;
      if (node.hasNestedJson) length += 1 + strings.nestedJsonBadge.length;
    case JsonNodeKind.number:
      final numValue = node.exactValue;
      if (numValue is int) {
        length += _intCharCount(numValue);
      } else {
        length += '$numValue'.length;
      }
    case JsonNodeKind.boolean:
      length += (node.value == true ? 4 : 5);
    case JsonNodeKind.nullValue:
      length += 4;
    case JsonNodeKind.object:
    case JsonNodeKind.array:
      length += node.openBracket.length;
    case JsonNodeKind.closingBracket:
      if (format.showBrackets) length += node.closeBracket.length;
  }
  return length;
}

int _intCharCount(int value) {
  var count = value < 0 ? 1 : 0;
  var n = value < 0 ? -value : value;
  do {
    count++;
    n ~/= 10;
  } while (n != 0);
  return count;
}

/// Observes the session's selection and builds the selection-bar slot.
///
/// Private so selection observation stays an implementation detail of the
/// tree rather than part of the public selection-bar widget API.
class _JsonTreeSelectionBarSlot extends StatelessWidget {
  const _JsonTreeSelectionBarSlot({
    required this.session,
    required this.style,
    required this.strings,
    required this.readOnly,
    required this.canEditSelection,
    required this.onCopySelection,
    required this.onCut,
    required this.placement,
    required this.builder,
  });

  final JsonTreeSession session;
  final JsonEditorStyle style;
  final JsonEditorStrings strings;
  final bool readOnly;
  final bool Function(JsonEditAction action) canEditSelection;
  final VoidCallback onCopySelection;
  final void Function(JsonNode anchor) onCut;
  final JsonEditorSelectionBarPlacement placement;
  final JsonTreeSelectionBarBuilder? builder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session.selectionListenable,
      builder: (context, _) {
        if (!session.hasSelection) return const SizedBox.shrink();
        final anchor = session.selectedNodes.first;
        final duplicateSelection =
            !readOnly && canEditSelection(JsonEditAction.duplicate)
            ? session.duplicateSelected
            : null;
        final cutSelection = !readOnly && canEditSelection(JsonEditAction.cut)
            ? () => onCut(anchor)
            : null;
        final removeSelection =
            !readOnly && canEditSelection(JsonEditAction.remove)
            ? session.removeSelected
            : null;
        final defaultSelectionBar = JsonTreeSelectionBar(
          session: session,
          style: style,
          strings: strings,
          onCopySelection: onCopySelection,
          onSelectAll: () => session.selectAll(),
          onClearSelection: session.clearSelection,
          onDuplicateSelection: duplicateSelection,
          onCutSelection: cutSelection,
          onRemoveSelection: removeSelection,
          placement: placement,
        );
        final selectionBuilder = builder;
        if (selectionBuilder == null) return defaultSelectionBar;
        return selectionBuilder(
          context,
          JsonTreeSelectionBarDetails(
            session: session,
            selectionCount: session.selectionCount,
            copySelection: onCopySelection,
            selectAll: () => session.selectAll(),
            clearSelection: session.clearSelection,
            duplicateSelection: duplicateSelection,
            cutSelection: cutSelection,
            removeSelection: removeSelection,
            placement: placement,
            style: style,
            strings: strings,
          ),
          defaultSelectionBar,
        );
      },
    );
  }
}

class _StickyParentsOverlay extends StatefulWidget {
  const _StickyParentsOverlay({
    required this.stickyOffset,
    required this.controller,
    required this.rowHeight,
    required this.scaledFontSize,
    required this.currentVisibleMatch,
    required this.viewportWidth,
    required this.rowWidth,
    required this.topPadding,
    required this.maxStickyParents,
    required this.style,
    required this.rowBuilder,
  });

  final ValueListenable<double> stickyOffset;
  final JsonTreeEngine controller;
  final double rowHeight;
  final double scaledFontSize;
  final int currentVisibleMatch;
  final double viewportWidth;
  final double rowWidth;
  final double topPadding;
  final int maxStickyParents;
  final JsonEditorStyle style;
  final Widget Function(BuildContext, JsonTreeStickyParent) rowBuilder;

  @override
  State<_StickyParentsOverlay> createState() => _StickyParentsOverlayState();
}

class _StickyParentsOverlayState extends State<_StickyParentsOverlay> {
  late List<JsonTreeStickyParent> _entries = _compute();

  List<JsonTreeStickyParent> _compute() => computeStickyParents(
    controller: widget.controller,
    scrollOffset: widget.stickyOffset.value,
    rowHeight: widget.rowHeight,
    maxParents: widget.maxStickyParents,
    topPadding: widget.topPadding,
  );

  void _onOffsetChanged() {
    final next = _compute();
    if (sameStickyParents(_entries, next)) return;
    setState(() => _entries = next);
  }

  @override
  void initState() {
    super.initState();
    widget.stickyOffset.addListener(_onOffsetChanged);
  }

  @override
  void didUpdateWidget(covariant _StickyParentsOverlay old) {
    super.didUpdateWidget(old);
    if (widget.stickyOffset != old.stickyOffset) {
      old.stickyOffset.removeListener(_onOffsetChanged);
      widget.stickyOffset.addListener(_onOffsetChanged);
    }
    _entries = _compute();
  }

  @override
  void dispose() {
    widget.stickyOffset.removeListener(_onOffsetChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    if (entries.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final background = widget.style.palette.background ?? scheme.surface;
    final foreground =
        widget.style.palette.foreground ?? widget.style.palette.bracket;
    final height = math.max(0.0, entries.last.top + widget.rowHeight);
    if (height <= 0) return const SizedBox.shrink();
    final slots = <Widget>[];
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      // A pushed row tucks underneath the row above it: clip it at that
      // row's bottom edge so transparent rows never paint over each
      // other's text.
      final clipTop = i == 0
          ? 0.0
          : math.max(0.0, entries[i - 1].top + widget.rowHeight);
      final slotBottom = entry.top + widget.rowHeight;
      final visibleHeight = slotBottom - clipTop;
      if (visibleHeight <= 0) continue;
      slots.add(
        PositionedDirectional(
          top: clipTop,
          start: 0,
          end: 0,
          height: visibleHeight,
          child: ClipRect(
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                PositionedDirectional(
                  top: entry.top - clipTop,
                  start: 0,
                  end: 0,
                  height: widget.rowHeight,
                  child: widget.rowBuilder(context, entry),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SizedBox(
        key: const ValueKey('jsonTreeStickyParents'),
        height: height,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: background)),
              for (final slot in slots) slot,
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                height: 1,
                child: ColoredBox(color: foreground.withValues(alpha: 0.14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How the node editor is presented for one edit.
enum _NodeEditorPresentation { inline, bottomSheet, dialog }

/// Permission target and action captured when a provisional insert starts.
///
/// Stored on the session as an opaque value so a replacement pane can
/// revalidate the original authorization after a rekey.
class _ProvisionalPermission {
  const _ProvisionalPermission({required this.nodeId, required this.action});

  final JsonNodeId nodeId;
  final JsonEditAction action;
}
