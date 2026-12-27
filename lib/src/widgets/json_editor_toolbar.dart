import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_document_controller.dart';
import '../core/json_document.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/chrome_metrics.dart';
import '../theme/json_tree_style.dart';
import '../theme/json_tree_theme.dart';
import 'chrome/json_chrome_measure.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_menu.dart';
import 'chrome/json_editor_menu_button.dart';

/// Persists the document when the user presses the built-in Save button, or
/// `Ctrl`+`S` (`Cmd`+`S`).
///
/// Whatever the user is still typing is committed first. When that is not
/// possible, the pane shows why and nothing is saved.
///
/// Receives the immutable document snapshot being saved. When the returned
/// future (if any) completes normally and the document has not changed in
/// the meantime, the editor marks the document clean, so the Save button and
/// the unsaved-changes indicator disappear. If the callback throws, the
/// document stays dirty and the error is reported to the current zone.
typedef JsonEditorSaveCallback = FutureOr<void> Function(JsonDocument document);

/// Wraps [onSave] into the toolbar Save handler for [document], or returns
/// `null` when saving is not configured.
@internal
VoidCallback? jsonEditorSaveHandler(
  JsonDocumentController document,
  JsonEditorSaveCallback? onSave, {
  required bool Function() commitEdits,
}) {
  if (onSave == null) return null;
  return () => unawaited(() async {
    if (!commitEdits()) return;
    final snapshot = document.document;
    await onSave(snapshot);
    if (identical(document.document, snapshot)) document.markClean();
  }());
}

/// A single toolbar action: label, icon, availability, and invocation.
///
/// Buttons, overflow-less compact layouts, custom builders, semantics, and
/// keyboard shortcuts all read the same command state. Permissions and
/// targets are rechecked by the invoker when a command runs, so a stale
/// command can never bypass the active mode's editing rules.
@immutable
final class JsonEditorCommand {
  /// Creates a command.
  const JsonEditorCommand({
    required this.id,
    required this.label,
    required this.icon,
    this.tooltip,
    this.enabled = true,
    this.primary = false,
    this.destructive = false,
    this.toggle = false,
    this.selected = false,
    this.copied = false,
    this.iconOnly = false,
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

  /// Whether this command toggles a panel (for example Find) and renders
  /// with the toggle variant.
  final bool toggle;

  /// Selected state shown while [toggle] is active.
  final bool selected;

  /// Whether this is a copy command showing copied feedback right now.
  ///
  /// The toolbar renders the copied icon and label for the command while
  /// keeping its original width.
  final bool copied;

  /// Whether the toolbar always shows the icon alone, with [label] as its
  /// tooltip and screen reader name. Leaves room for the labels of the other
  /// commands.
  final bool iconOnly;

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
final class JsonEditorToolbarDetails {
  /// Creates toolbar details.
  @internal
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
    this.modeActions = const [],
    this.trailing = const [],
    this.onSave,
    this.undoTooltip,
    this.redoTooltip,
    this.narrowLayoutBreakpoint = 520,
    this.padding,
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

  /// Mode action widgets (for example the Table target picker), shown after
  /// the commands and before the flexible status space.
  final List<Widget> modeActions;

  /// Extra widgets appended after the built-in actions.
  final List<Widget> trailing;

  /// Runs the configured save, or `null` when the pane has no `onSave`.
  ///
  /// The default toolbar shows its Save button only while this is set and
  /// the document is dirty.
  final VoidCallback? onSave;

  /// Tooltip override for undo (for example "Undo typing").
  final String? undoTooltip;

  /// Tooltip override for redo.
  final String? redoTooltip;

  /// Width below which labeled actions collapse to icons.
  final double narrowLayoutBreakpoint;

  /// Padding around the bar contents; defaults from `style.metrics`.
  final EdgeInsetsGeometry? padding;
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
/// responsive layout.
///
/// Order is Undo, Redo, then the pane commands (Find, Copy, mode actions),
/// optional [modeActions] widgets, flexible status space, and finally the
/// secondary action paired with the primary Apply command. Labels never
/// ellipsize: wide panes show labeled buttons, narrower panes switch to
/// icon-only buttons with tooltips, and the lowest-priority commands
/// (mode actions first, then Copy, Find, Redo, Undo) move into a trailing
/// More menu built from the shared menu helper. Apply and its paired
/// secondary action never overflow and stay together at the trailing edge.
class JsonEditorToolbar extends StatelessWidget {
  /// Creates a toolbar.
  const JsonEditorToolbar({
    super.key,
    required this.commands,
    this.document,
    this.readOnly = false,
    this.canUndo,
    this.canRedo,
    this.onUndo,
    this.onRedo,
    this.undoTooltip,
    this.redoTooltip,
    this.isDirty,
    this.statusMessage,
    this.style,
    this.strings,
    this.trailing = const [],
    this.onSave,
    this.modeActions = const [],
    this.narrowLayoutBreakpoint = 520,
    this.padding,
  });

  /// Rebuilds a toolbar with the exact action state, callbacks, mode actions,
  /// tooltips, enabled states, style, and strings exposed by [details].
  JsonEditorToolbar.fromDetails(JsonEditorToolbarDetails details, {super.key})
    : commands = details.commands,
      document = details.document,
      readOnly = details.readOnly,
      canUndo = details.canUndo,
      canRedo = details.canRedo,
      onUndo = details.undo,
      onRedo = details.redo,
      undoTooltip = details.undoTooltip,
      redoTooltip = details.redoTooltip,
      isDirty = details.isDirty,
      statusMessage = details.statusMessage,
      style = details.style,
      strings = details.strings,
      trailing = details.trailing,
      onSave = details.onSave,
      modeActions = details.modeActions,
      narrowLayoutBreakpoint = details.narrowLayoutBreakpoint,
      padding = details.padding;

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

  /// Runs the save action, or `null` to omit the Save button.
  ///
  /// The button appears only while the document is dirty and the toolbar is
  /// not read-only.
  final VoidCallback? onSave;

  /// Mode action widgets (for example the table target picker) shown after
  /// the commands and before the flexible space.
  final List<Widget> modeActions;

  /// Width below which labeled actions collapse to icons.
  final double narrowLayoutBreakpoint;

  /// Padding around the bar contents; defaults from `style.metrics`.
  final EdgeInsetsGeometry? padding;

  /// Overflow priority tier for [command] (lower drops into More first).
  static int _priorityTier(JsonEditorCommand command) => switch (command.id) {
    'copy' => 1,
    'find' => 2,
    _ => 0,
  };

  static double _estimateWidth(Widget widget) {
    if (widget is SizedBox && widget.width != null) return widget.width!;
    if (widget is ConstrainedBox && widget.constraints.maxWidth.isFinite) {
      return widget.constraints.maxWidth;
    }
    return 120;
  }

  static double _estimateWidgets(List<Widget> widgets) {
    if (widgets.isEmpty) return 0;
    var total = 0.0;
    for (var i = 0; i < widgets.length; i++) {
      if (i > 0) total += 2;
      total += _estimateWidth(widgets[i]);
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final doc = document;
    final needsDocumentFallback =
        doc != null && (canUndo == null || canRedo == null || isDirty == null);
    if (!needsDocumentFallback) return _buildToolbar(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        doc.documentListenable,
        doc.metadataListenable,
      ]),
      builder: (context, _) => _buildToolbar(context),
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: this.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final strings =
        this.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    final doc = document;
    final resolvedCanUndo = readOnly
        ? false
        : (canUndo ?? doc?.canUndo ?? false);
    final resolvedCanRedo = readOnly
        ? false
        : (canRedo ?? doc?.canRedo ?? false);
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
    final buttonSize = JsonEditorButtonSize.forBar(context, style: style);
    final buttonMetrics = buttonSize.metrics;
    final barHeight = buttonMetrics.barHeight(resolvedPadding);
    final sidePadding = buttonMetrics.barPadding(resolvedPadding);
    final textScaler = MediaQuery.textScalerOf(context);

    double measureLabel(String text, {double? fontSize}) => fontSize == null
        ? buttonMetrics.measureLabel(context, text)
        : measureChromeTextWidth(
            text,
            TextStyle(fontSize: fontSize, fontWeight: FontWeight.w500),
            Directionality.of(context),
            textScaler,
          );

    double labeledWidth(JsonEditorCommand command) {
      if (command.iconOnly) return buttonMetrics.tapExtent;
      var labelWidth = measureLabel(command.label);
      if (command.copied || command.id == 'copy') {
        // Reserve the copied label's width so the copied state never
        // resizes the button.
        final copiedWidth = measureLabel(strings.copied);
        if (copiedWidth > labelWidth) labelWidth = copiedWidth;
      }
      return JsonEditorButton.estimateWidth(
        metrics: buttonMetrics,
        iconOnly: false,
        labelWidth: labelWidth,
        hasIcon: true,
      );
    }

    final buttonExtent = buttonMetrics.tapExtent;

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
              // The LayoutBuilder sees the full bar width; the row inside
              // the horizontal padding is what the commands must fit.
              final available = constraints.maxWidth.isFinite
                  ? (constraints.maxWidth - sidePadding.horizontal).clamp(
                      0.0,
                      double.infinity,
                    )
                  : narrowLayoutBreakpoint;
              final scale = textScaler.scale(14) / 14;
              const labeledGap = 4.0;
              final iconGap = buttonMetrics.iconGap;
              final historyShown = !readOnly;
              final historyWidth = historyShown
                  ? buttonExtent * 2 + labeledGap + 11
                  : 0.0;
              final primaryIndex = commands.indexWhere((c) => c.primary);
              final pinned = <JsonEditorCommand>{
                if (primaryIndex >= 0) ...[
                  commands[primaryIndex],
                  if (primaryIndex > 0) commands[primaryIndex - 1],
                ],
              };
              final unpinned = [
                for (final command in commands)
                  if (!pinned.contains(command)) command,
              ];
              final pinnedCommands = [
                for (final command in commands)
                  if (pinned.contains(command)) command,
              ];
              final modeWidth = _estimateWidgets(modeActions);
              final showSave = onSave != null && resolvedDirty && !readOnly;
              final saveLabeledWidth = showSave
                  ? JsonEditorButton.estimateWidth(
                      metrics: buttonMetrics,
                      iconOnly: false,
                      labelWidth: measureLabel(strings.edit.save),
                      hasIcon: true,
                    )
                  : 0.0;
              final otherTrailingWidth = _estimateWidgets(trailing);
              final hasTrailing = showSave || trailing.isNotEmpty;
              double trailingWidthWith(double saveWidth) =>
                  otherTrailingWidth +
                  (showSave ? saveWidth : 0) +
                  (showSave && trailing.isNotEmpty ? labeledGap : 0);
              final trailingLabeledWidth = trailingWidthWith(saveLabeledWidth);
              final trailingIconWidth = trailingWidthWith(buttonExtent);
              final bool labeledStage;
              if (available < narrowLayoutBreakpoint * scale) {
                labeledStage = false;
              } else {
                final dirtyLabeledWidth = resolvedDirty
                    ? 7 +
                          6 +
                          16 +
                          measureLabel(
                            strings.edit.unsavedChanges,
                            fontSize: chrome.secondaryFontSize,
                          )
                    : 0.0;
                var labeledTotal =
                    historyWidth +
                    modeWidth +
                    trailingLabeledWidth +
                    dirtyLabeledWidth;
                for (var i = 0; i < commands.length; i++) {
                  if (i > 0) labeledTotal += labeledGap;
                  labeledTotal += labeledWidth(commands[i]);
                }
                if (modeActions.isNotEmpty && commands.isNotEmpty) {
                  labeledTotal += 11;
                }
                if (hasTrailing &&
                    (commands.isNotEmpty || modeActions.isNotEmpty)) {
                  labeledTotal += labeledGap;
                }
                labeledStage = labeledTotal <= available;
              }

              final visibleUnpinned = List<JsonEditorCommand>.of(unpinned);
              final overflowed = <JsonEditorCommand>[];
              var showUndo = historyShown;
              var showRedo = historyShown;
              var overflowedUndo = false;
              var overflowedRedo = false;
              // Set when the mode actions have to be narrower than they want.
              double? modeLimit;
              if (!labeledStage) {
                double iconTotal() {
                  final widths = <double>[
                    if (showUndo) buttonExtent,
                    if (showRedo) buttonExtent,
                    for (final _ in visibleUnpinned) buttonExtent,
                    if (modeActions.isNotEmpty) modeWidth,
                    if (overflowed.isNotEmpty ||
                        overflowedUndo ||
                        overflowedRedo)
                      buttonExtent,
                    for (final _ in pinnedCommands) buttonExtent,
                    if (hasTrailing) trailingIconWidth,
                  ];
                  var total =
                      widths.fold<double>(0, (sum, w) => sum + w) +
                      iconGap * math.max(0, widths.length - 1);
                  if (showUndo || showRedo) total += 11;
                  if (modeActions.isNotEmpty && visibleUnpinned.isNotEmpty) {
                    total += 11;
                  }
                  if (resolvedDirty) total += 7 + 8;
                  return total;
                }

                // Drop lowest-priority commands first: mode actions, then
                // Copy, then Find. History drops only after every command.
                final droppable = <JsonEditorCommand>[...visibleUnpinned];
                droppable.sort((a, b) {
                  final tier = _priorityTier(a).compareTo(_priorityTier(b));
                  if (tier != 0) return tier;
                  return commands.indexOf(b).compareTo(commands.indexOf(a));
                });
                for (final candidate in droppable) {
                  if (iconTotal() <= available) break;
                  visibleUnpinned.remove(candidate);
                  overflowed.add(candidate);
                }
                if (iconTotal() > available && showRedo) {
                  showRedo = false;
                  overflowedRedo = true;
                }
                if (iconTotal() > available && showUndo) {
                  showUndo = false;
                  overflowedUndo = true;
                }
                final excess = iconTotal() - available;
                if (excess > 0 && modeActions.isNotEmpty) {
                  modeLimit = math.max(buttonExtent, modeWidth - excess);
                }
              }
              final hasOverflow =
                  overflowed.isNotEmpty || overflowedUndo || overflowedRedo;
              final iconOnly = !labeledStage;
              final gap = labeledStage ? labeledGap : iconGap;

              Widget commandButton(JsonEditorCommand command) {
                final callback = command.enabled ? command.onInvoke : null;
                final isCopy = command.copied || command.id == 'copy';
                final variant = command.primary
                    ? JsonEditorButtonVariant.primary
                    : command.destructive
                    ? JsonEditorButtonVariant.destructiveGhost
                    : !command.toggle && pinned.contains(command)
                    ? JsonEditorButtonVariant.outline
                    : JsonEditorButtonVariant.ghost;
                return JsonEditorButton(
                  icon: command.copied && isCopy
                      ? style.icons.copied
                      : command.icon,
                  label: command.copied && isCopy
                      ? strings.copied
                      : command.label,
                  tooltip: command.resolvedTooltip,
                  variant: variant,
                  selected: command.toggle ? command.selected : null,
                  size: buttonSize,
                  labelMode: iconOnly || command.iconOnly
                      ? JsonEditorButtonLabelMode.never
                      : JsonEditorButtonLabelMode.always,
                  reserveLabels: isCopy ? [command.label, strings.copied] : [],
                  onPressed: callback,
                  style: style,
                );
              }

              Widget historyButton({
                required IconData icon,
                required String tooltip,
                required bool enabled,
                required VoidCallback? callback,
              }) {
                return JsonEditorIconButton(
                  icon: icon,
                  tooltip: tooltip,
                  size: buttonSize,
                  onPressed: enabled ? callback : null,
                  style: style,
                );
              }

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

              Widget groupDivider() => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: SizedBox(
                  width: 1,
                  height: (buttonMetrics.height * 0.54).clamp(14.0, 18.0),
                  child: ColoredBox(color: foreground.withValues(alpha: 0.14)),
                ),
              );

              final children = <Widget>[];
              void addGap() {
                if (gap > 0 && children.isNotEmpty) {
                  children.add(SizedBox(width: gap));
                }
              }

              if (showUndo) {
                children.add(
                  historyButton(
                    icon: style.icons.undo,
                    tooltip: undoTooltip ?? strings.edit.undo,
                    enabled: resolvedCanUndo,
                    callback: onUndo ?? doc?.undo,
                  ),
                );
              }
              if (showRedo) {
                addGap();
                children.add(
                  historyButton(
                    icon: style.icons.redo,
                    tooltip: redoTooltip ?? strings.edit.redo,
                    enabled: resolvedCanRedo,
                    callback: onRedo ?? doc?.redo,
                  ),
                );
              }
              if ((showUndo || showRedo) &&
                  (visibleUnpinned.isNotEmpty || modeActions.isNotEmpty)) {
                children.add(groupDivider());
              }
              for (var i = 0; i < visibleUnpinned.length; i++) {
                if (i > 0) addGap();
                children.add(commandButton(visibleUnpinned[i]));
              }
              if (modeActions.isNotEmpty) {
                if (visibleUnpinned.isNotEmpty) {
                  children.add(groupDivider());
                }
                if (modeLimit != null) {
                  children.add(
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: modeLimit),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: iconGap,
                        children: [
                          for (final action in modeActions)
                            Flexible(child: action),
                        ],
                      ),
                    ),
                  );
                } else {
                  for (var i = 0; i < modeActions.length; i++) {
                    if (i > 0) addGap();
                    children.add(modeActions[i]);
                  }
                }
              }
              if (hasOverflow) {
                addGap();
                final menuItems = <JsonEditorMenuItem>[
                  if (overflowedUndo)
                    JsonEditorMenuItem(
                      label: undoTooltip ?? strings.edit.undo,
                      icon: style.icons.undo,
                      enabled: resolvedCanUndo,
                      onInvoke: onUndo ?? doc?.undo,
                    ),
                  if (overflowedRedo)
                    JsonEditorMenuItem(
                      label: redoTooltip ?? strings.edit.redo,
                      icon: style.icons.redo,
                      enabled: resolvedCanRedo,
                      onInvoke: onRedo ?? doc?.redo,
                    ),
                  for (final command in commands)
                    if (overflowed.contains(command))
                      JsonEditorMenuItem(
                        label: command.label,
                        icon: command.icon,
                        enabled: command.enabled,
                        destructive: command.destructive,
                        selected: command.toggle && command.selected,
                        onInvoke: command.onInvoke,
                      ),
                ];
                children.add(
                  JsonEditorMenuButton(
                    icon: style.icons.more,
                    tooltip: strings.more,
                    items: menuItems,
                    size: buttonSize,
                    labelMode: JsonEditorButtonLabelMode.never,
                    alignment: AlignmentDirectional.topEnd,
                    style: style,
                  ),
                );
              }

              final showStatus =
                  statusMessage != null &&
                  statusMessage!.isNotEmpty &&
                  (labeledStage || available >= 360 * scale);
              children.add(
                Expanded(
                  child: Row(
                    children: [
                      if (resolvedDirty && !showSave) ...[
                        const SizedBox(width: 8),
                        if (labeledStage)
                          Flexible(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    dirtyDot,
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        strings.edit.unsavedChanges,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: chrome.secondaryFontSize,
                                          fontWeight: FontWeight.w500,
                                          color: foreground.withValues(
                                            alpha: 0.85,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        else
                          Tooltip(
                            message: strings.edit.unsavedChanges,
                            child: dirtyDot,
                          ),
                      ],
                      if (showStatus) ...[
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
              );
              for (final command in pinnedCommands) {
                addGap();
                children.add(commandButton(command));
              }
              if (showSave) {
                addGap();
                children.add(
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      JsonEditorButton(
                        icon: Icons.save_rounded,
                        label: strings.edit.save,
                        tooltip: strings.edit.save,
                        variant: JsonEditorButtonVariant.primary,
                        size: buttonSize,
                        labelMode: labeledStage
                            ? JsonEditorButtonLabelMode.always
                            : JsonEditorButtonLabelMode.never,
                        onPressed: onSave,
                        style: style,
                      ),
                      PositionedDirectional(
                        top: buttonMetrics.tapInset - 3,
                        end: (iconOnly ? buttonMetrics.tapInset : 0) - 3,
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                                border: Border.all(color: surface, width: 2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              for (final widget in trailing) {
                addGap();
                children.add(widget);
              }

              return Padding(
                padding: EdgeInsets.only(
                  left: sidePadding.left,
                  right: sidePadding.right,
                ),
                child: Row(children: children),
              );
            },
          ),
        ),
      ),
    );
  }
}
