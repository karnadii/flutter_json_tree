import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controller/json_document_controller.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';

/// A single toolbar action: label, icon, availability, and invocation.
///
/// Buttons, overflow-less compact layouts, custom builders, semantics, and
/// keyboard shortcuts all read the same command state. Permissions and
/// targets are rechecked by the invoker when a command runs, so a stale
/// command can never bypass the active mode's editing rules.
@immutable
class JsonEditorCommand {
  /// Creates a command.
  const JsonEditorCommand({
    required this.id,
    required this.label,
    required this.icon,
    this.tooltip,
    this.enabled = true,
    this.primary = false,
    this.destructive = false,
    required this.onInvoke,
  });

  /// Stable identifier (for example `undo`, `copy`, `apply`).
  final String id;

  /// Visible label in wide layouts and the tooltip in compact layouts.
  final String label;

  /// Action icon.
  final IconData icon;

  /// Tooltip override; defaults to [label].
  final String? tooltip;

  /// Whether the command can run right now.
  final bool enabled;

  /// Whether this is the sole filled primary action (Apply).
  final bool primary;

  /// Whether this is a destructive command (Remove/Clear styling).
  final bool destructive;

  /// Runs the command. Ignored while disabled (the button is disabled).
  final VoidCallback? onInvoke;

  /// Resolved tooltip text.
  String get resolvedTooltip => tooltip ?? label;
}

/// Context passed to a [JsonEditorToolbarBuilder].
///
/// Exposes the same action availability, callbacks, labels, and status the
/// default toolbar renders, so custom bars follow identical permission
/// rules. Suppressing the default bar must leave an accessible route to
/// commit or discard an active draft.
@immutable
class JsonEditorToolbarDetails {
  /// Creates toolbar details.
  const JsonEditorToolbarDetails({
    required this.document,
    required this.readOnly,
    required this.undo,
    required this.redo,
    required this.canUndo,
    required this.canRedo,
    required this.isDirty,
    required this.markClean,
    required this.statusMessage,
    required this.commands,
    required this.style,
    required this.strings,
  });

  /// Document controller supplying the document and history state.
  final JsonDocumentController document;

  /// Whether the active pane is read-only.
  final bool readOnly;

  /// Undoes the active history target (typing or document, mode-scoped).
  final VoidCallback undo;

  /// Redoes the active history target.
  final VoidCallback redo;

  /// Whether undo is currently available.
  final bool canUndo;

  /// Whether redo is currently available.
  final bool canRedo;

  /// Whether the document differs from its clean baseline.
  final bool isDirty;

  /// Marks the current document as the clean baseline.
  final VoidCallback markClean;

  /// Transient status text (edit announcements, match counts), or `null`.
  final String? statusMessage;

  /// Mode commands after history, in display order.
  final List<JsonEditorCommand> commands;

  /// Resolved style for the surrounding pane.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;
}

/// Builds custom content for a toolbar slot.
///
/// Receives the default toolbar (history, commands, status, and trailing
/// actions) so hosts can wrap, relocate, or replace it while keeping the
/// same permission-checked actions.
typedef JsonEditorToolbarBuilder = Widget Function(
  BuildContext context,
  JsonEditorToolbarDetails details,
  Widget defaultToolbar,
);

/// Shared toolbar for every JSON pane: history, mode commands, status, and
/// trailing actions with one sizing policy, one action order, and one
/// compact layout.
///
/// Wide panes show labeled actions; narrow panes (below
/// [narrowLayoutBreakpoint] at the current text scale) switch to icons
/// with localized tooltips. Undo/Redo always lead (in that order), mode
/// commands follow, and the secondary action then Apply stay pinned to the
/// trailing edge. Apply is the sole filled primary action; destructive
/// commands get a distinct label and color. History commands are hidden
/// entirely in read-only mode.
class JsonEditorToolbar extends StatelessWidget {
  /// Creates a toolbar.
  const JsonEditorToolbar({
    super.key,
    required this.commands,
    this.document,
    this.readOnly = false,
    this.canUndo = false,
    this.canRedo = false,
    this.onUndo,
    this.onRedo,
    this.undoTooltip,
    this.redoTooltip,
    this.isDirty = false,
    this.statusMessage,
    this.style,
    this.strings,
    this.trailing = const [],
    this.narrowLayoutBreakpoint = 520,
    this.padding,
  });

  /// Mode commands after history, in display order.
  final List<JsonEditorCommand> commands;

  /// Document controller for dirty/history state when callbacks are not
  /// supplied explicitly. Prefer explicit callbacks for mode-scoped
  /// history routing (for example Code typing undo).
  final JsonDocumentController? document;

  /// Whether the pane is read-only (hides history commands).
  final bool readOnly;

  /// Whether undo is available.
  ///
  /// Falls back to [JsonDocumentController.canUndo] when omitted.
  final bool? canUndo;

  /// Whether redo is available.
  ///
  /// Falls back to [JsonDocumentController.canRedo] when omitted.
  final bool? canRedo;

  /// Undo callback; defaults to [JsonDocumentController.undo].
  final VoidCallback? onUndo;

  /// Redo callback; defaults to [JsonDocumentController.redo].
  final VoidCallback? onRedo;

  /// Tooltip override for undo (for example "Undo typing").
  final String? undoTooltip;

  /// Tooltip override for redo.
  final String? redoTooltip;

  /// Whether the document is dirty; defaults to the document controller.
  final bool? isDirty;

  /// Transient status text shown in the live region, or `null`.
  final String? statusMessage;

  /// Visual style override; resolves via [JsonEditorTheme.resolve].
  final JsonEditorStyle? style;

  /// Localized labels.
  final JsonEditorStrings? strings;

  /// Extra widgets appended after the built-in actions.
  final List<Widget> trailing;

  /// Width below which labeled actions collapse to icons.
  final double narrowLayoutBreakpoint;

  /// Padding around the bar contents; defaults from `style.metrics`.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: this.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final strings =
        this.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    final doc = document;
    final resolvedCanUndo = canUndo ?? doc?.canUndo ?? false;
    final resolvedCanRedo = canRedo ?? doc?.canRedo ?? false;
    final resolvedDirty = isDirty ?? doc?.isDirty ?? false;
    final paletteBg = style.palette.background;
    final surface = paletteBg != null && paletteBg.a > 0
        ? paletteBg
        : Theme.of(context).colorScheme.surface;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final accent = style.palette.focusRing;
    final resolvedPadding = (padding ?? chrome.barPadding).resolve(
      Directionality.of(context),
    );
    final barHeight = (chrome.buttonExtent + resolvedPadding.vertical)
        .clamp(32.0, 36.0)
        .toDouble();
    final disabledColor = foreground.withValues(alpha: 0.35);

    return Material(
      color: surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: foreground.withValues(alpha: 0.15)),
          ),
        ),
        child: SizedBox(
          height: barHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final compact =
                  constraints.maxWidth < narrowLayoutBreakpoint * scale;
              final dirtyLabel = Text(
                strings.edit.unsavedChanges,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: chrome.secondaryFontSize,
                  fontWeight: FontWeight.w500,
                  color: foreground.withValues(alpha: 0.8),
                ),
              );
              final dirtyDot = DecoratedBox(
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
                child: const SizedBox(
                  key: ValueKey('jsonEditorToolbarDirtyDot'),
                  width: 7,
                  height: 7,
                ),
              );

              Widget historyButton({
                required IconData icon,
                required String tooltip,
                required bool enabled,
                required VoidCallback? callback,
              }) {
                return IconButton(
                  icon: Icon(
                    icon,
                    size: chrome.iconSize,
                    color: enabled ? foreground : disabledColor,
                  ),
                  tooltip: tooltip,
                  padding: EdgeInsets.zero,
                  style: const ButtonStyle(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  constraints: BoxConstraints.tightFor(
                    width: chrome.buttonExtent,
                    height: math.min(chrome.buttonExtent, barHeight),
                  ),
                  onPressed: enabled ? callback : null,
                );
              }

              Widget commandButton(JsonEditorCommand command) {
                final callback = command.enabled ? command.onInvoke : null;
                if (compact) {
                  return command.primary
                      ? IconButton.filled(
                          tooltip: command.resolvedTooltip,
                          icon: Icon(command.icon),
                          onPressed: callback,
                        )
                      : IconButton(
                          tooltip: command.resolvedTooltip,
                          icon: Icon(
                            command.icon,
                            color: command.destructive
                                ? (style.palette.error ??
                                      Theme.of(context).colorScheme.error)
                                : null,
                          ),
                          onPressed: callback,
                        );
                }
                final label = Text(
                  command.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                );
                if (command.primary) {
                  return FilledButton.icon(
                    onPressed: callback,
                    icon: Icon(command.icon, size: 16),
                    label: label,
                  );
                }
                if (command.destructive) {
                  final errorColor =
                      style.palette.error ??
                      Theme.of(context).colorScheme.error;
                  return TextButton.icon(
                    onPressed: callback,
                    icon: Icon(command.icon, size: 16, color: errorColor),
                    label: DefaultTextStyle.merge(
                      style: TextStyle(color: errorColor),
                      child: label,
                    ),
                  );
                }
                return TextButton.icon(
                  onPressed: callback,
                  icon: Icon(command.icon, size: 16),
                  label: label,
                );
              }

              return Padding(
                padding: EdgeInsetsDirectional.only(
                  start: resolvedPadding.left,
                  end: resolvedPadding.right,
                ),
                child: Row(
                  children: [
                    if (!readOnly) ...[
                      historyButton(
                        icon: style.icons.undo,
                        tooltip: undoTooltip ?? strings.edit.undo,
                        enabled: resolvedCanUndo,
                        callback: onUndo ?? doc?.undo,
                      ),
                      const SizedBox(width: 2),
                      historyButton(
                        icon: style.icons.redo,
                        tooltip: redoTooltip ?? strings.edit.redo,
                        enabled: resolvedCanRedo,
                        callback: onRedo ?? doc?.redo,
                      ),
                      const SizedBox(width: 4),
                    ],
                    for (final command in commands)
                      Flexible(child: commandButton(command)),
                    Expanded(
                      child: Row(
                        children: [
                          if (resolvedDirty) ...[
                            const SizedBox(width: 6),
                            if (compact)
                              Tooltip(
                                message: strings.edit.unsavedChanges,
                                child: dirtyDot,
                              )
                            else ...[
                              dirtyDot,
                              const SizedBox(width: 6),
                              Flexible(child: dirtyLabel),
                            ],
                          ],
                          if (statusMessage != null &&
                              statusMessage!.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  statusMessage!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: chrome.secondaryFontSize,
                                    color: foreground.withValues(alpha: 0.75),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      ...trailing,
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
