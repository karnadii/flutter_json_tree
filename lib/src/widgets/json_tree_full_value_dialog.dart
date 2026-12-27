import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json_node.dart';
import '../core/text_boundaries.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
import 'chrome/json_editor_button.dart';
import 'chrome/json_editor_dialog.dart';
import 'json_tree_slot_builders.dart';

/// Shows [node]'s complete value in a themed, dismissible dialog.
///
/// [onCopy] receives no arguments: it is expected to copy the complete value
/// through the tree's clipboard path. [builder] replaces the default dialog
/// content while the dialog shell, semantic label, and `Escape` handling stay.
Future<void> showJsonTreeFullValueDialog({
  required BuildContext context,
  required JsonNode node,
  required String valueText,
  required JsonEditorStyle style,
  required JsonEditorStrings strings,
  required VoidCallback onCopy,
  JsonTreeFullValueBuilder? builder,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => JsonTreeFullValueDialog(
      node: node,
      valueText: valueText,
      style: style,
      strings: strings,
      onCopy: onCopy,
      builder: builder,
    ),
  );
}

/// Themed dialog that displays and copies a primitive node's full value.
class JsonTreeFullValueDialog extends StatefulWidget {
  /// Creates a full-value dialog.
  const JsonTreeFullValueDialog({
    super.key,
    required this.node,
    required this.valueText,
    required this.style,
    required this.strings,
    required this.onCopy,
    this.builder,
  });

  /// The primitive node whose value is shown.
  final JsonNode node;

  /// The complete value text.
  final String valueText;

  /// Resolved tree style.
  final JsonEditorStyle style;

  /// Resolved localized strings.
  final JsonEditorStrings strings;

  /// Copies the complete value.
  final VoidCallback onCopy;

  /// Optional replacement for the default content.
  final JsonTreeFullValueBuilder? builder;

  @override
  State<JsonTreeFullValueDialog> createState() =>
      _JsonTreeFullValueDialogState();
}

class _JsonTreeFullValueDialogState extends State<JsonTreeFullValueDialog> {
  static const Duration _feedbackDuration = Duration(milliseconds: 1500);

  bool _copied = false;
  Timer? _copyTimer;

  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _copyTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  void _copy() {
    widget.onCopy();
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(_feedbackDuration, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final details = JsonTreeFullValueDetails(
      node: widget.node,
      valueText: widget.valueText,
      copy: _copy,
      close: _close,
      style: widget.style,
      strings: widget.strings,
    );
    final custom = widget.builder?.call(context, details);
    if (custom != null) {
      return JsonEditorDialog(
        style: widget.style,
        strings: widget.strings,
        semanticLabel: widget.strings.showFullValue,
        maxWidth: 640,
        minWidth: 260,
        maxHeightFactor: 0.7,
        onEscape: _close,
        body: Focus(autofocus: true, child: custom),
      );
    }
    return JsonEditorDialog(
      style: widget.style,
      strings: widget.strings,
      semanticLabel: widget.strings.showFullValue,
      maxWidth: 640,
      minWidth: 260,
      maxHeightFactor: 0.7,
      title: widget.strings.showFullValue,
      icon: widget.style.icons.showFullValue,
      onClose: _close,
      onEscape: _close,
      body: _buildBody(context),
      actions: [
        JsonEditorDialogAction(label: widget.strings.close, onPressed: _close),
        JsonEditorDialogAction(
          label: widget.strings.copyValue,
          icon: widget.style.icons.copyValue,
          variant: JsonEditorButtonVariant.primary,
          autofocus: true,
          copied: _copied,
          copiedLabel: widget.strings.copied,
          copiedIcon: widget.style.icons.copied,
          onPressed: _copy,
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    final style = widget.style;
    final metrics = style.metrics;
    final palette = style.palette;
    final foreground = palette.foreground ?? palette.bracket;
    final muted = foreground.withValues(alpha: 0.7);
    final total = widget.valueText.length;
    final truncated = total > kMaxFullValuePreviewChars;
    final preview = drawableText(
      textStart(widget.valueText, kMaxFullValuePreviewChars),
    );
    final valueStyle = TextStyle(
      fontFamily: metrics.fontFamily,
      fontFamilyFallback: metrics.fontFamilyFallback,
      fontSize: metrics.fontSize,
      height: 1.45,
      color: foreground,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: foreground.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: foreground.withValues(alpha: 0.12)),
            ),
            child: Scrollbar(
              controller: _scrollController,
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.all(10),
                child: SelectableText(preview, style: valueStyle),
              ),
            ),
          ),
        ),
        if (truncated) ...[
          const SizedBox(height: 8),
          Text(
            widget.strings.fullValueTruncated(
              shown: kMaxFullValuePreviewChars,
              total: total,
            ),
            style: TextStyle(
              fontFamily: metrics.fontFamily,
              fontFamilyFallback: metrics.fontFamilyFallback,
              fontSize: metrics.fontSize - 1,
              fontStyle: FontStyle.italic,
              color: muted,
            ),
          ),
        ],
      ],
    );
  }
}
