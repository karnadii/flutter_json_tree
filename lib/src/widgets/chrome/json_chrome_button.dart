import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../theme/chrome_metrics.dart';
import '../../theme/color_contrast.dart';
import '../../theme/json_tree_style.dart';
import '../../theme/json_tree_theme.dart';
import 'json_chrome_measure.dart';

/// Visual variant of a [JsonEditorChromeButton].
enum JsonEditorChromeButtonVariant {
  /// Unfilled text-and-icon button.
  secondary,

  /// Filled button reserved for the primary commit action.
  primary,

  /// Button in the error color for destructive actions.
  destructive,

  /// Toggle button with a tonal fill while [JsonEditorChromeButton.selected].
  toggle,
}

/// The single button used by every editor bar (toolbar, find bar, selection
/// bars, notices, and commit strips).
///
/// All variants share one height, horizontal padding, corner radius, icon
/// size, and label font, all derived from [JsonEditorChromeMetrics]. Labeled
/// buttons never ellipsize their label; callers switch to
/// [JsonEditorChromeButton.iconOnly] at narrow widths instead. While
/// [JsonEditorChromeButton.copied] is true the button shows the copied icon
/// and label without changing width.
@internal
class JsonEditorChromeButton extends StatelessWidget {
  /// Creates a chrome button.
  const JsonEditorChromeButton({
    super.key,
    this.icon,
    this.label,
    this.child,
    this.tooltip,
    this.onPressed,
    this.variant = JsonEditorChromeButtonVariant.secondary,
    this.selected = false,
    this.iconOnly = false,
    this.copied = false,
    this.copiedLabel,
    this.copiedIcon,
    this.trailingIcon,
    this.style,
    this.extent,
    this.autofocus = false,
  });

  /// Leading icon; ignored in favor of [copiedIcon] while [copied].
  final IconData? icon;

  /// Visible label for labeled buttons.
  final String? label;

  /// Custom content (for example the `Aa` glyphs of a find toggle).
  final Widget? child;

  /// Tooltip override; defaults to [label], or the copied label while
  /// [copied].
  final String? tooltip;

  /// Called when pressed; `null` disables the button.
  final VoidCallback? onPressed;

  /// Visual variant.
  final JsonEditorChromeButtonVariant variant;

  /// Selected state for the [JsonEditorChromeButtonVariant.toggle] variant.
  final bool selected;

  /// Renders a square icon-only button with a tooltip.
  final bool iconOnly;

  /// Shows the copied feedback state for about 1.5 seconds (host-timed).
  final bool copied;

  /// Label shown while [copied]; defaults to [label] when omitted.
  final String? copiedLabel;

  /// Icon shown while [copied]; defaults to [icon] when omitted.
  final IconData? copiedIcon;

  /// Icon after the label (for example a dropdown arrow).
  final IconData? trailingIcon;

  /// Visual style override.
  final JsonEditorStyle? style;

  /// Square extent override for adornments that live inside a text field
  /// (the find field's mode toggles and clear button), where the full bar
  /// button extent would crowd the editable text. Bar buttons leave this
  /// `null` and use `JsonEditorChromeMetrics.buttonExtent`.
  final double? extent;

  /// Whether the button takes focus when it first appears (dialog default
  /// actions).
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final style = JsonEditorTheme.resolve(context, style: this.style);
    final chrome = JsonEditorChromeMetrics.from(style.metrics);
    final scheme = Theme.of(context).colorScheme;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final errorColor = style.palette.error ?? scheme.error;
    final accent = style.palette.focusRing;
    final onAccent = variant == JsonEditorChromeButtonVariant.primary
        ? (contrastRatio(Colors.white, accent) >=
                  contrastRatio(Colors.black, accent)
              ? Colors.white
              : Colors.black)
        : foreground;
    final enabled = onPressed != null;
    final effectiveIcon = copied && copiedIcon != null ? copiedIcon : icon;
    final effectiveLabel = copied && copiedLabel != null ? copiedLabel : label;
    final effectiveTooltip =
        tooltip ?? (copied && copiedLabel != null ? copiedLabel : label);
    final effectiveExtent = extent ?? chrome.buttonExtent;
    final radius = BorderRadius.circular(
      chrome.buttonRadius.clamp(0.0, effectiveExtent / 2),
    );
    final textStyle = TextStyle(
      fontSize: chrome.fontSize,
      fontWeight: FontWeight.w500,
    );

    Color resolveForeground(Set<WidgetState> states) {
      if (states.contains(WidgetState.disabled)) {
        final disabledBase = switch (variant) {
          JsonEditorChromeButtonVariant.primary => foreground,
          JsonEditorChromeButtonVariant.destructive => errorColor,
          JsonEditorChromeButtonVariant.toggle => foreground,
          JsonEditorChromeButtonVariant.secondary => foreground,
        };
        return disabledBase.withValues(alpha: 0.38);
      }
      if (copied &&
          variant != JsonEditorChromeButtonVariant.primary &&
          variant != JsonEditorChromeButtonVariant.destructive) {
        return accent;
      }
      return switch (variant) {
        JsonEditorChromeButtonVariant.primary => onAccent,
        JsonEditorChromeButtonVariant.destructive => errorColor,
        JsonEditorChromeButtonVariant.toggle => foreground,
        JsonEditorChromeButtonVariant.secondary => foreground,
      };
    }

    Color? resolveOverlay(Set<WidgetState> states) {
      final base = switch (variant) {
        JsonEditorChromeButtonVariant.primary => onAccent,
        JsonEditorChromeButtonVariant.destructive => errorColor,
        JsonEditorChromeButtonVariant.toggle => foreground,
        JsonEditorChromeButtonVariant.secondary => foreground,
      };
      if (states.contains(WidgetState.pressed)) {
        return base.withValues(alpha: 0.14);
      }
      if (states.contains(WidgetState.focused)) {
        return accent.withValues(alpha: 0.16);
      }
      if (states.contains(WidgetState.hovered)) {
        return base.withValues(alpha: 0.08);
      }
      return null;
    }

    Color resolvePrimaryBackground(Set<WidgetState> states) {
      if (states.contains(WidgetState.disabled)) {
        return foreground.withValues(alpha: 0.12);
      }
      return accent;
    }

    final buttonStyle = ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(resolveForeground),
      iconColor: WidgetStateProperty.resolveWith(resolveForeground),
      overlayColor: WidgetStateProperty.resolveWith(resolveOverlay),
      textStyle: WidgetStatePropertyAll(textStyle),
      minimumSize: WidgetStatePropertyAll(
        iconOnly
            ? Size.square(effectiveExtent)
            : Size(
                (copiedLabel == null &&
                        child == null &&
                        variant != JsonEditorChromeButtonVariant.toggle)
                    ? 0
                    : _reservedWidth(context, chrome, textStyle),
                effectiveExtent,
              ),
      ),
      padding: WidgetStatePropertyAll(
        iconOnly
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(horizontal: chrome.buttonHorizontalPadding),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: radius),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );

    Widget content() {
      if (child != null) return child!;
      final items = <Widget>[];
      if (effectiveIcon != null) {
        items.add(Icon(effectiveIcon, size: chrome.iconSize));
      }
      if (effectiveLabel != null && !iconOnly) {
        if (items.isNotEmpty) items.add(const SizedBox(width: 6));
        items.add(
          Text(
            effectiveLabel,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
          ),
        );
      }
      if (trailingIcon != null && !iconOnly) {
        if (items.isNotEmpty) items.add(const SizedBox(width: 2));
        items.add(Icon(trailingIcon, size: chrome.iconSize));
      }
      if (items.length == 1) return items.single;
      return Row(mainAxisSize: MainAxisSize.min, children: items);
    }

    if (variant == JsonEditorChromeButtonVariant.toggle) {
      final fg = resolveForeground(
        enabled
            ? const <WidgetState>{}
            : const <WidgetState>{WidgetState.disabled},
      );
      return Semantics(
        button: true,
        toggled: selected,
        enabled: enabled,
        label: effectiveTooltip,
        child: Tooltip(
          message: effectiveTooltip ?? '',
          child: Material(
            color: selected
                ? accent.withValues(alpha: enabled ? 0.18 : 0.08)
                : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                color: selected
                    ? accent.withValues(alpha: enabled ? 0.45 : 0.18)
                    : Colors.transparent,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              autofocus: autofocus,
              borderRadius: radius,
              hoverColor: foreground.withValues(alpha: 0.08),
              focusColor: accent.withValues(alpha: 0.18),
              child: SizedBox(
                height: effectiveExtent,
                width: iconOnly
                    ? effectiveExtent
                    : _reservedWidth(context, chrome, textStyle),
                child: Center(
                  child: DefaultTextStyle.merge(
                    // Same label metrics as every other chrome button; the
                    // selected state is shown by the tonal fill + border only,
                    // so toggling never changes the label's weight or size.
                    style: textStyle.copyWith(color: fg, height: 1),
                    child: IconTheme.merge(
                      data: IconThemeData(color: fg, size: chrome.iconSize),
                      child: ExcludeSemantics(child: content()),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (iconOnly) {
      final iconWidget = Icon(
        effectiveIcon,
        size: chrome.iconSize,
        color: resolveForeground(
          enabled
              ? const <WidgetState>{}
              : const <WidgetState>{WidgetState.disabled},
        ),
      );
      if (variant == JsonEditorChromeButtonVariant.primary) {
        return IconButton.filled(
          tooltip: effectiveTooltip,
          autofocus: autofocus,
          icon: iconWidget,
          style: buttonStyle.copyWith(
            backgroundColor: WidgetStateProperty.resolveWith(
              resolvePrimaryBackground,
            ),
          ),
          onPressed: onPressed,
        );
      }
      return IconButton(
        tooltip: effectiveTooltip,
        autofocus: autofocus,
        icon: iconWidget,
        style: buttonStyle,
        onPressed: onPressed,
      );
    }

    final buttonChild = content();
    Widget result;
    if (variant == JsonEditorChromeButtonVariant.primary) {
      result = FilledButton(
        autofocus: autofocus,
        onPressed: onPressed,
        style: buttonStyle.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            resolvePrimaryBackground,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(resolveForeground),
        ),
        child: buttonChild,
      );
    } else {
      result = TextButton(
        autofocus: autofocus,
        onPressed: onPressed,
        style: buttonStyle,
        child: buttonChild,
      );
    }
    if (effectiveTooltip != null &&
        effectiveTooltip.isNotEmpty &&
        effectiveTooltip != effectiveLabel) {
      return Tooltip(message: effectiveTooltip, child: result);
    }
    return result;
  }

  /// Button width including padding, reserving the widest of the original
  /// and copied labels so showing the copied state never resizes the button.
  double _reservedWidth(
    BuildContext context,
    JsonEditorChromeMetrics chrome,
    TextStyle textStyle,
  ) {
    if (iconOnly) return extent ?? chrome.buttonExtent;
    double labelWidth(String? value) {
      if (value == null) return 0;
      return measureChromeTextWidth(
        value,
        textStyle,
        Directionality.of(context),
        MediaQuery.textScalerOf(context),
      );
    }

    var labelPart = labelWidth(label);
    if (copiedLabel != null) {
      // Reserve the copied label's width from the start (callers only pass
      // it on copy buttons) so flipping to the copied state never resizes.
      final copiedWidth = labelWidth(copiedLabel);
      if (copiedWidth > labelPart) labelPart = copiedWidth;
    }
    var width = labelPart;
    if (icon != null || (copied && copiedIcon != null)) {
      width += chrome.iconSize + 6;
    }
    if (trailingIcon != null) width += chrome.iconSize + 2;
    if (child != null) {
      // Glyph content (Aa/ab/.*) sizes to the button extent.
      final buttonExtent = extent ?? chrome.buttonExtent;
      final withPadding = width + chrome.buttonHorizontalPadding * 2;
      return withPadding > buttonExtent ? withPadding : buttonExtent;
    }
    return width + chrome.buttonHorizontalPadding * 2;
  }
}
