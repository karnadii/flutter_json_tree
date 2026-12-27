import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../core/text_boundaries.dart';
import '../../theme/color_contrast.dart';
import '../../theme/json_tree_metrics.dart';
import '../../theme/json_tree_style.dart';
import '../../theme/json_tree_theme.dart';
import 'json_chrome_measure.dart';
import 'json_editor_glyphs.dart';

/// Size scale shared by [JsonEditorButton], [JsonEditorIconButton], and
/// the toolbar menu button.
@internal
enum JsonEditorButtonSize {
  /// 20 logical pixels tall; inline toggles such as find-bar options.
  xxs,

  /// 24 logical pixels tall; dense inline actions.
  xs,

  /// 28 logical pixels tall; compact toolbars.
  sm,

  /// 32 logical pixels tall; the standard pointer size.
  md,

  /// 36 logical pixels tall; the standard touch size.
  lg,

  /// 40 logical pixels tall; prominent actions.
  xl;

  /// The size every bar button shares, derived from the resolved style so
  /// it follows `JsonEditorSize`: `xs` → [xs], `sm` (and narrow adaptive
  /// windows) → [sm], `md` → [md], `lg` (and adaptive touch) → [lg].
  static JsonEditorButtonSize forBar(
    BuildContext context, {
    JsonEditorStyle? style,
  }) => fromMetrics(JsonEditorTheme.resolve(context, style: style).metrics);

  /// Maps a metrics preset's action extent onto a button size.
  static JsonEditorButtonSize fromMetrics(JsonEditorMetrics metrics) {
    final extent = metrics.actionExtent;
    if (extent <= 18) return xs;
    if (extent <= 22) return sm;
    if (extent <= 28) return md;
    if (extent <= 36) return lg;
    return xl;
  }

  /// This size moved [steps] smaller, stopping at [xxs]; for controls that
  /// sit inside a bar-height surface (field adornments, status bars).
  JsonEditorButtonSize stepDown(int steps) =>
      values[math.max(0, index - steps)];

  /// Measurements for this size.
  JsonEditorButtonMetrics get metrics => switch (this) {
    xxs => JsonEditorButtonMetrics._xxs,
    xs => JsonEditorButtonMetrics._xs,
    sm => JsonEditorButtonMetrics._sm,
    md => JsonEditorButtonMetrics._md,
    lg => JsonEditorButtonMetrics._lg,
    xl => JsonEditorButtonMetrics._xl,
  };
}

/// Visual variants, following the shadcn button set.
@internal
enum JsonEditorButtonVariant {
  /// Solid foreground fill; the single committing action of a bar.
  primary,

  /// Muted solid fill.
  secondary,

  /// Bordered, opaque surface with a hairline shadow.
  outline,

  /// No chrome until hovered; the default for dense toolbars.
  ghost,

  /// Solid error fill for irreversible actions.
  destructive,

  /// Error-colored label that only fills on hover; destructive actions that
  /// sit among ordinary ones.
  destructiveGhost,
}

/// Whether a [JsonEditorButton] shows its label.
@internal
enum JsonEditorButtonLabelMode {
  /// Show the label unless the available width is below
  /// [JsonEditorButton.collapseBelow] or the label does not fit.
  auto,

  /// Always show the label.
  always,

  /// Always render icon-only.
  never,
}

/// Fixed measurements for one [JsonEditorButtonSize].
@internal
@immutable
final class JsonEditorButtonMetrics {
  const JsonEditorButtonMetrics._({
    required this.height,
    required this.horizontalPadding,
    required this.fontSize,
    required this.iconSize,
    required this.gap,
    required this.radius,
    required this.ringWidth,
  });

  static const _xxs = JsonEditorButtonMetrics._(
    height: 20,
    horizontalPadding: 6,
    fontSize: 10.5,
    iconSize: 12,
    gap: 3,
    radius: 4,
    ringWidth: 2,
  );
  static const _xs = JsonEditorButtonMetrics._(
    height: 24,
    horizontalPadding: 8,
    fontSize: 11.5,
    iconSize: 14,
    gap: 4,
    radius: 4,
    ringWidth: 2,
  );
  static const _sm = JsonEditorButtonMetrics._(
    height: 28,
    horizontalPadding: 10,
    fontSize: 12.5,
    iconSize: 15,
    gap: 6,
    radius: 6,
    ringWidth: 2,
  );
  static const _md = JsonEditorButtonMetrics._(
    height: 32,
    horizontalPadding: 12,
    fontSize: 13,
    iconSize: 16,
    gap: 6,
    radius: 6,
    ringWidth: 3,
  );
  static const _lg = JsonEditorButtonMetrics._(
    height: 36,
    horizontalPadding: 16,
    fontSize: 14,
    iconSize: 18,
    gap: 8,
    radius: 8,
    ringWidth: 3,
  );
  static const _xl = JsonEditorButtonMetrics._(
    height: 40,
    horizontalPadding: 20,
    fontSize: 15,
    iconSize: 20,
    gap: 8,
    radius: 8,
    ringWidth: 3,
  );

  /// Minimum height, and the side of an icon-only button.
  final double height;

  /// Horizontal padding of a labeled button.
  final double horizontalPadding;

  /// Label font size.
  final double fontSize;

  /// Icon size.
  final double iconSize;

  /// Space between icon and label.
  final double gap;

  /// Corner radius.
  final double radius;

  /// Thickness of the keyboard focus ring.
  final double ringWidth;

  /// Padding around the icon of an icon-only button.
  double get iconPadding => (height - iconSize) / 2;

  /// Smallest width and height of the area that reacts to a tap: finger
  /// sized around the touch sizes, the button itself around the others.
  double get tapExtent =>
      height >= _lg.height ? kMinInteractiveDimension : height;

  /// Free space that [tapExtent] adds on each side of an icon-only button.
  double get tapInset => (tapExtent - height) / 2;

  /// Space between neighboring icon-only buttons in a bar.
  double get iconGap => tapInset > 0 ? 0 : 4;

  /// [padding] around a bar of these buttons, less the free space that the
  /// buttons bring along, so the bar keeps its height around the larger tap
  /// areas. The sides change only where an icon-only button ends the bar.
  EdgeInsets barPadding(
    EdgeInsets padding, {
    bool left = true,
    bool right = true,
  }) => EdgeInsets.fromLTRB(
    math.max(0, padding.left - (left ? tapInset : 0)),
    math.max(0, padding.top - tapInset),
    math.max(0, padding.right - (right ? tapInset : 0)),
    math.max(0, padding.bottom - tapInset),
  );

  /// Height of a bar of these buttons with [padding] around them.
  double barHeight(EdgeInsets padding) =>
      math.max(32, math.max(tapExtent, height + padding.vertical));

  /// Label style shared by every button of this size.
  TextStyle get textStyle => TextStyle(
    fontSize: fontSize,
    fontWeight: FontWeight.w500,
    height: 1.15,
    letterSpacing: 0,
  );

  /// Width of a labeled button whose widest label is [labelWidth].
  double labeledWidth({
    required double labelWidth,
    required bool hasIcon,
    required bool hasTrailingIcon,
  }) {
    var width = horizontalPadding * 2 + labelWidth;
    if (hasIcon) width += iconSize + gap;
    if (hasTrailingIcon) width += iconSize + gap;
    return width;
  }

  /// Width of [label] at this size, measured with the same text style the
  /// button renders (the theme's body style plus [textStyle]) so custom
  /// fonts and text scaling are honoured.
  double measureLabel(BuildContext context, String label) {
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    return measureChromeTextWidth(
      label,
      base.merge(textStyle),
      Directionality.of(context),
      MediaQuery.textScalerOf(context),
    );
  }
}

/// The single shadcn-style button for editor bars.
///
/// One height, padding, radius, and label font per [JsonEditorButtonSize];
/// five variants; hover, pressed, and selected fills; a keyboard-only focus
/// ring; and 50% opacity when disabled. With no [size] it follows the
/// platform and window (see [JsonEditorButtonSize.forBar]); with
/// [labelMode] `auto` it collapses to an icon-only square when the space is
/// narrow, keeping the label as its tooltip and semantic label.
@internal
class JsonEditorButton extends StatefulWidget {
  /// Creates a button.
  const JsonEditorButton({
    super.key,
    this.label,
    this.icon,
    this.glyph,
    this.trailingIcon,
    this.onPressed,
    this.tooltip,
    this.variant = JsonEditorButtonVariant.ghost,
    this.size,
    this.labelMode = JsonEditorButtonLabelMode.auto,
    this.collapseBelow = 520,
    this.selected,
    this.expanded,
    this.reserveLabels = const [],
    this.labelStyle,
    this.minWidth,
    this.tapExtent,
    this.ellipsize = false,
    this.fill = false,
    this.autofocus = false,
    this.focusNode,
    this.style,
  }) : assert(
         label != null || icon != null || glyph != null,
         'A button needs a label, an icon, or both.',
       ),
       assert(
         icon != null ||
             glyph != null ||
             labelMode != JsonEditorButtonLabelMode.never,
         'An icon-only button needs an icon.',
       ),
       assert(
         label != null || (tooltip != null && tooltip != ''),
         'A button without a label needs a tooltip as its accessible name.',
       );

  /// Visible label.
  final String? label;

  /// Leading icon.
  final IconData? icon;

  /// Custom-painted leading icon, used instead of [icon].
  final JsonEditorGlyphBuilder? glyph;

  /// Icon after the label, for example a dropdown chevron.
  final IconData? trailingIcon;

  /// Called on press; `null` disables the button.
  final VoidCallback? onPressed;

  /// Tooltip and accessible name; defaults to [label].
  final String? tooltip;

  /// Visual variant.
  final JsonEditorButtonVariant variant;

  /// Size; `null` resolves with [JsonEditorButtonSize.forBar].
  final JsonEditorButtonSize? size;

  /// Whether the label is shown.
  final JsonEditorButtonLabelMode labelMode;

  /// Available width under which [labelMode] `auto` drops the label.
  final double collapseBelow;

  /// Toggle state: `null` for a plain button, otherwise whether it is on.
  final bool? selected;

  /// Open state of a disclosure such as a menu trigger, or `null`.
  final bool? expanded;

  /// Other labels the button can show (for example a "Copied" state). The
  /// button reserves the widest so switching labels never resizes it.
  final List<String> reserveLabels;

  /// Extra text style merged over the size's label style, for glyph-like
  /// labels such as the find bar's monospace `Aa` and `.*` toggles.
  final TextStyle? labelStyle;

  /// Minimum width, so a row of glyph toggles can share one width.
  final double? minWidth;

  /// Smallest size of the area that reacts to taps, for a button that looks
  /// smaller than others; `null` goes by [size].
  final double? tapExtent;

  /// Whether a too-long label truncates with an ellipsis instead of
  /// overflowing; needs a bounded parent width.
  final bool ellipsize;

  /// Whether the label starts at the leading edge and [trailingIcon] sits at
  /// the other, like in a select field; needs a bounded parent width.
  final bool fill;

  /// Whether the button takes focus when it first appears.
  final bool autofocus;

  /// Optional focus node.
  final FocusNode? focusNode;

  /// Style override.
  final JsonEditorStyle? style;

  /// Width of this button as it would be laid out for [labelWidth] under
  /// [metrics], used by bars that budget space before building.
  static double estimateWidth({
    required JsonEditorButtonMetrics metrics,
    required bool iconOnly,
    required double labelWidth,
    required bool hasIcon,
    bool hasTrailingIcon = false,
  }) {
    if (iconOnly) return metrics.tapExtent;
    return metrics.labeledWidth(
      labelWidth: labelWidth,
      hasIcon: hasIcon,
      hasTrailingIcon: hasTrailingIcon,
    );
  }

  @override
  State<JsonEditorButton> createState() => _JsonEditorButtonState();
}

class _JsonEditorButtonState extends State<JsonEditorButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focusVisible = false;

  bool get _enabled => widget.onPressed != null;

  void _activate() => widget.onPressed?.call();

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.labelMode != JsonEditorButtonLabelMode.auto ||
        !_hasIcon ||
        widget.label == null) {
      return _buildButton(
        context,
        iconOnly:
            widget.labelMode == JsonEditorButtonLabelMode.never ||
            widget.label == null,
        availableWidth: null,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.maxWidth.isFinite;
        final available = bounded
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final metrics = _resolveSize(context, available).metrics;
        final style = JsonEditorTheme.resolve(context, style: widget.style);
        final iconOnly =
            available < widget.collapseBelow ||
            (bounded &&
                _labeledWidth(context, metrics, style) > constraints.maxWidth);
        return _buildButton(
          context,
          iconOnly: iconOnly,
          availableWidth: available,
        );
      },
    );
  }

  bool get _hasIcon => widget.icon != null || widget.glyph != null;

  Widget _leading(JsonEditorButtonMetrics metrics, _ButtonColors colors) =>
      widget.glyph != null
      ? widget.glyph!(colors.foreground, metrics.iconSize)
      : Icon(widget.icon, size: metrics.iconSize);

  JsonEditorButtonSize _resolveSize(BuildContext context, double? width) =>
      widget.size ?? JsonEditorButtonSize.forBar(context, style: widget.style);

  double _labeledWidth(
    BuildContext context,
    JsonEditorButtonMetrics metrics,
    JsonEditorStyle style,
  ) {
    var labelWidth = 0.0;
    for (final label in [?widget.label, ...widget.reserveLabels]) {
      final width = metrics.measureLabel(context, label);
      if (width > labelWidth) labelWidth = width;
    }
    return metrics.labeledWidth(
      labelWidth: labelWidth,
      hasIcon: _hasIcon,
      hasTrailingIcon: widget.trailingIcon != null,
    );
  }

  Widget _buildButton(
    BuildContext context, {
    required bool iconOnly,
    required double? availableWidth,
  }) {
    final style = JsonEditorTheme.resolve(context, style: widget.style);
    final metrics = _resolveSize(context, availableWidth).metrics;
    final colors = _ButtonColors.resolve(
      context,
      style,
      widget.variant,
      selected: widget.selected == true || widget.expanded == true,
      toggledOn: widget.selected == true,
      hovered: _hovered && _enabled,
      pressed: _pressed && _enabled,
    );
    final radius = BorderRadius.circular(metrics.radius);
    final accessibleName = widget.tooltip ?? widget.label;
    final showTooltip =
        accessibleName != null &&
        accessibleName.isNotEmpty &&
        (iconOnly || widget.tooltip != null && widget.tooltip != widget.label);

    Widget content;
    if (iconOnly) {
      content = _leading(metrics, colors);
    } else {
      final reserved = widget.reserveLabels.isEmpty
          ? 0.0
          : _reservedLabelWidth(context, metrics);
      content = Row(
        mainAxisSize: widget.fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (_hasIcon) ...[
            _leading(metrics, colors),
            if (widget.label != null) SizedBox(width: metrics.gap),
          ],
          if (widget.label != null)
            if (widget.ellipsize || widget.fill)
              Flexible(
                fit: widget.fill ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  drawableText(widget.label!),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: widget.labelStyle,
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(minWidth: reserved),
                child: Text(
                  drawableText(widget.label!),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  textAlign: TextAlign.center,
                  style: widget.labelStyle,
                ),
              ),
          if (widget.trailingIcon != null) ...[
            SizedBox(width: metrics.gap - 2),
            Icon(widget.trailingIcon, size: metrics.iconSize),
          ],
        ],
      );
    }

    final body = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: metrics.height,
        minWidth: math.max(
          widget.minWidth ?? 0,
          iconOnly || !_hasIcon ? metrics.height : 0,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: iconOnly
              ? metrics.iconPadding
              : metrics.horizontalPadding,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: DefaultTextStyle.merge(
            style: metrics.textStyle.copyWith(color: colors.foreground),
            child: IconTheme.merge(
              data: IconThemeData(
                color: colors.foreground,
                size: metrics.iconSize,
              ),
              child: content,
            ),
          ),
        ),
      ),
    );

    Widget button = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: radius,
        border: colors.border == null
            ? null
            : Border.all(color: colors.border!),
        boxShadow: colors.shadow,
      ),
      child: body,
    );

    if (_focusVisible && _enabled) {
      button = Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          Positioned(
            left: -metrics.ringWidth,
            top: -metrics.ringWidth,
            right: -metrics.ringWidth,
            bottom: -metrics.ringWidth,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    metrics.radius + metrics.ringWidth,
                  ),
                  border: Border.all(
                    color: colors.ring,
                    width: metrics.ringWidth,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (!_enabled) button = Opacity(opacity: 0.5, child: button);

    Widget result = FocusableActionDetector(
      enabled: _enabled,
      autofocus: widget.autofocus,
      focusNode: widget.focusNode,
      mouseCursor: _enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onShowHoverHighlight: (value) {
        if (_hovered != value && mounted) setState(() => _hovered = value);
      },
      onShowFocusHighlight: (value) {
        if (_focusVisible != value && mounted) {
          setState(() => _focusVisible = value);
        }
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _activate();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => _setPressed(true) : null,
        onTapUp: _enabled ? (_) => _setPressed(false) : null,
        onTapCancel: _enabled ? () => _setPressed(false) : null,
        onTap: _enabled ? _activate : null,
        child: _TapArea(
          extent: widget.tapExtent ?? metrics.tapExtent,
          child: Material(type: MaterialType.transparency, child: button),
        ),
      ),
    );

    // The tooltip sits inside, where its text cannot name what surrounds the
    // button and is not read next to the same label.
    if (showTooltip) {
      result = Tooltip(message: drawableText(accessibleName), child: result);
    }
    return Semantics(
      container: true,
      button: true,
      enabled: _enabled,
      toggled: widget.selected,
      expanded: widget.expanded,
      label: accessibleName,
      excludeSemantics: true,
      onTap: _enabled ? _activate : null,
      child: result,
    );
  }

  double _reservedLabelWidth(
    BuildContext context,
    JsonEditorButtonMetrics metrics,
  ) {
    var width = 0.0;
    for (final label in [?widget.label, ...widget.reserveLabels]) {
      final measured = metrics.measureLabel(context, label);
      if (measured > width) width = measured;
    }
    return width;
  }
}

/// Icon-only [JsonEditorButton]: a square of the size's height with the
/// icon centred in proportional padding. [tooltip] is both the tooltip and
/// the accessible name.
@internal
class JsonEditorIconButton extends StatelessWidget {
  /// Creates an icon button.
  const JsonEditorIconButton({
    super.key,
    this.icon,
    this.glyph,
    required this.tooltip,
    this.onPressed,
    this.variant = JsonEditorButtonVariant.ghost,
    this.size,
    this.selected,
    this.expanded,
    this.tapExtent,
    this.autofocus = false,
    this.focusNode,
    this.style,
  });

  /// The icon.
  final IconData? icon;

  /// Custom-painted icon used instead of [icon].
  final JsonEditorGlyphBuilder? glyph;

  /// Tooltip and accessible name.
  final String tooltip;

  /// Called on press; `null` disables the button.
  final VoidCallback? onPressed;

  /// Visual variant.
  final JsonEditorButtonVariant variant;

  /// Size; `null` resolves with [JsonEditorButtonSize.forBar].
  final JsonEditorButtonSize? size;

  /// Toggle state: `null` for a plain button, otherwise whether it is on.
  final bool? selected;

  /// Open state of a disclosure, or `null`.
  final bool? expanded;

  /// Smallest size of the area that reacts to taps; `null` goes by [size].
  final double? tapExtent;

  /// Whether the button takes focus when it first appears.
  final bool autofocus;

  /// Optional focus node.
  final FocusNode? focusNode;

  /// Style override.
  final JsonEditorStyle? style;

  @override
  Widget build(BuildContext context) => JsonEditorButton(
    icon: icon,
    glyph: glyph,
    tooltip: tooltip,
    onPressed: onPressed,
    variant: variant,
    size: size,
    labelMode: JsonEditorButtonLabelMode.never,
    selected: selected,
    expanded: expanded,
    tapExtent: tapExtent,
    autofocus: autofocus,
    focusNode: focusNode,
    style: style,
  );
}

/// Centers [child] in an area of at least [extent] on both sides, all of
/// which reacts to taps.
class _TapArea extends SingleChildRenderObjectWidget {
  const _TapArea({required this.extent, required super.child});

  final double extent;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTapArea(extent);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderTapArea).extent = extent;
  }
}

class _RenderTapArea extends RenderShiftedBox {
  _RenderTapArea(this._extent) : super(null);

  double _extent;
  set extent(double value) {
    if (_extent == value) return;
    _extent = value;
    markNeedsLayout();
  }

  Size _sizeFor(BoxConstraints constraints, Size child) =>
      constraints.constrain(
        Size(math.max(child.width, _extent), math.max(child.height, _extent)),
      );

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(super.computeMinIntrinsicWidth(height), _extent);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(super.computeMaxIntrinsicWidth(height), _extent);

  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(super.computeMinIntrinsicHeight(width), _extent);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(super.computeMaxIntrinsicHeight(width), _extent);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _sizeFor(constraints, child?.getDryLayout(constraints) ?? Size.zero);

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = _sizeFor(constraints, Size.zero);
      return;
    }
    child.layout(constraints, parentUsesSize: true);
    size = _sizeFor(constraints, child.size);
    (child.parentData! as BoxParentData).offset = Alignment.center.alongOffset(
      size - child.size as Offset,
    );
  }
}

@immutable
final class _ButtonColors {
  const _ButtonColors({
    required this.fill,
    required this.foreground,
    required this.ring,
    this.border,
    this.shadow,
  });

  final Color fill;
  final Color foreground;
  final Color ring;
  final Color? border;
  final List<BoxShadow>? shadow;

  static Color _onFill(Color fill, Color preferred) {
    if (contrastRatio(preferred, fill) >= 4.5) return preferred;
    return contrastRatio(Colors.white, fill) >=
            contrastRatio(Colors.black, fill)
        ? Colors.white
        : Colors.black;
  }

  static _ButtonColors resolve(
    BuildContext context,
    JsonEditorStyle style,
    JsonEditorButtonVariant variant, {
    required bool selected,
    required bool hovered,
    required bool pressed,
    bool toggledOn = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final background = style.palette.background;
    final surface = background != null && background.a > 0
        ? background
        : scheme.surface;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final error = style.palette.error ?? scheme.error;
    final ring = style.palette.focusRing;

    Color overlay(Color color, double alpha) =>
        Color.alphaBlend(color.withValues(alpha: alpha), surface);
    double step(double base, {double hover = 0.04, double press = 0.08}) =>
        base +
        (pressed
            ? press
            : hovered
            ? hover
            : 0);

    if (toggledOn &&
        (variant == JsonEditorButtonVariant.ghost ||
            variant == JsonEditorButtonVariant.outline ||
            variant == JsonEditorButtonVariant.secondary)) {
      // A toggle that is on gets an accent tint and border so its state
      // reads at a glance, not just as a slightly darker fill.
      return _ButtonColors(
        fill: overlay(ring, step(0.2, hover: 0.05, press: 0.1)),
        foreground: foreground,
        border: ring.withValues(alpha: 0.65),
        ring: ring.withValues(alpha: 0.45),
      );
    }
    switch (variant) {
      case JsonEditorButtonVariant.primary:
        final fill = pressed
            ? overlay(foreground, 0.78)
            : hovered
            ? overlay(foreground, 0.88)
            : foreground;
        return _ButtonColors(
          fill: fill,
          foreground: _onFill(fill, surface),
          ring: ring.withValues(alpha: 0.45),
        );
      case JsonEditorButtonVariant.secondary:
        return _ButtonColors(
          fill: overlay(foreground, step(selected ? 0.14 : 0.07)),
          foreground: foreground,
          ring: ring.withValues(alpha: 0.45),
        );
      case JsonEditorButtonVariant.outline:
        return _ButtonColors(
          fill: overlay(foreground, step(selected ? 0.10 : 0.0, hover: 0.07)),
          foreground: foreground,
          border: foreground.withValues(alpha: 0.18),
          shadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
          ring: ring.withValues(alpha: 0.45),
        );
      case JsonEditorButtonVariant.ghost:
        final alpha = step(selected ? 0.10 : 0.0, hover: 0.07, press: 0.11);
        return _ButtonColors(
          fill: alpha == 0 ? Colors.transparent : overlay(foreground, alpha),
          foreground: foreground,
          ring: ring.withValues(alpha: 0.45),
        );
      case JsonEditorButtonVariant.destructive:
        final fill = pressed
            ? overlay(error, 0.78)
            : hovered
            ? overlay(error, 0.9)
            : error;
        return _ButtonColors(
          fill: fill,
          foreground: _onFill(fill, Colors.white),
          ring: error.withValues(alpha: 0.4),
        );
      case JsonEditorButtonVariant.destructiveGhost:
        final alpha = step(selected ? 0.10 : 0.0, hover: 0.08, press: 0.14);
        return _ButtonColors(
          fill: alpha == 0 ? Colors.transparent : overlay(error, alpha),
          foreground: error,
          ring: error.withValues(alpha: 0.4),
        );
    }
  }
}
