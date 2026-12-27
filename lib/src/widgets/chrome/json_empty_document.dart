import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meta/meta.dart';

import '../../controller/json_document_controller.dart';
import '../../core/json_csv.dart';
import '../../core/json_decoder.dart';
import '../../core/json_edit_validation.dart';
import '../../core/json_repair.dart';
import '../../l10n/json_tree_strings.dart';
import '../../theme/json_tree_style.dart';
import '../json_csv_dialog.dart';
import 'json_editor_button.dart';
import 'json_editor_notice.dart';

/// What Tree and Table show for a document with no value at all.
///
/// With [canStart], buttons (and the paste shortcut) give it a first value
/// as one step that can be undone.
@internal
class JsonEmptyDocument extends StatefulWidget {
  /// Creates the empty state of [document].
  const JsonEmptyDocument({
    super.key,
    required this.document,
    required this.icon,
    required this.canStart,
    required this.style,
    required this.strings,
    this.offerNew = true,
    this.onEditRejected,
  });

  /// The empty document.
  final JsonDocumentController document;

  /// Glyph of the pane.
  final IconData icon;

  /// Whether the document can get its first value here.
  final bool canStart;

  /// Whether to offer a new object and array besides pasting.
  final bool offerNew;

  /// Resolved visual style.
  final JsonEditorStyle style;

  /// Resolved labels.
  final JsonEditorStrings strings;

  /// Called when a validator or limit refuses the first value.
  final ValueChanged<JsonEditResult>? onEditRejected;

  @override
  State<JsonEmptyDocument> createState() => _JsonEmptyDocumentState();
}

class _JsonEmptyDocumentState extends State<JsonEmptyDocument> {
  final FocusNode _focus = FocusNode(debugLabel: 'JsonEmptyDocument');
  String? _error;

  /// Pasted text that is not JSON, but looks close enough to repair.
  String? _broken;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _start(Object? value) {
    final result = widget.document.setRoot(value);
    if (result.applied) return;
    widget.onEditRejected?.call(result);
    final validation = result.validation;
    setState(
      () => _error = validation.source == JsonEditValidationSource.validator
          ? validation.message
          : widget.strings.edit.errorMessage(validation.code!),
    );
  }

  void _repair() {
    final Object? value;
    try {
      value = decodeJson(repairJson(_broken!).text);
    } on FormatException {
      setState(() {
        _error = widget.strings.repairFailed;
        _broken = null;
      });
      return;
    }
    if (widget.document.document.root == null) _start(value);
  }

  Future<void> _paste() async {
    Object? value;
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      value = decodeJson(text ?? '');
    } catch (_) {
      // Nothing to read, no permission to read it, or no JSON.
      if (mounted && text != null && JsonCsv.looksLikeTable(text)) {
        final rows = await showJsonCsvImportDialog(
          context,
          csv: text,
          style: widget.style,
          strings: widget.strings,
        );
        if (rows != null && mounted && widget.document.document.root == null) {
          _start(rows);
        }
        return;
      }
      if (mounted) {
        final start = text?.trimLeft() ?? '';
        setState(() {
          _error = widget.strings.edit.errorClipboardNotJson;
          _broken = start.startsWith('{') || start.startsWith('[')
              ? text
              : null;
        });
      }
      return;
    }
    // Somebody else may have filled the document while the clipboard answered.
    if (mounted && widget.document.document.root == null) _start(value);
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final strings = widget.strings;
    final foreground = style.palette.foreground ?? style.palette.bracket;
    final muted = TextStyle(
      color: foreground.withValues(alpha: 0.7),
      fontSize: style.metrics.fontSize,
    );
    final size = JsonEditorButtonSize.forBar(context, style: style);
    Widget button(String label, IconData icon, VoidCallback onPressed) =>
        JsonEditorButton(
          label: label,
          icon: icon,
          variant: JsonEditorButtonVariant.outline,
          size: size,
          labelMode: JsonEditorButtonLabelMode.always,
          onPressed: onPressed,
          style: style,
        );

    final body = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.icon,
              size: 28,
              color: foreground.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 8),
            Text(strings.emptyTitle, style: muted),
            if (widget.canStart) ...[
              if (widget.offerNew) ...[
                const SizedBox(height: 4),
                Text(
                  strings.emptyHint,
                  style: muted,
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (widget.offerNew) ...[
                    button(
                      strings.edit.newObject,
                      Icons.data_object_rounded,
                      () => _start(const <String, Object?>{}),
                    ),
                    button(
                      strings.edit.newArray,
                      Icons.data_array_rounded,
                      () => _start(const <Object?>[]),
                    ),
                  ],
                  button(
                    strings.edit.pasteJson,
                    Icons.content_paste_rounded,
                    () => unawaited(_paste()),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
    if (!widget.canStart) return body;
    return CallbackShortcuts(
      bindings: {
        for (final apple in [false, true])
          SingleActivator(
            LogicalKeyboardKey.keyV,
            control: !apple,
            meta: apple,
          ): () =>
              unawaited(_paste()),
      },
      child: Focus(
        focusNode: _focus,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: _focus.requestFocus,
          child: Column(
            children: [
              if (_error case final error?)
                JsonEditorNotice(
                  key: const ValueKey('jsonEmptyDocumentNotice'),
                  message: error,
                  onDismiss: () => setState(() {
                    _error = null;
                    _broken = null;
                  }),
                  actions: [
                    if (_broken != null)
                      JsonEditorButton(
                        icon: Icons.auto_fix_high_rounded,
                        label: strings.repair,
                        variant: JsonEditorButtonVariant.outline,
                        size: size.stepDown(1),
                        labelMode: JsonEditorButtonLabelMode.always,
                        onPressed: _repair,
                        style: style,
                      ),
                  ],
                  style: style,
                  strings: strings,
                ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}
