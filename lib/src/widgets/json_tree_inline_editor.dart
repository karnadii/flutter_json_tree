import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../controller/json_tree_editing_target.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_menu.dart';
import 'json_value_typing.dart';
import 'row_text_builder.dart';

/// Inline text field for editing a row's key or value.
///
/// Renders inside the fixed row extent: the focus/error border is drawn by a
/// [DecoratedBox] (never an [InputBorder], which would grow the row), and the
/// validation message is anchored below (or above near the viewport bottom) by
/// an [OverlayPortal] so it never changes layout.
@internal
class JsonTreeInlineEditor extends StatefulWidget {
  /// Creates an inline editor for [node]'s [field].
  const JsonTreeInlineEditor({
    super.key,
    required this.node,
    required this.field,
    required this.controller,
    required this.focusNode,
    required this.error,
    required this.isProvisional,
    required this.style,
    required this.strings,
    required this.valueTyping,
    required this.rowHeight,
    required this.spans,
    required this.onChanged,
    required this.onSubmitted,
    this.enumValues,
    this.onEnumMenuOpen,
  });

  /// The node being edited.
  final JsonNode node;

  /// Whether the key or the value is edited.
  final JsonTreeEditField field;

  /// Text controller owned by the tree's edit session.
  final TextEditingController controller;

  /// Focus node owned by the tree's edit session.
  final FocusNode focusNode;

  /// Localized validation message, or `null`.
  final String? error;

  /// Whether [node] is an uncommitted provisional insert.
  final bool isProvisional;

  /// Resolved tree style.
  final JsonEditorStyle style;

  /// Localized strings.
  final JsonEditorStrings strings;

  /// How typed text maps to JSON values.
  final JsonValueTyping valueTyping;

  /// Fixed row height; the editor never exceeds it.
  final double rowHeight;

  /// Key, separator, and value runs of the row being edited.
  final RowSpanDetails spans;

  /// Called on every text change.
  final ValueChanged<String> onChanged;

  /// Called when the field reports a submit action.
  final VoidCallback onSubmitted;

  /// Schema `enum` values offered through a suffix menu while editing a
  /// string or number value, or `null` for free-form editing.
  final List<Object?>? enumValues;

  /// Notified while the enum menu is open so the tree can defer the
  /// commit-on-blur its focus handler would otherwise fire when the menu
  /// route takes focus.
  final ValueChanged<bool>? onEnumMenuOpen;

  @override
  State<JsonTreeInlineEditor> createState() => _JsonTreeInlineEditorState();
}

class _JsonTreeInlineEditorState extends State<JsonTreeInlineEditor> {
  final OverlayPortalController _errorPortal = OverlayPortalController();
  final LayerLink _errorLink = LayerLink();
  final GlobalKey _fieldKey = GlobalKey();
  bool _errorAbove = false;

  @override
  void initState() {
    super.initState();
    if (widget.error != null) _syncErrorOverlay();
  }

  @override
  void didUpdateWidget(covariant JsonTreeInlineEditor old) {
    super.didUpdateWidget(old);
    if (widget.error != old.error) _syncErrorOverlay();
  }

  /// Shows, hides, or repositions the validation banner after the frame.
  ///
  /// The banner is an overlay so a long message never grows the fixed row, and
  /// it flips above the row when the row sits near the bottom of the viewport.
  void _syncErrorOverlay() {
    final error = widget.error;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.error != error) return;
      if (error == null) {
        if (_errorPortal.isShowing) _errorPortal.hide();
        return;
      }
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        final top = box.localToGlobal(Offset.zero).dy;
        final above = top > MediaQuery.sizeOf(context).height * 0.6;
        if (above != _errorAbove) setState(() => _errorAbove = above);
      }
      if (!_errorPortal.isShowing) _errorPortal.show();
      if (MediaQuery.supportsAnnounceOf(context)) {
        unawaited(
          SemanticsService.sendAnnouncement(
            View.of(context),
            error,
            Directionality.of(context),
          ),
        );
      }
    });
  }

  TextStyle _valueStyle(JsonNode node) => switch (node.kind) {
    JsonNodeKind.string => widget.style.stringTextStyle,
    JsonNodeKind.number => widget.style.numberTextStyle,
    JsonNodeKind.boolean => widget.style.booleanTextStyle,
    JsonNodeKind.nullValue => widget.style.nullTextStyle,
    JsonNodeKind.circularReference => widget.style.circularReferenceTextStyle,
    _ => widget.style.bracketTextStyle,
  };

  /// Resolves the exact [TextStyle] used by both [TextField] and [TextPainter]
  /// so the inline input renders with the exact same monospace font and spacing
  /// as the displayed row text (preventing Material 3's `bodyLarge` sans-serif
  /// font and `0.5` letterSpacing from leaking into the field).
  TextStyle _resolvedFieldStyle(BuildContext context, TextStyle base) {
    final fallback = base.fontFamilyFallback;
    final family =
        base.fontFamily ??
        (fallback != null && fallback.isNotEmpty ? fallback.first : null);
    return DefaultTextStyle.of(context).style
        .merge(base)
        .copyWith(fontFamily: family, letterSpacing: base.letterSpacing ?? 0);
  }

  /// Measures the width needed to display [text] (or [hint] when empty) inside
  /// the inline field, clamped to `[minWidth, maxWidth]`.
  double _measureFieldWidth(
    BuildContext context, {
    required String text,
    required TextStyle textStyle,
    required double maxWidth,
    String? hint,
    bool hasSuffix = false,
  }) {
    final sample = text.isNotEmpty ? text : (hint ?? 'MM');
    final painter = TextPainter(
      text: TextSpan(text: sample, style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      strutStyle: StrutStyle.fromTextStyle(
        widget.style.measurementTextStyle,
        forceStrutHeight: true,
      ),
      maxLines: 1,
    )..layout();
    // Account for horizontal padding (8px), 1px border on each side (2px),
    // caret width (1.5px), optional enum dropdown suffix (24px), and a small
    // subpixel buffer so long strings never scroll horizontally before hitting
    // [maxWidth].
    final measured = painter.width.ceilToDouble() + 16 + (hasSuffix ? 24 : 0);
    painter.dispose();
    final minWidth = math.min(hasSuffix ? 52.0 : 28.0, maxWidth);
    return measured.clamp(minWidth, math.max(minWidth, maxWidth));
  }

  /// Measures the rendered width of [spans] on a single line.
  double _measureSpansWidth(BuildContext context, List<InlineSpan> spans) {
    if (spans.isEmpty) return 0;
    final painter = TextPainter(
      text: TextSpan(children: spans),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _buildTextField({required TextStyle textStyle, String? hint}) {
    final foreground =
        widget.style.palette.foreground ?? widget.style.palette.bracket;
    final node = widget.node;
    final targetLabel = node.key ?? node.path;
    final semanticsLabel = widget.field == JsonTreeEditField.key
        ? widget.strings.edit.editKeyOf(targetLabel)
        : widget.strings.edit.editValueOf(targetLabel);
    final field = TextField(
      key: _fieldKey,
      controller: widget.controller,
      focusNode: widget.focusNode,
      maxLines: 1,
      style: textStyle,
      // Match the base row metrics so the field never shifts vertically or
      // exceeds the fixed item extent.
      strutStyle: StrutStyle.fromTextStyle(
        widget.style.measurementTextStyle,
        forceStrutHeight: true,
      ),
      cursorColor: widget.style.palette.focusRing,
      cursorWidth: 1.5,
      decoration: InputDecoration.collapsed(
        hintText: hint,
        hintStyle: textStyle.copyWith(color: foreground.withValues(alpha: 0.4)),
      ),
      onChanged: widget.onChanged,
      onSubmitted: (_) => widget.onSubmitted(),
      enableSuggestions: false,
      autocorrect: false,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
    );
    final suffix = _enumSuffix(foreground);
    return Semantics(
      label: semanticsLabel,
      child: suffix == null
          ? field
          : Row(
              children: [
                Expanded(child: field),
                suffix,
              ],
            ),
    );
  }

  /// Dropdown suffix offering schema enum values for the edited field.
  Widget? _enumSuffix(Color foreground) {
    final values = widget.enumValues;
    if (values == null ||
        widget.field != JsonTreeEditField.value ||
        widget.isProvisional) {
      return null;
    }
    final node = widget.node;
    final candidates = [
      for (final value in values)
        if ((node.kind == JsonNodeKind.string && value is String) ||
            (node.kind == JsonNodeKind.number && value is num))
          value,
    ];
    if (candidates.isEmpty) return null;
    // Not a menu-button trigger: its button would take focus and the
    // inline session would commit on blur before a value is picked. A
    // non-focusable trigger + the positioned shared menu keeps the text
    // field (and session) alive while the menu is open; the tree defers
    // commit-on-blur via onEnumMenuOpen, and focus returns to the field
    // when the menu closes.
    return Builder(
      builder: (context) => Tooltip(
        message: widget.strings.edit.allowedValues,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final box = context.findRenderObject()! as RenderBox;
            final rect = box.localToGlobal(Offset.zero) & box.size;
            Object? value;
            widget.onEnumMenuOpen?.call(true);
            try {
              await showJsonEditorPositionedMenu(
                context,
                position: Offset(rect.left, rect.bottom),
                style: widget.style,
                items: [
                  for (final candidate in candidates)
                    JsonEditorMenuItem(
                      label: candidate is String ? candidate : '$candidate',
                      onInvoke: () => value = candidate,
                    ),
                ],
              );
            } finally {
              widget.onEnumMenuOpen?.call(false);
            }
            if (!context.mounted) return;
            widget.focusNode.requestFocus();
            final picked = value;
            if (picked == null) return;
            final text = picked is String ? picked : '$picked';
            widget.controller.text = text;
            widget.onChanged(text);
          },
          child: SizedBox(
            width: 24,
            height: 24,
            child: Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: foreground,
            ),
          ),
        ),
      ),
    );
  }

  /// Wraps only the active [TextField] in a subtle filled surface and border
  /// so the user can immediately see which token is being edited without
  /// shifting the surrounding row text vertically.
  Widget _decorateField(BuildContext context, Widget field) {
    final scheme = Theme.of(context).colorScheme;
    final palette = widget.style.palette;
    final hasError = widget.error != null;
    final borderColor = hasError
        ? (palette.error ?? scheme.error)
        : widget.isProvisional
        ? palette.focusRing.withValues(alpha: 0.9)
        : palette.focusRing.withValues(alpha: 0.75);
    final fillColor = hasError
        ? scheme.errorContainer.withValues(alpha: 0.45)
        : widget.isProvisional
        ? palette.focusRing.withValues(alpha: 0.2)
        : palette.focusRing.withValues(alpha: 0.14);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fillColor,
        border: Border.all(
          color: borderColor,
          width: widget.isProvisional ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: field,
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final node = widget.node;
    final isKey = widget.field == JsonTreeEditField.key;
    final baseTextStyle = isKey ? widget.style.keyTextStyle : _valueStyle(node);
    final textStyle = _resolvedFieldStyle(context, baseTextStyle);
    final hint =
        !isKey && (widget.isProvisional || node.kind == JsonNodeKind.nullValue)
        ? widget.strings.edit.valuePlaceholderHint
        : null;
    final quotes =
        !isKey &&
        !widget.isProvisional &&
        node.kind == JsonNodeKind.string &&
        widget.valueTyping == JsonValueTyping.preserve;

    return LayoutBuilder(
      builder: (context, constraints) {
        final field = _decorateField(
          context,
          _buildTextField(textStyle: textStyle, hint: hint),
        );
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            if (isKey) {
              final maxKeyWidth = math.max(28.0, constraints.maxWidth * 0.65);
              final fieldWidth = _measureFieldWidth(
                context,
                text: widget.controller.text,
                textStyle: textStyle,
                maxWidth: maxKeyWidth,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: fieldWidth, child: field),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          ...widget.spans.separatorSpans,
                          ...widget.spans.valueSpans,
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              );
            }

            final keyWidth = widget.spans.keySpans.isEmpty
                ? 0.0
                : math.min(
                    _measureSpansWidth(context, widget.spans.keySpans),
                    constraints.maxWidth * 0.5,
                  );
            final quotesWidth = quotes
                ? _measureSpansWidth(context, [
                    TextSpan(text: '""', style: textStyle),
                  ])
                : 0.0;
            final availableForValue = math.max(
              28.0,
              constraints.maxWidth - keyWidth - quotesWidth - 4,
            );
            final hasEnumSuffix =
                widget.enumValues != null &&
                widget.enumValues!.isNotEmpty &&
                !widget.isProvisional;
            final fieldWidth = _measureFieldWidth(
              context,
              text: widget.controller.text,
              textStyle: textStyle,
              maxWidth: availableForValue,
              hint: hint,
              hasSuffix: hasEnumSuffix,
            );
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.spans.keySpans.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.5,
                    ),
                    child: Text.rich(
                      TextSpan(children: widget.spans.keySpans),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (quotes) Text('"', style: textStyle),
                SizedBox(width: fieldWidth, child: field),
                if (quotes) Text('"', style: textStyle),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildErrorOverlay(BuildContext context) {
    final error = widget.error;
    if (error == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final maxWidth = math.min(360.0, MediaQuery.sizeOf(context).width - 32);
    final direction = Directionality.of(context);
    final targetAnchor =
        (_errorAbove
                ? AlignmentDirectional.topStart
                : AlignmentDirectional.bottomStart)
            .resolve(direction);
    final followerAnchor =
        (_errorAbove
                ? AlignmentDirectional.bottomStart
                : AlignmentDirectional.topStart)
            .resolve(direction);
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _errorLink,
        showWhenUnlinked: false,
        targetAnchor: targetAnchor,
        followerAnchor: followerAnchor,
        offset: Offset(0, _errorAbove ? -2 : 2),
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: scheme.onErrorContainer,
                      fontSize: widget.style.metrics.fontSize * 0.85,
                      fontFamily: widget.style.metrics.fontFamily,
                      fontFamilyFallback:
                          widget.style.metrics.fontFamilyFallback,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _errorLink,
      child: OverlayPortal(
        controller: _errorPortal,
        overlayChildBuilder: _buildErrorOverlay,
        child: _buildContent(context),
      ),
    );
  }
}
