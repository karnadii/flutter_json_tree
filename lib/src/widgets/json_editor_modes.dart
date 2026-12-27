// ignore_for_file: prefer_initializing_formals

import 'package:material_ui/material_ui.dart';

import '../controller/json_editor_controller.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_editor_button.dart';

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
  /// Creates a mode toggle bound to [mode] / [onChanged].
  const JsonModeToggle({
    super.key,
    JsonEditorMode? mode,
    @Deprecated('Use mode. Will be removed in 1.0.0.') JsonEditorMode? viewMode,
    required this.onChanged,
    this.strings,
    this.style,
    this.hasPendingCodeDraft = false,
  }) : assert(mode != null || viewMode != null, 'mode is required'),
       mode = mode ?? viewMode ?? JsonEditorMode.tree,
       _controller = null;

  /// Creates a mode toggle bound to an editor [controller].
  ///
  /// Taps call `controller.requestMode`, so a built-in guard (for example
  /// an invalid in-progress edit in the active mode) can refuse the switch.
  const JsonModeToggle.controlled({
    super.key,
    required JsonEditorController controller,
    this.strings,
    this.style,
  }) : _controller = controller,
       hasPendingCodeDraft = false,
       mode = JsonEditorMode.tree,
       onChanged = _neverChanges;

  static void _neverChanges(JsonEditorMode _) {}

  final JsonEditorController? _controller;

  /// The currently active mode (value form only).
  final JsonEditorMode mode;

  /// The old name of [mode].
  @Deprecated('Use mode. Will be removed in 1.0.0.')
  JsonEditorMode get viewMode => mode;

  /// Called when another mode is tapped (value form only).
  final ValueChanged<JsonEditorMode> onChanged;

  /// Labels override; falls back to localized [JsonEditorStrings], then
  /// English defaults.
  final JsonEditorStrings? strings;

  /// Visual style override; defaults to the inherited [JsonEditorTheme].
  final JsonEditorStyle? style;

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
  JsonEditorMode? _lastMode;
  bool _lastPending = false;

  JsonEditorController? get _controller => widget._controller;

  void _syncSnapshot() {
    _lastMode = _controller?.mode;
    _lastPending = _controller?.hasPendingCodeDraft ?? false;
  }

  void _handleModeChanged() {
    if (!mounted) return;
    final nextMode = _controller?.mode;
    if (nextMode == _lastMode) return;
    _lastMode = nextMode;
    setState(() {});
  }

  void _handlePendingChanged() {
    if (!mounted) return;
    final nextPending = _controller?.hasPendingCodeDraft ?? false;
    if (nextPending == _lastPending) return;
    _lastPending = nextPending;
    setState(() {});
  }

  void _attachController(JsonEditorController? controller) {
    controller?.modeListenable.addListener(_handleModeChanged);
    controller?.pendingCodeDraftListenable.addListener(_handlePendingChanged);
  }

  void _detachController(JsonEditorController? controller) {
    controller?.modeListenable.removeListener(_handleModeChanged);
    controller?.pendingCodeDraftListenable.removeListener(
      _handlePendingChanged,
    );
  }

  @override
  void initState() {
    super.initState();
    _attachController(_controller);
    _syncSnapshot();
  }

  @override
  void didUpdateWidget(JsonModeToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget._controller != widget._controller) {
      _detachController(oldWidget._controller);
      _attachController(widget._controller);
    }
    _syncSnapshot();
  }

  @override
  void dispose() {
    _detachController(_controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return _buildToggle(
        context,
        widget.mode,
        widget.onChanged,
        showPendingCodeDraft: widget.hasPendingCodeDraft,
      );
    }
    return _buildToggle(
      context,
      controller.mode,
      (next) => controller.requestMode(next),
      showPendingCodeDraft: controller.hasPendingCodeDraft,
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
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final barMetrics = JsonEditorButtonSize.forBar(
      context,
      style: style,
    ).metrics;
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
        final touch = barMetrics.tapInset > 0;
        return SegmentedButton<JsonEditorMode>(
          showSelectedIcon: false,
          style: ButtonStyle(
            visualDensity: touch
                ? VisualDensity.standard
                : VisualDensity.compact,
            tapTargetSize: touch
                ? MaterialTapTargetSize.padded
                : MaterialTapTargetSize.shrinkWrap,
            minimumSize: WidgetStatePropertyAll(Size(0, barMetrics.height)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: barMetrics.horizontalPadding),
            ),
            // A button text style replaces the theme's: keep the app's font.
            textStyle: WidgetStatePropertyAll(
              Theme.of(context).textTheme.labelLarge
                      ?.merge(barMetrics.textStyle) ??
                  barMetrics.textStyle,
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
                borderRadius: BorderRadius.circular(barMetrics.radius),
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
                          Icon(icons[value.index], size: barMetrics.iconSize),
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
                    : Icon(icons[value.index], size: barMetrics.iconSize),
                // A tooltip repeating the visible label would be read twice.
                tooltip: value == JsonEditorMode.code && showPendingCodeDraft
                    ? resolved.codePendingDraft
                    : compact
                    ? labels[value.index]
                    : null,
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
