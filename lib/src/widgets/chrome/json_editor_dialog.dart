import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../core/text_boundaries.dart';
import '../../l10n/json_tree_strings.dart';
import '../../theme/chrome_metrics.dart';
import '../../theme/json_tree_style.dart';
import '../../theme/json_tree_theme.dart';
import 'json_editor_button.dart';

/// One action in a [JsonEditorDialog]'s right-aligned action row.
///
/// Rendered with `JsonEditorButton`: the outline variant for Cancel/Close,
/// primary for the confirm action, and destructive for a destructive
/// confirm.
@internal
@immutable
class JsonEditorDialogAction {
  /// Creates a dialog action.
  const JsonEditorDialogAction({
    required this.label,
    required this.onPressed,
    this.variant = JsonEditorButtonVariant.outline,
    this.icon,
    this.key,
    this.autofocus = false,
    this.copied = false,
    this.copiedLabel,
    this.copiedIcon,
  });

  /// Visible button label.
  final String label;

  /// Called when pressed; `null` disables the button.
  final VoidCallback? onPressed;

  /// Visual variant (secondary cancel, primary/destructive confirm).
  final JsonEditorButtonVariant variant;

  /// Leading icon, or `null` for a text-only button.
  final IconData? icon;

  /// Key placed on the rendered button (host continuity for tests).
  final Key? key;

  /// Whether the button takes focus when the dialog opens.
  final bool autofocus;

  /// Whether the copied-feedback state is showing.
  final bool copied;

  /// Label shown while [copied]; defaults to [label].
  final String? copiedLabel;

  /// Icon shown while [copied]; defaults to [icon].
  final IconData? copiedIcon;
}

/// The one dialog scaffold for every editor dialog (overwrite
/// confirmation, full-value viewer, color picker, modal node editor):
/// same padding, radius, border, title style, and right-aligned chrome
/// actions in every pane.
///
/// When [title] is `null` no header is rendered and [body] provides its
/// own (the modal node editor form carries its header and actions).
/// [onClose] renders the header close button; [onEscape] binds `Escape`:
/// when omitted, Escape falls back to the last secondary action or
/// [onClose].
@internal
class JsonEditorDialog extends StatelessWidget {
  /// Creates a dialog scaffold around [body].
  const JsonEditorDialog({
    super.key,
    required this.body,
    this.title,
    this.icon,
    this.actions = const [],
    this.onClose,
    this.onEscape,
    this.style,
    this.strings,
    this.semanticLabel,
    this.maxWidth = 520,
    this.minWidth = 260,
    this.maxHeightFactor = 0.85,
    this.dialogKey,
  });

  /// Dialog body content.
  final Widget body;

  /// Header title, or `null` for a headerless body.
  final String? title;

  /// Leading header icon, shown only with [title].
  final IconData? icon;

  /// Right-aligned actions using the shared chrome button.
  final List<JsonEditorDialogAction> actions;

  /// Shows the header close button and its callback.
  final VoidCallback? onClose;

  /// `Escape` handler; defaults to cancel/close when omitted.
  final VoidCallback? onEscape;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Localized labels (close tooltip).
  final JsonEditorStrings? strings;

  /// Route semantic label, or `null`.
  final String? semanticLabel;

  /// Maximum dialog width in logical pixels.
  final double maxWidth;

  /// Minimum dialog width in logical pixels.
  final double minWidth;

  /// Maximum dialog height as a fraction of the screen height.
  final double maxHeightFactor;

  /// Key placed on the underlying [Dialog].
  final Key? dialogKey;

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: this.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final strings =
        this.strings ??
        Localizations.of<JsonEditorStrings>(context, JsonEditorStrings) ??
        JsonEditorStrings.defaults;
    final scheme = Theme.of(context).colorScheme;
    final palette = style.palette;
    final baseSurface = palette.background ?? scheme.surface;
    final isDark =
        ThemeData.estimateBrightnessForColor(baseSurface) == Brightness.dark;
    final background = isDark
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.05), baseSurface)
        : baseSurface;
    final foreground = palette.foreground ?? palette.bracket;
    final titleText = title;
    final tapInset = JsonEditorButtonSize.forBar(
      context,
      style: style,
    ).metrics.tapInset;
    final iconData = icon;

    VoidCallback? escape() {
      if (onEscape != null) return onEscape;
      for (final action in actions.reversed) {
        if (action.variant == JsonEditorButtonVariant.outline &&
            action.onPressed != null) {
          return action.onPressed;
        }
      }
      return onClose;
    }

    final escapeAction = escape();
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: maxWidth,
        minWidth: minWidth,
        maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
      ),
      child: Padding(
        // The buttons bring free space along on touch.
        padding: EdgeInsets.fromLTRB(
          16,
          titleText != null && onClose != null ? 14 - tapInset : 14,
          16,
          actions.isNotEmpty ? 14 - tapInset : 14,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (titleText != null) ...[
              Row(
                children: [
                  if (iconData != null) ...[
                    Icon(iconData, size: chrome.iconSize, color: foreground),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      drawableText(titleText),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: chrome.fontSize + 1.5,
                        fontWeight: FontWeight.w600,
                        color: foreground,
                      ),
                    ),
                  ),
                  if (onClose != null)
                    JsonEditorIconButton(
                      icon: style.icons.closeSearch,
                      tooltip: strings.close,
                      onPressed: onClose,
                      style: style,
                    ),
                ],
              ),
              SizedBox(height: onClose != null ? 10 - tapInset : 10),
              Divider(height: 1, color: foreground.withValues(alpha: 0.14)),
              const SizedBox(height: 12),
            ],
            Flexible(child: body),
            if (actions.isNotEmpty) ...[
              SizedBox(height: 14 - tapInset),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: math.max(0, 8 - tapInset * 2),
                children: [
                  for (final action in actions) _actionButton(action, style),
                ],
              ),
            ],
          ],
        ),
      ),
    );
    if (semanticLabel != null) {
      content = Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: semanticLabel,
        child: content,
      );
    }
    final dialog = Dialog(
      key: dialogKey,
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(style.metrics.borderRadius),
        side: BorderSide(color: foreground.withValues(alpha: 0.15)),
      ),
      child: content,
    );
    if (escapeAction == null) return dialog;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): escapeAction,
      },
      child: dialog,
    );
  }

  Widget _actionButton(JsonEditorDialogAction action, JsonEditorStyle style) {
    return JsonEditorButton(
      key: action.key,
      icon: action.copied ? (action.copiedIcon ?? action.icon) : action.icon,
      label: action.copied
          ? (action.copiedLabel ?? action.label)
          : action.label,
      tooltip: action.label,
      variant: action.variant,
      labelMode: JsonEditorButtonLabelMode.always,
      reserveLabels: [
        action.label,
        if (action.copiedLabel != null) action.copiedLabel!,
      ],
      autofocus: action.autofocus,
      onPressed: action.onPressed,
      style: style,
    );
  }
}
