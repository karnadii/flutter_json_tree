import 'package:material_ui/material_ui.dart';

import '../controller/json_document_controller.dart';
import '../core/json_document_change.dart';
import '../core/json_edit_validation.dart';
import '../controller/json_editor_controller.dart';
import '../core/json_parser.dart'
    show kMaxJsonDepth, kMaxJsonNodes, kDefaultNestedJsonStringMaxLength;
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_material_theme.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'json_code.dart';
import 'json_document_host.dart';
import 'json_editor_modes.dart';
import 'json_editor_options.dart';
import 'json_editor_toolbar.dart';
import 'json_table.dart';
import 'json_tree.dart';
import 'json_tree_slot_builders.dart';

/// Switchable JSON editor hosting Tree, Code, and Table presentations of
/// one document.
///
/// Use [JsonEditor] with `data` when the widget should own its document
/// controller and editor controller, starting in [initialMode]. Use
/// [JsonEditor.controlled] with a caller-owned `JsonEditorController` to
/// drive mode switches programmatically through `requestMode` (guarded:
/// an invalid in-progress tree or table edit refuses the switch and keeps
/// its draft, focus, and error) and to keep each mode's session alive
/// across switches. Code drafts are never applied or discarded by
/// switching; they live in the code session.
///
/// Only this host switches modes — standalone `JsonTree`, `JsonCode`, and
/// `JsonTable` panes never do. Editing is opt-in on every entry point:
/// [readOnly] defaults to `true`, and switching modes never grants write
/// access. Changes made in any mode are one shared, validated undo
/// history owned by the document controller.
///
/// Each mode receives only its own typed options group ([treeOptions],
/// [codeOptions], [tableOptions]); changing one group leaves the other two
/// intact.
class JsonEditor extends StatefulWidget {
  /// Creates an editor host that parses [data] with internally owned
  /// controllers, starting in [initialMode].
  const JsonEditor({
    super.key,
    this.data,
    this.initialMode = JsonEditorMode.tree,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.treeOptions = const JsonTreeOptions(),
    this.codeOptions = const JsonCodeOptions(),
    this.tableOptions = const JsonTableOptions(),
    this.showModeToggle = true,
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.showSelectionBar = true,
    this.treeSelectionBarBuilder,
    this.tableSelectionBarBuilder,
    this.showStatusBar = true,
    this.treeStatusBarBuilder,
    this.codeStatusBarBuilder,
    this.tableStatusBarBuilder,
    this.treeSearchBarBuilder,
    this.codeSearchBarBuilder,
    this.tableSearchBarBuilder,
    this.onEditRejected,
    this.onJsonCopied,
    this.onPathCopied,
    this.showSearchBar = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
    this.maxParseDepth = kMaxJsonDepth,
    this.maxParseNodes = kMaxJsonNodes,
    this.parseInIsolate = false,
    this.parseNestedJsonStrings = false,
    this.nestedJsonStringMaxLength = kDefaultNestedJsonStringMaxLength,
    this.onChanged,
    this.validator,
    this.schema,
  }) : controller = null;

  /// Creates an editor host driven by an externally owned [controller].
  ///
  /// The controller's document is expected to have data already loaded.
  /// The widget never loads or disposes the caller's controllers; dispose
  /// the editor controller (which disposes its sessions) before its
  /// document controller.
  const JsonEditor.controlled({
    super.key,
    required this.controller,
    this.readOnly = true,
    this.canEdit,
    this.style,
    this.strings,
    this.treeOptions = const JsonTreeOptions(),
    this.codeOptions = const JsonCodeOptions(),
    this.tableOptions = const JsonTableOptions(),
    this.showModeToggle = true,
    this.showScrollbar = true,
    this.scrollbarThumbVisibility,
    this.showToolbar = true,
    this.toolbarBuilder,
    this.showSelectionBar = true,
    this.treeSelectionBarBuilder,
    this.tableSelectionBarBuilder,
    this.showStatusBar = true,
    this.treeStatusBarBuilder,
    this.codeStatusBarBuilder,
    this.tableStatusBarBuilder,
    this.treeSearchBarBuilder,
    this.codeSearchBarBuilder,
    this.tableSearchBarBuilder,
    this.onEditRejected,
    this.onJsonCopied,
    this.onPathCopied,
    this.showSearchBar = false,
    this.enableSearchShortcut = true,
    this.onSearchVisibilityChanged,
    this.loadingBuilder,
    this.errorBuilder,
    this.emptyBuilder,
    this.narrowLayoutBreakpoint = 520,
  }) : data = null,
       initialMode = JsonEditorMode.tree,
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

  /// Mode shown first (owned constructor only; controlled hosts observe
  /// their controller's mode).
  final JsonEditorMode initialMode;

  /// Externally owned editor controller (controlled constructor only).
  final JsonEditorController? controller;

  /// Whether editing is disabled in every mode. Defaults to `true`;
  /// switching modes never grants write access.
  final bool readOnly;

  /// Per-node editing permission enforced in every mode.
  ///
  /// The host combines this gate with any `canEdit` in [treeOptions] and
  /// [tableOptions] (an action is allowed only when every supplied gate
  /// allows it) and passes the combined gate to both the Tree and Table
  /// panes, so a node locked in one mode stays locked in the other. Code
  /// mode replaces the whole document and cannot enforce per-node
  /// permissions, so it is read-only whenever any gate is supplied.
  final JsonEditorCanEdit? canEdit;

  /// Visual style override shared by all modes.
  final JsonEditorStyle? style;

  /// Localized labels override shared by all modes.
  final JsonEditorStrings? strings;

  /// Tree-specific behavior settings.
  final JsonTreeOptions treeOptions;

  /// Code-specific behavior settings.
  final JsonCodeOptions codeOptions;

  /// Table-specific behavior settings.
  final JsonTableOptions tableOptions;

  /// Whether the built-in mode switcher is shown above the toolbar.
  ///
  /// Suppress it to place a detachable `JsonModeToggle.controlled` (bound
  /// to the same editor controller) anywhere else.
  final bool showModeToggle;

  /// Whether panes can display scrollbars.
  final bool showScrollbar;

  /// Optional scrollbar thumb visibility override.
  final bool? scrollbarThumbVisibility;

  /// Whether each pane's shared toolbar is shown.
  final bool showToolbar;

  /// Builds custom toolbar content for the active pane.
  final JsonEditorToolbarBuilder? toolbarBuilder;

  /// Whether the Tree/Table selection bar is shown while rows are
  /// selected (Code has no selection bar).
  final bool showSelectionBar;

  /// Builds custom Tree selection-bar content.
  final JsonTreeSelectionBarBuilder? treeSelectionBarBuilder;

  /// Builds custom Table selection-bar content.
  final JsonTableSelectionBarBuilder? tableSelectionBarBuilder;

  /// Whether each pane's shared status bar is shown.
  final bool showStatusBar;

  /// Builds custom Tree status-bar content.
  final JsonTreeStatusBarBuilder? treeStatusBarBuilder;

  /// Builds custom Code status-bar content.
  final JsonCodeStatusBarBuilder? codeStatusBarBuilder;

  /// Builds custom Table status-bar content.
  final JsonTableStatusBarBuilder? tableStatusBarBuilder;

  /// Builds custom Tree search-bar content.
  final JsonTreeSearchBarBuilder? treeSearchBarBuilder;

  /// Builds custom Code search-bar content.
  final JsonCodeSearchBarBuilder? codeSearchBarBuilder;

  /// Builds custom Table search-bar content.
  final JsonTableSearchBarBuilder? tableSearchBarBuilder;

  /// Whether the active pane's Find panel starts visible.
  ///
  /// Each pane (tree, code, table) keeps its own independent search state
  /// in its session; this only seeds initial visibility.
  final bool showSearchBar;

  /// Called whenever the active pane's edit is rejected by validation.
  ///
  /// Forwarded to whichever pane (Tree, Code, or Table) is active.
  final ValueChanged<JsonEditResult>? onEditRejected;

  /// Called when a JSON value is copied in the active pane.
  ///
  /// Forwarded to the Tree, Code, and Table panes.
  final ValueChanged<String>? onJsonCopied;

  /// Called when a path is copied in the active pane.
  ///
  /// Forwarded to the Tree and Table panes (Code copies whole documents,
  /// not paths).
  final ValueChanged<String>? onPathCopied;

  /// Whether `Ctrl`/`Cmd`+`F` toggles the active pane's Find panel.
  final bool enableSearchShortcut;

  /// Called when user interaction shows or hides the active pane's Find.
  final ValueChanged<bool>? onSearchVisibilityChanged;

  /// Loading state builder (owned async parses).
  final WidgetBuilder? loadingBuilder;

  /// Error state builder.
  final JsonEditorErrorBuilder? errorBuilder;

  /// Empty state builder.
  final WidgetBuilder? emptyBuilder;

  /// Width below which toolbar actions collapse to icons.
  final double narrowLayoutBreakpoint;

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
  State<JsonEditor> createState() => _JsonEditorState();
}

class _JsonEditorState extends State<JsonEditor> {
  JsonEditorController? _editor;
  bool _ownsEditor = true;

  List<JsonEditorCanEdit>? _gateSources;
  JsonEditorCanEdit? _combinedGate;

  /// The permission gate every pane enforces, or `null` when unrestricted.
  ///
  /// Memoized by the identity of its sources so the options passed to the
  /// panes stay equal across rebuilds.
  JsonEditorCanEdit? get _effectiveCanEdit {
    final sources = [
      ?widget.canEdit,
      ?widget.treeOptions.canEdit,
      ?widget.tableOptions.canEdit,
    ];
    final previous = _gateSources;
    if (previous != null &&
        previous.length == sources.length &&
        Iterable<int>.generate(sources.length)
            .every((i) => identical(previous[i], sources[i]))) {
      return _combinedGate;
    }
    _gateSources = sources;
    return _combinedGate = switch (sources) {
      [] => null,
      [final only] => only,
      _ => (node, action) => sources.every((gate) => gate(node, action)),
    };
  }

  /// Returns the editor controller for [document], creating (or adopting)
  /// it as needed.
  JsonEditorController _editorFor(JsonDocumentController document) {
    final existing = _editor;
    if (existing != null && identical(existing.document, document)) {
      return existing;
    }
    if (_ownsEditor) existing?.dispose();
    _ownsEditor = false;
    final created = JsonEditorController(
      document: document,
      initialMode: widget.initialMode,
    );
    _editor = created;
    // Owned editors created here are disposed with this state. Marking via
    // a wrapper: the host owns the document; the editor is ours to dispose.
    _ownsEditor = true;
    return created;
  }

  @override
  void initState() {
    super.initState();
    final supplied = widget.controller;
    if (supplied != null) {
      _editor = supplied;
      _ownsEditor = false;
    }
  }

  @override
  void didUpdateWidget(JsonEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      if (_ownsEditor) _editor?.dispose();
      _editor = widget.controller;
      _ownsEditor = widget.controller == null;
    }
  }

  @override
  void dispose() {
    if (_ownsEditor) _editor?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final supplied = widget.controller;
    return Theme(
      data: jsonEditorMaterialTheme(context, style),
      child: JsonDocumentHost(
        document: supplied?.document,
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
          final editor = supplied != null ? _editor! : _editorFor(document);
          return ListenableBuilder(
            listenable: editor.modeListenable,
            builder: (context, _) =>
                _buildMode(context, editor, document, style),
          );
        },
      ),
    );
  }

  Widget _buildMode(
    BuildContext context,
    JsonEditorController editor,
    JsonDocumentController document,
    JsonEditorStyle style,
  ) {
    final mode = editor.mode;
    final canEdit = _effectiveCanEdit;
    final Widget pane = switch (mode) {
      JsonEditorMode.tree => JsonTree.controlled(
        document: document,
        session: editor.treeSession,
        readOnly: widget.readOnly,
        style: style,
        strings: widget.strings,
        options: canEdit == null
            ? widget.treeOptions
            : widget.treeOptions.copyWith(canEdit: () => canEdit),
        showScrollbar: widget.showScrollbar,
        scrollbarThumbVisibility: widget.scrollbarThumbVisibility,
        showToolbar: widget.showToolbar,
        toolbarBuilder: widget.toolbarBuilder,
        showSelectionBar: widget.showSelectionBar,
        selectionBarBuilder: widget.treeSelectionBarBuilder,
        showStatusBar: widget.showStatusBar,
        statusBarBuilder: widget.treeStatusBarBuilder,
        searchBarBuilder: widget.treeSearchBarBuilder,
        showSearchBar: widget.showSearchBar,
        onEditRejected: widget.onEditRejected,
        onJsonCopied: widget.onJsonCopied,
        onPathCopied: widget.onPathCopied,
        enableSearchShortcut: widget.enableSearchShortcut,
        onSearchVisibilityChanged: widget.onSearchVisibilityChanged,
        loadingBuilder: widget.loadingBuilder,
        errorBuilder: widget.errorBuilder,
        emptyBuilder: widget.emptyBuilder,
        narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
        transitionGuardSink: editor.setTransitionGuard,
      ),
      JsonEditorMode.code => JsonCode.controlled(
        document: document,
        session: editor.codeSession,
        autofocus: !widget.readOnly,
        // A full replacement cannot enforce per-node permissions.
        readOnly: widget.readOnly || canEdit != null,
        style: style,
        strings: widget.strings,
        options: widget.codeOptions,
        showScrollbar: widget.showScrollbar,
        scrollbarThumbVisibility: widget.scrollbarThumbVisibility,
        showToolbar: widget.showToolbar,
        toolbarBuilder: widget.toolbarBuilder,
        showStatusBar: widget.showStatusBar,
        statusBarBuilder: widget.codeStatusBarBuilder,
        searchBarBuilder: widget.codeSearchBarBuilder,
        showSearchBar: widget.showSearchBar,
        enableSearchShortcut: widget.enableSearchShortcut,
        onSearchVisibilityChanged: widget.onSearchVisibilityChanged,
        loadingBuilder: widget.loadingBuilder,
        errorBuilder: widget.errorBuilder,
        emptyBuilder: widget.emptyBuilder,
        narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
        onEditRejected: widget.onEditRejected,
        onJsonCopied: widget.onJsonCopied,
      ),
      JsonEditorMode.table => JsonTable.controlled(
        document: document,
        session: editor.tableSession,
        readOnly: widget.readOnly,
        style: style,
        strings: widget.strings,
        options: canEdit == null
            ? widget.tableOptions
            : widget.tableOptions.copyWith(canEdit: () => canEdit),
        showScrollbar: widget.showScrollbar,
        scrollbarThumbVisibility: widget.scrollbarThumbVisibility,
        showToolbar: widget.showToolbar,
        toolbarBuilder: widget.toolbarBuilder,
        showSelectionBar: widget.showSelectionBar,
        selectionBarBuilder: widget.tableSelectionBarBuilder,
        showStatusBar: widget.showStatusBar,
        statusBarBuilder: widget.tableStatusBarBuilder,
        searchBarBuilder: widget.tableSearchBarBuilder,
        showSearchBar: widget.showSearchBar,
        enableSearchShortcut: widget.enableSearchShortcut,
        onSearchVisibilityChanged: widget.onSearchVisibilityChanged,
        loadingBuilder: widget.loadingBuilder,
        errorBuilder: widget.errorBuilder,
        emptyBuilder: widget.emptyBuilder,
        narrowLayoutBreakpoint: widget.narrowLayoutBreakpoint,
        onEditRejected: widget.onEditRejected,
        onJsonCopied: widget.onJsonCopied,
        onPathCopied: widget.onPathCopied,
        transitionGuardSink: editor.setTransitionGuard,
      ),
    };
    if (!widget.showModeToggle) return pane;
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final scheme = Theme.of(context).colorScheme;
    final baseSurface = style.palette.background ?? scheme.surface;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final isDark =
        ThemeData.estimateBrightnessForColor(baseSurface) == Brightness.dark;
    final headerSurface = Color.alphaBlend(
      foreground.withValues(alpha: isDark ? 0.04 : 0.025),
      baseSurface,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: headerSurface,
            border: Border(
              bottom: BorderSide(color: foreground.withValues(alpha: 0.14)),
            ),
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: chrome.barPadding,
              child: JsonModeToggle.controlled(
                controller: editor,
                strings: widget.strings,
              ),
            ),
          ),
        ),
        Expanded(child: pane),
      ],
    );
  }
}
