import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/json_node.dart';
import '../l10n/json_tree_strings.dart';
import '../theme/json_tree_style.dart';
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

  @override
  void dispose() {
    _copyTimer?.cancel();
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
    final palette = widget.style.palette;
    final scheme = Theme.of(context).colorScheme;
    final background = palette.background ?? scheme.surface;
    final details = JsonTreeFullValueDetails(
      node: widget.node,
      valueText: widget.valueText,
      copy: _copy,
      close: _close,
      style: widget.style,
      strings: widget.strings,
    );
    final custom = widget.builder?.call(context, details);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: Dialog(
        backgroundColor: background,
        elevation: 6,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            widget.style.metrics.borderRadius,
          ),
          side: BorderSide(
            color: (palette.foreground ?? palette.bracket).withValues(
              alpha: 0.16,
            ),
          ),
        ),
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: widget.strings.showFullValue,
          child: Focus(
            autofocus: custom != null,
            child: custom ?? _buildContent(context),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final style = widget.style;
    final metrics = style.metrics;
    final palette = style.palette;
    final foreground = palette.foreground ?? palette.bracket;
    final muted = foreground.withValues(alpha: 0.7);
    final total = widget.valueText.length;
    final truncated = total > kMaxFullValuePreviewChars;
    final preview = truncated
        ? widget.valueText.substring(0, kMaxFullValuePreviewChars)
        : widget.valueText;
    final valueStyle = TextStyle(
      fontFamily: metrics.fontFamily,
      fontFamilyFallback: metrics.fontFamilyFallback,
      fontSize: metrics.fontSize,
      height: 1.45,
      color: foreground,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        minWidth: 260,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(style.icons.showFullValue, size: 18, color: foreground),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.strings.showFullValue,
                    style: TextStyle(
                      fontFamily: metrics.fontFamily,
                      fontFamilyFallback: metrics.fontFamilyFallback,
                      fontSize: metrics.fontSize,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: widget.strings.close,
                  icon: Icon(Icons.close_rounded, size: 18, color: muted),
                  onPressed: _close,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Divider(height: 1, color: muted.withValues(alpha: 0.3)),
            const SizedBox(height: 8),
            Flexible(
              child: Scrollbar(
                child: SingleChildScrollView(
                  child: SelectableText(preview, style: valueStyle),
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
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  autofocus: true,
                  onPressed: _copy,
                  icon: Icon(
                    _copied ? style.icons.copied : style.icons.copyValue,
                    size: 16,
                  ),
                  label: Text(
                    _copied ? widget.strings.copied : widget.strings.copyValue,
                  ),
                ),
                const SizedBox(width: 4),
                TextButton(
                  onPressed: _close,
                  child: Text(widget.strings.close),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
