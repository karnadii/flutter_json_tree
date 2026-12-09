import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../core/json_edit.dart';
import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'json_tree_value_typing.dart';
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
  final JsonTreeStyle style;

  /// Localized strings.
  final JsonTreeStrings strings;

  /// How typed text maps to JSON values.
  final JsonTreeValueTyping valueTyping;

  /// Fixed row height; the editor never exceeds it.
  final double rowHeight;

  /// Key, separator, and value runs of the row being edited.
  final RowSpanDetails spans;

  /// Called on every text change.
  final ValueChanged<String> onChanged;

  /// Called when the field reports a submit action.
  final VoidCallback onSubmitted;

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

  /// Width of the key field: content-sized, at least four characters, and at
  /// most half of the row.
  double _keyFieldWidth(BuildContext context, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(text: 'M', style: widget.style.keyTextStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final advance = painter.width;
    painter.dispose();
    if (advance <= 0) return math.min(80, maxWidth * 0.5);
    final chars = math.max(4, widget.controller.text.length + 1);
    return math.min(chars * advance + 8, maxWidth * 0.5);
  }

  Widget _buildTextField({required TextStyle textStyle, String? hint}) {
    final foreground =
        widget.style.palette.foreground ?? widget.style.palette.bracket;
    final node = widget.node;
    final targetLabel = node.key ?? node.path;
    final semanticsLabel = widget.field == JsonTreeEditField.key
        ? widget.strings.edit.editKeyOf(targetLabel)
        : widget.strings.edit.editValueOf(targetLabel);
    return Semantics(
      label: semanticsLabel,
      child: TextField(
        key: _fieldKey,
        controller: widget.controller,
        focusNode: widget.focusNode,
        maxLines: 1,
        style: textStyle,
        // Match the base row metrics so the field can never be taller than the
        // fixed item extent, whatever token style the value uses.
        strutStyle: StrutStyle.fromTextStyle(
          widget.style.measurementTextStyle,
          forceStrutHeight: true,
        ),
        cursorColor: widget.style.palette.focusRing,
        cursorWidth: 1.5,
        decoration: InputDecoration.collapsed(
          hintText: hint,
          hintStyle: textStyle.copyWith(
            color: foreground.withValues(alpha: 0.4),
          ),
        ),
        onChanged: widget.onChanged,
        onSubmitted: (_) => widget.onSubmitted(),
        textAlignVertical: TextAlignVertical.center,
        enableSuggestions: false,
        autocorrect: false,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.done,
      ),
    );
  }

  Widget _decorate(BuildContext context, Widget child) {
    final scheme = Theme.of(context).colorScheme;
    final palette = widget.style.palette;
    final hasError = widget.error != null;
    final borderColor = hasError
        ? (palette.error ?? scheme.error)
        : palette.focusRing.withValues(alpha: 0.55);
    return SizedBox(
      height: math.max(0, widget.rowHeight - 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final node = widget.node;
    final isKey = widget.field == JsonTreeEditField.key;
    final textStyle = isKey ? widget.style.keyTextStyle : _valueStyle(node);
    final hint =
        !isKey && (widget.isProvisional || node.kind == JsonNodeKind.nullValue)
        ? widget.strings.edit.valuePlaceholderHint
        : null;
    final quotes =
        !isKey &&
        !widget.isProvisional &&
        node.kind == JsonNodeKind.string &&
        widget.valueTyping == JsonTreeValueTyping.preserve;

    return LayoutBuilder(
      builder: (context, constraints) {
        final field = _buildTextField(textStyle: textStyle, hint: hint);
        final Widget content;
        if (isKey) {
          content = Row(
            children: [
              SizedBox(
                width: _keyFieldWidth(context, constraints.maxWidth),
                child: field,
              ),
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
        } else {
          content = Row(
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
              Expanded(child: field),
              if (quotes) Text('"', style: textStyle),
            ],
          );
        }
        return _decorate(context, content);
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
