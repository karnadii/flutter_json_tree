// ignore_for_file: prefer_initializing_formals

import 'package:material_ui/material_ui.dart';

import '../controller/json_code_session.dart';
import '../controller/json_editor_controller.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_theme.dart';

/// Which presentation a `JsonEditor` shows for its document.
///
/// Tree mode is the virtualized row tree. Code mode shows the document as
/// syntax-highlighted text that can be edited and applied as one undoable
/// step. Table mode tabulates an array of objects with sortable columns
/// and inline cell editing. All modes share one document controller, its
/// history, and one lazy session per mode; only `JsonEditor` switches
/// modes, through `JsonEditorController.requestMode`.
enum JsonEditorMode {
  /// The virtualized expandable row tree.
  tree,

  /// Syntax-highlighted JSON text; opens directly in its editor when
  /// editing is enabled.
  code,

  /// Arrays of objects as a sortable, cell-editable table.
  table,
}

/// Segmented switch between the [JsonEditorMode]s.
///
/// Detachable like the other chrome widgets: place it in an app bar or
/// toolbar. The value form reports taps through `onChanged`; the
/// `controlled` form binds directly to a [JsonEditorController] and calls
/// its guarded `requestMode`, so detachable and built-in switches behave
/// identically.
class JsonModeToggle extends StatefulWidget {
  /// Creates a mode toggle bound to [viewMode] / [onChanged].
  const JsonModeToggle({
    super.key,
    required this.viewMode,
    required this.onChanged,
    this.strings,
    this.hasPendingCodeDraft = false,
  }) : _controller = null;

  /// Creates a mode toggle bound to an editor [controller].
  ///
  /// Taps call `controller.requestMode`, so a built-in guard (for example
  /// an invalid in-progress edit in the active mode) can refuse the switch.
  const JsonModeToggle.controlled({
    super.key,
    required JsonEditorController controller,
    this.strings,
  }) : _controller = controller,
       hasPendingCodeDraft = false,
       viewMode = JsonEditorMode.tree,
       onChanged = _neverChanges;

  static void _neverChanges(JsonEditorMode _) {}

  final JsonEditorController? _controller;

  /// The currently active mode (value form only).
  final JsonEditorMode viewMode;

  /// Called when another mode is tapped (value form only).
  final ValueChanged<JsonEditorMode> onChanged;

  /// Labels override; falls back to localized [JsonEditorStrings], then
  /// English defaults.
  final JsonEditorStrings? strings;

  /// Whether to show the pending-draft indicator dot on the Code segment
  /// (value form only; the controlled form derives it from the editor
  /// controller's code session).
  ///
  /// Hosts using the value form set this from their code session's
  /// `isDiverged` state.
  final bool hasPendingCodeDraft;

  @override
  State<JsonModeToggle> createState() => _JsonModeToggleState();
}

class _JsonModeToggleState extends State<JsonModeToggle> {
  JsonCodeSession? _codeSession;
  bool _sessionCheckScheduled = false;
  JsonEditorMode? _lastMode;
  bool _lastDiverged = false;

  JsonEditorController? get _controller => widget._controller;

  void _syncSnapshot() {
    _lastMode = _controller?.mode;
    _lastDiverged = _codeSession?.isDiverged ?? false;
  }

  void _handleControllerChange() {
    if (!mounted) return;
    _maybeSubscribeToCodeSession();
    final nextMode = _controller?.mode;
    final nextDiverged = _codeSession?.isDiverged ?? false;
    if (nextMode == _lastMode && nextDiverged == _lastDiverged) return;
    _lastMode = nextMode;
    _lastDiverged = nextDiverged;
    setState(() {});
  }

  /// Subscribes to the editor's code session without creating it: when it
  /// does not exist yet, a post-frame check subscribes once a sibling or
  /// host build (entering Code mode, or the first frame) creates it. This
  /// avoids notifying listeners while a build is in progress.
  void _maybeSubscribeToCodeSession() {
    final controller = _controller;
    if (controller == null || _codeSession != null) return;
    if (controller.hasCodeSession) {
      final session = controller.codeSession;
      _codeSession = session;
      session.addListener(_handleControllerChange);
      return;
    }
    if (_sessionCheckScheduled) return;
    _sessionCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sessionCheckScheduled = false;
      if (!mounted) return;
      final before = _codeSession;
      _maybeSubscribeToCodeSession();
      if (!identical(before, _codeSession) && mounted) {
        final nextMode = _controller?.mode;
        final nextDiverged = _codeSession?.isDiverged ?? false;
        if (nextMode != _lastMode || nextDiverged != _lastDiverged) {
          _lastMode = nextMode;
          _lastDiverged = nextDiverged;
          setState(() {});
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _controller?.modeListenable.addListener(_handleControllerChange);
    _maybeSubscribeToCodeSession();
    _syncSnapshot();
  }

  @override
  void didUpdateWidget(JsonModeToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget._controller != widget._controller) {
      oldWidget._controller?.modeListenable.removeListener(
        _handleControllerChange,
      );
      _codeSession?.removeListener(_handleControllerChange);
      _codeSession = null;
      _controller?.modeListenable.addListener(_handleControllerChange);
    }
    _maybeSubscribeToCodeSession();
    _syncSnapshot();
  }

  @override
  void dispose() {
    _controller?.modeListenable.removeListener(_handleControllerChange);
    _codeSession?.removeListener(_handleControllerChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return _buildToggle(
        context,
        widget.viewMode,
        widget.onChanged,
        showPendingCodeDraft: widget.hasPendingCodeDraft,
      );
    }
    return _buildToggle(
      context,
      controller.mode,
      (next) => controller.requestMode(next),
      showPendingCodeDraft: _codeSession?.isDiverged ?? false,
    );
  }

  Widget _buildToggle(
    BuildContext context,
    JsonEditorMode mode,
    ValueChanged<JsonEditorMode> handler, {
    required bool showPendingCodeDraft,
  }) {
    final resolved =
        widget.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    final style = JsonEditorTheme.resolve(context);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final accent = style.palette.focusRing;
    final labels = [resolved.treeMode, resolved.codeMode, resolved.tableMode];
    const icons = [
      Icons.account_tree_outlined,
      Icons.code_rounded,
      Icons.table_chart_outlined,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final compact = constraints.maxWidth < 276 * scale;
        return SegmentedButton<JsonEditorMode>(
          showSelectedIcon: false,
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            minimumSize: WidgetStatePropertyAll(Size(0, chrome.buttonExtent)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: chrome.buttonHorizontalPadding),
            ),
            textStyle: WidgetStatePropertyAll(
              TextStyle(fontSize: chrome.fontSize, fontWeight: FontWeight.w500),
            ),
            foregroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) return accent;
              return foreground.withValues(alpha: 0.78);
            }),
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return accent.withValues(alpha: 0.14);
              }
              return Colors.transparent;
            }),
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.hovered)) {
                return foreground.withValues(alpha: 0.06);
              }
              if (states.contains(WidgetState.pressed)) {
                return foreground.withValues(alpha: 0.1);
              }
              return null;
            }),
            side: WidgetStatePropertyAll(
              BorderSide(color: foreground.withValues(alpha: 0.18)),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(chrome.buttonRadius),
              ),
            ),
          ),
          segments: [
            for (final value in JsonEditorMode.values)
              ButtonSegment<JsonEditorMode>(
                value: value,
                icon: value == JsonEditorMode.code && showPendingCodeDraft
                    ? Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(icons[value.index], size: chrome.iconSize),
                          PositionedDirectional(
                            top: -2,
                            end: -3,
                            child: Semantics(
                              container: true,
                              label: resolved.codePendingDraft,
                              child: Container(
                                key: const ValueKey(
                                  'jsonModeTogglePendingDraftDot',
                                ),
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Icon(icons[value.index], size: chrome.iconSize),
                tooltip: value == JsonEditorMode.code && showPendingCodeDraft
                    ? resolved.codePendingDraft
                    : labels[value.index],
                label: compact
                    ? null
                    : Text(
                        labels[value.index],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
          ],
          selected: {mode},
          onSelectionChanged: (value) => handler(value.first),
        );
      },
    );
  }
}
